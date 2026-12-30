# Royal Reward Card backend foundation

This branch adds a separate Neon PostgreSQL schema and Cloudflare Worker API. It does not replace the current frontend, modify the existing Supabase project, or migrate/delete existing records.

## Implemented API foundation

- `GET /health`: verifies Worker-to-Neon database connectivity.
- `POST /api/owner/register`: creates a pending shop, owner account and default loyalty programme. Requires a 6-digit PIN; PINs are PBKDF2-SHA-256 hashed with a random salt.
- `POST /api/owner/login`: verifies phone + PIN and returns an 8-hour signed JWT.
- `GET /api/owner/me`: returns the authenticated owner's shop and loyalty settings.
- `POST /api/admin/shops/approve`: activates a pending shop using the server-side `x-admin-key` secret.
- `GET /api/public/shop?qr=<token>`: returns limited public details only for an active shop QR and active loyalty programme.
- CORS defaults to the current GitHub Pages origin and can be set with `ALLOWED_ORIGIN`.
- Customer balances/stamp history are not exposed by phone-number-only lookup.

## Neon setup

1. Create a Neon PostgreSQL project and open its SQL Editor.
2. Run the complete contents of `neon/schema.sql` once in that new database.
3. Copy the **pooled** connection string into a Cloudflare Worker secret named `DATABASE_URL`. Never put it in browser code, GitHub, or chat.

## Cloudflare Worker configuration

Deploy the Worker from `worker/` and configure:

- Secret `DATABASE_URL`: Neon pooled connection string.
- Secret `JWT_SECRET`: long random secret (at least 32 random bytes).
- Secret `ADMIN_API_KEY`: long random secret used only by a trusted server-side admin process. Never embed it in a public website or browser JavaScript.
- Variable `ALLOWED_ORIGIN`: exact frontend origin, e.g. `https://rockyrakesh698-oss.github.io`.

Then test `GET /health`; it must report `database: connected`.

## Important security and readiness limits

This is an early API foundation, not a production-ready loyalty platform. Registration currently has no rate limiting, abuse protection, email/phone verification, or CAPTCHA. Admin approval is protected by a server-side shared secret, but a secure Super Admin web login/dashboard is not yet implemented. Do not expose `ADMIN_API_KEY` in the frontend.

Invoice-based stamp issuance, reward redemption, subscription payment verification, owner/staff management, audit-event wiring, and complete authorization tests still need implementation. Do not enable real customer use or accept payments until these are completed and security-tested.

## Data safety

The current Supabase project and its data remain untouched. This branch does not perform a migration or destructive reset. Migration requires an accessible source database, a verified export, and reconciliation before any production switch.
