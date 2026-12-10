// Supabase Auth "Send SMS" hook: کد تأیید را با ملی‌پیامک (قالب/پترن) می‌فرستد.
// Secretها (در Edge Function Secrets): SEND_SMS_HOOK_SECRET, MELI_USERNAME, MELI_PASSWORD, MELI_BODY_ID
// اختیاری: MELI_URL (پیش‌فرض آدرس REST سرویس خدماتی ملی‌پیامک)
import { Webhook } from "https://esm.sh/standardwebhooks@1.0.0";

const hookSecret = (Deno.env.get("SEND_SMS_HOOK_SECRET") ?? "").replace("v1,whsec_", "");
const url = Deno.env.get("MELI_URL") ?? "https://rest.payamak-panel.com/api/SendSMS/BaseServiceNumber";

const fail = (status: number, message: string) =>
  new Response(JSON.stringify({ error: { http_code: status, message } }), {
    status,
    headers: { "Content-Type": "application/json" },
  });

// محدودیت نرخ (SMS bombing): هر شماره ۲ دقیقه فاصله و حداکثر ۵ پیامک در ساعت، و سقف کل روزانه
const sbUrl = Deno.env.get("SUPABASE_URL") ?? "";
const sbKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const dailyCap = Number(Deno.env.get("SMS_DAILY_CAP") ?? "500");
const sb = (path: string, init: RequestInit = {}) =>
  fetch(`${sbUrl}/rest/v1/${path}`, {
    ...init,
    headers: { apikey: sbKey, Authorization: `Bearer ${sbKey}`, "Content-Type": "application/json", ...init.headers },
  });
const countSince = async (secs: number, phone?: string) => {
  const since = new Date(Date.now() - secs * 1000).toISOString();
  const f = phone ? `&phone=eq.${encodeURIComponent(phone)}` : "";
  const r = await sb(`sms_log?select=id&created_at=gte.${since}${f}`, { headers: { Prefer: "count=exact", Range: "0-0" } });
  return Number((r.headers.get("content-range") ?? "*/0").split("/")[1]) || 0;
};

Deno.serve(async (req) => {
  const payload = await req.text();
  let phone = "";
  let otp = "";
  try {
    const data = new Webhook(hookSecret).verify(payload, Object.fromEntries(req.headers)) as {
      user: { phone: string };
      sms: { otp: string };
    };
    phone = data.user.phone;
    otp = data.sms.otp;
  } catch (_) {
    return fail(401, "invalid signature");
  }

  // +98912xxxxxxx → 0912xxxxxxx
  const to = phone.replace(/^\+?98/, "0");
  if (!/^09\d{9}$/.test(to)) return fail(400, "invalid phone");

  try {
    if ((await countSince(120, to)) > 0) return fail(429, "too many requests: rate limit, wait 2 minutes");
    if ((await countSince(3600, to)) >= 5) return fail(429, "too many requests: rate limit, try later");
    if ((await countSince(86400)) >= dailyCap) return fail(429, "too many requests: rate limit, daily cap");
    await sb("sms_log", { method: "POST", body: JSON.stringify({ phone: to }) });
    if (Math.random() < 0.02) {
      const old = new Date(Date.now() - 2 * 86400 * 1000).toISOString();
      await sb(`sms_log?created_at=lt.${old}`, { method: "DELETE" });
    }
  } catch (e) {
    // اگر شمارشگر خراب شد، ارسال را متوقف کن (بهتر از باز ماندن راه سوءاستفاده)
    console.error("rate limit check failed", String(e));
    return fail(500, "rate limit check failed");
  }

  const body = new URLSearchParams({
    username: Deno.env.get("MELI_USERNAME") ?? "",
    password: Deno.env.get("MELI_PASSWORD") ?? "",
    to,
    bodyId: Deno.env.get("MELI_BODY_ID") ?? "",
    text: otp, // یک متغیر قالب: {0}
  });

  try {
    const res = await fetch(url, { method: "POST", body });
    const j = await res.json().catch(() => ({}));
    // RetStatus 1 یعنی ارسال موفق
    if (!res.ok || (j as { RetStatus?: number }).RetStatus !== 1) {
      console.error("melipayamak failed", res.status, JSON.stringify(j));
      return fail(502, "sms provider error");
    }
  } catch (e) {
    console.error("melipayamak error", String(e));
    return fail(502, "sms provider unreachable");
  }
  return new Response(JSON.stringify({}), { headers: { "Content-Type": "application/json" } });
});
