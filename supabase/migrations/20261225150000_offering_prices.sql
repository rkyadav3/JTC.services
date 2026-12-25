-- Part 11 (v0.9): the price list (MRP) for offerings, per kind of business.
-- The Superadmin sets plans for each offering and each kind of business: plan name, price, billing
-- (one time or a subscription), GST rate and whether the price includes GST, setup fee and minimum term.
-- A business reads only the prices for its own kind, and only for offerings it can see; the team reads all.
-- Also adds "Dealer or distributor" as a kind of business, counted with Vendors.
-- Safe to run again, on its own on a v0.8 database or as part of the full schema file.

-- ───────────────────────────── Dealers ─────────────────────────────
alter table public.business_profiles drop constraint if exists business_profiles_business_type_check;
alter table public.business_profiles add constraint business_profiles_business_type_check check (business_type in
  ('manufacturer', 'vendor', 'dealer', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other'));

create or replace function public.audience_of_type(p_type text) returns text
language sql immutable as $$
  select case when p_type in ('system_house', 'company', 'vendor') then p_type
              when p_type = 'dealer' then 'vendor'
              when p_type in ('engineer', 'freelancer') then 'freelancer'
              else 'client' end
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

-- ───────────────────────────── Plans and prices ─────────────────────────────
create table if not exists public.offering_plans (
  id uuid primary key default gen_random_uuid(),
  item_id bigint not null references public.catalog_items (id) on delete cascade,
  audience text not null check (audience in ('client', 'freelancer', 'system_house', 'company', 'vendor')),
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
create index if not exists offering_plans_item_idx on public.offering_plans (item_id, audience, sort);
create unique index if not exists offering_plans_name_uq on public.offering_plans (item_id, audience, lower(plan_name));
alter table public.offering_plans enable row level security;

-- A business sees only its own kind's plans, for offerings it can see; the team sees every plan.
drop policy if exists "own kind or team" on public.offering_plans;
create policy "own kind or team" on public.offering_plans for select using (
  (select auth.uid()) is not null
  and ((select public.is_team())
       or (active and audience = (select public.my_audience())
           and exists (select 1 from public.catalog_items c
                       where c.id = offering_plans.item_id and c.active
                         and c.pillar in (select unnest(public.my_pillars()))
                         and (select public.my_audience()) = any (c.audiences)))));
revoke insert, update, delete on public.offering_plans from anon, authenticated;
revoke all on public.offering_plans from anon;

-- Superadmin: add or change a plan. p keys: id (to edit), itemId, audiences [one or more kinds, for a new plan],
-- planName, price, billing, gstPct, includesGst, setupFee, minMonths, features, note, sort, active.
-- A new plan given several kinds is saved once for each kind, so each kind's price can then differ.
create or replace function public.admin_save_offering_plan(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; r public.offering_plans; v_item bigint; v_aud text[]; a text; v_ids uuid[] := '{}';
  v_name text; v_price numeric; v_setup numeric; v_gst numeric; v_billing text; v_min int;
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
    if exists (select 1 from public.offering_plans where item_id = r.item_id and audience = r.audience and lower(plan_name) = lower(v_name) and id <> r.id) then
      raise exception 'This offering already has a % plan for that kind of business.', v_name using errcode = '23505';
    end if;
    update public.offering_plans set plan_name = v_name, price_rupees = v_price, billing = v_billing, gst_pct = v_gst,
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
    if exists (select 1 from public.offering_plans where item_id = v_item and audience = a and lower(plan_name) = lower(v_name)) then
      raise exception 'This offering already has a % plan for that kind of business. Edit it instead.', v_name using errcode = '23505';
    end if;
    insert into public.offering_plans (item_id, audience, plan_name, price_rupees, billing, gst_pct, price_includes_gst, setup_fee_rupees,
                                       min_months, features, note, sort, active, updated_by_name)
    values (v_item, a, v_name, v_price, v_billing, v_gst, coalesce((p ->> 'includesGst')::boolean, false), v_setup, v_min,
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
  execute 'grant select on public.offering_plans to authenticated';
end $$;
