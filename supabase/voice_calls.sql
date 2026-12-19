-- جدول المكالمات الصوتية (الإشارات: رنين/قبول/SDP/ICE)
-- شغّله مرة واحدة في Supabase SQL Editor قبل استخدام المكالمات

create table if not exists public.iq_calls (
  id uuid primary key default gen_random_uuid(),
  caller text not null,
  callee text not null,
  channel text not null,
  status text not null default 'ringing',
  offer text,
  answer text,
  caller_ice jsonb not null default '[]'::jsonb,
  callee_ice jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists iq_calls_callee_status_idx
  on public.iq_calls (callee, status, created_at desc);
create index if not exists iq_calls_caller_idx
  on public.iq_calls (caller, created_at desc);

alter table public.iq_calls enable row level security;

-- القراءة: طرفا المكالمة فقط
drop policy if exists iq_call_select on public.iq_calls;
create policy iq_call_select on public.iq_calls for select to anon, authenticated
  using (caller = iq_me() or callee = iq_me());

-- الإنشاء: المتصل هو "أنا" والمستقبل رقم صحيح موجود ومختلف عني
drop policy if exists iq_call_insert on public.iq_calls;
create policy iq_call_insert on public.iq_calls for insert to anon, authenticated
  with check (
    caller = iq_me()
    and callee <> iq_me()
    and exists (select 1 from iq_profiles p where p.personal_number = iq_calls.callee)
  );

-- التحديث: طرفا المكالمة فقط
drop policy if exists iq_call_update on public.iq_calls;
create policy iq_call_update on public.iq_calls for update to anon, authenticated
  using (caller = iq_me() or callee = iq_me())
  with check (caller = iq_me() or callee = iq_me());

-- الحذف: طرفا المكالمة فقط (لتنظيف المكالمات القديمة)
drop policy if exists iq_call_delete on public.iq_calls;
create policy iq_call_delete on public.iq_calls for delete to anon, authenticated
  using (caller = iq_me() or callee = iq_me());

-- حماية: المستقبل لا يستطيع تغيير offer، والمتصل لا يستطيع تغيير answer
-- (طبقة ثانية اختيارية — المحرك في التطبيق لا يعدل إلا حقوله)
