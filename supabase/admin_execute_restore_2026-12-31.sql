-- Restore EXECUTE for anon on the five admin RPCs only (2026-12-31).
-- The app runs as anon with a custom x-iq-token; each function checks
-- iq_is_admin() -> iq_me() internally (server-verified session hash),
-- so anon EXECUTE does not open them to the public key alone.
-- Verified live 2026-12-31: all five return 42501 for anon, i.e. the
-- grants file (or equivalent) was executed and broke the admin panel.
-- Do NOT run p0ab_1_function_grants.sql as-is; it revokes anon here.
-- Rollback: revoke execute on function ... from anon; (same five names)
begin;

do $$
declare
  r record;
begin
  for r in
    select p.oid::regprocedure as sig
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
    execute format('grant execute on function %s to anon', r.sig);
  end loop;
end $$;

-- Verification: expect has_execute = true for anon on all five.
select p.proname,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_execute,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as auth_execute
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
order by p.proname;

commit;
