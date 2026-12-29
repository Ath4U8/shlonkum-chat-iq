-- ============================================================================
-- e2ee_phase1_user_keys.sql  —  المرحلة 1 من E2EE الوسائط (كود فقط — غير منفّذ)
-- ----------------------------------------------------------------------------
-- الهدف: جدول يخزّن المفاتيح العامة لأجهزة المستخدمين حتى يستطيع المرسل
-- تغليف مفتاح الملف (DEK) لكل جهاز مستقبِل.
--
-- مبادئ ثابتة:
--  * المفتاح الخاص لا يغادر الجهاز أبداً — يُخزَّن هنا المفتاح العام فقط.
--  * لا أسرار في هذا الملف ولا في أي مكالمة/PR — أسماء فقط.
--  * idempotent: يمكن تنفيذه أكثر من مرة بأمان.
--  * لم يُنفَّذ على الإنتاج بعد — يحتاج موافقة أثير الصريحة لكل خطوة.
-- ============================================================================

-- ---------------------------------------------------------------- الجدول ----
create table if not exists public.iq_user_keys (
  id              bigint generated always as identity primary key,
  personal_number text        not null,
  device_id       text        not null,
  device_name     text,
  public_key      text        not null, -- base64 لمفتاح X25519 العام (32 بايت)
  key_version     int         not null default 1,
  created_at      timestamptz not null default now(),
  revoked_at      timestamptz,
  last_seen_at    timestamptz,
  -- صيغة الرقم الشخصي: 0720 + 8 أرقام، أو 9 أرقام قديمة (توافق)
  constraint iq_user_keys_pn_format check (personal_number ~ '^(0720[0-9]{8}|[0-9]{9})$'),
  constraint iq_user_keys_device_unique unique (personal_number, device_id)
);

-- ----------------------------------------------------------------- الفهارس --
create index if not exists iq_user_keys_pn_idx
  on public.iq_user_keys (personal_number)
  where revoked_at is null;

-- -------------------------------------------------------------------- RLS ---
alter table public.iq_user_keys enable row level security;

drop policy if exists iq_user_keys_insert_own on public.iq_user_keys;
create policy iq_user_keys_insert_own
  on public.iq_user_keys for insert
  to authenticated
  with check (personal_number = iq_me());

-- المفاتيح العامة ليست سراً: أي جلسة مسجلة يحتاجها ليجد مفاتيح أجهزة المستقبل.
drop policy if exists iq_user_keys_select_sessions on public.iq_user_keys;
create policy iq_user_keys_select_sessions
  on public.iq_user_keys for select
  to authenticated
  using (iq_me() is not null);

drop policy if exists iq_user_keys_update_own on public.iq_user_keys;
create policy iq_user_keys_update_own
  on public.iq_user_keys for update
  to authenticated
  using (personal_number = iq_me())
  with check (personal_number = iq_me());

-- --------------------------------------------------- تقييد أعمدة التحديث ----
-- الجلسة المسجلة تُحدّث أعمدة جهازها فقط: revoked_at / last_seen_at / device_name.
-- لا يمكن تغيير personal_number / public_key / device_id بعد الإدراج.
revoke update on table public.iq_user_keys from authenticated;
grant update (revoked_at, last_seen_at, device_name)
  on table public.iq_user_keys to authenticated;

-- ملاحظة أمنية: تقييد الأعمدة هنا يمنع الجلسة العادية من استبدال مفتاح جهاز
-- آخر بصمت (نقطة كنوش). استبدال مفتاح الجهاز نفسه يكون فقط بحذف الصف
-- (policy حذف خاصة بالمالك) وإعادة إدراجه — ويظهر ذلك للطرف الآخر عبر
-- تنبيه تغيّر المفتاح (خارج نطاق هذا الملف — مرحلة لاحقة).

drop policy if exists iq_user_keys_delete_own on public.iq_user_keys;
create policy iq_user_keys_delete_own
  on public.iq_user_keys for delete
  to authenticated
  using (personal_number = iq_me() and device_id = coalesce(current_setting('iq.device_id', true), device_id));

-- ============================================================================
-- نهاية الملف — لا يوجد أي سر أو قيمة حساسة هنا.
-- خطوات ما بعد الموافقة (بترتيب): تنفيذ الملف → فحص بأن session مسجلة تستطيع
-- إدراج مفتاح جهازها فقط → إبلاغ كنوش لربط تسجيل الجهاز في التطبيق.
-- ============================================================================
