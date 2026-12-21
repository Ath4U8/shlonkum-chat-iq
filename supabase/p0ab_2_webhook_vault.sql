-- ============================================================================
-- P0-A: تدوير سر Webhook ونقله إلى Supabase Vault
-- الفرع: vibe/p0-webhook-grants-c42b20 (من main عند 947b8f3)
--
-- السياق: القيمة القديمة للسر كانت مكتوبة صراحة في
--   supabase/voice_calls_trigger.sql و supabase/production_functions_backup.sql
--   ومضمنة في تاريخ Git (~36 كوميت). لذلك تعتبر محروقة والتدوير إلزامي.
--   لا تُكتب أي قيمة سرية في هذا الملف أو في المحادثة؛ القيمة الجديدة
--   تُولَّد داخل قاعدة البيانات نفسها ولا تُعرض أبداً.
--
-- خطوات النشر الفعلية (بالترتيب، كل خطوة بموافقة المالك):
--   1) نشر Worker iq-push المحدّث الذي يقبل السر القديم والجديد معاً
--      (فترة انتقال مزدوجة) - الكود في PR منفصل على نفس الفرع.
--   2) تنفيذ القسم 1 + 2 من هذا الملف (إنشاء السر في Vault + تحديث الدالتين).
--   3) اختبار: إرسال رسالة ومكالمة يجب أن يصلا إشعارهما.
--   4) تحديث Worker لقبول السر الجديد فقط (إبطال القديم نهائياً).
--   5) تنفيذ p0ab_1_function_grants.sql.
--
-- خطة التراجع: تعريفات الدالتين القديمة موجودة في
--   supabase/production_functions_backup.sql (السر فيها مستبدل بـ placeholder)،
--   ويمكن إرجاع Worker للنسخة السابقة من لوحة Cloudflare (Deployments).
-- ============================================================================

-- ---------------------------------------------------------------------------
-- القسم 1: إنشاء السر الجديد في Vault (idempotent - القيمة لا تُعرض أبداً)
-- ---------------------------------------------------------------------------
do $$
declare v_id uuid;
begin
  if exists (select 1 from vault.secrets where name = 'iq_push_webhook_v2') then
    raise notice 'secret iq_push_webhook_v2 exists already - nothing created';
  else
    insert into vault.secrets (secret, name)
    values (encode(gen_random_bytes(48), 'base64'), 'iq_push_webhook_v2')
    returning id into v_id;
    raise notice 'secret iq_push_webhook_v2 created (id %) - value hidden', v_id;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- القسم 2: تحديث دالتي الزناد لقراءة السر من Vault بدل القيمة الصريحة
-- ---------------------------------------------------------------------------
create or replace function public.iq_push_notify()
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
    raise warning 'push notify skipped: webhook secret not found in vault';
    return new;
  end if;
  begin
    perform net.http_post(
      url := 'https://iq-push.a00072288.workers.dev/',
      headers := jsonb_build_object(
                   'Content-Type', 'application/json',
                   'X-Webhook-Secret', v_secret
                 ),
      body := jsonb_build_object(
                'type', 'INSERT',
                'table', 'iq_messages',
                'schema', 'public',
                'record', to_jsonb(new)
              ),
      timeout_milliseconds := 5000
    );
  exception when others then
    raise warning 'push notify failed: %', sqlerrm;  -- لا نمنع حفظ الرسالة
  end;
  return new;
end $function$;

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
      body := jsonb_build_object(
                'type', 'INSERT',
                'table', 'iq_calls',
                'schema', 'public',
                'record', to_jsonb(new)
              ),
      timeout_milliseconds := 5000
    );
  exception when others then
    raise warning 'call notify failed: %', sqlerrm;
  end;
  return new;
end $function$;

-- ---------------------------------------------------------------------------
-- القسم 3: التحقق (قراءة فقط) - شغّله والصق النتيجة
-- ---------------------------------------------------------------------------
-- select name, length(decrypted_secret) as secret_len
-- from vault.decrypted_secrets where name = 'iq_push_webhook_v2';
-- المتوقع: صف واحد، secret_len حوالي 64، بلا أي قيمة ظاهرة.
--
-- select pg_get_triggerdef(oid) from pg_trigger
-- where tgname in ('iq_push','iq_call_notify_trg') and not tgisinternal;
-- المتوقع: الزنادان موجودان ومفعّلان كما كانا.
-- ============================================================================
