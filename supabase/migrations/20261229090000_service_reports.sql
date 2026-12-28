-- Part 18 (v0.15, Rules R29): Tallyforge under Run. A member buys it, connects their own Tallyforge company account
-- (they approve it on Tallyforge, OAuth 2 with PKCE, per jtc-connect-contract.md v1), and sees their machines' health
-- and reports here. Setup stays on Tallyforge. Tokens are stored only sealed by the server (the key comes from the
-- server's settings), and only api/services/forge.js uses them. Members reach only their own connection. Adds only.

alter table public.catalog_items add column if not exists service_reports boolean not null default false;

-- The offering in Run (added once; the Superadmin can edit or switch it off). Plant Monitoring stays for those who have it.
insert into public.catalog_items (pillar, key, item_group, tag, icon, title, body, sort, active, audiences, details, buy_mode, service_reports)
select 'run', 'tallyforge', 'ops', '', 'monitoring', 'Tallyforge',
  'Watch your machines and processes: their health, readings, limits and alerts, with reports you can read at a glance.',
  coalesce((select max(sort) from public.catalog_items where pillar = 'run'), 0) + 1, true,
  array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[],
  jsonb_build_object(
    'intro', 'Tallyforge watches every machine and process you add and tells you, in plain words, what is healthy and what needs you. Its reports show here on your Jaipur Technology dashboard.',
    'steps', jsonb_build_array('Buy it here. It is free for now', 'Press Connect to Forge and approve it on Tallyforge', 'Add your machines and processes on Tallyforge', 'See their health, readings and alerts here'),
    'benefits', jsonb_build_array('Health of every machine at a glance', 'Readings and limits over time', 'Alerts when something goes wrong', 'Plain-word hints on every number')),
  'buy', true
where not exists (select 1 from public.catalog_items where pillar = 'run' and (key = 'tallyforge' or title = 'Tallyforge'));

create table if not exists public.service_connections (
  id uuid primary key default gen_random_uuid(),
  member_offering_id uuid not null references public.member_offerings (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'connected', 'cancelled', 'ended')),
  -- While approval is pending: sha-256 of the state sent to Tallyforge, and the PKCE verifier, sealed
  state_hash text,
  sealed_verifier text,
  -- Once connected: the refresh token and the latest access token, both sealed by the server (useless without its secret)
  sealed_refresh text,
  sealed_token text,
  token_expires_at timestamptz,
  forge_connection_id text not null default '' check (char_length(forge_connection_id) <= 200),
  account_label text not null default '' check (char_length(account_label) <= 120),
  connected_at timestamptz, ended_at timestamptz,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists service_connections_offering_idx on public.service_connections (member_offering_id, created_at desc);
create unique index if not exists service_connections_state_idx on public.service_connections (state_hash) where state_hash is not null;
alter table public.service_connections enable row level security;
revoke all on public.service_connections from anon, authenticated;

-- The newest connection of a member's purchase
create or replace function public.service_connection_of(p_member_offering_id uuid) returns public.service_connections
language sql stable security definer set search_path = public as $$
  select * from public.service_connections where member_offering_id = p_member_offering_id order by created_at desc limit 1
$$;

-- What the member's page shows: the purchase and the state of its connection, never a token
create or replace function public.my_service_connection(p_member_offering_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; m public.member_offerings; s public.service_connections;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into m from public.member_offerings where id = p_member_offering_id and user_id = me.id;
  if m.id is null then raise exception 'This is not in your account.' using errcode = 'P0002'; end if;
  s := public.service_connection_of(m.id);
  return jsonb_build_object('offeringStatus', m.status,
    'status', case when s.id is null then 'not_connected' else s.status end,
    'accountLabel', nullif(s.account_label, ''), 'connectedAt', s.connected_at, 'endedAt', s.ended_at);
end $$;

-- Asked by api/services/forge.js as the signed-in member (R29.3); nobody else gets an answer.
--   start  {memberOfferingId, stateHash, sealedVerifier}  opens a pending approval (30 minutes)
--   finish {stateHash}                                    the member's own pending approval: its sealed verifier
--   save   {stateHash, sealedRefresh, sealedToken, tokenExpiresAt, connectionId, accountLabel}
--   cancel {stateHash}
--   use    {memberOfferingId}   the sealed tokens of a live connection
--   cache  {memberOfferingId, sealedToken, tokenExpiresAt}   a fresh access token
--   end    {memberOfferingId}   the connection ended (from either side): tokens are deleted
create or replace function public.service_connection_step(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.member_offerings; s public.service_connections; v_step text := coalesce(p ->> 'step', '');
        v_hash text := nullif(p ->> 'stateHash', ''); v_sealed text := '^[A-Za-z0-9_-]{8,40}\.[A-Za-z0-9_-]{8,}$';  -- and 6,000 characters at most, checked below
begin
  me := public.require_role(array['customer', 'provider']);
  if v_step in ('finish', 'save', 'cancel') then
    if v_hash is null or v_hash !~ '^[0-9a-f]{64}$' then raise exception 'That approval was not found. Start again from your dashboard.' using errcode = 'P0002'; end if;
    select * into s from public.service_connections where state_hash = v_hash and status = 'pending' and user_id = me.id;
    if s.id is null then raise exception 'That approval was not found, or was already used. Start again from your dashboard.' using errcode = 'P0002'; end if;
    if s.created_at < now() - interval '30 minutes' then
      update public.service_connections set status = 'cancelled', state_hash = null, sealed_verifier = null, updated_at = now() where id = s.id;
      raise exception 'That approval took too long. Start again from your dashboard.' using errcode = 'P0002';
    end if;
    select * into m from public.member_offerings where id = s.member_offering_id and user_id = me.id;
  else
    begin
      select * into m from public.member_offerings where id = (p ->> 'memberOfferingId')::uuid and user_id = me.id;
    exception when others then m := null; end;
  end if;
  if m.id is null then raise exception 'This is not in your account.' using errcode = 'P0002'; end if;
  if m.status <> 'active' and v_step not in ('end', 'cancel') then raise exception 'This service has ended on your account.' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.catalog_items c where c.id = m.item_id and c.service_reports) then
    raise exception 'This service has no reports to connect.' using errcode = '22023';
  end if;

  if v_step = 'start' then
    if v_hash is null or v_hash !~ '^[0-9a-f]{64}$' or coalesce(p ->> 'sealedVerifier', '') !~ v_sealed or length(p ->> 'sealedVerifier') > 6000 then raise exception 'Start again from your dashboard.' using errcode = '22023'; end if;
    update public.service_connections set status = 'cancelled', state_hash = null, sealed_verifier = null, updated_at = now() where member_offering_id = m.id and status = 'pending';
    insert into public.service_connections (member_offering_id, user_id, status, state_hash, sealed_verifier) values (m.id, me.id, 'pending', v_hash, p ->> 'sealedVerifier') returning * into s;
    return jsonb_build_object('memberOfferingId', m.id);
  elsif v_step = 'finish' then
    return jsonb_build_object('memberOfferingId', m.id, 'sealedVerifier', s.sealed_verifier, 'memberId', me.id);
  elsif v_step = 'save' then
    if coalesce(p ->> 'sealedRefresh', '') !~ v_sealed or coalesce(p ->> 'sealedToken', '') !~ v_sealed or length(p ->> 'sealedRefresh') > 6000 or length(p ->> 'sealedToken') > 6000 then raise exception 'The approval could not be saved.' using errcode = '22023'; end if;
    -- A new approval replaces the purchase's old connection
    update public.service_connections set status = 'ended', ended_at = now(), sealed_refresh = null, sealed_token = null, token_expires_at = null, updated_at = now()
      where member_offering_id = m.id and status = 'connected';
    update public.service_connections set status = 'connected', state_hash = null, sealed_verifier = null,
      sealed_refresh = p ->> 'sealedRefresh', sealed_token = p ->> 'sealedToken', token_expires_at = (p ->> 'tokenExpiresAt')::timestamptz,
      forge_connection_id = left(coalesce(p ->> 'connectionId', ''), 200), account_label = left(coalesce(p ->> 'accountLabel', ''), 120),
      connected_at = now(), updated_at = now() where id = s.id;
    return jsonb_build_object('memberOfferingId', m.id, 'status', 'connected');
  elsif v_step = 'cancel' then
    update public.service_connections set status = 'cancelled', state_hash = null, sealed_verifier = null, updated_at = now() where id = s.id;
    return jsonb_build_object('memberOfferingId', m.id, 'status', 'cancelled');
  elsif v_step = 'use' then
    s := public.service_connection_of(m.id);
    if s.id is null or s.status <> 'connected' or s.sealed_refresh is null then raise exception 'Not connected yet.' using errcode = 'P0003'; end if;
    return jsonb_build_object('memberOfferingId', m.id, 'sealedRefresh', s.sealed_refresh, 'sealedToken', s.sealed_token, 'tokenExpiresAt', s.token_expires_at);
  elsif v_step = 'cache' then
    if coalesce(p ->> 'sealedToken', '') !~ v_sealed or length(p ->> 'sealedToken') > 6000 then raise exception 'Bad token.' using errcode = '22023'; end if;
    s := public.service_connection_of(m.id);
    if s.id is null or s.status <> 'connected' then raise exception 'Not connected yet.' using errcode = 'P0003'; end if;
    update public.service_connections set sealed_token = p ->> 'sealedToken', token_expires_at = (p ->> 'tokenExpiresAt')::timestamptz, updated_at = now() where id = s.id;
    return jsonb_build_object('memberOfferingId', m.id);
  elsif v_step = 'end' then
    s := public.service_connection_of(m.id);
    if s.id is null or s.status <> 'connected' then return jsonb_build_object('memberOfferingId', m.id, 'status', coalesce(s.status, 'not_connected')); end if;
    update public.service_connections set status = 'ended', ended_at = now(), sealed_refresh = null, sealed_token = null, token_expires_at = null, updated_at = now() where id = s.id;
    return jsonb_build_object('memberOfferingId', m.id, 'status', 'ended');
  end if;
  raise exception 'Unknown step.' using errcode = '22023';
end $$;

-- A connection whose purchase ends is closed too, and its tokens deleted
create or replace function public.end_service_connection_with_purchase() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'ended' and old.status <> 'ended' then
    update public.service_connections set status = case when status = 'pending' then 'cancelled' else 'ended' end, ended_at = now(),
      sealed_refresh = null, sealed_token = null, token_expires_at = null, sealed_verifier = null, state_hash = null, updated_at = now()
      where member_offering_id = new.id and status in ('pending', 'connected');
  end if;
  return new;
end $$;
drop trigger if exists member_offering_ends_connection on public.member_offerings;
create trigger member_offering_ends_connection after update of status on public.member_offerings
  for each row execute function public.end_service_connection_with_purchase();

-- The team's read-only view: who bought a service with reports and whether they are connected (no access shown)
create or replace function public.admin_service_connections() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['superadmin', 'staff']);
  return coalesce((select jsonb_agg(jsonb_build_object(
      'memberOfferingId', m.id, 'title', m.title, 'offeringStatus', m.status, 'since', m.created_at, 'ref', nullif(m.request_ref, ''),
      'member', jsonb_build_object('id', p.id, 'name', p.full_name, 'company', p.company, 'email', p.email),
      'status', coalesce(s.status, 'not_connected'), 'accountLabel', nullif(s.account_label, ''), 'connectedAt', s.connected_at, 'endedAt', s.ended_at)
      order by m.created_at desc)
    from public.member_offerings m join public.catalog_items c on c.id = m.item_id join public.profiles p on p.id = m.user_id
    left join lateral (select * from public.service_connections x where x.member_offering_id = m.id order by x.created_at desc limit 1) s on true
    where c.service_reports), '[]'::jsonb);
end $$;

-- The member's item says whether it has reports
create or replace function public.member_offering_json(m public.member_offerings) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', m.id, 'pillar', m.pillar, 'key', m.item_key, 'title', m.title, 'icon', m.icon, 'kind', m.kind,
    'planName', nullif(m.plan_name, ''), 'quantity', m.quantity, 'status', m.status, 'requestRef', nullif(m.request_ref, ''), 'since', m.created_at,
    'months', m.rental_months, 'order', nullif(m.order_summary, '{}'::jsonb), 'reports', coalesce(c.service_reports, false),
    'connection', case when coalesce(c.service_reports, false) then (select jsonb_build_object('status', s.status, 'accountLabel', nullif(s.account_label, ''))
                     from public.service_connections s where s.member_offering_id = m.id order by s.created_at desc limit 1) end,
    'body', c.body, 'details', coalesce(c.details, '{}'::jsonb))
  from (select 1) x left join public.catalog_items c on c.id = m.item_id
$$;

do $$
declare f text;
begin
  execute 'revoke execute on function public.service_connection_of(uuid) from public, anon, authenticated';
  execute 'revoke execute on function public.end_service_connection_with_purchase() from public, anon, authenticated';
  foreach f in array array['my_service_connection(uuid)', 'service_connection_step(jsonb)', 'admin_service_connections()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
