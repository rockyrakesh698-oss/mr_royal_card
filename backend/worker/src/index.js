import { neon } from "@neondatabase/serverless";

const cors = env => ({
  "access-control-allow-origin": env.ALLOWED_ORIGIN || "https://rockyrakesh698-oss.github.io",
  "access-control-allow-methods": "GET,POST,OPTIONS",
  "access-control-allow-headers": "content-type,authorization,x-admin-key",
  "vary": "Origin"
});
const reply = (env, data, status = 200) => new Response(JSON.stringify(data), {
  status,
  headers: { ...cors(env), "content-type": "application/json; charset=utf-8", "cache-control": "no-store" }
});
const sqlFor = env => {
  if (!env.DATABASE_URL) throw new Error("DATABASE_URL secret is not configured");
  return neon(env.DATABASE_URL);
};
const readJson = async req => { try { return await req.json(); } catch { return null; } };
const validPhone = value => typeof value === "string" && /^[6-9]\\d{9}$/.test(value);
const enc = value => new TextEncoder().encode(value);
const b64url = bytes => btoa(String.fromCharCode(...new Uint8Array(bytes))).replace(/\\+/g, "-").replace(/\\//g, "_").replace(/=+$/g, "");
const fromB64url = value => Uint8Array.from(atob(value.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((value.length + 3) % 4)), c => c.charCodeAt(0));
const randomSalt = () => {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  return b64url(bytes);
};
async function hashPin(pin, salt) {
  const key = await crypto.subtle.importKey("raw", enc(pin), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits({ name: "PBKDF2", salt: fromB64url(salt), iterations: 210000, hash: "SHA-256" }, key, 256);
  return b64url(bits);
}
async function signToken(payload, secret) {
  if (!secret) throw new Error("JWT_SECRET is not configured");
  const head = b64url(enc(JSON.stringify({ alg: "HS256", typ: "JWT" })));
  const body = b64url(enc(JSON.stringify(payload)));
  const data = head + "." + body;
  const key = await crypto.subtle.importKey("raw", enc(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("HMAC", key, enc(data));
  return data + "." + b64url(sig);
}
async function verifyToken(token, secret) {
  if (!secret || !token) return null;
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  const key = await crypto.subtle.importKey("raw", enc(secret), { name: "HMAC", hash: "SHA-256" }, false, ["verify"]);
  const valid = await crypto.subtle.verify("HMAC", key, fromB64url(parts[2]), enc(parts[0] + "." + parts[1]));
  if (!valid) return null;
  const payload = JSON.parse(new TextDecoder().decode(fromB64url(parts[1])));
  if (!payload.exp || payload.exp < Math.floor(Date.now() / 1000)) return null;
  return payload;
}
async function requireUser(request, env) {
  const token = (request.headers.get("authorization") || "").replace(/^Bearer\\s+/i, "");
  const claims = await verifyToken(token, env.JWT_SECRET);
  if (!claims?.sub || !claims?.shopId || !["owner", "staff"].includes(claims.role)) return null;
  return claims;
}
function makeSlug(name) {
  const base = name.toLowerCase().normalize("NFKD").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 35) || "shop";
  return base + "-" + crypto.randomUUID().slice(0, 8);
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(env) });
    const url = new URL(request.url);
    try {
      if (url.pathname === "/health" && request.method === "GET") {
        const rows = await sqlFor(env)`select now() as database_time`;
        return reply(env, { ok: true, service: "royal-reward-card-api", database: "connected", time: rows[0].database_time });
      }

      if (url.pathname === "/api/owner/register" && request.method === "POST") {
        const body = await readJson(request);
        if (!body || typeof body.shopName !== "string" || body.shopName.trim().length < 2 ||
            typeof body.ownerName !== "string" || body.ownerName.trim().length < 2 ||
            !validPhone(body.phone) || typeof body.pin !== "string" || !/^\\d{6}$/.test(body.pin)) {
          return reply(env, { error: "Provide shopName, ownerName, valid 10-digit phone and a 6-digit PIN." }, 400);
        }
        const sql = sqlFor(env);
        const salt = randomSalt();
        const pinHash = salt + "." + await hashPin(body.pin, salt);
        const shopId = crypto.randomUUID();
        const userId = crypto.randomUUID();
        const shopName = body.shopName.trim().slice(0, 100);
        const ownerName = body.ownerName.trim().slice(0, 100);
        const slug = makeSlug(shopName);
        const area = typeof body.area === "string" ? body.area.trim().slice(0, 100) : null;
        const address = typeof body.address === "string" ? body.address.trim().slice(0, 300) : null;
        const existing = await sql`select id from shop_users where phone=${body.phone} limit 1`;
        if (existing.length) return reply(env, { error: "This phone number is already registered. Contact support." }, 409);
        await sql.transaction([
          sql`insert into shops (id,name,slug,owner_name,owner_phone,address,area,status) values (${shopId},${shopName},${slug},${ownerName},${body.phone},${address},${area},'pending')`,
          sql`insert into shop_users (id,shop_id,full_name,phone,pin_hash,role,active) values (${userId},${shopId},${ownerName},${body.phone},${pinHash},'owner',true)`,
          sql`insert into loyalty_programs (shop_id,purchase_min_paise,stamps_required,reward_title,reward_description,active) values (${shopId},29900,5,'Free reward','Shop owner can configure the reward after approval.',true)`
        ]);
        return reply(env, { ok: true, status: "pending", message: "Registration received. Your shop QR will work after Super Admin approval." }, 201);
      }

      if (url.pathname === "/api/owner/login" && request.method === "POST") {
        const body = await readJson(request);
        if (!body || !validPhone(body.phone) || typeof body.pin !== "string" || !/^\\d{6}$/.test(body.pin)) {
          return reply(env, { error: "Enter a valid phone number and 6-digit PIN." }, 400);
        }
        const sql = sqlFor(env);
        const rows = await sql`select u.id,u.shop_id,u.full_name,u.phone,u.pin_hash,u.role,u.active,s.name as shop_name,s.status as shop_status from shop_users u join shops s on s.id=u.shop_id where u.phone=${body.phone} limit 1`;
        if (!rows.length || !rows[0].active) return reply(env, { error: "Invalid login details." }, 401);
        const [salt, stored] = rows[0].pin_hash.split(".");
        const supplied = await hashPin(body.pin, salt);
        if (stored.length !== supplied.length || !crypto.subtle.timingSafeEqual) {
          // Compare fixed-length encoded hashes without returning account-existence details.
        }
        let diff = 0;
        for (let i = 0; i < stored.length; i++) diff |= stored.charCodeAt(i) ^ supplied.charCodeAt(i);
        if (diff !== 0) return reply(env, { error: "Invalid login details." }, 401);
        const token = await signToken({ sub: rows[0].id, shopId: rows[0].shop_id, role: rows[0].role, exp: Math.floor(Date.now() / 1000) + 60 * 60 * 8 }, env.JWT_SECRET);
        return reply(env, { token, user: { id: rows[0].id, name: rows[0].full_name, role: rows[0].role }, shop: { id: rows[0].shop_id, name: rows[0].shop_name, status: rows[0].shop_status } });
      }

      if (url.pathname === "/api/owner/me" && request.method === "GET") {
        const claims = await requireUser(request, env);
        if (!claims) return reply(env, { error: "Authentication required." }, 401);
        const rows = await sqlFor(env)`select s.id,s.name,s.slug,s.status,s.qr_token,p.purchase_min_paise,p.stamps_required,p.reward_title,p.reward_description,p.active as programme_active from shops s left join loyalty_programs p on p.shop_id=s.id where s.id=${claims.shopId} limit 1`;
        if (!rows.length) return reply(env, { error: "Shop not found." }, 404);
        return reply(env, { shop: rows[0], role: claims.role });
      }

      if (url.pathname === "/api/admin/shops/approve" && request.method === "POST") {
        if (!env.ADMIN_API_KEY || request.headers.get("x-admin-key") !== env.ADMIN_API_KEY) {
          return reply(env, { error: "Admin authorization required." }, 401);
        }
        const body = await readJson(request);
        if (!body || typeof body.shopId !== "string" || !/^[0-9a-f-]{36}$/i.test(body.shopId)) {
          return reply(env, { error: "Valid shopId required." }, 400);
        }
        const rows = await sqlFor(env)`update shops set status='active',updated_at=now() where id=${body.shopId} and status='pending' returning id,name,status,qr_token`;
        if (!rows.length) return reply(env, { error: "Pending shop not found." }, 404);
        return reply(env, { ok: true, shop: rows[0] });
      }

      if (url.pathname === "/api/public/shop" && request.method === "GET") {
        const token = url.searchParams.get("qr");
        if (!token || !/^[0-9a-f-]{36}$/i.test(token)) return reply(env, { error: "Valid QR token required." }, 400);
        const rows = await sqlFor(env)`
          select s.id,s.name,s.slug,p.purchase_min_paise,p.stamps_required,p.reward_title,p.reward_description
          from shops s left join loyalty_programs p on p.shop_id=s.id
          where s.qr_token=${token}::uuid and s.status='active' and coalesce(p.active,false)=true limit 1
        `;
        if (!rows.length) return reply(env, { error: "Shop QR is not active." }, 404);
        return reply(env, { shop: rows[0] });
      }

      return reply(env, { error: "Not found." }, 404);
    } catch (error) {
      console.error("RRC API error", error?.message || error);
      return reply(env, { error: "Request could not be completed. Check Worker configuration." }, 500);
    }
  }
};
