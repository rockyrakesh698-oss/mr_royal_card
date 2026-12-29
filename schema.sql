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


-- PRO MAX CATEGORY MASTER (additive, QR-safe)
-- Legacy category rows are intentionally retained so existing shop records
-- and pre-printed QR URLs continue to resolve without any ID/code changes.
begin;
with seed(category_name, sub_names) as (values
('Food & Dining', '["Tea Point / Chai Shop","Coffee Shop / Cafe","Juice & Shake Bar","Bakery & Cake Shop","Fast Food / Street Food","Tiffin Center / Breakfast","Restaurant / Dine-In","Biryani Point","Sweet Shop / Mithai","Ice Cream & Desserts","Pickle & Homemade Foods","Dairy & Milk Products","Meat & Seafood Shop","Catering Services"]'::jsonb),
('Retail & Daily Needs', '["Kirana / General Store","Supermarket / Mini Mart","Fruits & Vegetables","Medical / Pharmacy","Clothing & Apparel","Footwear Store","Mobile & Accessories","Electronics & Appliances","Hardware & Electricals","Stationery & Gift Shop","Optical & Eyewear","Jewellery & Watch Store","Pooja & Festival Store"]'::jsonb),
('Beauty, Salon & Wellness', '["Men''s Salon / Barbershop","Women''s Beauty Parlour","Unisex Salon & Spa","Gym & Fitness Center","Yoga & Wellness Studio","Skin & Dental Clinic","Ayurvedic & Herbal Store","Diagnostic Center"]'::jsonb),
('Automotive & Services', '["Car Wash & Detailing","Bike Service & Repair","Car Service & Garage","Tyre & Battery Shop","Fuel / EV Charging Station","Driving School"]'::jsonb),
('Home, Tech & Local Services', '["Laundry & Dry Cleaning","Tailoring & Boutique","Xerox / Printing & Studio","AC / Appliance Repair","Plumber & Electrician","Water Bottle / Can Delivery","Courier & Logistics","Computer & Laptop Repair"]'::jsonb),
('Pets & Lifestyle', '["Pet Shop & Accessories","Pet Grooming & Vet","Flower Shop / Nursery","Bookstore / Library","Sports & Gaming Zone","Event Planners & Decorators"]'::jsonb),
('Other / Custom', '[]'::jsonb)
)
insert into public.categories(name)
select s.category_name from seed s
where not exists(select 1 from public.categories c where c.name=s.category_name);

with seed(category_name, sub_names) as (values
('Food & Dining', '["Tea Point / Chai Shop","Coffee Shop / Cafe","Juice & Shake Bar","Bakery & Cake Shop","Fast Food / Street Food","Tiffin Center / Breakfast","Restaurant / Dine-In","Biryani Point","Sweet Shop / Mithai","Ice Cream & Desserts","Pickle & Homemade Foods","Dairy & Milk Products","Meat & Seafood Shop","Catering Services"]'::jsonb),
('Retail & Daily Needs', '["Kirana / General Store","Supermarket / Mini Mart","Fruits & Vegetables","Medical / Pharmacy","Clothing & Apparel","Footwear Store","Mobile & Accessories","Electronics & Appliances","Hardware & Electricals","Stationery & Gift Shop","Optical & Eyewear","Jewellery & Watch Store","Pooja & Festival Store"]'::jsonb),
('Beauty, Salon & Wellness', '["Men''s Salon / Barbershop","Women''s Beauty Parlour","Unisex Salon & Spa","Gym & Fitness Center","Yoga & Wellness Studio","Skin & Dental Clinic","Ayurvedic & Herbal Store","Diagnostic Center"]'::jsonb),
('Automotive & Services', '["Car Wash & Detailing","Bike Service & Repair","Car Service & Garage","Tyre & Battery Shop","Fuel / EV Charging Station","Driving School"]'::jsonb),
('Home, Tech & Local Services', '["Laundry & Dry Cleaning","Tailoring & Boutique","Xerox / Printing & Studio","AC / Appliance Repair","Plumber & Electrician","Water Bottle / Can Delivery","Courier & Logistics","Computer & Laptop Repair"]'::jsonb),
('Pets & Lifestyle', '["Pet Shop & Accessories","Pet Grooming & Vet","Flower Shop / Nursery","Bookstore / Library","Sports & Gaming Zone","Event Planners & Decorators"]'::jsonb),
('Other / Custom', '[]'::jsonb)
)
insert into public.category_items(category_id,name)
select c.id, sub.name
from seed s
join public.categories c on c.name=s.category_name
cross join lateral jsonb_array_elements_text(s.sub_names) as sub(name)
where not exists(select 1 from public.category_items ci where ci.category_id=c.id and ci.name=sub.name);

-- Category validation now follows the database master list, so future admin
-- category/sub-category additions do not require editing this function.
create or replace function public.rrc_valid_business_type(p_category text,p_sub_category text)
returns boolean language sql stable set search_path=''
as $function$
 select exists (
  select 1 from public.categories c
  join public.category_items ci on ci.category_id=c.id
  where c.name=p_category and ci.name=p_sub_category
 )
$function$;
commit;
