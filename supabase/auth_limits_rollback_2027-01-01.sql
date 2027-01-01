-- تراجع خطوات auth_limits_guarded_2027-01-01.sql — كل خطوة مستقلة.
-- لا يُنفَّذ إلا بقرار أثير. لا أسرار هنا.
-- تنبيه: تراجع B لا يحذف أعمدة اللقطة ولا الدليل المحفوظ عمداً؛
-- حذف الدليل قرار منفصل صريح، والزناد وحده هو ما يُزال هنا.

-- تراجع C: إعادة public للإدارية الخمس (anon يبقى ممنوحاً كما قبل/بعد)،
-- وإعادة تنفيذ الداخلية لـ anon/authenticated كما كان قبل التشديد.
begin;
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
    where ns.nspname = 'public'
      and p.proname in ('iq_admin_broadcast','iq_admin_send',
                        'iq_admin_list_signups','iq_list_reports','iq_report_action')
  loop
    execute format('grant execute on function %s to public', r.sig);
    execute format('grant execute on function %s to anon', r.sig);
  end loop;
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
    where ns.nspname = 'public'
      and p.proname in ('iq_call_notify','iq_push_notify','iq_gen_number',
                        'iq_new_session','iq_can_read_file_as')
  loop
    execute format('grant execute on function %s to anon, authenticated', r.sig);
  end loop;
end $$;
commit;

-- تراجع B: إزالة الزناد والدالة فقط؛ الأعمدة واللقطات تبقى.
begin;
drop trigger if exists iq_reports_preserve_on_message_delete on public.iq_messages;
drop function if exists public.iq_reports_preserve_on_message_delete();
commit;

-- تراجع A: حذف دالتي العدّاد وجدوله (يُفقد عدّ المحاولات الحالي فقط).
begin;
drop function if exists public.iq_auth_limit_status(text, text);
drop function if exists public.iq_auth_attempt_record(text, text, boolean);
drop table if exists public.iq_auth_attempts;
commit;
