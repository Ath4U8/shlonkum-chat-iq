// =====================================================================
// مساعد شلونكم الشخصي — نقطة النهاية /ai لـ Cloudflare Worker
// ---------------------------------------------------------------------
// لا تستبدل كود الـ Worker الحالي بالكامل! فقط:
//   1) انسخ الدوال المساعدة أدناه (handleAI, iqMe, jres) والثوابت إلى ملف الـ Worker الحالي.
//   2) في بداية دالة fetch الحالية أضف:
//        const url = new URL(request.url);
//        if (url.pathname === '/ai' && request.method === 'POST') {
//          return handleAI(request, env);
//        }
// ---------------------------------------------------------------------
// المتطلبات (لوحة Cloudflare > Workers > iq-api):
//   1) Settings > Variables > Secrets:
//        GROQ_API_KEY   = مفتاحك من console.groq.com (مجاني) — لا تشاركه أبداً
//      Variables (نفس أسماء المتغيرات الموجودة أصلاً عندك، عدّلها هنا إذا اختلف الاسم):
//        SUPABASE_URL       = https://iavjvqdiuguexrimwptl.supabase.co
//        SUPABASE_ANON_KEY  = المفتاح العام نفسه المستخدم في التطبيق
//   2) KV: أنشئ namespace جديد واربطه باسم AI_KV (Settings > Variables > KV Namespace Bindings)
//   3) Deploy
// لا حاجة لأي تعديل في Supabase.
// =====================================================================

const DAILY_COINS = 10;
const GROQ_URL = 'https://api.groq.com/openai/v1/chat/completions';
const GROQ_MODELS = ['openai/gpt-oss-120b', 'openai/gpt-oss-20b'];
const TZ_OFFSET_HOURS = 3; // توقيت بغداد (UTC+3، بلا توقيت صيفي)

const SYSTEM_PROMPT =
  'أنت "مساعد شلونكم الشخصي"، مساعد ذكي ودود داخل تطبيق دردشة عراقي اسمه شلونكم چات-IQ. ' +
  'أجب بالعربية وبلهجة قريبة من المستخدم العراقي عندما يناسب السؤال، وبعربية فصحى بسيطة عند الحاجة (شرح دراسية، معلومات، ترجمة). ' +
  'كن مختصراً وواضحاً وودوداً، واستخدم الإيموجي باعتدال. ' +
  'لا تقدم محتوى ضاراً أو غير لائق، ولا تنتحل شخصية شخص حقيقي، وأنت لست جهة اتصال بل أداة ذكية داخل التطبيق.';

async function handleAI(request, env) {
  if (request.method !== 'POST') return jres({ error: 'method_not_allowed' }, 405);

  const token = request.headers.get('x-iq-token') || '';
  if (!token) return jres({ error: 'not_logged_in' }, 401);

  let question = '';
  try {
    const b = await request.json();
    question = String(b.question || '').trim();
  } catch (_) {}
  if (!question || question.length > 2000) return jres({ error: 'bad_question' }, 400);

  const me = await iqMe(request, env);
  if (!me) return jres({ error: 'not_logged_in' }, 401);

  const day = new Date(Date.now() + TZ_OFFSET_HOURS * 3600 * 1000)
    .toISOString()
    .slice(0, 10);
  const key = 'usage_' + me + '_' + day;
  let used = 0;
  try {
    used = parseInt((await env.AI_KV.get(key)) || '0', 10) || 0;
  } catch (_) {}
  if (used >= DAILY_COINS) return jres({ error: 'no_coins', coins_left: 0 }, 429);

  let reply = '';
  let lastErr = '';
  for (const model of GROQ_MODELS) {
    try {
      const r = await fetch(GROQ_URL, {
        method: 'POST',
        headers: {
          Authorization: 'Bearer ' + env.GROQ_API_KEY,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          model: model,
          messages: [
            { role: 'system', content: SYSTEM_PROMPT },
            { role: 'user', content: question },
          ],
          temperature: 0.7,
          max_completion_tokens: 1500,
          reasoning_effort: 'low',
        }),
      });
      const d = await r.json();
      const c = d && d.choices && d.choices[0] && d.choices[0].message &&
        d.choices[0].message.content;
      if (c && c.trim()) { reply = c.trim(); break; }
      lastErr = (d && d.error && d.error.message) || 'HTTP ' + r.status;
    } catch (e) {
      lastErr = String(e);
    }
  }
  if (!reply) return jres({ error: 'ai_unavailable', detail: lastErr }, 502);

  const coinsLeft = Math.max(0, DAILY_COINS - (used + 1));
  try {
    await env.AI_KV.put(key, String(used + 1), { expirationTtl: 172800 });
  } catch (_) {}

  return jres({ reply, coins_left: coinsLeft });
}

// التحقق من جلسة المستخدم عبر نفس آلية التطبيق (RPC iq_me)
async function iqMe(request, env) {
  try {
    const r = await fetch(env.SUPABASE_URL + '/rest/v1/rpc/iq_me', {
      method: 'POST',
      headers: {
        apikey: env.SUPABASE_ANON_KEY,
        Authorization: 'Bearer ' + env.SUPABASE_ANON_KEY,
        'Content-Type': 'application/json',
        'x-iq-token': request.headers.get('x-iq-token') || '',
      },
      body: '{}',
    });
    if (!r.ok) return null;
    const d = await r.json();
    let num = null;
    if (typeof d === 'string') num = d;
    else if (Array.isArray(d)) num = d[0] && d[0].personal_number;
    else if (d && d.personal_number) num = d.personal_number;
    return num ? String(num) : null;
  } catch (_) {
    return null;
  }
}

function jres(obj, status) {
  return new Response(JSON.stringify(obj), {
    status: status,
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
}
