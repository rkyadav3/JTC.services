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

-- Purchase orders and enquiries from buyers to providers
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
  status text not null default 'placed' check (status in ('placed', 'accepted', 'declined', 'fulfilled', 'cancelled')),
  seller_note text not null default '' check (char_length(seller_note) <= 2000),
  history jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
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

do $$
declare r record;
begin
  for r in select policyname, tablename from pg_policies
           where schemaname = 'public'
             and tablename in ('seller_access', 'listings', 'market_requests', 'chat_threads', 'chat_messages', 'payout_details') loop
    execute format('drop policy %I on public.%I', r.policyname, r.tablename);
  end loop;
end $$;

create policy "own access requests or superadmin" on public.seller_access for select
  using (user_id = auth.uid() or public.is_superadmin());

-- Anyone may browse live listings; owners and the Superadmin also see paused ones
create policy "live listings are public" on public.listings for select
  using ((active and not hidden_by_admin and public.seller_approved(owner_id, kind))
         or owner_id = auth.uid() or public.is_superadmin());

create policy "buyer, seller or superadmin" on public.market_requests for select
  using (buyer_id = auth.uid() or seller_id = auth.uid() or public.is_superadmin());

create policy "chat participants or superadmin" on public.chat_threads for select
  using (starter_id = auth.uid() or other_id = auth.uid() or public.is_superadmin());

create policy "messages in my threads" on public.chat_messages for select
  using (exists (select 1 from public.chat_threads t where t.id = thread_id
                 and (t.starter_id = auth.uid() or t.other_id = auth.uid() or public.is_superadmin())));

create policy "own payout details or superadmin" on public.payout_details for select
  using (user_id = auth.uid() or public.is_superadmin());

-- ───────────────────────────── JSON shapes ─────────────────────────────

create or replace function public.listing_json(l public.listings) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', l.id, 'ownerId', l.owner_id, 'kind', l.kind, 'itemType', l.item_type, 'category', l.category,
    'pillar', l.pillar, 'title', l.title, 'summary', l.summary, 'price', l.price_text,
    'provider', l.provider_name, 'active', l.active, 'hiddenByAdmin', l.hidden_by_admin,
    'live', l.active and not l.hidden_by_admin and public.seller_approved(l.owner_id, l.kind),
    'createdAt', l.created_at, 'updatedAt', l.updated_at)
$$;

-- p_view: 'buyer' | 'seller' | 'admin'
create or replace function public.market_json(m public.market_requests, p_view text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', m.id, 'type', 'market', 'ref', m.ref, 'kind', m.kind, 'listingId', m.listing_id,
    'title', m.listing_title, 'itemType', m.item_type, 'provider', m.provider_name, 'price', m.price_text,
    'buyerRole', m.buyer_role, 'company', m.company, 'contactEmail', m.contact_email, 'notes', m.notes,
    'status', m.status, 'sellerNote', m.seller_note, 'history', m.history,
    'sellerId', m.seller_id, 'buyerId', m.buyer_id,
    'createdAt', m.created_at, 'updatedAt', m.updated_at)
  || case when p_view in ('seller', 'admin') then jsonb_build_object('buyer', public.user_json(m.buyer_id)) else '{}'::jsonb end
$$;

create or replace function public.access_json(a public.seller_access) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', a.id, 'kind', a.kind, 'orgName', a.org_name, 'focus', a.focus, 'gstId', a.gst_id, 'note', a.note,
    'status', a.status, 'decidedByName', a.decided_by_name, 'decidedAt', a.decided_at, 'createdAt', a.created_at,
    'user', public.user_json(a.user_id))
$$;

-- Live listings for the marketplace and pillar pages (same for every viewer)
create or replace function public.market_listings(p_pillar text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(public.listing_json(l) order by l.created_at desc), '[]'::jsonb)
  from public.listings l
  where l.active and not l.hidden_by_admin and public.seller_approved(l.owner_id, l.kind)
    and (nullif(p_pillar, '') is null or l.pillar = p_pillar)
$$;

-- ───────────────────────────── Selling access ─────────────────────────────

create or replace function public.request_seller_access(p_kind text, p_org text, p_focus text, p_gst text, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; a public.seller_access;
begin
  me := public.require_role(array['customer', 'superadmin']);
  if p_kind not in ('vendor', 'pines', 'reseller') then
    raise exception 'Unknown seller type.' using errcode = '22023';
  end if;
  if char_length(trim(coalesce(p_org, ''))) < 2 then
    raise exception 'Enter your company or vendor name.' using errcode = '22023';
  end if;
  if exists (select 1 from public.seller_access where user_id = me.id and kind = p_kind and status in ('pending', 'approved')) then
    raise exception 'You already have a request for this, or it is already approved.' using errcode = '23505';
  end if;
  insert into public.seller_access (user_id, kind, org_name, focus, gst_id, note)
  values (me.id, p_kind, trim(p_org), left(trim(coalesce(p_focus, '')), 120), left(trim(coalesce(p_gst, '')), 40), left(trim(coalesce(p_note, '')), 500))
  returning * into a;
  return public.access_json(a);
end $$;

-- Latest request of each kind for the signed-in user
create or replace function public.my_seller_status() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'superadmin', 'partner']);
  return jsonb_build_object(
    'vendor', (select public.access_json(a) from public.seller_access a where a.user_id = me.id and a.kind = 'vendor' order by a.created_at desc limit 1),
    'pines', (select public.access_json(a) from public.seller_access a where a.user_id = me.id and a.kind = 'pines' order by a.created_at desc limit 1),
    'reseller', (select public.access_json(a) from public.seller_access a where a.user_id = me.id and a.kind = 'reseller' order by a.created_at desc limit 1),
    'superadmin', me.role = 'superadmin');
end $$;

create or replace function public.admin_seller_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['superadmin']);
  return coalesce((select jsonb_agg(public.access_json(a) order by (a.status = 'pending') desc, a.created_at desc)
                   from public.seller_access a), '[]'::jsonb);
end $$;

-- p_decision: approve | reject | revoke
create or replace function public.admin_decide_seller_access(p_id uuid, p_decision text, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; a public.seller_access;
begin
  me := public.require_role(array['superadmin']);
  select * into a from public.seller_access where id = p_id for update;
  if a.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if p_decision = 'approve' and a.status = 'pending' then
    update public.seller_access set status = 'approved' where id = p_id returning * into a;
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

create or replace function public.save_listing(
  p_id uuid, p_kind text, p_item_type text, p_category text, p_pillar text,
  p_title text, p_summary text, p_price text, p_active boolean
) returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.listings; v_provider text;
begin
  me := public.require_role(array['customer', 'superadmin']);
  if p_kind not in ('vendor', 'pines', 'reseller') then
    raise exception 'Unknown listing type.' using errcode = '22023';
  end if;
  if me.role <> 'superadmin' and not public.seller_approved(me.id, p_kind) then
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
  v_provider := coalesce(
    (select a.org_name from public.seller_access a where a.user_id = me.id and a.kind = p_kind and a.status = 'approved' order by a.created_at desc limit 1),
    nullif(me.company, ''), me.full_name);

  if p_id is null then
    insert into public.listings (owner_id, kind, item_type, category, pillar, title, summary, price_text, provider_name, active)
    values (me.id, p_kind, p_item_type, left(trim(coalesce(p_category, '')), 60), nullif(p_pillar, ''), left(trim(p_title), 140),
            left(trim(coalesce(p_summary, '')), 600), left(trim(p_price), 60), left(v_provider, 160), coalesce(p_active, true))
    returning * into l;
  else
    update public.listings
    set item_type = p_item_type, category = left(trim(coalesce(p_category, '')), 60), pillar = nullif(p_pillar, ''),
        title = left(trim(p_title), 140), summary = left(trim(coalesce(p_summary, '')), 600), price_text = left(trim(p_price), 60),
        provider_name = left(v_provider, 160), active = coalesce(p_active, active), updated_at = now()
    where id = p_id and owner_id = me.id and kind = p_kind
    returning * into l;
    if l.id is null then raise exception 'Listing not found.' using errcode = 'P0002'; end if;
  end if;
  return public.listing_json(l);
end $$;

create or replace function public.set_listing_active(p_id uuid, p_active boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.listings;
begin
  me := public.require_role(array['customer', 'superadmin']);
  update public.listings set active = p_active, updated_at = now()
  where id = p_id and owner_id = me.id returning * into l;
  if l.id is null then raise exception 'Listing not found.' using errcode = 'P0002'; end if;
  return public.listing_json(l);
end $$;

create or replace function public.delete_listing(p_id uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'superadmin']);
  delete from public.listings where id = p_id and owner_id = me.id;
  if not found then raise exception 'Listing not found.' using errcode = 'P0002'; end if;
  return true;
end $$;

create or replace function public.admin_set_listing_hidden(p_id uuid, p_hidden boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare l public.listings;
begin
  perform public.require_role(array['superadmin']);
  update public.listings set hidden_by_admin = p_hidden, updated_at = now() where id = p_id returning * into l;
  if l.id is null then raise exception 'Listing not found.' using errcode = 'P0002'; end if;
  return public.listing_json(l);
end $$;

-- ───────────────────────────── Orders and enquiries ─────────────────────────────

create or replace function public.place_market_request(
  p_kind text, p_listing_id uuid, p_buyer_role text, p_company text, p_contact_email text, p_notes text
) returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.listings; m public.market_requests;
begin
  me := public.require_role(array['customer']);
  if p_kind not in ('order', 'enquiry') then raise exception 'Unknown request type.' using errcode = '22023'; end if;
  select * into l from public.listings where id = p_listing_id;
  if l.id is null or not (l.active and not l.hidden_by_admin and public.seller_approved(l.owner_id, l.kind)) then
    raise exception 'This offering is no longer available.' using errcode = 'P0002';
  end if;
  if l.owner_id = me.id then raise exception 'You cannot order your own listing.' using errcode = '22023'; end if;
  if p_kind = 'enquiry' and char_length(trim(coalesce(p_notes, ''))) < 3 then
    raise exception 'Tell the provider what you need.' using errcode = '22023';
  end if;
  insert into public.market_requests (ref, kind, buyer_id, listing_id, seller_id, listing_title, item_type, provider_name, price_text,
                                      buyer_role, company, contact_email, notes, history)
  values (public.next_ref(case when p_kind = 'order' then 'ORD' else 'MKT' end), p_kind, me.id, l.id, l.owner_id, l.title, l.item_type,
          l.provider_name, l.price_text,
          case when p_buyer_role in ('si', 'engineer', 'manufacturer') then p_buyer_role else 'manufacturer' end,
          left(coalesce(nullif(trim(p_company), ''), me.company), 160), left(coalesce(nullif(trim(p_contact_email), ''), me.email), 200),
          left(trim(coalesce(p_notes, '')), 2000),
          jsonb_build_array(public.history_entry(me.full_name, 'customer', 'placed',
            case when p_kind = 'order' then 'Purchase order sent to ' else 'Enquiry sent to ' end || l.provider_name)))
  returning * into m;
  return public.market_json(m, 'buyer');
end $$;

-- Orders and enquiries I placed
create or replace function public.my_market_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer']);
  return coalesce((select jsonb_agg(public.market_json(m, 'buyer') order by m.created_at desc)
                   from public.market_requests m where m.buyer_id = me.id), '[]'::jsonb);
end $$;

-- Orders and enquiries for my listings
create or replace function public.seller_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'superadmin']);
  return coalesce((select jsonb_agg(public.market_json(m, 'seller') order by (m.status = 'placed') desc, m.created_at desc)
                   from public.market_requests m where m.seller_id = me.id), '[]'::jsonb);
end $$;

-- p_status: accepted | declined | fulfilled
create or replace function public.seller_update_request(p_id uuid, p_status text, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.market_requests;
begin
  me := public.require_role(array['customer', 'superadmin']);
  select * into m from public.market_requests where id = p_id and seller_id = me.id for update;
  if m.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if not ((m.status = 'placed' and p_status in ('accepted', 'declined'))
       or (m.status = 'accepted' and p_status in ('fulfilled', 'declined'))) then
    raise exception 'You cannot change a request that is % to %.', m.status, p_status using errcode = '22023';
  end if;
  update public.market_requests
  set status = p_status, updated_at = now(),
      seller_note = case when coalesce(trim(p_note), '') = '' then seller_note else left(trim(p_note), 2000) end,
      history = history || public.history_entry(me.full_name, 'seller', p_status, coalesce(nullif(trim(p_note), ''), initcap(p_status)))
  where id = p_id returning * into m;
  return public.market_json(m, 'seller');
end $$;

create or replace function public.cancel_market_request(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.market_requests;
begin
  me := public.require_role(array['customer']);
  select * into m from public.market_requests where id = p_id and buyer_id = me.id for update;
  if m.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if m.status not in ('placed', 'accepted') then
    raise exception 'This request is already %.', m.status using errcode = '22023';
  end if;
  update public.market_requests
  set status = 'cancelled', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'customer', 'cancelled', 'Cancelled by buyer')
  where id = p_id returning * into m;
  return public.market_json(m, 'buyer');
end $$;

-- The seller's payment details, for the buyer of an accepted or fulfilled order only
create or replace function public.order_payment_details(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; m public.market_requests; d public.payout_details;
begin
  me := public.require_role(array['customer']);
  select * into m from public.market_requests where id = p_id and buyer_id = me.id;
  if m.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if m.kind <> 'order' or m.status not in ('accepted', 'fulfilled') then return null; end if;
  select * into d from public.payout_details where user_id = m.seller_id;
  if d.user_id is null then return jsonb_build_object('configured', false); end if;
  return jsonb_build_object('configured', true, 'beneficiary', d.beneficiary, 'upiId', d.upi_id,
                            'accountNumber', d.account_number, 'ifsc', d.ifsc, 'gstin', d.gstin);
end $$;

create or replace function public.admin_market_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['superadmin']);
  return coalesce((select jsonb_agg(public.market_json(m, 'admin') || jsonb_build_object('seller', public.user_json(m.seller_id))
                                    order by m.created_at desc)
                   from public.market_requests m), '[]'::jsonb);
end $$;

-- ───────────────────────────── Payment details ─────────────────────────────

create or replace function public.save_payout_details(
  p_beneficiary text, p_upi text, p_account text, p_ifsc text, p_gstin text
) returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.payout_details;
  v_upi text := trim(coalesce(p_upi, ''));
  v_acc text := regexp_replace(coalesce(p_account, ''), '\s', '', 'g');
  v_ifsc text := upper(trim(coalesce(p_ifsc, '')));
  v_gst text := upper(trim(coalesce(p_gstin, '')));
begin
  me := public.require_role(array['customer', 'superadmin']);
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

-- ───────────────────────────── Chat ─────────────────────────────

-- Find or start a thread with another person (optionally about a listing)
create or replace function public.open_chat(p_other uuid, p_listing_id uuid, p_topic text) returns uuid
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v_other public.profiles; t public.chat_threads;
begin
  me := public.require_role(array['customer', 'superadmin']);
  select * into v_other from public.profiles where id = p_other and active;
  if v_other.id is null or v_other.id = me.id then raise exception 'That person cannot be reached.' using errcode = 'P0002'; end if;
  -- Customers may only start chats with sellers of live listings, or the Superadmin
  if me.role <> 'superadmin' and v_other.role <> 'superadmin' then
    if p_listing_id is null or not exists (
      select 1 from public.listings l where l.id = p_listing_id and l.owner_id = p_other
        and l.active and not l.hidden_by_admin and public.seller_approved(l.owner_id, l.kind)) then
      raise exception 'You can chat with a provider from one of their listings.' using errcode = '42501';
    end if;
  end if;
  select * into t from public.chat_threads
  where ((starter_id = me.id and other_id = p_other) or (starter_id = p_other and other_id = me.id))
    and listing_id is not distinct from p_listing_id
  order by created_at limit 1;
  if t.id is null then
    insert into public.chat_threads (starter_id, other_id, listing_id, topic)
    values (me.id, p_other, p_listing_id, left(coalesce(trim(p_topic), ''), 160)) returning * into t;
  end if;
  return t.id;
end $$;

-- Chat with whoever owns a listing
create or replace function public.open_listing_chat(p_listing_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare l public.listings;
begin
  select * into l from public.listings where id = p_listing_id;
  if l.id is null then raise exception 'This offering is no longer available.' using errcode = 'P0002'; end if;
  return public.open_chat(l.owner_id, l.id, l.title);
end $$;

-- Chat between the buyer and seller of an order or enquiry (either side may open it)
create or replace function public.open_request_chat(p_request_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.market_requests; v_other uuid; t public.chat_threads;
begin
  me := public.require_role(array['customer', 'superadmin']);
  select * into m from public.market_requests where id = p_request_id and (buyer_id = me.id or seller_id = me.id);
  if m.id is null or m.seller_id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  v_other := case when m.buyer_id = me.id then m.seller_id else m.buyer_id end;
  if not exists (select 1 from public.profiles where id = v_other and active) then
    raise exception 'That person cannot be reached.' using errcode = 'P0002';
  end if;
  select * into t from public.chat_threads
  where ((starter_id = m.buyer_id and other_id = m.seller_id) or (starter_id = m.seller_id and other_id = m.buyer_id))
    and listing_id is not distinct from m.listing_id
  order by created_at limit 1;
  if t.id is null then
    insert into public.chat_threads (starter_id, other_id, listing_id, topic)
    values (m.buyer_id, m.seller_id, m.listing_id, left(m.listing_title, 160)) returning * into t;
  end if;
  return t.id;
end $$;

-- Chat with the first active Superadmin
create or replace function public.open_support_chat() returns uuid
language plpgsql security definer set search_path = public as $$
declare v_admin uuid;
begin
  select id into v_admin from public.profiles where role = 'superadmin' and active order by created_at limit 1;
  if v_admin is null then raise exception 'No Superadmin is available.' using errcode = 'P0002'; end if;
  return public.open_chat(v_admin, null, 'Jaipur Technology Support');
end $$;

create or replace function public.send_chat(p_thread uuid, p_body text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; t public.chat_threads; msg public.chat_messages;
begin
  me := public.require_role(array['customer', 'superadmin']);
  select * into t from public.chat_threads where id = p_thread;
  if t.id is null or not (t.starter_id = me.id or t.other_id = me.id or me.role = 'superadmin') then
    raise exception 'Chat not found.' using errcode = 'P0002';
  end if;
  if char_length(trim(coalesce(p_body, ''))) = 0 then raise exception 'Type a message first.' using errcode = '22023'; end if;
  insert into public.chat_messages (thread_id, sender_id, sender_name, body)
  values (t.id, me.id, case when me.role = 'superadmin' then me.full_name || ' (Superadmin)' else me.full_name end, left(trim(p_body), 2000))
  returning * into msg;
  update public.chat_threads set last_message_at = now() where id = t.id;
  return jsonb_build_object('id', msg.id, 'senderId', msg.sender_id, 'senderName', msg.sender_name, 'body', msg.body, 'createdAt', msg.created_at);
end $$;

-- My threads (the Superadmin sees every thread)
create or replace function public.my_chats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'superadmin']);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', t.id, 'topic', t.topic, 'listingId', t.listing_id, 'lastMessageAt', t.last_message_at,
      'other', public.user_json(case when t.starter_id = me.id then t.other_id else t.starter_id end),
      'starter', public.user_json(t.starter_id), 'recipient', public.user_json(t.other_id),
      'mine', t.starter_id = me.id or t.other_id = me.id,
      'lastMessage', (select jsonb_build_object('senderName', m.sender_name, 'body', left(m.body, 140), 'createdAt', m.created_at)
                      from public.chat_messages m where m.thread_id = t.id order by m.id desc limit 1)
    ) order by t.last_message_at desc)
    from public.chat_threads t
    where t.starter_id = me.id or t.other_id = me.id or me.role = 'superadmin'
  ), '[]'::jsonb);
end $$;

create or replace function public.chat_history(p_thread uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; t public.chat_threads;
begin
  me := public.require_role(array['customer', 'superadmin']);
  select * into t from public.chat_threads where id = p_thread;
  if t.id is null or not (t.starter_id = me.id or t.other_id = me.id or me.role = 'superadmin') then
    raise exception 'Chat not found.' using errcode = 'P0002';
  end if;
  return jsonb_build_object(
    'id', t.id, 'topic', t.topic,
    'other', public.user_json(case when t.starter_id = me.id then t.other_id else t.starter_id end),
    'messages', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'senderId', m.sender_id, 'senderName', m.sender_name,
                                                              'body', m.body, 'createdAt', m.created_at) order by m.id)
                          from (select * from public.chat_messages where thread_id = t.id order by id desc limit 200) m), '[]'::jsonb));
end $$;

-- ───────────────────────────── Grants ─────────────────────────────

do $$
declare f text;
begin
  foreach f in array array[
    'request_seller_access(text,text,text,text,text)', 'my_seller_status()', 'admin_seller_requests()',
    'admin_decide_seller_access(uuid,text,text)',
    'save_listing(uuid,text,text,text,text,text,text,text,boolean)', 'set_listing_active(uuid,boolean)', 'delete_listing(uuid)',
    'admin_set_listing_hidden(uuid,boolean)',
    'place_market_request(text,uuid,text,text,text,text)', 'my_market_requests()', 'seller_requests()',
    'seller_update_request(uuid,text,text)', 'cancel_market_request(uuid)', 'order_payment_details(uuid)', 'admin_market_requests()',
    'save_payout_details(text,text,text,text,text)',
    'open_chat(uuid,uuid,text)', 'open_listing_chat(uuid)', 'open_request_chat(uuid)', 'open_support_chat()', 'send_chat(uuid,text)', 'my_chats()', 'chat_history(uuid)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  -- Used inside the public listing rule, so visitors need it; internal JSON shapes are not callable
  execute 'grant execute on function public.seller_approved(uuid,text) to anon, authenticated';
  execute 'revoke execute on function public.market_listings(text) from public';
  execute 'grant execute on function public.market_listings(text) to anon, authenticated';
  foreach f in array array['listing_json(public.listings)', 'market_json(public.market_requests,text)', 'access_json(public.seller_access)'] loop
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
  l_plc uuid; l_scada uuid; v_thread uuid; v_missing text;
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
  update public.ref_counters set last_value = case prefix when 'ORD' then 1001 when 'MKT' then 601 else last_value end
  where prefix in ('ORD', 'MKT');

  select id into v_admin from public.profiles where email = 'arjun.sharma@jaipurtech.in';
  select id into v_vikram from public.profiles where email = 'vikram@aravalliprecision.in';
  select id into v_meera from public.profiles where email = 'meera@sitapuraauto.in';
  update public.profiles set role = 'customer', active = true, full_name = 'Karan Mehta', company = 'Apex Controls India', job_title = 'Sales Head', pillar_interest = 'run', last_seen_at = now() - interval '6 minutes'
    where email = 'sales@apexcontrols.in' returning id into v_apex;
  update public.profiles set role = 'customer', active = true, full_name = 'Priya Shekhawat', company = 'Jaipur Mechatronics', job_title = 'Services Lead', pillar_interest = 'grow', last_seen_at = now() - interval '15 minutes'
    where email = 'services@jaipurmechatronics.in' returning id into v_mech;
  update public.profiles set role = 'customer', active = true, full_name = 'Devendra Singh', company = 'Rajputana System Integrators', job_title = 'Managing Partner', pillar_interest = 'visibility', last_seen_at = now() - interval '33 minutes'
    where email = 'projects@rajputanasi.in' returning id into v_raj;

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
                                      company, contact_email, notes, status, seller_note, history, created_at, updated_at) values
    ('ORD-1001', 'order', v_vikram, l_plc, v_apex, 'Aravalli Edge PLC S40', 'hardware', 'Apex Controls India', '₹34,000 / unit', 'manufacturer',
     'Aravalli Precision Works', 'vikram@aravalliprecision.in', '4 units for Sitapura Line 2, delivery in 3 weeks', 'accepted',
     'Confirmed: 4 units ship from Jaipur in 12 working days.',
     jsonb_build_array(
       jsonb_build_object('at', now() - interval '5 hours', 'byName', 'Vikram Rathore', 'byRole', 'customer', 'status', 'placed', 'note', 'Purchase order sent to Apex Controls India'),
       jsonb_build_object('at', now() - interval '3 hours', 'byName', 'Karan Mehta', 'byRole', 'seller', 'status', 'accepted', 'note', 'Confirmed: 4 units ship from Jaipur in 12 working days.')),
     now() - interval '5 hours', now() - interval '3 hours'),
    ('MKT-601', 'enquiry', v_meera, l_scada, v_mech, 'SCADA & VFD Line Commissioning', 'service', 'Jaipur Mechatronics', '48-hr SLA', 'manufacturer',
     'Sitapura Auto Parts', 'meera@sitapuraauto.in', 'Need commissioning for 6 VFDs on the paint shop line next month.', 'placed', '',
     jsonb_build_array(jsonb_build_object('at', now() - interval '50 minutes', 'byName', 'Meera Kulkarni', 'byRole', 'customer', 'status', 'placed', 'note', 'Enquiry sent to Jaipur Mechatronics')),
     now() - interval '50 minutes', now() - interval '50 minutes');

  insert into public.chat_threads (starter_id, other_id, listing_id, topic, last_message_at, created_at)
  values (v_vikram, v_apex, l_plc, 'Aravalli Edge PLC S40', now() - interval '2 hours', now() - interval '4 hours')
  returning id into v_thread;
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (v_thread, v_vikram, 'Vikram Rathore', 'Does the S40 support Profinet as well as Modbus TCP?', now() - interval '4 hours'),
    (v_thread, v_apex, 'Karan Mehta', 'Modbus TCP and OPC-UA out of the box. Profinet needs the PN-2 add-on card.', now() - interval '2 hours');

  return 'Marketplace demo loaded';
end $$;

revoke execute on function public.seed_marketplace_demo() from public, anon, authenticated;
grant execute on function public.seed_marketplace_demo() to service_role;
