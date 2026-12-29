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


-- CATEGORY MANAGER EXTENSIONS (2026-12)
-- Adds safe active flags and ordering while preserving legacy category IDs.
alter table public.categories add column if not exists is_active boolean not null default true;
alter table public.categories add column if not exists sort_order integer not null default 100;
alter table public.category_items add column if not exists is_active boolean not null default true;
alter table public.category_items add column if not exists sort_order integer not null default 100;

create or replace function public.rrc_admin_manage_category(
 p_action text,
 p_category_id bigint default null,
 p_category_name text default null,
 p_subcategory_id bigint default null,
 p_subcategory_name text default null,
 p_sort_order integer default 100
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_name text; v_id bigint; v_old text;
begin
 if not coalesce(public.admin_is_unlocked(),false) then raise exception 'Admin session is locked or expired.'; end if;
 if p_action='add_category' then
  if nullif(trim(p_category_name),'') is null then raise exception 'Category name is required.'; end if;
  insert into public.categories(name,sort_order,is_active) values(trim(p_category_name),p_sort_order,true) returning id into v_id;
  return jsonb_build_object('ok',true,'id',v_id);
 elsif p_action='rename_category' then
  select name into v_old from public.categories where id=p_category_id for update;
  if v_old is null then raise exception 'Category not found.'; end if;
  update public.categories set name=trim(p_category_name) where id=p_category_id returning id into v_id;
  update public.shops set category=trim(p_category_name) where category=v_old;
 elsif p_action='toggle_category' then
  update public.categories set is_active=not is_active where id=p_category_id returning name into v_name;
  if v_name is null then raise exception 'Category not found.'; end if;
 elsif p_action='add_subcategory' then
  if not exists(select 1 from public.categories where id=p_category_id) then raise exception 'Category not found.'; end if;
  if nullif(trim(p_subcategory_name),'') is null then raise exception 'Sub-category name is required.'; end if;
  insert into public.category_items(category_id,name,sort_order,is_active) values(p_category_id,trim(p_subcategory_name),p_sort_order,true) returning id into v_id;
  return jsonb_build_object('ok',true,'id',v_id);
 elsif p_action='rename_subcategory' then
  select name into v_old from public.category_items where id=p_subcategory_id and category_id=p_category_id for update;
  if v_old is null then raise exception 'Sub-category not found.'; end if;
  update public.category_items set name=trim(p_subcategory_name) where id=p_subcategory_id and category_id=p_category_id returning id into v_id;
  select name into v_name from public.categories where id=p_category_id;
  update public.shops set sub_category=trim(p_subcategory_name) where category=v_name and sub_category=v_old;
 elsif p_action='toggle_subcategory' then
  update public.category_items set is_active=not is_active where id=p_subcategory_id and category_id=p_category_id returning name into v_name;
  if v_name is null then raise exception 'Sub-category not found.'; end if;
 else raise exception 'Unsupported category action.';
 end if;
 return jsonb_build_object('ok',true,'id',coalesce(v_id,p_category_id));
end
$function$;
revoke all on function public.rrc_admin_manage_category(text,bigint,text,bigint,text,integer) from public;
grant execute on function public.rrc_admin_manage_category(text,bigint,text,bigint,text,integer) to authenticated;
