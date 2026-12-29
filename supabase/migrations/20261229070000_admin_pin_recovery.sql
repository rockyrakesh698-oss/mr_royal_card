-- Royal Reward Card: secure Super Admin PIN recovery.
-- The project stores admin PINs in public.admins.pin_hash, not app_settings.
-- Recovery secrets are bcrypt-hashed in the private schema and are never browser-readable.

create table if not exists private.admin_recovery_settings (
  singleton boolean primary key default true check (singleton),
  recovery_key_hash text not null,
  updated_at timestamptz not null default now()
);
create table if not exists private.admin_recovery_attempts (
  singleton boolean primary key default true check (singleton),
  failed_count integer not null default 0,
  locked_until timestamptz
);
insert into private.admin_recovery_settings(singleton,recovery_key_hash)
values (true, extensions.crypt('ROYAL-2026', extensions.gen_salt('bf',12)))
on conflict (singleton) do nothing;
insert into private.admin_recovery_attempts(singleton) values(true)
on conflict (singleton) do nothing;
revoke all on private.admin_recovery_settings from anon, authenticated;
revoke all on private.admin_recovery_attempts from anon, authenticated;

create or replace function public.admin_set_pin(p_pin text, p_current_pin text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_hash text;
begin
 if auth.uid() is null or not exists(select 1 from public.admins a where a.user_id=auth.uid()) then raise exception 'Admin access required' using errcode='42501'; end if;
 if coalesce(p_pin,'') !~ '^[0-9]{4}$' then raise exception 'New Admin PIN must be exactly 4 digits' using errcode='22023'; end if;
 select pin_hash into v_hash from public.admins where user_id=auth.uid() for update;
 if v_hash is not null and (coalesce(p_current_pin,'') !~ '^[0-9]{4,6}$' or extensions.crypt(p_current_pin,v_hash) <> v_hash) then raise exception 'Current Admin PIN is incorrect' using errcode='42501'; end if;
 update public.admins set pin_hash=extensions.crypt(p_pin,extensions.gen_salt('bf',12)) where user_id=auth.uid();
 delete from private.admin_pin_attempts where user_id=auth.uid();
 delete from private.admin_unlock_sessions where user_id=auth.uid();
 return jsonb_build_object('ok',true);
end $$;

create or replace function public.admin_verify_pin(p_pin text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_hash text; v_fail integer; v_locked timestamptz;
begin
 if auth.uid() is null or not exists(select 1 from public.admins a where a.user_id=auth.uid()) then raise exception 'Admin access required' using errcode='42501'; end if;
 select pin_hash into v_hash from public.admins where user_id=auth.uid();
 if v_hash is null then return jsonb_build_object('ok',false,'setup_required',true); end if;
 insert into private.admin_pin_attempts(user_id) values(auth.uid()) on conflict(user_id) do nothing;
 select failed_count,locked_until into v_fail,v_locked from private.admin_pin_attempts where user_id=auth.uid() for update;
 if v_locked is not null and v_locked>now() then return jsonb_build_object('ok',false,'locked_until',v_locked); end if;
 if coalesce(p_pin,'') !~ '^[0-9]{4,6}$' or extensions.crypt(p_pin,v_hash) <> v_hash then
  v_fail:=coalesce(v_fail,0)+1;
  update private.admin_pin_attempts set failed_count=v_fail,locked_until=case when v_fail>=5 then now()+interval '15 minutes' else null end where user_id=auth.uid();
  return jsonb_build_object('ok',false,'remaining_attempts',greatest(0,5-v_fail),'locked_until',case when v_fail>=5 then now()+interval '15 minutes' else null end);
 end if;
 update private.admin_pin_attempts set failed_count=0,locked_until=null where user_id=auth.uid();
 insert into private.admin_unlock_sessions(user_id,unlocked_until,updated_at) values(auth.uid(),now()+interval '8 hours',now())
 on conflict(user_id) do update set unlocked_until=excluded.unlocked_until,updated_at=now();
 return jsonb_build_object('ok',true);
end $$;

create or replace function public.admin_phone_pin_verify(p_phone text, p_pin text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_user uuid; v_hash text; v_fail integer; v_locked timestamptz;
begin
 if coalesce(p_phone,'') !~ '^[0-9]{10}$' or coalesce(p_pin,'') !~ '^[0-9]{4,6}$' then return jsonb_build_object('ok',false,'message','Invalid mobile number or PIN'); end if;
 select a.user_id,a.pin_hash into v_user,v_hash from public.admins a where a.admin_phone=p_phone;
 if v_user is null or v_hash is null then return jsonb_build_object('ok',false,'message','Invalid mobile number or PIN'); end if;
 insert into private.admin_pin_attempts(user_id) values(v_user) on conflict(user_id) do nothing;
 select failed_count,locked_until into v_fail,v_locked from private.admin_pin_attempts where user_id=v_user for update;
 if v_locked is not null and v_locked>now() then return jsonb_build_object('ok',false,'locked_until',v_locked); end if;
 if extensions.crypt(p_pin,v_hash) <> v_hash then
  v_fail:=coalesce(v_fail,0)+1;
  update private.admin_pin_attempts set failed_count=v_fail,locked_until=case when v_fail>=5 then now()+interval '15 minutes' else null end where user_id=v_user;
  return jsonb_build_object('ok',false,'remaining_attempts',greatest(0,5-v_fail),'locked_until',case when v_fail>=5 then now()+interval '15 minutes' else null end,'message','Invalid mobile number or PIN');
 end if;
 update private.admin_pin_attempts set failed_count=0,locked_until=null where user_id=v_user;
 insert into private.admin_unlock_sessions(user_id,unlocked_until,updated_at) values(v_user,now()+interval '8 hours',now())
 on conflict(user_id) do update set unlocked_until=excluded.unlocked_until,updated_at=now();
 return jsonb_build_object('ok',true,'user_id',v_user);
end $$;

create or replace function public.admin_set_pin_after_passkey(p_pin text)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
 if not public.admin_is_unlocked() then raise exception 'A verified passkey session is required' using errcode='42501'; end if;
 if coalesce(p_pin,'') !~ '^[0-9]{4}$' then raise exception 'Admin PIN must be exactly 4 digits' using errcode='22023'; end if;
 update public.admins set pin_hash=extensions.crypt(p_pin,extensions.gen_salt('bf',12)) where user_id=auth.uid();
 delete from private.admin_pin_attempts where user_id=auth.uid();
 delete from private.admin_unlock_sessions where user_id=auth.uid();
 return jsonb_build_object('ok',true);
end $$;

create or replace function public.admin_recover_pin(p_recovery_key text,p_new_pin text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_hash text; v_fail integer; v_locked timestamptz; v_uid uuid; v_admin_count integer;
begin
 if coalesce(p_new_pin,'') !~ '^[0-9]{4}$' then raise exception 'New Admin PIN must be exactly 4 digits' using errcode='22023'; end if;
 insert into private.admin_recovery_attempts(singleton) values(true) on conflict(singleton) do nothing;
 select failed_count,locked_until into v_fail,v_locked from private.admin_recovery_attempts where singleton=true for update;
 if v_locked is not null and v_locked>now() then return jsonb_build_object('ok',false,'locked',true,'message','Too many recovery attempts. Try again in 15 minutes.'); end if;
 select recovery_key_hash into v_hash from private.admin_recovery_settings where singleton=true;
 if v_hash is null or coalesce(p_recovery_key,'')='' or extensions.crypt(p_recovery_key,v_hash) <> v_hash then
  v_fail:=coalesce(v_fail,0)+1;
  update private.admin_recovery_attempts set failed_count=v_fail,locked_until=case when v_fail>=5 then now()+interval '15 minutes' else null end where singleton=true;
  return jsonb_build_object('ok',false,'remaining_attempts',greatest(0,5-v_fail),'message','Recovery code is incorrect.');
 end if;
 select count(*),(array_agg(user_id))[1] into v_admin_count,v_uid from public.admins;
 if v_admin_count<>1 then raise exception 'Recovery requires exactly one configured Super Admin account' using errcode='55000'; end if;
 update public.admins set pin_hash=extensions.crypt(p_new_pin,extensions.gen_salt('bf',12)) where user_id=v_uid;
 delete from private.admin_pin_attempts where user_id=v_uid;
 delete from private.admin_unlock_sessions where user_id=v_uid;
 update private.admin_recovery_attempts set failed_count=0,locked_until=null where singleton=true;
 return jsonb_build_object('ok',true);
end $$;

create or replace function public.admin_change_recovery_key(p_current_key text,p_new_key text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_hash text;
begin
 if not public.admin_is_unlocked() then raise exception 'Verified Admin session required' using errcode='42501'; end if;
 if length(coalesce(p_new_key,''))<12 then raise exception 'Recovery key must be at least 12 characters' using errcode='22023'; end if;
 select recovery_key_hash into v_hash from private.admin_recovery_settings where singleton=true for update;
 if v_hash is null or extensions.crypt(coalesce(p_current_key,''),v_hash)<>v_hash then raise exception 'Current recovery key is incorrect' using errcode='42501'; end if;
 update private.admin_recovery_settings set recovery_key_hash=extensions.crypt(p_new_key,extensions.gen_salt('bf',12)),updated_at=now() where singleton=true;
 update private.admin_recovery_attempts set failed_count=0,locked_until=null where singleton=true;
 return jsonb_build_object('ok',true);
end $$;

revoke all on function public.admin_recover_pin(text,text) from public;
grant execute on function public.admin_recover_pin(text,text) to anon,authenticated;
revoke all on function public.admin_set_pin_after_passkey(text) from public,anon;
grant execute on function public.admin_set_pin_after_passkey(text) to authenticated;
revoke all on function public.admin_change_recovery_key(text,text) from public,anon;
grant execute on function public.admin_change_recovery_key(text,text) to authenticated;
