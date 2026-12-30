# Royal Reward Card backend foundation

This branch adds a separate Neon PostgreSQL schema and Cloudflare Worker API. It does not replace the current frontend, modify the existing Supabase project, or migrate/delete existing records.

## Included

- `neon/schema.sql`: shops, shop users, customers, configurable loyalty programs, invoice deduplication, stamps, redemptions, subscriptions, payments, expenses and audit logs.
- `worker/`: Cloudflare Worker using the Neon serverless driver.
- Implemented endpoints:
  - `GET /health`: verifies Worker-to-Neon database connectivity.
  - `GET /api/public/shop?qr=<token>`: returns limited public details only for an active shop QR and active loyalty programme.
- CORS is restricted to the configured `ALLOWED_ORIGIN` (defaults to the current GitHub Pages origin).
- No customer balance or stamp history is exposed by phone-number-only lookup.

## Account-side setup still required

1. Create a Neon PostgreSQL project and open its SQL Editor.
2. Run the complete contents of `neon/schema.sql` once in that new database.
3. Create a Cloudflare Worker using the files in `worker/`.
4. Add Worker secret `DATABASE_URL` using the Neon pooled connection string. Never paste this secret into chat, browser code, or GitHub.
5. Set the Worker variable `ALLOWED_ORIGIN` to the exact production frontend origin.
6. Deploy and test `GET /health`; it must report `database: connected`.
7. Test the public QR lookup only with an active shop QR.

## Not production-complete yet

Owner/admin authentication, PIN enrollment, shop registration and approval, invoice-based stamp issuance, reward redemption, subscription payment verification, rate limiting, and audit-event wiring still need implementation and security testing. Do not enable real customer use until these are completed.

## Data safety

The current Supabase project and its data remain untouched. This branch does not perform a migration or destructive reset. Migration requires an accessible source database, a verified export, and reconciliation before any production switch.
