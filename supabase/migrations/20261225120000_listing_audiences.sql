-- Part 10 (v0.8): who sees each listed service, software or hardware, and five kinds of business
-- instead of three. Clients, engineers and freelancers, system houses and SIs, solution companies,
-- and vendors can each be shown or hidden every offering, section, finance offer and listing.
-- Safe to run again: it keeps every choice the Superadmin and the sellers made.

-- ───────────────────────────── One-time upgrade marks ─────────────────────────────
create table if not exists public.schema_marks (
  name text primary key,
  done_at timestamptz not null default now()
);
alter table public.schema_marks enable row level security; -- no read rule: only the database uses it

-- Before v0.8, "System houses & companies" also covered companies and vendors. Anything ticked for them
-- stays visible to all three. Done once, so a later choice by the Superadmin is never undone.
do $$
declare extra text[] := array['company', 'vendor'] /* v0.8 split; dealers are added in Part 11 */;
begin
  if not exists (select 1 from public.schema_marks where name = 'v0.8 split system houses') then
    update public.catalog_items set audiences = (select array_agg(distinct x order by x) from unnest(audiences || extra) x)
      where 'system_house' = any (audiences);
    update public.pillar_access set audiences = (select array_agg(distinct x order by x) from unnest(audiences || extra) x)
      where 'system_house' = any (audiences);
    update public.loan_offers set audiences = (select array_agg(distinct x order by x) from unnest(audiences || extra) x)
      where 'system_house' = any (audiences);
    insert into public.schema_marks (name) values ('v0.8 split system houses');
  end if;
end $$;

-- ───────────────────────────── Listings: who sees them ─────────────────────────────
-- Every existing listing stays visible to every kind of business until its seller or the team changes it.
alter table public.listings add column if not exists audiences text[] not null
  default array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[];
alter table public.listings drop constraint if exists listings_audiences_check;
alter table public.listings add constraint listings_audiences_check
  check (cardinality(audiences) > 0 and audiences <@ array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[]);

-- A live listing is for a viewer whose kind of business is ticked on it. Bank and insurer officers keep
-- seeing what they saw before; the seller and the Jaipur Technology team always see it.
alter policy "live listings are public" on public.listings using (
  (select auth.uid()) is not null
  and ((active and not hidden_by_admin and (by_platform or public.seller_approved(owner_id, kind))
        and ((select public.my_audience()) = any (audiences) or (select public.my_audience()) = 'bank'))
       or owner_id = (select auth.uid()) or (select public.is_team())));

create or replace function public.listing_json(l public.listings) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', l.id, 'ownerId', l.owner_id, 'kind', l.kind, 'itemType', l.item_type, 'category', l.category,
    'pillar', l.pillar, 'title', l.title, 'summary', l.summary, 'price', l.price_text,
    'provider', l.provider_name, 'byPlatform', l.by_platform, 'active', l.active, 'hiddenByAdmin', l.hidden_by_admin,
    'audiences', to_jsonb(l.audiences),
    'live', l.active and not l.hidden_by_admin and (l.by_platform or public.seller_approved(l.owner_id, l.kind)),
    'createdAt', l.created_at, 'updatedAt', l.updated_at)
$$;

-- Live listings for the marketplace and section pages: only those for the caller's kind of business,
-- and nothing from a section the caller cannot open.
create or replace function public.market_listings(p_pillar text) returns jsonb
language sql stable security definer set search_path = public as $$
  with me as (select public.my_audience() aud, public.my_pillars() pillars)
  select coalesce(jsonb_agg(public.listing_json(l) order by l.by_platform desc, l.created_at desc), '[]'::jsonb)
  from public.listings l, me
  where auth.uid() is not null
    and l.active and not l.hidden_by_admin and (l.by_platform or public.seller_approved(l.owner_id, l.kind))
    and (me.aud in ('team', 'bank') or me.aud = any (l.audiences))
    and (nullif(p_pillar, '') is null or (l.pillar = p_pillar and (me.aud = 'team' or p_pillar = any (me.pillars))))
$$;

-- Sellers and the team pick who sees each listing (p_audiences: a list; left out = keep as it is)
drop function if exists public.save_listing(uuid, text, text, text, text, text, text, text, boolean);
create or replace function public.save_listing(
  p_id uuid, p_kind text, p_item_type text, p_category text, p_pillar text,
  p_title text, p_summary text, p_price text, p_active boolean, p_audiences jsonb default null
) returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.listings; v_provider text; v_team boolean; v_aud text[];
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
    raise exception 'Unknown section.' using errcode = '22023';
  end if;
  if p_audiences is not null then
    v_aud := public.clean_audiences(p_audiences);
    if cardinality(v_aud) = 0 then
      raise exception 'Pick at least one kind of business who can see it.' using errcode = '22023';
    end if;
  end if;
  v_provider := case when v_team then 'Jaipur Technology' else coalesce(
    (select a.org_name from public.seller_access a where a.user_id = me.id and a.kind = p_kind and a.status = 'approved' order by a.created_at desc limit 1),
    nullif(me.company, ''), me.full_name) end;

  if p_id is null then
    insert into public.listings (owner_id, kind, item_type, category, pillar, title, summary, price_text, provider_name, active, by_platform, audiences)
    values (me.id, p_kind, p_item_type, left(trim(coalesce(p_category, '')), 60), nullif(p_pillar, ''), left(trim(p_title), 140),
            left(trim(coalesce(p_summary, '')), 600), left(trim(p_price), 60), left(v_provider, 160), coalesce(p_active, true), v_team,
            coalesce(v_aud, array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']))
    returning * into l;
  else
    update public.listings
    set item_type = p_item_type, category = left(trim(coalesce(p_category, '')), 60), pillar = nullif(p_pillar, ''),
        title = left(trim(p_title), 140), summary = left(trim(coalesce(p_summary, '')), 600), price_text = left(trim(p_price), 60),
        provider_name = left(v_provider, 160), active = coalesce(p_active, active), audiences = coalesce(v_aud, audiences), updated_at = now()
    where id = p_id and kind = p_kind and (owner_id = me.id or (v_team and by_platform))
    returning * into l;
    if l.id is null then raise exception 'Listing not found.' using errcode = 'P0002'; end if;
  end if;
  return public.listing_json(l);
end $$;

-- Ordering, enquiring or asking about a listing: only for a business that may see it, whatever screen
-- or link sent it. Seeds and team actions are not checked.
create or replace function public.check_listing_access() returns trigger
language plpgsql security definer set search_path = public as $$
declare a text; v_listing uuid;
begin
  if auth.uid() is null then return new; end if;
  v_listing := new.listing_id;
  if v_listing is null then return new; end if;
  a := public.my_audience();
  if a in ('team', 'bank') then return new; end if;
  if not exists (select 1 from public.listings l where l.id = v_listing and (a = any (l.audiences) or l.owner_id = auth.uid())) then
    raise exception 'This offering is not available for your business.' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists market_requests_access_check on public.market_requests;
create trigger market_requests_access_check before insert on public.market_requests for each row execute function public.check_listing_access();
drop trigger if exists chat_threads_listing_access_check on public.chat_threads;
create trigger chat_threads_listing_access_check before insert on public.chat_threads
  for each row when (new.kind = 'listing') execute function public.check_listing_access();

do $$
begin
  execute 'revoke execute on function public.save_listing(uuid,text,text,text,text,text,text,text,boolean,jsonb) from public, anon';
  execute 'grant execute on function public.save_listing(uuid,text,text,text,text,text,text,text,boolean,jsonb) to authenticated';
  execute 'revoke execute on function public.check_listing_access() from public, anon, authenticated';
  execute 'revoke execute on function public.market_listings(text) from public, anon';
  execute 'grant execute on function public.market_listings(text) to authenticated';
end $$;
