create unique index if not exists shops_owner_auth_user_unique
  on public.shops(owner_id)
  where owner_id is not null;

create or replace function public.owner_pin_session_from_auth()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_shop_id uuid;
  v_token text;
  v_expiry timestamptz;
begin
  if auth.uid() is null then
    raise exception 'Passkey sign-in is required' using errcode='42501';
  end if;

  select s.id into v_shop_id
  from public.shops s
  where s.owner_id=auth.uid()
    and s.owner_pin_hash is not null
  limit 1;

  if v_shop_id is null then
    raise exception 'This passkey is not linked to a shop owner. Use Phone + PIN login.';
  end if;

  v_token:=encode(extensions.gen_random_bytes(32),'hex');
  v_expiry:=now()+interval '14 days';

  insert into private.owner_pin_sessions(token_hash,shop_id,expires_at)
  values(
    encode(extensions.digest(convert_to(v_token,'UTF8'),'sha256'),'hex'),
    v_shop_id,
    v_expiry
  );

  return jsonb_build_object(
    'ok',true,
    'session_token',v_token,
    'shop_id',v_shop_id,
    'expires_at',v_expiry
  );
end;
$$;

revoke all on function public.owner_pin_session_from_auth() from public,anon;
grant execute on function public.owner_pin_session_from_auth() to authenticated;
