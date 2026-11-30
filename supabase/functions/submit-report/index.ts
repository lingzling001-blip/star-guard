import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "https://lingzling001-blip.github.io",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

async function sha256(value: string) {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function isPublicHttpUrl(value: string) {
  try {
    const u = new URL(value);
    if (!["http:", "https:"].includes(u.protocol) || u.username || u.password) return false;
    const host = u.hostname.toLowerCase();
    if (host === "localhost" || host.endsWith(".localhost") || host.endsWith(".local")) return false;
    if (/^(127\.|10\.|192\.168\.|169\.254\.|0\.)/.test(host)) return false;
    if (/^172\.(1[6-9]|2\d|3[01])\./.test(host)) return false;
    return true;
  } catch {
    return false;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const origin = req.headers.get("origin");
  const allowedOrigin = Deno.env.get("ALLOWED_ORIGIN") ?? "https://lingzling001-blip.github.io";
  if (origin && origin !== allowedOrigin) return json({ error: "Origin not allowed" }, 403);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  // Supabase injects the legacy service-role key. New projects may also expose
  // named secret keys through SUPABASE_SECRET_KEYS; support both formats.
  let serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!serviceKey) {
    try {
      const secretKeys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
      serviceKey = secretKeys.default;
    } catch {
      console.error("Unable to parse SUPABASE_SECRET_KEYS");
    }
  }
  const turnstileSecret = Deno.env.get("TURNSTILE_SECRET_KEY");
  const ipPepper = Deno.env.get("RATE_LIMIT_PEPPER") ?? Deno.env.get("IP_PEPPER");
  if (!supabaseUrl || !serviceKey || !turnstileSecret || !ipPepper) {
    return json({ error: "Server is not configured" }, 503);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "Invalid JSON" }, 400);
  }

  // Honeypot field. Real visitors leave this hidden field empty.
  if (typeof body.website === "string" && body.website.trim()) return json({ ok: true });
  const platform = String(body.platform ?? "");
  const category = String(body.category ?? "").trim();
  const contentUrl = String(body.content_url ?? "").trim();
  const description = String(body.description ?? "").trim();
  const sourceNote = String(body.source_note ?? "").trim();
  const token = String(body.turnstile_token ?? "");

  if (!["微博", "抖音", "小红书", "其他"].includes(platform)) return json({ error: "Invalid platform" }, 400);
  if (category.length < 1 || category.length > 100) return json({ error: "Invalid category" }, 400);
  if (description.length < 10 || description.length > 2000) return json({ error: "Description must be 10–2000 characters" }, 400);
  if (sourceNote.length > 500) return json({ error: "Source note is too long" }, 400);
  if (!isPublicHttpUrl(contentUrl)) return json({ error: "Please submit a valid public http(s) link" }, 400);
  if (!token) return json({ error: "Please complete the anti-spam verification" }, 400);

  const forwardedIp = req.headers.get("cf-connecting-ip") ?? req.headers.get("x-real-ip") ?? "";
  if (!forwardedIp) return json({ error: "Unable to verify request origin" }, 400);

  let captcha: Response;
  try {
    captcha = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ secret: turnstileSecret, response: token, remoteip: forwardedIp }),
    });
  } catch (error) {
    console.error("Turnstile verification request failed:", error);
    return json({ error: "Verification service unavailable", code: "turnstile-network-error" }, 503);
  }

  let captchaResult: { success?: boolean; "error-codes"?: string[] };
  try {
    captchaResult = await captcha.json();
  } catch (error) {
    console.error("Turnstile returned a non-JSON response:", error);
    return json({ error: "Verification service returned an invalid response" }, 503);
  }

  const turnstileErrors = Array.isArray(captchaResult["error-codes"])
    ? captchaResult["error-codes"]
    : [];
  if (!captcha.ok) {
    console.error("Turnstile verification HTTP error:", captcha.status, turnstileErrors);
    if (turnstileErrors.includes("invalid-input-secret")) {
      return json({
        error: "Cloudflare Turnstile secret is invalid. Check TURNSTILE_SECRET_KEY in Supabase Edge Function Secrets.",
        code: "invalid-input-secret",
      }, 503);
    }
    return json({ error: "Verification service unavailable", code: turnstileErrors[0] ?? "turnstile-http-error" }, 503);
  }
  if (!captchaResult.success) {
    console.warn("Turnstile verification rejected the token:", turnstileErrors);
    return json({ error: "Verification failed; please refresh the page and try again", code: turnstileErrors[0] ?? "verification-failed" }, 403);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const ipHash = await sha256(forwardedIp + ":" + ipPepper);
  const { data: allowed, error: quotaError } = await admin.rpc("consume_star_guard_quota", { p_ip_hash: ipHash });
  if (quotaError) return json({ error: "Submission service temporarily unavailable" }, 503);
  if (!allowed) return json({ error: "Too many submissions. Please try again later." }, 429);

  const { data, error } = await admin.from("evidence_reports").insert({
    platform, category, content_url: contentUrl, description,
    source_note: sourceNote || null, status: "pending",
  }).select("id,status,created_at").single();

  if (error) return json({ error: "Unable to save report" }, 500);
  return json({ ok: true, report: data }, 201);
});
