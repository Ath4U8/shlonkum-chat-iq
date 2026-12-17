# توثيق كائنات خادم الإنتاج (Supabase Frankfurt)

> **الهدف:** حماية المشروع من ضياع كود الخادم. هذا الملف يسرد كل ما هو مثبَّت
> حياً في مشروع Supabase (`iavjvqdiuguexrimwptl`) والـ Worker، مع كود ما لدينا،
> واستعلامات استخراج ما لا لدينا.

---

## 1) ما هو محفوظ في المستودع فعلاً

| الملف | المحتوى |
|---|---|
| `supabase/games_security.sql` | جدولا أسرار الألعاب + 12 دالة security definer + منح الصلاحيات (القسم 8 منفَّذ حياً: revoke الكتابة على `iq_game_challenges` و `iq_game_moves`) |

## 2) الكائنات الحية غير المحفوظة في المستودع — يجب استخراجها

### أ) دوال RPC الأساسية (security definer)
- `iq_enter` — التسجيل/الدخول وإنشاء الجلسة وإصدار التوكن
- `iq_me` — يعيد الرقم الشخصي من ترويسة `x-iq-token`
- `iq_renew` — تجديد الجلسة
- `iq_logout` — إنهاء الجلسة
- `iq_make_recovery_key` — إنشاء مفتاح الاسترداد
- `iq_add_contact` — إضافة جهة اتصال بالرقم
- `iq_find_user` — البحث عن مستخدم بالرقم

### ب) الزناد الحامي للرسائل
- الدالة `iq_messages_guard()` + الزناد `iq_messages_guard` BEFORE UPDATE على `iq_messages`
  - الحقول الثابتة: sender_number, receiver_number, group_id, created_at, message_type, client_id
  - تعديل النص: للمرسل فقط، نص فقط، مرة واحدة (`old.edited_at is null`)، خلال 10 ثوانٍ
  - `is_read` = true للمرسل له فقط (المستقبِل)، `hidden_for_sender` = true للمرسل فقط

### ج) سياسات RLS الحية (مؤكدة بفحص pg_policies)

**iq_messages**
| السياسة | النوع | الشرط |
|---|---|---|
| iq_msg_select | SELECT | مشاركة الطرفين + ليس محظوراً |
| iq_msg_insert | INSERT | `sender_number = iq_me()` + مستقبل أو مجموعة صالحة |
| iq_msg_update | UPDATE | مSender أو مستقبل (مقيّدة فعلياً بالزناد أعلاه) |
| iq_msg_delete | DELETE | المرسل فقط |

**iq_groups** (بعد إصلاحنا)
| السياسة | الشرط |
|---|---|
| iq_grp_select | `creator_number = iq_me() or iq_in_group(id)` |
| iq_grp_insert | `creator_number = iq_me()` |
| iq_grp_update | `creator_number = iq_me()` |
| iq_grp_delete | `creator_number = iq_me()` |

**iq_group_members**
| السياسة | الشرط |
|---|---|
| iq_gm_select | `iq_in_group(group_id)` |
| iq_gm_insert | `iq_is_creator(group_id)` |
| iq_gm_delete | العضو نفسه أو منشئ المجموعة |

**iq_profiles**
| السياسة | الشرط |
|---|---|
| iq_prof_select | مفتوحة (حضور/إضافة بالرقم — قرار مؤجل) |
| iq_prof_update | `personal_number = iq_me()` |

**iq_questions** — RLS مفعّل، سياسة SELECT عامة فقط (`allow_public_read_iq_questions`)، الكتابة محجوبة.

### د) سياسات التخزين (storage.objects) — مؤكدة
| السياسة | النوع | الشرط |
|---|---|---|
| iq_upload_logged_in | INSERT | bucket in (iq-images, iq-files) + `iq_me() IS NOT NULL` |
| iq_select_own_files | SELECT | المالك فقط (`iq_owns_file`) |
| iq_delete_own_files | DELETE | المالك فقط |
| iq_media_insert | INSERT | bucket iq-media + `iq_me() IS NOT NULL` |
| iq_media_select | SELECT | `iq_can_read_file(bucket_id, name)` |
| iq_media_delete | DELETE | المالك أو المشرف (`iq_profiles.is_admin`) |

**الحافظات (storage.buckets)**
| الحافظة | عامة؟ | حد الحجم | الأنواع |
|---|---|---|---|
| iq-images | نعم | 10MB | jpeg, png |
| iq-files | نعم | 50MB | مستندات، صوت، فيديو، أرشيف |
| iq-media | لا | 50MB | صور/فيديو |

ملاحظة: دوال `iq_owns_file` و `iq_can_read_file` و `iq_in_group` و `iq_is_creator`
و `iq_is_blocked` حية أيضاً وتحتاج استخراجاً مع القسم (أ).

## 3) استعلامات استخراج النسخة الكاملة (شغّلها في SQL Editor واحفظ النتيجة هنا)

```sql
-- كل دوال iq_* بتعريفاتها الكاملة
select proname, pg_get_functiondef(oid)
from pg_proc
where pronamespace = 'public'::regnamespace
  and proname like 'iq_%';

-- كل السياسات
select schemaname, tablename, policyname, cmd, roles, qual, with_check
from pg_policies
where schemaname in ('public', 'storage')
order by tablename, policyname;

-- كل الزنادات وتعريفات دوالها
select event_object_table, trigger_name,
       pg_get_triggerdef(t.oid) as definition
from information_schema.triggers trg
join pg_trigger t on t.tgname = trg.trigger_name
where trg.trigger_schema = 'public' and not t.tgisinternal;

-- الجداول و RLS
select tablename, rowsecurity from pg_tables
where schemaname = 'public' order by tablename;
```

**التركيب عند الكوارث:** أعِد تنفيذ `games_security.sql` ثم ناتج الاستعلامات
أعلاه بالترتيب: الدوال → الزناد → السياسات → تفعيل RLS على الجداول.

## 4) البنية التحتية (Cloudflare)

| العنصر | الدور |
|---|---|
| Worker `iq-api` | وسيط REST حسب المفتاح العام + نقطة `/ai` للمساعد الذكي |
| Worker `iq-push` | إشعارات FCM |
| Worker `shlonkum-chat-iq-notify` | إشعارات إضافية |
| KV `AI_KV` | حصيفة أسئلة المساعد اليومية (10/يوم) |

أسرار الـ Worker (مثبَّتة، لا تُكتب هنا): `GROQ_API_KEY`, `AI_USAGE_HASH_SECRET`,
`SUPABASE_URL`, `SUPABASE_ANON_KEY`.

كود المساعد المطوَّر المرجعي: `cloudflare/ai-endpoint.js` + التعليمات في `cloudflare/README.md`.
