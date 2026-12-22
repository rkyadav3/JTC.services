-- Jaipur Technology Portal: Marketplace (v0.3)
-- Vendors (software & hardware), Pines providers (services) and resellers
-- (system houses, SIs, engineers) list offerings once a Superadmin approves
-- them. Signed-in customers place purchase orders or enquiries, and chat with
-- providers on the platform. Run after 20261221090000_jaipur_portal.sql.
--
-- Same security model as the main file: Row Level Security on every table,
-- SELECT policies only, and every change goes through a function below.
-- "Buy" places a purchase order request; no money moves through the portal.

-- ───────────────────────────── Tables ─────────────────────────────

-- Requests for selling access, and the Superadmin's decision
create table if not exists public.seller_access (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('vendor', 'pines', 'reseller')),
  org_name text not null check (char_length(org_name) between 2 and 160),
  focus text not null default '' check (char_length(focus) <= 120),
  gst_id text not null default '' check (char_length(gst_id) <= 40),
  note text not null default '' check (char_length(note) <= 500),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'revoked')),
  decided_by_name text not null default '',
  decided_at timestamptz,
  created_at timestamptz not null default now()
);
-- One open (pending or approved) request per person and kind
create unique index if not exists seller_access_open_idx on public.seller_access (user_id, kind) where status in ('pending', 'approved');

-- Products, software, services and projects offered in the marketplace
create table if not exists public.listings (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('vendor', 'pines', 'reseller')),
  item_type text not null check (item_type in ('software', 'hardware', 'service', 'product')),
  category text not null default '' check (char_length(category) <= 60),
  pillar text check (pillar in ('grow', 'run', 'visibility', 'finance')),
  title text not null check (char_length(title) between 3 and 140),
  summary text not null default '' check (char_length(summary) <= 600),
  price_text text not null check (char_length(price_text) between 1 and 60),
  provider_name text not null default '' check (char_length(provider_name) <= 160),
  active boolean not null default true,
  hidden_by_admin boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists listings_owner_idx on public.listings (owner_id);
create index if not exists listings_pillar_idx on public.listings (pillar);

-- Type 1 provider profile: freelancer or organization, what they offer, and any
-- support duties Jaipur Technology gave them (Rules R1.4, R1.6)
create table if not exists public.provider_profiles (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  provider_kind text not null default 'organization' check (provider_kind in ('freelancer', 'organization')),
  org_name text not null default '' check (char_length(org_name) <= 160),
  capabilities text[] not null default '{}',
  support_scopes text[] not null default '{}',
  about text not null default '' check (char_length(about) <= 600),
  updated_at timestamptz not null default now(),
  check (capabilities <@ array['software', 'hardware', 'service', 'integration', 'visibility']::text[]),
  check (support_scopes <@ array['hardware', 'software', 'service', 'delivery', 'visibility']::text[])
);

alter table public.seller_access add column if not exists provider_kind text not null default 'organization';
alter table public.listings add column if not exists by_platform boolean not null default false;

-- Purchase orders and enquiries from buyers, received by Jaipur Technology and
-- forwarded to the provider (Rules R2.1)
create table if not exists public.market_requests (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  kind text not null check (kind in ('order', 'enquiry')),
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  listing_id uuid references public.listings (id) on delete set null,
  seller_id uuid references public.profiles (id) on delete set null,
  listing_title text not null,
  item_type text not null default '',
  provider_name text not null default '',
  price_text text not null default '',
  buyer_role text not null default 'manufacturer' check (buyer_role in ('si', 'engineer', 'manufacturer')),
  company text not null default '' check (char_length(company) <= 160),
  contact_email text not null default '' check (char_length(contact_email) <= 200),
  notes text not null default '' check (char_length(notes) <= 2000),
  status text not null default 'placed' check (status in ('placed', 'forwarded', 'accepted', 'declined', 'fulfilled', 'cancelled')),
  seller_note text not null default '' check (char_length(seller_note) <= 2000),
  ship_to text not null default '' check (char_length(ship_to) <= 400),
  forwarded_at timestamptz,
  team_note text not null default '' check (char_length(team_note) <= 2000),
  payout_status text not null default 'not_due' check (payout_status in ('not_due', 'pending', 'paid')),
  history jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Upgrade a v0.3 table: new columns and the wider status list
alter table public.market_requests add column if not exists ship_to text not null default '';
alter table public.market_requests add column if not exists forwarded_at timestamptz;
alter table public.market_requests add column if not exists team_note text not null default '';
alter table public.market_requests add column if not exists payout_status text not null default 'not_due';
alter table public.market_requests drop constraint if exists market_requests_status_check;
alter table public.market_requests add constraint market_requests_status_check
  check (status in ('placed', 'forwarded', 'accepted', 'declined', 'fulfilled', 'cancelled'));
alter table public.market_requests drop constraint if exists market_requests_payout_status_check;
alter table public.market_requests add constraint market_requests_payout_status_check check (payout_status in ('not_due', 'pending', 'paid'));
-- Orders a v0.3 seller had already answered count as forwarded
update public.market_requests set forwarded_at = coalesce(forwarded_at, updated_at) where status in ('accepted', 'fulfilled', 'declined') and forwarded_at is null;
create index if not exists market_requests_buyer_idx on public.market_requests (buyer_id);
create index if not exists market_requests_seller_idx on public.market_requests (seller_id);

-- In-platform chat: one thread between two people, optionally about a listing
create table if not exists public.chat_threads (
  id uuid primary key default gen_random_uuid(),
  starter_id uuid not null references public.profiles (id) on delete cascade,
  other_id uuid not null references public.profiles (id) on delete cascade,
  listing_id uuid references public.listings (id) on delete set null,
  topic text not null default '' check (char_length(topic) <= 160),
  last_message_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  check (starter_id <> other_id)
);
create index if not exists chat_threads_starter_idx on public.chat_threads (starter_id);
create index if not exists chat_threads_other_idx on public.chat_threads (other_id);

create table if not exists public.chat_messages (
  id bigint generated always as identity primary key,
  thread_id uuid not null references public.chat_threads (id) on delete cascade,
  sender_id uuid references public.profiles (id) on delete set null,
  sender_name text not null default '',
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists chat_messages_thread_idx on public.chat_messages (thread_id, id);

-- Where buyers can pay a seller directly (shown to a buyer once their order is accepted)
create table if not exists public.payout_details (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  beneficiary text not null default '' check (char_length(beneficiary) <= 160),
  upi_id text not null default '' check (char_length(upi_id) <= 80),
  account_number text not null default '' check (char_length(account_number) <= 30),
  ifsc text not null default '' check (char_length(ifsc) <= 20),
  gstin text not null default '' check (char_length(gstin) <= 20),
  updated_at timestamptz not null default now()
);

insert into public.ref_counters (prefix, last_value) values ('ORD', 1000), ('MKT', 600)
on conflict (prefix) do nothing;

-- ───────────────────────────── Helpers ─────────────────────────────

-- Has this person been approved to sell this kind of listing?
create or replace function public.seller_approved(p_user uuid, p_kind text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.seller_access a
    join public.profiles p on p.id = a.user_id
    where a.user_id = p_user and a.kind = p_kind and a.status = 'approved' and p.active
  )
$$;

-- ───────────────────────────── Row Level Security ─────────────────────────────

alter table public.seller_access enable row level security;
alter table public.listings enable row level security;
alter table public.market_requests enable row level security;
alter table public.chat_threads enable row level security;
alter table public.chat_messages enable row level security;
alter table public.payout_details enable row level security;
alter table public.provider_profiles enable row level security;

do $$
declare r record;
begin
  for r in select policyname, tablename from pg_policies
           where schemaname = 'public'
             and tablename in ('seller_access', 'listings', 'market_requests', 'chat_threads', 'chat_messages', 'payout_details', 'provider_profiles') loop
    execute format('drop policy %I on public.%I', r.policyname, r.tablename);
  end loop;
end $$;

create policy "own access requests or team" on public.seller_access for select
  using (user_id = auth.uid() or public.is_team());

-- Anyone may browse live listings; owners and the team also see paused ones
create policy "live listings are public" on public.listings for select
  using ((active and not hidden_by_admin and (by_platform or public.seller_approved(owner_id, kind)))
         or owner_id = auth.uid() or public.is_team());

-- Providers only see an order once Jaipur Technology has forwarded it (Rules R2.1)
create policy "buyer, forwarded provider or team" on public.market_requests for select
  using (buyer_id = auth.uid() or (seller_id = auth.uid() and forwarded_at is not null) or public.is_team());

-- Chat read rules are set in the platform file (participants table)

create policy "own payout details or team" on public.payout_details for select
  using (user_id = auth.uid() or public.is_team());

create policy "own provider profile or team" on public.provider_profiles for select
  using (user_id = auth.uid() or public.is_team());

-- ───────────────────────────── JSON shapes ─────────────────────────────

-- Name and company of someone on the other side; never their email or phone (Rules R2.3)
create or replace function public.party_json(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', p.id, 'name', p.full_name, 'company', p.company,
    'side', case when p.role in ('staff', 'superadmin') then 'team' when p.role = 'partner' then 'bank' else p.role end)
  from public.profiles p where p.id = p_id
$$;

create or replace function public.listing_json(l public.listings) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', l.id, 'ownerId', l.owner_id, 'kind', l.kind, 'itemType', l.item_type, 'category', l.category,
    'pillar', l.pillar, 'title', l.title, 'summary', l.summary, 'price', l.price_text,
    'provider', l.provider_name, 'byPlatform', l.by_platform, 'active', l.active, 'hiddenByAdmin', l.hidden_by_admin,
    'live', l.active and not l.hidden_by_admin and (l.by_platform or public.seller_approved(l.owner_id, l.kind)),
    'createdAt', l.created_at, 'updatedAt', l.updated_at)
$$;

-- p_view: 'buyer' | 'seller' | 'admin'
create or replace function public.market_json(m public.market_requests, p_view text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', m.id, 'type', 'market', 'ref', m.ref, 'kind', m.kind, 'listingId', m.listing_id,
    'title', m.listing_title, 'itemType', m.item_type, 'provider', m.provider_name, 'price', m.price_text,
    'buyerRole', m.buyer_role, 'company', m.company, 'notes', m.notes, 'shipTo', m.ship_to,
    'status', m.status, 'sellerNote', m.seller_note, 'history', m.history, 'forwardedAt', m.forwarded_at,
    'createdAt', m.created_at, 'updatedAt', m.updated_at)
  || case p_view
       when 'buyer' then jsonb_build_object('contactEmail', m.contact_email)
       when 'seller' then jsonb_build_object('buyer', public.party_json(m.buyer_id), 'payoutStatus', m.payout_status)
       else jsonb_build_object('contactEmail', m.contact_email, 'buyer', public.user_json(m.buyer_id), 'seller', public.user_json(m.seller_id),
                               'sellerId', m.seller_id, 'buyerId', m.buyer_id, 'teamNote', m.team_note, 'payoutStatus', m.payout_status) end
$$;

create or replace function public.access_json(a public.seller_access) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', a.id, 'kind', a.kind, 'providerKind', a.provider_kind, 'orgName', a.org_name, 'focus', a.focus, 'gstId', a.gst_id, 'note', a.note,
    'status', a.status, 'decidedByName', a.decided_by_name, 'decidedAt', a.decided_at, 'createdAt', a.created_at,
    'user', public.user_json(a.user_id))
$$;

-- Live listings for the marketplace and pillar pages (same for every viewer)
create or replace function public.market_listings(p_pillar text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(public.listing_json(l) order by l.by_platform desc, l.created_at desc), '[]'::jsonb)
  from public.listings l
  where l.active and not l.hidden_by_admin and (l.by_platform or public.seller_approved(l.owner_id, l.kind))
    and (nullif(p_pillar, '') is null or l.pillar = p_pillar)
$$;

-- ───────────────────────────── Becoming a provider (Rules R1.4) ─────────────────────────────

drop function if exists public.request_seller_access(text, text, text, text, text);
create or replace function public.request_seller_access(p_kind text, p_org text, p_focus text, p_gst text, p_note text, p_provider_kind text default 'organization')
returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; a public.seller_access;
begin
  me := public.require_role(array['customer', 'provider']);
  if p_kind not in ('vendor', 'pines', 'reseller') then
    raise exception 'Unknown seller type.' using errcode = '22023';
  end if;
  if coalesce(p_provider_kind, 'organization') not in ('freelancer', 'organization') then
    raise exception 'Pick freelancer or organization.' using errcode = '22023';
  end if;
  if char_length(trim(coalesce(p_org, ''))) < 2 then
    raise exception 'Enter your company or trading name.' using errcode = '22023';
  end if;
  if exists (select 1 from public.seller_access where user_id = me.id and kind = p_kind and status in ('pending', 'approved')) then
    raise exception 'You already have a request for this, or it is already approved.' using errcode = '23505';
  end if;
  insert into public.seller_access (user_id, kind, provider_kind, org_name, focus, gst_id, note)
  values (me.id, p_kind, coalesce(p_provider_kind, 'organization'), trim(p_org), left(trim(coalesce(p_focus, '')), 120),
          left(trim(coalesce(p_gst, '')), 40), left(trim(coalesce(p_note, '')), 500))
  returning * into a;
  return public.access_json(a);
end $$;

-- Latest request of each kind for the signed-in user
create or replace function public.my_seller_status() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  return jsonb_build_object(
    'vendor', (select public.access_json(a) from public.seller_access a where a.user_id = me.id and a.kind = 'vendor' order by a.created_at desc limit 1),
    'pines', (select public.access_json(a) from public.seller_access a where a.user_id = me.id and a.kind = 'pines' order by a.created_at desc limit 1),
    'reseller', (select public.access_json(a) from public.seller_access a where a.user_id = me.id and a.kind = 'reseller' order by a.created_at desc limit 1),
    'role', me.role,
    'team', me.role in ('staff', 'superadmin'),
    'superadmin', me.role = 'superadmin');
end $$;

create or replace function public.admin_seller_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.access_json(a) order by (a.status = 'pending') desc, a.created_at desc)
                   from public.seller_access a), '[]'::jsonb);
end $$;

-- p_decision: approve | reject | revoke. Approving makes the login a provider.
create or replace function public.admin_decide_seller_access(p_id uuid, p_decision text, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; a public.seller_access; u public.profiles; v_caps text[];
begin
  me := public.require_role(array['superadmin']);
  select * into a from public.seller_access where id = p_id for update;
  if a.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if p_decision = 'approve' and a.status = 'pending' then
    select * into u from public.profiles where id = a.user_id;
    if u.role not in ('customer', 'provider') then
      raise exception 'Only a customer or provider login can become a provider.' using errcode = '22023';
    end if;
    update public.seller_access set status = 'approved' where id = p_id returning * into a;
    update public.profiles set role = 'provider' where id = a.user_id and role = 'customer';
    v_caps := case a.kind when 'vendor' then array['software', 'hardware'] when 'pines' then array['service'] else array['integration'] end;
    insert into public.provider_profiles (user_id, provider_kind, org_name, capabilities)
    values (a.user_id, a.provider_kind, a.org_name, v_caps)
    on conflict (user_id) do update set
      provider_kind = excluded.provider_kind,
      org_name = case when provider_profiles.org_name in ('', u.company) then excluded.org_name else provider_profiles.org_name end,
      capabilities = (select array_agg(distinct c) from unnest(provider_profiles.capabilities || excluded.capabilities) c),
      updated_at = now();
  elsif p_decision = 'reject' and a.status = 'pending' then
    update public.seller_access set status = 'rejected' where id = p_id returning * into a;
  elsif p_decision = 'revoke' and a.status = 'approved' then
    update public.seller_access set status = 'revoked' where id = p_id returning * into a;
  else
    raise exception 'This request is already %.', a.status using errcode = '22023';
  end if;
  update public.seller_access
  set decided_by_name = me.full_name, decided_at = now(),
      note = case when coalesce(trim(p_note), '') = '' then note else left(trim(p_note), 500) end
  where id = p_id returning * into a;
  return public.access_json(a);
end $$;

-- ───────────────────────────── Listings ─────────────────────────────

-- Providers list what they were approved for. The team lists Jaipur Technology's
-- own catalogue (Rules R2.5).
create or replace function public.save_listing(
  p_id uuid, p_kind text, p_item_type text, p_category text, p_pillar text,
  p_title text, p_summary text, p_price text, p_active boolean
) returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.listings; v_provider text; v_team boolean;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  if p_kind not in ('vendor', 'pines', 'reseller') then
    raise exception 'Unknown listing type.' using errcode = '22023';
  end if;
  if not v_team and not public.seller_approved(me.id, p_kind) then
    raise exception 'Your selling access for this is not approved yet.' using errcode = '42501';
  end if;
  if not ((p_kind = 'vendor' and p_item_type in ('software', 'hardware'))
       or (p_kind = 'pines' and p_item_type = 'service')
       or (p_kind = 'reseller' and p_item_type in ('service', 'product'))) then
    raise exception 'That item type does not fit this listing.' using errcode = '22023';
  end if;
  if char_length(trim(coalesce(p_title, ''))) < 3 then
    raise exception 'Enter a name of at least 3 characters.' using errcode = '22023';
  end if;
  if char_length(trim(coalesce(p_price, ''))) < 1 then
    raise exception 'Enter a price or rate.' using errcode = '22023';
  end if;
  if nullif(p_pillar, '') is not null and p_pillar not in ('grow', 'run', 'visibility', 'finance') then
    raise exception 'Unknown pillar.' using errcode = '22023';
  end if;
  v_provider := case when v_team then 'Jaipur Technology' else coalesce(
    (select a.org_name from public.seller_access a where a.user_id = me.id and a.kind = p_kind and a.status = 'approved' order by a.created_at desc limit 1),
    nullif(me.company, ''), me.full_name) end;

  if p_id is null then
    insert into public.listings (owner_id, kind, item_type, category, pillar, title, summary, price_text, provider_name, active, by_platform)
    values (me.id, p_kind, p_item_type, left(trim(coalesce(p_category, '')), 60), nullif(p_pillar, ''), left(trim(p_title), 140),
            left(trim(coalesce(p_summary, '')), 600), left(trim(p_price), 60), left(v_provider, 160), coalesce(p_active, true), v_team)
    returning * into l;
  else
    update public.listings
    set item_type = p_item_type, category = left(trim(coalesce(p_category, '')), 60), pillar = nullif(p_pillar, ''),
        title = left(trim(p_title), 140), summary = left(trim(coalesce(p_summary, '')), 600), price_text = left(trim(p_price), 60),
        provider_name = left(v_provider, 160), active = coalesce(p_active, active), updated_at = now()
    where id = p_id and kind = p_kind and (owner_id = me.id or (v_team and by_platform))
    returning * into l;
    if l.id is null then raise exception 'Listing not found.' using errcode = 'P0002'; end if;
  end if;
  return public.listing_json(l);
end $$;

create or replace function public.set_listing_active(p_id uuid, p_active boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.listings;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  update public.listings set active = p_active, updated_at = now()
  where id = p_id and (owner_id = me.id or (by_platform and me.role in ('staff', 'superadmin'))) returning * into l;
  if l.id is null then raise exception 'Listing not found.' using errcode = 'P0002'; end if;
  return public.listing_json(l);
end $$;

create or replace function public.delete_listing(p_id uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  delete from public.listings where id = p_id and (owner_id = me.id or (by_platform and me.role in ('staff', 'superadmin')));
  if not found then raise exception 'Listing not found.' using errcode = 'P0002'; end if;
  return true;
end $$;

-- Every listing, for the team's catalogue view
create or replace function public.my_listings() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.listing_json(l) order by l.created_at desc) from public.listings l
                   where l.owner_id = me.id or (l.by_platform and me.role in ('staff', 'superadmin'))), '[]'::jsonb);
end $$;

create or replace function public.admin_set_listing_hidden(p_id uuid, p_hidden boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare l public.listings;
begin
  perform public.require_role(array['staff', 'superadmin']);
  update public.listings set hidden_by_admin = p_hidden, updated_at = now() where id = p_id returning * into l;
  if l.id is null then raise exception 'Listing not found.' using errcode = 'P0002'; end if;
  return public.listing_json(l);
end $$;

-- ───────────────────────────── Orders and enquiries ─────────────────────────────

drop function if exists public.place_market_request(text, uuid, text, text, text, text);
create or replace function public.place_market_request(
  p_kind text, p_listing_id uuid, p_buyer_role text, p_company text, p_contact_email text, p_notes text, p_ship_to text default ''
) returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.listings; m public.market_requests;
begin
  me := public.require_role(array['customer', 'provider']);
  if p_kind not in ('order', 'enquiry') then raise exception 'Unknown request type.' using errcode = '22023'; end if;
  select * into l from public.listings where id = p_listing_id;
  if l.id is null or not (l.active and not l.hidden_by_admin and (l.by_platform or public.seller_approved(l.owner_id, l.kind))) then
    raise exception 'This offering is no longer available.' using errcode = 'P0002';
  end if;
  if l.owner_id = me.id then raise exception 'You cannot order your own listing.' using errcode = '22023'; end if;
  if p_kind = 'enquiry' and char_length(trim(coalesce(p_notes, ''))) < 3 then
    raise exception 'Tell us what you need.' using errcode = '22023';
  end if;
  if coalesce(trim(p_contact_email), '') <> '' and p_contact_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Enter a valid work email.' using errcode = '22023';
  end if;
  if p_kind = 'order' and l.item_type in ('hardware', 'product') and char_length(trim(coalesce(p_ship_to, ''))) < 10 then
    raise exception 'Enter the delivery address for this hardware.' using errcode = '22023';
  end if;
  insert into public.market_requests (ref, kind, buyer_id, listing_id, seller_id, listing_title, item_type, provider_name, price_text,
                                      buyer_role, company, contact_email, notes, ship_to, history, forwarded_at, status)
  values (public.next_ref(case when p_kind = 'order' then 'ORD' else 'MKT' end), p_kind, me.id, l.id, l.owner_id, l.title, l.item_type,
          l.provider_name, l.price_text,
          case when p_buyer_role in ('si', 'engineer', 'manufacturer') then p_buyer_role else 'manufacturer' end,
          left(coalesce(nullif(trim(p_company), ''), me.company), 160), left(coalesce(nullif(lower(trim(p_contact_email)), ''), me.email), 200),
          left(trim(coalesce(p_notes, '')), 2000), left(trim(coalesce(p_ship_to, '')), 400),
          jsonb_build_array(public.history_entry(me.full_name, 'customer', 'placed',
            case when p_kind = 'order' then 'Purchase order sent to Jaipur Technology for ' else 'Enquiry sent to Jaipur Technology about ' end || l.title)),
          -- Jaipur Technology's own listings are handled by the team, so they skip forwarding
          case when l.by_platform then now() end,
          'placed')
  returning * into m;
  return public.market_json(m, 'buyer');
end $$;

-- Orders and enquiries I placed
create or replace function public.my_market_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  return coalesce((select jsonb_agg(public.market_json(m, 'buyer') order by m.created_at desc)
                   from public.market_requests m where m.buyer_id = me.id), '[]'::jsonb);
end $$;

-- Orders and enquiries Jaipur Technology forwarded to me
create or replace function public.seller_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider']);
  return coalesce((select jsonb_agg(public.market_json(m, 'seller') order by (m.status = 'forwarded') desc, m.created_at desc)
                   from public.market_requests m where m.seller_id = me.id and m.forwarded_at is not null), '[]'::jsonb);
end $$;

-- Provider: forwarded → accepted | declined; accepted → fulfilled | declined.
-- The team may do the same for Jaipur Technology's own listings.
create or replace function public.seller_update_request(p_id uuid, p_status text, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.market_requests; v_team boolean;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  select * into m from public.market_requests where id = p_id and forwarded_at is not null
    and (seller_id = me.id or v_team) for update;
  if m.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if not ((m.status in ('placed', 'forwarded') and p_status in ('accepted', 'declined'))
       or (m.status = 'accepted' and p_status in ('fulfilled', 'declined'))) then
    raise exception 'You cannot change a request that is % to %.', m.status, p_status using errcode = '22023';
  end if;
  if p_status = 'declined' and coalesce(trim(p_note), '') = '' then
    raise exception 'Add a short reason for declining.' using errcode = '22023';
  end if;
  update public.market_requests
  set status = p_status, updated_at = now(),
      payout_status = case when p_status = 'fulfilled' and m.kind = 'order' and not v_team then 'pending' else payout_status end,
      seller_note = case when coalesce(trim(p_note), '') = '' then seller_note else left(trim(p_note), 2000) end,
      history = history || public.history_entry(me.full_name, case when v_team then me.role else 'seller' end, p_status,
                                                coalesce(nullif(trim(p_note), ''), initcap(p_status)))
  where id = p_id returning * into m;
  return public.market_json(m, case when v_team then 'admin' else 'seller' end);
end $$;

create or replace function public.cancel_market_request(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.market_requests;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into m from public.market_requests where id = p_id and buyer_id = me.id for update;
  if m.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if m.status not in ('placed', 'forwarded', 'accepted') then
    raise exception 'This request is already %.', m.status using errcode = '22023';
  end if;
  update public.market_requests
  set status = 'cancelled', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'customer', 'cancelled', 'Cancelled by buyer')
  where id = p_id returning * into m;
  return public.market_json(m, 'buyer');
end $$;

create or replace function public.admin_market_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.market_json(m, 'admin') order by (m.status = 'placed') desc, m.created_at desc)
                   from public.market_requests m), '[]'::jsonb);
end $$;

-- Team: forward a placed request to its provider, or decline it (Rules R2.1)
create or replace function public.admin_handle_market_request(p_id uuid, p_action text, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.market_requests;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into m from public.market_requests where id = p_id for update;
  if m.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if p_action = 'forward' then
    if m.status <> 'placed' or m.forwarded_at is not null then
      raise exception 'This request has already been forwarded.' using errcode = '22023';
    end if;
    if m.seller_id is null or not exists (select 1 from public.profiles where id = m.seller_id and active) then
      raise exception 'The provider of this listing is no longer active.' using errcode = '22023';
    end if;
    update public.market_requests set status = 'forwarded', forwarded_at = now(), updated_at = now(),
      team_note = coalesce(nullif(left(trim(p_note), 2000), ''), team_note),
      history = history || public.history_entry(me.full_name, me.role, 'forwarded',
        'Checked by Jaipur Technology and sent to ' || m.provider_name || case when coalesce(trim(p_note), '') <> '' then ' · ' || trim(p_note) else '' end)
    where id = p_id returning * into m;
  elsif p_action = 'decline' then
    if m.status not in ('placed', 'forwarded', 'accepted') then
      raise exception 'This request is already %.', m.status using errcode = '22023';
    end if;
    if coalesce(trim(p_note), '') = '' then raise exception 'Add a short reason for the customer.' using errcode = '22023'; end if;
    update public.market_requests set status = 'declined', updated_at = now(),
      history = history || public.history_entry(me.full_name, me.role, 'declined', trim(p_note))
    where id = p_id returning * into m;
  elsif p_action = 'note' then
    update public.market_requests set team_note = left(coalesce(trim(p_note), ''), 2000), updated_at = now()
    where id = p_id returning * into m;
  else
    raise exception 'Unknown action.' using errcode = '22023';
  end if;
  return public.market_json(m, 'admin');
end $$;

-- ───────────────────────────── Payout details (provider → Jaipur Technology) ─────────────────────────────

create or replace function public.save_payout_details(
  p_beneficiary text, p_upi text, p_account text, p_ifsc text, p_gstin text
) returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.payout_details;
  v_upi text := trim(coalesce(p_upi, ''));
  v_acc text := regexp_replace(coalesce(p_account, ''), '\s', '', 'g');
  v_ifsc text := upper(trim(coalesce(p_ifsc, '')));
  v_gst text := upper(trim(coalesce(p_gstin, '')));
begin
  me := public.require_role(array['provider']);
  if v_upi <> '' and v_upi !~ '^[A-Za-z0-9._-]{2,64}@[A-Za-z][A-Za-z0-9.-]{1,40}$' then
    raise exception 'That UPI ID does not look right (for example name@bank).' using errcode = '22023';
  end if;
  if v_acc <> '' and v_acc !~ '^[0-9]{9,18}$' then
    raise exception 'Bank account numbers are 9 to 18 digits.' using errcode = '22023';
  end if;
  if v_ifsc <> '' and v_ifsc !~ '^[A-Z]{4}0[A-Z0-9]{6}$' then
    raise exception 'IFSC codes look like HDFC0001245.' using errcode = '22023';
  end if;
  if v_gst <> '' and v_gst !~ '^[0-9]{2}[A-Z0-9]{13}$' then
    raise exception 'GSTIN is 15 characters, like 08AABCJ1234F1Z5.' using errcode = '22023';
  end if;
  if (v_acc = '') <> (v_ifsc = '') then
    raise exception 'Enter both the bank account number and the IFSC code, or neither.' using errcode = '22023';
  end if;
  insert into public.payout_details (user_id, beneficiary, upi_id, account_number, ifsc, gstin, updated_at)
  values (me.id, left(trim(coalesce(p_beneficiary, '')), 160), v_upi, v_acc, v_ifsc, v_gst, now())
  on conflict (user_id) do update set beneficiary = excluded.beneficiary, upi_id = excluded.upi_id,
    account_number = excluded.account_number, ifsc = excluded.ifsc, gstin = excluded.gstin, updated_at = now()
  returning * into d;
  return jsonb_build_object('beneficiary', d.beneficiary, 'upiId', d.upi_id, 'accountNumber', d.account_number,
                            'ifsc', d.ifsc, 'gstin', d.gstin, 'updatedAt', d.updated_at);
end $$;

-- ───────────────────────────── Grants ─────────────────────────────
-- (Chat, payment details for buyers and everything else from v0.4 are in the platform file.)

drop function if exists public.open_chat(uuid, uuid, text);
drop function if exists public.open_request_chat(uuid);

do $$
declare f text;
begin
  foreach f in array array[
    'request_seller_access(text,text,text,text,text,text)', 'my_seller_status()', 'admin_seller_requests()',
    'admin_decide_seller_access(uuid,text,text)',
    'save_listing(uuid,text,text,text,text,text,text,text,boolean)', 'set_listing_active(uuid,boolean)', 'delete_listing(uuid)',
    'my_listings()', 'admin_set_listing_hidden(uuid,boolean)',
    'place_market_request(text,uuid,text,text,text,text,text)', 'my_market_requests()', 'seller_requests()',
    'seller_update_request(uuid,text,text)', 'cancel_market_request(uuid)', 'admin_market_requests()',
    'admin_handle_market_request(uuid,text,text)', 'save_payout_details(text,text,text,text,text)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  -- Used inside the public listing rule, so visitors need it; internal JSON shapes are not callable
  execute 'grant execute on function public.seller_approved(uuid,text) to anon, authenticated';
  execute 'revoke execute on function public.market_listings(text) from public';
  execute 'grant execute on function public.market_listings(text) to anon, authenticated';
  foreach f in array array['listing_json(public.listings)', 'market_json(public.market_requests,text)', 'access_json(public.seller_access)', 'party_json(uuid)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;

-- ───────────────────────────── Demo data ─────────────────────────────
-- Called by scripts/seed.mjs after seed_demo_data(). Only the service role can
-- run it. It wipes all marketplace data (access requests, listings, orders,
-- chats, payment details), then loads the providers shown in the screens.
create or replace function public.seed_marketplace_demo() returns text
language plpgsql security definer set search_path = public as $$
declare
  v_admin uuid; v_vikram uuid; v_meera uuid; v_apex uuid; v_mech uuid; v_raj uuid;
  l_plc uuid; l_scada uuid; v_missing text;
begin
  select string_agg(e, ', ') into v_missing from unnest(array[
    'arjun.sharma@jaipurtech.in', 'vikram@aravalliprecision.in', 'meera@sitapuraauto.in',
    'sales@apexcontrols.in', 'services@jaipurmechatronics.in', 'projects@rajputanasi.in']) e
  where not exists (select 1 from public.profiles p where p.email = e);
  if v_missing is not null then
    raise exception 'Create these sign-ins first (scripts/seed.mjs does it): %', v_missing;
  end if;

  delete from public.chat_threads;
  delete from public.market_requests;
  delete from public.listings;
  delete from public.seller_access;
  delete from public.payout_details;
  delete from public.provider_profiles;
  update public.ref_counters set last_value = case prefix when 'ORD' then 1001 when 'MKT' then 601 else last_value end
  where prefix in ('ORD', 'MKT');

  select id into v_admin from public.profiles where email = 'arjun.sharma@jaipurtech.in';
  select id into v_vikram from public.profiles where email = 'vikram@aravalliprecision.in';
  select id into v_meera from public.profiles where email = 'meera@sitapuraauto.in';
  update public.profiles set role = 'provider', active = true, full_name = 'Karan Mehta', company = 'Apex Controls India', job_title = 'Sales Head', pillar_interest = 'run', last_seen_at = now() - interval '6 minutes'
    where email = 'sales@apexcontrols.in' returning id into v_apex;
  update public.profiles set role = 'provider', active = true, full_name = 'Priya Shekhawat', company = 'Jaipur Mechatronics', job_title = 'Services Lead', pillar_interest = 'grow', last_seen_at = now() - interval '15 minutes'
    where email = 'services@jaipurmechatronics.in' returning id into v_mech;
  update public.profiles set role = 'customer', active = true, full_name = 'Devendra Singh', company = 'Rajputana System Integrators', job_title = 'Managing Partner', pillar_interest = 'visibility', last_seen_at = now() - interval '33 minutes'
    where email = 'projects@rajputanasi.in' returning id into v_raj;

  insert into public.provider_profiles (user_id, provider_kind, org_name, capabilities, support_scopes, about) values
    (v_apex, 'organization', 'Apex Controls India', array['software', 'hardware'], array['hardware', 'delivery'], 'PLC, IIoT hardware and MES software from Jaipur.'),
    (v_mech, 'organization', 'Jaipur Mechatronics', array['service', 'integration'], array['service'], 'Automation, retrofit and AMC services.')
  on conflict (user_id) do update set provider_kind = excluded.provider_kind, org_name = excluded.org_name, capabilities = excluded.capabilities,
    support_scopes = excluded.support_scopes, about = excluded.about;

  insert into public.seller_access (user_id, kind, org_name, focus, gst_id, note, status, decided_by_name, decided_at, created_at) values
    (v_apex, 'vendor', 'Apex Controls India', 'Selling Software & Hardware', '08AABCA4471K1Z2', 'PLC & IIoT hardware, MES and analytics software', 'approved', 'Arjun Sharma', now() - interval '3 days', now() - interval '4 days'),
    (v_mech, 'pines', 'Jaipur Mechatronics', 'Automation & Retrofit services', '08AAFCJ2290M1Z8', 'Automation, retrofit and AMC services', 'approved', 'Arjun Sharma', now() - interval '2 days', now() - interval '3 days'),
    (v_raj, 'reseller', 'Rajputana System Integrators', 'System House / SI', '08AAJFR7710Q1Z4', 'Project listing on the Buyers & Reseller Marketplace', 'pending', '', null, now() - interval '30 minutes');

  insert into public.listings (owner_id, kind, item_type, category, pillar, title, summary, price_text, provider_name, created_at) values
    (v_apex, 'vendor', 'hardware', 'PLC & Controllers', 'run', 'Aravalli Edge PLC S40', 'DIN-rail industrial PLC with 16 DI/DO, Modbus TCP, and 4G failover.', '₹34,000 / unit', 'Apex Controls India', now() - interval '3 days')
    returning id into l_plc;
  insert into public.listings (owner_id, kind, item_type, category, pillar, title, summary, price_text, provider_name, created_at) values
    (v_apex, 'vendor', 'software', 'SCADA & MES', 'run', 'PlantPulse MES Core', 'Real-time OEE tracking, batch genealogy, and OPC-UA historian.', '₹1.2L / yr', 'Apex Controls India', now() - interval '3 days'),
    (v_apex, 'vendor', 'hardware', 'Edge & IIoT Gateways', 'run', 'JT-Edge PLC Telemetry Gateway', 'Streams PLC tags over MQTT with local buffering and secure cloud sync.', '₹24,500', 'Apex Controls India', now() - interval '2 days'),
    (v_apex, 'vendor', 'software', 'AI & Analytics', 'run', 'Predictive Maintenance OEE Suite', 'Vibration and current analytics that flag bearing and motor faults early.', '₹32,000 / yr', 'Apex Controls India', now() - interval '2 days'),
    (v_apex, 'vendor', 'software', 'AI & Analytics', 'grow', 'Industrial CAD/CAM & BOM Suite', 'Shared CAD library, BOM costing and quote-ready drawings for sales teams.', '₹48,000 / yr', 'Apex Controls India', now() - interval '2 days'),
    (v_apex, 'vendor', 'software', 'AI & Analytics', 'visibility', 'GeM & PSU Tender Radar Pro', 'Daily matched GeM, CPPP and PSU tenders with eligibility checks.', '₹22,000 / yr', 'Apex Controls India', now() - interval '1 day'),
    (v_mech, 'pines', 'service', 'Automation & Retrofit', 'grow', 'Legacy SCADA Modernization', 'Zero-downtime HMI migration with tag mapping and parallel commissioning.', 'Fixed Scope', 'Jaipur Mechatronics', now() - interval '2 days'),
    (v_mech, 'pines', 'service', 'Automation & Retrofit', 'grow', 'Plant Expansion & CNC Retrofit', 'Line extension design, CNC retrofits and PLC integration for new cells.', '₹1,85,000 / line', 'Jaipur Mechatronics', now() - interval '2 days'),
    (v_mech, 'pines', 'service', 'Engineering & Digital', 'visibility', 'Industrial B2B SEO & Catalog Audit', 'Audit of product pages, directory listings and spec sheets for buyer search.', '₹35,000 / pkg', 'Jaipur Mechatronics', now() - interval '1 day');
  insert into public.listings (owner_id, kind, item_type, category, pillar, title, summary, price_text, provider_name, created_at) values
    (v_mech, 'pines', 'service', 'Commissioning & Installation', 'run', 'SCADA & VFD Line Commissioning', 'On-site commissioning of SCADA screens, VFDs and interlocks with sign-off.', '48-hr SLA', 'Jaipur Mechatronics', now() - interval '1 day')
    returning id into l_scada;

  insert into public.payout_details (user_id, beneficiary, upi_id, account_number, ifsc, gstin) values
    (v_apex, 'Apex Controls India Pvt Ltd', 'apexcontrols@hdfcbank', '50200048192011', 'HDFC0001245', '08AABCA4471K1Z2');

  insert into public.market_requests (ref, kind, buyer_id, listing_id, seller_id, listing_title, item_type, provider_name, price_text, buyer_role,
                                      company, contact_email, notes, status, seller_note, history, created_at, updated_at, forwarded_at, ship_to) values
    ('ORD-1001', 'order', v_vikram, l_plc, v_apex, 'Aravalli Edge PLC S40', 'hardware', 'Apex Controls India', '₹34,000 / unit', 'manufacturer',
     'Aravalli Precision Works', 'vikram@aravalliprecision.in', '4 units for Sitapura Line 2, delivery in 3 weeks', 'accepted',
     'Confirmed: 4 units ship from Jaipur in 12 working days.',
     jsonb_build_array(
       jsonb_build_object('at', now() - interval '5 hours', 'byName', 'Vikram Rathore', 'byRole', 'customer', 'status', 'placed', 'note', 'Purchase order sent to Jaipur Technology for Aravalli Edge PLC S40'),
       jsonb_build_object('at', now() - interval '4 hours', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'forwarded', 'note', 'Checked by Jaipur Technology and sent to Apex Controls India'),
       jsonb_build_object('at', now() - interval '3 hours', 'byName', 'Karan Mehta', 'byRole', 'seller', 'status', 'accepted', 'note', 'Confirmed: 4 units ship from Jaipur in 12 working days.')),
     now() - interval '5 hours', now() - interval '3 hours', now() - interval '4 hours', 'Plot G-112, Sitapura Industrial Area, Jaipur 302022'),
    ('MKT-601', 'enquiry', v_meera, l_scada, v_mech, 'SCADA & VFD Line Commissioning', 'service', 'Jaipur Mechatronics', '48-hr SLA', 'manufacturer',
     'Sitapura Auto Parts', 'meera@sitapuraauto.in', 'Need commissioning for 6 VFDs on the paint shop line next month.', 'placed', '',
     jsonb_build_array(jsonb_build_object('at', now() - interval '50 minutes', 'byName', 'Meera Kulkarni', 'byRole', 'customer', 'status', 'placed', 'note', 'Enquiry sent to Jaipur Technology about SCADA & VFD Line Commissioning')),
     now() - interval '50 minutes', now() - interval '50 minutes', null, '');

  -- Chats are created by seed_platform_demo() in the platform file.
  return 'Marketplace demo loaded';
end $$;

revoke execute on function public.seed_marketplace_demo() from public, anon, authenticated;
grant execute on function public.seed_marketplace_demo() to service_role;
