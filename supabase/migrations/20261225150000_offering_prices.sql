-- Part 11 (v0.9): price list (MRP) for offerings, who provides each offering, and dealers as their own kind.
-- * Dealers: "Dealer or distributor" is a sixth kind of business, with its own prices and choices.
--   Everything ticked for vendors is ticked for dealers too, once, so nobody loses anything.
-- * Who provides it: each offering, and each of its price plans, says Jaipur Technology or a named vendor.
-- * Prices: the Superadmin sets plans per offering and per kind of business: plan name, price, billing
--   (one time or a subscription), GST rate, GST included or not, setup fee and minimum term.
--   A business reads only its own kind's active prices, for offerings it can see. The team reads all.
-- * Page text: the Superadmin edits the text of the main, home and section pages with a pen, and can go back to an earlier version.
-- * Advanced: invite-only offerings and bundles, shown only to the profiles the Superadmin invites, with their own price and note.
-- Safe to run again, on its own on a v0.8 database or as part of the full schema file.

-- ───────────────────────────── Dealers: a sixth kind of business ─────────────────────────────
alter table public.business_profiles drop constraint if exists business_profiles_business_type_check;
alter table public.business_profiles add constraint business_profiles_business_type_check check (business_type in
  ('manufacturer', 'vendor', 'dealer', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other')) not valid; -- checked in full by the latest part (later kinds of member)

create or replace function public.audience_of_type(p_type text) returns text
language sql immutable as $$
  select case when p_type in ('system_house', 'company', 'vendor', 'dealer') then p_type
              when p_type in ('engineer', 'freelancer') then 'freelancer'
              else 'client' end
$$;

create or replace function public.clean_audiences(p jsonb) returns text[]
language sql immutable as $$
  select coalesce(array_agg(distinct x order by x), '{}'::text[])
  from jsonb_array_elements_text(case when jsonb_typeof(p) = 'array' then p else '[]'::jsonb end) x
  where x in ('client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer')
$$;

create or replace function public.save_my_business(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles; v_name text := public.b2b_text(p, 'name', 160);
begin
  me := public.require_role(array['customer', 'provider']);
  b := public.ensure_business(me.id);
  if char_length(v_name) < 2 then raise exception 'Enter your business name.' using errcode = '22023'; end if;
  if coalesce(p ->> 'businessType', b.business_type) not in ('manufacturer', 'vendor', 'dealer', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other') then
    raise exception 'Pick a business type from the list.' using errcode = '22023';
  end if;
  update public.business_profiles set
    display_name = v_name,
    business_type = coalesce(p ->> 'businessType', business_type),
    industry = public.b2b_text(p, 'industry', 80), city = public.b2b_text(p, 'city', 80), about = public.b2b_text(p, 'about', 1200),
    founded_year = nullif(p ->> 'foundedYear', '')::int, team_size = nullif(p ->> 'teamSize', '')::int,
    listed = coalesce((p ->> 'listed')::boolean, listed), show_growth = coalesce((p ->> 'showGrowth')::boolean, show_growth),
    profile_completed_at = coalesce(profile_completed_at, now()), updated_at = now()
  where user_id = me.id returning * into b;
  return public.business_public_json(b, true);
end $$;


alter table public.catalog_items drop constraint if exists catalog_items_audiences_check;
alter table public.catalog_items add constraint catalog_items_audiences_check check (audiences <@ array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[]);
alter table public.pillar_access drop constraint if exists pillar_access_audiences_check;
alter table public.pillar_access add constraint pillar_access_audiences_check check (audiences <@ array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[]);
alter table public.pillar_access alter column audiences set default array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[];
alter table public.loan_offers drop constraint if exists loan_offers_audiences_check;
alter table public.loan_offers add constraint loan_offers_audiences_check check (audiences <@ array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[]);
alter table public.loan_offers alter column audiences set default array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[];
alter table public.listings drop constraint if exists listings_audiences_check;
alter table public.listings add constraint listings_audiences_check check (cardinality(audiences) > 0 and audiences <@ array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[]);
alter table public.listings alter column audiences set default array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[];

-- Once: whatever vendors could see or open, dealers can too, until the Superadmin or a seller changes it
do $$
begin
  if not exists (select 1 from public.schema_marks where name = 'v0.9 dealers') then
    update public.catalog_items set audiences = (select array_agg(distinct x order by x) from unnest(audiences || array['dealer']) x) where 'vendor' = any (audiences);
    update public.pillar_access set audiences = (select array_agg(distinct x order by x) from unnest(audiences || array['dealer']) x) where 'vendor' = any (audiences);
    update public.loan_offers set audiences = (select array_agg(distinct x order by x) from unnest(audiences || array['dealer']) x) where 'vendor' = any (audiences);
    update public.listings set audiences = (select array_agg(distinct x order by x) from unnest(audiences || array['dealer']) x) where 'vendor' = any (audiences);
    insert into public.schema_marks (name) values ('v0.9 dealers');
  end if;
end $$;

-- New listings and finance offers default to all six kinds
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

create or replace function public.admin_save_offer(p_id uuid, p_bank_id uuid, p_title text, p_rate text, p_cap text default '', p_description text default '',
  p_active boolean default true, p_category text default null, p_audiences jsonb default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; o public.loan_offers; v_aud text[] := case when p_audiences is null then null else public.clean_audiences(p_audiences) end;
begin
  me := public.require_role(array['superadmin']);
  if char_length(coalesce(trim(p_title), '')) < 3 then raise exception 'Enter the offer name.' using errcode = '22023'; end if;
  if coalesce(trim(p_rate), '') = '' then raise exception 'Enter the rate or premium.' using errcode = '22023'; end if;
  if v_aud is not null and cardinality(v_aud) = 0 then raise exception 'Pick at least one type of business who sees it, or hide it.' using errcode = '22023'; end if;
  if p_id is null then
    if not exists (select 1 from public.banks where id = p_bank_id) then raise exception 'Pick a bank or insurer.' using errcode = '22023'; end if;
    insert into public.loan_offers (bank_id, title, rate, cap, description, active, created_by, category, audiences)
    values (p_bank_id, left(trim(p_title), 140), left(trim(p_rate), 40), left(coalesce(trim(p_cap), ''), 80), left(coalesce(trim(p_description), ''), 400),
            coalesce(p_active, true), me.id, coalesce(p_category, 'business_loan'), coalesce(v_aud, array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']))
    returning * into o;
  else
    update public.loan_offers set title = left(trim(p_title), 140), rate = left(trim(p_rate), 40), cap = left(coalesce(trim(p_cap), ''), 80),
      description = left(coalesce(trim(p_description), ''), 400), active = coalesce(p_active, active), category = coalesce(p_category, category),
      audiences = coalesce(v_aud, audiences)
    where id = p_id returning * into o;
    if o.id is null then raise exception 'Offer not found.' using errcode = 'P0002'; end if;
  end if;
  return to_jsonb(o);
end $$;

-- ───────────────────────────── Who provides each offering ─────────────────────────────
-- Empty means Jaipur Technology. Otherwise the vendor's name, shown as "by <name>".
alter table public.catalog_items add column if not exists provider_name text not null default '';
alter table public.catalog_items drop constraint if exists catalog_items_provider_name_check;
alter table public.catalog_items add constraint catalog_items_provider_name_check check (char_length(provider_name) <= 120);

create or replace function public.admin_set_offering_provider(p_id bigint, p_name text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items;
begin
  me := public.require_role(array['superadmin']);
  update public.catalog_items set provider_name = left(trim(regexp_replace(coalesce(p_name, ''), '^\s*(jaipur technology|jtc)\s*$', '', 'i')), 120),
    updated_at = now() where id = p_id returning * into c;
  if c.id is null then raise exception 'That offering is not there any more.' using errcode = 'P0002'; end if;
  return jsonb_build_object('id', c.id, 'providerName', c.provider_name);
end $$;

-- ───────────────────────────── Plans and prices ─────────────────────────────
create table if not exists public.offering_plans (
  id uuid primary key default gen_random_uuid(),
  item_id bigint not null references public.catalog_items (id) on delete cascade,
  audience text not null,
  provider_name text not null default '',
  plan_name text not null check (char_length(plan_name) between 1 and 60),
  price_rupees numeric(12, 2) not null check (price_rupees >= 0 and price_rupees < 10000000000),
  billing text not null default 'monthly' check (billing in ('one_time', 'monthly', 'quarterly', 'half_yearly', 'yearly')),
  gst_pct numeric(5, 2) not null default 18 check (gst_pct in (0, 3, 5, 12, 18, 28, 40)),
  price_includes_gst boolean not null default false,
  setup_fee_rupees numeric(12, 2) not null default 0 check (setup_fee_rupees >= 0 and setup_fee_rupees < 10000000000),
  min_months int check (min_months between 1 and 120),
  features text not null default '' check (char_length(features) <= 1000),
  note text not null default '' check (char_length(note) <= 300),
  sort int not null default 0,
  active boolean not null default true,
  -- Worked out from the price and GST rate, so every screen shows the same figures
  base_rupees numeric(12, 2) generated always as (case when price_includes_gst then round(price_rupees * 100 / (100 + gst_pct), 2) else price_rupees end) stored,
  gst_rupees numeric(12, 2) generated always as (case when price_includes_gst then price_rupees - round(price_rupees * 100 / (100 + gst_pct), 2) else round(price_rupees * gst_pct / 100, 2) end) stored,
  total_rupees numeric(12, 2) generated always as (case when price_includes_gst then price_rupees else price_rupees + round(price_rupees * gst_pct / 100, 2) end) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_name text not null default ''
);
alter table public.offering_plans add column if not exists provider_name text not null default '';
alter table public.offering_plans drop constraint if exists offering_plans_audience_check;
alter table public.offering_plans add constraint offering_plans_audience_check check (audience in ('client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer'));
alter table public.offering_plans drop constraint if exists offering_plans_provider_name_check;
alter table public.offering_plans add constraint offering_plans_provider_name_check check (char_length(provider_name) <= 120);
create index if not exists offering_plans_item_idx on public.offering_plans (item_id, audience, sort);
drop index if exists public.offering_plans_name_uq;
create unique index if not exists offering_plans_name_provider_uq on public.offering_plans (item_id, audience, lower(provider_name), lower(plan_name));
alter table public.offering_plans enable row level security;

-- A business sees only its own kind's active plans, for offerings it can see; the team sees every plan.
-- A vendor named as the provider still sees only its own kind's prices, like everyone else.
drop policy if exists "own kind or team" on public.offering_plans;
create policy "own kind or team" on public.offering_plans for select using (
  (select auth.uid()) is not null
  and ((select public.is_team())
       or (active and audience = (select public.my_audience())
           and exists (select 1 from public.catalog_items c
                       where c.id = offering_plans.item_id and c.active
                         and c.pillar in (select unnest(public.my_pillars()))
                         and (select public.my_audience()) = any (c.audiences)))));
revoke all on public.offering_plans from anon;
revoke insert, update, delete, truncate on public.offering_plans from authenticated;

-- Superadmin: add or change a plan. p keys: id (to edit), itemId, audiences [one or more kinds, for a new plan],
-- providerName (empty = Jaipur Technology), planName, price, billing, gstPct, includesGst, setupFee, minMonths,
-- features, note, sort, active. A new plan given several kinds is saved once for each kind, so each kind's
-- price can then differ.
drop function if exists public.admin_save_offering_plan(jsonb);
create or replace function public.admin_save_offering_plan(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; r public.offering_plans; v_item bigint; v_aud text[]; a text; v_ids uuid[] := '{}';
  v_name text; v_prov text; v_price numeric; v_setup numeric; v_gst numeric; v_billing text; v_min int;
begin
  me := public.require_role(array['superadmin']);
  if nullif(p ->> 'id', '') is not null then
    select * into r from public.offering_plans where id = (p ->> 'id')::uuid;
    if r.id is null then raise exception 'That plan is not there any more.' using errcode = 'P0002'; end if;
  end if;
  v_item := coalesce(r.item_id, nullif(p ->> 'itemId', '')::bigint);
  if not exists (select 1 from public.catalog_items where id = v_item) then raise exception 'Pick an offering.' using errcode = '22023'; end if;
  v_name := left(trim(coalesce(p ->> 'planName', r.plan_name, '')), 60);
  if v_name = '' then raise exception 'Give the plan a name, for example Standard.' using errcode = '22023'; end if;
  v_prov := left(trim(regexp_replace(coalesce(p ->> 'providerName', r.provider_name,
                    (select provider_name from public.catalog_items where id = v_item), ''), '^\s*(jaipur technology|jtc)\s*$', '', 'i')), 120);
  begin
    v_price := round(coalesce(nullif(regexp_replace(coalesce(p ->> 'price', ''), '[^0-9.]', '', 'g'), ''), r.price_rupees::text)::numeric, 2);
    v_setup := round(coalesce(nullif(regexp_replace(coalesce(p ->> 'setupFee', ''), '[^0-9.]', '', 'g'), ''), r.setup_fee_rupees::text, '0')::numeric, 2);
  exception when others then raise exception 'Enter the price in rupees, for example 4999.' using errcode = '22023';
  end;
  if v_price is null then raise exception 'Enter the price in rupees, for example 4999.' using errcode = '22023'; end if;
  v_gst := coalesce(nullif(p ->> 'gstPct', '')::numeric, r.gst_pct, 18);
  if v_gst not in (0, 3, 5, 12, 18, 28, 40) then raise exception 'Pick a GST rate: 0, 3, 5, 12, 18, 28 or 40%%.' using errcode = '22023'; end if;
  v_billing := coalesce(nullif(p ->> 'billing', ''), r.billing, 'monthly');
  if v_billing not in ('one_time', 'monthly', 'quarterly', 'half_yearly', 'yearly') then raise exception 'Pick how often it is billed.' using errcode = '22023'; end if;
  v_min := nullif(p ->> 'minMonths', '')::int;
  if v_min is not null and v_min not between 1 and 120 then raise exception 'The minimum term is 1 to 120 months.' using errcode = '22023'; end if;

  if r.id is not null then
    if exists (select 1 from public.offering_plans where item_id = r.item_id and audience = r.audience and lower(provider_name) = lower(v_prov)
                 and lower(plan_name) = lower(v_name) and id <> r.id) then
      raise exception 'This offering already has a % plan from that provider for that kind of business.', v_name using errcode = '23505';
    end if;
    update public.offering_plans set plan_name = v_name, provider_name = v_prov, price_rupees = v_price, billing = v_billing, gst_pct = v_gst,
      price_includes_gst = coalesce((p ->> 'includesGst')::boolean, price_includes_gst), setup_fee_rupees = v_setup,
      min_months = case when p ? 'minMonths' then v_min else min_months end,
      features = case when p ? 'features' then left(trim(p ->> 'features'), 1000) else features end,
      note = case when p ? 'note' then left(trim(p ->> 'note'), 300) else note end,
      sort = coalesce(nullif(p ->> 'sort', '')::int, sort), active = coalesce((p ->> 'active')::boolean, active),
      updated_at = now(), updated_by_name = me.full_name
    where id = r.id returning * into r;
    return jsonb_build_array(to_jsonb(r));
  end if;

  v_aud := public.clean_audiences(p -> 'audiences');
  if cardinality(v_aud) = 0 then raise exception 'Pick at least one kind of business for this price.' using errcode = '22023'; end if;
  foreach a in array v_aud loop
    if exists (select 1 from public.offering_plans where item_id = v_item and audience = a and lower(provider_name) = lower(v_prov) and lower(plan_name) = lower(v_name)) then
      raise exception 'This offering already has a % plan from that provider for that kind of business. Edit it instead.', v_name using errcode = '23505';
    end if;
    insert into public.offering_plans (item_id, audience, provider_name, plan_name, price_rupees, billing, gst_pct, price_includes_gst, setup_fee_rupees,
                                       min_months, features, note, sort, active, updated_by_name)
    values (v_item, a, v_prov, v_name, v_price, v_billing, v_gst, coalesce((p ->> 'includesGst')::boolean, false), v_setup, v_min,
            left(trim(coalesce(p ->> 'features', '')), 1000), left(trim(coalesce(p ->> 'note', '')), 300),
            coalesce(nullif(p ->> 'sort', '')::int, (select coalesce(max(sort), 0) + 1 from public.offering_plans where item_id = v_item and audience = a)),
            coalesce((p ->> 'active')::boolean, true), me.full_name)
    returning id into r.id;
    v_ids := v_ids || r.id;
  end loop;
  return (select jsonb_agg(to_jsonb(x)) from public.offering_plans x where x.id = any (v_ids));
end $$;

create or replace function public.admin_delete_offering_plan(p_id uuid) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['superadmin']);
  delete from public.offering_plans where id = p_id;
  if not found then raise exception 'That plan is not there any more.' using errcode = 'P0002'; end if;
  return true;
end $$;

do $$
begin
  execute 'revoke execute on function public.admin_save_offering_plan(jsonb) from public, anon';
  execute 'grant execute on function public.admin_save_offering_plan(jsonb) to authenticated';
  execute 'revoke execute on function public.admin_delete_offering_plan(uuid) from public, anon';
  execute 'grant execute on function public.admin_delete_offering_plan(uuid) to authenticated';
  execute 'revoke execute on function public.admin_set_offering_provider(bigint, text) from public, anon';
  execute 'grant execute on function public.admin_set_offering_provider(bigint, text) to authenticated';
  execute 'revoke execute on function public.save_listing(uuid,text,text,text,text,text,text,text,boolean,jsonb) from public, anon';
  execute 'grant execute on function public.save_listing(uuid,text,text,text,text,text,text,text,boolean,jsonb) to authenticated';
  execute 'grant select on public.offering_plans to authenticated';
end $$;

-- ───────────────────────────── Page text the Superadmin edits with the pen ─────────────────────────────
-- Plain text only, for the main page, the home page and the four section pages. Screens show it as text,
-- never as HTML, so nothing typed here can run as code. Every save keeps the earlier version, so the
-- Superadmin can go back to it.
create table if not exists public.page_content (
  key text primary key check (key in ('landing', 'home', 'grow', 'run', 'visibility', 'finance')),
  content jsonb not null default '{}'::jsonb check (jsonb_typeof(content) = 'object' and pg_column_size(content) < 200000),
  updated_at timestamptz not null default now(),
  updated_by_name text not null default ''
);
create table if not exists public.page_content_history (
  id bigint generated always as identity primary key,
  key text not null,
  content jsonb not null,
  saved_at timestamptz not null default now(),
  saved_by_name text not null default ''
);
create index if not exists page_content_history_key_idx on public.page_content_history (key, saved_at desc);
alter table public.page_content enable row level security;
alter table public.page_content_history enable row level security;
drop policy if exists "anyone reads page text" on public.page_content;
create policy "anyone reads page text" on public.page_content for select using (true);
drop policy if exists "team reads earlier versions" on public.page_content_history;
create policy "team reads earlier versions" on public.page_content_history for select using ((select public.is_team()));
revoke insert, update, delete, truncate on public.page_content, public.page_content_history from anon, authenticated;

-- p_content: { "hero.title": "text", ... }. Keys are short names, values plain text. An empty object puts
-- the page back to its original wording. Returns the saved content.
create or replace function public.admin_save_page_content(p_key text, p_content jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v jsonb := '{}'::jsonb; k text; t text; old jsonb;
begin
  me := public.require_role(array['superadmin']);
  if p_key not in ('landing', 'home', 'grow', 'run', 'visibility', 'finance') then raise exception 'That page cannot be edited.' using errcode = '22023'; end if;
  if jsonb_typeof(p_content) <> 'object' then raise exception 'Nothing to save.' using errcode = '22023'; end if;
  if (select count(*) from jsonb_object_keys(p_content)) > 150 then raise exception 'Too many pieces of text on one page.' using errcode = '22023'; end if;
  for k, t in select key, value from jsonb_each_text(p_content) loop
    if k !~ '^[a-z0-9_.-]{1,60}$' then raise exception 'Unknown piece of text: %', left(k, 60) using errcode = '22023'; end if;
    t := regexp_replace(coalesce(t, ''), '[\x01-\x08\x0B\x0C\x0E-\x1F\x7F]', '', 'g');
    if char_length(t) > 3000 then raise exception 'One piece of text is longer than 3000 characters.' using errcode = '22023'; end if;
    if trim(t) <> '' then v := v || jsonb_build_object(k, t); end if;
  end loop;
  select content into old from public.page_content where key = p_key;
  if old is not null and old <> v then
    insert into public.page_content_history (key, content, saved_by_name)
    select p_key, old, coalesce((select updated_by_name from public.page_content where key = p_key), '');
    delete from public.page_content_history where key = p_key and id not in
      (select id from public.page_content_history where key = p_key order by saved_at desc, id desc limit 30);
  end if;
  insert into public.page_content (key, content, updated_at, updated_by_name) values (p_key, v, now(), me.full_name)
  on conflict (key) do update set content = excluded.content, updated_at = now(), updated_by_name = me.full_name;
  return v;
end $$;

do $$
begin
  execute 'revoke execute on function public.admin_save_page_content(text, jsonb) from public, anon';
  execute 'grant execute on function public.admin_save_page_content(text, jsonb) to authenticated';
  execute 'grant select on public.page_content to anon, authenticated';
  execute 'grant select on public.page_content_history to authenticated';
end $$;

-- ───────────────────────────── Advanced: invite-only offerings and bundles ─────────────────────────────
-- Offerings only the Superadmin's chosen members see, like a special offer made for one profile.
-- A bundle sells several Advanced offerings as one, with its own name, price and provider.
-- Nobody who is not invited can read that they exist: not in lists, counts, links, prices or requests.
-- A switched-off offering drops out of every bundle it is in; a bundle with nothing switched on left is hidden.
-- A deleted offering leaves its bundles; requests about it are kept with its name.
create table if not exists public.advanced_offerings (
  id uuid primary key default gen_random_uuid(),
  key text unique,
  kind text not null default 'single' check (kind in ('single', 'bundle')),
  title text not null check (char_length(title) between 3 and 80),
  body text not null default '' check (char_length(body) <= 600),
  icon text not null default 'workspace_premium' check (icon ~ '^[a-z0-9_]{1,40}$'),
  provider_name text not null default '' check (char_length(provider_name) <= 120),
  price_rupees numeric(12, 2) check (price_rupees >= 0 and price_rupees < 10000000000),
  billing text not null default 'one_time' check (billing in ('one_time', 'monthly', 'quarterly', 'half_yearly', 'yearly')),
  gst_pct numeric(5, 2) not null default 18 check (gst_pct in (0, 3, 5, 12, 18, 28, 40)),
  price_includes_gst boolean not null default false,
  active boolean not null default true,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_name text not null default ''
);
create table if not exists public.advanced_bundle_items (
  bundle_id uuid not null references public.advanced_offerings (id) on delete cascade,
  item_id uuid not null references public.advanced_offerings (id) on delete cascade,
  primary key (bundle_id, item_id),
  check (bundle_id <> item_id)
);
-- One invite: one offering or bundle for one profile, with an optional price and note just for them
create table if not exists public.advanced_invites (
  id uuid primary key default gen_random_uuid(),
  offering_id uuid not null references public.advanced_offerings (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  note text not null default '' check (char_length(note) <= 300),
  price_rupees numeric(12, 2) check (price_rupees >= 0 and price_rupees < 10000000000),
  billing text check (billing in ('one_time', 'monthly', 'quarterly', 'half_yearly', 'yearly')),
  gst_pct numeric(5, 2) check (gst_pct in (0, 3, 5, 12, 18, 28, 40)),
  price_includes_gst boolean,
  invited_by_name text not null default '',
  created_at timestamptz not null default now(),
  unique (offering_id, user_id)
);
create index if not exists advanced_invites_user_idx on public.advanced_invites (user_id);
create table if not exists public.advanced_requests (
  id uuid primary key default gen_random_uuid(),
  offering_id uuid references public.advanced_offerings (id) on delete set null,
  offering_title text not null,
  user_id uuid not null references public.profiles (id) on delete cascade,
  note text not null default '' check (char_length(note) <= 1000),
  status text not null default 'new' check (status in ('new', 'in_progress', 'done', 'declined')),
  created_at timestamptz not null default now()
);
create index if not exists advanced_requests_user_idx on public.advanced_requests (user_id, created_at desc);

-- The offerings the caller was invited to: directly, or as part of a bundle they were invited to
create or replace function public.my_advanced_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  with direct as (
    select o.id from public.advanced_invites i join public.advanced_offerings o on o.id = i.offering_id
    where i.user_id = auth.uid() and o.active
      and (o.kind = 'single' or exists (select 1 from public.advanced_bundle_items b join public.advanced_offerings x on x.id = b.item_id
                                        where b.bundle_id = o.id and x.active))
  )
  select coalesce(array_agg(distinct id), '{}') from (
    select id from direct
    union
    select b.item_id from public.advanced_bundle_items b join public.advanced_offerings x on x.id = b.item_id
    where b.bundle_id in (select id from direct) and x.active
  ) t
$$;

alter table public.advanced_offerings enable row level security;
alter table public.advanced_bundle_items enable row level security;
alter table public.advanced_invites enable row level security;
alter table public.advanced_requests enable row level security;
drop policy if exists "invited or team" on public.advanced_offerings;
create policy "invited or team" on public.advanced_offerings for select using (
  (select auth.uid()) is not null and ((select public.is_team()) or id in (select unnest(public.my_advanced_ids()))));
drop policy if exists "invited or team" on public.advanced_bundle_items;
create policy "invited or team" on public.advanced_bundle_items for select using (
  (select auth.uid()) is not null and ((select public.is_team())
    or (bundle_id in (select unnest(public.my_advanced_ids())) and item_id in (select unnest(public.my_advanced_ids())))));
drop policy if exists "own invite or team" on public.advanced_invites;
create policy "own invite or team" on public.advanced_invites for select using (
  (select auth.uid()) is not null and ((select public.is_team())
    or (user_id = (select auth.uid()) and offering_id in (select unnest(public.my_advanced_ids())))));
drop policy if exists "own request or team" on public.advanced_requests;
create policy "own request or team" on public.advanced_requests for select using (
  (select auth.uid()) is not null and ((select public.is_team()) or user_id = (select auth.uid())));
revoke all on public.advanced_offerings, public.advanced_bundle_items, public.advanced_invites, public.advanced_requests from anon;
revoke insert, update, delete, truncate on public.advanced_offerings, public.advanced_bundle_items, public.advanced_invites, public.advanced_requests from authenticated;

-- The five Advanced offerings Pawan named. Short neutral wording for the Superadmin to change.
insert into public.advanced_offerings (key, title, body, icon, sort) values
  ('server-infra', 'Server Infrastructure', 'Servers and hosting set up and looked after for your business.', 'dns', 1),
  ('ai-infra', 'AI Infrastructure', 'Computing set up for running AI in your business.', 'memory', 2),
  ('inbuilt-application', 'In-built Application', 'An application built into your business, made for how you work.', 'apps', 3),
  ('hardware-prototyping', 'Hardware Prototyping', 'Turn a hardware idea into a working prototype.', 'developer_board', 4),
  ('industrial-tech-stack', 'Industrial Technical Stack', 'The technical stack for your plant or industrial business, put together and set up.', 'precision_manufacturing', 5)
on conflict (key) do nothing;

-- Superadmin: add or change an Advanced offering or bundle. p keys: id, kind (single|bundle), title, body, icon,
-- providerName, price, billing, gstPct, includesGst, active, sort, items [ids of single offerings, for a bundle]
create or replace function public.admin_save_advanced(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; o public.advanced_offerings; v_kind text; v_title text; v_price numeric; v_items uuid[];
begin
  me := public.require_role(array['superadmin']);
  if nullif(p ->> 'id', '') is not null then
    select * into o from public.advanced_offerings where id = (p ->> 'id')::uuid;
    if o.id is null then raise exception 'That offering is not there any more.' using errcode = 'P0002'; end if;
  end if;
  v_kind := coalesce(o.kind, nullif(p ->> 'kind', ''), 'single');
  if v_kind not in ('single', 'bundle') then raise exception 'Pick an offering or a bundle.' using errcode = '22023'; end if;
  v_title := left(trim(coalesce(p ->> 'title', o.title, '')), 80);
  if char_length(v_title) < 3 then raise exception 'Enter a name of at least 3 characters.' using errcode = '22023'; end if;
  if exists (select 1 from public.advanced_offerings where lower(title) = lower(v_title) and id is distinct from o.id) then
    raise exception 'There is already an Advanced offering called %.', v_title using errcode = '23505';
  end if;
  begin
    v_price := case when p ? 'price' then round(nullif(regexp_replace(coalesce(p ->> 'price', ''), '[^0-9.]', '', 'g'), '')::numeric, 2) else o.price_rupees end;
  exception when others then raise exception 'Enter the price in rupees, for example 49999.' using errcode = '22023';
  end;
  if coalesce(nullif(p ->> 'gstPct', '')::numeric, 18) not in (0, 3, 5, 12, 18, 28, 40) then raise exception 'Pick a GST rate: 0, 3, 5, 12, 18, 28 or 40%%.' using errcode = '22023'; end if;
  if v_kind = 'bundle' then
    select coalesce(array_agg(distinct x::uuid), '{}') into v_items
    from jsonb_array_elements_text(case when jsonb_typeof(p -> 'items') = 'array' then p -> 'items' else '[]' end) x;
    if cardinality(v_items) < 2 or (select count(*) from public.advanced_offerings where id = any (v_items) and kind = 'single') <> cardinality(v_items) then
      raise exception 'A bundle needs two or more Advanced offerings.' using errcode = '22023';
    end if;
  end if;
  if o.id is null then
    insert into public.advanced_offerings (kind, title, body, icon, provider_name, price_rupees, billing, gst_pct, price_includes_gst, active, sort, updated_by_name)
    values (v_kind, v_title, left(trim(coalesce(p ->> 'body', '')), 600), coalesce(nullif(lower(p ->> 'icon'), ''), case when v_kind = 'bundle' then 'inventory_2' else 'workspace_premium' end),
            left(trim(regexp_replace(coalesce(p ->> 'providerName', ''), '^\s*(jaipur technology|jtc)\s*$', '', 'i')), 120), v_price,
            coalesce(nullif(p ->> 'billing', ''), 'one_time'), coalesce(nullif(p ->> 'gstPct', '')::numeric, 18), coalesce((p ->> 'includesGst')::boolean, false),
            coalesce((p ->> 'active')::boolean, true), coalesce(nullif(p ->> 'sort', '')::int, (select coalesce(max(sort), 0) + 1 from public.advanced_offerings)), me.full_name)
    returning * into o;
  else
    update public.advanced_offerings set title = v_title, body = left(trim(coalesce(p ->> 'body', body)), 600),
      icon = coalesce(nullif(lower(p ->> 'icon'), ''), icon),
      provider_name = case when p ? 'providerName' then left(trim(regexp_replace(coalesce(p ->> 'providerName', ''), '^\s*(jaipur technology|jtc)\s*$', '', 'i')), 120) else provider_name end,
      price_rupees = v_price, billing = coalesce(nullif(p ->> 'billing', ''), billing), gst_pct = coalesce(nullif(p ->> 'gstPct', '')::numeric, gst_pct),
      price_includes_gst = coalesce((p ->> 'includesGst')::boolean, price_includes_gst), active = coalesce((p ->> 'active')::boolean, active),
      sort = coalesce(nullif(p ->> 'sort', '')::int, sort), updated_at = now(), updated_by_name = me.full_name
    where id = o.id returning * into o;
  end if;
  if v_kind = 'bundle' then
    delete from public.advanced_bundle_items where bundle_id = o.id and not (item_id = any (v_items));
    insert into public.advanced_bundle_items (bundle_id, item_id) select o.id, x from unnest(v_items) x on conflict do nothing;
  end if;
  return to_jsonb(o);
end $$;

create or replace function public.admin_delete_advanced(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  perform public.require_role(array['superadmin']);
  select count(*) into n from public.advanced_requests where offering_id = p_id;
  update public.advanced_requests r set offering_title = o.title from public.advanced_offerings o where o.id = p_id and r.offering_id = p_id;
  delete from public.advanced_offerings where id = p_id;
  if not found then raise exception 'That offering is not there any more.' using errcode = 'P0002'; end if;
  -- A bundle left with fewer than two offerings stays, so the Superadmin can add to it or delete it
  return jsonb_build_object('deleted', true, 'requestsKept', n);
end $$;

-- Invite one profile by email. p keys: offeringId, email, note, price, billing, gstPct, includesGst.
-- Inviting again updates the note and price. Nothing is emailed: the offer appears in their account.
create or replace function public.admin_invite_advanced(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; u public.profiles; o public.advanced_offerings; i public.advanced_invites; v_price numeric;
begin
  me := public.require_role(array['superadmin']);
  select * into o from public.advanced_offerings where id = nullif(p ->> 'offeringId', '')::uuid;
  if o.id is null then raise exception 'Pick an Advanced offering.' using errcode = 'P0002'; end if;
  select * into u from public.profiles where lower(email) = lower(trim(coalesce(p ->> 'email', ''))) and role in ('customer', 'provider') and active;
  if u.id is null then raise exception 'No business account uses that email. Check it, or ask them to join first.' using errcode = 'P0002'; end if;
  begin
    v_price := round(nullif(regexp_replace(coalesce(p ->> 'price', ''), '[^0-9.]', '', 'g'), '')::numeric, 2);
  exception when others then raise exception 'Enter the price in rupees, for example 49999.' using errcode = '22023';
  end;
  if nullif(p ->> 'gstPct', '') is not null and (p ->> 'gstPct')::numeric not in (0, 3, 5, 12, 18, 28, 40) then
    raise exception 'Pick a GST rate: 0, 3, 5, 12, 18, 28 or 40%%.' using errcode = '22023';
  end if;
  insert into public.advanced_invites (offering_id, user_id, note, price_rupees, billing, gst_pct, price_includes_gst, invited_by_name)
  values (o.id, u.id, left(trim(coalesce(p ->> 'note', '')), 300), v_price, nullif(p ->> 'billing', ''), nullif(p ->> 'gstPct', '')::numeric,
          (p ->> 'includesGst')::boolean, me.full_name)
  on conflict (offering_id, user_id) do update set note = excluded.note, price_rupees = excluded.price_rupees, billing = excluded.billing,
    gst_pct = excluded.gst_pct, price_includes_gst = excluded.price_includes_gst, invited_by_name = excluded.invited_by_name
  returning * into i;
  return to_jsonb(i) || jsonb_build_object('name', u.full_name, 'company', u.company, 'email', u.email);
end $$;

create or replace function public.admin_revoke_advanced(p_invite_id uuid) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['superadmin']);
  delete from public.advanced_invites where id = p_invite_id;
  if not found then raise exception 'That invite is not there any more.' using errcode = 'P0002'; end if;
  return true;
end $$;

-- An invited member asks about an Advanced offering or bundle. Anyone else gets the same answer as for
-- something that does not exist.
create or replace function public.advanced_request(p_offering_id uuid, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; o public.advanced_offerings; r public.advanced_requests;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into o from public.advanced_offerings where id = p_offering_id and id = any (public.my_advanced_ids());
  if o.id is null then raise exception 'Not found.' using errcode = 'P0002'; end if;
  insert into public.advanced_requests (offering_id, offering_title, user_id, note) values (o.id, o.title, me.id, left(trim(coalesce(p_note, '')), 1000))
  returning * into r;
  return to_jsonb(r);
end $$;

create or replace function public.admin_set_advanced_request(p_id uuid, p_status text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  if p_status not in ('new', 'in_progress', 'done', 'declined') then raise exception 'Unknown status.' using errcode = '22023'; end if;
  update public.advanced_requests set status = p_status where id = p_id;
  if not found then raise exception 'That request is not there any more.' using errcode = 'P0002'; end if;
  return true;
end $$;

-- my_access also says whether the caller has any Advanced offering, so the Advanced section shows only then
create or replace function public.my_access() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('audience', public.my_audience(), 'pillars', to_jsonb(public.my_pillars()),
    'businessType', (select business_type from public.business_profiles where user_id = auth.uid()),
    'profileComplete', case when (select role from public.profiles where id = auth.uid()) in ('customer', 'provider')
                            then coalesce((select profile_completed_at is not null from public.business_profiles where user_id = auth.uid()), false)
                            else true end,
    'advanced', cardinality(public.my_advanced_ids()) > 0)
$$;

do $$
declare f text;
begin
  foreach f in array array['admin_save_advanced(jsonb)', 'admin_delete_advanced(uuid)', 'admin_invite_advanced(jsonb)', 'admin_revoke_advanced(uuid)',
                           'advanced_request(uuid,text)', 'admin_set_advanced_request(uuid,text)', 'my_access()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  -- Used inside the read rules, so signed-in members need it; visitors never do
  execute 'revoke execute on function public.my_advanced_ids() from public, anon';
  execute 'grant execute on function public.my_advanced_ids() to authenticated';
  execute 'grant select on public.advanced_offerings, public.advanced_bundle_items, public.advanced_invites, public.advanced_requests to authenticated';
end $$;
