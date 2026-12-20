# سياسة الخصوصية – شلونكم چات (نسخة محدّثة)

آخر تحديث: كانون الأول (ديسمبر) 2026 · المطور: Atheer Sami

## حالة النشر (ملاحظة داخلية — لا تُنسخ إلى الصفحة العامة)

- **آخر نسخة منشورة فعلياً على الموقع:** 15 كانون الأول (ديسمبر) 2026 (مستودع shlonkum-privacy / index.html).
- **هذه النسخة:** مقترحة بتاريخ 20 كانون الأول (ديسمبر) 2026 — **غير منشورة بعد**؛ لا يُدّعى نشرها حتى تُحدَّث صفحة index.html يدوياً وتُراجع النتيجة.
- **خطوات النشر:** فتح مستودع shlonkum-privacy في متصفح GitHub → تعديل index.html (أيقونة القلم) → لصق النص المحدَّث كاملاً → Commit changes (على main) → فتح صفحة الموقع والتحقق من التاريخ والأقسام الجديدة.
- هذا الملف مستقل تماماً عن الوثيقة التقنية الداخلية (docs/shlonkum_technical_doc.pdf) ولا يُنشر معها.

> هذه النسخة تحدّث السياسة المنشورة حالياً لتعكس: الرقم الشخصي من 12 رقماً (0720)،
> المكالمات الصوتية (WebRTC)، استخدام الميكروفون في المكالمات، وإشعارات المكالمات بملء الشاشة.
> بعد مراجعتها يمكن نسخ هذا الملف إلى صفحة سياسة الخصوصية المنشورة.

---

## العربية

توضح هذه الصفحة ما يجمعه تطبيق «شلونكم چات» من بيانات، ولماذا، وكيف تتحكم بها.
باستخدامك التطبيق فإنك توافق على ما ورد هنا.

### 1. البيانات التي نجمعها

- **بيانات الحساب:** الاسم الذي تختاره، ورقمك الشخصي المكوّن من 12 رقماً يبدأ بـ 0720
  (يُولَّد عشوائياً عند إنشاء الحساب)، وكلمة السر — تُخزَّن مشفرة بصيغة لا يمكن قراءتها.
- **مفتاح الاسترداد:** عند إنشاء حسابك يُعرض عليك مفتاح مرة واحدة لاسترداد الحساب
  إن نسيت كلمة السر. نحتفظ على الخادم ببصمة مشفرة منه فقط، ولا نستطيع رؤيته أو استرجاعه.
- **الملف الشخصي:** الحالة النصية وصورة الملف الشخصي، وحالة الاتصال وآخر ظهور.
- **المحتوى الذي ترسله:** الرسائل النصية والصور والملفات والمرفقات الصوتية والمرئية،
  في المحادثات الفردية والمجموعات.
- **الرسائل الصوتية:** إذا سجّلت رسالة صوتية يطلب التطبيق إذن الميكروفون، ولا يسجّل
  إلا أثناء ضغطك على زر التسجيل داخل المحادثة. يُرسل التسجيل إلى من تراسله ويُخزن
  مثل بقية المرفقات، ولا يُسجَّل شيء في الخلفية.
- **المكالمات الصوتية:** عند إجراء مكالمة يُطلب إذن الميكروفون ويعمل فقط طوال المكالمة.
  الصوت ينتقل مباشرة بين الهاتفين (WebRTC) ولا يُسجَّل ولا يُخزَّن على أي خادم.
  تُستخدم خوادم STUN من جوجل فقط لإنشاء الاتصال. ويُخزَّن على الخادم وصف المكالمة
  فقط (الطرفان والحالة ومدة الرنين) لإدارة حالة الاتصال والإشعارات.
- **الإشعارات:** رمز تسجيل الجهاز (FCM) لإرسال إشعارات الرسائل وإشعارات المكالمات
  الواردة، وقد تظهر إشعارات المكالمات بملء الشاشة على قناة إشعار مخصصة.
  الإشعارات لا تحوي نص الرسالة.
- **العلاقات والنشاط:** قائمة الأصدقاء، والمجموعات التي تنتمي إليها، وتحديات الألعاب
  وحركاتها، وقائمة من حظرتهم.
- **البلاغات:** عند إبلاغك عن مستخدم أو رسالة نحفظ سبب البلاغ ونص الرسالة المُبلَّغ عنها.
- **بيانات تقنية:** رمز جلسة الدخول — يُحفظ على هاتفك في تخزين مشفر بحماية نظام
  أندرويد والنسخ الاحتياطي التلقائي لبيانات التطبيق معطَّل — ورمز تسجيل الجهاز للإشعارات.
- **معرّف الجهاز:** عند إنشاء حساب جديد يرسل التطبيق معرّف أندرويد الخاص بهاتفك
  (Android ID). نحفظه على الخادم بعد تحويله إلى بصمة مشفرة (SHA-256) ولا نحفظ
  المعرّف الأصلي، ونستخدمه فقط لتحديد عدد الحسابات الجديدة لكل هاتف (3 حسابات)
  ولمنع إساءة الاستخدام.
- **المساعد الذكي 🤝:** عند محادثة «مساعد شلونكم الشخصي» تُرسل رسالتك عبر وسيط
  Cloudflare إلى خدمة ذكاء اصطناعي خارجية (Groq, Inc. — الولايات المتحدة) لتوليد الرد،
  ولا تُرسل إليها إلا نص رسالتك. سجل محادثات المساعد يُحفظ على هاتفك فقط ويُحذف
  تلقائياً بعد 24 ساعة ولا يُخزَّن على الخادم.
- **أدوات الخدمات:** الترجمة (ترسل النص إلى خدمة الترجمة من Google)، الطقس (ترسل
  الإحداثيات إلى Open-Meteo)، اسم المدينة (BigDataCloud)، وأسعار الصرف
  (open.er-api.com). لا نرسل إليها هويتك أو محادثاتك أو جهات اتصالك.
- **الإعلانات:** يعرض التطبيق إعلانات عبر Google AdMob، وقبل عرض الإعلانات قد تظهر
  نافذة موافقة (UMP) وتتيح لك تحديد خيارات الإعلانات، ويمكنك تغيير اختيارك في أي وقت.
- **الموقع الجغرافي:** يطلب التطبيق إذن الموقع فقط عند استخدامك أدوات الطقس أو اتجاه
  القبلة أو مواقيت الصلاة، أو عندما تختار أنت إرسال موقعك كرسالة إلى جهة اتصال.
  لا نُخزن موقعك على الخادم ولا نتتبعه في الخلفية. نحن لا نجمع جهات اتصال هاتفك.

### 2. كيف نستخدم البيانات

- لتشغيل التطبيق: تسجيل الدخول، إرسال واستقبال الرسائل، إجراء المكالمات الصوتية،
  عرض الأصدقاء والمجموعات والألعاب، واسترداد الحساب.
- لإرسال إشعارات الرسائل والمكالمات الواردة. الإشعارات لا تحتوي نص الرسالة.
- لحماية المستخدمين: مراجعة البلاغات، حظر الحسابات المسيئة، تحديد الحسابات لكل هاتف.
- لإخطار مدير التطبيق عند تسجيل مستخدم جديد (الاسم والرقم الشخصي وتاريخ التسجيل).
- لعرض وقياس الإعلانات. **نحن لا نبيع بياناتك.**

### 3. مكان تخزين البيانات

البيانات مخزنة على خوادم Supabase (قاعدة بيانات وتخزين ملفات) في فرانكفورت بألمانيا
(الاتحاد الأوروبي). تُستخدم Cloudflare لتوجيه الاتصالات، و Firebase لإيصال الإشعارات،
و Google AdMob للإعلانات، و Groq لمعالجة رسائل المساعد الذكي. جميع الاتصالات مشفرة (HTTPS).
الخطوط قد تُحمَّل عند الحاجة من Google Fonts.

### 4. حماية الرسائل والملفات والمكالمات

- الرسائل محمية بقواعد وصول على الخادم حتى لا يقرأ محادثاتك مستخدمون آخرون.
- الرسائل **ليست** مشفرة طرفاً إلى طرف؛ مدير الخدمة يصل إليها تقنياً عبر لوحة إدارة
  قاعدة البيانات، ولا يفعل ذلك إلا عند الضرورة (مراجعة بلاغ أو التزام قانوني).
- الصور والملفات تُخزن في روابط ويب: من يملك الرابط بالضبط يمكنه فتحها دون تسجيل دخول.
- **المكالمات الصوتية:** الصوت ينتقل مباشرة بين الهاتفين ولا يمر بأي خادم تابع لنا
  ولا يُسجَّل؛ لا يمكن لأحد (بما في ذلك مدير الخدمة) سماع محتوى المكالمة.

### 5. المحتوى والإبلاغ والحظر

يمكنك حظر أي مستخدم والإبلاغ عن أي مستخدم أو رسالة من داخل التطبيق. يراجع المشرف
البلاغات ويحق له إزالة المحتوى المخالف وحظر الحسابات المسيئة.

### 6. حذف الحساب والبيانات

يمكنك حذف حسابك في أي وقت من داخل التطبيق: الإعدادات ⚙ → حذف الحساب، ثم إدخال
كلمة السر للتأكيد. ويؤدي ذلك إلى حذف: حسابك وملفك الشخصي وكلمة السر ومفتاح
الاسترداد، والرسائل التي أرسلتها وقائمة أصدقائك وعضوياتك في المجموعات، والمجموعات
التي أنشأتها مع كل رسائلها، وتحديات ألعابك وقوائم الحظر وأجهزتك المسجلة للإشعارات.
قد تبقى الصور والملفات التي رفعتها في التخزين مدة محدودة بعد الحذف، ويمكنك طلب
إزالتها بمراسلتنا. إن لم تستطع الدخول إلى التطبيق راسلنا على البريد أدناه بعنوان
«طلب حذف حساب» مع اسمك المسجل ورقمك الشخصي.

### 7. الاحتفاظ بالبيانات

نحتفظ ببياناتك ما دام حسابك قائماً. سجلات محاولات الدخول وإنشاء الحسابات المؤقتة
تُحذف تلقائياً خلال يوم.

### 8. الأطفال

التطبيق غير موجَّه لمن هم دون 13 عاماً، ولا نجمع بيانات منهم عن علم.

### 9. حقوقك

يمكنك طلب نسخة من بياناتك أو تصحيحها أو حذفها بمراسلتنا على البريد أدناه.

### 10. التغييرات

قد نحدّث هذه الصفحة، وسيتغيّر تاريخ «آخر تحديث» في أعلاها عند ذلك.

### 11. التواصل

للاستفسارات أو طلبات الحذف أو الإبلاغ: **atheer.aljasem@gmail.com**

---

## English

### Privacy Policy – Shlonkom Chat (updated)

Last updated: December 2026 · Developer: Atheer Sami

This page explains what data the "Shlonkom Chat" app collects, why, and how you
control it. By using the app you agree to what is described here.

**1. Data we collect**

- **Account data:** the name you choose, your 12-digit personal number starting
  with 0720 (generated randomly when you create the account), and your password
  (stored only as a one-way hash).
- **Recovery key:** shown once at account creation; only a one-way hash is stored.
- **Profile:** status text, profile photo, online status and last-seen time.
- **Content you send:** text messages, images, files, and audio/video attachments.
- **Voice messages:** the microphone works only while you press the record button
  inside a chat; nothing is recorded in the background.
- **Voice calls:** when you make a call, the microphone permission is requested and
  works only during the call. Audio travels directly between the two phones (WebRTC)
  and is never recorded or stored on any server. Google STUN servers are used only
  to establish the connection. Only call metadata (participants, status, ring
  duration) is stored on the server for call state and notifications.
- **Notifications:** a device registration token (FCM) used to deliver message
  notifications and incoming-call notifications (which may appear full-screen on a
  dedicated channel). Notifications do not contain message text.
- **Relationships and activity:** friends list, groups, game challenges and moves,
  blocked users.
- **Reports:** reason and text of the reported message.
- **Technical data:** a login session token kept on your phone in Android-protected
  encrypted storage with automatic app-data backup disabled.
- **Device identifier:** Android ID stored on the server only as a SHA-256 hash,
  used solely to limit new accounts per phone (3) and prevent abuse.
- **AI assistant:** your message text is relayed via Cloudflare to an external AI
  service (Groq, Inc. — USA) to generate the reply; assistant history is stored on
  your phone only and deleted after 24 hours.
- **Service tools:** translation (Google), weather (Open-Meteo), city names
  (BigDataCloud), exchange rates (open.er-api.com) — identity, chats and contacts
  are never sent to them.
- **Advertising:** Google AdMob ads with a UMP consent form; you can change your
  choices anytime.
- **Location:** requested only for weather, Qibla and prayer-times tools, or when
  you choose to send your location as a message. We do not collect phone contacts.

**2. How we use data** — to run the app (sign-in, messaging, voice calls, friends,
groups, games, recovery); to deliver message and call notifications (without message
text); to keep users safe (reports, bans, per-phone limits); to notify the app
administrator of new registrations; to serve and measure ads. **We do not sell your data.**

**3. Where data is stored** — Supabase servers in Frankfurt, Germany (EU);
Cloudflare for routing, Firebase for notifications, Google AdMob for ads, Groq for
the AI assistant. All connections are encrypted (HTTPS).

**4. Message, file and call protection** — messages are protected by server-side
access rules but are **not** end-to-end encrypted; the service operator can
technically access them through the database admin console, and only does so when
necessary. Images and files are stored at web addresses anyone with the exact link
can open. **Voice calls:** audio travels directly between the phones, never through
our servers and never recorded — nobody, including the service operator, can hear
the call content.

**5. Content, reporting and blocking** — you can block any user and report any
user or message; the administrator reviews reports and may remove violating content.

**6. Deleting your account and data** — Settings ⚙ → Delete account, then enter
your password. Deletes your account, profile, password, recovery key, messages,
friends, group memberships, created groups with their messages, game challenges,
block lists, registered devices. Uploaded files may remain in storage for a limited
time; email us to remove them. If you cannot open the app, email us with the
subject "Account deletion request".

**7. Retention** — data is kept while your account exists; temporary sign-in and
sign-up logs are deleted automatically within one day.

**8. Children** — the app is not directed to children under 13.

**9. Your rights** — request a copy, correction, or deletion of your data by email.

**10. Changes** — the "Last updated" date changes when this page is updated.

**11. Contact** — **atheer.aljasem@gmail.com**
