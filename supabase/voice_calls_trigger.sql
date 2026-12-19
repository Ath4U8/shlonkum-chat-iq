-- زناد الإشعارات للمكالمات: عند انشاء مكالمة جديدة يخبر Worker iq-push
-- (نفس آلية اشعارات الرسائل الموجودة)
-- شغّله مرة واحدة بعد voice_calls.sql

create or replace function public.iq_call_notify()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
begin
  begin
    perform net.http_post(
      url := 'https://iq-push.a00072288.workers.dev/',
      headers := '{"Content-Type":"application/json","X-Webhook-Secret":"5Lu0nY953JxtMpes4YRP8kJaM313-KlgtXVOc3flSDD551Ka"}'::jsonb,
      body := jsonb_build_object('type', 'INSERT', 'table', 'iq_calls', 'schema', 'public', 'record', to_jsonb(new)),
      timeout_milliseconds := 5000
    );
  exception when others then
    raise warning 'call notify failed: %', sqlerrm;
  end;
  return new;
end $function$;

drop trigger if exists iq_call_notify_trg on public.iq_calls;
create trigger iq_call_notify_trg
  after insert on public.iq_calls
  for each row execute function public.iq_call_notify();
