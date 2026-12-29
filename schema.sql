-- Royal Reward Card: non-destructive compatibility / hardening migration
-- Existing records and IDs are preserved. Existing application tables are reused:
-- profiles = customer profiles; scans = stamp ledger; rewards = redeemed rewards.
-- admin_qr_slots = QR inventory; payment_requests / recharge_history / app_settings
-- remain the canonical payment and settings tables.
begin;

create index if not exists rrc_profiles_phone_idx on public.profiles(phone);
create index if not exists rrc_scans_shop_customer_time_idx on public.scans(shop_id, customer_id, scanned_at desc);
create index if not exists rrc_scans_time_idx on public.scans(scanned_at desc);
create index if not exists rrc_rewards_shop_customer_time_idx on public.rewards(shop_id, customer_id, claimed_at desc);
create index if not exists rrc_payments_status_time_idx on public.payment_requests(status, created_at desc);
create index if not exists rrc_recharges_shop_time_idx on public.recharge_history(shop_id, created_at desc);
create index if not exists rrc_qr_slots_shop_idx on public.admin_qr_slots(shop_id);

-- Sensitive operational tables are accessed through existing SECURITY DEFINER RPCs.
-- Keep direct browser table access closed; do not expose payment or QR secrets.
alter table public.payment_requests enable row level security;
alter table public.recharge_history enable row level security;
alter table public.app_settings enable row level security;
alter table public.admin_qr_slots enable row level security;

revoke all on public.payment_requests, public.recharge_history, public.app_settings, public.admin_qr_slots from anon, authenticated;

commit;

-- Important: do not rename/drop existing tables or replace current PIN/auth RPCs.
-- The 12-hour scan cooldown, reward logic, and shop activation remain in existing RPCs.
