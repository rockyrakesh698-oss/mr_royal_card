# Royal Reward Card

Static HTML + Supabase app deployed on Vercel.

## Current flows
- Customer: create account/sign in, view active shop cards, track verified visits.
- Shop owner: register one shop, wait for administrator activation, display the shop's unique QR, review visit/reward history.
- Administrator: activate a shop for 1–24 months.
- QR scans require an authenticated customer, the shop-specific QR secret, browser location within 150 metres, and a 12-hour cooldown. Five visits are collected; the following (sixth) visit redeems the configured reward.

## Supabase configuration
`config.js` contains only the project's public Supabase URL and publishable browser key. These are intended to be visible in browser code. Never place a Supabase service-role key or secret key in this repository or any `NEXT_PUBLIC_*` / browser variable.

The live Supabase project already has the schema and security migrations applied. The migration SQL is stored in `supabase/migrations/` for version control and future setup. Do not run a schema reset or drop existing tables.

## First administrator setup
Admin membership is intentionally not self-service. Sign up and confirm the account using the intended administrator email, then run this once in the Supabase SQL Editor, replacing the placeholder with that exact account email:

```sql
insert into public.admins (user_id)
select id from auth.users where lower(email) = lower('ADMIN_EMAIL')
on conflict (user_id) do nothing;
```

Do not create an admin signup form or grant users the ability to insert into `public.admins`.

## Deploy
Vercel serves this project as a static site from the repository root. Push to `main` only after preview testing. Keep Vercel deployment protection enabled for previews. Production environment currently needs no server-side service-role secret.
