# Worker iq-push — النسخة المحصّنة (P0-A)

هذا هو كود Worker الإشعارات الحي (Cloudflare) محفوظاً في المستودع لأول مرة،
مع تحصينات P0-A. **لا قيم سرية في هذا المجلد — أسماء متغيرات فقط.**

## متغيرات البيئة (تُضبط في لوحة Cloudflare ولا تُشارك أبداً)

| المتغير | الغرض |
|---|---|
| `SUPABASE_URL` | رابط مشروع Supabase |
| `SUPABASE_KEY` | المفتاح العام (publishable) |
| `SUPABASE_SERVICE_KEY` | مفتاح service_role — ضروري لخطوة «إعادة جلب الصف قبل FCM» (يُضبط من لوحة Supabase مباشرة، لا يُرسل في المحادثة) |
| `FIREBASE_SERVICE_ACCOUNT` | حساب خدمة FCM بصيغة JSON |
| `WEBHOOK_SECRET` | السر القديم — يُحذف نهائياً بعد انتهاء التدوير |
| `WEBHOOK_SECRET_V2` | السر الجديد (نفس قيمة Vault باسم `iq_push_webhook_v2`) |

## الترتيب الآمن للنشر (expand-and-contract)

1. تنفيذ `supabase/p0ab_2_webhook_vault.sql` قسم 1 (إنشاء السر في Vault؛ القيمة تُولَّد داخل قاعدة البيانات).
2. قراءة قيمة السر الجديد من لوحة Supabase (شاشة المالك فقط) وضبطها كـ `WEBHOOK_SECRET_V2` في Cloudflare، وضبط `SUPABASE_SERVICE_KEY`.
3. نشر هذا الكود (يقبل السرين معاً) — الإشعارات تستمر بالسر القديم.
4. تنفيذ قسم 2 من `p0ab_2_webhook_vault.sql` (تحويل دالتي الزناد إلى Vault).
5. اختبار: رسالة → إشعار، مكالمة → إشعار.
6. حذف `WEBHOOK_SECRET` القديم من Cloudflare وإعادة نشر — القيمة المحروقة تموت نهائياً.
7. تنفيذ `supabase/p0ab_1_function_grants.sql` (مستقل، أي وقت بعد الخطوة 5).

## خطة التراجع

- Worker: Cloudflare → Deployments → Rollback للنسخة السابقة.
- الدوال: تعريفاتهما القديمة في `supabase/production_functions_backup.sql`.
- إذا فشل «إعادة الجلب» لسبب مؤقت بدون `SUPABASE_SERVICE_KEY` مضبوط، يتخطاه الـWorker
  (سجل `skipped: row_not_found` يظهر فقط عند ضبط المفتاح).

## حدود موثقة (best-effort)

- حد المعدل ومنع التكرار في ذاكرة العزلة: تقريبي بين عزل Cloudflare المختلفة.
- فحص الحظر عند المكالمات يتم حالياً على مستوى قاعدة البيانات (PR الفئة E لاحقاً) وليس في الـWorker.
