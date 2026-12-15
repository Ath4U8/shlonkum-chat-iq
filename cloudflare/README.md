# مساعد شلونكم الشخصي — تعليمات التركيب (Worker + Groq)

المساعد أداة داخل التطبيق وليست جهة اتصال (بدون رقم شخصي). سجل المحادثة يُحفظ محلياً على الجهاز فقط.

## 1) مفتاح Groq (مجاني)
1. افتح https://console.groq.com وأنشئ حساباً مجانياً.
2. من API Keys أنشئ مفتاحاً جديداً.
3. **لا ترسل المفتاح لأي أحد ولا تضعه في المستودع أو المحادثة.**

## 2) Cloudflare Worker
1. افتح لوحة Cloudflare > Workers > الـ Worker الحالي (`iq-api`).
2. Settings > Variables:
   - أضف **Secret** باسم `GROQ_API_KEY` وقيمته مفتاح Groq.
   - تأكد من وجود المتغيرين `SUPABASE_URL` و `SUPABASE_ANON_KEY` (نفس أسماء المتغيرات المستخدمة أصلاً في الـ Worker — إن كانت الأسماء مختلفة عدّلها في ملف `ai-endpoint.js`).
3. KV > Create Namespace (اسم أي، مثلاً `AI_KV`)، ثم من إعدادات الـ Worker: Settings > Variables > KV Namespace Bindings > أضف ربطاً باسم `AI_KV` إلى الـ namespace الجديد.
4. افتح كود الـ Worker (Edit code) والصق محتوى `ai-endpoint.js` **بجانب** الكود الحالي:
   - انسخ الثوابت والدوال (`handleAI`, `iqMe`, `jres`).
   - في بداية دالة `fetch` الموجودة أضف:
     ```js
     const url = new URL(request.url);
     if (url.pathname === '/ai' && request.method === 'POST') {
       return handleAI(request, env);
     }
     ```
5. Deploy.

## 3) ما يفعله ملف `ai-endpoint.js`
- `POST /ai` مع ترويسة `x-iq-token` (نفس توكن التطبيق) و `{question: "..."}`.
- يتحقق من الجلسة عبر Supabase RPC `iq_me` — المستخدم غير المسجل يُرفض.
- حصة **10 عملات يومياً** لكل رقم شخصي، تُخزَّن في KV بالمفتاح `usage_<رقم>_<تاريخ-بغداد>`، وتنتهي تلقائياً بعد يومين (expirationTtl).
- يرسل السؤال إلى Llama عبر Groq (`llama-3.3-70b-versatile`) مع توجيه عربي/عراقي ودود.
- يرجع `{reply, coins_left}` أو خطأ: `no_coins` (انتهت العملات)، `not_logged_in`، `bad_question`، `ai_unavailable`.

## 4) جانب التطبيق
جاهز في هذا الفرع: البطاقة الذهبية أعلى قائمة جهات الاتصال + شاشة المساعد مع عدّاد العملات والتاريخ المحلي. حتى يُركّب الـ Worker ستظهر رسالة "تعذر الاتصال بالمساعد" فقط، ولن يتأثر أي شيء آخر في التطبيق.
