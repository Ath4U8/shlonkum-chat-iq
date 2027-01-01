-- ============================================================================
-- تدقيق قراءة فقط لتعريفات الإنتاج الحية (Supabase: shlonkum-chat-iq-eu)
-- الغرض: تثبيت الحقيقة قبل أي تعديل حدود دخول/استرداد/بلاغات/grants.
-- لا كتابة هنا إطلاقاً. شغّله في SQL Editor واحفظ الناتج كاملاً في المستودع.
-- النسخة الاحتياطية القديمة production_functions_backup.sql لا تُعتمد.
-- لا أسرار في هذا الملف؛ لا تلصق أي قيمة سرية في الناتج المحفوظ.
-- ============================================================================

-- (1) تعريفات الدوال المعنية كاملة + بصمة + خصائص الأمان + ACL الخام
select p.proname,
       p.oid::regprocedure as signature,
       md5(pg_get_functiondef(p.oid)) as def_md5,
       p.prosecdef as security_definer,
       p.proconfig as config_search_path_etc,
       p.proacl as acl_raw,
       pg_get_functiondef(p.oid) as definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('iq_enter','iq_recover','iq_check_password',
                    'iq_delete_account','iq_make_recovery_key','iq_me',
                    'iq_is_admin','iq_report','iq_list_reports',
                    'iq_report_action','iq_new_session','iq_gen_number')
order by p.proname, signature;

-- (2) عدد الـ overloads لكل اسم (أي عدد != 1 يوقف الـ migration المحروسة)
select proname, count(*) as overloads
from pg_proc
where pronamespace = 'public'::regnamespace and proname like 'iq\_%'
group by proname order by proname;

-- (3) صلاحيات EXECUTE الفعلية لكل دوال iq_* (anon/authenticated/public/service_role)
select p.proname,
       p.oid::regprocedure as signature,
       has_function_privilege('anon', p.oid, 'execute') as anon_can,
       has_function_privilege('authenticated', p.oid, 'execute') as auth_can,
       has_function_privilege('public', p.oid, 'execute') as public_can,
       has_function_privilege('service_role', p.oid, 'execute') as service_can
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname like 'iq\_%'
order by p.proname, signature;

-- (4) الجداول: RLS مفعّل؟ مفروض على المالك؟ + صلاحيات الجدول المباشرة
select t.tablename, t.rowsecurity as rls_enabled, c.relforcerowsecurity as rls_forced,
       has_table_privilege('anon', 'public.' || quote_ident(t.tablename), 'select') as anon_select,
       has_table_privilege('anon', 'public.' || quote_ident(t.tablename), 'insert') as anon_insert,
       has_table_privilege('anon', 'public.' || quote_ident(t.tablename), 'update') as anon_update,
       has_table_privilege('anon', 'public.' || quote_ident(t.tablename), 'delete') as anon_delete,
       has_table_privilege('authenticated', 'public.' || quote_ident(t.tablename), 'select') as auth_select,
       has_table_privilege('authenticated', 'public.' || quote_ident(t.tablename), 'insert') as auth_insert,
       has_table_privilege('authenticated', 'public.' || quote_ident(t.tablename), 'update') as auth_update,
       has_table_privilege('authenticated', 'public.' || quote_ident(t.tablename), 'delete') as auth_delete
from pg_tables t
join pg_class c on c.relname = t.tablename
join pg_namespace n on n.oid = c.relnamespace and n.nspname = t.schemaname
where t.schemaname = 'public'
order by t.tablename;

-- (5) كل سياسات RLS (public + storage) بنصها الكامل
select schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
from pg_policies
where schemaname in ('public','storage')
order by schemaname, tablename, policyname;

-- (6) أعمدة البلاغات والرسائل والملفات (أسماء/أنواع/قابلية NULL/افتراضي)
select table_name, column_name, data_type, udt_name, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
  and table_name in ('iq_reports','iq_messages','iq_profiles')
order by table_name, ordinal_position;

-- (7) المفاتيح الخارجية حول البلاغات/الرسائل: ماذا يحدث عند حذف الرسالة؟
--     confdeltype: a=NO ACTION, r=RESTRICT, c=CASCADE, n=SET NULL, d=SET DEFAULT
select con.conname, src.relname as from_table, att.attname as from_column,
       dst.relname as to_table, con.confdeltype as on_delete_code,
       pg_get_constraintdef(con.oid) as definition
from pg_constraint con
join pg_class src on src.oid = con.conrelid
join pg_class dst on dst.oid = con.confrelid
join pg_namespace n on n.oid = src.relnamespace
left join pg_attribute att on att.attrelid = src.oid and att.attnum = any (con.conkey)
where con.contype = 'f' and n.nspname = 'public'
  and (src.relname in ('iq_reports','iq_messages') or dst.relname in ('iq_reports','iq_messages','iq_profiles'))
order by src.relname, con.conname;

-- (8) الزنادات على الرسائل/البلاغات + تعريفاتها
select t.tgname, c.relname as table_name, pg_get_triggerdef(t.oid) as definition,
       p.proname as trigger_function, pg_get_functiondef(p.oid) as function_definition
from pg_trigger t
join pg_class c on c.oid = t.tgrelid
join pg_namespace n on n.oid = c.relnamespace
join pg_proc p on p.oid = t.tgfoid
where n.nspname = 'public' and not t.tgisinternal
  and c.relname in ('iq_messages','iq_reports')
order by c.relname, t.tgname;

-- (9) هل تعتمد سياسات RLS على الدوال الداخلية المرشحة للسحب؟
--     أي صف هنا = لا تسحب EXECUTE عن تلك الدالة قبل فهم الاعتماد.
select schemaname, tablename, policyname, cmd
from pg_policies
where schemaname in ('public','storage')
  and (coalesce(qual,'') || coalesce(with_check,'')) ~
      '(iq_call_notify|iq_push_notify|iq_gen_number|iq_new_session|iq_can_read_file_as)'
order by schemaname, tablename, policyname;

-- (10) امتدادات متاحة (pgcrypto/dblink/pg_background تؤثر على خيارات العدّ)
select extname, extversion from pg_extension order by extname;

-- (11) حالة البلاغات الحالية مجمّعة (أعداد فقط، بدون محتوى أو أرقام أشخاص)
select coalesce(to_jsonb(r) ->> 'status','(null)') as status,
       count(*) as reports,
       count(*) filter (where to_jsonb(r) ->> 'message_id' is null) as without_message_id
from public.iq_reports r
group by 1 order by 1;
