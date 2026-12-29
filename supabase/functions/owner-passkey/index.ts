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

async function deriveOwnerAuthPassword(shopId: string, pin: string): Promise<string> {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(SERVICE_ROLE_KEY),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(await crypto.subtle.sign(
    "HMAC",
    key,
    encoder.encode("royal-reward-owner:" + shopId + ":" + pin),
  ));
  let binary = "";
  signature.forEach((b) => binary += String.fromCharCode(b));
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "") + "aA9!";
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders(origin) });
  }
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405, origin);
  if (origin && !ALLOWED_ORIGINS.has(origin)) return json({ error: "Origin not allowed" }, 403, origin);

  try {
    const body = await req.json();
    if (body?.action !== "pin-login") {
      return json({ error: "Unsupported action." }, 400, origin);
    }
    const phone = String(body.phone ?? "").trim();
    const pin = String(body.pin ?? "");
    if (!/^[0-9]{10}$/.test(phone) || !/^[0-9]{4}$/.test(pin)) {
      return json({ error: "Invalid Mobile Number or PIN" }, 400, origin);
    }

    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") || req.headers.get("apikey");
    if (!anonKey || !SUPABASE_URL || !SERVICE_ROLE_KEY) {
      return json({ error: "Owner login service is not configured. Contact the administrator." }, 503, origin);
    }

    const anon = createClient(SUPABASE_URL, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });
    const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });

    // This database function verifies the PIN and applies the existing attempt lockout.
    const { data: pinLogin, error: pinError } = await anon.rpc("owner_pin_login", {
      p_phone: phone,
      p_pin: pin,
    });
    if (pinError || !pinLogin?.ok) {
      return json({
        error: pinLogin?.message || "Invalid Mobile Number or PIN",
      }, 200, origin);
    }

    const { data: shop, error: shopError } = await admin
      .from("shops")
      .select("id,name,owner_id,owner_phone,owner_pin_hash")
      .eq("id", pinLogin.shop_id)
      .maybeSingle();

    if (shopError || !shop || shop.owner_phone !== phone || !shop.owner_pin_hash) {
      return json({ error: "Shop owner account could not be verified. Contact the administrator." }, 403, origin);
    }

    // A synthetic confirmed email is used only as the internal Supabase Auth identity.
    // No email is sent, displayed to the owner, or used as a login factor.
    const email = "owner-" + shop.id + "@royalrewardcard.invalid";
    const password = await deriveOwnerAuthPassword(shop.id, pin);
    let ownerId = shop.owner_id as string | null;

    if (ownerId) {
      const { data: existing, error: getError } = await admin.auth.admin.getUserById(ownerId);
      if (getError || !existing?.user || existing.user.email !== email) {
        return json({ error: "Owner passkey account needs administrator repair. Use PIN login and contact admin." }, 409, origin);
      }
      const { error: passwordError } = await admin.auth.admin.updateUserById(ownerId, {
        password,
        email_confirm: true,
      });
      if (passwordError) throw passwordError;
    } else {
      const { data: created, error: createError } = await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: { display_name: shop.name, account_type: "shop_owner" },
      });
      if (createError) throw createError;
      ownerId = created.user.id;

      const { error: linkError } = await admin
        .from("shops")
        .update({ owner_id: ownerId })
        .eq("id", shop.id)
        .is("owner_id", null);
      if (linkError) throw linkError;

      // Confirm that the shop was linked to this exact owner identity.
      const { data: linked, error: verifyError } = await admin
        .from("shops")
        .select("owner_id")
        .eq("id", shop.id)
        .single();
      if (verifyError || linked?.owner_id !== ownerId) {
        return json({ error: "Could not securely link the owner account to this shop." }, 409, origin);
      }
    }

    // Create the Supabase Auth session used only for passkey enrollment/sign-in.
    const { data: authData, error: authError } = await anon.auth.signInWithPassword({
      email,
      password,
    });
    if (authError || !authData.session) {
      throw authError || new Error("Could not create the owner authentication session.");
    }

    return json({
      ok: true,
      shop_id: shop.id,
      session_token: pinLogin.session_token,
      auth_session: {
        access_token: authData.session.access_token,
        refresh_token: authData.session.refresh_token,
      },
    }, 200, origin);
  } catch (error) {
    console.error("owner-passkey pin-login error:", error);
    return json({
      error: "Owner login could not be completed. Please try again or use the administrator reset process.",
    }, 500, origin);
  }
});
