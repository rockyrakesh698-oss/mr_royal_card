import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.105.0";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ALLOWED_ORIGINS = new Set([
  "https://mrroyalcard.vercel.app",
  "https://rockyrakesh698-oss.github.io",
]);

const corsHeaders = (origin: string | null) => ({
  "Access-Control-Allow-Origin": origin && ALLOWED_ORIGINS.has(origin)
    ? origin
    : "https://mrroyalcard.vercel.app",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});
const json = (body: unknown, status = 200, origin: string | null = null) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(origin), "Content-Type": "application/json" },
  });

async function derivePassword(userId: string, phone: string, pin: string) {
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(SERVICE_ROLE_KEY),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const signature = new Uint8Array(await crypto.subtle.sign(
    "HMAC", key, new TextEncoder().encode("royal-reward-admin:" + userId + ":" + phone + ":" + pin),
  ));
  let binary = "";
  signature.forEach((b) => binary += String.fromCharCode(b));
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "") + "aA9!";
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders(origin) });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405, origin);
  if (origin && !ALLOWED_ORIGINS.has(origin)) return json({ error: "Origin not allowed" }, 403, origin);

  try {
    const body = await req.json();
    const phone = String(body?.phone ?? "").trim();
    const pin = String(body?.pin ?? "");
    if (!/^[0-9]{10}$/.test(phone) || !/^(?:[0-9]{4}|[0-9]{6})$/.test(pin)) {
      return json({ error: "Enter a valid 10-digit mobile number and 4-digit PIN (or existing 6-digit PIN)." }, 400, origin);
    }
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") || req.headers.get("apikey");
    if (!SUPABASE_URL || !SERVICE_ROLE_KEY || !anonKey) {
      return json({ error: "Admin login service is not configured." }, 503, origin);
    }

    const anon = createClient(SUPABASE_URL, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });
    const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });

    const { data: verified, error: verifyError } = await anon.rpc("admin_phone_pin_verify", {
      p_phone: phone, p_pin: pin,
    });
    if (verifyError || !verified?.ok || !verified?.user_id) {
      const message = verified?.locked_until
        ? "Too many attempts. Please try again after 15 minutes."
        : "Invalid mobile number or PIN.";
      return json({ error: message, remaining_attempts: verified?.remaining_attempts }, 200, origin);
    }

    const { data: userData, error: getError } = await admin.auth.admin.getUserById(verified.user_id);
    const authUser = userData?.user;
    if (getError || !authUser?.email || authUser.banned_until && new Date(authUser.banned_until) > new Date()) {
      return json({ error: "Admin account needs repair. Contact the project administrator." }, 403, origin);
    }

    const password = await derivePassword(verified.user_id, phone, pin);
    const { error: updateError } = await admin.auth.admin.updateUserById(verified.user_id, { password });
    if (updateError) throw updateError;

    const { data: authData, error: signInError } = await anon.auth.signInWithPassword({
      email: authUser.email, password,
    });
    if (signInError || !authData.session) throw signInError || new Error("No session returned");

    return json({
      ok: true,
      auth_session: {
        access_token: authData.session.access_token,
        refresh_token: authData.session.refresh_token,
      },
    }, 200, origin);
  } catch (error) {
    console.error("admin-phone-login error:", error);
    return json({ error: "Admin login could not be completed. Please try again." }, 500, origin);
  }
});