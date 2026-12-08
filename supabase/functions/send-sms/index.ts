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
