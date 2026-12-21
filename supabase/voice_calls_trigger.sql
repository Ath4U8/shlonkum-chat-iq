-- زناد الإشعارات للمكالمات: عند إنشاء مكالمة جديدة يخبر Worker iq-push
-- (نفس آلية إشعارات الرسائل الموجودة)
-- شغّله مرة واحدة بعد voice_calls.sql
--
-- P0-A: القيمة الصريحة لـ X-Webhook-Secret أُزيلت من هذا الملف (كانت محروقة
-- في تاريخ Git). السر الآن يُدار عبر Supabase Vault بالاسم iq_push_webhook_v2.
-- النسخة الجاهزة للنشر موجودة في: supabase/p0ab_2_webhook_vault.sql
-- (لا يوجد في هذا الملف أي قيمة سرية).

create or replace function public.iq_call_notify()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
declare
  v_secret text;
begin
  select decrypted_secret into v_secret
    from vault.decrypted_secrets
   where name = 'iq_push_webhook_v2'
   limit 1;
  if v_secret is null or v_secret = '' then
    raise warning 'call notify skipped: webhook secret not found in vault';
    return new;
  end if;
  begin
    perform net.http_post(
      url := 'https://iq-push.a00072288.workers.dev/',
      headers := jsonb_build_object(
                   'Content-Type', 'application/json',
                   'X-Webhook-Secret', v_secret
                 ),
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
