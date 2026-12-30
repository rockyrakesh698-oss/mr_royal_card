# Deployment and security checklist

## Current implementation status
- [x] Separate Neon schema drafted.
- [x] Cloudflare Worker project files added.
- [x] Database health endpoint added.
- [x] Public active-shop QR lookup added.
- [x] Removed phone-only customer balance lookup because a phone number alone does not prove account ownership.
- [ ] Neon database created and schema executed.
- [ ] Cloudflare Worker deployed and DATABASE_URL secret configured.
- [ ] Admin login with secure hashed PIN/JWT.
- [ ] Owner registration/login with secure PIN/JWT.
- [ ] Super Admin approval and QR activation.
- [ ] Owner dashboard, staff permissions and shop-isolated APIs.
- [ ] Invoice-based stamp issuance with duplicate invoice protection.
- [ ] Reward redemption with concurrency-safe balance checks.
- [ ] Customer balance display with a safe consent/verification design.
- [ ] Subscription payment collection and verified activation.
- [ ] End-to-end tests and production security review.

## Account setup
1. In Neon, create a PostgreSQL project in the Mumbai region if available.
2. Open SQL Editor and run `neon/schema.sql`.
3. Copy the pooled connection string from Neon. Keep it private.
4. In Cloudflare, create a Worker named `royal-reward-card-api`.
5. Deploy the Worker source from `worker/src/index.js` with `worker/wrangler.toml`.
6. Add `DATABASE_URL` as an encrypted Worker secret, not as a plain variable.
7. Set `ALLOWED_ORIGIN` to the exact production frontend origin.
8. Test `GET /health`; only a successful response confirms the API can reach Neon.

## Important
- Do not paste database URLs, passwords, API keys or PINs into chat or commit them to GitHub.
- Do not change the production frontend config to point to this API until the API routes and authentication are complete and tested.
- The old Supabase project remains untouched. Existing data has not been migrated.
- Phone-only access without OTP is convenient but does not verify ownership. Avoid showing sensitive customer details or allowing reward redemption solely from a typed phone number.
- ₹299 is the initial monthly plan price in the schema. Payment provider integration and payment verification are not yet implemented.
