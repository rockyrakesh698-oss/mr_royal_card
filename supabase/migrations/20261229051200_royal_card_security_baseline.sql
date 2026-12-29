-- Royal Reward Card security and scan workflow.
-- Safe to reapply: policy/function/index operations are idempotent and no rows are deleted.
begin;

alter table public.shops enable row level security;
alter table public.scans enable row level security;
alter table public.rewards enable row level security;
alter table public.admins enable row level security;
alter table public.categories enable row level security;
alter table public.category_items enable row level security;
alter table public.shop_items enable row level security;
alter table public.profiles enable row level security;

drop policy if exists "admin manages shops" on public.shops;
drop policy if exists "owner reads own shop" on public.shops;
drop policy if exists "owners and admins read shops" on public.shops;
drop policy if exists "customers read active shops" on public.shops;
drop policy if exists "admins manage shops" on public.shops;
drop policy if exists "visible shops" on public.shops;
create policy "visible shops" on public.shops for select to authenticated
using (expires_on >= current_date or owner_id=(select auth.uid())
  or exists(select 1 from public.admins a where a.user_id=(select auth.uid())));

drop policy if exists "customer reads own scans" on public.scans;
drop policy if exists "customers owners admins read scans" on public.scans;
create policy "customers owners admins read scans" on public.scans for select to authenticated
using (customer_id=(select auth.uid())
  or exists(select 1 from public.shops s where s.id=scans.shop_id and s.owner_id=(select auth.uid()))
  or exists(select 1 from public.admins a where a.user_id=(select auth.uid())));

drop policy if exists "customer reads own rewards" on public.rewards;
drop policy if exists "customers owners admins read rewards" on public.rewards;
create policy "customers owners admins read rewards" on public.rewards for select to authenticated
using (customer_id=(select auth.uid())
  or exists(select 1 from public.shops s where s.id=rewards.shop_id and s.owner_id=(select auth.uid()))
  or exists(select 1 from public.admins a where a.user_id=(select auth.uid())));

drop policy if exists "anyone reads categories" on public.categories;
drop policy if exists "public reads categories" on public.categories;
create policy "public reads categories" on public.categories for select to anon,authenticated using(true);

drop policy if exists "anyone reads category items" on public.category_items;
drop policy if exists "public reads category items" on public.category_items;
create policy "public reads category items" on public.category_items for select to anon,authenticated using(true);

drop policy if exists "owner edits shop items" on public.shop_items;
drop policy if exists "anyone reads shop items" on public.shop_items;
drop policy if exists "public reads shop items" on public.shop_items;
drop policy if exists "owners insert shop items" on public.shop_items;
drop policy if exists "owners update shop items" on public.shop_items;
drop policy if exists "owners delete shop items" on public.shop_items;
create policy "public reads shop items" on public.shop_items for select to anon,authenticated using(true);
create policy "owners insert shop items" on public.shop_items for insert to authenticated
with check(exists(select 1 from public.shops s where s.id=shop_items.shop_id and s.owner_id=(select auth.uid())));
create policy "owners update shop items" on public.shop_items for update to authenticated
using(exists(select 1 from public.shops s where s.id=shop_items.shop_id and s.owner_id=(select auth.uid())))
with check(exists(select 1 from public.shops s where s.id=shop_items.shop_id and s.owner_id=(select auth.uid())));
create policy "owners delete shop items" on public.shop_items for delete to authenticated
using(exists(select 1 from public.shops s where s.id=shop_items.shop_id and s.owner_id=(select auth.uid())));

drop policy if exists "user edits own profile" on public.profiles;
drop policy if exists "user reads own profile" on public.profiles;
drop policy if exists "users read own profile" on public.profiles;
drop policy if exists "users create own profile" on public.profiles;
drop policy if exists "users update own profile" on public.profiles;
create policy "users read own profile" on public.profiles for select to authenticated using(user_id=(select auth.uid()));
create policy "users create own profile" on public.profiles for insert to authenticated with check(user_id=(select auth.uid()));
create policy "users update own profile" on public.profiles for update to authenticated
using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));

drop policy if exists "users read own admin membership" on public.admins;
create policy "users read own admin membership" on public.admins for select to authenticated using(user_id=(select auth.uid()));

revoke all on public.shops,public.scans,public.rewards,public.admins,
 public.categories,public.category_items,public.shop_items,public.profiles from anon,authenticated;
grant select(id,name,category,reward_after,reward_type,reward_text,expires_on) on public.shops to authenticated;
grant select on public.scans,public.rewards,public.admins to authenticated;
grant select on public.categories,public.category_items,public.shop_items to anon,authenticated;
grant insert,update,delete on public.shop_items to authenticated;
grant select(user_id,full_name),insert(user_id,full_name),update(full_name) on public.profiles to authenticated;

create or replace function public.admin_activate(p_shop uuid,p_months integer)
returns date language plpgsql security definer set search_path=pg_catalog,public
as $$
declare new_date date;
begin
 if auth.uid() is null or not exists(select 1 from public.admins a where a.user_id=auth.uid()) then
  raise exception 'not authorized' using errcode='42501';
 end if;
 if p_months is null or p_months<1 or p_months>24 then
  raise exception 'months must be between 1 and 24' using errcode='22023';
 end if;
 update public.shops set expires_on=(greatest(expires_on,current_date)+make_interval(months=>p_months))::date
 where id=p_shop returning expires_on into new_date;
 if new_date is null then raise exception 'shop not found' using errcode='P0002'; end if;
 return new_date;
end $$;

create or replace function public.create_my_shop(
 p_name text,p_category text,p_lat double precision,p_lng double precision,
 p_reward_type text,p_reward_text text,p_reward_after integer
) returns uuid language plpgsql security definer set search_path=pg_catalog,public
as $$
declare new_id uuid;
begin
 if auth.uid() is null then raise exception 'sign in required' using errcode='42501'; end if;
 if length(trim(coalesce(p_name,''))) not between 2 and 100 then
  raise exception 'shop name must be 2 to 100 characters' using errcode='22023';
 end if;
 if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
  raise exception 'valid shop coordinates are required' using errcode='22023';
 end if;
 if p_reward_after is null or p_reward_after not between 1 and 100 then
  raise exception 'reward threshold must be between 1 and 100' using errcode='22023';
 end if;
 if p_category is not null and not exists(select 1 from public.categories c where c.name=p_category) then
  raise exception 'invalid shop category' using errcode='22023';
 end if;
 insert into public.shops(owner_id,name,category,lat,lng,reward_type,reward_text,reward_after,expires_on)
 values(auth.uid(),trim(p_name),p_category,p_lat,p_lng,coalesce(nullif(p_reward_type,''),'free_item'),
 nullif(trim(coalesce(p_reward_text,'')),''),p_reward_after,current_date-1) returning id into new_id;
 return new_id;
end $$;

create or replace function public.owner_scans(p_shop uuid)
returns table(scanned_at timestamptz,customer text,free boolean)
language plpgsql security definer set search_path=pg_catalog,public
as $$
begin
 if auth.uid() is null or not exists(select 1 from public.shops s where s.id=p_shop and s.owner_id=auth.uid()) then
  raise exception 'not authorized for this shop' using errcode='42501';
 end if;
 return query
 select sc.scanned_at,coalesce(nullif(p.full_name,''),'Customer'),false from public.scans sc
 left join public.profiles p on p.user_id=sc.customer_id where sc.shop_id=p_shop
 union all
 select r.claimed_at,coalesce(nullif(p.full_name,''),'Customer'),true from public.rewards r
 left join public.profiles p on p.user_id=r.customer_id where r.shop_id=p_shop
 order by 1 desc limit 200;
end $$;

create or replace function public.miss_you_list()
returns table(customer_id uuid,shop_id uuid,shop_name text,message text,email text)
language plpgsql security definer set search_path=pg_catalog,public
as $$
begin
 if auth.uid() is null or not exists(select 1 from public.admins a where a.user_id=auth.uid()) then
  raise exception 'not authorized' using errcode='42501';
 end if;
 return query
 select u.id,s.id,s.name,replace(s.miss_you_text,'Rakesh',coalesce(p.full_name,'Friend')),u.email::text
 from public.shops s join public.scans sc on sc.shop_id=s.id
 join auth.users u on u.id=sc.customer_id left join public.profiles p on p.user_id=u.id
 where s.expires_on>=current_date
 group by u.id,s.id,s.name,s.miss_you_text,s.miss_you_days,p.full_name,p.last_miss_you
 having max(sc.scanned_at)<now()-make_interval(days=>s.miss_you_days)
 and (p.last_miss_you is null or p.last_miss_you<now()-interval '7 days');
end $$;

create or replace function public.owner_shop_qr(p_shop uuid)
returns table(shop_id uuid,shop_name text,qr_secret text)
language plpgsql security definer set search_path=pg_catalog,public
as $$
begin
 if auth.uid() is null or not exists(select 1 from public.shops s where s.id=p_shop
   and (s.owner_id=auth.uid() or exists(select 1 from public.admins a where a.user_id=auth.uid()))) then
  raise exception 'not authorized for this shop' using errcode='42501';
 end if;
 return query select s.id,s.name,s.secret from public.shops s where s.id=p_shop;
end $$;

drop function if exists public.do_scan(uuid,double precision,double precision);
create or replace function public.do_scan(p_shop uuid,p_secret text,p_lat double precision,p_lng double precision)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public
as $$
declare
 v_user uuid:=auth.uid(); v_shop public.shops%rowtype; v_distance double precision;
 v_last_activity timestamptz; v_last_reward timestamptz; v_count integer;
begin
 if v_user is null then raise exception 'sign in required' using errcode='42501'; end if;
 if p_secret is null or length(p_secret)<16 then return jsonb_build_object('ok',false,'msg','Invalid QR code'); end if;
 if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
  raise exception 'valid location is required' using errcode='22023';
 end if;
 select * into v_shop from public.shops s where s.id=p_shop and s.secret=p_secret for update;
 if not found then return jsonb_build_object('ok',false,'msg','Invalid QR code'); end if;
 if v_shop.expires_on<current_date then return jsonb_build_object('ok',false,'msg','This shop reward card is not active'); end if;
 if v_shop.lat is null or v_shop.lng is null then return jsonb_build_object('ok',false,'msg','Shop location is not configured'); end if;
 v_distance:=6371000*2*asin(sqrt(
  power(sin(radians(p_lat-v_shop.lat)/2),2)+cos(radians(v_shop.lat))*cos(radians(p_lat))*
  power(sin(radians(p_lng-v_shop.lng)/2),2)));
 if v_distance>150 then return jsonb_build_object('ok',false,'msg','You must be within 150 metres of the shop'); end if;
 select greatest(
  coalesce((select max(sc.scanned_at) from public.scans sc where sc.shop_id=p_shop and sc.customer_id=v_user),'-infinity'::timestamptz),
  coalesce((select max(r.claimed_at) from public.rewards r where r.shop_id=p_shop and r.customer_id=v_user),'-infinity'::timestamptz)
 ) into v_last_activity;
 if v_last_activity>now()-interval '12 hours' then return jsonb_build_object('ok',false,'msg','One scan per shop every 12 hours'); end if;
 select max(r.claimed_at) into v_last_reward from public.rewards r where r.shop_id=p_shop and r.customer_id=v_user;
 select count(*)::integer into v_count from public.scans sc
 where sc.shop_id=p_shop and sc.customer_id=v_user and sc.scanned_at>coalesce(v_last_reward,'-infinity'::timestamptz);
 if v_count>=greatest(v_shop.reward_after,1) then
  insert into public.rewards(shop_id,customer_id) values(p_shop,v_user);
  return jsonb_build_object('ok',true,'free',true,'count',v_count,'msg',coalesce(nullif(v_shop.reward_text,''),'Your reward is unlocked!'));
 end if;
 insert into public.scans(shop_id,customer_id) values(p_shop,v_user);
 return jsonb_build_object('ok',true,'free',false,'count',v_count+1,'msg','Visit recorded');
end $$;

revoke all on function public.admin_activate(uuid,integer) from public,anon,authenticated;
grant execute on function public.admin_activate(uuid,integer) to authenticated;
revoke all on function public.create_my_shop(text,text,double precision,double precision,text,text,integer) from public,anon,authenticated;
grant execute on function public.create_my_shop(text,text,double precision,double precision,text,text,integer) to authenticated;
revoke all on function public.owner_scans(uuid) from public,anon,authenticated;
grant execute on function public.owner_scans(uuid) to authenticated;
revoke all on function public.miss_you_list() from public,anon,authenticated;
grant execute on function public.miss_you_list() to authenticated;
revoke all on function public.owner_shop_qr(uuid) from public,anon,authenticated;
grant execute on function public.owner_shop_qr(uuid) to authenticated;
revoke all on function public.do_scan(uuid,text,double precision,double precision) from public,anon,authenticated;
grant execute on function public.do_scan(uuid,text,double precision,double precision) to authenticated;
revoke all on function public.rls_auto_enable() from public,anon,authenticated;

create index if not exists shops_owner_id_idx on public.shops(owner_id);
create index if not exists scans_shop_customer_scanned_at_idx on public.scans(shop_id,customer_id,scanned_at desc);
create index if not exists rewards_shop_customer_claimed_at_idx on public.rewards(shop_id,customer_id,claimed_at desc);
create index if not exists scans_customer_id_idx on public.scans(customer_id);
create index if not exists rewards_customer_id_idx on public.rewards(customer_id);
create index if not exists category_items_category_id_idx on public.category_items(category_id);

commit;
