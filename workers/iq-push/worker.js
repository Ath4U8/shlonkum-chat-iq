// شلونكم چات - IQ : Worker iq-push — النسخة المحصّنة (P0-A)
// التغييرات عن النسخة الحية السابقة:
//   1) قبول سرين أثناء فترة التدوير: WEBHOOK_SECRET (قديم) و WEBHOOK_SECRET_V2 (جديد من Vault)
//   2) إصلاح ثغرة: سابقاً إذا كان WEBHOOK_SECRET فارغاً كانت الحماية تُتجاوز كلياً — الآن يُرفض الطلب
//   3) مقارنة السر بثابت الزمن (timing-safe)
//   4) حد معدل لكل IP (best-effort في الذاكرة)
//   5) منع معالجة الحدث نفسه مرتين خلال 10 ثوانٍ (best-effort)
//   6) إعادة جلب الصف من قاعدة البيانات والتحقق منه قبل أي إرسال FCM
//      (يعمل فقط عند ضبط المتغير SUPABASE_SERVICE_KEY — لا نثق بجسم الطلب)
//   7) لا تُرسل FCM أي نص رسالة أو SDP/ICE (كما كان سابقاً)
//
// متغيرات البيئة المطلوبة (أسماء فقط - القيم تُضبط في لوحة Cloudflare ولا تُشارك):
//   SUPABASE_URL            : رابط مشروع Supabase
//   SUPABASE_KEY            : المفتاح العام (publishable)
//   SUPABASE_SERVICE_KEY    : (اختياري لكنه ضروري للتحقق الكامل) مفتاح service_role — يُضبط من لوحة Supabase مباشرة
//   FIREBASE_SERVICE_ACCOUNT: ملف حساب خدمة FCM بصيغة JSON
//   WEBHOOK_SECRET          : السر القديم (يُحذف نهائياً بعد انتهاء التدوير)
//   WEBHOOK_SECRET_V2       : السر الجديد (نفس قيمة Vault iq_push_webhook_v2)

let cachedToken = null;
let cachedExp = 0;

const NUM_RE = /^0720\d{8}$/;

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}

function b64urlBytes(buf) {
  let s = "";
  const bytes = new Uint8Array(buf);
  for (let i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i]);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function b64urlStr(str) {
  return b64urlBytes(new TextEncoder().encode(str));
}

async function importPrivateKey(pem) {
  const body = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const raw = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
  return crypto.subtle.importKey(
    "pkcs8",
    raw.buffer,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );
}

async function getAccessToken(sa) {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && now < cachedExp - 60) return cachedToken;

  const header = { alg: "RS256", typ: "JWT" };
  const claim = {
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };
  const unsigned = b64urlStr(JSON.stringify(header)) + "." + b64urlStr(JSON.stringify(claim));
  const key = await importPrivateKey(sa.private_key);
  const sig = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned)
  );
  const jwt = unsigned + "." + b64urlBytes(sig);

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body:
      "grant_type=" +
      encodeURIComponent("urn:ietf:params:oauth:grant-type:jwt-bearer") +
      "&assertion=" +
      encodeURIComponent(jwt),
  });
  const data = await res.json();
  if (!data.access_token) throw new Error("token error: " + JSON.stringify(data));
  cachedToken = data.access_token;
  cachedExp = now + (data.expires_in || 3600);
  return cachedToken;
}

function sb(env, path, init = {}) {
  // مفتاح service_role عندما يكون متاحاً: يسمح بإعادة جلب الصفوف للتحقق
  // (جداول الرسائل والمكالمات محمية بـ RLS مبنية على جلسة المستخدم،
  //  والمفتاح العام وحده لا يرى الصفوف).
  const key = env.SUPABASE_SERVICE_KEY || env.SUPABASE_KEY;
  return fetch(env.SUPABASE_URL + "/rest/v1/" + path, {
    ...init,
    headers: {
      apikey: key,
      Authorization: "Bearer " + key,
      "Content-Type": "application/json",
      ...(init.headers || {}),
    },
  });
}

// ===== حماية: مقارنة ثابتة الزمن =====
function secEq(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

function checkSecret(env, request) {
  const got = request.headers.get("X-Webhook-Secret") || "";
  const oldS = env.WEBHOOK_SECRET || null;
  const newS = env.WEBHOOK_SECRET_V2 || null;
  if (!oldS && !newS) return { ok: false, status: 500, why: "no_secret_configured" };
  if ((oldS && got.length === oldS.length && secEq(got, oldS)) ||
      (newS && got.length === newS.length && secEq(got, newS))) {
    return { ok: true };
  }
  return { ok: false, status: 401, why: "unauthorized" };
}

// ===== حماية: حد معدل لكل IP (best-effort، ذاكرة العزلة الحالية) =====
const hits = new Map();
function isRateLimited(ip, limit = 120, windowMs = 60000) {
  const now = Date.now();
  const arr = (hits.get(ip) || []).filter((t) => now - t < windowMs);
  if (arr.length >= limit) {
    hits.set(ip, arr);
    return true;
  }
  arr.push(now);
  hits.set(ip, arr);
  if (hits.size > 10000) {
    for (const [k, v] of hits) if (!v.some((t) => now - t < windowMs)) hits.delete(k);
  }
  return false;
}

// ===== حماية: منع تكرار الحدث نفسه خلال 10 ثوانٍ (best-effort) =====
const recent = new Map();
function seenRecently(key, ttlMs) {
  const now = Date.now();
  const t = recent.get(key);
  if (t && now - t < ttlMs) return true;
  recent.set(key, now);
  if (recent.size > 5000) {
    for (const [k, v] of recent) if (now - v > ttlMs) recent.delete(k);
  }
  return false;
}

// ===== حماية: إعادة جلب الصف من قاعدة البيانات =====
async function fetchRowById(env, table, id) {
  try {
    const r = await sb(env, table + "?select=*&id=eq." + encodeURIComponent(id) + "&limit=1");
    const a = await r.json();
    return Array.isArray(a) ? a[0] || null : null;
  } catch (e) {
    return null;
  }
}

function bodyFor(type) {
  switch (type) {
    case "image": return "صورة جديدة";
    case "audio": return "ملف صوتي جديد";
    case "video": return "فيديو جديد";
    case "file": return "ملف جديد";
    default: return "رسالة جديدة";
  }
}

async function nameFor(env, number) {
  try {
    const r = await sb(env, "iq_profiles?select=name&personal_number=eq." + encodeURIComponent(number) + "&limit=1");
    const a = await r.json();
    if (Array.isArray(a) && a[0] && a[0].name) return a[0].name;
  } catch (e) {}
  return null;
}

async function sendToTokens(env, sa, tokens, payloadBuilder) {
  const access = await getAccessToken(sa);
  const url = "https://fcm.googleapis.com/v1/projects/" + sa.project_id + "/messages:send";
  const results = [];
  await Promise.all(
    tokens.map(async (t) => {
      try {
        const res = await fetch(url, {
          method: "POST",
          headers: {
            Authorization: "Bearer " + access,
            "Content-Type": "application/json",
          },
          body: JSON.stringify(payloadBuilder(t.token)),
        });
        const txt = await res.text();
        results.push({ token: String(t.token).slice(0, 12), status: res.status, body: txt.slice(0, 300) });
        if (!res.ok) {
          console.log("FCM error", res.status, txt);
          if (res.status === 404 || txt.indexOf("UNREGISTERED") !== -1) {
            await sb(env, "iq_devices?token=eq." + encodeURIComponent(t.token), { method: "DELETE" });
          }
        }
      } catch (e) {
        results.push({ token: String(t.token).slice(0, 12), status: 0, body: String(e).slice(0, 300) });
      }
    })
  );
  return results;
}

// ===== معالجة الرسائل (iq_messages) =====
async function handle(env, rec) {
  const sender = String(rec.sender_number || "");

  if (!NUM_RE.test(sender)) return { skipped: "sender_format" };

  // التحقق من قاعدة البيانات قبل الإرسال (يتطلب SUPABASE_SERVICE_KEY)
  if (env.SUPABASE_SERVICE_KEY && rec.id) {
    const fresh = await fetchRowById(env, "iq_messages", rec.id);
    if (!fresh) return { skipped: "row_not_found" };
    if (String(fresh.sender_number || "") !== sender) return { skipped: "sender_mismatch" };
    rec = fresh; // نعتمد قاعدة البيانات لا جسم الطلب
  }

  const groupId = rec.group_id;
  const type = String(rec.message_type || "text");

  const senderName = (await nameFor(env, sender)) || "شلونكم چات";

  let recipients = [];
  let title = senderName;
  if (groupId) {
    try {
      const r = await sb(env, "iq_group_members?select=member_number&group_id=eq." + encodeURIComponent(groupId));
      const a = await r.json();
      recipients = (Array.isArray(a) ? a : []).map((x) => String(x.member_number));
      const g = await sb(env, "iq_groups?select=name&id=eq." + encodeURIComponent(groupId) + "&limit=1");
      const ga = await g.json();
      if (Array.isArray(ga) && ga[0] && ga[0].name) title = senderName + " (" + ga[0].name + ")";
    } catch (e) {}
  } else if (rec.receiver_number) {
    recipients = [String(rec.receiver_number)];
  }

  recipients = recipients.filter((n) => NUM_RE.test(n) && n !== sender);
  if (recipients.length === 0) return { skipped: "no_recipients", recipients: recipients };

  const tr = await sb(env, "iq_devices?select=token,personal_number&personal_number=in.(" + recipients.join(",") + ")");
  const tokens = await tr.json();
  if (!Array.isArray(tokens) || tokens.length === 0) return { skipped: "no_tokens", recipients: recipients };

  const sa = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT);

  const results = await sendToTokens(env, sa, tokens, (token) => ({
    message: {
      token: token,
      notification: { title: title, body: bodyFor(type) },
      android: {
        priority: "HIGH",
        ttl: "86400s",
        notification: {
          sound: "default",
          tag: "chat_" + (groupId ? "g" + groupId : sender),
        },
      },
      data: { sender_number: sender, group_id: groupId ? String(groupId) : "" },
    },
  }));
  return { recipients: recipients, results: results };
}

// ===== معالجة المكالمات (iq_calls) =====
// الإشعار الفوري فقط عندما تكون المكالمة ringing فعلياً في قاعدة البيانات،
// وممنوع قبول مكالمة ملغاة أو منتهية (يُعاد جلب الحالة الحية).
async function handleCall(env, rec) {
  const callId = String(rec.id || "");

  // التحقق من قاعدة البيانات قبل الإرسال (يتطلب SUPABASE_SERVICE_KEY)
  if (env.SUPABASE_SERVICE_KEY && callId) {
    const fresh = await fetchRowById(env, "iq_calls", callId);
    if (!fresh) return { skipped: "row_not_found" };
    rec = fresh; // نعتمد حالة المكالمة الحية لا جسم الطلب
  }

  const callee = String(rec.callee || "");
  const caller = String(rec.caller || "");

  if (!NUM_RE.test(callee) || !NUM_RE.test(caller)) return { skipped: "number_format" };
  if (String(rec.status || "") !== "ringing") return { skipped: "status", status: String(rec.status || "") };

  const callerName = (await nameFor(env, caller)) || "شلونكم چات";

  const tr = await sb(env, "iq_devices?select=token&personal_number=eq." + encodeURIComponent(callee));
  const tokens = await tr.json();
  if (!Array.isArray(tokens) || tokens.length === 0) return { skipped: "no_tokens", callee: callee };

  const sa = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT);

  const results = await sendToTokens(env, sa, tokens, (token) => ({
    message: {
      token: token,
      notification: {
        title: "📞 مكالمة واردة",
        body: "مكالمة صوتية من " + callerName,
      },
      android: {
        priority: "HIGH",
        ttl: "60s",
        notification: {
          channel_id: "iq_calls_v2", // يطابق القناة المسجلة في التطبيق (call_voice.dart)
          sound: "default",
          tag: "call_" + callId,
        },
      },
      data: {
        type: "call",
        call_id: callId,
        cid: callId,
        sender_number: caller,
        name: callerName,
        channel: String(rec.channel || ""),
      },
    },
  }));
  return { callee: callee, results: results };
}

export default {
  async fetch(request, env, ctx) {
    if (request.method === "GET") {
      return json({ ok: true, service: "iq-push" });
    }
    if (request.method !== "POST") return json({ ok: false }, 405);

    // حد المعدل
    const ip = request.headers.get("CF-Connecting-IP") || "unknown";
    if (isRateLimited(ip)) {
      return json({ ok: false, error: "rate_limited" }, 429);
    }

    // التحقق من السر (قديم أو جديد أثناء التدوير) — إلزامي دائماً
    const auth = checkSecret(env, request);
    if (!auth.ok) {
      return json({ ok: false, error: auth.why }, auth.status);
    }

    let payload;
    try {
      payload = await request.json();
    } catch (e) {
      return json({ ok: false, error: "bad json" }, 400);
    }
    if (payload.type && payload.type !== "INSERT") return json({ ok: true, skipped: true });
    const rec = payload.record || {};

    // منع تكرار نفس الحدث خلال 10 ثوانٍ
    const evKey = (payload.table || "?") + ":" + String(rec.id || "");
    if (evKey !== "?:" && seenRecently(evKey, 10000)) {
      return json({ ok: true, dedup: true });
    }

    if (payload.table === "iq_calls") {
      let info;
      try {
        info = await handleCall(env, rec);
      } catch (e) {
        info = { error: String(e).slice(0, 300) };
      }
      return json({ ok: true, call: info });
    }

    let info;
    try {
      info = await handle(env, rec);
    } catch (e) {
      info = { error: String(e).slice(0, 300) };
    }
    return json({ ok: true, msg: info });
  },
};
