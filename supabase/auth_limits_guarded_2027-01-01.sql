-- ============================================================================
-- حدود دخول/استرداد + حفظ دليل البلاغ + تشديد grants — SQL محروس
-- الحالة: مسودة PR فقط. لا يُنفَّذ على الإنتاج قبل:
--   (أ) تشغيل docs/launch/auth-limits-live-audit.sql وحفظ ناتجه ومراجعته،
--   (ب) تأكيد توقيعات الدوال الحية وعقد الإرجاع (raise أم json error)،
--   (ج) موافقة أثير الصريحة على كل خطوة من الخطوات الثلاث أدناه منفصلة.
-- كل خطوة معاملة مستقلة وتتوقف (raise) عند أي عدم تطابق — لا تخمين.
-- لا أسرار في هذا الملف.
--
-- حقيقة تقنية حاكمة: عدّ محاولة فاشلة داخل نفس معاملة Postgres يتراجع
-- إذا رفعت الدالة الأصلية استثناءً. لذلك لا يدّعي هذا الملف أن لفّ
-- iq_enter/iq_recover داخل DB وحده يوقف التخمين. التصميم هنا:
--   خطوة A: جدول عدّاد + دالتا حالة/تسجيل لـ service_role فقط، يستدعيهما
--           iq-api Worker قبل/بعد التمرير فيثبت العدّ مهما كانت نتيجة DB.
--           لكنه قابل للتجاوز بالاتصال المباشر بـ PostgREST بمفتاح anon
--           ما دامت iq_enter/iq_recover قابلة لتنفيذ anon؛ إغلاق التجاوز
--           قرار منفصل (تقييد التنفيذ بـ service_role عبر Worker بقائمة
--           سماح صارمة، أو تغيير عقد الإرجاع) — راجع خطة الاختبار.
--   خطوة B: لقطة دليل البلاغ قبل حذف الرسالة (مستقلة عن FK الحالي).
--   خطوة C: grants — حفظ anon للإدارية الخمس صراحة ثم سحب public فقط،
--           وسحب الدوال الداخلية بعد إثبات عدم اعتماد سياسات RLS عليها.
--           لا يُنفَّذ p0ab_1_function_grants.sql كما هو: يسحب anon عن
--           الإدارة فيكسر اللوحة (الإدارة anon + x-iq-token + iq_is_admin).
-- ============================================================================


-- ============================ الخطوة A =====================================
-- عدّاد محاولات: مفتاح مُجزّأ (لا اسم/رقم خام)، نافذة منزلقة بسيطة، قفل مؤقت.
-- الحدود المقترحة للمراجعة (ليست قراراً منفذاً): دخول 10 فاشلة/15د ثم قفل 15د،
-- استرداد 5/ساعة ثم قفل ساعة، فحص كلمة سر 5/15د، حذف حساب 3/ساعة.
-- Worker يمرّر scope + مفتاحاً مجزأً من (المعرّف + IP) ومن المعرّف وحده معاً.
begin;
select pg_advisory_xact_lock(hashtext('iq_auth_limits_step_a'));

create table if not exists public.iq_auth_attempts (
  scope        text not null check (scope in ('enter','recover','check_password','delete_account')),
  key_hash     text not null check (key_hash ~ '^[0-9a-f]{64}$'),
  fail_count   integer not null default 0 check (fail_count >= 0),
  window_start timestamptz not null default now(),
  locked_until timestamptz,
  updated_at   timestamptz not null default now(),
  primary key (scope, key_hash)
);
alter table public.iq_auth_attempts enable row level security;
-- لا سياسات إطلاقاً + سحب كل صلاحية مباشرة: الوصول عبر الدالتين أدناه فقط.
revoke all on table public.iq_auth_attempts from public, anon, authenticated;

create or replace function public.iq_auth_limit_status(p_scope text, p_key_hash text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  r public.iq_auth_attempts%rowtype;
  v_max integer; v_window interval;
begin
  if p_scope not in ('enter','recover','check_password','delete_account')
     or p_key_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'bad_limit_key';
  end if;
  select * into r from public.iq_auth_attempts
   where scope = p_scope and key_hash = p_key_hash;
  if not found or r.locked_until is null or r.locked_until <= now() then
    return jsonb_build_object('locked', false);
  end if;
  return jsonb_build_object('locked', true,
    'retry_after_seconds', ceil(extract(epoch from (r.locked_until - now())))::int);
end $$;

create or replace function public.iq_auth_attempt_record(
  p_scope text, p_key_hash text, p_success boolean)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_max integer; v_window interval; v_lock interval;
  r public.iq_auth_attempts%rowtype;
begin
  if p_scope not in ('enter','recover','check_password','delete_account')
     or p_key_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'bad_limit_key';
  end if;
  case p_scope
    when 'enter'          then v_max := 10; v_window := interval '15 minutes'; v_lock := interval '15 minutes';
    when 'recover'        then v_max := 5;  v_window := interval '1 hour';     v_lock := interval '1 hour';
    when 'check_password' then v_max := 5;  v_window := interval '15 minutes'; v_lock := interval '15 minutes';
    else                       v_max := 3;  v_window := interval '1 hour';     v_lock := interval '1 hour';
  end case;

  if p_success then
    delete from public.iq_auth_attempts where scope = p_scope and key_hash = p_key_hash;
    return jsonb_build_object('locked', false, 'fail_count', 0);
  end if;

  insert into public.iq_auth_attempts(scope, key_hash, fail_count, window_start, updated_at)
  values (p_scope, p_key_hash, 1, now(), now())
  on conflict (scope, key_hash) do update
    set fail_count = case when public.iq_auth_attempts.window_start < now() - v_window
                          then 1 else public.iq_auth_attempts.fail_count + 1 end,
        window_start = case when public.iq_auth_attempts.window_start < now() - v_window
                            then now() else public.iq_auth_attempts.window_start end,
        updated_at = now()
  returning * into r;

  if r.fail_count >= v_max then
    update public.iq_auth_attempts
       set locked_until = now() + v_lock, updated_at = now()
     where scope = p_scope and key_hash = p_key_hash
    returning * into r;
  end if;
  return jsonb_build_object('locked', r.locked_until is not null and r.locked_until > now(),
                            'fail_count', r.fail_count);
end $$;

revoke execute on function public.iq_auth_limit_status(text, text)
  from public, anon, authenticated;
revoke execute on function public.iq_auth_attempt_record(text, text, boolean)
  from public, anon, authenticated;
grant execute on function public.iq_auth_limit_status(text, text) to service_role;
grant execute on function public.iq_auth_attempt_record(text, text, boolean) to service_role;

-- تحقق داخل المعاملة: anon لا يصل للجدول ولا للدالتين، service_role يصل للدالتين.
do $$
begin
  if has_table_privilege('anon','public.iq_auth_attempts','select')
     or has_function_privilege('anon','public.iq_auth_limit_status(text,text)','execute')
     or has_function_privilege('anon','public.iq_auth_attempt_record(text,text,boolean)','execute') then
    raise exception 'step_a_anon_leak';
  end if;
  if not has_function_privilege('service_role','public.iq_auth_attempt_record(text,text,boolean)','execute') then
    raise exception 'step_a_service_role_missing';
  end if;
end $$;
commit;


-- ============================ الخطوة B =====================================
-- دليل البلاغ بعد حذف الرسالة: لقطة jsonb كاملة لصف الرسالة تُحفظ في البلاغ
-- قبل الحذف، ويُصفَّر message_id ويُعلَّم message_deleted. يعمل مهما كان FK
-- الحالي (CASCADE/SET NULL/NO ACTION) لأن الزناد BEFORE DELETE.
-- يتوقف إن غابت الأعمدة المتوقعة — عندها يُراجع التدقيق الحي أولاً.
begin;
select pg_advisory_xact_lock(hashtext('iq_auth_limits_step_b'));

do $$
begin
  if to_regclass('public.iq_reports') is null or to_regclass('public.iq_messages') is null then
    raise exception 'step_b_missing_table';
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema='public' and table_name='iq_reports'
                   and column_name='message_id') then
    raise exception 'step_b_no_message_id_column';
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema='public' and table_name='iq_messages'
                   and column_name='id') then
    raise exception 'step_b_no_message_pk_id';
  end if;
  if exists (select 1 from information_schema.columns
             where table_schema='public' and table_name='iq_reports'
               and column_name='message_id' and is_nullable = 'NO') then
    raise exception 'step_b_message_id_not_nullable';
  end if;
end $$;

alter table public.iq_reports
  add column if not exists message_snapshot jsonb,
  add column if not exists message_deleted boolean not null default false,
  add column if not exists message_deleted_at timestamptz;

-- تعبئة اللقطات للبلاغات القائمة التي ما زالت رسائلها موجودة (idempotent).
update public.iq_reports r
   set message_snapshot = to_jsonb(m)
  from public.iq_messages m
 where r.message_id = m.id and r.message_snapshot is null;

create or replace function public.iq_reports_preserve_on_message_delete()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.iq_reports
     set message_snapshot = coalesce(message_snapshot, to_jsonb(old)),
         message_deleted = true,
         message_deleted_at = coalesce(message_deleted_at, now()),
         message_id = null
   where message_id = old.id;
  return old;
end $$;
revoke execute on function public.iq_reports_preserve_on_message_delete()
  from public, anon, authenticated;

drop trigger if exists iq_reports_preserve_on_message_delete on public.iq_messages;
create trigger iq_reports_preserve_on_message_delete
  before delete on public.iq_messages
  for each row execute function public.iq_reports_preserve_on_message_delete();
commit;
-- ملاحظة عرض: iq_list_reports الحية قد لا تُظهر message_snapshot بعد؛
-- إظهارها في لوحة الإدارة تعديل منفصل بعد استخراج تعريفها الحي،
-- والدليل محفوظ في DB من لحظة هذه الخطوة حتى قبل تعديل العرض.


-- ============================ الخطوة C =====================================
-- grants: (1) تثبيت anon للإدارية الخمس ثم سحب public عنها فقط والتحقق أن
-- anon باقٍ. (2) سحب التنفيذ الخارجي عن الدوال الداخلية/الزناد المرشحة،
-- بشرط ألا تعتمد عليها أي سياسة RLS وألا تكون overloads متعددة.
-- لا مساس بـ iq_enter/iq_recover/iq_check_password/iq_delete_account هنا:
-- تقييدها قرار معماري منفصل (انظر خطة الاختبار) لا خطوة grants عابرة.
begin;
select pg_advisory_xact_lock(hashtext('iq_auth_limits_step_c'));

do $$
declare r record; n integer;
begin
  -- الإدارية الخمس: وجود وحيد لكل اسم، منح anon صريح، ثم سحب public.
  for r in
    select p.oid, p.proname, p.oid::regprocedure as sig
    from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
    where ns.nspname = 'public'
      and p.proname in ('iq_admin_broadcast','iq_admin_send',
                        'iq_admin_list_signups','iq_list_reports','iq_report_action')
  loop
    select count(*) into n from pg_proc
     where pronamespace = 'public'::regnamespace and proname = r.proname;
    if n <> 1 then raise exception 'step_c_admin_overload_%', r.proname; end if;
    execute format('grant execute on function %s to anon', r.sig);
    execute format('revoke execute on function %s from public', r.sig);
    if not has_function_privilege('anon', r.oid, 'execute') then
      raise exception 'step_c_admin_anon_broken_%', r.proname;
    end if;
  end loop;
  select count(*) into n from pg_proc
   where pronamespace = 'public'::regnamespace
     and proname in ('iq_admin_broadcast','iq_admin_send',
                     'iq_admin_list_signups','iq_list_reports','iq_report_action');
  if n <> 5 then raise exception 'step_c_admin_count_%', n; end if;

  -- الداخلية: توقف إن اعتمدت عليها سياسة RLS.
  if exists (
    select 1 from pg_policies
    where schemaname in ('public','storage')
      and (coalesce(qual,'') || coalesce(with_check,'')) ~
          '(iq_call_notify|iq_push_notify|iq_gen_number|iq_new_session|iq_can_read_file_as)'
  ) then
    raise exception 'step_c_policy_depends_on_internal';
  end if;

  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
    where ns.nspname = 'public'
      and p.proname in ('iq_call_notify','iq_push_notify','iq_gen_number',
                        'iq_new_session','iq_can_read_file_as')
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.sig);
  end loop;
end $$;

-- تحقق أخير قبل commit: الإدارة anon=true، الداخلية anon/auth=false.
select p.proname,
       has_function_privilege('anon', p.oid, 'execute') as anon_can,
       has_function_privilege('authenticated', p.oid, 'execute') as auth_can,
       has_function_privilege('public', p.oid, 'execute') as public_can
from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
where ns.nspname = 'public'
  and p.proname in ('iq_admin_broadcast','iq_admin_send','iq_admin_list_signups',
                    'iq_list_reports','iq_report_action',
                    'iq_call_notify','iq_push_notify','iq_gen_number',
                    'iq_new_session','iq_can_read_file_as')
order by p.proname;
commit;
