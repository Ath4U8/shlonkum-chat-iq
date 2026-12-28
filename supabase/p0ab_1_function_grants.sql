-- ============================================================================
-- P0-B1: تشديد صلاحيات EXECUTE لدوال iq_*
-- الفرع: vibe/p0-webhook-grants-c42b20 (من main عند 947b8f3)
-- لا يُنفَّذ على الإنتاج إلا بعد موافقة صريحة من المالك وبعد نشر Worker المحدَّث.
--
-- الأدلة (فحص إنتاجي قراءة فقط، بتاريخ الفحص):
--   anon + authenticated يستطيعون تنفيذ بالاسم:
--     iq_admin_broadcast, iq_admin_send, iq_admin_list_signups,
--     iq_list_reports, iq_report_action  (محمية داخلياً بـ iq_is_admin فقط)
--     iq_call_notify (دالة زناد - يجب ألا تكون قابلة للاستدعاء الخارجي إطلاقاً)
--   غير قابلة للتنفيذ خارجياً حالياً (نثبّت الحالة بصيغة صريحة):
--     iq_new_session, iq_can_read_file_as, iq_push_notify
--
-- ملاحظة توافق مهمة: الدوال الإدارية محمية داخلياً بـ iq_is_admin()،
-- والمدير في هذا التطبيق مستخدم authenticated عادي. لذلك:
--   - نسحب EXECUTE من anon و public (إغلاق الوصول غير المسجل بالكامل).
--   - نبقي EXECUTE لـ authenticated حتى لا ينكسر لوحة الإدارة للمدير.
--   - دوال الزناد والداخلية: نسحب من الجميع (public/anon/authenticated)؛
--     الزناد نفسه يعمل بصلاحية المالك ولا يحتاج منح EXECUTE.
--
-- لا يوجد في هذا الملف أي قيمة سرية.
-- ============================================================================

-- (1) دوال داخلية / زناد: لا يجوز لأي دور خارجي تنفيذها
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as fn
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in (
        'iq_call_notify',
        'iq_push_notify',
        'iq_gen_number',
        'iq_new_session',
        'iq_can_read_file_as'
      )
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.fn);
    raise notice 'revoked all external execute: %', r.fn;
  end loop;
end $$;

-- (2) دوال إدارية: منع الوصول غير المسجل (anon)، إبقاء مسار المدير authenticated
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as fn
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in (
        'iq_admin_broadcast',
        'iq_admin_send',
        'iq_admin_list_signups',
        'iq_list_reports',
        'iq_report_action'
      )
  loop
    execute format('revoke execute on function %s from public, anon', r.fn);
    raise notice 'revoked anon execute: %', r.fn;
  end loop;
end $$;

-- ============================================================================
-- استعلامات تحقق (قراءة فقط) - شغّلها بعد التنفيذ والصق النتيجة:
--
-- select p.proname as fn,
--        bool_or(has_function_privilege('anon', p.oid, 'execute'))    as anon_can,
--        bool_or(has_function_privilege('authenticated', p.oid, 'execute')) as auth_can,
--        bool_or(has_function_privilege('public', p.oid, 'execute'))  as public_can
-- from pg_proc p
-- join pg_namespace n on n.oid = p.pronamespace
-- where n.nspname = 'public' and p.proname like 'iq\_%'
-- group by 1 order by 1;
--
-- المتوقع بعد التنفيذ:
--   iq_call_notify / iq_push_notify / iq_gen_number /
--   iq_new_session / iq_can_read_file_as  -> false/false/false
--   الدوال الإدارية الخمس                 -> false/true/false
--   iq_enter, iq_check_password, iq_recover, iq_delete_account,
--   iq_logout, iq_renew, iq_me            -> true/true/false (بدون تغيير)
-- ============================================================================
