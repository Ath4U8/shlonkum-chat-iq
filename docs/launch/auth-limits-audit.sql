-- تدقيق قراءة فقط لتعريفات الإنتاج الحية — للمراجعة فقط.
-- لا يُنفَّذ دون موافقة أثير الصريحة. لا يحتوي أي كتابة.
select proname, pg_get_functiondef(oid) as definition
from pg_proc
where pronamespace = 'public'::regnamespace
  and proname in ('iq_enter','iq_recover','iq_check_password',
                  'iq_delete_account','iq_make_recovery_key')
order by proname;

select tablename, rowsecurity
from pg_tables
where schemaname = 'public'
order by tablename;
