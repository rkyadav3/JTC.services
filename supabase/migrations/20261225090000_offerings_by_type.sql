-- v0.7: offerings by profile type (Rules section 17).
-- Each business fills in its company profile at first login. The kind of business it picks decides which
-- sections and offerings it sees:
--   client        = manufacturers, traders, service companies, startups and others who use or buy
--   freelancer    = engineers and freelancers
--   system_house  = system houses and system integrators (SIs)
--   company       = solution companies
--   vendor        = vendors and suppliers
-- A business that has no profile yet is treated by its login: customer = client, provider = system house or freelancer.
-- The Superadmin adds offerings, switches them on and off, and picks who sees each one
-- and each section. Banks, NBFCs and insurers list finance offerings by category.
-- Safe to run more than once, and safe on a database with or without v0.6.

-- ───────────────────────────── Tables and columns ─────────────────────────────

alter table public.catalog_items add column if not exists audiences text[] not null default array['client']::text[];
alter table public.catalog_items add column if not exists updated_at timestamptz;
-- The offering's own full page: intro, how it runs (steps) and what the business gets (benefits)
alter table public.catalog_items add column if not exists details jsonb not null default '{}'::jsonb;
alter table public.catalog_items drop constraint if exists catalog_items_details_check;
alter table public.catalog_items add constraint catalog_items_details_check check (jsonb_typeof(details) = 'object' and pg_column_size(details) < 20000);
alter table public.catalog_items drop constraint if exists catalog_items_audiences_check;
alter table public.catalog_items add constraint catalog_items_audiences_check
  check (audiences <@ array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[]);

create table if not exists public.pillar_access (
  pillar text primary key check (pillar in ('grow', 'run', 'visibility', 'finance')),
  audiences text[] not null default array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[]
    check (audiences <@ array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[]),
  updated_at timestamptz,
  updated_by_name text not null default ''
);
alter table public.pillar_access alter column audiences set default array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[];
alter table public.pillar_access drop constraint if exists pillar_access_audiences_check;
alter table public.pillar_access add constraint pillar_access_audiences_check check (audiences <@ array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[]);
insert into public.pillar_access (pillar) values ('grow'), ('run'), ('visibility'), ('finance') on conflict (pillar) do nothing;
alter table public.pillar_access enable row level security;
drop policy if exists "members read" on public.pillar_access;
create policy "members read" on public.pillar_access for select using ((select auth.uid()) is not null);

-- Banks, NBFCs and insurers, each with a kind; their offers each have a category and an audience
alter table public.banks add column if not exists kind text not null default 'bank';
alter table public.banks drop constraint if exists banks_kind_check;
alter table public.banks add constraint banks_kind_check check (kind in
  ('bank', 'public_bank', 'private_bank', 'cooperative_bank', 'small_finance_bank', 'development_bank', 'nbfc', 'insurer'));
alter table public.loan_offers add column if not exists category text not null default 'business_loan';
alter table public.loan_offers drop constraint if exists loan_offers_category_check;
alter table public.loan_offers add constraint loan_offers_category_check check (category in
  ('business_loan', 'term_loan', 'working_capital', 'machinery_loan', 'msme_loan', 'project_finance', 'trade_finance', 'invoice_finance', 'property_loan',
   'business_insurance', 'machinery_insurance', 'fire_insurance', 'marine_insurance', 'health_insurance', 'liability_insurance', 'credit_insurance', 'other'));
alter table public.loan_offers add column if not exists audiences text[] not null default array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[];
alter table public.loan_offers alter column audiences set default array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[];
alter table public.loan_offers drop constraint if exists loan_offers_audiences_check;
alter table public.loan_offers add constraint loan_offers_audiences_check
  check (audiences <@ array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[]);

-- Engineer and company profiles (the table comes from Part 7, which runs before this part)
alter table public.business_profiles drop constraint if exists business_profiles_business_type_check;
alter table public.business_profiles add constraint business_profiles_business_type_check check (business_type in
  ('manufacturer', 'vendor', 'dealer', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other')) not valid; -- checked in full by the latest part (later kinds of member)

-- Personal to-do list and sticky notes: private to each login
create table if not exists public.todo_notes (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  kind text not null default 'todo' check (kind in ('todo', 'note')),
  color text not null default 'yellow' check (color in ('yellow', 'green', 'blue', 'pink', 'gray')),
  due_on date,
  done boolean not null default false,
  pinned boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists todo_notes_owner_idx on public.todo_notes (owner_id, done, updated_at desc);
alter table public.todo_notes enable row level security;
drop policy if exists "owner only" on public.todo_notes;
create policy "owner only" on public.todo_notes for select using (owner_id = (select auth.uid()));

-- ───────────────────────────── Who is asking ─────────────────────────────

create or replace function public.audience_of_type(p_type text) returns text
language sql immutable as $$
  select case when p_type in ('system_house', 'company', 'vendor') then p_type
              when p_type = 'dealer' then 'dealer'
              when p_type in ('engineer', 'freelancer') then 'freelancer'
              else 'client' end
$$;

create or replace function public.my_audience() returns text
language sql stable security definer set search_path = public as $$
  select case
           when p.role in ('staff', 'superadmin') then 'team'
           when p.role = 'partner' then 'bank'
           when b.user_id is not null then public.audience_of_type(b.business_type)
           when p.role = 'provider' and pp.provider_kind = 'freelancer' then 'freelancer'
           when p.role = 'provider' then 'system_house'
           else 'client' end
  from public.profiles p
  left join public.provider_profiles pp on pp.user_id = p.id
  left join public.business_profiles b on b.user_id = p.id
  where p.id = auth.uid() and p.active
$$;

-- The sections the caller may open. Team: all four. Bank and insurer officers: Finance only.
create or replace function public.my_pillars() returns text[]
language sql stable security definer set search_path = public as $$
  with a as (select public.my_audience() aud)
  select case
    when (select aud from a) = 'team' then array['grow', 'run', 'visibility', 'finance']
    when (select aud from a) = 'bank' then array['finance']
    when (select aud from a) is null then '{}'::text[]
    else coalesce((select array_agg(x.pillar order by x.pillar) from public.pillar_access x where (select aud from a) = any (x.audiences)), '{}'::text[]) end
$$;

create or replace function public.my_access() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('audience', public.my_audience(), 'pillars', to_jsonb(public.my_pillars()),
    'businessType', (select business_type from public.business_profiles where user_id = auth.uid()),
    -- Businesses fill in the company profile at first login; everyone else has nothing to fill in
    'profileComplete', case when (select role from public.profiles where id = auth.uid()) in ('customer', 'provider')
                            then coalesce((select profile_completed_at is not null from public.business_profiles where user_id = auth.uid()), false)
                            else true end)
$$;

-- ───────────────────────────── Read rules ─────────────────────────────

alter policy "catalog is public" on public.catalog_items using (
  (select auth.uid()) is not null
  and ((select public.is_team())
       or (active and pillar in (select unnest(public.my_pillars()))
           and ((select public.my_audience()) = any (audiences) or (select public.my_audience()) = 'bank'))));

alter policy "offers visible" on public.loan_offers using (
  (select auth.uid()) is not null
  and ((active and 'finance' in (select unnest(public.my_pillars()))
        and ((select public.my_audience()) = any (audiences) or (select public.my_audience()) = 'bank')
        and exists (select 1 from public.banks b where b.id = loan_offers.bank_id and b.active))
       or bank_id = (select public.my_bank()) or (select public.is_team())));

-- Enquiries and loan applications: only for sections and offerings the business can see.
-- The functions that create them run as the caller, so these checks hold whatever screen sent them.
create or replace function public.check_enquiry_access() returns trigger
language plpgsql security definer set search_path = public as $$
declare a text;
begin
  if auth.uid() is null or auth.uid() <> new.user_id then return new; end if; -- seeds and team actions
  a := public.my_audience();
  if a = 'team' then return new; end if;
  if not (new.pillar = any (public.my_pillars())) then
    raise exception 'This section is not open to your account. Ask Jaipur Technology about it.' using errcode = '42501';
  end if;
  if exists (select 1 from public.catalog_items c where c.pillar = new.pillar and c.title = new.item)
     and not exists (select 1 from public.catalog_items c where c.pillar = new.pillar and c.title = new.item and c.active and a = any (c.audiences)) then
    raise exception 'This offering is not available for your account.' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists enquiries_access_check on public.enquiries;
create trigger enquiries_access_check before insert on public.enquiries for each row execute function public.check_enquiry_access();

create or replace function public.check_loan_access() returns trigger
language plpgsql security definer set search_path = public as $$
declare a text;
begin
  if auth.uid() is null or auth.uid() <> new.user_id then return new; end if;
  a := public.my_audience();
  if a = 'team' then return new; end if;
  if not ('finance' = any (public.my_pillars())) then
    raise exception 'Finance is not open to your account. Ask Jaipur Technology about it.' using errcode = '42501';
  end if;
  if new.offer_id is not null and not exists (select 1 from public.loan_offers o where o.id = new.offer_id and o.active and a = any (o.audiences)) then
    raise exception 'This offer is not available for your account.' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists loan_requests_access_check on public.loan_requests;
create trigger loan_requests_access_check before insert on public.loan_requests for each row execute function public.check_loan_access();

-- ───────────────────────────── Superadmin: offerings, sections, banks ─────────────────────────────

-- The full page of an offering: intro text, up to 8 steps and up to 8 benefits, each a short line
create or replace function public.clean_details(p jsonb) returns jsonb
language sql immutable as $$
  select jsonb_build_object(
    'intro', left(trim(coalesce(p ->> 'intro', '')), 2000),
    'steps', coalesce((select jsonb_agg(left(trim(x), 200) order by n) from jsonb_array_elements_text(case when jsonb_typeof(p -> 'steps') = 'array' then p -> 'steps' else '[]' end) with ordinality t(x, n)
                       where trim(x) <> '' and n <= 8), '[]'::jsonb),
    'benefits', coalesce((select jsonb_agg(left(trim(x), 200) order by n) from jsonb_array_elements_text(case when jsonb_typeof(p -> 'benefits') = 'array' then p -> 'benefits' else '[]' end) with ordinality t(x, n)
                          where trim(x) <> '' and n <= 8), '[]'::jsonb))
$$;

create or replace function public.clean_audiences(p jsonb) returns text[]
language sql immutable as $$
  select coalesce(array_agg(distinct x order by x), '{}'::text[])
  from jsonb_array_elements_text(case when jsonb_typeof(p) = 'array' then p else '[]'::jsonb end) x
  where x in ('client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer')
$$;

-- p keys: id (to edit), pillar, title, body, group, tag, icon, audiences, active, sort, details {intro, steps[], benefits[]}
create or replace function public.admin_save_catalog_item(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items; v_pillar text; v_title text; v_group text; v_icon text; v_aud text[]; v_key text; n int := 1;
  v_groups jsonb := '{"grow": ["sales", "ai", "service"], "run": ["ops", "finance", "people", "platform"],
                      "visibility": ["discovery", "intel", "outreach"], "finance": ["capital", "trade", "risk"]}';
begin
  me := public.require_role(array['superadmin']);
  if p ? 'id' and nullif(p ->> 'id', '') is not null then
    select * into c from public.catalog_items where id = (p ->> 'id')::bigint;
    if c.id is null then raise exception 'Offering not found.' using errcode = 'P0002'; end if;
  end if;
  v_pillar := coalesce(nullif(p ->> 'pillar', ''), c.pillar);
  if v_pillar not in ('grow', 'run', 'visibility', 'finance') then raise exception 'Pick a section.' using errcode = '22023'; end if;
  if c.id is not null and v_pillar <> c.pillar then raise exception 'An offering stays in its section. Add a new one in the other section.' using errcode = '22023'; end if;
  v_title := left(trim(coalesce(p ->> 'title', c.title, '')), 80);
  if char_length(v_title) < 3 then raise exception 'Enter a name of at least 3 letters.' using errcode = '22023'; end if;
  v_group := coalesce(nullif(p ->> 'group', ''), c.item_group, v_groups -> v_pillar ->> 0);
  if not (v_groups -> v_pillar) ? v_group then raise exception 'Pick a group for this section.' using errcode = '22023'; end if;
  v_icon := coalesce(nullif(trim(p ->> 'icon'), ''), c.icon, 'apps');
  if v_icon !~ '^[a-z0-9_]{2,40}$' then raise exception 'The icon name has letters, numbers and _ only (for example: language).' using errcode = '22023'; end if;
  v_aud := case when p ? 'audiences' then public.clean_audiences(p -> 'audiences') else coalesce(c.audiences, array['client']) end;
  if cardinality(v_aud) = 0 then raise exception 'Pick at least one type of business who sees it, or switch it off.' using errcode = '22023'; end if;
  if exists (select 1 from public.catalog_items where pillar = v_pillar and lower(title) = lower(v_title) and id is distinct from c.id) then
    raise exception 'This section already has an offering with that name.' using errcode = '23505';
  end if;
  if c.id is null then
    v_key := trim(both '-' from regexp_replace(lower(v_title), '[^a-z0-9]+', '-', 'g'));
    if v_key = '' then v_key := 'offering'; end if;
    while exists (select 1 from public.catalog_items where pillar = v_pillar and key = v_key || case when n = 1 then '' else '-' || n end) loop n := n + 1; end loop;
    v_key := v_key || case when n = 1 then '' else '-' || n end;
    insert into public.catalog_items (pillar, key, item_group, tag, icon, title, body, sort, active, audiences, details, updated_at)
    values (v_pillar, v_key, v_group, upper(left(trim(coalesce(p ->> 'tag', '')), 24)), v_icon, v_title, left(trim(coalesce(p ->> 'body', '')), 400),
            coalesce(nullif(p ->> 'sort', '')::int, (select coalesce(max(sort), 0) + 1 from public.catalog_items where pillar = v_pillar)),
            coalesce((p ->> 'active')::boolean, true), v_aud, public.clean_details(coalesce(p -> 'details', '{}')), now())
    returning * into c;
  else
    update public.catalog_items set item_group = v_group, tag = upper(left(trim(coalesce(p ->> 'tag', tag)), 24)), icon = v_icon, title = v_title,
      body = left(trim(coalesce(p ->> 'body', body)), 400), sort = coalesce(nullif(p ->> 'sort', '')::int, sort),
      active = coalesce((p ->> 'active')::boolean, active), audiences = v_aud,
      details = case when p ? 'details' then public.clean_details(p -> 'details') else details end, updated_at = now()
    where id = c.id returning * into c;
  end if;
  return to_jsonb(c);
end $$;

create or replace function public.admin_set_catalog_active(p_id bigint, p_active boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.catalog_items;
begin
  perform public.require_role(array['superadmin']);
  update public.catalog_items set active = coalesce(p_active, active), updated_at = now() where id = p_id returning * into c;
  if c.id is null then raise exception 'Offering not found.' using errcode = 'P0002'; end if;
  return to_jsonb(c);
end $$;

-- Deleting an offering keeps every enquiry about it: enquiries store the offering's name, not a link to it
create or replace function public.admin_delete_catalog_item(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.catalog_items; n int;
begin
  perform public.require_role(array['superadmin']);
  delete from public.catalog_items where id = p_id returning * into c;
  if c.id is null then raise exception 'Offering not found.' using errcode = 'P0002'; end if;
  select count(*) into n from public.enquiries where pillar = c.pillar and item = c.title;
  return jsonb_build_object('deleted', c.title, 'enquiriesKept', n);
end $$;

create or replace function public.admin_save_pillar_access(p_pillar text, p_audiences jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; r public.pillar_access;
begin
  me := public.require_role(array['superadmin']);
  insert into public.pillar_access (pillar, audiences, updated_at, updated_by_name) values (p_pillar, public.clean_audiences(p_audiences), now(), me.full_name)
  on conflict (pillar) do update set audiences = excluded.audiences, updated_at = now(), updated_by_name = excluded.updated_by_name
  returning * into r;
  return to_jsonb(r);
end $$;

-- p keys: id (to edit), name, shortName, kind, active
create or replace function public.admin_save_bank(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare b public.banks; v_name text := trim(coalesce(p ->> 'name', '')); v_short text := trim(coalesce(p ->> 'shortName', ''));
begin
  perform public.require_role(array['superadmin']);
  if coalesce(p ->> 'kind', 'bank') not in ('bank', 'public_bank', 'private_bank', 'cooperative_bank', 'small_finance_bank', 'development_bank', 'nbfc', 'insurer') then
    raise exception 'Pick what kind of institution it is.' using errcode = '22023';
  end if;
  if nullif(p ->> 'id', '') is null then
    if char_length(v_name) < 3 then raise exception 'Enter the full name.' using errcode = '22023'; end if;
    if char_length(v_short) < 2 then raise exception 'Enter a short name, for example SBI.' using errcode = '22023'; end if;
    insert into public.banks (name, short_name, kind, active) values (left(v_name, 120), left(v_short, 40), coalesce(p ->> 'kind', 'bank'), coalesce((p ->> 'active')::boolean, true))
    returning * into b;
  else
    update public.banks set name = coalesce(nullif(left(v_name, 120), ''), name), short_name = coalesce(nullif(left(v_short, 40), ''), short_name),
      kind = coalesce(p ->> 'kind', kind), active = coalesce((p ->> 'active')::boolean, active)
    where id = (p ->> 'id')::uuid returning * into b;
    if b.id is null then raise exception 'Not found.' using errcode = 'P0002'; end if;
  end if;
  return to_jsonb(b);
exception when unique_violation then
  raise exception 'There is already one with that name.' using errcode = '23505';
end $$;

-- Offers now carry a category, and the Superadmin picks which types of business see each one.
drop function if exists public.partner_save_offer(uuid, text, text, text, text, boolean);
create or replace function public.partner_save_offer(p_id uuid, p_title text, p_rate text, p_cap text default '', p_description text default '',
  p_active boolean default true, p_category text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; o public.loan_offers;
begin
  me := public.require_role(array['partner']);
  if char_length(coalesce(trim(p_title), '')) < 3 then raise exception 'Enter the product name.' using errcode = '22023'; end if;
  if coalesce(trim(p_rate), '') = '' then raise exception 'Enter the rate or premium.' using errcode = '22023'; end if;
  if p_id is null then
    insert into public.loan_offers (bank_id, title, rate, cap, description, active, created_by, category)
    values (me.bank_id, left(trim(p_title), 140), left(trim(p_rate), 40), left(coalesce(trim(p_cap), ''), 80), left(coalesce(trim(p_description), ''), 400),
            coalesce(p_active, true), me.id, coalesce(p_category, 'business_loan'))
    returning * into o;
  else
    update public.loan_offers set title = left(trim(p_title), 140), rate = left(trim(p_rate), 40), cap = left(coalesce(trim(p_cap), ''), 80),
      description = left(coalesce(trim(p_description), ''), 400), active = coalesce(p_active, active), category = coalesce(p_category, category)
    where id = p_id and bank_id = me.bank_id returning * into o;
    if o.id is null then raise exception 'Offer not found.' using errcode = 'P0002'; end if;
  end if;
  return to_jsonb(o);
end $$;

drop function if exists public.admin_save_offer(uuid, uuid, text, text, text, text, boolean);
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

-- ───────────────────────────── To-do and sticky notes ─────────────────────────────

create or replace function public.todo_list() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'body', t.body, 'kind', t.kind, 'color', t.color, 'dueOn', t.due_on, 'done', t.done,
                                                       'pinned', t.pinned, 'updatedAt', t.updated_at)
                                    order by t.done, t.pinned desc, t.due_on nulls last, t.updated_at desc)
                   from (select * from public.todo_notes where owner_id = me.id order by done, updated_at desc limit 500) t), '[]'::jsonb);
end $$;

-- p keys: id (to edit), body, kind, color, dueOn, done, pinned
create or replace function public.todo_save(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); t public.todo_notes; v_body text := left(trim(coalesce(p ->> 'body', '')), 1000);
begin
  if nullif(p ->> 'id', '') is null then
    if v_body = '' then raise exception 'Write something first.' using errcode = '22023'; end if;
    if (select count(*) from public.todo_notes where owner_id = me.id) >= 2000 then raise exception 'You have 2,000 notes. Delete some old ones first.' using errcode = '54000'; end if;
    insert into public.todo_notes (owner_id, body, kind, color, due_on, pinned)
    values (me.id, v_body, coalesce(nullif(p ->> 'kind', ''), 'todo'), coalesce(nullif(p ->> 'color', ''), 'yellow'), nullif(p ->> 'dueOn', '')::date,
            coalesce((p ->> 'pinned')::boolean, false))
    returning * into t;
  else
    update public.todo_notes set body = coalesce(nullif(v_body, ''), body), kind = coalesce(nullif(p ->> 'kind', ''), kind), color = coalesce(nullif(p ->> 'color', ''), color),
      due_on = case when p ? 'dueOn' then nullif(p ->> 'dueOn', '')::date else due_on end, done = coalesce((p ->> 'done')::boolean, done),
      pinned = coalesce((p ->> 'pinned')::boolean, pinned), updated_at = now()
    where id = (p ->> 'id')::uuid and owner_id = me.id returning * into t;
    if t.id is null then raise exception 'Note not found.' using errcode = 'P0002'; end if;
  end if;
  return to_jsonb(t);
end $$;

create or replace function public.todo_delete(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  delete from public.todo_notes where id = p_id and owner_id = me.id;
end $$;

-- ───────────────────────────── Grants ─────────────────────────────

do $$
declare f text;
begin
  foreach f in array array[
    'my_access()', 'admin_save_catalog_item(jsonb)', 'admin_set_catalog_active(bigint,boolean)', 'admin_delete_catalog_item(bigint)', 'admin_save_pillar_access(text,jsonb)',
    'admin_save_bank(jsonb)', 'partner_save_offer(uuid,text,text,text,text,boolean,text)', 'admin_save_offer(uuid,uuid,text,text,text,text,boolean,text,jsonb)',
    'todo_list()', 'todo_save(jsonb)', 'todo_delete(uuid)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  -- Used by read rules, which every caller runs. For a visitor who is not signed in they return nothing.
  foreach f in array array['my_audience()', 'my_pillars()'] loop
    execute format('grant execute on function public.%s to anon, authenticated', f);
  end loop;
  foreach f in array array['check_enquiry_access()', 'check_loan_access()', 'clean_audiences(jsonb)', 'clean_details(jsonb)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;

-- ───────────────────────────── Starting offerings (Vikram Sir's list, Dec 24) ─────────────────────────────
-- New offerings are added once. Existing ones get their audience only if the Superadmin never edited them
-- (updated_at is empty), so running this file again never undoes a change made on the Offerings screen.

insert into public.catalog_items (pillar, key, item_group, tag, icon, title, body, sort, audiences, details) values
  ('run', 'company-website', 'platform', 'WEBSITE', 'language', 'Company Website',
   'A portfolio website for your business, built by AI agents from your business details and kept up to date as you grow.', 21, array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer'],
   '{"intro": "Your company website is often the first thing a buyer checks. Jaipur Technology builds it for you from the company profile you already filled in: what you make, your machines, your clients and your team. AI agents write the first draft of every page, our team checks it, and it stays up to date as your profile changes.", "steps": ["Confirm the details from your company profile and add photos of your work", "We draft the pages: home, products or services, projects, about and contact", "You review the site and ask for changes in one place", "We put it live on your own domain and keep it updated"], "benefits": ["A professional site without hiring a web agency", "Enquiries from the site reach you on the portal", "Pages that search engines and AI assistants can read", "Updates whenever your products or projects change"]}'::jsonb),
  ('run', 'ecommerce-website', 'platform', 'WEBSITE', 'shopping_cart', 'Ecommerce Website',
   'Your own online store with a product catalog, cart, GST invoices and online payments, connected to your inventory.', 22, array['freelancer', 'system_house', 'company', 'vendor', 'dealer'],
   '{"intro": "Sell your products and services online from your own store. The catalog comes from your inventory, prices and stock stay in step, and every order raises a GST invoice.", "steps": ["Pick the products and services to sell, with prices", "We set up the store, payments and delivery rules", "Orders arrive in your account with the invoice ready", "Stock updates in your inventory as orders ship"], "benefits": ["Sell to buyers outside your usual network", "No double entry between store and inventory", "GST-ready invoices on every order", "A store that grows with your catalog"]}'::jsonb),
  ('run', 'gps-camera-attendance', 'people', 'PEOPLE', 'location_on', 'GPS & Camera Attendance',
   'Staff mark attendance from their phone with a location check and a photo, so site and field teams are counted correctly.', 23, array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer'],
   '{"intro": "Field engineers, site teams and drivers rarely pass a biometric machine. With GPS and camera attendance they mark in and out from their phone; the app checks they are at the right site and takes a photo, so you know who worked where.", "steps": ["Add your sites and the people who work at each", "Staff mark in and out from their phone at the site", "The location and photo are checked and saved", "Attendance flows into your employee records and payroll"], "benefits": ["No proxy attendance from home", "Correct records for site and field teams", "Less paperwork at month end", "Works alongside your office biometric machine"]}'::jsonb),
  ('run', 'employee-management', 'people', 'PEOPLE', 'manage_accounts', 'Employee Management',
   'Employee records, roles, attendance, leave and documents in one place.', 24, array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer'],
   '{"intro": "Keep every employee''s details, role, attendance and leave in one place. The basic version is free in your Business Tools; Jaipur Technology can set up the full version with payroll and documents.", "steps": ["Add your employees and their roles", "Mark daily attendance or connect GPS attendance", "Approve leave requests in one tap", "See who is present, on leave or due a review"], "benefits": ["One record for every employee", "Leave and attendance without registers", "Ready for payroll at month end", "Free to start in your Business Tools"]}'::jsonb),
  ('run', 'todo-notes', 'people', 'EXECUTION', 'sticky_note_2', 'To-Do & Sticky Notes',
   'Personal to-do lists and notes for your day, private to your login.', 25, array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer'],
   '{"intro": "A simple place for the things you must not forget: calls to make, payments to follow up and ideas for the business. Your notes are private to your login.", "steps": ["Open Business Tools and pick To-Do & Notes", "Write a to-do with a due date, or a note", "Pin what matters and tick off what is done"], "benefits": ["Nothing slips through the day", "Due dates show what is late", "Private to you"]}'::jsonb),
  ('run', 'scrap-management', 'finance', 'PROCUREMENT', 'recycling', 'Scrap Management',
   'Sell scrap through open bidding or directly to trusted buyers in the group, with weights and payments on record.', 26, array['client'],
   '{"intro": "Metal, plastic and electronic scrap is money waiting to be collected. Jaipur Technology lists your scrap for open bidding or offers it to trusted buyers in the group, and keeps the weights and payments on record.", "steps": ["Tell us the kind and quantity of scrap and where it is", "Choose open bidding or a direct sale", "Buyers in the group bid or make offers", "Pick-up, weighing and payment are recorded in your account"], "benefits": ["Better prices through competing buyers", "Trusted buyers only", "Clean records for your accounts", "No chasing payments"]}'::jsonb),
  ('run', 'deadstock-clearance', 'finance', 'PROCUREMENT', 'inventory', 'Deadstock Clearance',
   'Turn unsold stock into cash: Jaipur Technology finds buyers for it across the group.', 27, array['system_house', 'company', 'vendor', 'dealer'],
   '{"intro": "Unsold stock ties up cash and space. Tell Jaipur Technology what you have, and we offer it to businesses across the group that can use it.", "steps": ["List the items, quantities and your lowest price", "Jaipur Technology offers them across the group", "Accept the offers that suit you", "We handle the papers and the hand-over"], "benefits": ["Cash back from stock that was not moving", "Buyers you would not reach alone", "One partner for papers and payment"]}'::jsonb),
  ('run', 'hire-service-resources', 'people', 'EXECUTION', 'engineering', 'Hire Service Resources',
   'Qualified engineers and technicians at a fair cost, with your feedback recorded after every job.', 28, array['client'],
   '{"intro": "Need an engineer or technician for a job, a week or a project? Jaipur Technology sends qualified people from the group at a fair cost, and your feedback after each job keeps the quality high.", "steps": ["Describe the work, the skills and how long you need them", "We propose qualified people and the cost", "The work is done and checked", "You rate the job, and the feedback is kept"], "benefits": ["Skilled people without hiring full time", "Fair, agreed rates", "Quality checked by Jaipur Technology", "Feedback that improves every next job"]}'::jsonb),
  ('visibility', 'exhibition-support', 'outreach', 'EXHIBITIONS', 'festival', 'Exhibition Support',
   'Present your products at industry exhibitions: stall presentation, documents and scripts, banners and cards, and how to stand out against international competitors.', 20, array['client'],
   '{"intro": "An industry exhibition is a few days to win months of business. Jaipur Technology helps you plan how your products are presented, prepares the documents, scripts, banners and cards, and shows you how to stand out next to international competitors.", "steps": ["Tell us the exhibition, your stall and the products to show", "We plan the stall story and what each visitor should see", "We prepare presentations, scripts, banners and cards", "After the show, every lead is followed up on the portal"], "benefits": ["A stall that tells a clear story", "Material ready on time", "Your team knows what to say", "Leads that do not go cold"]}'::jsonb),
  ('visibility', 'specific-presentation', 'outreach', 'PRESENTATION', 'co_present', 'Specific Presentation',
   'A presentation made for one buyer, tender or event, with your products, proof and pricing laid out clearly.', 21, array['client'],
   '{"intro": "Big buyers decide on what they see in one meeting. We prepare a presentation for that one buyer, tender or event, with your products, proof of past work and pricing laid out clearly.", "steps": ["Share who it is for and what they need", "We gather your product details and past work", "We build the presentation and a short script", "You present with confidence, and we help with the follow-up"], "benefits": ["A presentation built for the buyer, not a generic deck", "Proof and pricing in one place", "Ready before the meeting"]}'::jsonb),
  ('visibility', 'ai-visibility-search', 'outreach', 'AI SEARCH', 'travel_explore', 'AI Visibility Search',
   'Help AI assistants and search engines find and recommend your business when buyers ask for what you make.', 22, array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer'],
   '{"intro": "More buyers now ask AI assistants and search engines who can supply what they need. We check how your business shows up, then fix your profile, website and listings so you are found and recommended.", "steps": ["We check how AI assistants and search engines describe your business today", "We fix your company profile, website and listings", "We publish clear facts about your products and work", "We check again every month and report what changed"], "benefits": ["Found when buyers ask AI assistants", "Correct facts about your business everywhere", "A monthly view of how you are found"]}'::jsonb),
  ('grow', 'visual-defect-detection', 'ai', 'AI', 'photo_camera', 'Visual Defect Detection',
   'Cameras check products on the line and show exactly what is wrong, such as a wrong colour, a missing part or a crack.', 20, array['client'],
   '{"intro": "Cameras on your line check every product and show exactly what is wrong: a wrong colour, a missing part, a crack or a bad fit. Your team sees the problem with a photo, before it reaches a customer.", "steps": ["We study the product and the defects you want to catch", "We fit cameras and train the model on your samples", "Every product is checked on the line", "Defects are flagged with a photo and counted on a dashboard"], "benefits": ["Fewer defects reaching customers", "Every check recorded with a photo", "Less manual inspection", "Data to fix the cause, not only the part"]}'::jsonb),
  ('grow', 'smart-report-chat', 'ai', 'AI CHAT', 'chat', 'Smart Report Chat',
   'Ask questions about your own data in plain words and get reports and analysis, without waiting on a software vendor.', 21, array['client'],
   '{"intro": "Ask questions about your sales, production or stock in plain words and get the report straight away, without waiting for a software vendor to build it.", "steps": ["We connect your data sources safely", "You ask questions in plain words", "The chat answers with tables and charts", "Save any answer as a report you can open again"], "benefits": ["Answers in minutes, not weeks", "No vendor needed for every new report", "Everyone works from the same numbers"]}'::jsonb),
  ('grow', 'requirement-estimation-chat', 'ai', 'AI CHAT', 'calculate', 'Requirement Estimation Chat',
   'Describe what you need and get a fair estimate of scope and cost before you talk to vendors, so you are not overcharged.', 22, array['client'],
   '{"intro": "Before you talk to a vendor, describe what you need and get a fair estimate of the scope, effort and cost. You go into every quote knowing what a reasonable price looks like.", "steps": ["Describe what you need in your own words", "The chat asks the questions a good engineer would", "You get a scope, an effort estimate and a fair price range", "Send it to Jaipur Technology to get quotes from the group"], "benefits": ["Protection from inflated quotes", "A clear scope to compare vendors on", "Faster quotes from the group"]}'::jsonb),
  ('grow', 'fault-analysis-chat', 'service', 'AI CHAT', 'build', 'Fault Analysis Chat',
   'Describe a machine fault and get the likely causes and the next checks, step by step.', 23, array['client'],
   '{"intro": "When a machine stops, describe what happened and get the likely causes and the next checks, step by step. If it needs a person, ask for a Jaipur Technology engineer from the same place.", "steps": ["Describe the fault, the machine and what you see", "Get the likely causes in order", "Follow the checks one by one", "Ask for an engineer if the fault stays"], "benefits": ["Less downtime", "Your team learns with every fault", "An engineer one tap away"]}'::jsonb),
  ('grow', 'employee-training-chat', 'service', 'AI CHAT', 'school', 'Employee Training Chat',
   'Your staff learn about your machines and processes by asking questions, any time.', 24, array['client'],
   '{"intro": "Your staff learn about your machines, processes and safety rules by asking questions, any time. The answers come from your own manuals and documents.", "steps": ["Share your manuals, SOPs and safety documents", "We set up the training chat on them", "Staff ask questions in their own words", "You see which topics need more training"], "benefits": ["New staff learn faster", "Senior staff answer fewer repeat questions", "Training that matches your own machines"]}'::jsonb),
  ('grow', 'faq-chat', 'ai', 'AI CHAT', 'quiz', 'FAQ Chat',
   'Answers the common questions of your customers and staff instantly, from your own documents.', 25, array['client'],
   '{"intro": "Answer the questions your customers and staff ask every day, instantly and correctly, from your own documents.", "steps": ["Share your product sheets and common questions", "We set up the chat on your website or portal", "It answers day and night", "You see the questions it could not answer and add them"], "benefits": ["Quick answers at any hour", "Fewer repeat calls and emails", "Answers that match your own documents"]}'::jsonb)
on conflict (pillar, key) do nothing;
-- Details for the new offerings when this file ran before they had a full page (never over an edited one)
update public.catalog_items c set details = x.details from (values
  ('run', 'company-website', '{"intro": "Your company website is often the first thing a buyer checks. Jaipur Technology builds it for you from the company profile you already filled in: what you make, your machines, your clients and your team. AI agents write the first draft of every page, our team checks it, and it stays up to date as your profile changes.", "steps": ["Confirm the details from your company profile and add photos of your work", "We draft the pages: home, products or services, projects, about and contact", "You review the site and ask for changes in one place", "We put it live on your own domain and keep it updated"], "benefits": ["A professional site without hiring a web agency", "Enquiries from the site reach you on the portal", "Pages that search engines and AI assistants can read", "Updates whenever your products or projects change"]}'::jsonb),
  ('run', 'ecommerce-website', '{"intro": "Sell your products and services online from your own store. The catalog comes from your inventory, prices and stock stay in step, and every order raises a GST invoice.", "steps": ["Pick the products and services to sell, with prices", "We set up the store, payments and delivery rules", "Orders arrive in your account with the invoice ready", "Stock updates in your inventory as orders ship"], "benefits": ["Sell to buyers outside your usual network", "No double entry between store and inventory", "GST-ready invoices on every order", "A store that grows with your catalog"]}'::jsonb),
  ('run', 'gps-camera-attendance', '{"intro": "Field engineers, site teams and drivers rarely pass a biometric machine. With GPS and camera attendance they mark in and out from their phone; the app checks they are at the right site and takes a photo, so you know who worked where.", "steps": ["Add your sites and the people who work at each", "Staff mark in and out from their phone at the site", "The location and photo are checked and saved", "Attendance flows into your employee records and payroll"], "benefits": ["No proxy attendance from home", "Correct records for site and field teams", "Less paperwork at month end", "Works alongside your office biometric machine"]}'::jsonb),
  ('run', 'employee-management', '{"intro": "Keep every employee''s details, role, attendance and leave in one place. The basic version is free in your Business Tools; Jaipur Technology can set up the full version with payroll and documents.", "steps": ["Add your employees and their roles", "Mark daily attendance or connect GPS attendance", "Approve leave requests in one tap", "See who is present, on leave or due a review"], "benefits": ["One record for every employee", "Leave and attendance without registers", "Ready for payroll at month end", "Free to start in your Business Tools"]}'::jsonb),
  ('run', 'todo-notes', '{"intro": "A simple place for the things you must not forget: calls to make, payments to follow up and ideas for the business. Your notes are private to your login.", "steps": ["Open Business Tools and pick To-Do & Notes", "Write a to-do with a due date, or a note", "Pin what matters and tick off what is done"], "benefits": ["Nothing slips through the day", "Due dates show what is late", "Private to you"]}'::jsonb),
  ('run', 'scrap-management', '{"intro": "Metal, plastic and electronic scrap is money waiting to be collected. Jaipur Technology lists your scrap for open bidding or offers it to trusted buyers in the group, and keeps the weights and payments on record.", "steps": ["Tell us the kind and quantity of scrap and where it is", "Choose open bidding or a direct sale", "Buyers in the group bid or make offers", "Pick-up, weighing and payment are recorded in your account"], "benefits": ["Better prices through competing buyers", "Trusted buyers only", "Clean records for your accounts", "No chasing payments"]}'::jsonb),
  ('run', 'deadstock-clearance', '{"intro": "Unsold stock ties up cash and space. Tell Jaipur Technology what you have, and we offer it to businesses across the group that can use it.", "steps": ["List the items, quantities and your lowest price", "Jaipur Technology offers them across the group", "Accept the offers that suit you", "We handle the papers and the hand-over"], "benefits": ["Cash back from stock that was not moving", "Buyers you would not reach alone", "One partner for papers and payment"]}'::jsonb),
  ('run', 'hire-service-resources', '{"intro": "Need an engineer or technician for a job, a week or a project? Jaipur Technology sends qualified people from the group at a fair cost, and your feedback after each job keeps the quality high.", "steps": ["Describe the work, the skills and how long you need them", "We propose qualified people and the cost", "The work is done and checked", "You rate the job, and the feedback is kept"], "benefits": ["Skilled people without hiring full time", "Fair, agreed rates", "Quality checked by Jaipur Technology", "Feedback that improves every next job"]}'::jsonb),
  ('visibility', 'exhibition-support', '{"intro": "An industry exhibition is a few days to win months of business. Jaipur Technology helps you plan how your products are presented, prepares the documents, scripts, banners and cards, and shows you how to stand out next to international competitors.", "steps": ["Tell us the exhibition, your stall and the products to show", "We plan the stall story and what each visitor should see", "We prepare presentations, scripts, banners and cards", "After the show, every lead is followed up on the portal"], "benefits": ["A stall that tells a clear story", "Material ready on time", "Your team knows what to say", "Leads that do not go cold"]}'::jsonb),
  ('visibility', 'specific-presentation', '{"intro": "Big buyers decide on what they see in one meeting. We prepare a presentation for that one buyer, tender or event, with your products, proof of past work and pricing laid out clearly.", "steps": ["Share who it is for and what they need", "We gather your product details and past work", "We build the presentation and a short script", "You present with confidence, and we help with the follow-up"], "benefits": ["A presentation built for the buyer, not a generic deck", "Proof and pricing in one place", "Ready before the meeting"]}'::jsonb),
  ('visibility', 'ai-visibility-search', '{"intro": "More buyers now ask AI assistants and search engines who can supply what they need. We check how your business shows up, then fix your profile, website and listings so you are found and recommended.", "steps": ["We check how AI assistants and search engines describe your business today", "We fix your company profile, website and listings", "We publish clear facts about your products and work", "We check again every month and report what changed"], "benefits": ["Found when buyers ask AI assistants", "Correct facts about your business everywhere", "A monthly view of how you are found"]}'::jsonb),
  ('grow', 'visual-defect-detection', '{"intro": "Cameras on your line check every product and show exactly what is wrong: a wrong colour, a missing part, a crack or a bad fit. Your team sees the problem with a photo, before it reaches a customer.", "steps": ["We study the product and the defects you want to catch", "We fit cameras and train the model on your samples", "Every product is checked on the line", "Defects are flagged with a photo and counted on a dashboard"], "benefits": ["Fewer defects reaching customers", "Every check recorded with a photo", "Less manual inspection", "Data to fix the cause, not only the part"]}'::jsonb),
  ('grow', 'smart-report-chat', '{"intro": "Ask questions about your sales, production or stock in plain words and get the report straight away, without waiting for a software vendor to build it.", "steps": ["We connect your data sources safely", "You ask questions in plain words", "The chat answers with tables and charts", "Save any answer as a report you can open again"], "benefits": ["Answers in minutes, not weeks", "No vendor needed for every new report", "Everyone works from the same numbers"]}'::jsonb),
  ('grow', 'requirement-estimation-chat', '{"intro": "Before you talk to a vendor, describe what you need and get a fair estimate of the scope, effort and cost. You go into every quote knowing what a reasonable price looks like.", "steps": ["Describe what you need in your own words", "The chat asks the questions a good engineer would", "You get a scope, an effort estimate and a fair price range", "Send it to Jaipur Technology to get quotes from the group"], "benefits": ["Protection from inflated quotes", "A clear scope to compare vendors on", "Faster quotes from the group"]}'::jsonb),
  ('grow', 'fault-analysis-chat', '{"intro": "When a machine stops, describe what happened and get the likely causes and the next checks, step by step. If it needs a person, ask for a Jaipur Technology engineer from the same place.", "steps": ["Describe the fault, the machine and what you see", "Get the likely causes in order", "Follow the checks one by one", "Ask for an engineer if the fault stays"], "benefits": ["Less downtime", "Your team learns with every fault", "An engineer one tap away"]}'::jsonb),
  ('grow', 'employee-training-chat', '{"intro": "Your staff learn about your machines, processes and safety rules by asking questions, any time. The answers come from your own manuals and documents.", "steps": ["Share your manuals, SOPs and safety documents", "We set up the training chat on them", "Staff ask questions in their own words", "You see which topics need more training"], "benefits": ["New staff learn faster", "Senior staff answer fewer repeat questions", "Training that matches your own machines"]}'::jsonb),
  ('grow', 'faq-chat', '{"intro": "Answer the questions your customers and staff ask every day, instantly and correctly, from your own documents.", "steps": ["Share your product sheets and common questions", "We set up the chat on your website or portal", "It answers day and night", "You see the questions it could not answer and add them"], "benefits": ["Quick answers at any hour", "Fewer repeat calls and emails", "Answers that match your own documents"]}'::jsonb)
) as x(pillar, key, details) where c.pillar = x.pillar and c.key = x.key and c.updated_at is null and c.details = '{}'::jsonb;

-- Existing offerings: who sees them (only where the Superadmin has not edited them)
update public.catalog_items set audiences = array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer'],
  body = case when key = 'iot-platforms' then 'IoT services: energy monitoring (EMS) and data loggers, smart devices, and a rule engine that sends alerts.' else body end
where updated_at is null and (pillar, key) in (('grow', 'iot-platforms'), ('run', 'inventory'), ('run', 'billing'), ('run', 'email-platform'), ('run', 'newsletter'));
update public.catalog_items set audiences = array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']
where updated_at is null and pillar = 'finance';
update public.catalog_items set body = 'Supplier scorecards, rate contracts and approved vendor lists, so you always know who to buy from.'
where updated_at is null and pillar = 'run' and key = 'vendor-management';

-- Demo institutions get their kind (real data keeps 'bank' until the Superadmin sets it)
update public.banks set kind = case short_name when 'HDFC' then 'private_bank' when 'ICICI' then 'private_bank' when 'SBI' then 'public_bank'
                                               when 'SIDBI' then 'development_bank' else kind end
where kind = 'bank' and short_name in ('HDFC', 'ICICI', 'SBI', 'SIDBI');
