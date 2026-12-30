# Royal Reward Card backend foundation

This branch adds a separate Neon PostgreSQL schema and Cloudflare Worker API. It does not replace the current frontend, modify the existing Supabase project, or migrate/delete existing records.

## Included
- `neon/schema.sql`: shops, shop users, customers, configurable loyalty programs, invoice deduplication, stamps, redemptions, subscriptions, payments, expenses and audit logs.
- `worker/`: Cloudflare Worker using the Neon serverless driver.
- Initial endpoints: `GET /health`, active QR shop lookup, customer stamp summary.

## Account-side steps still required
1. Create a Neon PostgreSQL project and run `neon/schema.sql` in Neon SQL Editor.
2. Create a Cloudflare Worker from `worker/`.
3. Set Worker secret `DATABASE_URL` to the Neon pooled connection string. Never put this secret in browser code or GitHub.
4. Deploy and test `GET /health`.

## Before real customers use it
This is an initial backend foundation, not a complete production release. Owner/admin authentication, PIN enrollment, shop approval, invoice-based stamp issuance, reward redemption, subscription payment verification, rate limiting and audit-event wiring must be completed and tested. Customer phone-only lookup does not verify phone ownership; do not expose private customer data without stronger proof/consent. Keep the current Supabase project and data untouched. Migration requires an accessible source database and verified export.
