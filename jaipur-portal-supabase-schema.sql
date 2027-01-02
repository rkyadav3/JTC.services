-- Jaipur Technology portal: Supabase schema (v0.19: the whole inventory, and other platforms sending data into it over HTTP)
-- Paste the whole file into Supabase -> SQL Editor -> New query -> Run.
-- Safe to run again; it updates functions and keeps existing data.
-- Works on a new project, on one with a starter "profiles" table, and on a v0.2 to v0.13 database (whether or not v0.6 to v0.13 was run).
-- The rules it enforces are written out in Rules.md.
-- Part 1: portal tables, security rules, functions and the offerings catalogue.
-- Part 2: marketplace (providers, listings, orders through Jaipur Technology, payout details).
-- Part 3: platform (projects, deliveries, services, support, chat, email, tracking).
-- Part 4: enquiry flow (gathering details, brief, proposal, accept) and the Meeting Room.
-- Part 5: seed_demo_data(), used only by npm run seed.
-- Part 6: seed_platform_demo(), used only by npm run seed.
-- Part 7: B2B ecosystem (business profiles, problems, quotes, deals with MOU and quality checks, engineers, partner catalog, free tools).
-- Part 8: seed_b2b_demo(), used only by the demo seeds.
-- Part 9: offerings by profile type (who sees each section and offering, the Offerings screen, bank and insurer categories, to-do notes).
-- Part 10: five kinds of business (clients, engineers, SIs, companies, vendors) and who sees each listed service, software and hardware.
-- Part 11: price list (MRP) for offerings per kind of business: plans, subscriptions and GST; dealers.
-- Part 12: member profile pages (what they offer, work done), registration type, description and address.
-- Part 13: twelve kinds of member, how each joins, team approval, contact, learner and startup requests.
-- Part 14: typed roles, past work with companies and machines, known companies, team onboarding.
-- Part 15: Buy, Rent or Enquiry per offering, and purchase and rent requests.
-- Part 16: a demo video link per offering, Undo for a free purchase, and suppliers kept from members.
-- Part 17: confirm before buying, a price breakdown and an order summary per order.
-- Part 18: Tallyforge under Run: the member connects their own account and sees its reports.
-- Part 19: a cart: add offerings and confirm them together.
-- Part 20: starter apps, pictures and video for offerings, prices by users and data.
-- Part 21: the whole inventory: suppliers, customers, purchases, bills with GST, payments, reports.
-- Part 22: other platforms send items, stock, sales and purchases into the inventory over HTTP.

-- ════════════ Part 1: portal tables, security rules, functions and the offerings catalogue ════════════

-- Jaipur Technology Portal: Supabase schema
-- Run with the Supabase CLI (`supabase db push`) or paste into the SQL Editor.
--
-- Security model
--   * Every table has Row Level Security on.
--   * Reads are allowed by narrow SELECT policies (or through functions below).
--   * There are NO insert/update/delete policies: every change goes through a
--     SECURITY DEFINER function that checks who is calling and what they may do.
--   * Roles live in public.profiles.role. Type 1 partners: provider (freelancer or
--     organization) and partner (bank or NBFC officer). Type 2: customer. Type 3,
--     Jaipur Technology: staff and superadmin. A new sign-up is always a customer;
--     only a superadmin (or the service role) can change roles. See Rules.md.

-- ───────────────────────────── Tables ─────────────────────────────

-- If a table with one of these names already exists but isn't this portal's
-- (for example left over from another tutorial), stop with a clear message
-- instead of failing halfway. An existing "profiles" table is upgraded below.
do $$
declare
  t record;
  missing text;
begin
  for t in select * from (values
    ('banks', array['id', 'name', 'short_name', 'active']),
    ('loan_offers', array['id', 'bank_id', 'title', 'rate', 'cap', 'active']),
    ('catalog_items', array['id', 'pillar', 'key', 'item_group', 'title']),
    ('enquiries', array['id', 'ref', 'user_id', 'pillar', 'item', 'status', 'history']),
    ('loan_requests', array['id', 'ref', 'user_id', 'bank_id', 'offer_title', 'status', 'history']),
    ('portal_content', array['key', 'pillars']),
    ('ref_counters', array['prefix', 'last_value'])
  ) as x(name, cols) loop
    if to_regclass('public.' || t.name) is not null then
      select string_agg(c, ', ') into missing from unnest(t.cols) c
      where not exists (select 1 from information_schema.columns
                        where table_schema = 'public' and table_name = t.name and column_name = c);
      if missing is not null then
        raise exception 'A table named public.% already exists and is not the portal''s (missing: %). Rename or drop it, then run this file again.', t.name, missing;
      end if;
    end if;
  end loop;
end $$;

create table if not exists public.banks (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(name) between 3 and 120),
  short_name text not null check (char_length(short_name) between 2 and 40),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null,
  full_name text not null default '' check (char_length(full_name) <= 120),
  role text not null default 'customer' check (role in ('customer', 'provider', 'partner', 'staff', 'superadmin')),
  company text not null default '' check (char_length(company) <= 160),
  job_title text not null default '' check (char_length(job_title) <= 120),
  phone text not null default '' check (char_length(phone) <= 40),
  pillar_interest text not null default 'run' check (pillar_interest in ('grow', 'run', 'visibility', 'finance')),
  default_landing text not null default 'overview' check (default_landing in ('overview', 'grow', 'run', 'visibility', 'finance')),
  bank_id uuid references public.banks (id),
  preferences jsonb not null default '{"plcAlerts": true, "autoSave": true, "financeUpdates": true, "weeklyDigest": false}'::jsonb,
  active boolean not null default true,
  last_seen_at timestamptz,
  created_at timestamptz not null default now(),
  constraint partner_needs_bank check (role <> 'partner' or bank_id is not null)
);

-- Upgrade an existing profiles table (for example the one from Supabase's
-- "User Management Starter") by adding the portal's columns. Other columns
-- it already has, like username or avatar_url, are kept.
alter table public.profiles
  add column if not exists email text,
  add column if not exists full_name text,
  add column if not exists role text,
  add column if not exists company text,
  add column if not exists job_title text,
  add column if not exists phone text,
  add column if not exists pillar_interest text,
  add column if not exists default_landing text,
  add column if not exists bank_id uuid,
  add column if not exists preferences jsonb,
  add column if not exists active boolean,
  add column if not exists last_seen_at timestamptz,
  add column if not exists created_at timestamptz;

update public.profiles p set email = coalesce(u.email, '') from auth.users u where u.id = p.id and p.email is null;
update public.profiles set
  email = coalesce(email, ''),
  full_name = left(coalesce(full_name, ''), 120),
  role = coalesce(role, 'customer'),
  company = coalesce(company, ''),
  job_title = coalesce(job_title, ''),
  phone = coalesce(phone, ''),
  pillar_interest = coalesce(pillar_interest, 'run'),
  default_landing = coalesce(default_landing, 'overview'),
  preferences = coalesce(preferences, '{"plcAlerts": true, "autoSave": true, "financeUpdates": true, "weeklyDigest": false}'::jsonb),
  active = coalesce(active, true),
  created_at = coalesce(created_at, now())
where email is null or full_name is null or role is null or company is null or job_title is null or phone is null
   or pillar_interest is null or default_landing is null or preferences is null or active is null or created_at is null
   or char_length(full_name) > 120;

alter table public.profiles
  alter column email set not null,
  alter column full_name set default '', alter column full_name set not null,
  alter column role set default 'customer', alter column role set not null,
  alter column company set default '', alter column company set not null,
  alter column job_title set default '', alter column job_title set not null,
  alter column phone set default '', alter column phone set not null,
  alter column pillar_interest set default 'run', alter column pillar_interest set not null,
  alter column default_landing set default 'overview', alter column default_landing set not null,
  alter column preferences set default '{"plcAlerts": true, "autoSave": true, "financeUpdates": true, "weeklyDigest": false}'::jsonb,
  alter column preferences set not null,
  alter column active set default true, alter column active set not null,
  alter column created_at set default now(), alter column created_at set not null;

do $$
declare c record;
begin
  -- Checks and the bank link, added only if missing (names match a fresh install).
  -- The role list grew in v0.4 (provider, staff), so this check is always replaced.
  alter table public.profiles drop constraint if exists profiles_role_check;
  alter table public.profiles add constraint profiles_role_check check (role in ('customer', 'provider', 'partner', 'staff', 'superadmin'));
  if not exists (select 1 from pg_constraint where conrelid = 'public.profiles'::regclass and conname = 'profiles_pillar_interest_check') then
    alter table public.profiles add constraint profiles_pillar_interest_check check (pillar_interest in ('grow', 'run', 'visibility', 'finance'));
  end if;
  if not exists (select 1 from pg_constraint where conrelid = 'public.profiles'::regclass and conname = 'profiles_default_landing_check') then
    alter table public.profiles add constraint profiles_default_landing_check check (default_landing in ('overview', 'grow', 'run', 'visibility', 'finance'));
  end if;
  if not exists (select 1 from pg_constraint where conrelid = 'public.profiles'::regclass and conname = 'partner_needs_bank') then
    alter table public.profiles add constraint partner_needs_bank check (role <> 'partner' or bank_id is not null);
  end if;
  if not exists (select 1 from pg_constraint where conrelid = 'public.profiles'::regclass and contype = 'f'
                 and confrelid = 'public.banks'::regclass) then
    alter table public.profiles add constraint profiles_bank_id_fkey foreign key (bank_id) references public.banks (id);
  end if;
  -- A profile must disappear with its login, or deleting a user fails.
  for c in select conname from pg_constraint
           where conrelid = 'public.profiles'::regclass and contype = 'f'
             and confrelid = 'auth.users'::regclass and confdeltype <> 'c' loop
    execute format('alter table public.profiles drop constraint %I', c.conname);
    alter table public.profiles add constraint profiles_id_fkey foreign key (id) references auth.users (id) on delete cascade;
  end loop;
end $$;

create index if not exists profiles_role_idx on public.profiles (role);

create table if not exists public.loan_offers (
  id uuid primary key default gen_random_uuid(),
  bank_id uuid not null references public.banks (id),
  title text not null check (char_length(title) between 3 and 140),
  rate text not null check (char_length(rate) between 1 and 40),
  cap text not null default '' check (char_length(cap) <= 80),
  description text not null default '' check (char_length(description) <= 400),
  active boolean not null default true,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists loan_offers_bank_idx on public.loan_offers (bank_id);

-- Offerings shown on the four "Core Offerings" pages
create table if not exists public.catalog_items (
  id bigint generated always as identity primary key,
  pillar text not null check (pillar in ('grow', 'run', 'visibility', 'finance')),
  key text not null,
  item_group text not null,
  tag text not null default '',
  icon text not null default 'apps',
  title text not null,
  body text not null default '',
  sort int not null default 0,
  active boolean not null default true,
  unique (pillar, key),
  unique (pillar, title)
);

-- Enquiries about any Grow, Run, Visibility or Finance offering
create table if not exists public.enquiries (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  user_id uuid not null references public.profiles (id) on delete cascade,
  pillar text not null check (pillar in ('grow', 'run', 'visibility', 'finance')),
  item text not null,
  item_group text not null default '',
  company text not null default '' check (char_length(company) <= 160),
  contact_email text not null default '' check (char_length(contact_email) <= 200),
  notes text not null default '' check (char_length(notes) <= 2000),
  amount_text text not null default '' check (char_length(amount_text) <= 40),
  status text not null default 'submitted' check (status in ('submitted', 'in_review', 'quote_sent', 'closed', 'withdrawn')),
  assigned_to text not null default '' check (char_length(assigned_to) <= 120),
  admin_note text not null default '' check (char_length(admin_note) <= 2000),
  history jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists enquiries_user_idx on public.enquiries (user_id);
create index if not exists enquiries_pillar_idx on public.enquiries (pillar);

-- Bank loan enquiries: customer → superadmin → partner bank
create table if not exists public.loan_requests (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  user_id uuid not null references public.profiles (id) on delete cascade,
  offer_id uuid references public.loan_offers (id) on delete set null,
  bank_id uuid not null references public.banks (id),
  offer_title text not null,
  amount_text text not null check (char_length(amount_text) between 1 and 40),
  amount_rupees bigint,
  company text not null check (char_length(company) between 2 and 160),
  purpose text not null default '' check (char_length(purpose) <= 1000),
  status text not null default 'submitted' check (status in ('submitted', 'routed', 'term_sheet_issued', 'approved', 'declined', 'withdrawn')),
  routed_at timestamptz,
  decided_at timestamptz,
  bank_note text not null default '' check (char_length(bank_note) <= 2000),
  admin_note text not null default '' check (char_length(admin_note) <= 2000),
  history jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists loan_requests_user_idx on public.loan_requests (user_id);
create index if not exists loan_requests_bank_idx on public.loan_requests (bank_id, status);

-- Landing page layout edited in Superadmin Mode (one row, key = 'pillars')
create table if not exists public.portal_content (
  key text primary key,
  pillars jsonb not null,
  updated_by_name text not null default '',
  updated_at timestamptz not null default now()
);

-- Reference numbers like GRW-101, RUN-201, VIS-301, FIN-401
create table if not exists public.ref_counters (
  prefix text primary key,
  last_value int not null
);
insert into public.ref_counters (prefix, last_value) values
  ('GRW', 100), ('RUN', 200), ('VIS', 300), ('FCO', 500), ('FIN', 400)
on conflict (prefix) do nothing;

-- ───────────────────────────── Helpers ─────────────────────────────

-- Role of the signed-in user, or null when signed out or deactivated
create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid() and active
$$;

create or replace function public.is_superadmin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() = 'superadmin', false)
$$;

-- Jaipur Technology team: staff and superadmin
create or replace function public.is_team() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.my_role() in ('staff', 'superadmin'), false)
$$;

create or replace function public.my_bank() returns uuid
language sql stable security definer set search_path = public as $$
  select bank_id from public.profiles where id = auth.uid() and active and role = 'partner'
$$;

create or replace function public.require_role(p_roles text[]) returns public.profiles
language plpgsql stable security definer set search_path = public as $$
declare p public.profiles;
begin
  select * into p from public.profiles where id = auth.uid();
  if p.id is null then
    raise exception 'Please log in first.' using errcode = '28000';
  end if;
  if not p.active then
    raise exception 'This account is deactivated. Contact the Jaipur Technology Superadmin.' using errcode = '42501';
  end if;
  if not (p.role = any (p_roles)) then
    raise exception 'Your account cannot do this.' using errcode = '42501';
  end if;
  return p;
end $$;

create or replace function public.next_ref(p_prefix text) returns text
language plpgsql security definer set search_path = public as $$
declare v int;
begin
  update public.ref_counters set last_value = last_value + 1 where prefix = p_prefix returning last_value into v;
  if v is null then
    insert into public.ref_counters (prefix, last_value) values (p_prefix, 101) returning last_value into v;
  end if;
  return p_prefix || '-' || v;
end $$;

create or replace function public.history_entry(p_name text, p_role text, p_status text, p_note text) returns jsonb
language sql stable as $$
  select jsonb_build_object('at', now(), 'byName', coalesce(p_name, ''), 'byRole', coalesce(p_role, ''), 'status', p_status, 'note', coalesce(p_note, ''))
$$;

-- "₹1.5 Cr", "85 Lakh", "50L", "2,50,00,000" → rupees (null when it can't tell)
create or replace function public.parse_rupees(p_text text) returns bigint
language plpgsql immutable as $$
declare s text; m text[]; n numeric;
begin
  s := lower(regexp_replace(coalesce(p_text, ''), '[₹,\s]|rs\.?|inr', '', 'g'));
  m := regexp_match(s, '^(\d+(?:\.\d+)?)(cr|crore|crores|l|lac|lakh|lakhs|k|thousand)?$');
  if m is null then return null; end if;
  n := m[1]::numeric;
  if m[2] like 'c%' then return round(n * 10000000); end if;
  if m[2] like 'l%' then return round(n * 100000); end if;
  if m[2] in ('k', 'thousand') then return round(n * 1000); end if;
  return round(n);
end $$;

-- New auth user → profile. Sign-ups are always customers.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_pillar text := new.raw_user_meta_data ->> 'pillar_interest';
begin
  insert into public.profiles (id, email, full_name, company, pillar_interest)
  values (
    new.id,
    coalesce(new.email, ''),
    left(coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), split_part(coalesce(new.email, ''), '@', 1)), 120),
    left(coalesce(trim(new.raw_user_meta_data ->> 'company'), ''), 160),
    case when v_pillar in ('grow', 'run', 'visibility', 'finance') then v_pillar else 'run' end
  )
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Logins made before this file ran (or while the hook was missing) get a
-- customer profile now, so they can sign in.
insert into public.profiles (id, email, full_name)
select u.id, coalesce(u.email, ''), left(coalesce(u.raw_user_meta_data ->> 'full_name', ''), 120)
from auth.users u
where not exists (select 1 from public.profiles p where p.id = u.id);

-- Keep profiles.email in step when a user confirms a new email address
create or replace function public.handle_user_email_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.email is distinct from old.email then
    update public.profiles set email = coalesce(new.email, '') where id = new.id;
  end if;
  return new;
end $$;

drop trigger if exists on_auth_user_email_changed on auth.users;
create trigger on_auth_user_email_changed after update of email on auth.users
  for each row execute function public.handle_user_email_change();

-- ───────────────────────────── Row Level Security ─────────────────────────────

-- Remove every existing access rule on the portal's tables first. Older rules
-- (like the starter's "users can update own profile") would let people edit
-- their own role, so only the rules below may exist.
do $$
declare r record;
begin
  for r in select policyname, tablename from pg_policies
           where schemaname = 'public'
             and tablename in ('banks', 'profiles', 'loan_offers', 'catalog_items', 'enquiries', 'loan_requests', 'portal_content', 'ref_counters') loop
    execute format('drop policy %I on public.%I', r.policyname, r.tablename);
  end loop;
end $$;

alter table public.banks enable row level security;
alter table public.profiles enable row level security;
alter table public.loan_offers enable row level security;
alter table public.catalog_items enable row level security;
alter table public.enquiries enable row level security;
alter table public.loan_requests enable row level security;
alter table public.portal_content enable row level security;
alter table public.ref_counters enable row level security;

drop policy if exists "banks are public" on public.banks;
create policy "banks are public" on public.banks for select using (active or public.is_team());

drop policy if exists "own profile or superadmin" on public.profiles;
create policy "own profile or team" on public.profiles for select using (id = auth.uid() or public.is_team());

drop policy if exists "offers visible" on public.loan_offers;
create policy "offers visible" on public.loan_offers for select using (
  (active and exists (select 1 from public.banks b where b.id = bank_id and b.active))
  or bank_id = public.my_bank()
  or public.is_team()
);

drop policy if exists "catalog is public" on public.catalog_items;
create policy "catalog is public" on public.catalog_items for select using (active or public.is_team());

drop policy if exists "content is public" on public.portal_content;
create policy "content is public" on public.portal_content for select using (true);

-- Requests are read through my_requests(), partner_overview() and admin_requests(),
-- so customers never see internal admin notes. Superadmin may also select directly.
drop policy if exists "superadmin reads enquiries" on public.enquiries;
create policy "team reads enquiries" on public.enquiries for select using (public.is_team());
drop policy if exists "superadmin reads loans" on public.loan_requests;
create policy "team reads loans" on public.loan_requests for select using (public.is_team());
-- ref_counters: no policies, so only functions can touch it.

-- ───────────────────────────── JSON shapes used by the app ─────────────────────────────

create or replace function public.user_json(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', p.id, 'name', p.full_name, 'email', p.email, 'company', p.company, 'lastSeenAt', p.last_seen_at)
  from public.profiles p where p.id = p_id
$$;

create or replace function public.enquiry_json(e public.enquiries, p_admin boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', e.id, 'type', 'enquiry', 'ref', e.ref, 'pillar', e.pillar, 'item', e.item, 'itemGroup', e.item_group,
    'company', e.company, 'contactEmail', e.contact_email, 'notes', e.notes, 'amountText', e.amount_text,
    'status', e.status, 'assignedTo', e.assigned_to, 'history', e.history,
    'createdAt', e.created_at, 'updatedAt', e.updated_at
  ) || case when p_admin then jsonb_build_object('adminNote', e.admin_note, 'user', public.user_json(e.user_id)) else '{}'::jsonb end
$$;

create or replace function public.loan_json(l public.loan_requests, p_view text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', l.id, 'type', 'loan', 'ref', l.ref, 'pillar', 'finance', 'offerTitle', l.offer_title, 'offerId', l.offer_id,
    'bank', (select jsonb_build_object('id', b.id, 'name', b.name, 'shortName', b.short_name) from public.banks b where b.id = l.bank_id),
    'amountText', l.amount_text, 'amountRupees', l.amount_rupees, 'company', l.company, 'purpose', l.purpose,
    'status', l.status, 'routedAt', l.routed_at, 'decidedAt', l.decided_at, 'bankNote', l.bank_note,
    'history', l.history, 'createdAt', l.created_at, 'updatedAt', l.updated_at
  )
  || case p_view
       when 'admin' then jsonb_build_object('adminNote', l.admin_note, 'user', public.user_json(l.user_id))
       when 'partner' then jsonb_build_object('applicant', (select jsonb_build_object('name', p.full_name, 'company', p.company) from public.profiles p where p.id = l.user_id))
       else '{}'::jsonb end
$$;

-- ───────────────────────────── Everyone signed in ─────────────────────────────

create or replace function public.touch_last_seen() returns void
language sql security definer set search_path = public as $$
  update public.profiles set last_seen_at = now()
  where id = auth.uid() and (last_seen_at is null or last_seen_at < now() - interval '1 minute')
$$;

create or replace function public.update_my_profile(p jsonb) returns public.profiles
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v_prefs jsonb;
begin
  me := public.require_role(array['customer', 'partner', 'superadmin']);
  if p ? 'phone' and (p ->> 'phone') !~ '^[+0-9 ()-]*$' then
    raise exception 'Phone can hold digits, spaces, +, - and brackets.' using errcode = '22023';
  end if;
  if p ? 'name' and char_length(trim(p ->> 'name')) < 2 then
    raise exception 'Enter your full name.' using errcode = '22023';
  end if;
  select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) into v_prefs
    from jsonb_each(coalesce(p -> 'preferences', '{}'::jsonb)) as t(k, v)
    where k in ('plcAlerts', 'autoSave', 'financeUpdates', 'weeklyDigest') and jsonb_typeof(v) = 'boolean';
  update public.profiles set
    full_name = coalesce(left(trim(p ->> 'name'), 120), full_name),
    job_title = coalesce(left(trim(p ->> 'jobTitle'), 120), job_title),
    phone = coalesce(left(trim(p ->> 'phone'), 40), phone),
    company = case when role = 'partner' then company else coalesce(left(trim(p ->> 'company'), 160), company) end,
    default_landing = case when p ->> 'defaultLanding' in ('overview', 'grow', 'run', 'visibility', 'finance') then p ->> 'defaultLanding' else default_landing end,
    preferences = preferences || v_prefs
  where id = me.id
  returning * into me;
  return me;
end $$;

create or replace function public.deactivate_me() returns void
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'partner', 'superadmin']);
  if me.role = 'superadmin' and not exists (
    select 1 from public.profiles where role = 'superadmin' and active and id <> me.id
  ) then
    raise exception 'You are the only active Superadmin. Make another Superadmin first.' using errcode = '22023';
  end if;
  update public.profiles set active = false where id = me.id;
end $$;

-- ───────────────────────────── Customers ─────────────────────────────

create or replace function public.submit_enquiry(
  p_pillar text, p_item text, p_company text default '', p_contact_email text default '', p_notes text default '', p_amount_text text default ''
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items; e public.enquiries; v_prefix text;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into c from public.catalog_items where pillar = p_pillar and title = p_item and active;
  if c.id is null then raise exception 'That offering is not in the catalog.' using errcode = '22023'; end if;
  if p_pillar = 'run' and coalesce(trim(p_notes), '') = '' then
    raise exception 'Add the quantity or plant requirement.' using errcode = '22023';
  end if;
  if coalesce(nullif(trim(p_company), ''), me.company) = '' then
    raise exception 'Enter your company name.' using errcode = '22023';
  end if;
  if coalesce(trim(p_contact_email), '') <> '' and p_contact_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Enter a valid work email.' using errcode = '22023';
  end if;
  v_prefix := case p_pillar when 'grow' then 'GRW' when 'run' then 'RUN' when 'visibility' then 'VIS' else 'FCO' end;
  insert into public.enquiries (ref, user_id, pillar, item, item_group, company, contact_email, notes, amount_text, history)
  values (
    public.next_ref(v_prefix), me.id, p_pillar, c.title, c.item_group,
    left(coalesce(nullif(trim(p_company), ''), me.company), 160),
    left(coalesce(nullif(lower(trim(p_contact_email)), ''), me.email), 200),
    left(coalesce(trim(p_notes), ''), 2000),
    left(coalesce(trim(p_amount_text), ''), 40),
    jsonb_build_array(public.history_entry(me.full_name, 'customer', 'submitted', 'Sent to Superadmin'))
  ) returning * into e;
  return public.enquiry_json(e, false);
end $$;

create or replace function public.submit_loan_request(p_offer_id uuid, p_amount_text text, p_company text, p_purpose text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; o public.loan_offers; b public.banks; l public.loan_requests; v_amount bigint;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into o from public.loan_offers where id = p_offer_id and active;
  select * into b from public.banks where id = o.bank_id and active;
  if o.id is null or b.id is null then raise exception 'That bank offer is no longer available.' using errcode = '22023'; end if;
  if coalesce(trim(p_amount_text), '') = '' then raise exception 'Enter the loan amount you need.' using errcode = '22023'; end if;
  if char_length(coalesce(trim(p_company), '')) < 2 then raise exception 'Enter your company name.' using errcode = '22023'; end if;
  v_amount := public.parse_rupees(p_amount_text);
  if v_amount is not null and v_amount <= 0 then raise exception 'Enter an amount above zero.' using errcode = '22023'; end if;
  insert into public.loan_requests (ref, user_id, offer_id, bank_id, offer_title, amount_text, amount_rupees, company, purpose, history)
  values (
    public.next_ref('FIN'), me.id, o.id, b.id, o.title, left(trim(p_amount_text), 40), v_amount,
    left(trim(p_company), 160), left(coalesce(trim(p_purpose), ''), 1000),
    jsonb_build_array(public.history_entry(me.full_name, 'customer', 'submitted', 'Sent to Superadmin for ' || b.short_name))
  ) returning * into l;
  return public.loan_json(l, 'customer');
end $$;

create or replace function public.my_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  return coalesce((
    select jsonb_agg(x order by (x ->> 'createdAt') desc) from (
      select public.enquiry_json(e, false) as x from public.enquiries e where e.user_id = me.id
      union all
      select public.loan_json(l, 'customer') from public.loan_requests l where l.user_id = me.id
    ) s
  ), '[]'::jsonb);
end $$;

create or replace function public.withdraw_request(p_type text, p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.enquiries; l public.loan_requests;
begin
  me := public.require_role(array['customer', 'provider']);
  if p_type = 'loan' then
    select * into l from public.loan_requests where id = p_id and user_id = me.id for update;
    if l.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
    if l.status not in ('submitted', 'routed') then
      raise exception 'The bank has already responded, so this request can no longer be withdrawn.' using errcode = '22023';
    end if;
    update public.loan_requests set status = 'withdrawn', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'customer', 'withdrawn', 'Withdrawn by customer')
    where id = l.id returning * into l;
    return public.loan_json(l, 'customer');
  end if;
  select * into e from public.enquiries where id = p_id and user_id = me.id for update;
  if e.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if e.status not in ('submitted', 'in_review') then
    raise exception 'This request can no longer be withdrawn.' using errcode = '22023';
  end if;
  update public.enquiries set status = 'withdrawn', updated_at = now(),
    history = history || public.history_entry(me.full_name, 'customer', 'withdrawn', 'Withdrawn by customer')
  where id = e.id returning * into e;
  return public.enquiry_json(e, false);
end $$;

-- ───────────────────────────── Partner banks ─────────────────────────────

create or replace function public.partner_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['partner']);
  return jsonb_build_object(
    'bank', (select jsonb_build_object('id', b.id, 'name', b.name, 'shortName', b.short_name) from public.banks b where b.id = me.bank_id),
    'offers', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'title', o.title, 'rate', o.rate, 'cap', o.cap, 'description', o.description, 'active', o.active, 'category', o.category) order by o.created_at)
                        from public.loan_offers o where o.bank_id = me.bank_id), '[]'::jsonb),
    -- Banks only see requests Jaipur Technology has routed to them (Rules R2.1)
    'loans', coalesce((select jsonb_agg(public.loan_json(l, 'partner') order by l.routed_at desc nulls last)
                       from public.loan_requests l
                       where l.bank_id = me.bank_id and l.status in ('routed', 'term_sheet_issued', 'approved', 'declined')), '[]'::jsonb)
  );
end $$;

create or replace function public.partner_save_offer(p_id uuid, p_title text, p_rate text, p_cap text default '', p_description text default '', p_active boolean default true)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; o public.loan_offers;
begin
  me := public.require_role(array['partner']);
  if char_length(coalesce(trim(p_title), '')) < 3 then raise exception 'Enter the credit product name.' using errcode = '22023'; end if;
  if coalesce(trim(p_rate), '') = '' then raise exception 'Enter the interest rate.' using errcode = '22023'; end if;
  if p_id is null then
    insert into public.loan_offers (bank_id, title, rate, cap, description, active, created_by)
    values (me.bank_id, left(trim(p_title), 140), left(trim(p_rate), 40), left(coalesce(trim(p_cap), ''), 80), left(coalesce(trim(p_description), ''), 400), coalesce(p_active, true), me.id)
    returning * into o;
  else
    update public.loan_offers set title = left(trim(p_title), 140), rate = left(trim(p_rate), 40), cap = left(coalesce(trim(p_cap), ''), 80),
      description = left(coalesce(trim(p_description), ''), 400), active = coalesce(p_active, active)
    where id = p_id and bank_id = me.bank_id returning * into o;
    if o.id is null then raise exception 'Offer not found.' using errcode = 'P0002'; end if;
  end if;
  return to_jsonb(o);
end $$;

create or replace function public.partner_set_offer_active(p_id uuid, p_active boolean) returns void
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['partner']);
  update public.loan_offers set active = p_active where id = p_id and bank_id = me.bank_id;
  if not found then raise exception 'Offer not found.' using errcode = 'P0002'; end if;
end $$;

create or replace function public.partner_decide(p_id uuid, p_decision text, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.loan_requests; v_next text; v_bank text;
begin
  me := public.require_role(array['partner']);
  select * into l from public.loan_requests where id = p_id and bank_id = me.bank_id and status <> 'submitted' for update;
  if l.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  v_next := case p_decision when 'term_sheet' then 'term_sheet_issued' when 'approve' then 'approved' when 'decline' then 'declined' end;
  if v_next is null then raise exception 'Unknown decision.' using errcode = '22023'; end if;
  if (p_decision = 'term_sheet' and l.status <> 'routed')
     or (p_decision in ('approve', 'decline') and l.status not in ('routed', 'term_sheet_issued')) then
    raise exception 'This request is already %.', replace(l.status, '_', ' ') using errcode = '22023';
  end if;
  if p_decision = 'term_sheet' and coalesce(trim(p_note), '') = '' then
    raise exception 'Add the key terms for the term sheet.' using errcode = '22023';
  end if;
  select short_name into v_bank from public.banks where id = me.bank_id;
  update public.loan_requests set
    status = v_next,
    bank_note = coalesce(nullif(left(trim(p_note), 2000), ''), bank_note),
    decided_at = case when p_decision = 'term_sheet' then decided_at else now() end,
    updated_at = now(),
    history = history || public.history_entry(me.full_name || ' (' || v_bank || ')', 'partner', v_next, p_note)
  where id = l.id returning * into l;
  return public.loan_json(l, 'partner');
end $$;

-- ───────────────────────────── Superadmin ─────────────────────────────

create or replace function public.admin_summary() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'users', (select count(*) from public.profiles where active),
    'activeNow', (select count(*) from public.profiles where active and last_seen_at > now() - interval '15 minutes'),
    'serviceRequests', (select count(*) from public.enquiries where pillar <> 'run') + (select count(*) from public.loan_requests),
    'productEnquiries', (select count(*) from public.enquiries where pillar = 'run'),
    'loanRequests', (select count(*) from public.loan_requests),
    'pendingLoans', (select count(*) from public.loan_requests where status = 'submitted'),
    'offers', (select count(*) from public.loan_offers where active)
  );
end $$;

create or replace function public.admin_requests(p_pillar text default 'all') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((
    select jsonb_agg(x order by (x ->> 'createdAt') desc) from (
      select public.enquiry_json(e, true) as x from public.enquiries e where p_pillar = 'all' or e.pillar = p_pillar
      union all
      select public.loan_json(l, 'admin') from public.loan_requests l where p_pillar in ('all', 'finance')
    ) s
  ), '[]'::jsonb);
end $$;

create or replace function public.admin_update_enquiry(p_id uuid, p_status text default null, p_assigned_to text default null, p_admin_note text default null, p_note text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.enquiries; v_note text;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into e from public.enquiries where id = p_id for update;
  if e.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if e.status = 'withdrawn' then raise exception 'The customer withdrew this request.' using errcode = '22023'; end if;
  if p_status is not null and p_status not in ('submitted', 'in_review', 'quote_sent', 'closed') then
    raise exception 'Unknown status.' using errcode = '22023';
  end if;
  if p_status = 'quote_sent' and coalesce(trim(p_note), '') = '' then
    raise exception 'Add the quote details.' using errcode = '22023';
  end if;
  e.status := coalesce(p_status, e.status);
  if p_assigned_to is not null and p_assigned_to <> e.assigned_to then
    e.assigned_to := left(trim(p_assigned_to), 120);
    if e.status = 'submitted' then e.status := 'in_review'; end if;
  end if;
  v_note := coalesce(nullif(trim(p_note), ''), case when p_assigned_to is not null then 'Assigned to ' || trim(p_assigned_to) else '' end);
  update public.enquiries set
    status = e.status, assigned_to = e.assigned_to,
    admin_note = coalesce(left(p_admin_note, 2000), admin_note),
    updated_at = now(),
    history = history || public.history_entry(me.full_name, me.role, e.status, v_note)
  where id = e.id returning * into e;
  return public.enquiry_json(e, true);
end $$;

create or replace function public.admin_route_loan(p_id uuid, p_note text default '', p_bank_id uuid default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.loan_requests; b public.banks;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into l from public.loan_requests where id = p_id for update;
  if l.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if l.status <> 'submitted' then raise exception 'This request is already %.', replace(l.status, '_', ' ') using errcode = '22023'; end if;
  select * into b from public.banks where id = coalesce(p_bank_id, l.bank_id);
  if b.id is null then raise exception 'Unknown bank.' using errcode = '22023'; end if;
  update public.loan_requests set
    bank_id = b.id, status = 'routed', routed_at = now(), updated_at = now(),
    admin_note = coalesce(nullif(left(trim(p_note), 2000), ''), admin_note),
    history = history || public.history_entry(me.full_name, me.role, 'routed',
      'Routed to ' || b.name || case when coalesce(trim(p_note), '') <> '' then ' · ' || trim(p_note) else '' end)
  where id = l.id returning * into l;
  return public.loan_json(l, 'admin');
end $$;

create or replace function public.admin_set_user(p_id uuid, p_role text default null, p_active boolean default null, p_bank_id uuid default null)
returns public.profiles
language plpgsql security definer set search_path = public as $$
declare me public.profiles; u public.profiles; v_role text;
begin
  me := public.require_role(array['superadmin']);
  select * into u from public.profiles where id = p_id for update;
  if u.id is null then raise exception 'User not found.' using errcode = 'P0002'; end if;
  v_role := coalesce(p_role, u.role);
  if v_role not in ('customer', 'provider', 'partner', 'staff', 'superadmin') then raise exception 'Unknown role.' using errcode = '22023'; end if;
  if u.role = 'superadmin' and u.active and (v_role <> 'superadmin' or p_active = false) and not exists (
    select 1 from public.profiles where role = 'superadmin' and active and id <> u.id
  ) then
    raise exception 'At least one active Superadmin must remain.' using errcode = '22023';
  end if;
  if v_role = 'partner' and coalesce(p_bank_id, u.bank_id) is null then
    raise exception 'Pick the bank this officer works for.' using errcode = '22023';
  end if;
  update public.profiles set
    role = v_role,
    active = coalesce(p_active, active),
    bank_id = case when v_role = 'partner' then coalesce(p_bank_id, bank_id) else null end
  where id = u.id returning * into u;
  return u;
end $$;

create or replace function public.admin_save_offer(p_id uuid, p_bank_id uuid, p_title text, p_rate text, p_cap text default '', p_description text default '', p_active boolean default true)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; o public.loan_offers;
begin
  me := public.require_role(array['superadmin']);
  if char_length(coalesce(trim(p_title), '')) < 3 then raise exception 'Enter the offer name.' using errcode = '22023'; end if;
  if coalesce(trim(p_rate), '') = '' then raise exception 'Enter the rate.' using errcode = '22023'; end if;
  if p_id is null then
    if not exists (select 1 from public.banks where id = p_bank_id) then raise exception 'Pick a bank.' using errcode = '22023'; end if;
    insert into public.loan_offers (bank_id, title, rate, cap, description, active, created_by)
    values (p_bank_id, left(trim(p_title), 140), left(trim(p_rate), 40), left(coalesce(trim(p_cap), ''), 80), left(coalesce(trim(p_description), ''), 400), coalesce(p_active, true), me.id)
    returning * into o;
  else
    update public.loan_offers set title = left(trim(p_title), 140), rate = left(trim(p_rate), 40), cap = left(coalesce(trim(p_cap), ''), 80),
      description = left(coalesce(trim(p_description), ''), 400), active = coalesce(p_active, active)
    where id = p_id returning * into o;
    if o.id is null then raise exception 'Offer not found.' using errcode = 'P0002'; end if;
  end if;
  return to_jsonb(o);
end $$;

create or replace function public.admin_set_offer_active(p_id uuid, p_active boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['superadmin']);
  update public.loan_offers set active = p_active where id = p_id;
  if not found then raise exception 'Offer not found.' using errcode = 'P0002'; end if;
end $$;

create or replace function public.admin_add_bank(p_name text, p_short_name text) returns public.banks
language plpgsql security definer set search_path = public as $$
declare b public.banks;
begin
  perform public.require_role(array['superadmin']);
  insert into public.banks (name, short_name) values (trim(p_name), trim(p_short_name)) returning * into b;
  return b;
end $$;

create or replace function public.admin_save_content(p_pillars jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; k text;
begin
  me := public.require_role(array['superadmin']);
  if jsonb_typeof(p_pillars) <> 'object' or pg_column_size(p_pillars) > 200000 then
    raise exception 'Layout is not valid.' using errcode = '22023';
  end if;
  foreach k in array array['grow', 'run', 'visibility', 'finance'] loop
    if coalesce(jsonb_typeof(p_pillars -> k -> 'modules'), '') <> 'array' or jsonb_array_length(p_pillars -> k -> 'modules') > 24 then
      raise exception 'Layout for % is not valid.', k using errcode = '22023';
    end if;
  end loop;
  insert into public.portal_content (key, pillars, updated_by_name, updated_at)
  values ('pillars', p_pillars, me.full_name, now())
  on conflict (key) do update set pillars = excluded.pillars, updated_by_name = excluded.updated_by_name, updated_at = now();
  return p_pillars;
end $$;

create or replace function public.admin_reset_content() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['superadmin']);
  update public.portal_content set pillars = (select pillars from public.portal_content where key = 'default_pillars'), updated_at = now()
  where key = 'pillars';
  return (select pillars from public.portal_content where key = 'pillars');
end $$;

-- ───────────────────────────── Grants ─────────────────────────────
-- Functions check the caller themselves, but anonymous visitors don't need any of them.
do $$
declare f text;
begin
  foreach f in array array[
    'touch_last_seen()', 'update_my_profile(jsonb)', 'deactivate_me()',
    'submit_enquiry(text,text,text,text,text,text)', 'submit_loan_request(uuid,text,text,text)', 'my_requests()', 'withdraw_request(text,uuid)',
    'partner_overview()', 'partner_save_offer(uuid,text,text,text,text,boolean)', 'partner_set_offer_active(uuid,boolean)', 'partner_decide(uuid,text,text)',
    'admin_summary()', 'admin_requests(text)', 'admin_update_enquiry(uuid,text,text,text,text)', 'admin_route_loan(uuid,text,uuid)',
    'admin_set_user(uuid,text,boolean,uuid)', 'admin_save_offer(uuid,uuid,text,text,text,text,boolean)', 'admin_set_offer_active(uuid,boolean)',
    'admin_add_bank(text,text)', 'admin_save_content(jsonb)', 'admin_reset_content()'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  -- internal helpers: not callable through the API
  foreach f in array array['next_ref(text)', 'user_json(uuid)', 'enquiry_json(public.enquiries,boolean)', 'loan_json(public.loan_requests,text)', 'handle_new_user()', 'handle_user_email_change()'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;

-- ───────────────────────────── Starting data ─────────────────────────────

insert into public.catalog_items (pillar, key, item_group, tag, icon, title, body, sort) values
  ('grow', 'website-development', 'sales', 'DIGITAL', 'language', 'Website Development', 'Fast, technical-spec-ready industrial websites built to convert procurement visitors.', 1),
  ('grow', 'ai-chatbots', 'ai', 'AI', 'smart_toy', 'AI Chatbots', '24/7 product-spec assistants that qualify buyer inquiries and capture RFQs.', 2),
  ('grow', 'proposal-generator', 'sales', 'SALES', 'description', 'Proposal Generator', 'Assemble branded technical and commercial proposals in minutes from approved templates.', 3),
  ('grow', 'quotation-automation', 'sales', 'SALES', 'request_quote', 'Quotation Automation', 'Dynamic BOM pricing, tax rules, and instant PDF quote generation for sales teams.', 4),
  ('grow', 'crm', 'sales', 'SALES', 'handshake', 'CRM', 'Track industrial leads, distributor pipelines, and multi-stakeholder deal stages.', 5),
  ('grow', 'erp-integration', 'ai', 'SYSTEMS', 'hub', 'ERP Integration', 'Two-way sync between your storefront, CRM, and plant ERP inventory and orders.', 6),
  ('grow', 'digital-catalog', 'sales', 'DIGITAL', 'auto_stories', 'Digital Catalog', 'Searchable online product catalogs with downloadable datasheets and CAD specs.', 7),
  ('grow', 'ecommerce', 'sales', 'DIGITAL', 'store', 'Ecommerce', 'B2B ordering portals with tiered dealer pricing, MOQ rules, and credit checkout.', 8),
  ('grow', 'customer-portal', 'service', 'SERVICE', 'badge', 'Customer Portal', 'Self-service hub for buyers to track orders, invoices, and service requests.', 9),
  ('grow', 'amc-management', 'service', 'SERVICE', 'event_repeat', 'AMC Management', 'Automated annual maintenance contract renewals, visit schedules, and SLA tracking.', 10),
  ('grow', 'smart-reports', 'ai', 'AI', 'summarize', 'Smart Reports', 'Automated weekly revenue, pipeline, and service-margin intelligence briefs.', 11),
  ('grow', 'industrial-ai', 'ai', 'AI', 'neurology', 'Industrial AI', 'Custom predictive quality, demand forecasting, and anomaly models for plant data.', 12),
  ('grow', 'iot-platforms', 'ai', 'SYSTEMS', 'sensors', 'IoT Platforms', 'Real-time machine telemetry, edge gateways, and remote equipment health dashboards.', 13),
  ('grow', 'cloud-solutions', 'ai', 'SYSTEMS', 'cloud_done', 'Cloud Solutions', 'Scalable, high-availability cloud hosting and secure data pipelines for industrial apps.', 14),
  ('grow', 'training', 'service', 'ENABLEMENT', 'school', 'Training', 'Role-based onboarding and operator workshops for new digital and plant systems.', 15),
  ('grow', 'technical-documentation', 'service', 'ENABLEMENT', 'article', 'Technical Documentation', 'Structured engineering manuals, API guides, and commissioning SOPs.', 16),
  ('grow', 'service-contracts', 'service', 'SERVICE', 'contract', 'Service Contracts', 'Standardized warranty, spare-parts, and field-service agreement workflows.', 17),
  ('grow', 'ai-assistants', 'ai', 'AI', 'assistant', 'AI Assistants', 'Internal copilots that help engineers and sales reps query specs and past bids.', 18),
  ('grow', 'remote-support', 'service', 'ENABLEMENT', 'support', 'Remote Support', 'Live video diagnostics and remote troubleshooting for installed industrial equipment.', 19),
  ('run', 'customer-support', 'platform', 'SUPPORT', 'support_agent', 'Customer Support', 'Unified service desk for distributor tickets, warranty claims, and plant escalations.', 1),
  ('run', 'email-platform', 'platform', 'COMMS', 'mail', 'Email Platform', 'Shared team inboxes with automated routing for procurement, sales, and support threads.', 2),
  ('run', 'inventory', 'ops', 'OPERATIONS', 'inventory_2', 'Inventory', 'Real-time stock levels across raw materials, WIP, spares, and finished goods.', 3),
  ('run', 'newsletter', 'platform', 'COMMS', 'campaign', 'Newsletter', 'Broadcast product updates, plant schedules, and partner bulletins to industrial buyers.', 4),
  ('run', 'billing', 'finance', 'FINANCE OPS', 'receipt_long', 'Billing', 'Automated GST-ready invoicing, milestone billing, and recurring AMC schedules.', 5),
  ('run', 'accounting', 'finance', 'FINANCE OPS', 'calculate', 'Accounting', 'General ledger, cost-center tracking, and plant-wise P&L reconciliation.', 6),
  ('run', 'hr', 'people', 'PEOPLE', 'groups', 'HR', 'Employee records, onboarding workflows, and compliance documents across shifts.', 7),
  ('run', 'attendance', 'people', 'PEOPLE', 'schedule', 'Attendance', 'Biometric and shift-roster attendance tracking for factory floors and field teams.', 8),
  ('run', 'payroll', 'people', 'PEOPLE', 'payments', 'Payroll', 'Automated salary runs, overtime calculation, and statutory deductions per shift.', 9),
  ('run', 'project-management', 'people', 'EXECUTION', 'account_tree', 'Project Management', 'Track commissioning timelines, plant turnarounds, and engineering milestones.', 10),
  ('run', 'task-tracking', 'people', 'EXECUTION', 'task_alt', 'Task Tracking', 'Assign daily floor checklists, preventive maintenance tasks, and owner SLAs.', 11),
  ('run', 'knowledge-base', 'ops', 'KNOWLEDGE', 'menu_book', 'Knowledge Base', 'Centralize SOPs, machine manuals, and troubleshooting guides for every team.', 12),
  ('run', 'file-sharing', 'ops', 'KNOWLEDGE', 'folder_shared', 'File Sharing', 'Version-controlled CAD drawings, test certificates, and compliance documents.', 13),
  ('run', 'vendor-management', 'finance', 'PROCUREMENT', 'storefront', 'Vendor Management', 'Supplier scorecards, rate contracts, and approved vendor lists in one place.', 14),
  ('run', 'purchase-orders', 'finance', 'PROCUREMENT', 'shopping_cart_checkout', 'Purchase Orders', 'Multi-level PO approvals, GRN matching, and delivery tracking.', 15),
  ('run', 'assets', 'ops', 'ASSETS', 'precision_manufacturing', 'Assets', 'Track CNCs, PLC panels, forklifts, and calibration schedules across plants.', 16),
  ('run', 'tickets', 'platform', 'SUPPORT', 'confirmation_number', 'Tickets', 'Internal IT, maintenance, and facility issue tracking with SLA timers.', 17),
  ('run', 'mobile-app', 'platform', 'PLATFORM', 'smartphone', 'Mobile App', 'Approve POs, log floor inspections, and monitor alerts from any mobile device.', 18),
  ('run', 'automation', 'ops', 'PLATFORM', 'bolt', 'Automation', 'No-code workflow triggers linking inventory thresholds, alerts, and approvals.', 19),
  ('run', 'analytics', 'platform', 'PLATFORM', 'analytics', 'Analytics', 'Live operational dashboards for OEE, fulfillment velocity, and department KPIs.', 20),
  ('visibility', 'lead-discovery', 'discovery', 'DISCOVERY', 'person_search', 'Lead Discovery', 'Identify active industrial buyers by plant capacity, sector, and procurement intent.', 1),
  ('visibility', 'tender-discovery', 'intel', 'TENDERS', 'gavel', 'Tender Discovery', 'Aggregate central, state, and PSU RFPs matched to your machinery and capabilities.', 2),
  ('visibility', 'government-opportunities', 'intel', 'PUBLIC SECTOR', 'account_balance', 'Government Opportunities', 'Track GeM, defense, and infrastructure procurement notices with eligibility filters.', 3),
  ('visibility', 'company-database', 'discovery', 'DATABASE', 'domain', 'Company Database', 'Verified firmographic profiles, factory locations, GST filings, and turnover bands.', 4),
  ('visibility', 'decision-maker-finder', 'discovery', 'CONTACTS', 'badge', 'Decision Maker Finder', 'Pinpoint plant heads, procurement directors, and engineering leads across accounts.', 5),
  ('visibility', 'email-finder', 'discovery', 'CONTACTS', 'alternate_email', 'Email Finder', 'Retrieve and verify corporate email addresses with real-time bounce protection.', 6),
  ('visibility', 'phone-finder', 'discovery', 'CONTACTS', 'call', 'Phone Finder', 'Direct-dial numbers for purchasing managers and factory operations teams.', 7),
  ('visibility', 'linkedin-discovery', 'discovery', 'SOCIAL', 'share', 'LinkedIn Discovery', 'Map organizational charts and warm introduction paths across target industrial firms.', 8),
  ('visibility', 'industrial-directory', 'discovery', 'DIRECTORY', 'factory', 'Industrial Directory', 'Verified listings across industrial corridors, SEZs, and supplier clusters.', 9),
  ('visibility', 'competitor-tracking', 'intel', 'INTELLIGENCE', 'monitoring', 'Competitor Tracking', 'Monitor rival tender bids, product launches, and regional distributor wins.', 10),
  ('visibility', 'website-visitor-tracking', 'intel', 'INTENT', 'travel_explore', 'Website Visitor Tracking', 'Identify visiting industrial companies and the exact spec sheets they viewed.', 11),
  ('visibility', 'seo', 'outreach', 'SEARCH', 'search', 'SEO', 'Rank technical product pages and part numbers for high-intent B2B search queries.', 12),
  ('visibility', 'google-business-optimization', 'outreach', 'LOCAL', 'storefront', 'Google Business Optimization', 'Optimize factory, warehouse, and branch profiles for regional buyer discovery.', 13),
  ('visibility', 'marketing-automation', 'outreach', 'AUTOMATION', 'hub', 'Marketing Automation', 'Trigger multi-channel follow-ups when prospects download catalogs or specs.', 14),
  ('visibility', 'campaigns', 'outreach', 'OUTREACH', 'campaign', 'Campaigns', 'Run targeted email and LinkedIn sequences segmented by industry vertical.', 15),
  ('visibility', 'lead-scoring', 'intel', 'SCORING', 'speed', 'Lead Scoring', 'Rank incoming prospects by order fit, creditworthiness, and buying signals.', 16),
  ('visibility', 'sales-ai', 'outreach', 'AI', 'psychology', 'Sales AI', 'AI copilot for drafting technical outreach, call prep, and objection responses.', 17),
  ('visibility', 'pipeline', 'outreach', 'PIPELINE', 'view_kanban', 'Pipeline', 'Visual deal stages from initial discovery to technical qualification and close.', 18),
  ('visibility', 'opportunity-alerts', 'intel', 'ALERTS', 'notifications_active', 'Opportunity Alerts', 'Instant notifications when target accounts announce expansions or new RFQs.', 19),
  ('finance', 'working-capital', 'capital', 'CAPITAL', 'payments', 'Working Capital', 'Revolving credit lines structured for raw material cycles and plant payroll.', 1),
  ('finance', 'purchase-order-financing', 'capital', 'CAPITAL', 'receipt_long', 'Purchase Order Financing', 'Upfront liquidity against confirmed OEM or PSU purchase orders.', 2),
  ('finance', 'invoice-financing', 'capital', 'CAPITAL', 'request_quote', 'Invoice Financing', 'Unlock cash from approved receivables without waiting 60–90 days for settlement.', 3),
  ('finance', 'project-financing', 'capital', 'CAPITAL', 'engineering', 'Project Financing', 'Long-tenor capital for greenfield plants, factory expansions, and solar capex.', 4),
  ('finance', 'equipment-and-machinery-finance', 'capital', 'CAPITAL', 'precision_manufacturing', 'Equipment & Machinery Finance', 'Term loans and leasing for CNC, robotics, and heavy production machinery.', 5),
  ('finance', 'industrial-credit-intelligence', 'risk', 'CREDIT', 'insights', 'Industrial Credit Intelligence', 'Benchmark borrowing capacity and lender appetite across industrial sectors.', 6),
  ('finance', 'vendor-credit-network', 'trade', 'TRADE', 'hub', 'Vendor Credit Network', 'Extend structured trade credit to tier-2 suppliers backed by bank partners.', 7),
  ('finance', 'buyer-credit-programs', 'trade', 'TRADE', 'shopping_bag', 'Buyer Credit Programs', 'Offer deferred payment terms to industrial buyers while getting paid upfront.', 8),
  ('finance', 'supply-chain-finance', 'trade', 'TRADE', 'local_shipping', 'Supply Chain Finance', 'Anchor-led reverse factoring programs that lower financing cost across vendors.', 9),
  ('finance', 'trade-finance', 'trade', 'TRADE', 'public', 'Trade Finance', 'Letters of credit, bank guarantees, and export packing credit for cross-border trade.', 10),
  ('finance', 'banking-integrations', 'trade', 'BANKING', 'account_balance', 'Banking Integrations', 'Connect current accounts, statements, and ERP ledgers via secure APIs.', 11),
  ('finance', 'embedded-lending', 'capital', 'LENDING', 'credit_score', 'Embedded Lending', 'Instant point-of-purchase financing embedded inside your B2B customer portal.', 12),
  ('finance', 'insurance-services', 'trade', 'PROTECTION', 'verified_user', 'Insurance Services', 'Trade credit, marine transit, and plant equipment coverage from partner insurers.', 13),
  ('finance', 'payment-collection-intelligence', 'trade', 'COLLECTIONS', 'currency_rupee', 'Payment Collection Intelligence', 'Predict overdue invoices and automate reconciliation across distributor accounts.', 14),
  ('finance', 'smart-cashflow-dashboard', 'risk', 'CASHFLOW', 'monitoring', 'Smart Cashflow Dashboard', 'Real-time visibility into inflows, payables, and credit utilization across banks.', 15),
  ('finance', 'ai-financial-health-score', 'risk', 'AI SCORING', 'psychology', 'AI Financial Health Score', 'Continuous financial readiness rating built from GST, banking, and balance sheets.', 16),
  ('finance', 'credit-eligibility-analyzer', 'risk', 'ELIGIBILITY', 'fact_check', 'Credit Eligibility Analyzer', 'Pre-qualify loan limits and interest bands across partner banks before applying.', 17),
  ('finance', 'risk-assessment-engine', 'risk', 'RISK', 'shield', 'Risk Assessment Engine', 'Evaluate counterparty default risk, concentration exposure, and liquidity stress.', 18),
  ('finance', 'financial-document-vault', 'risk', 'DOCUMENTS', 'lock', 'Financial Document Vault', 'Encrypted repository for audited financials, ITRs, and bank sanction letters.', 19),
  ('finance', 'gst-and-compliance-intelligence', 'risk', 'COMPLIANCE', 'policy', 'GST & Compliance Intelligence', 'Automated GST filing verification, ITC matching, and statutory health checks.', 20),
  ('finance', 'tender-financial-qualification', 'risk', 'TENDERS', 'workspace_premium', 'Tender Financial Qualification', 'Generate net-worth certificates, solvency proofs, and EMD readiness packs.', 21)
on conflict (pillar, key) do nothing;

-- 'default_pillars' is what "Reset Layout" restores; 'pillars' is the live layout
insert into public.portal_content (key, pillars) values
  ('default_pillars', '{"grow": {"id": "grow", "name": "Grow", "icon": "trending_up", "tagline": "Engineering Intelligence Built on Experience", "blurb": "System architecture, legacy modernization, and field-proven engineering advisory.", "summary": "Everything required to sell, deliver, and expand industrial projects.", "cta": "Open Grow Offerings", "modules": [{"id": "grow-1", "type": "card", "title": "Sales & Quotation Automation", "subtitle": "Website Development · Digital Catalog · Ecommerce · Proposal Generator · Quotation Automation", "body": "Generate industrial proposals, automate quotations, and publish digital catalogs and customer portals.", "tag": "01 · GROW"}, {"id": "grow-2", "type": "card", "title": "CRM, ERP & Service Contracts", "subtitle": "CRM · ERP Integration · Customer Portal · AMC Management · Service Contracts", "body": "Connect customer relationships, ERP workflows, AMC schedules, and service contracts in one system.", "tag": "01 · GROW"}, {"id": "grow-3", "type": "card", "title": "Industrial AI, IoT & Cloud", "subtitle": "Industrial AI · IoT Platforms · Cloud Solutions · AI Chatbots · AI Assistants · Smart Reports", "body": "Deploy industrial AI assistants, IoT telemetry platforms, smart reports, and scalable cloud infrastructure.", "tag": "01 · GROW"}, {"id": "grow-4", "type": "textbox", "title": "Training, Documentation & Support", "body": "Includes Training, Technical Documentation, and Remote Support across all 19 Grow Your Business offerings."}]}, "run": {"id": "run", "name": "Run", "icon": "precision_manufacturing", "tagline": "Precision Control for Continuous Operations.", "blurb": "Automation, Manufacturing Automation, and real-time PLC Alerts Automation.", "summary": "Operate your entire company from one intelligent workspace.", "cta": "Open Run Offerings", "modules": [{"id": "run-1", "type": "card", "title": "Operations, Support & Comms", "subtitle": "Customer Support · Email Platform · Newsletter · Knowledge Base · File Sharing · Tickets", "body": "Centralize customer support tickets, internal knowledge bases, email, newsletters, and file sharing.", "tag": "02 · RUN"}, {"id": "run-2", "type": "card", "title": "Finance Ops, Inventory & Vendors", "subtitle": "Inventory · Billing · Accounting · Vendor Management · Purchase Orders · Assets", "body": "Manage inventory, billing, accounting, purchase orders, vendor relationships, and physical assets.", "tag": "02 · RUN"}, {"id": "run-3", "type": "card", "title": "People, Projects & Automation", "subtitle": "HR · Attendance · Payroll · Project Management · Task Tracking · Automation · Analytics · Mobile App", "body": "Run HR, attendance, payroll, project & task tracking, mobile workflows, automation, and analytics.", "tag": "02 · RUN"}, {"id": "run-4", "type": "textbox", "title": "20-Module Intelligent Workspace", "body": "Every core operational module unified in one workspace—open the full Run page to enquire on any module."}]}, "visibility": {"id": "visibility", "name": "Visibility", "icon": "visibility", "tagline": "Be Visible Everywhere Your Customers Look.", "blurb": "Omnichannel search presence, industrial discovery, and customer reach programs.", "summary": "AI powered business development platform for industrial markets.", "cta": "Open Visibility Offerings", "modules": [{"id": "vis-1", "type": "card", "title": "Lead & Tender Discovery", "subtitle": "Lead Discovery · Tender Discovery · Government Opportunities · Industrial Directory", "body": "Discover industrial buyers, live tenders, and government opportunities across verified directories.", "tag": "03 · VISIBILITY"}, {"id": "vis-2", "type": "card", "title": "Account & Decision Maker Intelligence", "subtitle": "Company Database · Decision Maker Finder · Email Finder · Phone Finder · LinkedIn Discovery", "body": "Identify key plant and procurement decision makers with verified email, phone, and LinkedIn discovery.", "tag": "03 · VISIBILITY"}, {"id": "vis-3", "type": "card", "title": "Search, Campaigns & Sales AI", "subtitle": "SEO · Google Business Optimization · Marketing Automation · Campaigns · Lead Scoring · Sales AI · Pipeline", "body": "Drive inbound visibility with SEO, Google Business optimization, competitor & visitor tracking, and Sales AI.", "tag": "03 · VISIBILITY"}, {"id": "vis-4", "type": "textbox", "title": "Real-Time Opportunity Alerts", "body": "Track Competitor Tracking, Website Visitor Tracking, and Opportunity Alerts across all 19 offerings."}]}, "finance": {"id": "finance", "name": "Finance", "icon": "account_balance", "tagline": "Capital Structured for Industrial Momentum.", "blurb": "Bank loans, machinery credit facilities, working capital, and project finance.", "summary": "AI financial infrastructure that connects industrial businesses with working capital, credit insight, embedded finance, incentives, and growth funding.", "cta": "Open Finance Offerings", "modules": [{"id": "fin-1", "type": "card", "title": "Working Capital & Project Finance", "subtitle": "Working Capital · Purchase Order Financing · Invoice Financing · Project Financing · Equipment & Machinery Finance", "body": "Access structured working capital, PO & invoice financing, project funding, and equipment finance.", "tag": "04 · FINANCE"}, {"id": "fin-2", "type": "card", "title": "Credit Networks & Embedded Lending", "subtitle": "Industrial Credit Intelligence · Vendor Credit Network · Buyer Credit Programs · Supply Chain Finance · Trade Finance", "body": "Connect to vendor & buyer credit networks, supply chain finance, trade finance, and banking integrations.", "tag": "04 · FINANCE"}, {"id": "fin-3", "type": "card", "title": "AI Risk, Cashflow & Compliance", "subtitle": "Smart Cashflow Dashboard · AI Financial Health Score · Credit Eligibility Analyzer · Risk Assessment Engine", "body": "Monitor cashflow, AI financial health scores, credit eligibility, GST compliance, and tender qualification.", "tag": "04 · FINANCE"}, {"id": "fin-4", "type": "textbox", "title": "Embedded Finance & Partner Banks", "body": "Includes Banking Integrations, Embedded Lending, Insurance Services, Payment Collection Intelligence, Financial Document Vault, GST & Compliance Intelligence, and Tender Financial Qualification."}]}}'::jsonb),
  ('pillars', '{"grow": {"id": "grow", "name": "Grow", "icon": "trending_up", "tagline": "Engineering Intelligence Built on Experience", "blurb": "System architecture, legacy modernization, and field-proven engineering advisory.", "summary": "Everything required to sell, deliver, and expand industrial projects.", "cta": "Open Grow Offerings", "modules": [{"id": "grow-1", "type": "card", "title": "Sales & Quotation Automation", "subtitle": "Website Development · Digital Catalog · Ecommerce · Proposal Generator · Quotation Automation", "body": "Generate industrial proposals, automate quotations, and publish digital catalogs and customer portals.", "tag": "01 · GROW"}, {"id": "grow-2", "type": "card", "title": "CRM, ERP & Service Contracts", "subtitle": "CRM · ERP Integration · Customer Portal · AMC Management · Service Contracts", "body": "Connect customer relationships, ERP workflows, AMC schedules, and service contracts in one system.", "tag": "01 · GROW"}, {"id": "grow-3", "type": "card", "title": "Industrial AI, IoT & Cloud", "subtitle": "Industrial AI · IoT Platforms · Cloud Solutions · AI Chatbots · AI Assistants · Smart Reports", "body": "Deploy industrial AI assistants, IoT telemetry platforms, smart reports, and scalable cloud infrastructure.", "tag": "01 · GROW"}, {"id": "grow-4", "type": "textbox", "title": "Training, Documentation & Support", "body": "Includes Training, Technical Documentation, and Remote Support across all 19 Grow Your Business offerings."}]}, "run": {"id": "run", "name": "Run", "icon": "precision_manufacturing", "tagline": "Precision Control for Continuous Operations.", "blurb": "Automation, Manufacturing Automation, and real-time PLC Alerts Automation.", "summary": "Operate your entire company from one intelligent workspace.", "cta": "Open Run Offerings", "modules": [{"id": "run-1", "type": "card", "title": "Operations, Support & Comms", "subtitle": "Customer Support · Email Platform · Newsletter · Knowledge Base · File Sharing · Tickets", "body": "Centralize customer support tickets, internal knowledge bases, email, newsletters, and file sharing.", "tag": "02 · RUN"}, {"id": "run-2", "type": "card", "title": "Finance Ops, Inventory & Vendors", "subtitle": "Inventory · Billing · Accounting · Vendor Management · Purchase Orders · Assets", "body": "Manage inventory, billing, accounting, purchase orders, vendor relationships, and physical assets.", "tag": "02 · RUN"}, {"id": "run-3", "type": "card", "title": "People, Projects & Automation", "subtitle": "HR · Attendance · Payroll · Project Management · Task Tracking · Automation · Analytics · Mobile App", "body": "Run HR, attendance, payroll, project & task tracking, mobile workflows, automation, and analytics.", "tag": "02 · RUN"}, {"id": "run-4", "type": "textbox", "title": "20-Module Intelligent Workspace", "body": "Every core operational module unified in one workspace—open the full Run page to enquire on any module."}]}, "visibility": {"id": "visibility", "name": "Visibility", "icon": "visibility", "tagline": "Be Visible Everywhere Your Customers Look.", "blurb": "Omnichannel search presence, industrial discovery, and customer reach programs.", "summary": "AI powered business development platform for industrial markets.", "cta": "Open Visibility Offerings", "modules": [{"id": "vis-1", "type": "card", "title": "Lead & Tender Discovery", "subtitle": "Lead Discovery · Tender Discovery · Government Opportunities · Industrial Directory", "body": "Discover industrial buyers, live tenders, and government opportunities across verified directories.", "tag": "03 · VISIBILITY"}, {"id": "vis-2", "type": "card", "title": "Account & Decision Maker Intelligence", "subtitle": "Company Database · Decision Maker Finder · Email Finder · Phone Finder · LinkedIn Discovery", "body": "Identify key plant and procurement decision makers with verified email, phone, and LinkedIn discovery.", "tag": "03 · VISIBILITY"}, {"id": "vis-3", "type": "card", "title": "Search, Campaigns & Sales AI", "subtitle": "SEO · Google Business Optimization · Marketing Automation · Campaigns · Lead Scoring · Sales AI · Pipeline", "body": "Drive inbound visibility with SEO, Google Business optimization, competitor & visitor tracking, and Sales AI.", "tag": "03 · VISIBILITY"}, {"id": "vis-4", "type": "textbox", "title": "Real-Time Opportunity Alerts", "body": "Track Competitor Tracking, Website Visitor Tracking, and Opportunity Alerts across all 19 offerings."}]}, "finance": {"id": "finance", "name": "Finance", "icon": "account_balance", "tagline": "Capital Structured for Industrial Momentum.", "blurb": "Bank loans, machinery credit facilities, working capital, and project finance.", "summary": "AI financial infrastructure that connects industrial businesses with working capital, credit insight, embedded finance, incentives, and growth funding.", "cta": "Open Finance Offerings", "modules": [{"id": "fin-1", "type": "card", "title": "Working Capital & Project Finance", "subtitle": "Working Capital · Purchase Order Financing · Invoice Financing · Project Financing · Equipment & Machinery Finance", "body": "Access structured working capital, PO & invoice financing, project funding, and equipment finance.", "tag": "04 · FINANCE"}, {"id": "fin-2", "type": "card", "title": "Credit Networks & Embedded Lending", "subtitle": "Industrial Credit Intelligence · Vendor Credit Network · Buyer Credit Programs · Supply Chain Finance · Trade Finance", "body": "Connect to vendor & buyer credit networks, supply chain finance, trade finance, and banking integrations.", "tag": "04 · FINANCE"}, {"id": "fin-3", "type": "card", "title": "AI Risk, Cashflow & Compliance", "subtitle": "Smart Cashflow Dashboard · AI Financial Health Score · Credit Eligibility Analyzer · Risk Assessment Engine", "body": "Monitor cashflow, AI financial health scores, credit eligibility, GST compliance, and tender qualification.", "tag": "04 · FINANCE"}, {"id": "fin-4", "type": "textbox", "title": "Embedded Finance & Partner Banks", "body": "Includes Banking Integrations, Embedded Lending, Insurance Services, Payment Collection Intelligence, Financial Document Vault, GST & Compliance Intelligence, and Tender Financial Qualification."}]}}'::jsonb)
on conflict (key) do nothing;

-- ════════════ Part 2: marketplace (providers, listings, orders through Jaipur Technology, payout details) ════════════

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

-- ════════════ Part 3: platform (projects, deliveries, services, support, chat, email, tracking) ════════════

-- Jaipur Technology Portal: Platform (v0.4)
-- Three profile types, everything through Jaipur Technology, and the systems
-- that run it: projects and goals, hardware deliveries, services and their
-- health, support tickets, platform chat, an email outbox and tracking for the
-- Superadmin. Run after the marketplace file. The rules are written out in
-- Rules.md; each rule there names the function or read rule below that
-- enforces it.
--
-- Same security model as before: Row Level Security on every table, read
-- rules only, and every change goes through a function that checks the caller.

-- ───────────────────────────── Guard ─────────────────────────────
do $$
declare t record; missing text;
begin
  for t in select * from (values
    ('projects', array['id', 'ref', 'customer_id', 'pillar', 'status']),
    ('deliveries', array['id', 'ref', 'customer_id', 'status']),
    ('customer_services', array['id', 'ref', 'customer_id', 'health']),
    ('support_tickets', array['id', 'ref', 'opener_id', 'status']),
    ('email_outbox', array['id', 'to_email', 'status'])
  ) as x(name, cols) loop
    if to_regclass('public.' || t.name) is not null then
      select string_agg(c, ', ') into missing from unnest(t.cols) c
      where not exists (select 1 from information_schema.columns
                        where table_schema = 'public' and table_name = t.name and column_name = c);
      if missing is not null then
        raise exception 'A table named public.% already exists and is not the portal''s (missing: %). Rename or drop it, then run this file again.', t.name, missing;
      end if;
    end if;
  end loop;
end $$;

-- ───────────────────────────── Tables ─────────────────────────────

alter table public.banks add column if not exists kind text not null default 'bank';
alter table public.banks drop constraint if exists banks_kind_check;
alter table public.banks add constraint banks_kind_check check (kind in ('bank', 'public_bank', 'private_bank', 'cooperative_bank', 'small_finance_bank', 'development_bank', 'nbfc', 'insurer'));

-- One row of company settings, edited by the Superadmin
create table if not exists public.platform_settings (
  id boolean primary key default true check (id),
  company_name text not null default 'Jaipur Technology' check (char_length(company_name) between 2 and 120),
  site_url text not null default '' check (char_length(site_url) <= 200),
  support_email text not null default '' check (char_length(support_email) <= 200),
  pay_beneficiary text not null default '' check (char_length(pay_beneficiary) <= 160),
  pay_upi text not null default '' check (char_length(pay_upi) <= 80),
  pay_account text not null default '' check (char_length(pay_account) <= 30),
  pay_ifsc text not null default '' check (char_length(pay_ifsc) <= 20),
  pay_gstin text not null default '' check (char_length(pay_gstin) <= 20),
  pay_note text not null default '' check (char_length(pay_note) <= 400),
  -- Emails to these domains are logged as skipped, never sent (the demo data uses them)
  email_skip_domains text[] not null default '{}',
  updated_by_name text not null default '',
  updated_at timestamptz not null default now()
);
alter table public.platform_settings add column if not exists email_skip_domains text[] not null default '{}';
insert into public.platform_settings (id) values (true) on conflict (id) do nothing;

-- Projects: Grow builds, Visibility goals and Run set-ups, run by Jaipur Technology
create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  customer_id uuid not null references public.profiles (id) on delete cascade,
  pillar text not null default 'grow' check (pillar in ('grow', 'run', 'visibility', 'finance')),
  title text not null check (char_length(title) between 3 and 160),
  summary text not null default '' check (char_length(summary) <= 2000),
  status text not null default 'planning' check (status in ('planning', 'in_progress', 'on_hold', 'review', 'completed', 'cancelled')),
  progress_override int check (progress_override between 0 and 100),
  value_text text not null default '' check (char_length(value_text) <= 60),
  start_on date,
  due_on date,
  goal_metric text not null default '' check (char_length(goal_metric) <= 80),
  goal_target numeric,
  goal_current numeric,
  source_ref text not null default '' check (char_length(source_ref) <= 40),
  created_by uuid references public.profiles (id) on delete set null,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists projects_customer_idx on public.projects (customer_id);

create table if not exists public.project_members (
  project_id uuid not null references public.projects (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  role_label text not null default '' check (char_length(role_label) <= 80),
  payout_status text not null default 'not_due' check (payout_status in ('not_due', 'pending', 'paid')),
  added_at timestamptz not null default now(),
  primary key (project_id, user_id)
);
create index if not exists project_members_user_idx on public.project_members (user_id);

create table if not exists public.project_milestones (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects (id) on delete cascade,
  title text not null check (char_length(title) between 2 and 160),
  due_on date,
  status text not null default 'pending' check (status in ('pending', 'in_progress', 'done')),
  sort int not null default 0,
  done_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists project_milestones_project_idx on public.project_milestones (project_id, sort);

create table if not exists public.project_updates (
  id bigint generated always as identity primary key,
  project_id uuid not null references public.projects (id) on delete cascade,
  author_id uuid references public.profiles (id) on delete set null,
  author_name text not null default '',
  author_side text not null default 'team',
  body text not null check (char_length(body) between 1 and 2000),
  visibility text not null default 'customer' check (visibility in ('customer', 'internal')),
  created_at timestamptz not null default now()
);
create index if not exists project_updates_project_idx on public.project_updates (project_id, id);

-- Hardware deliveries for orders and projects
create table if not exists public.deliveries (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  customer_id uuid not null references public.profiles (id) on delete cascade,
  shipper_id uuid references public.profiles (id) on delete set null,
  order_id uuid references public.market_requests (id) on delete set null,
  project_id uuid references public.projects (id) on delete set null,
  items text not null check (char_length(items) between 2 and 600),
  ship_to text not null default '' check (char_length(ship_to) <= 400),
  status text not null default 'preparing' check (status in ('preparing', 'dispatched', 'in_transit', 'out_for_delivery', 'delivered', 'failed', 'returned')),
  courier text not null default '' check (char_length(courier) <= 80),
  tracking_no text not null default '' check (char_length(tracking_no) <= 80),
  expected_on date,
  received_at timestamptz,
  history jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists deliveries_customer_idx on public.deliveries (customer_id);
create index if not exists deliveries_shipper_idx on public.deliveries (shipper_id);

-- Services a customer uses (Run), who runs them and how healthy they are
create table if not exists public.customer_services (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  customer_id uuid not null references public.profiles (id) on delete cascade,
  provider_id uuid references public.profiles (id) on delete set null,
  order_id uuid references public.market_requests (id) on delete set null,
  name text not null check (char_length(name) between 2 and 160),
  plan text not null default '' check (char_length(plan) <= 120),
  status text not null default 'active' check (status in ('active', 'paused', 'ended')),
  health text not null default 'operational' check (health in ('operational', 'degraded', 'down', 'maintenance', 'unknown')),
  monitor_url text not null default '' check (char_length(monitor_url) <= 300),
  last_checked_at timestamptz,
  last_change_at timestamptz not null default now(),
  notes text not null default '' check (char_length(notes) <= 600),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists customer_services_customer_idx on public.customer_services (customer_id);
create index if not exists customer_services_provider_idx on public.customer_services (provider_id);

create table if not exists public.service_events (
  id bigint generated always as identity primary key,
  service_id uuid not null references public.customer_services (id) on delete cascade,
  health text not null,
  note text not null default '' check (char_length(note) <= 600),
  by_name text not null default '',
  by_side text not null default 'team',
  created_at timestamptz not null default now()
);
create index if not exists service_events_service_idx on public.service_events (service_id, id);

-- Results of the uptime monitor (kept for 30 days)
create table if not exists public.service_checks (
  id bigint generated always as identity primary key,
  service_id uuid not null references public.customer_services (id) on delete cascade,
  ok boolean not null,
  status_code int,
  ms int,
  created_at timestamptz not null default now()
);
create index if not exists service_checks_service_idx on public.service_checks (service_id, created_at);

-- Support tickets: everyone gets help from Jaipur Technology (Rules R5)
create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  opener_id uuid not null references public.profiles (id) on delete cascade,
  opener_side text not null check (opener_side in ('customer', 'provider', 'bank')),
  category text not null check (category in ('account', 'order', 'project', 'delivery', 'hardware', 'software', 'service', 'finance', 'visibility', 'billing', 'other')),
  related_ref text not null default '' check (char_length(related_ref) <= 40),
  subject text not null check (char_length(subject) between 4 and 160),
  priority text not null default 'normal' check (priority in ('low', 'normal', 'high', 'urgent')),
  status text not null default 'open' check (status in ('open', 'in_progress', 'waiting_on_user', 'resolved', 'closed')),
  assigned_to uuid references public.profiles (id) on delete set null,
  first_response_due timestamptz not null,
  first_response_at timestamptz,
  resolved_at timestamptz,
  closed_at timestamptz,
  history jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists support_tickets_opener_idx on public.support_tickets (opener_id);
create index if not exists support_tickets_assigned_idx on public.support_tickets (assigned_to);
create index if not exists support_tickets_status_idx on public.support_tickets (status);

-- Email: every email is queued here first, then sent by api/email/flush.js (Rules R7)
create table if not exists public.email_outbox (
  id bigint generated always as identity primary key,
  to_user uuid references public.profiles (id) on delete set null,
  to_email text not null,
  kind text not null default 'update' check (kind in ('update', 'chat', 'always')),
  subject text not null,
  body_text text not null,
  ref text not null default '',
  status text not null default 'queued' check (status in ('queued', 'sending', 'sent', 'failed', 'skipped')),
  attempts int not null default 0,
  last_error text not null default '',
  provider_id text not null default '',
  next_attempt_at timestamptz not null default now(),
  claimed_at timestamptz,
  sent_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists email_outbox_queue_idx on public.email_outbox (status, next_attempt_at);
create index if not exists email_outbox_created_idx on public.email_outbox (created_at desc);

create table if not exists public.email_preferences (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  chat_emails boolean not null default true,
  update_emails boolean not null default true,
  updated_at timestamptz not null default now()
);

-- Chat v2: kinds of thread, group participants, unread tracking
alter table public.chat_threads add column if not exists kind text not null default 'direct';
alter table public.chat_threads add column if not exists title text not null default '';
alter table public.chat_threads add column if not exists order_id uuid references public.market_requests (id) on delete cascade;
alter table public.chat_threads add column if not exists project_id uuid references public.projects (id) on delete cascade;
alter table public.chat_threads add column if not exists loan_id uuid references public.loan_requests (id) on delete cascade;
alter table public.chat_threads add column if not exists ticket_id uuid references public.support_tickets (id) on delete cascade;
alter table public.chat_threads add column if not exists last_team_email_at timestamptz;
alter table public.chat_threads alter column other_id drop not null;
-- v0.3 threads about a listing become listing threads
update public.chat_threads set kind = 'listing' where kind = 'direct' and listing_id is not null;
update public.chat_threads set title = topic where title = '' and topic <> '';
alter table public.chat_threads drop constraint if exists chat_threads_kind_check;
alter table public.chat_threads add constraint chat_threads_kind_check check (kind in ('direct', 'listing', 'order', 'project', 'loan', 'ticket', 'enquiry'));
create unique index if not exists chat_threads_order_uq on public.chat_threads (order_id) where kind = 'order';
create unique index if not exists chat_threads_project_uq on public.chat_threads (project_id) where kind = 'project';
create unique index if not exists chat_threads_loan_uq on public.chat_threads (loan_id) where kind = 'loan';
create unique index if not exists chat_threads_ticket_uq on public.chat_threads (ticket_id) where kind = 'ticket';
create index if not exists chat_threads_last_idx on public.chat_threads (last_message_at desc);

alter table public.chat_messages add column if not exists masked boolean not null default false;
alter table public.chat_messages add column if not exists is_system boolean not null default false;
alter table public.chat_messages drop constraint if exists chat_messages_body_check;
alter table public.chat_messages add constraint chat_messages_body_check check (char_length(body) between 1 and 4000);
create index if not exists chat_messages_sender_idx on public.chat_messages (sender_id, created_at);

create table if not exists public.chat_participants (
  thread_id uuid not null references public.chat_threads (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  side text not null check (side in ('customer', 'provider', 'bank', 'team')),
  last_read_at timestamptz not null default now(),
  last_emailed_at timestamptz,
  joined_at timestamptz not null default now(),
  primary key (thread_id, user_id)
);
create index if not exists chat_participants_user_idx on public.chat_participants (user_id);

-- v0.3 threads: the two people in them become participants
insert into public.chat_participants (thread_id, user_id, side)
select t.id, x.uid,
  case p.role when 'staff' then 'team' when 'superadmin' then 'team' when 'partner' then 'bank' when 'provider' then 'provider' else 'customer' end
from public.chat_threads t
cross join lateral (values (t.starter_id), (t.other_id)) as x(uid)
join public.profiles p on p.id = x.uid
where x.uid is not null
on conflict do nothing;

insert into public.ref_counters (prefix, last_value) values ('PRJ', 2000), ('DLV', 3000), ('SRV', 4000), ('SUP', 5000)
on conflict (prefix) do nothing;

-- ───────────────────────────── Helpers ─────────────────────────────

create or replace function public.side_of(p_role text) returns text
language sql immutable as $$
  select case p_role when 'staff' then 'team' when 'superadmin' then 'team' when 'partner' then 'bank'
                     when 'provider' then 'provider' else 'customer' end
$$;

create or replace function public.status_label(p_status text) returns text
language sql immutable as $$
  select case p_status
    when 'in_review' then 'in review' when 'quote_sent' then 'quote sent' when 'term_sheet_issued' then 'term sheet issued'
    when 'in_progress' then 'in progress' when 'on_hold' then 'on hold' when 'out_for_delivery' then 'out for delivery'
    when 'in_transit' then 'in transit' when 'waiting_on_user' then 'waiting on you'
    else replace(coalesce(p_status, ''), '_', ' ') end
$$;

-- Hide email addresses and phone numbers in messages between outside parties (Rules R2.3)
create or replace function public.mask_contacts(p_text text) returns text
language sql immutable as $$
  select regexp_replace(
           regexp_replace(p_text, '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}', '[email hidden]', 'g'),
           '\+?\d(?:[\s-]?\d){9,}', '[phone hidden]', 'g')
$$;

create or replace function public.site_link(p_path text) returns text
language sql stable security definer set search_path = public as $$
  select case when coalesce(s.site_url, '') = '' then 'the Jaipur Technology portal'
              else rtrim(s.site_url, '/') || coalesce(p_path, '/dashboard') end
  from public.platform_settings s where s.id
$$;

-- Queue one email. p_kind: 'update' and 'chat' respect the person's choices, 'always' doesn't.
create or replace function public.enqueue_email(p_user uuid, p_email text, p_kind text, p_subject text, p_body text, p_ref text default '', p_path text default '/dashboard')
returns bigint
language plpgsql security definer set search_path = public as $$
declare v_email text := lower(trim(coalesce(p_email, ''))); v_name text := ''; v_active boolean := true;
  pref public.email_preferences; v_status text := 'queued'; v_err text := ''; v_id bigint;
begin
  if coalesce(current_setting('jt.mute_email', true), '') = 'on' then return null; end if;
  if p_user is not null then
    select lower(email), full_name, active into v_email, v_name, v_active from public.profiles where id = p_user;
    if not coalesce(v_active, false) then return null; end if;
    select * into pref from public.email_preferences where user_id = p_user;
    if p_kind = 'chat' and pref.user_id is not null and not pref.chat_emails then v_status := 'skipped'; v_err := 'Chat emails are turned off'; end if;
    if p_kind = 'update' and pref.user_id is not null and not pref.update_emails then v_status := 'skipped'; v_err := 'Update emails are turned off'; end if;
  end if;
  if coalesce(v_email, '') !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then return null; end if;
  -- Never send to example or demo addresses
  if v_status = 'queued' and (v_email ~ '\.(example|test|invalid|localhost)$' or split_part(v_email, '@', 2) in ('example.com', 'example.org', 'example.net')
      or split_part(v_email, '@', 2) = any (coalesce((select email_skip_domains from public.platform_settings where id), '{}'))) then
    v_status := 'skipped'; v_err := 'Demo or example address';
  end if;
  insert into public.email_outbox (to_user, to_email, kind, subject, body_text, ref, status, last_error)
  values (p_user, v_email, p_kind, left(p_subject, 200),
          case when coalesce(v_name, '') <> '' then 'Hello ' || split_part(v_name, ' ', 1) || E',\n\n' else E'Hello,\n\n' end
          || p_body || E'\n\nOpen it here: ' || public.site_link(p_path)
          || E'\n\nPlease reply through the portal so Jaipur Technology can keep track of everything.\nJaipur Technology',
          left(coalesce(p_ref, ''), 40), v_status, v_err)
  returning id into v_id;
  return v_id;
end $$;

-- Email the team's support inbox, if the Superadmin has set one
create or replace function public.notify_team(p_subject text, p_body text, p_ref text default '', p_path text default '/admin') returns void
language plpgsql security definer set search_path = public as $$
declare v text;
begin
  select support_email into v from public.platform_settings where id;
  if coalesce(v, '') <> '' then
    perform public.enqueue_email(null, v, 'always', '[Team] ' || p_subject, p_body, p_ref, p_path);
  end if;
end $$;

-- Who am I to this project? 'team' | 'member' | 'customer' | null
create or replace function public.project_access(p_project uuid) returns text
language sql stable security definer set search_path = public as $$
  select case
    when public.is_team() then 'team'
    when exists (select 1 from public.project_members m join public.profiles p on p.id = m.user_id
                 where m.project_id = p_project and m.user_id = auth.uid() and p.active and p.role = 'provider') then 'member'
    when exists (select 1 from public.projects pr where pr.id = p_project and pr.customer_id = auth.uid()) then 'customer'
  end
$$;

create or replace function public.is_chat_member(p_thread uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.chat_participants where thread_id = p_thread and user_id = auth.uid())
$$;

-- ───────────────────────────── Row Level Security ─────────────────────────────

alter table public.platform_settings enable row level security;
alter table public.projects enable row level security;
alter table public.project_members enable row level security;
alter table public.project_milestones enable row level security;
alter table public.project_updates enable row level security;
alter table public.deliveries enable row level security;
alter table public.customer_services enable row level security;
alter table public.service_events enable row level security;
alter table public.service_checks enable row level security;
alter table public.support_tickets enable row level security;
alter table public.email_outbox enable row level security;
alter table public.email_preferences enable row level security;
alter table public.chat_participants enable row level security;

do $$
declare r record;
begin
  for r in select policyname, tablename from pg_policies
           where schemaname = 'public'
             and tablename in ('platform_settings', 'projects', 'project_members', 'project_milestones', 'project_updates', 'deliveries',
                               'customer_services', 'service_events', 'service_checks', 'support_tickets', 'email_outbox',
                               'email_preferences', 'chat_participants', 'chat_threads', 'chat_messages') loop
    execute format('drop policy %I on public.%I', r.policyname, r.tablename);
  end loop;
end $$;

-- Company settings are read through public_settings() and get_settings()
create policy "team reads settings" on public.platform_settings for select using (public.is_team());

create policy "project customer, members or team" on public.projects for select
  using (public.project_access(id) is not null);
create policy "members of visible projects" on public.project_members for select
  using (public.project_access(project_id) is not null);
create policy "milestones of visible projects" on public.project_milestones for select
  using (public.project_access(project_id) is not null);
-- Customers never see internal notes
create policy "updates of visible projects" on public.project_updates for select
  using (public.project_access(project_id) in ('team', 'member') or (visibility = 'customer' and public.project_access(project_id) = 'customer'));

create policy "customer, shipper or team" on public.deliveries for select
  using (customer_id = auth.uid() or shipper_id = auth.uid() or public.is_team());

create policy "customer, provider or team" on public.customer_services for select
  using (customer_id = auth.uid() or provider_id = auth.uid() or public.is_team());
create policy "events of visible services" on public.service_events for select
  using (exists (select 1 from public.customer_services s where s.id = service_id
                 and (s.customer_id = auth.uid() or s.provider_id = auth.uid() or public.is_team())));
create policy "team reads checks" on public.service_checks for select using (public.is_team());

create policy "opener, assignee or team" on public.support_tickets for select
  using (opener_id = auth.uid() or assigned_to = auth.uid() or public.is_team());

create policy "team reads email log" on public.email_outbox for select using (public.is_team());
create policy "own email preferences" on public.email_preferences for select using (user_id = auth.uid() or public.is_team());

-- Rules R2.4: participants see their threads; the team sees every thread
create policy "participants or team" on public.chat_threads for select
  using (public.is_team() or public.is_chat_member(id));
create policy "messages in my threads" on public.chat_messages for select
  using (public.is_team() or public.is_chat_member(thread_id));
create policy "participants of my threads" on public.chat_participants for select
  using (public.is_team() or user_id = auth.uid() or public.is_chat_member(thread_id));

-- ───────────────────────────── Settings ─────────────────────────────

create or replace function public.public_settings() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('companyName', company_name, 'supportEmail', support_email, 'siteUrl', site_url)
  from public.platform_settings where id
$$;

create or replace function public.get_settings() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s public.platform_settings;
begin
  perform public.require_role(array['staff', 'superadmin']);
  select * into s from public.platform_settings where id;
  return jsonb_build_object('companyName', s.company_name, 'siteUrl', s.site_url, 'supportEmail', s.support_email,
    'payBeneficiary', s.pay_beneficiary, 'payUpi', s.pay_upi, 'payAccount', s.pay_account, 'payIfsc', s.pay_ifsc,
    'payGstin', s.pay_gstin, 'payNote', s.pay_note, 'updatedByName', s.updated_by_name, 'updatedAt', s.updated_at);
end $$;

create or replace function public.admin_save_settings(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
  v_site text := rtrim(trim(coalesce(p ->> 'siteUrl', '')), '/');
  v_support text := lower(trim(coalesce(p ->> 'supportEmail', '')));
  v_upi text := trim(coalesce(p ->> 'payUpi', ''));
  v_acc text := regexp_replace(coalesce(p ->> 'payAccount', ''), '\s', '', 'g');
  v_ifsc text := upper(trim(coalesce(p ->> 'payIfsc', '')));
  v_gst text := upper(trim(coalesce(p ->> 'payGstin', '')));
begin
  me := public.require_role(array['superadmin']);
  if v_site <> '' and v_site !~ '^https?://[A-Za-z0-9.-]+(:[0-9]+)?$' then
    raise exception 'Site address looks like https://your-app.vercel.app (no path).' using errcode = '22023';
  end if;
  if v_support <> '' and v_support !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Enter a valid support inbox email.' using errcode = '22023';
  end if;
  if v_upi <> '' and v_upi !~ '^[A-Za-z0-9._-]{2,64}@[A-Za-z][A-Za-z0-9.-]{1,40}$' then
    raise exception 'That UPI ID does not look right (for example name@bank).' using errcode = '22023';
  end if;
  if v_acc <> '' and v_acc !~ '^[0-9]{9,18}$' then raise exception 'Bank account numbers are 9 to 18 digits.' using errcode = '22023'; end if;
  if v_ifsc <> '' and v_ifsc !~ '^[A-Z]{4}0[A-Z0-9]{6}$' then raise exception 'IFSC codes look like HDFC0001245.' using errcode = '22023'; end if;
  if v_gst <> '' and v_gst !~ '^[0-9]{2}[A-Z0-9]{13}$' then raise exception 'GSTIN is 15 characters, like 08AABCJ1234F1Z5.' using errcode = '22023'; end if;
  if (v_acc = '') <> (v_ifsc = '') then
    raise exception 'Enter both the bank account number and the IFSC code, or neither.' using errcode = '22023';
  end if;
  update public.platform_settings set
    company_name = coalesce(nullif(left(trim(p ->> 'companyName'), 120), ''), company_name),
    site_url = left(v_site, 200), support_email = left(v_support, 200),
    pay_beneficiary = left(trim(coalesce(p ->> 'payBeneficiary', '')), 160), pay_upi = v_upi, pay_account = v_acc,
    pay_ifsc = v_ifsc, pay_gstin = v_gst, pay_note = left(trim(coalesce(p ->> 'payNote', '')), 400),
    updated_by_name = me.full_name, updated_at = now()
  where id;
  return public.get_settings();
end $$;

-- Rules R2.2: the buyer of an accepted order pays Jaipur Technology
create or replace function public.order_payment_details(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; m public.market_requests; s public.platform_settings;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into m from public.market_requests where id = p_id and buyer_id = me.id;
  if m.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if m.kind <> 'order' or m.status not in ('accepted', 'fulfilled') then return null; end if;
  select * into s from public.platform_settings where id;
  if s.pay_upi = '' and s.pay_account = '' then return jsonb_build_object('configured', false); end if;
  return jsonb_build_object('configured', true, 'payTo', s.company_name, 'beneficiary', s.pay_beneficiary, 'upiId', s.pay_upi,
                            'accountNumber', s.pay_account, 'ifsc', s.pay_ifsc, 'gstin', s.pay_gstin, 'note', s.pay_note,
                            'reference', m.ref);
end $$;

-- ───────────────────────────── Email ─────────────────────────────

create or replace function public.my_email_preferences() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; p public.email_preferences;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  select * into p from public.email_preferences where user_id = me.id;
  return jsonb_build_object('chatEmails', coalesce(p.chat_emails, true), 'updateEmails', coalesce(p.update_emails, true));
end $$;

create or replace function public.save_email_preferences(p_chat boolean, p_updates boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  insert into public.email_preferences (user_id, chat_emails, update_emails, updated_at)
  values (me.id, coalesce(p_chat, true), coalesce(p_updates, true), now())
  on conflict (user_id) do update set chat_emails = excluded.chat_emails, update_emails = excluded.update_emails, updated_at = now();
  return public.my_email_preferences();
end $$;

create or replace function public.admin_email_log(p_status text default 'all', p_limit int default 100) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'counts', (select coalesce(jsonb_object_agg(status, n), '{}'::jsonb) from (select status, count(*) n from public.email_outbox group by status) c),
    'emails', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'toEmail', e.to_email, 'kind', e.kind, 'subject', e.subject,
                                   'body', e.body_text, 'ref', e.ref, 'status', e.status, 'attempts', e.attempts, 'lastError', e.last_error,
                                   'createdAt', e.created_at, 'sentAt', e.sent_at) order by e.id desc)
                        from (select * from public.email_outbox where p_status = 'all' or status = p_status
                              order by id desc limit least(greatest(coalesce(p_limit, 100), 1), 500)) e), '[]'::jsonb));
end $$;

create or replace function public.admin_retry_email(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  update public.email_outbox set status = 'queued', attempts = 0, next_attempt_at = now(), last_error = ''
  where id = p_id and status in ('failed', 'skipped');
  if not found then raise exception 'Only failed or skipped emails can be sent again.' using errcode = '22023'; end if;
end $$;

create or replace function public.admin_send_test_email(p_to text) returns bigint
language plpgsql security definer set search_path = public as $$
declare v bigint;
begin
  perform public.require_role(array['superadmin']);
  if coalesce(p_to, '') !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Enter a valid email.' using errcode = '22023'; end if;
  v := public.enqueue_email(null, p_to, 'always', 'Test email from Jaipur Technology',
                            'This is a test. If you can read it, the portal can send email.', 'TEST', '/admin');
  return v;
end $$;

-- Server side (api/email/flush.js, service role only): take a batch to send
create or replace function public.email_claim_batch(p_limit int default 20) returns setof public.email_outbox
language plpgsql security definer set search_path = public as $$
begin
  -- Anything stuck in "sending" for 10 minutes goes back to the queue
  update public.email_outbox set status = 'queued' where status = 'sending' and claimed_at < now() - interval '10 minutes';
  return query
  update public.email_outbox e set status = 'sending', attempts = e.attempts + 1, claimed_at = now()
  where e.id in (select id from public.email_outbox where status = 'queued' and next_attempt_at <= now()
                 order by id limit least(greatest(coalesce(p_limit, 20), 1), 100) for update skip locked)
  returning e.*;
end $$;

-- Rules R7.1: retry failed sends up to 5 times with growing gaps
create or replace function public.email_mark_result(p_id bigint, p_ok boolean, p_provider_id text default '', p_error text default '') returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_ok then
    update public.email_outbox set status = 'sent', sent_at = now(), provider_id = left(coalesce(p_provider_id, ''), 120), last_error = ''
    where id = p_id;
  else
    update public.email_outbox set
      status = case when attempts >= 5 then 'failed' else 'queued' end,
      next_attempt_at = now() + (power(2, attempts) * interval '1 minute'),
      last_error = left(coalesce(p_error, 'Unknown error'), 500)
    where id = p_id;
  end if;
end $$;

-- ───────────────────────────── Chat ─────────────────────────────

create or replace function public.chat_add(p_thread uuid, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into public.chat_participants (thread_id, user_id, side)
  select p_thread, p.id, public.side_of(p.role) from public.profiles p where p.id = p_user
  on conflict do nothing;
end $$;

-- Keep the people in an order, project, loan or ticket thread in step with who
-- is working on it (Rules R2.4)
create or replace function public.chat_sync(p_thread uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t public.chat_threads; v_need uuid[] := '{}';
begin
  select * into t from public.chat_threads where id = p_thread;
  if t.kind = 'order' then
    select array_remove(array[m.buyer_id, case when m.forwarded_at is not null and m.status not in ('declined', 'cancelled') or m.status = 'fulfilled' then m.seller_id end], null)
      into v_need from public.market_requests m where m.id = t.order_id;
  elsif t.kind = 'project' then
    select array_agg(x) into v_need from (
      select customer_id x from public.projects where id = t.project_id
      union select user_id from public.project_members where project_id = t.project_id) s;
  elsif t.kind = 'loan' then
    select array_agg(x) into v_need from (
      select l.user_id x from public.loan_requests l where l.id = t.loan_id
      union select p.id from public.loan_requests l join public.profiles p on p.bank_id = l.bank_id and p.role = 'partner' and p.active
            where l.id = t.loan_id and l.status in ('routed', 'term_sheet_issued', 'approved', 'declined')) s;
  elsif t.kind = 'ticket' then
    select array_remove(array[k.opener_id, k.assigned_to], null) into v_need from public.support_tickets k where k.id = t.ticket_id;
  else
    return;
  end if;
  v_need := coalesce(v_need, '{}');
  perform public.chat_add(p_thread, u) from unnest(v_need) u;
  -- Partners who are no longer on the work leave the thread
  delete from public.chat_participants
  where thread_id = p_thread and side in ('provider', 'bank') and not (user_id = any (v_need));
end $$;

create or replace function public.chat_system_message(p_thread uuid, p_body text) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, is_system)
  values (p_thread, null, 'Jaipur Technology', left(p_body, 4000), true);
  update public.chat_threads set last_message_at = now() where id = p_thread;
end $$;

-- Find or create the thread for a piece of work
create or replace function public.chat_thread_for(p_kind text, p_id uuid, p_title text, p_starter uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid;
begin
  select id into v from public.chat_threads where kind = p_kind and case p_kind
    when 'order' then order_id = p_id when 'project' then project_id = p_id when 'loan' then loan_id = p_id when 'ticket' then ticket_id = p_id end;
  if v is null then
    insert into public.chat_threads (starter_id, kind, title, topic, order_id, project_id, loan_id, ticket_id)
    values (p_starter, p_kind, left(p_title, 160), left(p_title, 160),
            case when p_kind = 'order' then p_id end, case when p_kind = 'project' then p_id end,
            case when p_kind = 'loan' then p_id end, case when p_kind = 'ticket' then p_id end)
    on conflict do nothing
    returning id into v;
    if v is null then
      select id into v from public.chat_threads where kind = p_kind and case p_kind
        when 'order' then order_id = p_id when 'project' then project_id = p_id when 'loan' then loan_id = p_id when 'ticket' then ticket_id = p_id end;
    end if;
  end if;
  perform public.chat_sync(v);
  return v;
end $$;

-- A customer's question about a listing goes to Jaipur Technology, not the provider
create or replace function public.open_listing_chat(p_listing_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.listings; v uuid;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into l from public.listings where id = p_listing_id
    and active and not hidden_by_admin and (by_platform or public.seller_approved(owner_id, kind));
  if l.id is null then raise exception 'This offering is no longer available.' using errcode = 'P0002'; end if;
  select id into v from public.chat_threads where kind = 'listing' and starter_id = me.id and listing_id = l.id order by created_at limit 1;
  if v is null then
    insert into public.chat_threads (starter_id, kind, listing_id, title, topic)
    values (me.id, 'listing', l.id, left('Question about ' || l.title, 160), left(l.title, 160)) returning id into v;
    perform public.chat_add(v, me.id);
    perform public.chat_system_message(v, 'Ask Jaipur Technology anything about ' || l.title || '. We check with the provider and answer here.');
  end if;
  return v;
end $$;

-- Anyone outside the team can message Jaipur Technology
create or replace function public.open_support_chat() returns uuid
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v uuid;
begin
  me := public.require_role(array['customer', 'provider', 'partner']);
  select id into v from public.chat_threads where kind = 'direct' and starter_id = me.id order by created_at limit 1;
  if v is null then
    insert into public.chat_threads (starter_id, kind, title, topic) values (me.id, 'direct', 'Jaipur Technology', 'Jaipur Technology')
    returning id into v;
  end if;
  perform public.chat_add(v, me.id);
  return v;
end $$;

-- Only the team starts a direct thread with someone (Rules R2.4)
create or replace function public.team_open_direct_chat(p_user uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare me public.profiles; u public.profiles; v uuid;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into u from public.profiles where id = p_user and active;
  if u.id is null or u.role in ('staff', 'superadmin') then raise exception 'That person cannot be reached here.' using errcode = 'P0002'; end if;
  select id into v from public.chat_threads where kind = 'direct' and starter_id = u.id order by created_at limit 1;
  if v is null then
    insert into public.chat_threads (starter_id, kind, title, topic) values (u.id, 'direct', 'Jaipur Technology', 'Jaipur Technology')
    returning id into v;
  end if;
  perform public.chat_add(v, u.id);
  perform public.chat_add(v, me.id);
  return v;
end $$;

create or replace function public.open_order_chat(p_order uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.market_requests;
begin
  me := public.require_role(array['customer', 'provider', 'staff', 'superadmin']);
  select * into m from public.market_requests where id = p_order
    and (buyer_id = me.id or (seller_id = me.id and forwarded_at is not null) or me.role in ('staff', 'superadmin'));
  if m.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  return public.chat_thread_for('order', m.id, m.ref || ' · ' || m.listing_title, m.buyer_id);
end $$;

create or replace function public.open_project_chat(p_project uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare me public.profiles; p public.projects;
begin
  me := public.require_role(array['customer', 'provider', 'staff', 'superadmin']);
  if public.project_access(p_project) is null then raise exception 'Project not found.' using errcode = 'P0002'; end if;
  select * into p from public.projects where id = p_project;
  return public.chat_thread_for('project', p.id, p.ref || ' · ' || p.title, p.customer_id);
end $$;

create or replace function public.open_loan_chat(p_loan uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare me public.profiles; l public.loan_requests;
begin
  me := public.require_role(array['customer', 'partner', 'staff', 'superadmin']);
  select * into l from public.loan_requests where id = p_loan and (
    user_id = me.id or me.role in ('staff', 'superadmin')
    or (me.role = 'partner' and bank_id = me.bank_id and status in ('routed', 'term_sheet_issued', 'approved', 'declined')));
  if l.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  return public.chat_thread_for('loan', l.id, l.ref || ' · ' || l.offer_title, l.user_id);
end $$;

-- The team can bring a partner into a listing or direct thread
create or replace function public.team_add_to_thread(p_thread uuid, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare me public.profiles; u public.profiles; t public.chat_threads;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into t from public.chat_threads where id = p_thread;
  if t.id is null then raise exception 'Chat not found.' using errcode = 'P0002'; end if;
  if t.kind not in ('listing', 'direct') then
    raise exception 'People in order, project, loan and ticket chats follow who is working on it.' using errcode = '22023';
  end if;
  select * into u from public.profiles where id = p_user and active;
  if u.id is null or u.role not in ('provider', 'partner', 'staff', 'superadmin') then
    raise exception 'Only a provider, bank officer or team member can be added.' using errcode = '22023';
  end if;
  perform public.chat_add(p_thread, u.id);
  perform public.chat_system_message(p_thread, u.full_name || coalesce(' (' || nullif(u.company, '') || ')', '') || ' joined the conversation.');
end $$;

create or replace function public.chat_message_json(m public.chat_messages) returns jsonb
language sql stable as $$
  select jsonb_build_object('id', m.id, 'senderId', m.sender_id, 'senderName', m.sender_name, 'body', m.body,
                            'masked', m.masked, 'system', m.is_system, 'createdAt', m.created_at)
$$;

-- Rules R6.2, R2.3, R6.4
create or replace function public.send_chat(p_thread uuid, p_body text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; t public.chat_threads; msg public.chat_messages; v_team boolean; v_body text; v_masked boolean := false;
  k public.support_tickets; r record; v_title text;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  select * into t from public.chat_threads where id = p_thread;
  if t.id is null or not (v_team or exists (select 1 from public.chat_participants where thread_id = t.id and user_id = me.id)) then
    raise exception 'Chat not found.' using errcode = 'P0002';
  end if;
  v_body := trim(coalesce(p_body, ''));
  if v_body = '' then raise exception 'Type a message first.' using errcode = '22023'; end if;
  if char_length(v_body) > 4000 then raise exception 'Messages can be up to 4,000 characters.' using errcode = '22023'; end if;
  if (select count(*) from public.chat_messages where sender_id = me.id and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'You are sending messages too fast. Wait a minute and try again.' using errcode = '54000';
  end if;
  if t.kind = 'ticket' then
    select * into k from public.support_tickets where id = t.ticket_id;
    if k.status = 'closed' then raise exception 'This ticket is closed. Reopen it or open a new one.' using errcode = '22023'; end if;
  end if;
  -- Outside parties never swap contact details through chat
  if not v_team and exists (select 1 from public.chat_participants
                            where thread_id = t.id and user_id <> me.id and side <> 'team') then
    v_masked := public.mask_contacts(v_body) <> v_body;
    v_body := public.mask_contacts(v_body);
  end if;
  if v_team then perform public.chat_add(t.id, me.id); end if;
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, masked)
  values (t.id, me.id, case when v_team then me.full_name || ' · Jaipur Technology'
                            else me.full_name || coalesce(' · ' || nullif(me.company, ''), '') end, v_body, v_masked)
  returning * into msg;
  update public.chat_threads set last_message_at = now() where id = t.id;
  update public.chat_participants set last_read_at = now() where thread_id = t.id and user_id = me.id;
  v_title := coalesce(nullif(t.title, ''), 'your conversation');

  -- Ticket bookkeeping: first response time and status
  if t.kind = 'ticket' and k.id is not null then
    if (v_team or me.id = k.assigned_to) and me.id <> k.opener_id then
      update public.support_tickets set first_response_at = coalesce(first_response_at, now()),
        status = case when status = 'open' then 'in_progress' else status end, updated_at = now()
      where id = k.id;
    elsif me.id = k.opener_id then
      update public.support_tickets set status = case when status in ('waiting_on_user', 'resolved') then 'in_progress' else status end,
        resolved_at = case when status = 'resolved' then null else resolved_at end, updated_at = now()
      where id = k.id;
      if t.last_team_email_at is null or t.last_team_email_at < now() - interval '30 minutes' then
        perform public.notify_team('Reply on ' || k.ref || ': ' || k.subject, me.full_name || ' wrote: ' || left(v_body, 500), k.ref, '/admin');
        update public.chat_threads set last_team_email_at = now() where id = t.id;
      end if;
    end if;
  elsif t.kind = 'direct' and not v_team and (t.last_team_email_at is null or t.last_team_email_at < now() - interval '30 minutes') then
    perform public.notify_team('Message from ' || me.full_name, me.full_name || coalesce(' (' || nullif(me.company, '') || ')', '') || ' wrote: ' || left(v_body, 500), '', '/admin');
    update public.chat_threads set last_team_email_at = now() where id = t.id;
  end if;

  -- Rules R6.4: one email per thread every 30 minutes to people who have not read it
  for r in select cp.user_id from public.chat_participants cp
           where cp.thread_id = t.id and cp.user_id <> me.id and cp.side <> 'team'
             and (cp.last_emailed_at is null or cp.last_emailed_at < now() - interval '30 minutes') loop
    perform public.enqueue_email(r.user_id, null, 'chat', 'New message: ' || v_title,
      (case when v_team then 'Jaipur Technology' else me.full_name end) || ' sent you a message about ' || v_title || '.', '', '/messages');
    update public.chat_participants set last_emailed_at = now() where thread_id = t.id and user_id = r.user_id;
  end loop;
  return public.chat_message_json(msg);
end $$;

create or replace function public.mark_chat_read(p_thread uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.chat_participants set last_read_at = now(), last_emailed_at = null where thread_id = p_thread and user_id = auth.uid();
end $$;

create or replace function public.thread_json(t public.chat_threads, p_me uuid, p_team boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', t.id, 'kind', t.kind, 'title', coalesce(nullif(t.title, ''), t.topic), 'listingId', t.listing_id,
    'orderId', t.order_id, 'projectId', t.project_id, 'loanId', t.loan_id, 'ticketId', t.ticket_id,
    'lastMessageAt', t.last_message_at,
    'lastMessage', (select jsonb_build_object('senderName', m.sender_name, 'body', left(m.body, 140), 'createdAt', m.created_at)
                    from public.chat_messages m where m.thread_id = t.id order by m.id desc limit 1),
    'participants', coalesce((select jsonb_agg(public.party_json(cp.user_id) || jsonb_build_object('side', cp.side) order by cp.joined_at)
                              from public.chat_participants cp where cp.thread_id = t.id), '[]'::jsonb),
    'unread', case
      when exists (select 1 from public.chat_participants cp where cp.thread_id = t.id and cp.user_id = p_me and cp.side <> 'team') then
        (select count(*) from public.chat_messages m join public.chat_participants cp on cp.thread_id = m.thread_id and cp.user_id = p_me
         where m.thread_id = t.id and m.created_at > cp.last_read_at and m.sender_id is distinct from p_me)
      else 0 end,
    -- For the team: the outside party wrote last, so it needs a reply
    'awaitingTeam', p_team and coalesce((select not exists (select 1 from public.profiles sp where sp.id = m.sender_id and sp.role in ('staff', 'superadmin')) and not m.is_system
                                         from public.chat_messages m where m.thread_id = t.id order by m.id desc limit 1), false))
$$;

create or replace function public.my_chats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; v_team boolean;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  return coalesce((
    select jsonb_agg(public.thread_json(t, me.id, v_team) order by t.last_message_at desc)
    from (select * from public.chat_threads t
          where v_team or exists (select 1 from public.chat_participants cp where cp.thread_id = t.id and cp.user_id = me.id)
          order by t.last_message_at desc limit 300) t
  ), '[]'::jsonb);
end $$;

create or replace function public.chat_unread_total() returns int
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  if me.role in ('staff', 'superadmin') then
    return (select count(*) from public.chat_threads t
            where (select not exists (select 1 from public.profiles sp where sp.id = m.sender_id and sp.role in ('staff', 'superadmin')) and not m.is_system
                   from public.chat_messages m where m.thread_id = t.id order by m.id desc limit 1));
  end if;
  return (select count(*) from public.chat_messages m join public.chat_participants cp on cp.thread_id = m.thread_id and cp.user_id = me.id
          where m.created_at > cp.last_read_at and m.sender_id is distinct from me.id);
end $$;

drop function if exists public.chat_history(uuid);
create or replace function public.chat_history(p_thread uuid, p_after bigint default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; t public.chat_threads; v_team boolean; v_closed boolean := false;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  select * into t from public.chat_threads where id = p_thread;
  if t.id is null or not (v_team or exists (select 1 from public.chat_participants where thread_id = t.id and user_id = me.id)) then
    raise exception 'Chat not found.' using errcode = 'P0002';
  end if;
  if t.kind = 'ticket' then select status = 'closed' into v_closed from public.support_tickets where id = t.ticket_id; end if;
  return public.thread_json(t, me.id, v_team) || jsonb_build_object(
    'canSend', not coalesce(v_closed, false),
    'messages', coalesce((select jsonb_agg(public.chat_message_json(m) order by m.id)
                          from (select * from public.chat_messages where thread_id = t.id and (p_after is null or id > p_after)
                                order by id desc limit 200) m), '[]'::jsonb));
end $$;

-- ───────────────────────────── Projects ─────────────────────────────

create or replace function public.project_json(p public.projects, p_view text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', p.id, 'ref', p.ref, 'pillar', p.pillar, 'title', p.title, 'summary', p.summary, 'status', p.status,
    'progress', coalesce(p.progress_override,
      (select case when count(*) = 0 then case p.status when 'completed' then 100 else 0 end
                   else round(100.0 * count(*) filter (where status = 'done') / count(*)) end
       from public.project_milestones where project_id = p.id)),
    'progressOverride', p.progress_override, 'valueText', p.value_text, 'startOn', p.start_on, 'dueOn', p.due_on,
    'goal', case when p.goal_metric <> '' then jsonb_build_object('metric', p.goal_metric, 'target', p.goal_target, 'current', p.goal_current) end,
    'sourceRef', p.source_ref, 'completedAt', p.completed_at, 'createdAt', p.created_at, 'updatedAt', p.updated_at,
    'customer', case when p_view = 'team' then public.user_json(p.customer_id) else public.party_json(p.customer_id) end,
    'members', coalesce((select jsonb_agg(public.party_json(m.user_id) || jsonb_build_object('roleLabel', m.role_label)
                                 || case when p_view = 'team' or (p_view = 'member' and m.user_id = auth.uid()) then jsonb_build_object('payoutStatus', m.payout_status) else '{}'::jsonb end
                                 order by m.added_at)
                         from public.project_members m where m.project_id = p.id), '[]'::jsonb),
    'milestones', coalesce((select jsonb_agg(jsonb_build_object('id', ms.id, 'title', ms.title, 'dueOn', ms.due_on, 'status', ms.status,
                                                                 'sort', ms.sort, 'doneAt', ms.done_at) order by ms.sort, ms.created_at)
                            from public.project_milestones ms where ms.project_id = p.id), '[]'::jsonb),
    'updates', coalesce((select jsonb_agg(jsonb_build_object('id', u.id, 'authorName', u.author_name, 'authorSide', u.author_side,
                                                              'body', u.body, 'visibility', u.visibility, 'createdAt', u.created_at) order by u.id desc)
                         from (select * from public.project_updates u where u.project_id = p.id
                                 and (p_view <> 'customer' or u.visibility = 'customer') order by u.id desc limit 30) u), '[]'::jsonb))
$$;

create or replace function public.project_log(p_project uuid, p_me public.profiles, p_body text, p_visibility text default 'customer') returns void
language sql security definer set search_path = public as $$
  insert into public.project_updates (project_id, author_id, author_name, author_side, body, visibility)
  values (p_project, p_me.id, p_me.full_name, public.side_of(p_me.role), left(p_body, 2000), p_visibility)
$$;

-- Team: create or edit a project. p keys: id, customerId, pillar, title, summary, status, valueText,
-- startOn, dueOn, goalMetric, goalTarget, goalCurrent, progressOverride, sourceRef,
-- milestones [{title, dueOn}] (new projects), members [{userId, roleLabel}]
create or replace function public.team_save_project(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; pr public.projects; c public.profiles; v_status text; v_old text; i int := 0; ms jsonb;
begin
  me := public.require_role(array['staff', 'superadmin']);
  v_status := nullif(p ->> 'status', '');
  if v_status is not null and v_status not in ('planning', 'in_progress', 'on_hold', 'review', 'completed', 'cancelled') then
    raise exception 'Unknown status.' using errcode = '22023';
  end if;
  if coalesce(p ->> 'pillar', 'grow') not in ('grow', 'run', 'visibility', 'finance') then raise exception 'Unknown pillar.' using errcode = '22023'; end if;
  if (nullif(p ->> 'id', '') is null or p ? 'title') and char_length(trim(coalesce(p ->> 'title', ''))) < 3 then
    raise exception 'Enter a project name.' using errcode = '22023';
  end if;
  if nullif(p ->> 'progressOverride', '') is not null and (p ->> 'progressOverride')::int not between 0 and 100 then
    raise exception 'Progress is 0 to 100.' using errcode = '22023';
  end if;
  if nullif(p ->> 'id', '') is null then
    select * into c from public.profiles where id = nullif(p ->> 'customerId', '')::uuid and active;
    if c.id is null or c.role <> 'customer' then raise exception 'Pick the customer this project is for.' using errcode = '22023'; end if;
    v_status := coalesce(v_status, 'planning');
    insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, start_on, due_on,
                                 goal_metric, goal_target, goal_current, progress_override, source_ref, created_by)
    values (public.next_ref('PRJ'), c.id, coalesce(p ->> 'pillar', 'grow'), left(trim(p ->> 'title'), 160), left(coalesce(trim(p ->> 'summary'), ''), 2000),
            v_status, left(coalesce(trim(p ->> 'valueText'), ''), 60), nullif(p ->> 'startOn', '')::date, nullif(p ->> 'dueOn', '')::date,
            left(coalesce(trim(p ->> 'goalMetric'), ''), 80), nullif(p ->> 'goalTarget', '')::numeric, nullif(p ->> 'goalCurrent', '')::numeric,
            nullif(p ->> 'progressOverride', '')::int, left(coalesce(trim(p ->> 'sourceRef'), ''), 40), me.id)
    returning * into pr;
    for ms in select * from jsonb_array_elements(coalesce(p -> 'milestones', '[]'::jsonb)) loop
      if char_length(trim(coalesce(ms ->> 'title', ''))) >= 2 then
        i := i + 1;
        insert into public.project_milestones (project_id, title, due_on, sort)
        values (pr.id, left(trim(ms ->> 'title'), 160), nullif(ms ->> 'dueOn', '')::date, i);
      end if;
    end loop;
    perform public.project_log(pr.id, me, 'Project started by Jaipur Technology' || case when pr.source_ref <> '' then ' from ' || pr.source_ref else '' end || '.');
    -- Close the enquiry it came from
    update public.enquiries set status = 'closed', updated_at = now(),
      history = history || public.history_entry(me.full_name, me.role, 'closed', 'Project ' || pr.ref || ' started')
    where ref = pr.source_ref and user_id = pr.customer_id and status in ('submitted', 'in_review', 'quote_sent', 'gathering_details', 'proposal_sent', 'proposal_declined');
  else
    select * into pr from public.projects where id = (p ->> 'id')::uuid for update;
    if pr.id is null then raise exception 'Project not found.' using errcode = 'P0002'; end if;
    v_old := pr.status;
    v_status := coalesce(v_status, pr.status);
    update public.projects set
      pillar = coalesce(p ->> 'pillar', pillar), title = coalesce(left(nullif(trim(p ->> 'title'), ''), 160), title),
      summary = coalesce(left(p ->> 'summary', 2000), summary), status = v_status,
      value_text = coalesce(left(p ->> 'valueText', 60), value_text),
      start_on = case when p ? 'startOn' then nullif(p ->> 'startOn', '')::date else start_on end,
      due_on = case when p ? 'dueOn' then nullif(p ->> 'dueOn', '')::date else due_on end,
      goal_metric = coalesce(left(p ->> 'goalMetric', 80), goal_metric),
      goal_target = case when p ? 'goalTarget' then nullif(p ->> 'goalTarget', '')::numeric else goal_target end,
      goal_current = case when p ? 'goalCurrent' then nullif(p ->> 'goalCurrent', '')::numeric else goal_current end,
      progress_override = case when p ? 'progressOverride' then nullif(p ->> 'progressOverride', '')::int else progress_override end,
      completed_at = case when v_status = 'completed' and status <> 'completed' then now() when v_status <> 'completed' then null else completed_at end,
      updated_at = now()
    where id = pr.id returning * into pr;
    if v_old <> v_status then
      perform public.project_log(pr.id, me, 'Status changed to ' || public.status_label(v_status) || coalesce('. ' || nullif(trim(p ->> 'note'), ''), '.'));
    end if;
  end if;
  if p ? 'members' then
    perform public.team_set_project_members(pr.id, p -> 'members');
  end if;
  return public.project_json(pr, 'team');
end $$;

create or replace function public.team_set_project_members(p_project uuid, p_members jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m jsonb; u public.profiles; v_keep uuid[] := '{}'; pr public.projects;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into pr from public.projects where id = p_project;
  if pr.id is null then raise exception 'Project not found.' using errcode = 'P0002'; end if;
  for m in select * from jsonb_array_elements(coalesce(p_members, '[]'::jsonb)) loop
    select * into u from public.profiles where id = nullif(m ->> 'userId', '')::uuid and active;
    if u.id is null or u.role <> 'provider' then raise exception 'Only active providers can work on a project.' using errcode = '22023'; end if;
    v_keep := v_keep || u.id;
    insert into public.project_members (project_id, user_id, role_label) values (p_project, u.id, left(coalesce(trim(m ->> 'roleLabel'), ''), 80))
    on conflict (project_id, user_id) do update set role_label = excluded.role_label;
  end loop;
  delete from public.project_members where project_id = p_project and not (user_id = any (v_keep));
  perform public.chat_sync(t.id) from public.chat_threads t where t.kind = 'project' and t.project_id = p_project;
  return public.project_json(pr, 'team');
end $$;

create or replace function public.save_milestone(p_project uuid, p_id uuid, p_title text, p_due date) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v_access text; pr public.projects;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  v_access := public.project_access(p_project);
  if coalesce(v_access, '') not in ('team', 'member') then raise exception 'Project not found.' using errcode = 'P0002'; end if;
  if char_length(trim(coalesce(p_title, ''))) < 2 then raise exception 'Enter the milestone.' using errcode = '22023'; end if;
  if p_id is null then
    insert into public.project_milestones (project_id, title, due_on, sort)
    values (p_project, left(trim(p_title), 160), p_due, coalesce((select max(sort) from public.project_milestones where project_id = p_project), 0) + 1);
  else
    update public.project_milestones set title = left(trim(p_title), 160), due_on = p_due where id = p_id and project_id = p_project;
    if not found then raise exception 'Milestone not found.' using errcode = 'P0002'; end if;
  end if;
  update public.projects set updated_at = now() where id = p_project returning * into pr;
  return public.project_json(pr, case when v_access = 'team' then 'team' else 'member' end);
end $$;

create or replace function public.delete_milestone(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  delete from public.project_milestones where id = p_id;
  if not found then raise exception 'Milestone not found.' using errcode = 'P0002'; end if;
end $$;

create or replace function public.set_milestone_status(p_id uuid, p_status text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; ms public.project_milestones; v_access text; pr public.projects;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  select * into ms from public.project_milestones where id = p_id;
  if ms.id is null then raise exception 'Milestone not found.' using errcode = 'P0002'; end if;
  v_access := public.project_access(ms.project_id);
  if coalesce(v_access, '') not in ('team', 'member') then raise exception 'Milestone not found.' using errcode = 'P0002'; end if;
  if p_status not in ('pending', 'in_progress', 'done') then raise exception 'Unknown status.' using errcode = '22023'; end if;
  select * into pr from public.projects where id = ms.project_id;
  if pr.status in ('completed', 'cancelled') then raise exception 'This project is already %.', pr.status using errcode = '22023'; end if;
  update public.project_milestones set status = p_status, done_at = case when p_status = 'done' then now() end where id = p_id;
  if ms.status <> p_status then
    perform public.project_log(pr.id, me, 'Milestone "' || ms.title || '" is now ' || public.status_label(p_status) || '.');
  end if;
  update public.projects set updated_at = now(), status = case when status = 'planning' and p_status <> 'pending' then 'in_progress' else status end
  where id = pr.id returning * into pr;
  return public.project_json(pr, case when v_access = 'team' then 'team' else 'member' end);
end $$;

-- Updates and comments. Customers always post for everyone to see.
create or replace function public.post_project_update(p_project uuid, p_body text, p_visibility text default 'customer') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v_access text; pr public.projects; v_vis text;
begin
  me := public.require_role(array['customer', 'provider', 'staff', 'superadmin']);
  v_access := public.project_access(p_project);
  if v_access is null then raise exception 'Project not found.' using errcode = 'P0002'; end if;
  if char_length(trim(coalesce(p_body, ''))) = 0 then raise exception 'Write the update first.' using errcode = '22023'; end if;
  v_vis := case when v_access = 'customer' then 'customer' when p_visibility = 'internal' then 'internal' else 'customer' end;
  perform public.project_log(p_project, me,
    case when v_access = 'customer' then trim(p_body) when v_access = 'member' then public.mask_contacts(trim(p_body)) else trim(p_body) end, v_vis);
  update public.projects set updated_at = now() where id = p_project returning * into pr;
  if v_vis = 'customer' and v_access <> 'customer' then
    perform public.enqueue_email(pr.customer_id, null, 'update', 'Update on ' || pr.ref || ': ' || pr.title, left(trim(p_body), 800), pr.ref, '/dashboard');
  end if;
  return public.project_json(pr, case v_access when 'team' then 'team' when 'member' then 'member' else 'customer' end);
end $$;

-- Provider members move work along: start, put on hold, send for review, report progress or goal value
create or replace function public.member_update_project(p_project uuid, p_status text, p_progress int default null, p_goal_current numeric default null, p_note text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; pr public.projects; v_access text;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  v_access := public.project_access(p_project);
  if coalesce(v_access, '') not in ('team', 'member') then raise exception 'Project not found.' using errcode = 'P0002'; end if;
  select * into pr from public.projects where id = p_project for update;
  if pr.status in ('completed', 'cancelled') then raise exception 'This project is already %.', pr.status using errcode = '22023'; end if;
  if p_status is not null and p_status <> pr.status and not (
       (pr.status in ('planning', 'on_hold') and p_status = 'in_progress')
    or (pr.status = 'in_progress' and p_status in ('on_hold', 'review'))) then
    raise exception 'A project that is % cannot move to %.', public.status_label(pr.status), public.status_label(p_status) using errcode = '22023';
  end if;
  if p_progress is not null and p_progress not between 0 and 100 then raise exception 'Progress is 0 to 100.' using errcode = '22023'; end if;
  update public.projects set status = coalesce(p_status, status), progress_override = coalesce(p_progress, progress_override),
    goal_current = coalesce(p_goal_current, goal_current), updated_at = now()
  where id = pr.id returning * into pr;
  perform public.project_log(pr.id, me, concat_ws(' ',
    case when p_status is not null then 'Status: ' || public.status_label(p_status) || '.' end,
    case when p_progress is not null then 'Progress: ' || p_progress || '%.' end,
    case when p_goal_current is not null and pr.goal_metric <> '' then pr.goal_metric || ': ' || p_goal_current || coalesce(' of ' || pr.goal_target, '') || '.' end,
    nullif(public.mask_contacts(trim(coalesce(p_note, ''))), '')));
  return public.project_json(pr, case when v_access = 'team' then 'team' else 'member' end);
end $$;

-- Customer at review: accept the work, or ask for changes
create or replace function public.customer_project_decision(p_project uuid, p_decision text, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; pr public.projects;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into pr from public.projects where id = p_project and customer_id = me.id for update;
  if pr.id is null then raise exception 'Project not found.' using errcode = 'P0002'; end if;
  if pr.status <> 'review' then raise exception 'You can accept the work once it is ready for review.' using errcode = '22023'; end if;
  if p_decision = 'accept' then
    update public.projects set status = 'completed', completed_at = now(), updated_at = now() where id = pr.id returning * into pr;
    update public.project_members set payout_status = 'pending' where project_id = pr.id and payout_status = 'not_due';
    perform public.project_log(pr.id, me, 'Accepted by the customer.' || coalesce(' ' || nullif(trim(p_note), ''), ''));
  elsif p_decision = 'changes' then
    if coalesce(trim(p_note), '') = '' then raise exception 'Tell us what needs to change.' using errcode = '22023'; end if;
    update public.projects set status = 'in_progress', updated_at = now() where id = pr.id returning * into pr;
    perform public.project_log(pr.id, me, 'Changes requested: ' || trim(p_note));
  else
    raise exception 'Unknown decision.' using errcode = '22023';
  end if;
  return public.project_json(pr, 'customer');
end $$;

create or replace function public.my_projects() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  return coalesce((select jsonb_agg(public.project_json(p, 'customer') order by p.updated_at desc)
                   from public.projects p where p.customer_id = me.id), '[]'::jsonb);
end $$;

create or replace function public.provider_projects() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider']);
  return coalesce((select jsonb_agg(public.project_json(p, 'member') order by p.updated_at desc)
                   from public.projects p where exists (select 1 from public.project_members m where m.project_id = p.id and m.user_id = me.id)), '[]'::jsonb);
end $$;

create or replace function public.admin_projects() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.project_json(p, 'team') order by (p.status in ('completed', 'cancelled')), p.updated_at desc)
                   from public.projects p), '[]'::jsonb);
end $$;

-- Rules R2.2: Jaipur Technology records when it has paid a partner
create or replace function public.team_set_payout(p_kind text, p_id uuid, p_user uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  if p_status not in ('not_due', 'pending', 'paid') then raise exception 'Unknown payout status.' using errcode = '22023'; end if;
  if p_kind = 'order' then
    update public.market_requests set payout_status = p_status, updated_at = now() where id = p_id and kind = 'order';
  elsif p_kind = 'project' then
    update public.project_members set payout_status = p_status where project_id = p_id and user_id = p_user;
  else
    raise exception 'Unknown item.' using errcode = '22023';
  end if;
  if not found then raise exception 'Not found.' using errcode = 'P0002'; end if;
end $$;

-- ───────────────────────────── Deliveries ─────────────────────────────

create or replace function public.delivery_json(d public.deliveries, p_view text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', d.id, 'ref', d.ref, 'items', d.items, 'status', d.status, 'courier', d.courier, 'trackingNo', d.tracking_no,
    'expectedOn', d.expected_on, 'receivedAt', d.received_at, 'history', d.history, 'createdAt', d.created_at, 'updatedAt', d.updated_at,
    'orderRef', (select ref from public.market_requests where id = d.order_id),
    'projectRef', (select ref from public.projects where id = d.project_id),
    'shipper', case when d.shipper_id is null then jsonb_build_object('name', 'Jaipur Technology', 'company', 'Jaipur Technology', 'side', 'team')
                    else public.party_json(d.shipper_id) end)
  || case when p_view = 'customer' then jsonb_build_object('shipTo', d.ship_to)
          when p_view = 'shipper' then jsonb_build_object('shipTo', d.ship_to, 'customer', public.party_json(d.customer_id))
          else jsonb_build_object('shipTo', d.ship_to, 'customer', public.user_json(d.customer_id), 'shipperId', d.shipper_id, 'orderId', d.order_id, 'projectId', d.project_id) end
$$;

create or replace function public.shipper_allowed(p_shipper uuid, p_order uuid, p_project uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p where p.id = p_shipper and p.active and p.role = 'provider')
    and (exists (select 1 from public.market_requests m where m.id = p_order and m.seller_id = p_shipper)
      or exists (select 1 from public.project_members m where m.project_id = p_project and m.user_id = p_shipper)
      or exists (select 1 from public.provider_profiles pp where pp.user_id = p_shipper and pp.support_scopes && array['delivery', 'hardware']))
$$;

-- Team: start a delivery for an order or a project. p keys: orderId | projectId, items, shipTo,
-- shipperId (optional provider), courier, trackingNo, expectedOn
create or replace function public.team_create_delivery(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.market_requests; pr public.projects; d public.deliveries; v_customer uuid; v_ship text; v_shipper uuid;
begin
  me := public.require_role(array['staff', 'superadmin']);
  if nullif(p ->> 'orderId', '') is not null then
    select * into m from public.market_requests where id = (p ->> 'orderId')::uuid;
    if m.id is null or m.kind <> 'order' or m.status not in ('accepted', 'fulfilled') then
      raise exception 'Deliveries are for accepted orders.' using errcode = '22023';
    end if;
    v_customer := m.buyer_id; v_ship := m.ship_to;
  elsif nullif(p ->> 'projectId', '') is not null then
    select * into pr from public.projects where id = (p ->> 'projectId')::uuid;
    if pr.id is null then raise exception 'Project not found.' using errcode = 'P0002'; end if;
    v_customer := pr.customer_id;
  else
    raise exception 'Pick the order or project this delivery is for.' using errcode = '22023';
  end if;
  v_ship := coalesce(nullif(trim(p ->> 'shipTo'), ''), v_ship, '');
  if char_length(v_ship) < 10 then raise exception 'Enter the delivery address.' using errcode = '22023'; end if;
  if char_length(trim(coalesce(p ->> 'items', ''))) < 2 then raise exception 'List what is being delivered.' using errcode = '22023'; end if;
  v_shipper := nullif(p ->> 'shipperId', '')::uuid;
  if v_shipper is not null and not public.shipper_allowed(v_shipper, m.id, pr.id) then
    raise exception 'That provider cannot ship this. Pick the order''s provider, a project member, or a provider with delivery duties.' using errcode = '22023';
  end if;
  insert into public.deliveries (ref, customer_id, shipper_id, order_id, project_id, items, ship_to, courier, tracking_no, expected_on, history)
  values (public.next_ref('DLV'), v_customer, v_shipper, m.id, pr.id, left(trim(p ->> 'items'), 600), left(v_ship, 400),
          left(coalesce(trim(p ->> 'courier'), ''), 80), left(coalesce(trim(p ->> 'trackingNo'), ''), 80), nullif(p ->> 'expectedOn', '')::date,
          jsonb_build_array(public.history_entry(me.full_name, me.role, 'preparing', 'Delivery set up by Jaipur Technology')))
  returning * into d;
  return public.delivery_json(d, 'team');
end $$;

create or replace function public.team_assign_shipper(p_id uuid, p_shipper uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deliveries;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into d from public.deliveries where id = p_id for update;
  if d.id is null then raise exception 'Delivery not found.' using errcode = 'P0002'; end if;
  if p_shipper is not null and not public.shipper_allowed(p_shipper, d.order_id, d.project_id) then
    raise exception 'That provider cannot ship this.' using errcode = '22023';
  end if;
  update public.deliveries set shipper_id = p_shipper, updated_at = now(),
    history = history || public.history_entry(me.full_name, me.role, status,
      case when p_shipper is null then 'Jaipur Technology ships this itself' else 'Shipping handed to ' || (select coalesce(nullif(company, ''), full_name) from public.profiles where id = p_shipper) end)
  where id = p_id returning * into d;
  return public.delivery_json(d, 'team');
end $$;

-- Team or the shipper moves a delivery forward (Rules R4.1)
create or replace function public.update_delivery(p_id uuid, p_status text, p_courier text default null, p_tracking text default null, p_expected date default null, p_note text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deliveries; v_team boolean; v_order text[] := array['preparing', 'dispatched', 'in_transit', 'out_for_delivery', 'delivered'];
  v_from int; v_to int;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  select * into d from public.deliveries where id = p_id and (v_team or shipper_id = me.id) for update;
  if d.id is null then raise exception 'Delivery not found.' using errcode = 'P0002'; end if;
  if d.status in ('delivered', 'returned') then raise exception 'This delivery is already %.', public.status_label(d.status) using errcode = '22023'; end if;
  v_from := array_position(v_order, d.status); v_to := array_position(v_order, p_status);
  if not (
       (p_status = d.status)
    or (v_to is not null and v_from is not null and v_to > v_from)
    or (p_status in ('failed', 'returned') and d.status <> 'failed' or p_status = 'returned')
    or (d.status = 'failed' and p_status = 'dispatched')) then
    raise exception 'A delivery that is % cannot move to %.', public.status_label(d.status), public.status_label(p_status) using errcode = '22023';
  end if;
  if p_status in ('dispatched', 'in_transit') and coalesce(nullif(trim(p_tracking), ''), d.tracking_no) = '' then
    raise exception 'Add the courier tracking number when it ships.' using errcode = '22023';
  end if;
  if p_status = 'failed' and coalesce(trim(p_note), '') = '' then raise exception 'Say what went wrong.' using errcode = '22023'; end if;
  update public.deliveries set status = p_status,
    courier = coalesce(left(nullif(trim(p_courier), ''), 80), courier),
    tracking_no = coalesce(left(nullif(trim(p_tracking), ''), 80), tracking_no),
    expected_on = coalesce(p_expected, expected_on), updated_at = now(),
    history = history || public.history_entry(me.full_name || case when v_team then '' else coalesce(' (' || nullif(me.company, '') || ')', '') end,
                                              case when v_team then me.role else 'provider' end, p_status, coalesce(public.mask_contacts(nullif(trim(p_note), '')), ''))
  where id = p_id returning * into d;
  return public.delivery_json(d, case when v_team then 'team' else 'shipper' end);
end $$;

create or replace function public.confirm_delivery_received(p_id uuid, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deliveries;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into d from public.deliveries where id = p_id and customer_id = me.id for update;
  if d.id is null then raise exception 'Delivery not found.' using errcode = 'P0002'; end if;
  if d.status <> 'delivered' then raise exception 'You can confirm once it shows as delivered.' using errcode = '22023'; end if;
  if d.received_at is not null then raise exception 'You already confirmed this.' using errcode = '22023'; end if;
  update public.deliveries set received_at = now(), updated_at = now(),
    history = history || public.history_entry(me.full_name, 'customer', 'delivered', coalesce('Receipt confirmed. ' || nullif(trim(p_note), ''), 'Receipt confirmed'))
  where id = p_id returning * into d;
  return public.delivery_json(d, 'customer');
end $$;

create or replace function public.my_deliveries() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  return coalesce((select jsonb_agg(public.delivery_json(d, 'customer') order by d.updated_at desc) from public.deliveries d where d.customer_id = me.id), '[]'::jsonb);
end $$;

create or replace function public.provider_deliveries() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider']);
  return coalesce((select jsonb_agg(public.delivery_json(d, 'shipper') order by (d.status in ('delivered', 'returned')), d.updated_at desc)
                   from public.deliveries d where d.shipper_id = me.id), '[]'::jsonb);
end $$;

create or replace function public.admin_deliveries() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.delivery_json(d, 'team') order by (d.status in ('delivered', 'returned')), d.updated_at desc)
                   from public.deliveries d), '[]'::jsonb);
end $$;

-- ───────────────────────────── Services and health ─────────────────────────────

create or replace function public.service_json(s public.customer_services, p_view text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', s.id, 'ref', s.ref, 'name', s.name, 'plan', s.plan, 'status', s.status, 'health', s.health,
    'monitored', s.monitor_url <> '', 'lastCheckedAt', s.last_checked_at, 'lastChangeAt', s.last_change_at, 'notes', s.notes,
    'createdAt', s.created_at, 'updatedAt', s.updated_at,
    'orderRef', (select ref from public.market_requests where id = s.order_id),
    'uptime30d', (select case when count(*) = 0 then null else round(100.0 * count(*) filter (where ok) / count(*), 2) end
                  from public.service_checks c where c.service_id = s.id and c.created_at > now() - interval '30 days'),
    'provider', case when s.provider_id is null then jsonb_build_object('name', 'Jaipur Technology', 'company', 'Jaipur Technology', 'side', 'team')
                     else public.party_json(s.provider_id) end,
    'events', coalesce((select jsonb_agg(jsonb_build_object('health', e.health, 'note', e.note, 'byName', e.by_name, 'bySide', e.by_side, 'at', e.created_at) order by e.id desc)
                        from (select * from public.service_events e where e.service_id = s.id order by e.id desc limit 10) e), '[]'::jsonb))
  || case when p_view = 'team' then jsonb_build_object('customer', public.user_json(s.customer_id), 'providerId', s.provider_id, 'monitorUrl', s.monitor_url, 'orderId', s.order_id)
          when p_view = 'provider' then jsonb_build_object('customer', public.party_json(s.customer_id), 'monitorUrl', s.monitor_url)
          else '{}'::jsonb end
$$;

-- Rules R4.4: only https on a public host name
create or replace function public.valid_monitor_url(p text) returns boolean
language sql immutable as $$
  select coalesce(p, '') = '' or (
    p ~ '^https://[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}(:[0-9]{2,5})?(/[^\s]*)?$'
    and lower(split_part(split_part(p, '://', 2), '/', 1)) !~ '(^|\.)(localhost|local|internal|lan|home|corp|intranet)(:[0-9]+)?$')
$$;

-- Team: add or edit a customer's service. p keys: id, customerId, providerId, orderId, name, plan, status, monitorUrl, notes
create or replace function public.team_save_service(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; s public.customer_services; c public.profiles; v_provider uuid; v_url text := trim(coalesce(p ->> 'monitorUrl', ''));
begin
  me := public.require_role(array['staff', 'superadmin']);
  if char_length(trim(coalesce(p ->> 'name', ''))) < 2 then raise exception 'Enter the service name.' using errcode = '22023'; end if;
  if coalesce(p ->> 'status', 'active') not in ('active', 'paused', 'ended') then raise exception 'Unknown status.' using errcode = '22023'; end if;
  if not public.valid_monitor_url(v_url) then
    raise exception 'The uptime check needs an https address on a public host name.' using errcode = '22023';
  end if;
  v_provider := nullif(p ->> 'providerId', '')::uuid;
  if v_provider is not null and not exists (select 1 from public.profiles where id = v_provider and active and role = 'provider') then
    raise exception 'Pick an active provider, or leave it to Jaipur Technology.' using errcode = '22023';
  end if;
  if nullif(p ->> 'id', '') is null then
    select * into c from public.profiles where id = nullif(p ->> 'customerId', '')::uuid and active;
    if c.id is null or c.role <> 'customer' then raise exception 'Pick the customer.' using errcode = '22023'; end if;
    insert into public.customer_services (ref, customer_id, provider_id, order_id, name, plan, status, monitor_url, notes, health)
    values (public.next_ref('SRV'), c.id, v_provider, nullif(p ->> 'orderId', '')::uuid, left(trim(p ->> 'name'), 160),
            left(coalesce(trim(p ->> 'plan'), ''), 120), coalesce(p ->> 'status', 'active'), v_url, left(coalesce(trim(p ->> 'notes'), ''), 600),
            case when v_url <> '' then 'unknown' else 'operational' end)
    returning * into s;
    insert into public.service_events (service_id, health, note, by_name, by_side) values (s.id, s.health, 'Service set up', me.full_name, 'team');
  else
    update public.customer_services set
      name = coalesce(left(nullif(trim(p ->> 'name'), ''), 160), name), plan = coalesce(left(p ->> 'plan', 120), plan),
      status = coalesce(p ->> 'status', status), provider_id = case when p ? 'providerId' then v_provider else provider_id end,
      monitor_url = v_url, notes = coalesce(left(p ->> 'notes', 600), notes), updated_at = now()
    where id = (p ->> 'id')::uuid returning * into s;
    if s.id is null then raise exception 'Service not found.' using errcode = 'P0002'; end if;
  end if;
  return public.service_json(s, 'team');
end $$;

-- Internal: change health, log it, tell the customer when it goes down or comes back
create or replace function public.service_set_health(p_id uuid, p_health text, p_note text, p_by text, p_side text) returns public.customer_services
language plpgsql security definer set search_path = public as $$
declare s public.customer_services; v_old text;
begin
  select * into s from public.customer_services where id = p_id for update;
  v_old := s.health;
  if v_old = p_health then
    return s;
  end if;
  update public.customer_services set health = p_health, last_change_at = now(), updated_at = now() where id = p_id returning * into s;
  insert into public.service_events (service_id, health, note, by_name, by_side) values (p_id, p_health, left(coalesce(p_note, ''), 600), p_by, p_side);
  if p_health = 'down' then
    perform public.enqueue_email(s.customer_id, null, 'always', s.name || ' is down', s.name || ' (' || s.ref || ') stopped responding. Jaipur Technology is on it.' || coalesce(' ' || nullif(p_note, ''), ''), s.ref);
    perform public.notify_team(s.ref || ' ' || s.name || ' is down', coalesce(nullif(p_note, ''), 'Reported down by ' || p_by), s.ref);
  elsif v_old in ('down', 'degraded') and p_health = 'operational' then
    perform public.enqueue_email(s.customer_id, null, 'update', s.name || ' is working again', s.name || ' (' || s.ref || ') is working normally again.', s.ref);
  end if;
  return s;
end $$;

create or replace function public.update_service_health(p_id uuid, p_health text, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; s public.customer_services; v_team boolean;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  if p_health not in ('operational', 'degraded', 'down', 'maintenance') then raise exception 'Unknown health.' using errcode = '22023'; end if;
  select * into s from public.customer_services where id = p_id and (v_team or provider_id = me.id);
  if s.id is null then raise exception 'Service not found.' using errcode = 'P0002'; end if;
  if p_health <> 'operational' and coalesce(trim(p_note), '') = '' then raise exception 'Add a short note for the customer.' using errcode = '22023'; end if;
  s := public.service_set_health(p_id, p_health, public.mask_contacts(trim(coalesce(p_note, ''))),
                                 me.full_name || case when v_team then ' · Jaipur Technology' else coalesce(' · ' || nullif(me.company, ''), '') end,
                                 case when v_team then 'team' else 'provider' end);
  return public.service_json(s, case when v_team then 'team' else 'provider' end);
end $$;

create or replace function public.my_services() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  return coalesce((select jsonb_agg(public.service_json(s, 'customer') order by (s.status = 'ended'), s.name) from public.customer_services s where s.customer_id = me.id), '[]'::jsonb);
end $$;

create or replace function public.provider_services() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider']);
  return coalesce((select jsonb_agg(public.service_json(s, 'provider') order by (s.health = 'operational'), s.name) from public.customer_services s where s.provider_id = me.id), '[]'::jsonb);
end $$;

create or replace function public.admin_services() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.service_json(s, 'team') order by (s.health = 'operational'), s.name) from public.customer_services s), '[]'::jsonb);
end $$;

-- Server side (api/health/check.js, service role only)
create or replace function public.monitor_targets() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'url', monitor_url)), '[]'::jsonb)
  from public.customer_services where status = 'active' and monitor_url <> '' and public.valid_monitor_url(monitor_url)
$$;

create or replace function public.record_monitor_result(p_id uuid, p_ok boolean, p_status_code int, p_ms int, p_error text default '') returns void
language plpgsql security definer set search_path = public as $$
declare s public.customer_services; v_recent int;
begin
  select * into s from public.customer_services where id = p_id;
  if s.id is null then return; end if;
  insert into public.service_checks (service_id, ok, status_code, ms) values (p_id, p_ok, p_status_code, p_ms);
  delete from public.service_checks where service_id = p_id and created_at < now() - interval '30 days';
  update public.customer_services set last_checked_at = now() where id = p_id;
  if p_ok then
    if s.health in ('down', 'unknown') then
      perform public.service_set_health(p_id, 'operational', 'Uptime check passed', 'Uptime monitor', 'monitor');
    end if;
  else
    -- Two failed checks in a row before calling it down
    select count(*) into v_recent from (select ok from public.service_checks where service_id = p_id order by id desc limit 2) c where not ok;
    if v_recent >= 2 and s.health not in ('down', 'maintenance') then
      perform public.service_set_health(p_id, 'down',
        'Uptime check failed' || coalesce(' (' || p_status_code || ')', '') || coalesce(': ' || nullif(left(p_error, 200), ''), ''), 'Uptime monitor', 'monitor');
    end if;
  end if;
end $$;

-- ───────────────────────────── Support tickets ─────────────────────────────

create or replace function public.ticket_json(k public.support_tickets, p_view text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', k.id, 'ref', k.ref, 'category', k.category, 'relatedRef', k.related_ref, 'subject', k.subject, 'priority', k.priority,
    'status', k.status, 'openerSide', k.opener_side, 'firstResponseDue', k.first_response_due, 'firstResponseAt', k.first_response_at,
    'resolvedAt', k.resolved_at, 'closedAt', k.closed_at, 'history', k.history, 'createdAt', k.created_at, 'updatedAt', k.updated_at,
    'overdue', k.first_response_at is null and k.status not in ('resolved', 'closed') and now() > k.first_response_due,
    'threadId', (select id from public.chat_threads t where t.kind = 'ticket' and t.ticket_id = k.id),
    'assignee', case when k.assigned_to is null then null
                     when p_view = 'team' then public.user_json(k.assigned_to) || jsonb_build_object('role', (select role from public.profiles where id = k.assigned_to))
                     else public.party_json(k.assigned_to) end,
    'canReopen', k.status = 'resolved' and k.resolved_at > now() - interval '7 days')
  || case when p_view = 'team' then jsonb_build_object('opener', public.user_json(k.opener_id), 'assignedTo', k.assigned_to)
          when p_view = 'assignee' then jsonb_build_object('opener', public.party_json(k.opener_id))
          else '{}'::jsonb end
$$;

-- Rules R5.1, R5.2, R5.4
create or replace function public.open_ticket(p_category text, p_subject text, p_body text, p_priority text default 'normal', p_related_ref text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; k public.support_tickets; v_thread uuid; v_due interval;
begin
  me := public.require_role(array['customer', 'provider', 'partner']);
  if p_category not in ('account', 'order', 'project', 'delivery', 'hardware', 'software', 'service', 'finance', 'visibility', 'billing', 'other') then
    raise exception 'Pick what the ticket is about.' using errcode = '22023';
  end if;
  if coalesce(p_priority, 'normal') not in ('low', 'normal', 'high', 'urgent') then raise exception 'Unknown priority.' using errcode = '22023'; end if;
  if char_length(trim(coalesce(p_subject, ''))) < 4 then raise exception 'Give the ticket a short subject.' using errcode = '22023'; end if;
  if char_length(trim(coalesce(p_body, ''))) < 10 then raise exception 'Describe the problem in a sentence or two.' using errcode = '22023'; end if;
  if (select count(*) from public.support_tickets where opener_id = me.id and status not in ('resolved', 'closed')) >= 10 then
    raise exception 'You have 10 open tickets. Close one, or add to an open ticket.' using errcode = '54000';
  end if;
  v_due := case coalesce(p_priority, 'normal') when 'urgent' then interval '2 hours' when 'high' then interval '8 hours'
                                               when 'normal' then interval '24 hours' else interval '72 hours' end;
  insert into public.support_tickets (ref, opener_id, opener_side, category, related_ref, subject, priority, first_response_due, history)
  values (public.next_ref('SUP'), me.id, public.side_of(me.role), p_category, left(upper(trim(coalesce(p_related_ref, ''))), 40),
          left(trim(p_subject), 160), coalesce(p_priority, 'normal'), now() + v_due,
          jsonb_build_array(public.history_entry(me.full_name, me.role, 'open', 'Ticket opened')))
  returning * into k;
  v_thread := public.chat_thread_for('ticket', k.id, k.ref || ' · ' || k.subject, me.id);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body)
  values (v_thread, me.id, me.full_name || coalesce(' · ' || nullif(me.company, ''), ''), left(trim(p_body), 4000));
  update public.chat_participants set last_read_at = now() where thread_id = v_thread and user_id = me.id;
  perform public.notify_team('New ' || k.priority || ' ticket ' || k.ref || ': ' || k.subject,
    me.full_name || coalesce(' (' || nullif(me.company, '') || ')', '') || ' wrote: ' || left(trim(p_body), 800), k.ref);
  return public.ticket_json(k, 'opener');
end $$;

create or replace function public.my_tickets() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider', 'partner']);
  return coalesce((select jsonb_agg(public.ticket_json(k, 'opener') order by (k.status in ('resolved', 'closed')), k.updated_at desc)
                   from public.support_tickets k where k.opener_id = me.id), '[]'::jsonb);
end $$;

create or replace function public.assigned_tickets() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.ticket_json(k, 'assignee') order by (k.status in ('resolved', 'closed')), k.first_response_due)
                   from public.support_tickets k where k.assigned_to = me.id), '[]'::jsonb);
end $$;

create or replace function public.admin_tickets(p_filter text default 'open') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.ticket_json(k, 'team') order by
                     (k.first_response_at is null and k.status not in ('resolved', 'closed') and now() > k.first_response_due) desc,
                     (k.status in ('resolved', 'closed')), array_position(array['urgent', 'high', 'normal', 'low'], k.priority), k.created_at)
                   from public.support_tickets k
                   where p_filter = 'all' or (p_filter = 'open' and k.status not in ('resolved', 'closed')) or k.status = p_filter), '[]'::jsonb);
end $$;

-- Team: status, priority and who handles it (Rules R5.3). p_assign = null with p_unassign = true clears it.
create or replace function public.team_update_ticket(p_id uuid, p_status text default null, p_priority text default null,
                                                     p_assign uuid default null, p_unassign boolean default false, p_note text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare me public.profiles; k public.support_tickets; u public.profiles; v_scope text;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into k from public.support_tickets where id = p_id for update;
  if k.id is null then raise exception 'Ticket not found.' using errcode = 'P0002'; end if;
  if p_status is not null and p_status not in ('open', 'in_progress', 'waiting_on_user', 'resolved', 'closed') then
    raise exception 'Unknown status.' using errcode = '22023';
  end if;
  if p_priority is not null and p_priority not in ('low', 'normal', 'high', 'urgent') then raise exception 'Unknown priority.' using errcode = '22023'; end if;
  if p_assign is not null then
    select * into u from public.profiles where id = p_assign and active;
    if u.id is null then raise exception 'That person is not active.' using errcode = '22023'; end if;
    if u.role = 'provider' then
      v_scope := case k.category when 'delivery' then 'delivery' when 'hardware' then 'hardware' when 'software' then 'software'
                                 when 'service' then 'service' when 'visibility' then 'visibility' end;
      if v_scope is null or not exists (select 1 from public.provider_profiles where user_id = u.id and v_scope = any (support_scopes)) then
        raise exception 'This provider has no support duties for % tickets.', k.category using errcode = '22023';
      end if;
      if u.id = k.opener_id then raise exception 'A ticket cannot be assigned to the person who opened it.' using errcode = '22023'; end if;
    elsif u.role not in ('staff', 'superadmin') then
      raise exception 'Assign to a team member or a provider with support duties.' using errcode = '22023';
    end if;
  end if;
  update public.support_tickets set
    status = coalesce(p_status, status), priority = coalesce(p_priority, priority),
    assigned_to = case when p_unassign then null else coalesce(p_assign, assigned_to) end,
    resolved_at = case when coalesce(p_status, status) = 'resolved' and status <> 'resolved' then now()
                       when coalesce(p_status, status) in ('resolved', 'closed') then resolved_at else null end,
    closed_at = case when coalesce(p_status, status) = 'closed' then coalesce(closed_at, now()) else null end,
    updated_at = now(),
    history = history || public.history_entry(me.full_name, me.role, coalesce(p_status, status), concat_ws(' · ',
      case when p_assign is not null then 'Assigned to ' || u.full_name end, case when p_unassign then 'Unassigned' end,
      case when p_priority is not null and p_priority <> k.priority then 'Priority ' || p_priority end, nullif(trim(coalesce(p_note, '')), '')))
  where id = p_id returning * into k;
  perform public.chat_sync(t.id) from public.chat_threads t where t.kind = 'ticket' and t.ticket_id = k.id;
  return public.ticket_json(k, 'team');
end $$;

-- A provider handling a ticket moves it along
create or replace function public.assignee_update_ticket(p_id uuid, p_status text, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; k public.support_tickets;
begin
  me := public.require_role(array['provider']);
  select * into k from public.support_tickets where id = p_id and assigned_to = me.id for update;
  if k.id is null then raise exception 'Ticket not found.' using errcode = 'P0002'; end if;
  if p_status not in ('in_progress', 'waiting_on_user', 'resolved') or k.status = 'closed' then
    raise exception 'You cannot move this ticket to %.', public.status_label(p_status) using errcode = '22023';
  end if;
  update public.support_tickets set status = p_status, updated_at = now(),
    first_response_at = coalesce(first_response_at, case when p_status <> 'in_progress' then now() end),
    resolved_at = case when p_status = 'resolved' then now() else null end,
    history = history || public.history_entry(me.full_name || coalesce(' (' || nullif(me.company, '') || ')', ''), 'provider', p_status, public.mask_contacts(coalesce(trim(p_note), '')))
  where id = p_id returning * into k;
  return public.ticket_json(k, 'assignee');
end $$;

-- The opener closes, or reopens within 7 days of it being resolved (Rules R5.4)
create or replace function public.ticket_opener_action(p_id uuid, p_action text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; k public.support_tickets;
begin
  me := public.require_role(array['customer', 'provider', 'partner']);
  select * into k from public.support_tickets where id = p_id and opener_id = me.id for update;
  if k.id is null then raise exception 'Ticket not found.' using errcode = 'P0002'; end if;
  if p_action = 'close' and k.status <> 'closed' then
    update public.support_tickets set status = 'closed', closed_at = now(), updated_at = now(),
      history = history || public.history_entry(me.full_name, me.role, 'closed', 'Closed by ' || me.full_name)
    where id = p_id returning * into k;
  elsif p_action = 'reopen' and k.status = 'resolved' and k.resolved_at > now() - interval '7 days' then
    update public.support_tickets set status = 'open', resolved_at = null, updated_at = now(),
      history = history || public.history_entry(me.full_name, me.role, 'open', 'Reopened')
    where id = p_id returning * into k;
    perform public.notify_team('Ticket reopened: ' || k.ref, k.subject, k.ref);
  else
    raise exception '%', case when p_action = 'reopen' then 'Only a resolved ticket can be reopened, within 7 days.' else 'This ticket is already closed.' end using errcode = '22023';
  end if;
  return public.ticket_json(k, 'opener');
end $$;

-- ───────────────────────────── Providers ─────────────────────────────

create or replace function public.provider_profile_json(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('providerKind', coalesce(pp.provider_kind, 'organization'), 'orgName', coalesce(nullif(pp.org_name, ''), p.company),
                            'capabilities', coalesce(to_jsonb(pp.capabilities), '[]'::jsonb), 'supportScopes', coalesce(to_jsonb(pp.support_scopes), '[]'::jsonb),
                            'about', coalesce(pp.about, ''))
  from public.profiles p left join public.provider_profiles pp on pp.user_id = p.id where p.id = p_user
$$;

-- Superadmin sets a provider's type, what they offer and their support duties (Rules R1.6)
create or replace function public.admin_set_provider_profile(p_user uuid, p_kind text, p_org text, p_capabilities text[], p_scopes text[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare u public.profiles;
begin
  perform public.require_role(array['superadmin']);
  select * into u from public.profiles where id = p_user;
  if u.id is null or u.role <> 'provider' then raise exception 'That login is not a provider.' using errcode = '22023'; end if;
  if p_kind not in ('freelancer', 'organization') then raise exception 'Pick freelancer or organization.' using errcode = '22023'; end if;
  if not (coalesce(p_capabilities, '{}') <@ array['software', 'hardware', 'service', 'integration', 'visibility']) then
    raise exception 'Unknown capability.' using errcode = '22023';
  end if;
  if not (coalesce(p_scopes, '{}') <@ array['hardware', 'software', 'service', 'delivery', 'visibility']) then
    raise exception 'Unknown support duty.' using errcode = '22023';
  end if;
  insert into public.provider_profiles (user_id, provider_kind, org_name, capabilities, support_scopes)
  values (p_user, p_kind, left(coalesce(trim(p_org), ''), 160), coalesce(p_capabilities, '{}'), coalesce(p_scopes, '{}'))
  on conflict (user_id) do update set provider_kind = excluded.provider_kind, org_name = excluded.org_name,
    capabilities = excluded.capabilities, support_scopes = excluded.support_scopes, updated_at = now();
  return public.provider_profile_json(p_user);
end $$;

create or replace function public.save_my_provider_about(p_about text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider']);
  insert into public.provider_profiles (user_id, about) values (me.id, left(public.mask_contacts(trim(coalesce(p_about, ''))), 600))
  on conflict (user_id) do update set about = excluded.about, updated_at = now();
  return public.provider_profile_json(me.id);
end $$;

-- Everything a provider's dashboard needs, in one call
create or replace function public.provider_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; v_orders jsonb; v_projects jsonb; v_deliveries jsonb; v_services jsonb;
begin
  me := public.require_role(array['provider']);
  v_orders := public.seller_requests();
  v_projects := public.provider_projects();
  v_deliveries := public.provider_deliveries();
  v_services := public.provider_services();
  return jsonb_build_object(
    'profile', public.provider_profile_json(me.id),
    'orders', v_orders, 'projects', v_projects, 'deliveries', v_deliveries, 'services', v_services,
    'assignedTickets', public.assigned_tickets(), 'myTickets', public.my_tickets(),
    'listings', public.my_listings(),
    'payout', (select jsonb_build_object('beneficiary', d.beneficiary, 'upiId', d.upi_id, 'accountNumber', d.account_number, 'ifsc', d.ifsc, 'gstin', d.gstin)
               from public.payout_details d where d.user_id = me.id),
    -- Customers served through Jaipur Technology: names and companies only (Rules R2.3)
    'clients', coalesce((select jsonb_agg(c order by c ->> 'name') from (
        select public.party_json(x.cid) || jsonb_build_object('orders', sum(x.o), 'projects', sum(x.p), 'services', sum(x.s), 'deliveries', sum(x.d)) c
        from (
          select buyer_id cid, 1 o, 0 p, 0 s, 0 d from public.market_requests where seller_id = me.id and forwarded_at is not null
          union all select pr.customer_id, 0, 1, 0, 0 from public.projects pr join public.project_members m on m.project_id = pr.id and m.user_id = me.id
          union all select customer_id, 0, 0, 1, 0 from public.customer_services where provider_id = me.id
          union all select customer_id, 0, 0, 0, 1 from public.deliveries where shipper_id = me.id) x
        group by x.cid) cc), '[]'::jsonb),
    'stats', jsonb_build_object(
      'ordersNew', (select count(*) from public.market_requests where seller_id = me.id and status = 'forwarded'),
      'ordersOpen', (select count(*) from public.market_requests where seller_id = me.id and status = 'accepted'),
      'projectsActive', (select count(*) from public.projects pr join public.project_members m on m.project_id = pr.id and m.user_id = me.id
                         where pr.status not in ('completed', 'cancelled')),
      'deliveriesOpen', (select count(*) from public.deliveries where shipper_id = me.id and status not in ('delivered', 'returned')),
      'servicesDown', (select count(*) from public.customer_services where provider_id = me.id and health in ('down', 'degraded')),
      'servicesTotal', (select count(*) from public.customer_services where provider_id = me.id and status = 'active'),
      'ticketsOpen', (select count(*) from public.support_tickets where assigned_to = me.id and status not in ('resolved', 'closed')),
      'payoutsPending', (select count(*) from public.market_requests where seller_id = me.id and payout_status = 'pending')
                      + (select count(*) from public.project_members where user_id = me.id and payout_status = 'pending')));
end $$;

-- Everything a customer's dashboard needs, in one call
create or replace function public.customer_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  return jsonb_build_object(
    'projects', public.my_projects(), 'orders', public.my_market_requests(), 'deliveries', public.my_deliveries(),
    'services', public.my_services(), 'requests', public.my_requests(), 'tickets', public.my_tickets(),
    'stats', jsonb_build_object(
      'projectsActive', (select count(*) from public.projects where customer_id = me.id and status not in ('completed', 'cancelled')),
      'projectsReview', (select count(*) from public.projects where customer_id = me.id and status = 'review'),
      'ordersOpen', (select count(*) from public.market_requests where buyer_id = me.id and status in ('placed', 'forwarded', 'accepted')),
      'deliveriesMoving', (select count(*) from public.deliveries where customer_id = me.id and status not in ('delivered', 'returned', 'failed')),
      'servicesActive', (select count(*) from public.customer_services where customer_id = me.id and status = 'active'),
      'servicesIssues', (select count(*) from public.customer_services where customer_id = me.id and status = 'active' and health in ('down', 'degraded')),
      'applicationsOpen', (select count(*) from public.loan_requests where user_id = me.id and status in ('submitted', 'routed', 'term_sheet_issued'))
                        + (select count(*) from public.enquiries where user_id = me.id and status in ('submitted', 'in_review', 'quote_sent', 'gathering_details', 'proposal_sent', 'proposal_declined')),
      'ticketsOpen', (select count(*) from public.support_tickets where opener_id = me.id and status not in ('resolved', 'closed'))));
end $$;

-- ───────────────────────────── Jaipur Technology: people and tracking ─────────────────────────────

-- Find people to assign work to. p_role: customer | provider | partner | team | any
create or replace function public.team_find_people(p_role text default 'any', p_q text default '') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_q text := '%' || lower(trim(coalesce(p_q, ''))) || '%';
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(x order by x ->> 'name') from (
    select public.user_json(p.id) || jsonb_build_object('role', p.role, 'active', p.active,
             'provider', case when p.role = 'provider' then public.provider_profile_json(p.id) end,
             'bank', (select short_name from public.banks where id = p.bank_id)) x
    from public.profiles p
    where p.active and (p_role = 'any' or p.role = p_role or (p_role = 'team' and p.role in ('staff', 'superadmin')))
      and (lower(p.full_name) like v_q or lower(p.company) like v_q or lower(p.email) like v_q)
    order by p.full_name limit 60) s), '[]'::jsonb);
end $$;

-- Rules R4.5: what every profile has and where it stands
create or replace function public.admin_tracking() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'people', (select jsonb_object_agg(role, n) from (select role, count(*) n from public.profiles where active group by role) r),
    'activeNow', (select count(*) from public.profiles where active and last_seen_at > now() - interval '15 minutes'),
    'pipeline', jsonb_build_object(
      'enquiries', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.enquiries group by status) x),
      'enquiriesByPillar', (select coalesce(jsonb_object_agg(pillar, n), '{}') from (select pillar, count(*) n from public.enquiries group by pillar) x),
      'loans', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.loan_requests group by status) x),
      'orders', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.market_requests group by status) x),
      'projects', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.projects group by status) x),
      'deliveries', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.deliveries group by status) x),
      'services', (select coalesce(jsonb_object_agg(health, n), '{}') from (select health, count(*) n from public.customer_services where status = 'active' group by health) x),
      'tickets', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.support_tickets group by status) x),
      'ticketsOverdue', (select count(*) from public.support_tickets where first_response_at is null and status not in ('resolved', 'closed') and now() > first_response_due),
      'emails', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.email_outbox group by status) x),
      'providerApplications', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.seller_access group by status) x)),
    'providers', coalesce((select jsonb_agg(x order by (x ->> 'workload')::int desc, x ->> 'name') from (
      select public.user_json(p.id) || public.provider_profile_json(p.id) || jsonb_build_object(
        'listingsLive', (select count(*) from public.listings l where l.owner_id = p.id and l.active and not l.hidden_by_admin),
        'ordersWaitingForTeam', (select count(*) from public.market_requests m where m.seller_id = p.id and m.status = 'placed'),
        'ordersNew', (select count(*) from public.market_requests m where m.seller_id = p.id and m.status = 'forwarded'),
        'ordersAccepted', (select count(*) from public.market_requests m where m.seller_id = p.id and m.status = 'accepted'),
        'ordersFulfilled', (select count(*) from public.market_requests m where m.seller_id = p.id and m.status = 'fulfilled'),
        'ordersDeclined', (select count(*) from public.market_requests m where m.seller_id = p.id and m.status = 'declined'),
        'projectsActive', (select count(*) from public.project_members pm join public.projects pr on pr.id = pm.project_id where pm.user_id = p.id and pr.status not in ('completed', 'cancelled')),
        'projectsDone', (select count(*) from public.project_members pm join public.projects pr on pr.id = pm.project_id where pm.user_id = p.id and pr.status = 'completed'),
        'deliveriesOpen', (select count(*) from public.deliveries d where d.shipper_id = p.id and d.status not in ('delivered', 'returned')),
        'services', (select count(*) from public.customer_services s where s.provider_id = p.id and s.status = 'active'),
        'servicesDown', (select count(*) from public.customer_services s where s.provider_id = p.id and s.status = 'active' and s.health in ('down', 'degraded')),
        'ticketsOpen', (select count(*) from public.support_tickets k where k.assigned_to = p.id and k.status not in ('resolved', 'closed')),
        'payoutsPending', (select count(*) from public.market_requests m where m.seller_id = p.id and m.payout_status = 'pending')
                        + (select count(*) from public.project_members pm where pm.user_id = p.id and pm.payout_status = 'pending'),
        'workload', (select count(*) from public.market_requests m where m.seller_id = p.id and m.status in ('forwarded', 'accepted'))
                  + (select count(*) from public.project_members pm join public.projects pr on pr.id = pm.project_id where pm.user_id = p.id and pr.status not in ('completed', 'cancelled'))
                  + (select count(*) from public.deliveries d where d.shipper_id = p.id and d.status not in ('delivered', 'returned'))) x
      from public.profiles p where p.role = 'provider' and p.active) s), '[]'::jsonb),
    'banks', coalesce((select jsonb_agg(jsonb_build_object(
        'id', b.id, 'name', b.name, 'shortName', b.short_name, 'kind', b.kind, 'active', b.active,
        'officers', (select count(*) from public.profiles p where p.bank_id = b.id and p.role = 'partner' and p.active),
        'offersLive', (select count(*) from public.loan_offers o where o.bank_id = b.id and o.active),
        'waitingForTeam', (select count(*) from public.loan_requests l where l.bank_id = b.id and l.status = 'submitted'),
        'awaitingBank', (select count(*) from public.loan_requests l where l.bank_id = b.id and l.status = 'routed'),
        'termSheets', (select count(*) from public.loan_requests l where l.bank_id = b.id and l.status = 'term_sheet_issued'),
        'approved', (select count(*) from public.loan_requests l where l.bank_id = b.id and l.status = 'approved'),
        'declined', (select count(*) from public.loan_requests l where l.bank_id = b.id and l.status = 'declined'),
        'approvedRupees', (select coalesce(sum(amount_rupees), 0) from public.loan_requests l where l.bank_id = b.id and l.status = 'approved'),
        'avgDecisionHours', (select round(extract(epoch from avg(l.decided_at - l.routed_at)) / 3600) from public.loan_requests l
                             where l.bank_id = b.id and l.decided_at is not null and l.routed_at is not null))
      order by b.name) from public.banks b), '[]'::jsonb),
    'customers', coalesce((select jsonb_agg(x order by (x ->> 'total')::int desc, x ->> 'name') from (
      select public.user_json(p.id) || jsonb_build_object(
        'enquiries', e.n, 'loans', l.n, 'orders', o.n, 'projects', pr.n, 'services', s.n, 'ticketsOpen', k.n,
        'total', e.n + l.n + o.n + pr.n + s.n + k.n) x
      from public.profiles p
      cross join lateral (select count(*) n from public.enquiries where user_id = p.id) e
      cross join lateral (select count(*) n from public.loan_requests where user_id = p.id) l
      cross join lateral (select count(*) n from public.market_requests where buyer_id = p.id) o
      cross join lateral (select count(*) n from public.projects where customer_id = p.id) pr
      cross join lateral (select count(*) n from public.customer_services where customer_id = p.id) s
      cross join lateral (select count(*) n from public.support_tickets where opener_id = p.id and status not in ('resolved', 'closed')) k
      where p.role = 'customer' and p.active
      order by e.n + l.n + o.n + pr.n + s.n + k.n desc limit 200) s), '[]'::jsonb));
end $$;

-- Everything one profile has, for the team's drill-down
create or replace function public.admin_profile_activity(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare u public.profiles;
begin
  perform public.require_role(array['staff', 'superadmin']);
  select * into u from public.profiles where id = p_user;
  if u.id is null then raise exception 'Person not found.' using errcode = 'P0002'; end if;
  return jsonb_build_object(
    'person', public.user_json(u.id) || jsonb_build_object('role', u.role, 'active', u.active, 'jobTitle', u.job_title, 'createdAt', u.created_at,
                                                          'bank', (select name from public.banks where id = u.bank_id)),
    'provider', case when u.role = 'provider' then public.provider_profile_json(u.id) end,
    'enquiries', coalesce((select jsonb_agg(public.enquiry_json(e, true) order by e.created_at desc) from public.enquiries e where e.user_id = u.id), '[]'),
    'loans', coalesce((select jsonb_agg(public.loan_json(l, 'admin') order by l.created_at desc) from public.loan_requests l
                       where l.user_id = u.id or (u.role = 'partner' and l.bank_id = u.bank_id)), '[]'),
    'orders', coalesce((select jsonb_agg(public.market_json(m, 'admin') order by m.created_at desc) from public.market_requests m
                        where m.buyer_id = u.id or m.seller_id = u.id), '[]'),
    'projects', coalesce((select jsonb_agg(public.project_json(p, 'team') order by p.updated_at desc) from public.projects p
                          where p.customer_id = u.id or exists (select 1 from public.project_members m where m.project_id = p.id and m.user_id = u.id)), '[]'),
    'deliveries', coalesce((select jsonb_agg(public.delivery_json(d, 'team') order by d.updated_at desc) from public.deliveries d
                            where d.customer_id = u.id or d.shipper_id = u.id), '[]'),
    'services', coalesce((select jsonb_agg(public.service_json(s, 'team') order by s.name) from public.customer_services s
                          where s.customer_id = u.id or s.provider_id = u.id), '[]'),
    'tickets', coalesce((select jsonb_agg(public.ticket_json(k, 'team') order by k.updated_at desc) from public.support_tickets k
                         where k.opener_id = u.id or k.assigned_to = u.id), '[]'),
    'applications', coalesce((select jsonb_agg(public.access_json(a) order by a.created_at desc) from public.seller_access a where a.user_id = u.id), '[]'));
end $$;

-- Team member: one summary of what needs attention
create or replace function public.admin_attention() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'enquiriesNew', (select count(*) from public.enquiries where status = 'submitted'),
    'loansToRoute', (select count(*) from public.loan_requests where status = 'submitted'),
    'ordersToForward', (select count(*) from public.market_requests where status = 'placed' and forwarded_at is null),
    'providerApplications', (select count(*) from public.seller_access where status = 'pending'),
    'ticketsOpen', (select count(*) from public.support_tickets where status in ('open', 'in_progress')),
    'ticketsOverdue', (select count(*) from public.support_tickets where first_response_at is null and status not in ('resolved', 'closed') and now() > first_response_due),
    'servicesDown', (select count(*) from public.customer_services where status = 'active' and health in ('down', 'degraded')),
    'deliveriesFailed', (select count(*) from public.deliveries where status = 'failed'),
    'projectsInReview', (select count(*) from public.projects where status = 'review'),
    'emailsFailed', (select count(*) from public.email_outbox where status = 'failed'),
    'emailsQueued', (select count(*) from public.email_outbox where status = 'queued'),
    'chatsAwaiting', public.chat_unread_total());
end $$;

-- ───────────────────────────── Bank officers ─────────────────────────────

-- Banks get the same summary numbers, and only for loans routed to them
create or replace function public.partner_stats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['partner']);
  return jsonb_build_object(
    'awaiting', (select count(*) from public.loan_requests where bank_id = me.bank_id and status = 'routed'),
    'termSheets', (select count(*) from public.loan_requests where bank_id = me.bank_id and status = 'term_sheet_issued'),
    'approved', (select count(*) from public.loan_requests where bank_id = me.bank_id and status = 'approved'),
    'declined', (select count(*) from public.loan_requests where bank_id = me.bank_id and status = 'declined'),
    'clients', (select count(distinct user_id) from public.loan_requests where bank_id = me.bank_id and status in ('routed', 'term_sheet_issued', 'approved', 'declined')),
    'ticketsOpen', (select count(*) from public.support_tickets where opener_id = me.id and status not in ('resolved', 'closed')));
end $$;

-- ───────────────────────────── Email triggers (Rules R7.2) ─────────────────────────────

create or replace function public.trg_enquiry_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform public.notify_team('New ' || new.pillar || ' enquiry ' || new.ref, new.company || ' asked about ' || new.item || '.' || coalesce(E'\n' || nullif(left(new.notes, 400), ''), ''), new.ref);
    perform public.enqueue_email(new.user_id, null, 'update', 'We received ' || new.ref,
      'Jaipur Technology received your enquiry about ' || new.item || ' (' || new.ref || '). We will review it and reply in the portal.', new.ref, '/my-requests');
  elsif new.status is distinct from old.status then
    if new.status = 'withdrawn' then
      perform public.notify_team(new.ref || ' was withdrawn', new.company || ' withdrew the enquiry about ' || new.item || '.', new.ref);
    else
      perform public.enqueue_email(new.user_id, null, 'update', new.ref || ' is now ' || public.status_label(new.status),
        'Your enquiry about ' || new.item || ' (' || new.ref || ') is now ' || public.status_label(new.status) || '.'
        || coalesce(E'\n\n' || nullif(new.history -> -1 ->> 'note', ''), ''), new.ref, '/my-requests');
    end if;
  end if;
  return new;
end $$;

create or replace function public.trg_loan_email() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_bank text; r record;
begin
  select name into v_bank from public.banks where id = new.bank_id;
  if tg_op = 'INSERT' then
    perform public.notify_team('New loan application ' || new.ref, new.company || ' applied for ' || new.amount_text || ' (' || new.offer_title || ').', new.ref);
    perform public.enqueue_email(new.user_id, null, 'update', 'We received ' || new.ref,
      'Jaipur Technology received your application for ' || new.amount_text || ' (' || new.offer_title || '). We check it before it goes to ' || v_bank || '.', new.ref, '/my-requests');
  elsif new.status is distinct from old.status then
    if new.status = 'routed' then
      for r in select id from public.profiles where bank_id = new.bank_id and role = 'partner' and active loop
        perform public.enqueue_email(r.id, null, 'update', 'New application ' || new.ref || ' from Jaipur Technology',
          'Jaipur Technology sent ' || v_bank || ' an application from ' || new.company || ' for ' || new.amount_text || '.', new.ref, '/partner');
      end loop;
    end if;
    if new.status = 'withdrawn' then
      perform public.notify_team(new.ref || ' was withdrawn', new.company || ' withdrew the loan application.', new.ref);
    else
      perform public.enqueue_email(new.user_id, null, 'update', new.ref || ' is now ' || public.status_label(new.status),
        'Your application ' || new.ref || ' for ' || new.amount_text || ' is now ' || public.status_label(new.status) || '.'
        || coalesce(E'\n\n' || nullif(new.history -> -1 ->> 'note', ''), ''), new.ref, '/my-requests');
      if new.status in ('term_sheet_issued', 'approved', 'declined') then
        perform public.notify_team(new.ref || ' ' || public.status_label(new.status) || ' by ' || v_bank, coalesce(nullif(new.bank_note, ''), ''), new.ref);
      end if;
    end if;
  end if;
  return new;
end $$;

create or replace function public.trg_market_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform public.notify_team('New ' || new.kind || ' ' || new.ref, new.company || ' sent a ' || new.kind || ' for ' || new.listing_title || ' (' || new.provider_name || ').', new.ref);
    perform public.enqueue_email(new.buyer_id, null, 'update', 'We received ' || new.ref,
      'Jaipur Technology received your ' || new.kind || ' for ' || new.listing_title || ' (' || new.ref || '). We check it and send it to the provider.', new.ref, '/my-requests');
    return new;
  end if;
  if new.forwarded_at is not null and old.forwarded_at is null and new.seller_id is not null then
    perform public.enqueue_email(new.seller_id, null, 'update', 'New ' || new.kind || ' ' || new.ref || ' from Jaipur Technology',
      'Jaipur Technology sent you a ' || new.kind || ' for ' || new.listing_title || ' from ' || new.company || '. Accept or decline it in your dashboard.', new.ref, '/dashboard');
  end if;
  if new.status is distinct from old.status and new.status in ('forwarded', 'accepted', 'declined', 'fulfilled') then
    perform public.enqueue_email(new.buyer_id, null, 'update', new.ref || ' is now ' || public.status_label(new.status),
      'Your ' || new.kind || ' for ' || new.listing_title || ' (' || new.ref || ') is now ' || public.status_label(new.status) || '.'
      || coalesce(E'\n\n' || nullif(new.history -> -1 ->> 'note', ''), '')
      || case when new.status = 'accepted' and new.kind = 'order' then E'\n\nPayment details for Jaipur Technology are in My Requests.' else '' end, new.ref, '/my-requests');
    if new.status in ('declined', 'fulfilled') then
      perform public.notify_team(new.ref || ' ' || new.status, new.provider_name || ' marked ' || new.listing_title || ' as ' || new.status || '.', new.ref);
    end if;
  elsif new.status = 'cancelled' and old.status <> 'cancelled' then
    perform public.notify_team(new.ref || ' cancelled', new.company || ' cancelled the ' || new.kind || ' for ' || new.listing_title || '.', new.ref);
    if new.forwarded_at is not null and new.seller_id is not null then
      perform public.enqueue_email(new.seller_id, null, 'update', new.ref || ' was cancelled', 'The customer cancelled ' || new.ref || ' for ' || new.listing_title || '.', new.ref, '/dashboard');
    end if;
  end if;
  return new;
end $$;

create or replace function public.trg_access_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform public.notify_team('Provider application from ' || new.org_name, new.org_name || ' (' || new.provider_kind || ') applied to sell as ' || new.kind || '.', '');
  elsif new.status is distinct from old.status then
    perform public.enqueue_email(new.user_id, null, 'always', 'Your provider application was ' || new.status,
      'Jaipur Technology ' || new.status || ' your application to list as ' || new.kind || ' for ' || new.org_name || '.'
      || case when new.status = 'approved' then E'\n\nYour dashboard now has your provider tools.' else '' end
      || coalesce(E'\n\n' || nullif(new.note, ''), ''), '', '/dashboard');
  end if;
  return new;
end $$;

create or replace function public.trg_project_email() returns trigger
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  if tg_op = 'INSERT' then
    perform public.enqueue_email(new.customer_id, null, 'update', 'Project ' || new.ref || ' started',
      'Jaipur Technology started your project ' || new.title || ' (' || new.ref || '). You can follow milestones and talk to the team in your dashboard.', new.ref);
  elsif new.status is distinct from old.status then
    perform public.enqueue_email(new.customer_id, null, 'update', new.ref || ' is now ' || public.status_label(new.status),
      'Your project ' || new.title || ' (' || new.ref || ') is now ' || public.status_label(new.status) || '.'
      || case when new.status = 'review' then E'\n\nPlease check the work and accept it, or ask for changes, in your dashboard.' else '' end, new.ref);
    for r in select user_id from public.project_members where project_id = new.id loop
      perform public.enqueue_email(r.user_id, null, 'update', new.ref || ' is now ' || public.status_label(new.status),
        'The project ' || new.title || ' (' || new.ref || ') is now ' || public.status_label(new.status) || '.', new.ref);
    end loop;
  end if;
  return new;
end $$;

create or replace function public.trg_member_email() returns trigger
language plpgsql security definer set search_path = public as $$
declare p public.projects;
begin
  select * into p from public.projects where id = new.project_id;
  perform public.enqueue_email(new.user_id, null, 'update', 'You were added to ' || p.ref,
    'Jaipur Technology added you to the project ' || p.title || ' (' || p.ref || ')' || coalesce(' as ' || nullif(new.role_label, ''), '') || '.', p.ref);
  return new;
end $$;

create or replace function public.trg_delivery_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform public.enqueue_email(new.customer_id, null, 'update', 'Delivery ' || new.ref || ' is being prepared',
      'Jaipur Technology is preparing delivery ' || new.ref || ': ' || new.items || '.', new.ref);
  elsif new.status is distinct from old.status and new.status in ('dispatched', 'out_for_delivery', 'delivered', 'failed', 'returned') then
    perform public.enqueue_email(new.customer_id, null, 'update', 'Delivery ' || new.ref || ' is ' || public.status_label(new.status),
      'Delivery ' || new.ref || ' (' || new.items || ') is ' || public.status_label(new.status) || '.'
      || case when new.tracking_no <> '' then E'\nCourier: ' || coalesce(nullif(new.courier, ''), 'courier') || ', tracking ' || new.tracking_no else '' end
      || coalesce(E'\n\n' || nullif(new.history -> -1 ->> 'note', ''), ''), new.ref);
    if new.status = 'failed' then perform public.notify_team('Delivery ' || new.ref || ' failed', coalesce(new.history -> -1 ->> 'note', ''), new.ref); end if;
  end if;
  if new.shipper_id is not null and (tg_op = 'INSERT' or new.shipper_id is distinct from old.shipper_id) then
    perform public.enqueue_email(new.shipper_id, null, 'update', 'Please ship ' || new.ref,
      'Jaipur Technology asked you to ship ' || new.ref || ': ' || new.items || '. The address is in your dashboard.', new.ref);
  end if;
  return new;
end $$;

create or replace function public.trg_ticket_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform public.enqueue_email(new.opener_id, null, 'always', 'We received ' || new.ref || ': ' || new.subject,
      'Jaipur Technology received your ticket ' || new.ref || '. We aim to reply by ' || to_char(new.first_response_due at time zone 'Asia/Kolkata', 'DD Mon, HH12:MI AM') || ' IST.', new.ref, '/support');
    return new;
  end if;
  if new.status is distinct from old.status and new.status in ('waiting_on_user', 'resolved', 'closed') then
    perform public.enqueue_email(new.opener_id, null, 'always', new.ref || ' is ' || public.status_label(new.status),
      'Your ticket ' || new.ref || ' (' || new.subject || ') is ' || public.status_label(new.status) || '.'
      || case when new.status = 'resolved' then E'\n\nIf it is not fixed, you can reopen it within 7 days.' else '' end, new.ref, '/support');
  end if;
  if new.assigned_to is not null and new.assigned_to is distinct from old.assigned_to then
    perform public.enqueue_email(new.assigned_to, null, 'always', 'Ticket ' || new.ref || ' assigned to you',
      'Jaipur Technology assigned you ticket ' || new.ref || ': ' || new.subject || ' (' || new.priority || ' priority).', new.ref, '/dashboard');
  end if;
  return new;
end $$;

drop trigger if exists enquiry_email on public.enquiries;
create trigger enquiry_email after insert or update of status on public.enquiries for each row execute function public.trg_enquiry_email();
drop trigger if exists loan_email on public.loan_requests;
create trigger loan_email after insert or update of status on public.loan_requests for each row execute function public.trg_loan_email();
drop trigger if exists market_email on public.market_requests;
create trigger market_email after insert or update of status, forwarded_at on public.market_requests for each row execute function public.trg_market_email();
drop trigger if exists access_email on public.seller_access;
create trigger access_email after insert or update of status on public.seller_access for each row execute function public.trg_access_email();
drop trigger if exists project_email on public.projects;
create trigger project_email after insert or update of status on public.projects for each row execute function public.trg_project_email();
drop trigger if exists member_email on public.project_members;
create trigger member_email after insert on public.project_members for each row execute function public.trg_member_email();
drop trigger if exists delivery_email on public.deliveries;
create trigger delivery_email after insert or update of status, shipper_id on public.deliveries for each row execute function public.trg_delivery_email();
drop trigger if exists ticket_email on public.support_tickets;
create trigger ticket_email after insert or update of status, assigned_to on public.support_tickets for each row execute function public.trg_ticket_email();

-- A provider profile follows the role (for roles set by hand in Users)
create or replace function public.trg_provider_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role = 'provider' then
    insert into public.provider_profiles (user_id, org_name) values (new.id, new.company) on conflict (user_id) do nothing;
  end if;
  return new;
end $$;
drop trigger if exists provider_profile on public.profiles;
create trigger provider_profile after insert or update of role on public.profiles for each row execute function public.trg_provider_profile();
-- v0.3 sellers were customers with approved selling access; they become providers (Rules R1.4)
update public.profiles p set role = 'provider'
where p.role = 'customer' and exists (select 1 from public.seller_access a where a.user_id = p.id and a.status = 'approved');
insert into public.provider_profiles (user_id, org_name) select id, company from public.profiles where role = 'provider' on conflict do nothing;
update public.provider_profiles pp set
  org_name = coalesce((select a.org_name from public.seller_access a where a.user_id = pp.user_id and a.status = 'approved' order by a.created_at desc limit 1), pp.org_name),
  capabilities = coalesce((select array_agg(distinct c) from public.seller_access a,
                           unnest(case a.kind when 'vendor' then array['software', 'hardware'] when 'pines' then array['service'] else array['integration'] end) c
                           where a.user_id = pp.user_id and a.status = 'approved'), pp.capabilities)
where pp.capabilities = '{}';

-- ───────────────────────────── Grants ─────────────────────────────

do $$
declare f text;
begin
  foreach f in array array[
    'get_settings()', 'admin_save_settings(jsonb)', 'order_payment_details(uuid)',
    'my_email_preferences()', 'save_email_preferences(boolean,boolean)', 'admin_email_log(text,integer)', 'admin_retry_email(bigint)',
    'admin_send_test_email(text)',
    'open_listing_chat(uuid)', 'open_support_chat()', 'team_open_direct_chat(uuid)', 'open_order_chat(uuid)', 'open_project_chat(uuid)',
    'open_loan_chat(uuid)', 'team_add_to_thread(uuid,uuid)', 'send_chat(uuid,text)', 'mark_chat_read(uuid)', 'my_chats()',
    'chat_unread_total()', 'chat_history(uuid,bigint)',
    'team_save_project(jsonb)', 'team_set_project_members(uuid,jsonb)', 'save_milestone(uuid,uuid,text,date)', 'delete_milestone(uuid)',
    'set_milestone_status(uuid,text)', 'post_project_update(uuid,text,text)', 'member_update_project(uuid,text,integer,numeric,text)',
    'customer_project_decision(uuid,text,text)', 'my_projects()', 'provider_projects()', 'admin_projects()', 'team_set_payout(text,uuid,uuid,text)',
    'team_create_delivery(jsonb)', 'team_assign_shipper(uuid,uuid)', 'update_delivery(uuid,text,text,text,date,text)',
    'confirm_delivery_received(uuid,text)', 'my_deliveries()', 'provider_deliveries()', 'admin_deliveries()',
    'team_save_service(jsonb)', 'update_service_health(uuid,text,text)', 'my_services()', 'provider_services()', 'admin_services()',
    'open_ticket(text,text,text,text,text)', 'my_tickets()', 'assigned_tickets()', 'admin_tickets(text)',
    'team_update_ticket(uuid,text,text,uuid,boolean,text)', 'assignee_update_ticket(uuid,text,text)', 'ticket_opener_action(uuid,text)',
    'admin_set_provider_profile(uuid,text,text,text[],text[])', 'save_my_provider_about(text)', 'provider_overview()', 'customer_overview()',
    'team_find_people(text,text)', 'admin_tracking()', 'admin_profile_activity(uuid)', 'admin_attention()', 'partner_stats()'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  execute 'revoke execute on function public.public_settings() from public';
  execute 'grant execute on function public.public_settings() to anon, authenticated';
  -- Helpers used inside read rules must be callable; they only answer about the caller
  foreach f in array array['is_team()', 'project_access(uuid)', 'is_chat_member(uuid)'] loop
    execute format('grant execute on function public.%s to anon, authenticated', f);
  end loop;
  -- Internal only
  foreach f in array array[
    'enqueue_email(uuid,text,text,text,text,text,text)', 'notify_team(text,text,text,text)', 'site_link(text)',
    'chat_add(uuid,uuid)', 'chat_sync(uuid)', 'chat_system_message(uuid,text)', 'chat_thread_for(text,uuid,text,uuid)',
    'thread_json(public.chat_threads,uuid,boolean)', 'project_json(public.projects,text)', 'project_log(uuid,public.profiles,text,text)',
    'delivery_json(public.deliveries,text)', 'shipper_allowed(uuid,uuid,uuid)', 'service_json(public.customer_services,text)',
    'service_set_health(uuid,text,text,text,text)', 'ticket_json(public.support_tickets,text)', 'provider_profile_json(uuid)',
    'trg_enquiry_email()', 'trg_loan_email()', 'trg_market_email()', 'trg_access_email()', 'trg_project_email()', 'trg_member_email()',
    'trg_delivery_email()', 'trg_ticket_email()', 'trg_provider_profile()'
  ] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  -- Server jobs only (api/email/flush.js, api/health/check.js)
  foreach f in array array['email_claim_batch(integer)', 'email_mark_result(bigint,boolean,text,text)', 'monitor_targets()',
                           'record_monitor_result(uuid,boolean,integer,integer,text)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;

-- ───────────────────────────── Live chat ─────────────────────────────
-- New messages reach the app instantly through Supabase Realtime (the app also
-- checks every few seconds, so chat works without it). Read rules still apply.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'chat_messages') then
    execute 'alter publication supabase_realtime add table public.chat_messages';
  end if;
end $$;

-- ════════════ Part 4: enquiry flow (gathering details, brief, proposal, accept) and the Meeting Room ════════════

-- Jaipur Technology Portal v0.5: the enquiry flow (gathering details, brief,
-- proposal, accept) and the Meeting Room. See Rules.md, R9 and R10.
-- Safe to run more than once and over v0.4 data.

do $$
begin
  if to_regclass('public.projects') is null or to_regclass('public.chat_participants') is null then
    raise exception 'Run 20261222090000_platform.sql first.';
  end if;
end $$;

-- ───────────────────────────── Enquiry flow tables ─────────────────────────────

-- New enquiry stages (Rules R9.1). Old values stay valid.
alter table public.enquiries drop constraint if exists enquiries_status_check;
alter table public.enquiries add constraint enquiries_status_check check (status in (
  'submitted', 'in_review', 'gathering_details', 'quote_sent', 'proposal_sent', 'accepted', 'proposal_declined', 'closed', 'withdrawn'));
create index if not exists enquiries_status_idx on public.enquiries (status);
create index if not exists enquiries_created_idx on public.enquiries (created_at desc);

-- The requirements brief: one per enquiry, filled in by the customer or the team
create table if not exists public.enquiry_briefs (
  enquiry_id uuid primary key references public.enquiries (id) on delete cascade,
  goal text not null default '' check (char_length(goal) <= 1000),
  scope text not null default '' check (char_length(scope) <= 4000),
  budget_text text not null default '' check (char_length(budget_text) <= 80),
  timeline_text text not null default '' check (char_length(timeline_text) <= 120),
  links jsonb not null default '[]'::jsonb,
  updated_by uuid references public.profiles (id) on delete set null,
  updated_by_name text not null default '',
  updated_by_side text not null default '',
  updated_at timestamptz not null default now()
);

-- Proposals sent by Jaipur Technology. A new one replaces the last open one.
create table if not exists public.enquiry_proposals (
  id uuid primary key default gen_random_uuid(),
  enquiry_id uuid not null references public.enquiries (id) on delete cascade,
  version int not null,
  scope text not null check (char_length(scope) between 10 and 6000),
  price_text text not null check (char_length(price_text) between 1 and 60),
  price_rupees bigint,
  timeline_text text not null default '' check (char_length(timeline_text) <= 120),
  valid_until date,
  milestones jsonb not null default '[]'::jsonb,
  terms text not null default '' check (char_length(terms) <= 2000),
  status text not null default 'sent' check (status in ('sent', 'accepted', 'declined', 'superseded', 'withdrawn')),
  decline_reason text not null default '' check (char_length(decline_reason) <= 1000),
  project_id uuid references public.projects (id) on delete set null,
  created_by uuid references public.profiles (id) on delete set null,
  created_by_name text not null default '',
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  unique (enquiry_id, version)
);
create index if not exists enquiry_proposals_enquiry_idx on public.enquiry_proposals (enquiry_id, version desc);

-- Enquiry chats
alter table public.chat_threads add column if not exists enquiry_id uuid references public.enquiries (id) on delete cascade;
alter table public.chat_threads drop constraint if exists chat_threads_kind_check;
alter table public.chat_threads add constraint chat_threads_kind_check check (kind in ('direct', 'listing', 'order', 'project', 'loan', 'ticket', 'enquiry'));
create unique index if not exists chat_threads_enquiry_uq on public.chat_threads (enquiry_id) where kind = 'enquiry';

-- ───────────────────────────── Meeting tables ─────────────────────────────

create table if not exists public.meetings (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  title text not null check (char_length(title) between 3 and 160),
  agenda text not null default '' check (char_length(agenda) <= 2000),
  status text not null default 'scheduled' check (status in ('requested', 'scheduled', 'live', 'ended', 'cancelled')),
  starts_at timestamptz,
  duration_min int not null default 30 check (duration_min between 15 and 240),
  preferred_times text not null default '' check (char_length(preferred_times) <= 300),
  requested_by uuid references public.profiles (id) on delete set null,
  host_id uuid references public.profiles (id) on delete set null,
  enquiry_id uuid references public.enquiries (id) on delete set null,
  project_id uuid references public.projects (id) on delete set null,
  ticket_id uuid references public.support_tickets (id) on delete set null,
  order_id uuid references public.market_requests (id) on delete set null,
  loan_id uuid references public.loan_requests (id) on delete set null,
  room_name text not null unique default ('jt-' || replace(gen_random_uuid()::text, '-', '')),
  notes text not null default '' check (char_length(notes) <= 4000),
  cancel_reason text not null default '' check (char_length(cancel_reason) <= 500),
  started_at timestamptz,
  ended_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status = 'requested' or starts_at is not null)
);
create index if not exists meetings_starts_idx on public.meetings (starts_at);
create index if not exists meetings_status_idx on public.meetings (status);

create table if not exists public.meeting_participants (
  meeting_id uuid not null references public.meetings (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  side text not null default 'customer',
  response text not null default 'invited' check (response in ('invited', 'accepted', 'declined')),
  first_joined_at timestamptz,
  last_joined_at timestamptz,
  primary key (meeting_id, user_id)
);
create index if not exists meeting_participants_user_idx on public.meeting_participants (user_id);

insert into public.ref_counters (prefix, last_value) values ('MTG', 6000) on conflict (prefix) do nothing;

-- ───────────────────────────── Indexes for many users ─────────────────────────────
-- Found by the 1 lakh user load test (LOADTEST.md)
create index if not exists loan_requests_user_idx on public.loan_requests (user_id);
create index if not exists loan_requests_status_idx on public.loan_requests (status);
create index if not exists market_requests_buyer_idx on public.market_requests (buyer_id);
create index if not exists market_requests_seller_idx on public.market_requests (seller_id);
create index if not exists chat_messages_thread_id_idx on public.chat_messages (thread_id, id desc);
create index if not exists chat_threads_starter_idx on public.chat_threads (starter_id);
create index if not exists support_tickets_opener_idx on public.support_tickets (opener_id);
create index if not exists support_tickets_assignee_idx on public.support_tickets (assigned_to);
create index if not exists project_members_user_idx on public.project_members (user_id);
create index if not exists deliveries_customer_idx on public.deliveries (customer_id);
create index if not exists deliveries_shipper_idx on public.deliveries (shipper_id);
create index if not exists customer_services_customer_idx on public.customer_services (customer_id);
create index if not exists customer_services_provider_idx on public.customer_services (provider_id);
create index if not exists email_outbox_status_idx on public.email_outbox (status, id);
create index if not exists profiles_role_idx on public.profiles (role);
-- Every link to a person or a piece of work has an index, so deleting or
-- changing one row never scans a whole table
create index if not exists loan_offers_created_by_idx on public.loan_offers (created_by);
create index if not exists projects_created_by_idx on public.projects (created_by);
create index if not exists project_updates_author_idx on public.project_updates (author_id);
create index if not exists deliveries_order_idx on public.deliveries (order_id);
create index if not exists deliveries_project_idx on public.deliveries (project_id);
create index if not exists customer_services_order_idx on public.customer_services (order_id);
create index if not exists email_outbox_to_user_idx on public.email_outbox (to_user);
create index if not exists enquiry_briefs_updated_by_idx on public.enquiry_briefs (updated_by);
create index if not exists enquiry_proposals_project_idx on public.enquiry_proposals (project_id);
create index if not exists enquiry_proposals_created_by_idx on public.enquiry_proposals (created_by);
create index if not exists meetings_enquiry_idx on public.meetings (enquiry_id);
create index if not exists meetings_project_idx on public.meetings (project_id);
create index if not exists meetings_loan_idx on public.meetings (loan_id);
create index if not exists meetings_ticket_idx on public.meetings (ticket_id);
create index if not exists meetings_host_idx on public.meetings (host_id);
create index if not exists meetings_order_idx on public.meetings (order_id);
create index if not exists meetings_requested_by_idx on public.meetings (requested_by);
-- The counts on the team's opening screen
create index if not exists loan_requests_created_idx on public.loan_requests (created_at desc);
create index if not exists market_requests_status_idx on public.market_requests (status);
create index if not exists market_requests_created_idx on public.market_requests (created_at desc);
create index if not exists support_tickets_status_idx on public.support_tickets (status);
create index if not exists customer_services_status_health_idx on public.customer_services (status, health);
create index if not exists deliveries_status_idx on public.deliveries (status);
create index if not exists projects_status_idx on public.projects (status);
create index if not exists projects_updated_idx on public.projects (updated_at desc);
create index if not exists seller_access_status_idx on public.seller_access (status);
create index if not exists profiles_last_seen_idx on public.profiles (last_seen_at desc);
create index if not exists profiles_created_idx on public.profiles (created_at desc);

-- ───────────────────────────── Read rules ─────────────────────────────

alter table public.enquiry_briefs enable row level security;
alter table public.enquiry_proposals enable row level security;
alter table public.meetings enable row level security;
alter table public.meeting_participants enable row level security;

create or replace function public.owns_enquiry(p_enquiry uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.enquiries where id = p_enquiry and user_id = auth.uid())
$$;
drop policy if exists "own or team" on public.enquiry_briefs;
create policy "own or team" on public.enquiry_briefs for select using (public.is_team() or public.owns_enquiry(enquiry_id));
drop policy if exists "own or team" on public.enquiry_proposals;
create policy "own or team" on public.enquiry_proposals for select
  using (public.is_team() or (status <> 'withdrawn' and public.owns_enquiry(enquiry_id)));

create or replace function public.is_meeting_member(p_meeting uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.meeting_participants where meeting_id = p_meeting and user_id = auth.uid())
$$;
drop policy if exists "participants or team" on public.meetings;
create policy "participants or team" on public.meetings for select using (public.is_team() or public.is_meeting_member(id));
drop policy if exists "participants or team" on public.meeting_participants;
create policy "participants or team" on public.meeting_participants for select using (public.is_team() or public.is_meeting_member(meeting_id));

-- ───────────────────────────── Chat for enquiries ─────────────────────────────

create or replace function public.chat_sync(p_thread uuid) returns void
language plpgsql security definer set search_path = public as $$
declare t public.chat_threads; v_need uuid[] := '{}';
begin
  select * into t from public.chat_threads where id = p_thread;
  if t.kind = 'order' then
    select array_remove(array[m.buyer_id, case when m.forwarded_at is not null and m.status not in ('declined', 'cancelled') or m.status = 'fulfilled' then m.seller_id end], null)
      into v_need from public.market_requests m where m.id = t.order_id;
  elsif t.kind = 'project' then
    select array_agg(x) into v_need from (
      select customer_id x from public.projects where id = t.project_id
      union select user_id from public.project_members where project_id = t.project_id) s;
  elsif t.kind = 'loan' then
    select array_agg(x) into v_need from (
      select l.user_id x from public.loan_requests l where l.id = t.loan_id
      union select p.id from public.loan_requests l join public.profiles p on p.bank_id = l.bank_id and p.role = 'partner' and p.active
            where l.id = t.loan_id and l.status in ('routed', 'term_sheet_issued', 'approved', 'declined')) s;
  elsif t.kind = 'ticket' then
    select array_remove(array[k.opener_id, k.assigned_to], null) into v_need from public.support_tickets k where k.id = t.ticket_id;
  elsif t.kind = 'enquiry' then
    select array[e.user_id] into v_need from public.enquiries e where e.id = t.enquiry_id;
  else
    return;
  end if;
  v_need := coalesce(v_need, '{}');
  perform public.chat_add(p_thread, u) from unnest(v_need) u;
  delete from public.chat_participants
  where thread_id = p_thread and side in ('provider', 'bank') and not (user_id = any (v_need));
end $$;

create or replace function public.chat_thread_for(p_kind text, p_id uuid, p_title text, p_starter uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid;
begin
  select id into v from public.chat_threads where kind = p_kind and case p_kind
    when 'order' then order_id = p_id when 'project' then project_id = p_id when 'loan' then loan_id = p_id
    when 'ticket' then ticket_id = p_id when 'enquiry' then enquiry_id = p_id end;
  if v is null then
    insert into public.chat_threads (starter_id, kind, title, topic, order_id, project_id, loan_id, ticket_id, enquiry_id)
    values (p_starter, p_kind, left(p_title, 160), left(p_title, 160),
            case when p_kind = 'order' then p_id end, case when p_kind = 'project' then p_id end,
            case when p_kind = 'loan' then p_id end, case when p_kind = 'ticket' then p_id end,
            case when p_kind = 'enquiry' then p_id end)
    on conflict do nothing
    returning id into v;
    if v is null then
      select id into v from public.chat_threads where kind = p_kind and case p_kind
        when 'order' then order_id = p_id when 'project' then project_id = p_id when 'loan' then loan_id = p_id
        when 'ticket' then ticket_id = p_id when 'enquiry' then enquiry_id = p_id end;
    end if;
  end if;
  perform public.chat_sync(v);
  return v;
end $$;

create or replace function public.thread_json(t public.chat_threads, p_me uuid, p_team boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', t.id, 'kind', t.kind, 'title', coalesce(nullif(t.title, ''), t.topic), 'listingId', t.listing_id,
    'orderId', t.order_id, 'projectId', t.project_id, 'loanId', t.loan_id, 'ticketId', t.ticket_id, 'enquiryId', t.enquiry_id,
    'lastMessageAt', t.last_message_at,
    'lastMessage', (select jsonb_build_object('senderName', m.sender_name, 'body', left(m.body, 140), 'createdAt', m.created_at)
                    from public.chat_messages m where m.thread_id = t.id order by m.id desc limit 1),
    'participants', coalesce((select jsonb_agg(public.party_json(cp.user_id) || jsonb_build_object('side', cp.side) order by cp.joined_at)
                              from public.chat_participants cp where cp.thread_id = t.id), '[]'::jsonb),
    'unread', case
      when exists (select 1 from public.chat_participants cp where cp.thread_id = t.id and cp.user_id = p_me and cp.side <> 'team') then
        (select count(*) from public.chat_messages m join public.chat_participants cp on cp.thread_id = m.thread_id and cp.user_id = p_me
         where m.thread_id = t.id and m.created_at > cp.last_read_at and m.sender_id is distinct from p_me)
      else 0 end,
    'awaitingTeam', p_team and coalesce((select not exists (select 1 from public.profiles sp where sp.id = m.sender_id and sp.role in ('staff', 'superadmin')) and not m.is_system
                                         from public.chat_messages m where m.thread_id = t.id order by m.id desc limit 1), false))
$$;

-- The team's "needs a reply" count looks only at the last 2,000 active threads,
-- so it stays fast with lakhs of chats (LOADTEST.md)
create or replace function public.chat_unread_total() returns int
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  if me.role in ('staff', 'superadmin') then
    return (select count(*) from (select t.id from public.chat_threads t order by t.last_message_at desc limit 2000) t
            where (select not exists (select 1 from public.profiles sp where sp.id = m.sender_id and sp.role in ('staff', 'superadmin')) and not m.is_system
                   from public.chat_messages m where m.thread_id = t.id order by m.id desc limit 1));
  end if;
  return (select count(*) from public.chat_messages m join public.chat_participants cp on cp.thread_id = m.thread_id and cp.user_id = me.id
          where m.created_at > cp.last_read_at and m.sender_id is distinct from me.id);
end $$;

-- A message from the team, written by a team member (used by the enquiry flow)
create or replace function public.team_chat_message(p_thread uuid, p_me public.profiles, p_body text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.chat_add(p_thread, p_me.id);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body)
  values (p_thread, p_me.id, p_me.full_name || ' · Jaipur Technology', left(p_body, 4000));
  update public.chat_threads set last_message_at = now() where id = p_thread;
  update public.chat_participants set last_read_at = now() where thread_id = p_thread and user_id = p_me.id;
end $$;

-- ───────────────────────────── Enquiry flow ─────────────────────────────

create or replace function public.ist(p_at timestamptz) returns text
language sql immutable as $$
  select to_char(p_at at time zone 'Asia/Kolkata', 'DD Mon YYYY, HH12:MI AM') || ' IST'
$$;

create or replace function public.brief_json(b public.enquiry_briefs) returns jsonb
language sql stable as $$
  select case when b.enquiry_id is null then null else jsonb_build_object(
    'goal', b.goal, 'scope', b.scope, 'budgetText', b.budget_text, 'timelineText', b.timeline_text, 'links', b.links,
    'updatedByName', b.updated_by_name, 'updatedBySide', b.updated_by_side, 'updatedAt', b.updated_at,
    'complete', b.goal <> '' and b.scope <> '' and b.budget_text <> '' and b.timeline_text <> '') end
$$;

create or replace function public.proposal_json(p public.enquiry_proposals) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', p.id, 'version', p.version, 'scope', p.scope, 'priceText', p.price_text, 'priceRupees', p.price_rupees,
    'timelineText', p.timeline_text, 'validUntil', p.valid_until, 'milestones', p.milestones, 'terms', p.terms,
    'status', p.status, 'declineReason', p.decline_reason, 'createdByName', p.created_by_name, 'createdAt', p.created_at,
    'decidedAt', p.decided_at, 'expired', p.status = 'sent' and p.valid_until is not null and p.valid_until < (now() at time zone 'Asia/Kolkata')::date,
    'project', (select jsonb_build_object('id', pr.id, 'ref', pr.ref) from public.projects pr where pr.id = p.project_id))
$$;

-- Adds the stage of the flow to every enquiry the app lists
create or replace function public.enquiry_json(e public.enquiries, p_admin boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', e.id, 'type', 'enquiry', 'ref', e.ref, 'pillar', e.pillar, 'item', e.item, 'itemGroup', e.item_group,
    'company', e.company, 'contactEmail', e.contact_email, 'notes', e.notes, 'amountText', e.amount_text,
    'status', e.status, 'assignedTo', e.assigned_to, 'history', e.history,
    'createdAt', e.created_at, 'updatedAt', e.updated_at,
    'flow', e.pillar <> 'finance',
    'briefComplete', coalesce((select (public.brief_json(b) ->> 'complete')::boolean from public.enquiry_briefs b where b.enquiry_id = e.id), false),
    'proposal', (select jsonb_build_object('id', p.id, 'version', p.version, 'status', p.status, 'priceText', p.price_text)
                 from public.enquiry_proposals p where p.enquiry_id = e.id and p.status <> 'withdrawn' order by p.version desc limit 1),
    'projectRef', (select pr.ref from public.enquiry_proposals p join public.projects pr on pr.id = p.project_id
                   where p.enquiry_id = e.id and p.status = 'accepted' limit 1)
  ) || case when p_admin then jsonb_build_object('adminNote', e.admin_note, 'user', public.user_json(e.user_id)) else '{}'::jsonb end
$$;

-- Everything about one enquiry, for its customer or the team
create or replace function public.enquiry_detail(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; e public.enquiries; v_team boolean; b public.enquiry_briefs;
begin
  me := public.require_role(array['customer', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  select * into e from public.enquiries where id = p_id and (v_team or user_id = me.id);
  if e.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  select * into b from public.enquiry_briefs where enquiry_id = e.id;
  return public.enquiry_json(e, v_team) || jsonb_build_object(
    'brief', public.brief_json(b),
    'proposals', coalesce((select jsonb_agg(public.proposal_json(p) order by p.version desc) from public.enquiry_proposals p
                           where p.enquiry_id = e.id and (v_team or p.status <> 'withdrawn')), '[]'::jsonb),
    'threadId', (select id from public.chat_threads where kind = 'enquiry' and enquiry_id = e.id),
    'meetings', coalesce((select jsonb_agg(public.meeting_brief(m) order by m.starts_at nulls first) from public.meetings m
                          where m.enquiry_id = e.id and m.status <> 'cancelled'), '[]'::jsonb));
end $$;

create or replace function public.open_enquiry_chat(p_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.enquiries; v uuid;
begin
  me := public.require_role(array['customer', 'staff', 'superadmin']);
  select * into e from public.enquiries where id = p_id and (user_id = me.id or me.role in ('staff', 'superadmin'));
  if e.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  v := public.chat_thread_for('enquiry', e.id, e.ref || ' · ' || e.item, e.user_id);
  if not exists (select 1 from public.chat_messages where thread_id = v) then
    perform public.chat_system_message(v, 'Talk to Jaipur Technology about ' || e.item || ' here. We ask what we need to know, then send you a proposal.');
  end if;
  return v;
end $$;

-- Team: start gathering details. The questions go to the customer in the enquiry chat (Rules R9.2).
create or replace function public.team_start_discovery(p_id uuid, p_questions text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.enquiries; v uuid;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into e from public.enquiries where id = p_id for update;
  if e.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if e.pillar = 'finance' then raise exception 'Finance enquiries go to a bank instead.' using errcode = '22023'; end if;
  if e.status not in ('submitted', 'in_review', 'gathering_details', 'proposal_declined', 'quote_sent') then
    raise exception 'This enquiry is %.', public.status_label(e.status) using errcode = '22023';
  end if;
  if char_length(trim(coalesce(p_questions, ''))) < 10 then raise exception 'Write the questions for the customer.' using errcode = '22023'; end if;
  v := public.open_enquiry_chat(e.id);
  perform public.team_chat_message(v, me, trim(p_questions));
  update public.enquiries set status = 'gathering_details', updated_at = now(),
    assigned_to = case when assigned_to = '' then left(me.full_name, 120) else assigned_to end,
    history = history || public.history_entry(me.full_name, me.role, 'gathering_details',
      'Jaipur Technology has a few questions for you in the enquiry chat. You can also fill in the brief.')
  where id = e.id returning * into e;
  return public.enquiry_detail(e.id);
end $$;

-- Customer or team: save the requirements brief (Rules R9.3)
create or replace function public.save_enquiry_brief(p_id uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.enquiries; v_team boolean; v_links jsonb := '[]'::jsonb; l jsonb; v_url text; v_new boolean;
begin
  me := public.require_role(array['customer', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  select * into e from public.enquiries where id = p_id and (v_team or user_id = me.id) for update;
  if e.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if e.pillar = 'finance' then raise exception 'Finance enquiries have no brief.' using errcode = '22023'; end if;
  if e.status in ('accepted', 'closed', 'withdrawn') then raise exception 'This enquiry is %, so the brief can no longer change.', public.status_label(e.status) using errcode = '22023'; end if;
  if char_length(coalesce(p ->> 'goal', '')) > 1000 then raise exception 'Keep the goal under 1,000 characters.' using errcode = '22023'; end if;
  if char_length(coalesce(p ->> 'scope', '')) > 4000 then raise exception 'Keep the scope under 4,000 characters.' using errcode = '22023'; end if;
  if char_length(coalesce(p ->> 'budgetText', '')) > 80 then raise exception 'Keep the budget under 80 characters.' using errcode = '22023'; end if;
  if char_length(coalesce(p ->> 'timelineText', '')) > 120 then raise exception 'Keep the timeline under 120 characters.' using errcode = '22023'; end if;
  if jsonb_typeof(coalesce(p -> 'links', '[]'::jsonb)) <> 'array' or jsonb_array_length(coalesce(p -> 'links', '[]'::jsonb)) > 10 then
    raise exception 'Add up to 10 attachment links.' using errcode = '22023';
  end if;
  for l in select * from jsonb_array_elements(coalesce(p -> 'links', '[]'::jsonb)) loop
    v_url := trim(coalesce(l ->> 'url', ''));
    if v_url = '' then continue; end if;
    if v_url !~* '^https://[^\s/]+\.[^\s/]+(/\S*)?$' or char_length(v_url) > 500 then
      raise exception 'Attachment links must start with https://, like a Google Drive or Dropbox link.' using errcode = '22023';
    end if;
    v_links := v_links || jsonb_build_object('label', left(coalesce(nullif(trim(l ->> 'label'), ''), 'Attachment'), 80), 'url', v_url);
  end loop;
  v_new := not exists (select 1 from public.enquiry_briefs where enquiry_id = e.id);
  insert into public.enquiry_briefs (enquiry_id, goal, scope, budget_text, timeline_text, links, updated_by, updated_by_name, updated_by_side, updated_at)
  values (e.id, trim(coalesce(p ->> 'goal', '')), trim(coalesce(p ->> 'scope', '')), trim(coalesce(p ->> 'budgetText', '')),
          trim(coalesce(p ->> 'timelineText', '')), v_links, me.id, me.full_name, public.side_of(me.role), now())
  on conflict (enquiry_id) do update set goal = excluded.goal, scope = excluded.scope, budget_text = excluded.budget_text,
    timeline_text = excluded.timeline_text, links = excluded.links, updated_by = excluded.updated_by,
    updated_by_name = excluded.updated_by_name, updated_by_side = excluded.updated_by_side, updated_at = now();
  update public.enquiries set updated_at = now(),
    history = history || public.history_entry(me.full_name, me.role, e.status, case when v_new then 'Brief added' else 'Brief updated' end)
  where id = e.id;
  if not v_team then
    perform public.notify_team(e.ref || ' brief ' || case when v_new then 'added' else 'updated' end,
      e.company || ' ' || case when v_new then 'added' else 'updated' end || ' the brief for ' || e.item || '.', e.ref);
  end if;
  return public.enquiry_detail(e.id);
end $$;

-- Team: send a proposal with scope, price and milestones (Rules R9.4)
-- p keys: scope, priceText, timelineText, validUntil, terms, milestones [{title, dueOn, amountText}]
create or replace function public.team_send_proposal(p_id uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.enquiries; v_ms jsonb := '[]'::jsonb; m jsonb; v_ver int; pr public.enquiry_proposals; v uuid;
  v_valid date; v_today date := (now() at time zone 'Asia/Kolkata')::date; v_revised boolean;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into e from public.enquiries where id = p_id for update;
  if e.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if e.pillar = 'finance' then raise exception 'Finance enquiries go to a bank instead.' using errcode = '22023'; end if;
  if e.status in ('accepted', 'closed', 'withdrawn') then raise exception 'This enquiry is %.', public.status_label(e.status) using errcode = '22023'; end if;
  if char_length(trim(coalesce(p ->> 'scope', ''))) < 10 then raise exception 'Describe the scope of work.' using errcode = '22023'; end if;
  if char_length(trim(coalesce(p ->> 'scope', ''))) > 6000 then raise exception 'Keep the scope under 6,000 characters.' using errcode = '22023'; end if;
  if char_length(trim(coalesce(p ->> 'priceText', ''))) not between 1 and 60 then raise exception 'Enter the price, like ₹4.5 Lakh + GST.' using errcode = '22023'; end if;
  if char_length(coalesce(p ->> 'timelineText', '')) > 120 or char_length(coalesce(p ->> 'terms', '')) > 2000 then
    raise exception 'The timeline or terms are too long.' using errcode = '22023';
  end if;
  v_valid := nullif(p ->> 'validUntil', '')::date;
  if v_valid is not null and v_valid < v_today then raise exception 'The proposal must be valid until today or later.' using errcode = '22023'; end if;
  if jsonb_typeof(coalesce(p -> 'milestones', '[]'::jsonb)) <> 'array' then raise exception 'Add the milestones.' using errcode = '22023'; end if;
  for m in select * from jsonb_array_elements(p -> 'milestones') loop
    if char_length(trim(coalesce(m ->> 'title', ''))) = 0 then continue; end if;
    if char_length(trim(m ->> 'title')) < 2 or char_length(trim(m ->> 'title')) > 160 then raise exception 'Milestone names are 2 to 160 characters.' using errcode = '22023'; end if;
    if nullif(m ->> 'dueOn', '') is not null and (m ->> 'dueOn')::date < v_today then raise exception 'Milestone dates must be today or later.' using errcode = '22023'; end if;
    v_ms := v_ms || jsonb_build_object('title', trim(m ->> 'title'), 'dueOn', nullif(m ->> 'dueOn', ''), 'amountText', left(coalesce(trim(m ->> 'amountText'), ''), 40));
  end loop;
  if jsonb_array_length(v_ms) = 0 then raise exception 'Add at least one milestone.' using errcode = '22023'; end if;
  if jsonb_array_length(v_ms) > 20 then raise exception 'Use up to 20 milestones.' using errcode = '22023'; end if;
  v_revised := exists (select 1 from public.enquiry_proposals where enquiry_id = e.id and status = 'sent');
  update public.enquiry_proposals set status = 'superseded', decided_at = now() where enquiry_id = e.id and status = 'sent';
  select coalesce(max(version), 0) + 1 into v_ver from public.enquiry_proposals where enquiry_id = e.id;
  insert into public.enquiry_proposals (enquiry_id, version, scope, price_text, price_rupees, timeline_text, valid_until, milestones, terms, created_by, created_by_name)
  values (e.id, v_ver, trim(p ->> 'scope'), trim(p ->> 'priceText'), public.parse_rupees(regexp_replace(p ->> 'priceText', '\s*(\+|plus|excl|incl|exclusive|inclusive).*$', '', 'i')), trim(coalesce(p ->> 'timelineText', '')),
          v_valid, v_ms, trim(coalesce(p ->> 'terms', '')), me.id, me.full_name)
  returning * into pr;
  update public.enquiries set status = 'proposal_sent', updated_at = now(),
    history = history || public.history_entry(me.full_name, me.role, 'proposal_sent',
      'Proposal ' || case when v_ver > 1 then 'v' || v_ver || ' ' else '' end || 'sent: ' || pr.price_text || ', ' || jsonb_array_length(v_ms) || ' milestones')
  where id = e.id returning * into e;
  v := public.open_enquiry_chat(e.id);
  perform public.chat_system_message(v, 'Jaipur Technology sent ' || case when v_revised then 'a revised proposal' else 'a proposal' end || ' (' || pr.price_text
    || '). Open the enquiry in My Requests to read it and accept or decline.');
  perform public.enqueue_email(e.user_id, null, 'update',
    case when v_revised then 'Revised proposal for ' else 'Your proposal for ' end || e.ref,
    'Jaipur Technology sent you ' || case when v_revised then 'a revised proposal' else 'a proposal' end || ' for ' || e.item || ' (' || e.ref || ').'
    || E'\n\nPrice: ' || pr.price_text || coalesce(E'\nTimeline: ' || nullif(pr.timeline_text, ''), '')
    || E'\nMilestones: ' || jsonb_array_length(v_ms)
    || coalesce(E'\nValid until: ' || to_char(pr.valid_until, 'DD Mon YYYY'), '')
    || E'\n\nRead it and accept or decline it in My Requests.', e.ref, '/my-requests');
  return public.enquiry_detail(e.id);
end $$;

-- Team: take back a proposal that has not been answered
create or replace function public.team_withdraw_proposal(p_proposal uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; pr public.enquiry_proposals; e public.enquiries;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into pr from public.enquiry_proposals where id = p_proposal for update;
  if pr.id is null or pr.status <> 'sent' then raise exception 'Only a proposal waiting for the customer can be taken back.' using errcode = '22023'; end if;
  update public.enquiry_proposals set status = 'withdrawn', decided_at = now() where id = pr.id;
  update public.enquiries set status = 'gathering_details', updated_at = now(),
    history = history || public.history_entry(me.full_name, me.role, 'gathering_details', 'Proposal v' || pr.version || ' taken back by Jaipur Technology')
  where id = pr.enquiry_id returning * into e;
  return public.enquiry_detail(e.id);
end $$;

-- Customer: accept (starts the project with the proposal's milestones) or decline (Rules R9.5)
create or replace function public.decide_proposal(p_proposal uuid, p_decision text, p_reason text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; pr public.enquiry_proposals; e public.enquiries; prj public.projects; m jsonb; i int := 0;
  v_due date; v uuid; b public.enquiry_briefs;
begin
  me := public.require_role(array['customer', 'provider']);
  select p.* into pr from public.enquiry_proposals p join public.enquiries x on x.id = p.enquiry_id
  where p.id = p_proposal and x.user_id = me.id for update of p;
  if pr.id is null then raise exception 'Proposal not found.' using errcode = 'P0002'; end if;
  select * into e from public.enquiries where id = pr.enquiry_id for update;
  if pr.status <> 'sent' then
    raise exception 'This proposal is %. Use the latest one.', public.status_label(pr.status) using errcode = '22023';
  end if;
  if p_decision not in ('accept', 'decline') then raise exception 'Accept or decline the proposal.' using errcode = '22023'; end if;
  if p_decision = 'accept' then
    if pr.valid_until is not null and pr.valid_until < (now() at time zone 'Asia/Kolkata')::date then
      raise exception 'This proposal expired on %. Ask Jaipur Technology for a new one in the enquiry chat.', to_char(pr.valid_until, 'DD Mon YYYY') using errcode = '22023';
    end if;
    select * into b from public.enquiry_briefs where enquiry_id = e.id;
    select max(nullif(x ->> 'dueOn', '')::date) into v_due from jsonb_array_elements(pr.milestones) x;
    insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, start_on, due_on, goal_metric, source_ref, created_by)
    values (public.next_ref('PRJ'), e.user_id, e.pillar,
            left(case when char_length(e.item) >= 3 then e.item else 'Project for ' || e.ref end, 160),
            left(pr.scope, 2000), 'planning', left(pr.price_text, 60), (now() at time zone 'Asia/Kolkata')::date, v_due,
            case when e.pillar = 'visibility' then left(coalesce(b.goal, ''), 80) else '' end, e.ref, pr.created_by)
    returning * into prj;
    for m in select * from jsonb_array_elements(pr.milestones) loop
      i := i + 1;
      insert into public.project_milestones (project_id, title, due_on, sort)
      values (prj.id, left(m ->> 'title', 160), nullif(m ->> 'dueOn', '')::date, i);
    end loop;
    perform public.project_log(prj.id, me, 'Started when ' || me.full_name || ' accepted proposal v' || pr.version || ' for ' || e.ref || ' (' || pr.price_text || ').');
    update public.enquiry_proposals set status = 'accepted', decided_at = now(), project_id = prj.id where id = pr.id;
    update public.enquiries set status = 'accepted', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'customer', 'accepted', 'Proposal v' || pr.version || ' accepted. Project ' || prj.ref || ' started.')
    where id = e.id;
    v := public.open_enquiry_chat(e.id);
    perform public.chat_system_message(v, me.full_name || ' accepted the proposal. Project ' || prj.ref || ' has started; follow it in the dashboard.');
    perform public.notify_team(e.ref || ' proposal accepted', e.company || ' accepted proposal v' || pr.version || ' (' || pr.price_text || '). Project '
      || prj.ref || ' was created with ' || i || ' milestones. Add the providers who will work on it.', prj.ref, '/admin?tab=projects');
  else
    if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Tell Jaipur Technology why, so they can send a better proposal.' using errcode = '22023'; end if;
    update public.enquiry_proposals set status = 'declined', decided_at = now(), decline_reason = left(trim(p_reason), 1000) where id = pr.id;
    update public.enquiries set status = 'proposal_declined', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'customer', 'proposal_declined', 'Proposal v' || pr.version || ' declined: ' || left(trim(p_reason), 300))
    where id = e.id;
    v := public.open_enquiry_chat(e.id);
    perform public.chat_system_message(v, me.full_name || ' declined proposal v' || pr.version || ': ' || left(trim(p_reason), 300));
    perform public.notify_team(e.ref || ' proposal declined', e.company || ' declined proposal v' || pr.version || '. Reason: ' || left(trim(p_reason), 500), e.ref);
  end if;
  return public.enquiry_detail(e.id);
end $$;

-- Withdrawing is allowed until the customer accepts
create or replace function public.withdraw_request(p_type text, p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.enquiries; l public.loan_requests;
begin
  me := public.require_role(array['customer', 'provider']);
  if p_type = 'loan' then
    select * into l from public.loan_requests where id = p_id and user_id = me.id for update;
    if l.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
    if l.status not in ('submitted', 'routed') then
      raise exception 'The bank has already responded, so this request can no longer be withdrawn.' using errcode = '22023';
    end if;
    update public.loan_requests set status = 'withdrawn', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'customer', 'withdrawn', 'Withdrawn by customer')
    where id = l.id returning * into l;
    return public.loan_json(l, 'customer');
  end if;
  select * into e from public.enquiries where id = p_id and user_id = me.id for update;
  if e.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if e.status not in ('submitted', 'in_review', 'gathering_details', 'proposal_sent', 'proposal_declined') then
    raise exception 'This request can no longer be withdrawn.' using errcode = '22023';
  end if;
  update public.enquiry_proposals set status = 'withdrawn', decided_at = now() where enquiry_id = e.id and status = 'sent';
  update public.enquiries set status = 'withdrawn', updated_at = now(),
    history = history || public.history_entry(me.full_name, 'customer', 'withdrawn', 'Withdrawn by customer')
  where id = e.id returning * into e;
  return public.enquiry_json(e, false);
end $$;

create or replace function public.admin_update_enquiry(p_id uuid, p_status text default null, p_assigned_to text default null, p_admin_note text default null, p_note text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.enquiries; v_note text;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into e from public.enquiries where id = p_id for update;
  if e.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if e.status = 'withdrawn' then raise exception 'The customer withdrew this request.' using errcode = '22023'; end if;
  if p_status is not null and p_status not in ('submitted', 'in_review', 'quote_sent', 'closed') then
    raise exception 'Unknown status.' using errcode = '22023';
  end if;
  if p_status is not null and e.status = 'accepted' then raise exception 'The customer accepted a proposal; follow the work in Projects.' using errcode = '22023'; end if;
  if p_status = 'quote_sent' and coalesce(trim(p_note), '') = '' then
    raise exception 'Add the quote details.' using errcode = '22023';
  end if;
  if p_status = 'closed' then
    update public.enquiry_proposals set status = 'withdrawn', decided_at = now() where enquiry_id = e.id and status = 'sent';
  end if;
  e.status := coalesce(p_status, e.status);
  if p_assigned_to is not null and p_assigned_to <> e.assigned_to then
    e.assigned_to := left(trim(p_assigned_to), 120);
    if e.status = 'submitted' then e.status := 'in_review'; end if;
  end if;
  v_note := coalesce(nullif(trim(p_note), ''), case when p_assigned_to is not null then 'Assigned to ' || trim(p_assigned_to) else '' end);
  update public.enquiries set
    status = e.status, assigned_to = e.assigned_to,
    admin_note = coalesce(left(p_admin_note, 2000), admin_note),
    updated_at = now(),
    history = history || public.history_entry(me.full_name, me.role, e.status, v_note)
  where id = e.id returning * into e;
  return public.enquiry_json(e, true);
end $$;

-- The team's list of enquiries now pages, so it stays fast with lakhs of rows
drop function if exists public.admin_requests(text);
create or replace function public.admin_requests(p_pillar text default 'all', p_limit int default 300, p_search text default '') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_q text := lower(trim(coalesce(p_search, '')));
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((
    select jsonb_agg(x order by (x ->> 'createdAt') desc) from (
      (select public.enquiry_json(e, true) as x from public.enquiries e
       where (p_pillar = 'all' or e.pillar = p_pillar)
         and (v_q = '' or lower(e.ref) = v_q or lower(e.company) like '%' || v_q || '%' or lower(e.item) like '%' || v_q || '%')
       order by e.created_at desc limit least(greatest(p_limit, 1), 1000))
      union all
      (select public.loan_json(l, 'admin') from public.loan_requests l
       where (p_pillar = 'all' or p_pillar = 'finance')
         and (v_q = '' or lower(l.ref) = v_q or lower(l.company) like '%' || v_q || '%')
       order by l.created_at desc limit least(greatest(p_limit, 1), 1000))
    ) s
  ), '[]'::jsonb);
end $$;

-- Only the status-change emails that the flow functions don't already send
create or replace function public.trg_enquiry_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    perform public.notify_team('New ' || new.pillar || ' enquiry ' || new.ref, new.company || ' asked about ' || new.item || '.' || coalesce(E'\n' || nullif(left(new.notes, 400), ''), ''), new.ref);
    perform public.enqueue_email(new.user_id, null, 'update', 'We received ' || new.ref,
      'Jaipur Technology received your enquiry about ' || new.item || ' (' || new.ref || '). We will review it and reply in the portal.', new.ref, '/my-requests');
  elsif new.status is distinct from old.status then
    if new.status = 'withdrawn' then
      perform public.notify_team(new.ref || ' was withdrawn', new.company || ' withdrew the enquiry about ' || new.item || '.', new.ref);
    elsif new.status = 'gathering_details' and old.status <> 'proposal_sent' then
      perform public.enqueue_email(new.user_id, null, 'update', 'A few questions about ' || new.ref,
        'Jaipur Technology has a few questions about your enquiry for ' || new.item || ' (' || new.ref || '). Answer them in the enquiry chat, '
        || 'and fill in the brief (goal, scope, budget, timeline and any files) so we can send you a proposal.', new.ref, '/my-requests');
    elsif new.status not in ('proposal_sent', 'accepted', 'proposal_declined', 'gathering_details') then
      perform public.enqueue_email(new.user_id, null, 'update', new.ref || ' is now ' || public.status_label(new.status),
        'Your enquiry about ' || new.item || ' (' || new.ref || ') is now ' || public.status_label(new.status) || '.'
        || coalesce(E'\n\n' || nullif(new.history -> -1 ->> 'note', ''), ''), new.ref, '/my-requests');
    end if;
  end if;
  return new;
end $$;

create or replace function public.status_label(p_status text) returns text
language sql immutable as $$
  select case p_status
    when 'in_review' then 'in review' when 'quote_sent' then 'quote sent' when 'term_sheet_issued' then 'term sheet issued'
    when 'in_progress' then 'in progress' when 'on_hold' then 'on hold' when 'out_for_delivery' then 'out for delivery'
    when 'in_transit' then 'in transit' when 'waiting_on_user' then 'waiting on you'
    when 'gathering_details' then 'gathering details' when 'proposal_sent' then 'proposal sent' when 'proposal_declined' then 'proposal declined'
    else replace(coalesce(p_status, ''), '_', ' ') end
$$;

-- ───────────────────────────── Meetings ─────────────────────────────

create or replace function public.meeting_window_open(m public.meetings) returns boolean
language sql stable as $$
  select m.status in ('scheduled', 'live') and m.starts_at is not null
     and now() >= m.starts_at - interval '15 minutes'
     and now() <= m.starts_at + make_interval(mins => m.duration_min) + interval '60 minutes'
$$;

create or replace function public.meeting_link(m public.meetings) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(
    (select jsonb_build_object('kind', 'enquiry', 'id', e.id, 'ref', e.ref, 'title', e.item) from public.enquiries e where e.id = m.enquiry_id),
    (select jsonb_build_object('kind', 'project', 'id', p.id, 'ref', p.ref, 'title', p.title) from public.projects p where p.id = m.project_id),
    (select jsonb_build_object('kind', 'ticket', 'id', k.id, 'ref', k.ref, 'title', k.subject) from public.support_tickets k where k.id = m.ticket_id),
    (select jsonb_build_object('kind', 'order', 'id', o.id, 'ref', o.ref, 'title', o.listing_title) from public.market_requests o where o.id = m.order_id),
    (select jsonb_build_object('kind', 'loan', 'id', l.id, 'ref', l.ref, 'title', l.offer_title) from public.loan_requests l where l.id = m.loan_id))
$$;

create or replace function public.meeting_brief(m public.meetings) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', m.id, 'ref', m.ref, 'title', m.title, 'status', m.status, 'startsAt', m.starts_at, 'durationMin', m.duration_min)
$$;

create or replace function public.meeting_json(m public.meetings, p_me uuid, p_team boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', m.id, 'ref', m.ref, 'title', m.title, 'agenda', m.agenda, 'status', m.status,
    'startsAt', m.starts_at, 'durationMin', m.duration_min, 'endsAt', m.starts_at + make_interval(mins => m.duration_min),
    'preferredTimes', m.preferred_times, 'notes', m.notes, 'cancelReason', m.cancel_reason,
    'startedAt', m.started_at, 'endedAt', m.ended_at, 'createdAt', m.created_at,
    'host', public.party_json(m.host_id), 'requestedBy', public.party_json(m.requested_by),
    'link', public.meeting_link(m),
    'participants', coalesce((select jsonb_agg(public.party_json(mp.user_id) || jsonb_build_object('response', mp.response, 'joined', mp.first_joined_at is not null)
                                               order by mp.side, mp.user_id)
                              from public.meeting_participants mp where mp.meeting_id = m.id), '[]'::jsonb),
    'myResponse', (select response from public.meeting_participants where meeting_id = m.id and user_id = p_me),
    'canJoin', public.meeting_window_open(m) and (p_team or exists (select 1 from public.meeting_participants where meeting_id = m.id and user_id = p_me and response <> 'declined')),
    'joinOpensAt', m.starts_at - interval '15 minutes',
    'over', m.status in ('scheduled', 'live') and m.starts_at is not null and now() > m.starts_at + make_interval(mins => m.duration_min) + interval '60 minutes')
$$;

-- What a person may link a meeting to: their own work, or anything for the team
create or replace function public.meeting_link_allowed(p jsonb, p_me public.profiles) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare v_team boolean := p_me.role in ('staff', 'superadmin');
begin
  if nullif(p ->> 'enquiryId', '') is not null then
    return exists (select 1 from public.enquiries where id = (p ->> 'enquiryId')::uuid and (v_team or user_id = p_me.id));
  elsif nullif(p ->> 'projectId', '') is not null then
    return v_team or exists (select 1 from public.projects pr where pr.id = (p ->> 'projectId')::uuid and pr.customer_id = p_me.id)
      or exists (select 1 from public.project_members pm where pm.project_id = (p ->> 'projectId')::uuid and pm.user_id = p_me.id);
  elsif nullif(p ->> 'ticketId', '') is not null then
    return exists (select 1 from public.support_tickets where id = (p ->> 'ticketId')::uuid and (v_team or opener_id = p_me.id or assigned_to = p_me.id));
  elsif nullif(p ->> 'orderId', '') is not null then
    return exists (select 1 from public.market_requests where id = (p ->> 'orderId')::uuid
                   and (v_team or buyer_id = p_me.id or (seller_id = p_me.id and forwarded_at is not null)));
  elsif nullif(p ->> 'loanId', '') is not null then
    return exists (select 1 from public.loan_requests where id = (p ->> 'loanId')::uuid and (v_team or user_id = p_me.id
                   or (p_me.role = 'partner' and bank_id = p_me.bank_id and status in ('routed', 'term_sheet_issued', 'approved', 'declined'))));
  end if;
  return true;
end $$;

-- The chat a meeting belongs to, if any (for "meeting scheduled" notes)
create or replace function public.meeting_thread(m public.meetings) returns uuid
language plpgsql security definer set search_path = public as $$
begin
  if m.enquiry_id is not null then return public.open_enquiry_chat_internal(m.enquiry_id);
  elsif m.project_id is not null then return (select public.chat_thread_for('project', p.id, p.ref || ' · ' || p.title, p.customer_id) from public.projects p where p.id = m.project_id);
  elsif m.ticket_id is not null then return (select id from public.chat_threads where kind = 'ticket' and ticket_id = m.ticket_id);
  elsif m.order_id is not null then return (select public.chat_thread_for('order', o.id, o.ref || ' · ' || o.listing_title, o.buyer_id) from public.market_requests o where o.id = m.order_id);
  elsif m.loan_id is not null then return (select public.chat_thread_for('loan', l.id, l.ref || ' · ' || l.offer_title, l.user_id) from public.loan_requests l where l.id = m.loan_id);
  end if;
  return null;
end $$;

create or replace function public.open_enquiry_chat_internal(p_id uuid) returns uuid
language sql security definer set search_path = public as $$
  select public.chat_thread_for('enquiry', e.id, e.ref || ' · ' || e.item, e.user_id) from public.enquiries e where e.id = p_id
$$;

-- Anyone outside the team asks Jaipur Technology for a meeting (Rules R10.2)
-- p keys: title, agenda, preferredTimes, enquiryId | projectId | ticketId | orderId | loanId
create or replace function public.request_meeting(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.meetings;
begin
  me := public.require_role(array['customer', 'provider', 'partner']);
  if char_length(trim(coalesce(p ->> 'title', ''))) not between 3 and 160 then raise exception 'Say what the meeting is about.' using errcode = '22023'; end if;
  if char_length(coalesce(p ->> 'agenda', '')) > 2000 or char_length(coalesce(p ->> 'preferredTimes', '')) > 300 then
    raise exception 'The agenda or times are too long.' using errcode = '22023';
  end if;
  if not public.meeting_link_allowed(p, me) then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if (select count(*) from public.meetings where requested_by = me.id and status = 'requested') >= 5 then
    raise exception 'You already have 5 meeting requests waiting. Jaipur Technology will reply to those first.' using errcode = '54000';
  end if;
  insert into public.meetings (ref, title, agenda, status, preferred_times, requested_by, enquiry_id, project_id, ticket_id, order_id, loan_id)
  values (public.next_ref('MTG'), trim(p ->> 'title'), trim(coalesce(p ->> 'agenda', '')), 'requested', trim(coalesce(p ->> 'preferredTimes', '')), me.id,
          nullif(p ->> 'enquiryId', '')::uuid, nullif(p ->> 'projectId', '')::uuid, nullif(p ->> 'ticketId', '')::uuid,
          nullif(p ->> 'orderId', '')::uuid, nullif(p ->> 'loanId', '')::uuid)
  returning * into m;
  insert into public.meeting_participants (meeting_id, user_id, side, response) values (m.id, me.id, public.side_of(me.role), 'accepted');
  perform public.notify_team('Meeting request ' || m.ref, me.full_name || coalesce(' (' || nullif(me.company, '') || ')', '') || ' asked for a meeting: ' || m.title
    || coalesce(E'\nPreferred times: ' || nullif(m.preferred_times, ''), ''), m.ref, '/meetings/' || m.id);
  return public.meeting_json(m, me.id, false);
end $$;

-- Team: schedule a meeting, confirm a request, or move one (Rules R10.1)
-- p keys: id, title, agenda, startsAt, durationMin, participantIds [uuid], link keys as in request_meeting
create or replace function public.team_schedule_meeting(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.meetings; v_start timestamptz; v_dur int; u public.profiles; v_ids uuid[] := '{}'; x text;
  v_old_start timestamptz; v_new boolean; v_thread uuid; r record; v_ids_json jsonb;
begin
  me := public.require_role(array['staff', 'superadmin']);
  v_start := nullif(p ->> 'startsAt', '')::timestamptz;
  v_dur := coalesce(nullif(p ->> 'durationMin', '')::int, 30);
  if v_start is null then raise exception 'Pick the date and time.' using errcode = '22023'; end if;
  if v_dur not between 15 and 240 then raise exception 'Meetings are 15 minutes to 4 hours.' using errcode = '22023'; end if;
  v_ids_json := coalesce(p -> 'participantIds', '[]'::jsonb);
  if jsonb_typeof(v_ids_json) <> 'array' or jsonb_array_length(v_ids_json) > 20 then raise exception 'Invite up to 20 people.' using errcode = '22023'; end if;
  for x in select jsonb_array_elements_text(v_ids_json) loop
    select * into u from public.profiles where id = x::uuid and active;
    if u.id is null then raise exception 'One of the people is not an active user.' using errcode = '22023'; end if;
    if not (u.id = any (v_ids)) then v_ids := v_ids || u.id; end if;
  end loop;
  if nullif(p ->> 'id', '') is null then
    if v_start < now() then raise exception 'Pick a time in the future.' using errcode = '22023'; end if;
    if v_start > now() + interval '1 year' then raise exception 'Pick a time within the next year.' using errcode = '22023'; end if;
    if char_length(trim(coalesce(p ->> 'title', ''))) not between 3 and 160 then raise exception 'Give the meeting a title.' using errcode = '22023'; end if;
    if not public.meeting_link_allowed(p, me) then raise exception 'The linked request was not found.' using errcode = 'P0002'; end if;
    if cardinality(array_remove(v_ids, me.id)) = 0 then raise exception 'Invite at least one person.' using errcode = '22023'; end if;
    insert into public.meetings (ref, title, agenda, status, starts_at, duration_min, host_id, enquiry_id, project_id, ticket_id, order_id, loan_id)
    values (public.next_ref('MTG'), trim(p ->> 'title'), left(trim(coalesce(p ->> 'agenda', '')), 2000), 'scheduled', v_start, v_dur, me.id,
            nullif(p ->> 'enquiryId', '')::uuid, nullif(p ->> 'projectId', '')::uuid, nullif(p ->> 'ticketId', '')::uuid,
            nullif(p ->> 'orderId', '')::uuid, nullif(p ->> 'loanId', '')::uuid)
    returning * into m;
    v_new := true;
  else
    select * into m from public.meetings where id = (p ->> 'id')::uuid for update;
    if m.id is null then raise exception 'Meeting not found.' using errcode = 'P0002'; end if;
    if m.status in ('ended', 'cancelled') then raise exception 'This meeting is %.', m.status using errcode = '22023'; end if;
    if m.status = 'live' and v_start is distinct from m.starts_at then raise exception 'This meeting is already running.' using errcode = '22023'; end if;
    if v_start is distinct from m.starts_at and v_start < now() then raise exception 'Pick a time in the future.' using errcode = '22023'; end if;
    v_old_start := m.starts_at;
    v_new := m.status = 'requested';
    update public.meetings set
      title = coalesce(left(nullif(trim(p ->> 'title'), ''), 160), title), agenda = coalesce(left(p ->> 'agenda', 2000), agenda),
      starts_at = v_start, duration_min = v_dur, status = case when status = 'requested' then 'scheduled' else status end,
      host_id = coalesce(host_id, me.id), updated_at = now()
    where id = m.id returning * into m;
  end if;
  -- The team host is always in the meeting; outside people are invited
  insert into public.meeting_participants (meeting_id, user_id, side, response) values (m.id, me.id, 'team', 'accepted') on conflict do nothing;
  for r in select pr.* from public.profiles pr where pr.id = any (v_ids) loop
    insert into public.meeting_participants (meeting_id, user_id, side, response)
    values (m.id, r.id, public.side_of(r.role), case when r.role in ('staff', 'superadmin') then 'accepted' else 'invited' end)
    on conflict (meeting_id, user_id) do nothing;
  end loop;
  if p ? 'participantIds' then
    delete from public.meeting_participants where meeting_id = m.id and user_id <> me.id and user_id <> coalesce(m.requested_by, me.id) and not (user_id = any (v_ids));
  end if;
  -- Emails and a note in the related chat
  if v_new or v_old_start is distinct from m.starts_at then
    for r in select mp.user_id from public.meeting_participants mp where mp.meeting_id = m.id and mp.side <> 'team' loop
      perform public.enqueue_email(r.user_id, null, 'update',
        case when v_new then 'Meeting ' || m.ref || ': ' else 'Meeting moved: ' end || m.title,
        case when v_new then 'Jaipur Technology invited you to a meeting on the portal.' else 'Jaipur Technology moved your meeting.' end
        || E'\n\n' || m.title || E'\nWhen: ' || public.ist(m.starts_at) || ' (' || m.duration_min || ' minutes)'
        || coalesce(E'\nAgenda: ' || nullif(left(m.agenda, 600), ''), '')
        || E'\n\nJoin from the Meetings page in the portal, up to 15 minutes before the start. You need a browser with a camera or microphone.',
        m.ref, '/meetings/' || m.id);
    end loop;
    v_thread := public.meeting_thread(m);
    if v_thread is not null then
      perform public.chat_system_message(v_thread, case when v_new then 'Meeting ' else 'Meeting moved: ' end || m.ref || ' · ' || m.title || ', '
        || public.ist(m.starts_at) || '. Join from Meetings in the portal.');
    end if;
  end if;
  return public.meeting_json(m, me.id, true);
end $$;

create or replace function public.respond_meeting(p_id uuid, p_response text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.meetings;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  if p_response not in ('accepted', 'declined') then raise exception 'Accept or decline.' using errcode = '22023'; end if;
  select * into m from public.meetings where id = p_id;
  if m.id is null or not exists (select 1 from public.meeting_participants where meeting_id = m.id and user_id = me.id) then
    raise exception 'Meeting not found.' using errcode = 'P0002';
  end if;
  if m.status not in ('scheduled', 'requested', 'live') then raise exception 'This meeting is %.', m.status using errcode = '22023'; end if;
  update public.meeting_participants set response = p_response where meeting_id = m.id and user_id = me.id;
  if p_response = 'declined' then
    perform public.notify_team(me.full_name || ' can''t make ' || m.ref, me.full_name || ' declined ' || m.title || ' on ' || public.ist(m.starts_at) || '.', m.ref, '/meetings/' || m.id);
  end if;
  return public.meeting_json(m, me.id, me.role in ('staff', 'superadmin'));
end $$;

create or replace function public.team_cancel_meeting(p_id uuid, p_reason text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.meetings; r record; v_thread uuid;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into m from public.meetings where id = p_id for update;
  if m.id is null then raise exception 'Meeting not found.' using errcode = 'P0002'; end if;
  if m.status in ('ended', 'cancelled') then raise exception 'This meeting is already %.', m.status using errcode = '22023'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Say why, so the people invited know.' using errcode = '22023'; end if;
  update public.meetings set status = 'cancelled', cancel_reason = left(trim(p_reason), 500), updated_at = now() where id = m.id returning * into m;
  for r in select mp.user_id from public.meeting_participants mp where mp.meeting_id = m.id and mp.side <> 'team' loop
    perform public.enqueue_email(r.user_id, null, 'update', 'Meeting cancelled: ' || m.title,
      'Jaipur Technology cancelled ' || m.ref || ' (' || m.title || ')' || coalesce(', planned for ' || public.ist(m.starts_at), '') || E'.\n\nReason: ' || m.cancel_reason,
      m.ref, '/meetings/' || m.id);
  end loop;
  v_thread := public.meeting_thread(m);
  if v_thread is not null then perform public.chat_system_message(v_thread, 'Meeting ' || m.ref || ' was cancelled: ' || m.cancel_reason); end if;
  return public.meeting_json(m, me.id, true);
end $$;

-- Team: close the meeting and share notes with everyone in it (Rules R10.5)
create or replace function public.team_end_meeting(p_id uuid, p_notes text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.meetings; r record; v_thread uuid;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into m from public.meetings where id = p_id for update;
  if m.id is null then raise exception 'Meeting not found.' using errcode = 'P0002'; end if;
  if m.status not in ('scheduled', 'live', 'ended') then raise exception 'This meeting is %.', m.status using errcode = '22023'; end if;
  if m.status = 'scheduled' and now() < m.starts_at then raise exception 'This meeting has not started yet.' using errcode = '22023'; end if;
  if char_length(coalesce(p_notes, '')) > 4000 then raise exception 'Keep the notes under 4,000 characters.' using errcode = '22023'; end if;
  update public.meetings set status = 'ended', notes = trim(coalesce(p_notes, '')), ended_at = coalesce(ended_at, now()), updated_at = now()
  where id = m.id returning * into m;
  if m.notes <> '' then
    for r in select mp.user_id from public.meeting_participants mp where mp.meeting_id = m.id and mp.side <> 'team' and mp.response <> 'declined' loop
      perform public.enqueue_email(r.user_id, null, 'update', 'Notes from ' || m.title,
        'Here are Jaipur Technology''s notes from ' || m.ref || E':\n\n' || left(m.notes, 3000), m.ref, '/meetings/' || m.id);
    end loop;
    v_thread := public.meeting_thread(m);
    if v_thread is not null then perform public.chat_system_message(v_thread, 'Notes from meeting ' || m.ref || E':\n' || left(m.notes, 3500)); end if;
  end if;
  return public.meeting_json(m, me.id, true);
end $$;

create or replace function public.meeting_detail(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; m public.meetings; v_team boolean;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  select * into m from public.meetings where id = p_id
    and (v_team or exists (select 1 from public.meeting_participants where meeting_id = p_id and user_id = me.id));
  if m.id is null then raise exception 'Meeting not found.' using errcode = 'P0002'; end if;
  return public.meeting_json(m, me.id, v_team);
end $$;

-- p_scope: 'upcoming' | 'requested' | 'past' | 'all'. People see their own; the team sees every meeting.
create or replace function public.list_meetings(p_scope text default 'upcoming') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; v_team boolean;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  return coalesce((
    select jsonb_agg(public.meeting_json(m, me.id, v_team) order by
             case when p_scope = 'past' then extract(epoch from coalesce(m.starts_at, m.created_at)) * -1 else extract(epoch from coalesce(m.starts_at, m.created_at)) end)
    from (select * from public.meetings m
          where (v_team or exists (select 1 from public.meeting_participants mp where mp.meeting_id = m.id and mp.user_id = me.id))
            and case p_scope
                  when 'upcoming' then m.status in ('scheduled', 'live') and m.starts_at + make_interval(mins => m.duration_min) + interval '60 minutes' >= now()
                  when 'requested' then m.status = 'requested'
                  when 'past' then m.status in ('ended', 'cancelled') or (m.status in ('scheduled', 'live') and m.starts_at + make_interval(mins => m.duration_min) + interval '60 minutes' < now())
                  else true end
          order by coalesce(m.starts_at, m.created_at) desc limit 200) m
  ), '[]'::jsonb);
end $$;

-- Checked by api/meetings/join.js, as the person joining, before it makes a video pass (Rules R10.3)
create or replace function public.meeting_join(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.meetings; v_team boolean; mp public.meeting_participants;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  select * into m from public.meetings where id = p_id for update;
  select * into mp from public.meeting_participants where meeting_id = p_id and user_id = me.id;
  if m.id is null or (mp.user_id is null and not v_team) then raise exception 'Meeting not found.' using errcode = 'P0002'; end if;
  if mp.response = 'declined' then raise exception 'You declined this meeting. Accept it first to join.' using errcode = '22023'; end if;
  if m.status = 'cancelled' then raise exception 'This meeting was cancelled.' using errcode = '22023'; end if;
  if m.status = 'ended' then raise exception 'This meeting has ended.' using errcode = '22023'; end if;
  if m.status = 'requested' then raise exception 'Jaipur Technology has not scheduled this meeting yet.' using errcode = '22023'; end if;
  if now() < m.starts_at - interval '15 minutes' then
    raise exception 'The room opens 15 minutes before the start, at %.', public.ist(m.starts_at - interval '15 minutes') using errcode = '22023';
  end if;
  if not public.meeting_window_open(m) then raise exception 'This meeting''s time has passed.' using errcode = '22023'; end if;
  if mp.user_id is null then
    insert into public.meeting_participants (meeting_id, user_id, side, response) values (m.id, me.id, 'team', 'accepted');
  end if;
  update public.meeting_participants set first_joined_at = coalesce(first_joined_at, now()), last_joined_at = now(),
    response = case when response = 'invited' then 'accepted' else response end
  where meeting_id = m.id and user_id = me.id;
  update public.meetings set status = 'live', started_at = coalesce(started_at, now()), updated_at = now() where id = m.id;
  return jsonb_build_object('roomName', m.room_name, 'ref', m.ref, 'title', m.title,
    'userName', me.full_name || case when v_team then ' · Jaipur Technology' when coalesce(me.company, '') <> '' then ' · ' || me.company else '' end,
    'userId', me.id, 'isHost', v_team,
    'notBefore', extract(epoch from m.starts_at - interval '15 minutes')::bigint,
    'expiresAt', extract(epoch from m.starts_at + make_interval(mins => m.duration_min) + interval '60 minutes')::bigint);
end $$;

-- ───────────────────────────── Dashboards ─────────────────────────────

create or replace function public.admin_attention() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'enquiriesNew', (select count(*) from public.enquiries where status = 'submitted'),
    'briefsReady', (select count(*) from public.enquiries e join public.enquiry_briefs b on b.enquiry_id = e.id
                    where e.status = 'gathering_details' and b.goal <> '' and b.scope <> '' and b.budget_text <> '' and b.timeline_text <> ''),
    'proposalsDeclined', (select count(*) from public.enquiries where status = 'proposal_declined'),
    'meetingRequests', (select count(*) from public.meetings where status = 'requested'),
    'meetingsToday', (select count(*) from public.meetings where status in ('scheduled', 'live')
                      and (starts_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date),
    'loansToRoute', (select count(*) from public.loan_requests where status = 'submitted'),
    'ordersToForward', (select count(*) from public.market_requests where status = 'placed' and forwarded_at is null),
    'providerApplications', (select count(*) from public.seller_access where status = 'pending'),
    'ticketsOpen', (select count(*) from public.support_tickets where status in ('open', 'in_progress')),
    'ticketsOverdue', (select count(*) from public.support_tickets where first_response_at is null and status not in ('resolved', 'closed') and now() > first_response_due),
    'servicesDown', (select count(*) from public.customer_services where status = 'active' and health in ('down', 'degraded')),
    'deliveriesFailed', (select count(*) from public.deliveries where status = 'failed'),
    'projectsInReview', (select count(*) from public.projects where status = 'review'),
    'emailsFailed', (select count(*) from public.email_outbox where status = 'failed'),
    'emailsQueued', (select count(*) from public.email_outbox where status = 'queued'),
    'chatsAwaiting', public.chat_unread_total());
end $$;

-- ───────────────────────────── Lists that stay fast with lakhs of rows ─────────────────────────────
-- Found by the 1 lakh user load test (LOADTEST.md). The team's lists show the
-- 300 that need attention first; anything older is found with admin_find_work.

create or replace function public.admin_market_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.market_json(m, 'admin') order by (m.status = 'placed') desc, m.created_at desc)
                   from (select * from public.market_requests
                         order by (status = 'placed') desc, (status in ('forwarded', 'accepted')) desc, created_at desc limit 300) m), '[]'::jsonb);
end $$;

create or replace function public.admin_projects() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.project_json(p, 'team') order by (p.status in ('completed', 'cancelled')), p.updated_at desc)
                   from (select * from public.projects order by (status in ('completed', 'cancelled')), updated_at desc limit 300) p), '[]'::jsonb);
end $$;

create or replace function public.admin_tickets(p_filter text default 'open') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.ticket_json(k, 'team') order by
                     (k.first_response_at is null and k.status not in ('resolved', 'closed') and now() > k.first_response_due) desc,
                     (k.status in ('resolved', 'closed')), array_position(array['urgent', 'high', 'normal', 'low'], k.priority), k.created_at)
                   from (select * from public.support_tickets t
                         where p_filter = 'all' or (p_filter = 'open' and t.status not in ('resolved', 'closed')) or t.status = p_filter
                         order by (t.first_response_at is null and t.status not in ('resolved', 'closed') and now() > t.first_response_due) desc,
                                  (t.status in ('resolved', 'closed')), array_position(array['urgent', 'high', 'normal', 'low'], t.priority), t.created_at
                         limit 300) k), '[]'::jsonb);
end $$;

create or replace function public.admin_deliveries() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.delivery_json(d, 'team') order by (d.status in ('delivered', 'returned')), d.updated_at desc)
                   from (select * from public.deliveries order by (status in ('delivered', 'returned')), updated_at desc limit 300) d), '[]'::jsonb);
end $$;

create or replace function public.admin_services() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.service_json(s, 'team') order by (s.health = 'operational'), s.name)
                   from (select * from public.customer_services
                         order by (status = 'active' and health in ('down', 'degraded')) desc, (status <> 'active'), updated_at desc limit 300) s), '[]'::jsonb);
end $$;

-- A person's own chats start from the chats they are in, not from every chat
create or replace function public.my_chats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; v_team boolean;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  v_team := me.role in ('staff', 'superadmin');
  if v_team then
    return coalesce((select jsonb_agg(public.thread_json(t, me.id, true) order by t.last_message_at desc)
                     from (select * from public.chat_threads order by last_message_at desc limit 300) t), '[]'::jsonb);
  end if;
  return coalesce((select jsonb_agg(public.thread_json(t, me.id, false) order by t.last_message_at desc)
                   from (select t.* from public.chat_participants cp join public.chat_threads t on t.id = cp.thread_id
                         where cp.user_id = me.id order by t.last_message_at desc limit 300) t), '[]'::jsonb);
end $$;

-- Find any piece of work by its reference, company or person (the lists above show only 300)
create or replace function public.admin_find_work(p_q text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_q text := lower(trim(coalesce(p_q, ''))); v_like text;
begin
  perform public.require_role(array['staff', 'superadmin']);
  if char_length(v_q) < 3 then raise exception 'Type at least 3 letters or a reference like GRW-109.' using errcode = '22023'; end if;
  v_like := '%' || replace(replace(v_q, '%', ''), '_', '') || '%';
  return coalesce((select jsonb_agg(x) from (
    (select jsonb_build_object('kind', 'enquiry', 'id', e.id, 'ref', e.ref, 'title', e.item, 'who', e.company, 'status', e.status, 'at', e.created_at) x
     from public.enquiries e where lower(e.ref) = v_q or lower(e.company) like v_like order by e.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'loan', 'id', l.id, 'ref', l.ref, 'title', l.offer_title, 'who', l.company, 'status', l.status, 'at', l.created_at)
     from public.loan_requests l where lower(l.ref) = v_q or lower(l.company) like v_like order by l.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'order', 'id', m.id, 'ref', m.ref, 'title', m.listing_title, 'who', m.company, 'status', m.status, 'at', m.created_at)
     from public.market_requests m where lower(m.ref) = v_q or lower(m.company) like v_like order by m.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'project', 'id', p.id, 'ref', p.ref, 'title', p.title, 'who', c.company, 'status', p.status, 'at', p.created_at)
     from public.projects p join public.profiles c on c.id = p.customer_id where lower(p.ref) = v_q or lower(p.title) like v_like or lower(c.company) like v_like
     order by p.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'ticket', 'id', k.id, 'ref', k.ref, 'title', k.subject, 'who', c.company, 'status', k.status, 'at', k.created_at)
     from public.support_tickets k join public.profiles c on c.id = k.opener_id where lower(k.ref) = v_q or lower(k.subject) like v_like
     order by k.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'delivery', 'id', d.id, 'ref', d.ref, 'title', d.items, 'who', c.company, 'status', d.status, 'at', d.created_at)
     from public.deliveries d join public.profiles c on c.id = d.customer_id where lower(d.ref) = v_q or lower(d.tracking_no) = v_q
     order by d.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'service', 'id', s.id, 'ref', s.ref, 'title', s.name, 'who', c.company, 'status', s.health, 'at', s.created_at)
     from public.customer_services s join public.profiles c on c.id = s.customer_id where lower(s.ref) = v_q or lower(s.name) like v_like
     order by s.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'meeting', 'id', mt.id, 'ref', mt.ref, 'title', mt.title, 'who', '', 'status', mt.status, 'at', mt.created_at)
     from public.meetings mt where lower(mt.ref) = v_q or lower(mt.title) like v_like order by mt.created_at desc limit 15)
  ) s), '[]'::jsonb);
end $$;

-- Bank officers: everything waiting on them, plus their 300 most recent decisions
create or replace function public.partner_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['partner']);
  return jsonb_build_object(
    'bank', (select jsonb_build_object('id', b.id, 'name', b.name, 'shortName', b.short_name, 'kind', b.kind) from public.banks b where b.id = me.bank_id),
    'offers', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'title', o.title, 'rate', o.rate, 'cap', o.cap, 'description', o.description, 'active', o.active, 'category', o.category) order by o.created_at)
                        from public.loan_offers o where o.bank_id = me.bank_id), '[]'::jsonb),
    'loans', coalesce((select jsonb_agg(public.loan_json(l, 'partner') order by l.routed_at desc nulls last)
                       from (select * from public.loan_requests l
                             where l.bank_id = me.bank_id and l.status in ('routed', 'term_sheet_issued')
                             union all
                             (select * from public.loan_requests l
                              where l.bank_id = me.bank_id and l.status in ('approved', 'declined')
                              order by l.decided_at desc nulls last limit 300)) l), '[]'::jsonb)
  );
end $$;

-- Tracking: the same numbers, counted once per table instead of once per person
create or replace function public.admin_tracking() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'people', (select jsonb_object_agg(role, n) from (select role, count(*) n from public.profiles where active group by role) r),
    'activeNow', (select count(*) from public.profiles where active and last_seen_at > now() - interval '15 minutes'),
    'pipeline', jsonb_build_object(
      'enquiries', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.enquiries group by status) x),
      'enquiriesByPillar', (select coalesce(jsonb_object_agg(pillar, n), '{}') from (select pillar, count(*) n from public.enquiries group by pillar) x),
      'loans', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.loan_requests group by status) x),
      'orders', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.market_requests group by status) x),
      'projects', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.projects group by status) x),
      'deliveries', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.deliveries group by status) x),
      'services', (select coalesce(jsonb_object_agg(health, n), '{}') from (select health, count(*) n from public.customer_services where status = 'active' group by health) x),
      'tickets', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.support_tickets group by status) x),
      'ticketsOverdue', (select count(*) from public.support_tickets where first_response_at is null and status not in ('resolved', 'closed') and now() > first_response_due),
      'emails', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.email_outbox group by status) x),
      'providerApplications', (select coalesce(jsonb_object_agg(status, n), '{}') from (select status, count(*) n from public.seller_access group by status) x)),
    'providers', coalesce((
      with o as (select seller_id id, count(*) filter (where status = 'placed') waiting, count(*) filter (where status = 'forwarded') new_,
                        count(*) filter (where status = 'accepted') acc, count(*) filter (where status = 'fulfilled') ful,
                        count(*) filter (where status = 'declined') dec, count(*) filter (where payout_status = 'pending') pay
                 from public.market_requests where seller_id is not null group by seller_id),
           pj as (select pm.user_id id, count(*) filter (where pr.status not in ('completed', 'cancelled')) act, count(*) filter (where pr.status = 'completed') done,
                         count(*) filter (where pm.payout_status = 'pending') pay
                  from public.project_members pm join public.projects pr on pr.id = pm.project_id group by pm.user_id),
           dl as (select shipper_id id, count(*) filter (where status not in ('delivered', 'returned')) open_ from public.deliveries where shipper_id is not null group by shipper_id),
           sv as (select provider_id id, count(*) filter (where status = 'active') n, count(*) filter (where status = 'active' and health in ('down', 'degraded')) down
                  from public.customer_services where provider_id is not null group by provider_id),
           tk as (select assigned_to id, count(*) filter (where status not in ('resolved', 'closed')) n from public.support_tickets where assigned_to is not null group by assigned_to),
           li as (select owner_id id, count(*) filter (where active and not hidden_by_admin) n from public.listings group by owner_id)
      select jsonb_agg(x order by (x ->> 'workload')::int desc, x ->> 'name') from (
        select public.user_json(p.id) || public.provider_profile_json(p.id) || jsonb_build_object(
          'listingsLive', coalesce(li.n, 0), 'ordersWaitingForTeam', coalesce(o.waiting, 0), 'ordersNew', coalesce(o.new_, 0),
          'ordersAccepted', coalesce(o.acc, 0), 'ordersFulfilled', coalesce(o.ful, 0), 'ordersDeclined', coalesce(o.dec, 0),
          'projectsActive', coalesce(pj.act, 0), 'projectsDone', coalesce(pj.done, 0), 'deliveriesOpen', coalesce(dl.open_, 0),
          'services', coalesce(sv.n, 0), 'servicesDown', coalesce(sv.down, 0), 'ticketsOpen', coalesce(tk.n, 0),
          'payoutsPending', coalesce(o.pay, 0) + coalesce(pj.pay, 0),
          'workload', coalesce(o.new_, 0) + coalesce(o.acc, 0) + coalesce(pj.act, 0) + coalesce(dl.open_, 0)) x
        from public.profiles p
        left join o on o.id = p.id left join pj on pj.id = p.id left join dl on dl.id = p.id
        left join sv on sv.id = p.id left join tk on tk.id = p.id left join li on li.id = p.id
        where p.role = 'provider' and p.active
        order by coalesce(o.new_, 0) + coalesce(o.acc, 0) + coalesce(pj.act, 0) + coalesce(dl.open_, 0) desc limit 300) s), '[]'::jsonb),
    'banks', coalesce((
      with l as (select bank_id id, count(*) filter (where status = 'submitted') waiting, count(*) filter (where status = 'routed') awaiting,
                        count(*) filter (where status = 'term_sheet_issued') ts, count(*) filter (where status = 'approved') ok,
                        count(*) filter (where status = 'declined') no, coalesce(sum(amount_rupees) filter (where status = 'approved'), 0) rupees,
                        round(extract(epoch from avg(decided_at - routed_at) filter (where decided_at is not null and routed_at is not null)) / 3600) hours
                 from public.loan_requests group by bank_id)
      select jsonb_agg(jsonb_build_object(
        'id', b.id, 'name', b.name, 'shortName', b.short_name, 'kind', b.kind, 'active', b.active,
        'officers', (select count(*) from public.profiles p where p.bank_id = b.id and p.role = 'partner' and p.active),
        'offersLive', (select count(*) from public.loan_offers o where o.bank_id = b.id and o.active),
        'waitingForTeam', coalesce(l.waiting, 0), 'awaitingBank', coalesce(l.awaiting, 0), 'termSheets', coalesce(l.ts, 0),
        'approved', coalesce(l.ok, 0), 'declined', coalesce(l.no, 0), 'approvedRupees', coalesce(l.rupees, 0), 'avgDecisionHours', l.hours)
        order by b.name) from public.banks b left join l on l.id = b.id), '[]'::jsonb),
    'customers', null);
end $$;

-- The 200 busiest customers of the last 90 days, loaded only when the team opens that view
create or replace function public.admin_tracking_customers() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((
      with a as (
        select user_id id, count(*) e, 0 l, 0 o, 0 pr, 0 s, 0 k from public.enquiries where created_at > now() - interval '90 days' group by user_id
        union all select user_id, 0, count(*), 0, 0, 0, 0 from public.loan_requests where created_at > now() - interval '90 days' group by user_id
        union all select buyer_id, 0, 0, count(*), 0, 0, 0 from public.market_requests where created_at > now() - interval '90 days' group by buyer_id
        union all select customer_id, 0, 0, 0, count(*), 0, 0 from public.projects where created_at > now() - interval '90 days' group by customer_id
        union all select customer_id, 0, 0, 0, 0, count(*), 0 from public.customer_services where status = 'active' and created_at > now() - interval '90 days' group by customer_id
        union all select opener_id, 0, 0, 0, 0, 0, count(*) from public.support_tickets where status not in ('resolved', 'closed') group by opener_id),
      t as (select id, sum(e) e, sum(l) l, sum(o) o, sum(pr) pr, sum(s) s, sum(k) k, sum(e + l + o + pr + s + k) total from a group by id)
      select jsonb_agg(x order by (x ->> 'total')::int desc, x ->> 'name') from (
        select public.user_json(p.id) || jsonb_build_object('enquiries', t.e, 'loans', t.l, 'orders', t.o, 'projects', t.pr, 'services', t.s,
                                                            'ticketsOpen', t.k, 'total', t.total) x
        from t join public.profiles p on p.id = t.id
        where p.role = 'customer' and p.active
        order by t.total desc limit 200) s), '[]'::jsonb);
end $$;

-- ───────────────────────────── Grants ─────────────────────────────

do $$
declare f text;
begin
  foreach f in array array[
    'enquiry_detail(uuid)', 'open_enquiry_chat(uuid)', 'team_start_discovery(uuid,text)', 'save_enquiry_brief(uuid,jsonb)',
    'team_send_proposal(uuid,jsonb)', 'team_withdraw_proposal(uuid)', 'decide_proposal(uuid,text,text)',
    'withdraw_request(text,uuid)', 'admin_update_enquiry(uuid,text,text,text,text)', 'admin_requests(text,integer,text)',
    'request_meeting(jsonb)', 'team_schedule_meeting(jsonb)', 'respond_meeting(uuid,text)', 'team_cancel_meeting(uuid,text)',
    'team_end_meeting(uuid,text)', 'meeting_detail(uuid)', 'list_meetings(text)', 'meeting_join(uuid)',
    'admin_attention()', 'chat_unread_total()', 'admin_find_work(text)', 'my_chats()', 'admin_market_requests()', 'admin_projects()',
    'admin_tickets(text)', 'admin_deliveries()', 'admin_services()', 'partner_overview()', 'admin_tracking()', 'admin_tracking_customers()'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  execute 'grant execute on function public.is_meeting_member(uuid) to anon, authenticated';
  execute 'grant execute on function public.owns_enquiry(uuid) to anon, authenticated';
  foreach f in array array[
    'team_chat_message(uuid,public.profiles,text)', 'brief_json(public.enquiry_briefs)', 'proposal_json(public.enquiry_proposals)',
    'meeting_window_open(public.meetings)', 'meeting_link(public.meetings)', 'meeting_brief(public.meetings)',
    'meeting_json(public.meetings,uuid,boolean)', 'meeting_link_allowed(jsonb,public.profiles)', 'meeting_thread(public.meetings)',
    'open_enquiry_chat_internal(uuid)', 'chat_sync(uuid)', 'chat_thread_for(text,uuid,text,uuid)', 'thread_json(public.chat_threads,uuid,boolean)',
    'trg_enquiry_email()'
  ] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;

-- ───────────────────────────── Faster read rules ─────────────────────────────
-- Speed: let Postgres work out "am I on the team?" and "who am I?" once per query instead of once per row.
-- Rewrites every read rule in the public schema that calls is_team(), is_superadmin(), my_bank() or auth.uid() directly.
-- Safe to run again: calls that are already wrapped are left as they are.
do $$
declare
  r record; q text; c text;
  pat constant text := '(?<!SELECT )((public\.)?(is_team|is_superadmin|my_bank)\(\)|auth\.uid\(\))';
begin
  for r in select * from pg_policies where schemaname = 'public' loop
    q := r.qual; c := r.with_check;
    if q is not null and q ~ pat then
      q := regexp_replace(q, pat, '(select \1)', 'g');
      execute format('alter policy %I on public.%I using (%s)', r.policyname, r.tablename, q);
    end if;
    if c is not null and c ~ pat then
      c := regexp_replace(c, pat, '(select \1)', 'g');
      execute format('alter policy %I on public.%I with check (%s)', r.policyname, r.tablename, c);
    end if;
  end loop;
end $$;

-- ════════════ Part 5: seed_demo_data(), used only by npm run seed ════════════

-- Demo data loader. Only the service role can run it (scripts/seed.mjs calls it after
-- creating the demo sign-ins). It wipes requests, offers and banks, then loads the data
-- shown in the Stitch screens. Safe to run again.
create or replace function public.seed_demo_data() returns text
language plpgsql security definer set search_path = public as $$
declare
  v_admin uuid; v_vikram uuid; v_meera uuid; v_rohan uuid; v_ananya uuid;
  v_hdfc uuid; v_sidbi uuid; v_icici uuid; v_sbi uuid;
  o_hdfc uuid; o_sidbi uuid;
  v_missing text;
begin
  select string_agg(e, ', ') into v_missing from unnest(array[
    'arjun.sharma@jaipurtech.in', 'vikram@aravalliprecision.in', 'meera@sitapuraauto.in', 'rohan@kukasforgings.in',
    'ananya@bhiwadisteel.in', 'credit.desk@hdfcbank-partner.in', 'machinery@sidbi-partner.in',
    'corporate@icici-partner.in', 'sme@sbi-partner.in']) e
  where not exists (select 1 from public.profiles p where p.email = e);
  if v_missing is not null then
    raise exception 'Create these sign-ins first (scripts/seed.mjs does it): %', v_missing;
  end if;

  delete from public.loan_requests;
  delete from public.enquiries;
  update public.profiles set bank_id = null, role = 'customer' where role = 'partner';
  delete from public.loan_offers;
  delete from public.banks;
  update public.ref_counters set last_value = case prefix when 'GRW' then 108 when 'RUN' then 209 when 'VIS' then 304 when 'FCO' then 500 when 'FIN' then 414 else last_value end;
  update public.portal_content set pillars = (select pillars from public.portal_content where key = 'default_pillars') where key = 'pillars';

  insert into public.banks (name, short_name) values ('HDFC Bank Industrial Desk', 'HDFC') returning id into v_hdfc;
  insert into public.banks (name, short_name) values ('SIDBI Machinery Finance', 'SIDBI') returning id into v_sidbi;
  insert into public.banks (name, short_name) values ('ICICI Corporate Credit', 'ICICI') returning id into v_icici;
  insert into public.banks (name, short_name) values ('State Bank of India SME', 'SBI') returning id into v_sbi;

  update public.profiles set role = 'superadmin', active = true, full_name = 'Arjun Sharma', company = 'Jaipur Technology', job_title = 'Director of Operations', phone = '+91 98290 44120', last_seen_at = now() - interval '1 minute'
    where email = 'arjun.sharma@jaipurtech.in' returning id into v_admin;
  update public.profiles set role = 'customer', active = true, full_name = 'Vikram Rathore', company = 'Aravalli Precision Works', pillar_interest = 'grow', last_seen_at = now() - interval '2 minutes'
    where email = 'vikram@aravalliprecision.in' returning id into v_vikram;
  update public.profiles set role = 'customer', active = true, full_name = 'Meera Kulkarni', company = 'Sitapura Auto Parts', pillar_interest = 'run', last_seen_at = now() - interval '9 minutes'
    where email = 'meera@sitapuraauto.in' returning id into v_meera;
  update public.profiles set role = 'customer', active = true, full_name = 'Rohan Deshmukh', company = 'Kukas Forgings Pvt Ltd', pillar_interest = 'visibility', last_seen_at = now() - interval '24 minutes'
    where email = 'rohan@kukasforgings.in' returning id into v_rohan;
  update public.profiles set role = 'customer', active = true, full_name = 'Ananya Verma', company = 'Bhiwadi Steel Tubes', pillar_interest = 'finance', last_seen_at = now() - interval '41 minutes'
    where email = 'ananya@bhiwadisteel.in' returning id into v_ananya;
  update public.profiles set role = 'partner', active = true, bank_id = v_hdfc, full_name = 'Neha Agarwal', company = 'HDFC Bank Industrial Desk', job_title = 'Credit Manager' where email = 'credit.desk@hdfcbank-partner.in';
  update public.profiles set role = 'partner', active = true, bank_id = v_sidbi, full_name = 'Sanjay Iyer', company = 'SIDBI Machinery Finance', job_title = 'Relationship Manager' where email = 'machinery@sidbi-partner.in';
  update public.profiles set role = 'partner', active = true, bank_id = v_icici, full_name = 'Kavita Menon', company = 'ICICI Corporate Credit', job_title = 'Credit Officer' where email = 'corporate@icici-partner.in';
  update public.profiles set role = 'partner', active = true, bank_id = v_sbi, full_name = 'Rajesh Gupta', company = 'State Bank of India SME', job_title = 'SME Branch Head' where email = 'sme@sbi-partner.in';

  insert into public.loan_offers (bank_id, title, rate, cap, description) values
    (v_hdfc, 'HDFC Industrial Equipment Loan', '8.9% p.a.', 'Up to ₹5 Cr · 60-month tenure', 'Term financing for CNC machines, PLC retrofits, and automated assembly lines.') returning id into o_hdfc;
  insert into public.loan_offers (bank_id, title, rate, cap, description) values
    (v_sidbi, 'SIDBI Machinery Modernization Credit', '8.4% p.a.', 'Up to ₹3 Cr · MSME Priority', 'Low-interest credit line tailored for manufacturing upgrades and energy-efficient plant hardware.') returning id into o_sidbi;
  insert into public.loan_offers (bank_id, title, rate, cap, description) values
    (v_icici, 'ICICI Working Capital Line', '9.2% p.a.', 'Revolving OD · 48-hr sanction', 'Flexible overdraft for raw material procurement, vendor payables, and seasonal plant runs.');

  insert into public.enquiries (ref, user_id, pillar, item, item_group, company, contact_email, notes, status, assigned_to, history, created_at) values
    ('GRW-108', v_vikram, 'grow', 'CRM', 'sales', 'Aravalli Precision Works', 'vikram@aravalliprecision.in',
     'CRM and ERP connector for 3 distributors; migrate 4 legacy PLC lines without downtime.', 'in_review', 'Grow Lead Architect',
     jsonb_build_array(
       jsonb_build_object('at', now() - interval '3 hours', 'byName', 'Vikram Rathore', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin'),
       jsonb_build_object('at', now() - interval '1 hour', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'in_review', 'note', 'Assigned to Grow Lead Architect')),
     now() - interval '3 hours'),
    ('VIS-304', v_rohan, 'visibility', 'Tender Discovery', 'intel', 'Kukas Forgings Pvt Ltd', 'rohan@kukasforgings.in',
     'PSU and GeM tenders for forged flanges in West and North India.', 'submitted', '',
     jsonb_build_array(jsonb_build_object('at', now() - interval '24 minutes', 'byName', 'Rohan Deshmukh', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin')),
     now() - interval '24 minutes'),
    ('RUN-208', v_vikram, 'run', 'Inventory', 'ops', 'Aravalli Precision Works', 'vikram@aravalliprecision.in',
     '3 plant licences', 'submitted', '',
     jsonb_build_array(jsonb_build_object('at', now() - interval '95 minutes', 'byName', 'Vikram Rathore', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin')),
     now() - interval '95 minutes'),
    ('RUN-209', v_meera, 'run', 'Attendance', 'people', 'Sitapura Auto Parts', 'meera@sitapuraauto.in',
     'Biometric attendance for 140 staff across 2 shifts at Sitapura Line 2.', 'submitted', '',
     jsonb_build_array(jsonb_build_object('at', now() - interval '9 minutes', 'byName', 'Meera Kulkarni', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin')),
     now() - interval '9 minutes');

  insert into public.loan_requests (ref, user_id, offer_id, bank_id, offer_title, amount_text, amount_rupees, company, purpose, history, created_at) values
    ('FIN-412', v_ananya, o_hdfc, v_hdfc, 'HDFC Industrial Equipment Loan', '₹1.8 Cr', 18000000, 'Bhiwadi Steel Tubes', 'CNC equipment term loan for expansion',
     jsonb_build_array(jsonb_build_object('at', now() - interval '41 minutes', 'byName', 'Ananya Verma', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin for HDFC')),
     now() - interval '41 minutes'),
    ('FIN-413', v_rohan, o_sidbi, v_sidbi, 'SIDBI Machinery Modernization Credit', '₹85 Lakh', 8500000, 'Kukas Forgings Pvt Ltd', 'PLC retrofit',
     jsonb_build_array(jsonb_build_object('at', now() - interval '70 minutes', 'byName', 'Rohan Deshmukh', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin for SIDBI')),
     now() - interval '70 minutes');

  -- One loan already routed to HDFC, so the partner and customer demos show the full journey.
  insert into public.loan_requests (ref, user_id, offer_id, bank_id, offer_title, amount_text, amount_rupees, company, purpose, status, routed_at, history, created_at) values
    ('FIN-414', v_vikram, o_hdfc, v_hdfc, 'HDFC Industrial Equipment Loan', '₹1.5 Cr', 15000000, 'Aravalli Precision Works', 'Hydraulic press line and two CNC machining centres',
     'routed', now() - interval '2 hours',
     jsonb_build_array(
       jsonb_build_object('at', now() - interval '1 day', 'byName', 'Vikram Rathore', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin for HDFC'),
       jsonb_build_object('at', now() - interval '2 hours', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'routed', 'note', 'Documents checked, routed to HDFC Bank Industrial Desk')),
     now() - interval '1 day');

  return 'Demo data loaded';
end $$;

revoke execute on function public.seed_demo_data() from public, anon, authenticated;
grant execute on function public.seed_demo_data() to service_role;

-- ════════════ Part 6: seed_platform_demo(), used only by npm run seed ════════════

-- Demo data for the v0.4 platform: a team member, projects and goals,
-- deliveries, services and their health, support tickets and chats.
-- Called by scripts/seed.mjs after seed_demo_data() and seed_marketplace_demo().
-- Only the service role can run it. It wipes projects, deliveries, services,
-- tickets, chats and the email log, then loads the demo set. No emails are sent
-- while it runs, and the demo domains are added to the email skip list.
create or replace function public.seed_platform_demo() returns text
language plpgsql security definer set search_path = public as $$
declare
  v_admin uuid; v_staff uuid; v_vikram uuid; v_meera uuid; v_rohan uuid; v_ananya uuid; v_apex uuid; v_mech uuid; v_neha uuid;
  o_plc uuid; l_mes uuid; v_fin414 uuid;
  p1 uuid; p2 uuid; p3 uuid; p4 uuid; d1 uuid; s1 uuid; s2 uuid; k1 uuid; k2 uuid; k3 uuid; k4 uuid; t uuid; v_missing text;
begin
  perform set_config('jt.mute_email', 'on', true);
  select string_agg(e, ', ') into v_missing from unnest(array['pooja.rathi@jaipurtech.in', 'sales@apexcontrols.in', 'services@jaipurmechatronics.in']) e
  where not exists (select 1 from public.profiles p where p.email = e);
  if v_missing is not null then
    raise exception 'Create these sign-ins first (scripts/seed.mjs does it): %', v_missing;
  end if;

  if to_regclass('public.meetings') is not null then
    delete from public.meetings;
    update public.ref_counters set last_value = 6003 where prefix = 'MTG';
  end if;
  delete from public.chat_threads;
  delete from public.support_tickets;
  delete from public.service_checks;
  delete from public.customer_services;
  delete from public.deliveries;
  delete from public.projects;
  delete from public.email_outbox;
  update public.ref_counters set last_value = case prefix when 'PRJ' then 2004 when 'DLV' then 3002 when 'SRV' then 4004 when 'SUP' then 5004 else last_value end
  where prefix in ('PRJ', 'DLV', 'SRV', 'SUP');
  update public.platform_settings set email_skip_domains = (
    select array_agg(distinct d) from unnest(email_skip_domains || array['jaipurtech.in', 'aravalliprecision.in', 'sitapuraauto.in', 'kukasforgings.in',
      'bhiwadisteel.in', 'hdfcbank-partner.in', 'sidbi-partner.in', 'icici-partner.in', 'sbi-partner.in', 'apexcontrols.in',
      'jaipurmechatronics.in', 'rajputanasi.in']) d)
  where id;

  select id into v_admin from public.profiles where email = 'arjun.sharma@jaipurtech.in';
  update public.profiles set role = 'staff', active = true, bank_id = null, full_name = 'Pooja Rathi', company = 'Jaipur Technology', job_title = 'Customer Success Lead', last_seen_at = now() - interval '3 minutes'
    where email = 'pooja.rathi@jaipurtech.in' returning id into v_staff;
  select id into v_vikram from public.profiles where email = 'vikram@aravalliprecision.in';
  select id into v_meera from public.profiles where email = 'meera@sitapuraauto.in';
  select id into v_rohan from public.profiles where email = 'rohan@kukasforgings.in';
  select id into v_ananya from public.profiles where email = 'ananya@bhiwadisteel.in';
  select id into v_apex from public.profiles where email = 'sales@apexcontrols.in';
  select id into v_mech from public.profiles where email = 'services@jaipurmechatronics.in';
  select id into v_neha from public.profiles where email = 'credit.desk@hdfcbank-partner.in';
  select id into o_plc from public.market_requests where ref = 'ORD-1001';
  select id into l_mes from public.listings where title = 'PlantPulse MES Core' limit 1;
  select id into v_fin414 from public.loan_requests where ref = 'FIN-414';
  update public.provider_profiles set capabilities = array['service', 'integration', 'visibility'] where user_id = v_mech;

  -- Jaipur Technology's own Run catalogue (Rules R2.5)
  delete from public.listings where by_platform;
  insert into public.listings (owner_id, kind, item_type, category, pillar, title, summary, price_text, provider_name, by_platform, created_at) values
    (v_admin, 'pines', 'service', 'Managed Services', 'run', 'Managed Plant Cloud & Backups', 'Jaipur Technology hosts, patches and backs up your plant apps with a 99.5% uptime target.', '₹9,500 / month', 'Jaipur Technology', true, now() - interval '5 days'),
    (v_admin, 'pines', 'service', 'Managed Services', 'run', 'Run Desk: Support for Your Apps', 'One support desk for every Run app you use, with response targets by priority.', '₹4,000 / month', 'Jaipur Technology', true, now() - interval '5 days');

  -- Projects
  insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, start_on, due_on, source_ref, created_by, created_at, updated_at)
  values ('PRJ-2001', v_vikram, 'grow', 'CRM & ERP Connector for Distributors',
          'CRM for three distributors with a two-way ERP connector, built by Jaipur Mechatronics under Jaipur Technology.',
          'in_progress', '₹6.5 Lakh', current_date - 21, current_date + 24, 'GRW-105', v_admin, now() - interval '21 days', now() - interval '2 hours')
  returning id into p1;
  insert into public.project_members (project_id, user_id, role_label, added_at) values (p1, v_mech, 'Integration partner', now() - interval '21 days');
  insert into public.project_milestones (project_id, title, due_on, status, sort, done_at) values
    (p1, 'Requirements and data map signed off', current_date - 14, 'done', 1, now() - interval '14 days'),
    (p1, 'CRM set up with distributor pipelines', current_date - 4, 'done', 2, now() - interval '5 days'),
    (p1, 'ERP connector: orders and stock sync', current_date + 10, 'in_progress', 3, null),
    (p1, 'User training and go-live', current_date + 24, 'pending', 4, null);
  insert into public.project_updates (project_id, author_id, author_name, author_side, body, visibility, created_at) values
    (p1, v_admin, 'Arjun Sharma', 'team', 'Project started by Jaipur Technology from GRW-105.', 'customer', now() - interval '21 days'),
    (p1, v_mech, 'Priya Shekhawat', 'provider', 'CRM pipelines for all three distributors are live in the test space.', 'customer', now() - interval '5 days'),
    (p1, v_mech, 'Priya Shekhawat', 'provider', 'ERP vendor API is slow on bulk stock reads; batching it nightly.', 'internal', now() - interval '2 days'),
    (p1, v_staff, 'Pooja Rathi', 'team', 'Order sync works end to end in testing. Stock sync is next.', 'customer', now() - interval '2 hours');

  insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, start_on, due_on, goal_metric, goal_target, goal_current, created_by, created_at, updated_at)
  values ('PRJ-2002', v_rohan, 'visibility', 'Tender & Lead Visibility Programme',
          'Monthly tender discovery, catalogue SEO and buyer outreach for forged flanges.',
          'in_progress', '₹45,000 / month', current_date - 40, current_date + 50, 'Qualified tender leads per month', 40, 26, v_admin, now() - interval '40 days', now() - interval '1 day')
  returning id into p2;
  insert into public.project_members (project_id, user_id, role_label, added_at) values (p2, v_mech, 'SEO and catalogue', now() - interval '40 days');
  insert into public.project_milestones (project_id, title, due_on, status, sort, done_at) values
    (p2, 'Catalogue and product pages audit', current_date - 30, 'done', 1, now() - interval '30 days'),
    (p2, 'GeM and CPPP tender alerts live', current_date - 20, 'done', 2, now() - interval '21 days'),
    (p2, 'Reach 40 qualified leads a month', current_date + 50, 'in_progress', 3, null);
  insert into public.project_updates (project_id, author_id, author_name, author_side, body, visibility, created_at) values
    (p2, v_mech, 'Priya Shekhawat', 'provider', 'November closed at 26 qualified leads, up from 11 in October.', 'customer', now() - interval '1 day');

  insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, start_on, due_on, created_by, created_at, updated_at)
  values ('PRJ-2003', v_meera, 'run', 'Attendance & Shift Roster Roll-out',
          'Biometric attendance for 140 staff across two shifts, with terminals supplied by Apex Controls India.',
          'review', '₹2.1 Lakh', current_date - 30, current_date + 2, v_admin, now() - interval '30 days', now() - interval '3 hours')
  returning id into p3;
  insert into public.project_members (project_id, user_id, role_label, added_at) values (p3, v_apex, 'Hardware supplier', now() - interval '30 days');
  insert into public.project_milestones (project_id, title, due_on, status, sort, done_at) values
    (p3, 'Shift rules and roster set up', current_date - 20, 'done', 1, now() - interval '21 days'),
    (p3, 'Six biometric terminals installed', current_date - 6, 'done', 2, now() - interval '6 days'),
    (p3, 'Two weeks of parallel run', current_date - 1, 'done', 3, now() - interval '1 day');
  insert into public.project_updates (project_id, author_id, author_name, author_side, body, visibility, created_at) values
    (p3, v_staff, 'Pooja Rathi', 'team', 'All milestones are done. Please check the attendance reports and accept the work, or ask for changes.', 'customer', now() - interval '3 hours');

  insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, created_by, created_at, updated_at)
  values ('PRJ-2004', v_ananya, 'grow', 'Quotation Automation for Steel Tubes', 'Dynamic tube pricing by grade, size and freight, with PDF quotes.',
          'planning', '₹3.8 Lakh', v_staff, now() - interval '6 hours', now() - interval '6 hours')
  returning id into p4;

  -- Deliveries
  insert into public.deliveries (ref, customer_id, shipper_id, order_id, items, ship_to, status, courier, tracking_no, expected_on, history, created_at, updated_at)
  values ('DLV-3001', v_vikram, v_apex, o_plc, '4 × Aravalli Edge PLC S40', 'Plot G-112, Sitapura Industrial Area, Jaipur 302022',
          'in_transit', 'Safexpress', 'SFX-JPR-448120', current_date + 3,
          jsonb_build_array(
            jsonb_build_object('at', now() - interval '2 days', 'byName', 'Pooja Rathi', 'byRole', 'staff', 'status', 'preparing', 'note', 'Delivery set up by Jaipur Technology'),
            jsonb_build_object('at', now() - interval '1 day', 'byName', 'Karan Mehta (Apex Controls India)', 'byRole', 'provider', 'status', 'dispatched', 'note', 'Packed with test certificates'),
            jsonb_build_object('at', now() - interval '5 hours', 'byName', 'Karan Mehta (Apex Controls India)', 'byRole', 'provider', 'status', 'in_transit', 'note', 'Left the Jaipur hub')),
          now() - interval '2 days', now() - interval '5 hours')
  returning id into d1;
  insert into public.deliveries (ref, customer_id, shipper_id, project_id, items, ship_to, status, courier, tracking_no, expected_on, history, created_at, updated_at)
  values ('DLV-3002', v_meera, v_apex, p3, '6 × biometric attendance terminals', 'Sitapura Auto Parts, Line 2, RIICO Industrial Area, Sitapura, Jaipur 302022',
          'delivered', 'Blue Dart', 'BD-77341209', current_date - 8,
          jsonb_build_array(
            jsonb_build_object('at', now() - interval '12 days', 'byName', 'Pooja Rathi', 'byRole', 'staff', 'status', 'preparing', 'note', 'Delivery set up by Jaipur Technology'),
            jsonb_build_object('at', now() - interval '10 days', 'byName', 'Karan Mehta (Apex Controls India)', 'byRole', 'provider', 'status', 'dispatched', 'note', ''),
            jsonb_build_object('at', now() - interval '8 days', 'byName', 'Karan Mehta (Apex Controls India)', 'byRole', 'provider', 'status', 'delivered', 'note', 'Signed for at the Line 2 gate')),
          now() - interval '12 days', now() - interval '8 days');

  -- Services and health
  insert into public.customer_services (ref, customer_id, provider_id, name, plan, status, health, notes, last_change_at, created_at)
  values ('SRV-4001', v_vikram, v_apex, 'PlantPulse MES Core', 'Annual · 3 lines', 'active', 'operational', '', now() - interval '9 days', now() - interval '60 days') returning id into s1;
  insert into public.customer_services (ref, customer_id, provider_id, name, plan, status, health, notes, last_change_at, created_at)
  values ('SRV-4002', v_meera, null, 'Attendance Cloud', '140 staff · 2 shifts', 'active', 'degraded', 'Hosted by Jaipur Technology', now() - interval '50 minutes', now() - interval '28 days') returning id into s2;
  insert into public.customer_services (ref, customer_id, provider_id, name, plan, status, health, created_at)
  values ('SRV-4003', v_rohan, v_mech, 'Tender Radar Alerts', 'Monthly', 'active', 'operational', now() - interval '35 days');
  insert into public.customer_services (ref, customer_id, provider_id, name, plan, status, health, monitor_url, created_at)
  values ('SRV-4004', v_vikram, null, 'Distributor Portal Hosting', 'Managed Plant Cloud', 'active', 'unknown', 'https://example.com', now() - interval '2 days');
  insert into public.service_events (service_id, health, note, by_name, by_side, created_at) values
    (s1, 'operational', 'Service set up', 'Arjun Sharma', 'team', now() - interval '60 days'),
    (s1, 'maintenance', 'Historian upgrade, 30 minutes', 'Karan Mehta · Apex Controls India', 'provider', now() - interval '9 days' - interval '40 minutes'),
    (s1, 'operational', 'Upgrade finished', 'Karan Mehta · Apex Controls India', 'provider', now() - interval '9 days'),
    (s2, 'operational', 'Service set up', 'Pooja Rathi', 'team', now() - interval '28 days'),
    (s2, 'degraded', 'Punches sync up to 10 minutes late at shift change. We are adding capacity.', 'Pooja Rathi · Jaipur Technology', 'team', now() - interval '50 minutes');

  -- Support tickets (Rules R5)
  insert into public.support_tickets (ref, opener_id, opener_side, category, related_ref, subject, priority, status, assigned_to, first_response_due, first_response_at, history, created_at, updated_at)
  values ('SUP-5001', v_meera, 'customer', 'service', 'SRV-4002', 'Attendance sync is slow at shift change', 'high', 'in_progress', v_staff,
          now() - interval '2 hours' + interval '8 hours', now() - interval '80 minutes',
          jsonb_build_array(jsonb_build_object('at', now() - interval '2 hours', 'byName', 'Meera Kulkarni', 'byRole', 'customer', 'status', 'open', 'note', 'Ticket opened'),
                            jsonb_build_object('at', now() - interval '90 minutes', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'open', 'note', 'Assigned to Pooja Rathi')),
          now() - interval '2 hours', now() - interval '50 minutes') returning id into k1;
  insert into public.support_tickets (ref, opener_id, opener_side, category, related_ref, subject, priority, status, assigned_to, first_response_due, history, created_at, updated_at)
  values ('SUP-5002', v_vikram, 'customer', 'delivery', 'DLV-3001', 'Can the PLCs arrive before 28 December?', 'normal', 'open', v_apex,
          now() - interval '30 hours' + interval '24 hours',
          jsonb_build_array(jsonb_build_object('at', now() - interval '30 hours', 'byName', 'Vikram Rathore', 'byRole', 'customer', 'status', 'open', 'note', 'Ticket opened'),
                            jsonb_build_object('at', now() - interval '29 hours', 'byName', 'Pooja Rathi', 'byRole', 'staff', 'status', 'open', 'note', 'Assigned to Karan Mehta')),
          now() - interval '30 hours', now() - interval '29 hours') returning id into k2;
  insert into public.support_tickets (ref, opener_id, opener_side, category, related_ref, subject, priority, status, assigned_to, first_response_due, first_response_at, resolved_at, history, created_at, updated_at)
  values ('SUP-5003', v_apex, 'provider', 'billing', 'ORD-1001', 'When is the payout for ORD-1001?', 'low', 'resolved', v_admin,
          now() - interval '3 days' + interval '72 hours', now() - interval '2 days', now() - interval '2 days',
          jsonb_build_array(jsonb_build_object('at', now() - interval '3 days', 'byName', 'Karan Mehta', 'byRole', 'provider', 'status', 'open', 'note', 'Ticket opened'),
                            jsonb_build_object('at', now() - interval '2 days', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'resolved', 'note', 'Payout is due once the order is fulfilled')),
          now() - interval '3 days', now() - interval '2 days') returning id into k3;
  insert into public.support_tickets (ref, opener_id, opener_side, category, subject, priority, status, first_response_due, history, created_at, updated_at)
  values ('SUP-5004', v_neha, 'bank', 'account', 'Please add a second HDFC credit officer', 'normal', 'open',
          now() - interval '20 minutes' + interval '24 hours',
          jsonb_build_array(jsonb_build_object('at', now() - interval '20 minutes', 'byName', 'Neha Agarwal', 'byRole', 'partner', 'status', 'open', 'note', 'Ticket opened')),
          now() - interval '20 minutes', now() - interval '20 minutes') returning id into k4;

  -- Chats: every one runs through Jaipur Technology (Rules R2.4)
  t := public.chat_thread_for('ticket', k1, 'SUP-5001 · Attendance sync is slow at shift change', v_meera);
  perform public.chat_add(t, v_staff);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_meera, 'Meera Kulkarni · Sitapura Auto Parts', 'At the 6 AM shift change, punches show up 8 to 10 minutes late on the dashboard.', now() - interval '2 hours'),
    (t, v_staff, 'Pooja Rathi · Jaipur Technology', 'Thanks Meera. We see the queue backing up at shift change and are adding capacity today.', now() - interval '80 minutes'),
    (t, v_meera, 'Meera Kulkarni · Sitapura Auto Parts', 'Thank you. Payroll closes on the 30th, so we need it fixed before then.', now() - interval '50 minutes');
  t := public.chat_thread_for('ticket', k2, 'SUP-5002 · Can the PLCs arrive before 28 December?', v_vikram);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_vikram, 'Vikram Rathore · Aravalli Precision Works', 'Our line trial is on the 29th. Can the four PLCs reach Sitapura before the 28th?', now() - interval '30 hours');
  t := public.chat_thread_for('ticket', k3, 'SUP-5003 · When is the payout for ORD-1001?', v_apex);
  perform public.chat_add(t, v_admin);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_apex, 'Karan Mehta · Apex Controls India', 'When will Jaipur Technology release the payout for ORD-1001?', now() - interval '3 days'),
    (t, v_admin, 'Arjun Sharma · Jaipur Technology', 'Payouts go out within 7 days of an order being marked fulfilled. ORD-1001 is still on its way.', now() - interval '2 days');
  t := public.chat_thread_for('ticket', k4, 'SUP-5004 · Please add a second HDFC credit officer', v_neha);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_neha, 'Neha Agarwal · HDFC Bank Industrial Desk', 'Rahul from our Malviya Nagar desk will also review Jaipur Technology applications. Can you give him a login?', now() - interval '20 minutes');

  t := public.chat_thread_for('order', o_plc, 'ORD-1001 · Aravalli Edge PLC S40', v_vikram);
  perform public.chat_add(t, v_staff);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, masked, created_at) values
    (t, v_vikram, 'Vikram Rathore · Aravalli Precision Works', 'Does the S40 support Profinet as well as Modbus TCP?', false, now() - interval '4 hours'),
    (t, v_apex, 'Karan Mehta · Apex Controls India', 'Modbus TCP and OPC-UA out of the box. Profinet needs the PN-2 add-on card. Call me on [phone hidden] for details.', true, now() - interval '3 hours'),
    (t, v_staff, 'Pooja Rathi · Jaipur Technology', 'Vikram, if you need the PN-2 card we can add it to this order. Just say so here.', false, now() - interval '2 hours');

  t := public.chat_thread_for('project', p1, 'PRJ-2001 · CRM & ERP Connector for Distributors', v_vikram);
  perform public.chat_add(t, v_admin);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_mech, 'Priya Shekhawat · Jaipur Mechatronics', 'Order sync is working in test. Can someone from stores check the stock numbers on Thursday?', now() - interval '3 hours'),
    (t, v_vikram, 'Vikram Rathore · Aravalli Precision Works', 'Yes, Sunil from stores will check on Thursday morning.', now() - interval '2 hours');

  t := public.chat_thread_for('loan', v_fin414, 'FIN-414 · HDFC Industrial Equipment Loan', v_vikram);
  perform public.chat_add(t, v_admin);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_admin, 'Arjun Sharma · Jaipur Technology', 'Neha, the audited financials for the last two years are attached to FIN-414 in the portal.', now() - interval '100 minutes'),
    (t, v_neha, 'Neha Agarwal · HDFC Bank Industrial Desk', 'Thank you. We will share the term sheet within two working days.', now() - interval '40 minutes');

  insert into public.chat_threads (starter_id, kind, listing_id, title, topic, last_message_at, created_at)
  values (v_meera, 'listing', l_mes, 'Question about PlantPulse MES Core', 'PlantPulse MES Core', now() - interval '1 day', now() - interval '1 day' - interval '2 hours')
  returning id into t;
  perform public.chat_add(t, v_meera);
  perform public.chat_add(t, v_staff);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, is_system, created_at) values
    (t, null, 'Jaipur Technology', 'Ask Jaipur Technology anything about PlantPulse MES Core. We check with the provider and answer here.', true, now() - interval '1 day' - interval '2 hours'),
    (t, v_meera, 'Meera Kulkarni · Sitapura Auto Parts', 'Does PlantPulse work with our existing Siemens S7-1200 PLCs?', false, now() - interval '1 day' - interval '2 hours'),
    (t, v_staff, 'Pooja Rathi · Jaipur Technology', 'Yes. Apex Controls confirmed it reads S7-1200 tags over OPC-UA with no extra hardware.', false, now() - interval '1 day');

  t := public.open_support_chat_for(v_rohan);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_rohan, 'Rohan Deshmukh · Kukas Forgings Pvt Ltd', 'Can we add the Gujarat GeM portal to the tender alerts?', now() - interval '25 minutes');


  -- v0.5: the enquiry flow and meetings (skipped if that part of the schema isn't there)
  if to_regclass('public.enquiry_proposals') is not null then
    -- GRW-108: Jaipur Technology is gathering details; Vikram has filled the brief
    update public.enquiries set status = 'gathering_details', assigned_to = 'Pooja Rathi',
      history = history || jsonb_build_array(jsonb_build_object('at', now() - interval '50 minutes', 'byName', 'Pooja Rathi', 'byRole', 'staff',
        'status', 'gathering_details', 'note', 'Jaipur Technology has a few questions for you in the enquiry chat. You can also fill in the brief.'))
    where ref = 'GRW-108';
    insert into public.enquiry_briefs (enquiry_id, goal, scope, budget_text, timeline_text, links, updated_by, updated_by_name, updated_by_side, updated_at)
    select e.id, 'Distributors see stock and place orders without calling us.',
           'CRM for 3 distributors, ERP connector for orders and stock, move 4 legacy PLC lines without downtime.',
           '₹5-8 Lakh', 'Live before the April sales season',
           '[{"label": "Current distributor order sheet", "url": "https://drive.google.com/file/d/demo-order-sheet/view"}]'::jsonb,
           v_vikram, 'Vikram Rathore', 'customer', now() - interval '20 minutes'
    from public.enquiries e where e.ref = 'GRW-108';
    t := public.chat_thread_for('enquiry', (select id from public.enquiries where ref = 'GRW-108'), 'GRW-108 · CRM', v_vikram);
    perform public.chat_add(t, v_staff);
    insert into public.chat_messages (thread_id, sender_id, sender_name, body, is_system, created_at) values
      (t, null, 'Jaipur Technology', 'Talk to Jaipur Technology about CRM here. We ask what we need to know, then send you a proposal.', true, now() - interval '51 minutes'),
      (t, v_staff, 'Pooja Rathi · Jaipur Technology', E'Thanks Vikram. A few questions before we write the proposal:\n1. Which ERP do you use today?\n2. How many people at each distributor will log in?\n3. Is there a date you must go live by?', false, now() - interval '50 minutes'),
      (t, v_vikram, 'Vikram Rathore · Aravalli Precision Works', 'Tally Prime. About 5 people per distributor. We want it live before April. I have filled in the brief too.', false, now() - interval '20 minutes');

    -- RUN-209: proposal sent to Meera, waiting for her answer
    update public.enquiries set status = 'proposal_sent', assigned_to = 'Pooja Rathi',
      history = history || jsonb_build_array(jsonb_build_object('at', now() - interval '3 minutes', 'byName', 'Pooja Rathi', 'byRole', 'staff',
        'status', 'proposal_sent', 'note', 'Proposal sent: ₹1.9 Lakh + GST a year, 3 milestones'))
    where ref = 'RUN-209';
    insert into public.enquiry_briefs (enquiry_id, goal, scope, budget_text, timeline_text, updated_by, updated_by_name, updated_by_side, updated_at)
    select e.id, 'Accurate attendance for 140 staff on 2 shifts.', 'Biometric devices at 2 gates, shift rules, monthly payroll export.',
           'Under ₹2.5 Lakh a year', 'Before the next payroll cycle', v_staff, 'Pooja Rathi', 'team', now() - interval '6 minutes'
    from public.enquiries e where e.ref = 'RUN-209';
    insert into public.enquiry_proposals (enquiry_id, version, scope, price_text, price_rupees, timeline_text, valid_until, milestones, terms, created_by, created_by_name, created_at)
    select e.id, 1, 'Run Attendance for 140 staff: 2 biometric devices at the Line 2 gates, shift and overtime rules, and a monthly payroll export. Includes setup, training for 2 supervisors and support through Jaipur Technology.',
           '₹1.9 Lakh + GST a year', 190000, '3 weeks', current_date + 14,
           jsonb_build_array(jsonb_build_object('title', 'Devices installed at both gates', 'dueOn', current_date + 7, 'amountText', '₹60,000'),
                             jsonb_build_object('title', 'Shift rules and staff enrolled', 'dueOn', current_date + 14, 'amountText', ''),
                             jsonb_build_object('title', 'First payroll export checked', 'dueOn', current_date + 21, 'amountText', '')),
           'Billed yearly. Devices stay with Sitapura Auto Parts.', v_staff, 'Pooja Rathi', now() - interval '3 minutes'
    from public.enquiries e where e.ref = 'RUN-209';
    t := public.chat_thread_for('enquiry', (select id from public.enquiries where ref = 'RUN-209'), 'RUN-209 · Attendance', v_meera);
    perform public.chat_system_message(t, 'Jaipur Technology sent a proposal (₹1.9 Lakh + GST a year). Open the enquiry in My Requests to read it and accept or decline.');

    -- Meetings: one tomorrow, one waiting to be scheduled, one held yesterday with notes
    insert into public.meetings (ref, title, agenda, status, starts_at, duration_min, host_id, enquiry_id, created_at)
    select 'MTG-6001', 'CRM discovery call with Aravalli', 'Walk through the distributor order flow and the Tally setup.', 'scheduled',
           date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata' + interval '1 day 11 hours', 45, v_staff, e.id, now() - interval '40 minutes'
    from public.enquiries e where e.ref = 'GRW-108';
    insert into public.meeting_participants (meeting_id, user_id, side, response)
    select m.id, x.u, x.s, x.r from public.meetings m, (values (v_staff, 'team', 'accepted'), (v_vikram, 'customer', 'accepted')) x(u, s, r) where m.ref = 'MTG-6001';
    insert into public.meetings (ref, title, agenda, status, preferred_times, requested_by, enquiry_id, created_at)
    select 'MTG-6002', 'Walk through the attendance proposal', 'Questions on the devices and payroll export.', 'requested', 'Any weekday after 3 PM',
           v_meera, e.id, now() - interval '2 minutes'
    from public.enquiries e where e.ref = 'RUN-209';
    insert into public.meeting_participants (meeting_id, user_id, side, response)
    select m.id, v_meera, 'customer', 'accepted' from public.meetings m where m.ref = 'MTG-6002';
    insert into public.meetings (ref, title, agenda, status, starts_at, duration_min, host_id, project_id, notes, started_at, ended_at, created_at)
    values ('MTG-6003', 'PRJ-2001 weekly check-in', 'ERP connector progress and blockers.', 'ended', now() - interval '1 day', 30, v_staff, p1,
            E'Sync fix for slow ERP API ships Thursday.\nVikram to share the distributor list by Friday.', now() - interval '1 day', now() - interval '1 day' + interval '28 minutes', now() - interval '3 days');
    insert into public.meeting_participants (meeting_id, user_id, side, response, first_joined_at, last_joined_at)
    select m.id, x.u, x.s, 'accepted', now() - interval '1 day', now() - interval '1 day'
    from public.meetings m, (values (v_staff, 'team'), (v_vikram, 'customer'), (v_mech, 'provider')) x(u, s) where m.ref = 'MTG-6003';
  end if;

  -- Thread times follow their latest message; read markers make some unread
  update public.chat_threads ct set last_message_at = coalesce((select max(created_at) from public.chat_messages m where m.thread_id = ct.id), ct.last_message_at);
  update public.chat_participants cp set last_read_at = coalesce((select max(created_at) from public.chat_messages m where m.thread_id = cp.thread_id and m.sender_id = cp.user_id), now() - interval '30 days');
  update public.chat_participants set joined_at = now() - interval '30 days';

  return 'Platform demo loaded';
end $$;

-- Seed helper: the direct thread between someone and Jaipur Technology
create or replace function public.open_support_chat_for(p_user uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid;
begin
  select id into v from public.chat_threads where kind = 'direct' and starter_id = p_user order by created_at limit 1;
  if v is null then
    insert into public.chat_threads (starter_id, kind, title, topic) values (p_user, 'direct', 'Jaipur Technology', 'Jaipur Technology') returning id into v;
  end if;
  perform public.chat_add(v, p_user);
  return v;
end $$;

revoke execute on function public.seed_platform_demo() from public, anon, authenticated;
grant execute on function public.seed_platform_demo() to service_role;
revoke execute on function public.open_support_chat_for(uuid) from public, anon, authenticated;

-- ════════════ Part 7: B2B ecosystem (business profiles, problems, quotes, deals with MOU and quality checks, engineers, partner catalog, free tools) ════════════

-- Jaipur Technology portal v0.6: the B2B ecosystem (Rules.md sections 11 to 17)
--
--  * Every business has a profile that shows its relationship with Jaipur
--    Technology and how it has grown since joining.
--  * Businesses write about problems they face; only Jaipur Technology reads them.
--  * Jaipur Technology asks several Type 1 providers for quotes, picks the best,
--    and runs the deal with MOU and deal papers and quality checks, taking a
--    commission from both sides.
--  * Type 1 providers get free business tools (inventory, CRM, HRM) whose data
--    is private to them, and resell Jaipur Technology's in-house products to
--    their own clients, whom Jaipur Technology never sees.
--  * The four sections are for signed-in members only.
--
-- Safe to run again. Runs after Part 4 (enquiry flow and meetings).

-- ───────────────────────────── Settings ─────────────────────────────

alter table public.platform_settings
  add column if not exists buyer_commission_pct numeric(5, 2) not null default 5 check (buyer_commission_pct between 0 and 50),
  add column if not exists provider_commission_pct numeric(5, 2) not null default 5 check (provider_commission_pct between 0 and 50),
  -- The free tools are paid for by deal margins plus a small monthly maintenance fee (0 = free)
  add column if not exists tools_fee_rupees int not null default 0 check (tools_fee_rupees between 0 and 100000);

alter table public.profiles add column if not exists referred_by uuid references public.profiles (id) on delete set null;
create index if not exists profiles_referred_by_idx on public.profiles (referred_by) where referred_by is not null;
create index if not exists profiles_role_active_idx on public.profiles (role) where active;

insert into public.ref_counters (prefix, last_value) values ('PRB', 900), ('RFQ', 800), ('JTD', 700), ('RSL', 600), ('JTP', 100), ('ENG', 300)
on conflict (prefix) do nothing;

-- ───────────────────────────── Tables ─────────────────────────────

-- Business profile: one per customer or provider login (Rules R11)
create table if not exists public.business_profiles (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{2,70}$'),
  display_name text not null check (char_length(display_name) between 2 and 160),
  business_type text not null default 'other'
    check (business_type in ('manufacturer', 'vendor', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other')),
  industry text not null default '' check (char_length(industry) <= 80),
  city text not null default '' check (char_length(city) <= 80),
  about text not null default '' check (char_length(about) <= 1200),
  founded_year int check (founded_year between 1900 and 2100),
  team_size int check (team_size between 0 and 1000000),
  listed boolean not null default true,
  show_growth boolean not null default true,
  tier text not null default 'member' check (tier in ('member', 'growth', 'strategic')),
  verified boolean not null default false,
  joined_on date not null default current_date,
  referral_code text not null unique default upper(substr(md5(gen_random_uuid()::text), 1, 8)),
  updated_at timestamptz not null default now()
);
create index if not exists business_profiles_listed_idx on public.business_profiles (verified desc, display_name) where listed;
-- Set the first time the business saves its company profile (first login, Rules R17.6)
alter table public.business_profiles add column if not exists profile_completed_at timestamptz;

-- Monthly figures a business records about itself; only it and the team see the numbers
create table if not exists public.business_growth (
  id bigserial primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  month date not null check (extract(day from month) = 1),
  revenue_rupees bigint check (revenue_rupees between 0 and 10000000000000),
  team_size int check (team_size between 0 and 1000000),
  clients int check (clients between 0 and 100000000),
  note text not null default '' check (char_length(note) <= 300),
  unique (user_id, month)
);

-- Problems a business faces; only the business and Jaipur Technology see them (Rules R12)
create table if not exists public.business_problems (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  title text not null check (char_length(title) between 5 and 160),
  details text not null check (char_length(details) between 20 and 4000),
  category text not null check (category in ('hardware', 'software', 'operations', 'people', 'finance', 'marketing', 'compliance', 'other')),
  nature text not null check (nature in ('operational', 'non_operational')),
  urgency text not null default 'normal' check (urgency in ('low', 'normal', 'high', 'critical')),
  budget_text text not null default '' check (char_length(budget_text) <= 80),
  budget_rupees bigint,
  needed_by date,
  status text not null default 'submitted'
    check (status in ('submitted', 'reviewing', 'sourcing', 'solution_offered', 'accepted', 'declined', 'solved', 'closed', 'withdrawn')),
  team_note text not null default '' check (char_length(team_note) <= 4000),
  assigned_to uuid references public.profiles (id) on delete set null,
  decline_reason text not null default '' check (char_length(decline_reason) <= 1000),
  history jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists business_problems_owner_idx on public.business_problems (owner_id, created_at desc);
create index if not exists business_problems_status_idx on public.business_problems (status, created_at desc);
create index if not exists business_problems_assigned_idx on public.business_problems (assigned_to) where assigned_to is not null;

-- Requests for quotation that Jaipur Technology sends to chosen Type 1 providers (Rules R13)
create table if not exists public.sourcing_requests (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  problem_id uuid references public.business_problems (id) on delete set null,
  enquiry_id uuid references public.enquiries (id) on delete set null,
  buyer_id uuid references public.profiles (id) on delete set null,
  title text not null check (char_length(title) between 5 and 160),
  spec text not null check (char_length(spec) between 10 and 4000),
  category text not null check (category in ('software', 'hardware', 'service', 'integration', 'visibility')),
  quantity text not null default '' check (char_length(quantity) <= 80),
  needed_by date,
  deliver_city text not null default '' check (char_length(deliver_city) <= 80),
  market_rupees bigint check (market_rupees > 0),
  status text not null default 'open' check (status in ('open', 'awarded', 'closed', 'cancelled')),
  closes_at timestamptz not null default now() + interval '7 days',
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists sourcing_requests_status_idx on public.sourcing_requests (status, created_at desc);
create index if not exists sourcing_requests_problem_idx on public.sourcing_requests (problem_id) where problem_id is not null;
create index if not exists sourcing_requests_enquiry_idx on public.sourcing_requests (enquiry_id) where enquiry_id is not null;
create index if not exists sourcing_requests_buyer_idx on public.sourcing_requests (buyer_id) where buyer_id is not null;
create index if not exists sourcing_requests_created_by_idx on public.sourcing_requests (created_by);

create table if not exists public.sourcing_invites (
  rfq_id uuid not null references public.sourcing_requests (id) on delete cascade,
  provider_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'invited' check (status in ('invited', 'quoted', 'declined', 'awarded', 'not_selected')),
  decline_reason text not null default '' check (char_length(decline_reason) <= 500),
  invited_at timestamptz not null default now(),
  primary key (rfq_id, provider_id)
);
create index if not exists sourcing_invites_provider_idx on public.sourcing_invites (provider_id, invited_at desc);

create table if not exists public.sourcing_quotes (
  id uuid primary key default gen_random_uuid(),
  rfq_id uuid not null references public.sourcing_requests (id) on delete cascade,
  provider_id uuid not null references public.profiles (id) on delete cascade,
  price_rupees bigint not null check (price_rupees > 0 and price_rupees < 1000000000000),
  price_text text not null default '' check (char_length(price_text) <= 80),
  lead_days int check (lead_days between 0 and 730),
  warranty text not null default '' check (char_length(warranty) <= 120),
  valid_until date,
  notes text not null default '' check (char_length(notes) <= 2000),
  status text not null default 'submitted' check (status in ('submitted', 'withdrawn', 'awarded', 'not_selected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (rfq_id, provider_id)
);
create index if not exists sourcing_quotes_provider_idx on public.sourcing_quotes (provider_id);

-- Deals: everything goes through Jaipur Technology, with papers and quality checks (Rules R14)
create table if not exists public.deals (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  title text not null check (char_length(title) between 3 and 160),
  summary text not null default '' check (char_length(summary) <= 3000),
  category text not null default 'service' check (category in ('software', 'hardware', 'service', 'integration', 'visibility')),
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  provider_id uuid references public.profiles (id) on delete set null,
  problem_id uuid references public.business_problems (id) on delete set null,
  enquiry_id uuid references public.enquiries (id) on delete set null,
  rfq_id uuid references public.sourcing_requests (id) on delete set null,
  quote_id uuid references public.sourcing_quotes (id) on delete set null,
  provider_price_rupees bigint not null check (provider_price_rupees > 0 and provider_price_rupees < 1000000000000),
  buyer_commission_pct numeric(5, 2) not null default 5 check (buyer_commission_pct between 0 and 50),
  provider_commission_pct numeric(5, 2) not null default 5 check (provider_commission_pct between 0 and 50),
  buyer_price_rupees bigint generated always as (round(provider_price_rupees * (1 + buyer_commission_pct / 100))::bigint) stored,
  provider_payout_rupees bigint generated always as (round(provider_price_rupees * (1 - provider_commission_pct / 100))::bigint) stored,
  market_rupees bigint check (market_rupees > 0),
  timeline_text text not null default '' check (char_length(timeline_text) <= 120),
  status text not null default 'draft'
    check (status in ('draft', 'offered', 'papers_sent', 'in_progress', 'quality_check', 'delivered', 'completed', 'cancelled')),
  buyer_signed_at timestamptz,
  provider_signed_at timestamptz,
  jtc_signed_at timestamptz,
  buyer_paid_at timestamptz,
  provider_paid_at timestamptz,
  delivered_at timestamptz,
  completed_at timestamptz,
  cancel_reason text not null default '' check (char_length(cancel_reason) <= 1000),
  history jsonb not null default '[]'::jsonb,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists deals_buyer_idx on public.deals (buyer_id, created_at desc);
create index if not exists deals_provider_idx on public.deals (provider_id, created_at desc) where provider_id is not null;
create index if not exists deals_status_idx on public.deals (status, updated_at desc);
create index if not exists deals_problem_idx on public.deals (problem_id) where problem_id is not null;
create index if not exists deals_enquiry_idx on public.deals (enquiry_id) where enquiry_id is not null;
create index if not exists deals_rfq_idx on public.deals (rfq_id) where rfq_id is not null;
create index if not exists deals_quote_idx on public.deals (quote_id) where quote_id is not null;
create index if not exists deals_created_by_idx on public.deals (created_by);
-- The Jaipur Technology engineer who checks the work before it is handed over (Rules R14.5)
alter table public.deals add column if not exists qc_engineer_id uuid references public.profiles (id) on delete set null;
create index if not exists deals_qc_engineer_idx on public.deals (qc_engineer_id) where qc_engineer_id is not null;

create table if not exists public.deal_documents (
  id uuid primary key default gen_random_uuid(),
  deal_id uuid not null references public.deals (id) on delete cascade,
  kind text not null check (kind in ('mou', 'deal_paper', 'purchase_order', 'invoice', 'quality_report', 'delivery_note', 'other')),
  party text not null check (party in ('buyer', 'provider', 'both')),
  title text not null check (char_length(title) between 3 and 160),
  url text check (url ~ '^https://[^\s]{4,}$' and char_length(url) <= 500),
  needs_signature boolean not null default false,
  signed_url text check (signed_url ~ '^https://[^\s]{4,}$' and char_length(signed_url) <= 500),
  signed_at timestamptz,
  signed_by uuid references public.profiles (id) on delete set null,
  added_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists deal_documents_deal_idx on public.deal_documents (deal_id);
create index if not exists deal_documents_signed_by_idx on public.deal_documents (signed_by) where signed_by is not null;
create index if not exists deal_documents_added_by_idx on public.deal_documents (added_by);

create table if not exists public.deal_quality_checks (
  id uuid primary key default gen_random_uuid(),
  deal_id uuid not null references public.deals (id) on delete cascade,
  item text not null check (char_length(item) between 3 and 200),
  result text not null default 'pending' check (result in ('pending', 'pass', 'fail')),
  note text not null default '' check (char_length(note) <= 500),
  sort int not null default 0,
  checked_by uuid references public.profiles (id) on delete set null,
  checked_at timestamptz
);
create index if not exists deal_quality_checks_deal_idx on public.deal_quality_checks (deal_id, sort);
create index if not exists deal_quality_checks_by_idx on public.deal_quality_checks (checked_by) where checked_by is not null;

-- A business asks Jaipur Technology for one of its qualified engineers (Rules R14.6)
create table if not exists public.engineer_requests (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  requester_id uuid not null references public.profiles (id) on delete cascade,
  deal_id uuid references public.deals (id) on delete set null,
  purpose text not null check (purpose in ('inspection', 'installation', 'repair', 'maintenance', 'consultation', 'quality_check', 'training', 'other')),
  details text not null check (char_length(details) between 10 and 2000),
  city text not null check (char_length(city) between 2 and 80),
  site_address text not null default '' check (char_length(site_address) <= 400),
  preferred_on date,
  status text not null default 'requested' check (status in ('requested', 'scheduled', 'visited', 'closed', 'cancelled')),
  engineer_id uuid references public.profiles (id) on delete set null,
  visit_at timestamptz,
  report text not null default '' check (char_length(report) <= 4000),
  fee_text text not null default '' check (char_length(fee_text) <= 80),
  history jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists engineer_requests_requester_idx on public.engineer_requests (requester_id, created_at desc);
create index if not exists engineer_requests_status_idx on public.engineer_requests (status, created_at desc);
create index if not exists engineer_requests_engineer_idx on public.engineer_requests (engineer_id) where engineer_id is not null;
create index if not exists engineer_requests_deal_idx on public.engineer_requests (deal_id) where deal_id is not null;

-- Jaipur Technology's in-house products and services that Type 1 resells (Rules R15)
create table if not exists public.partner_catalog (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  title text not null check (char_length(title) between 3 and 160),
  kind text not null check (kind in ('software', 'service', 'hardware', 'subscription')),
  category text not null default '' check (char_length(category) <= 80),
  summary text not null default '' check (char_length(summary) <= 400),
  details text not null default '' check (char_length(details) <= 4000),
  partner_price_rupees bigint not null check (partner_price_rupees > 0 and partner_price_rupees < 1000000000000),
  price_unit text not null default 'one_time' check (price_unit in ('one_time', 'per_month', 'per_year', 'per_unit', 'per_user_month')),
  suggested_price_rupees bigint check (suggested_price_rupees > 0),
  min_qty int not null default 1 check (min_qty between 1 and 100000),
  active boolean not null default true,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists partner_catalog_created_by_idx on public.partner_catalog (created_by);

create table if not exists public.resale_orders (
  id uuid primary key default gen_random_uuid(),
  ref text not null unique,
  reseller_id uuid not null references public.profiles (id) on delete cascade,
  catalog_id uuid references public.partner_catalog (id) on delete set null,
  item_title text not null,
  price_unit text not null,
  unit_price_rupees bigint not null check (unit_price_rupees > 0),
  quantity int not null check (quantity between 1 and 100000),
  months int check (months between 1 and 60),
  amount_rupees bigint generated always as (unit_price_rupees * quantity * coalesce(months, 1)) stored,
  status text not null default 'placed' check (status in ('placed', 'confirmed', 'fulfilled', 'cancelled')),
  fulfilment_note text not null default '' check (char_length(fulfilment_note) <= 2000),
  paid_at timestamptz,
  history jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists resale_orders_reseller_idx on public.resale_orders (reseller_id, created_at desc);
create index if not exists resale_orders_status_idx on public.resale_orders (status, created_at desc);
create index if not exists resale_orders_catalog_idx on public.resale_orders (catalog_id);

-- Free business tools for Type 1. Every row belongs to one business; nobody else,
-- not even Jaipur Technology, can read it (Rules R16).
create table if not exists public.inv_items (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  sku text not null default '' check (char_length(sku) <= 60),
  name text not null check (char_length(name) between 1 and 160),
  category text not null default '' check (char_length(category) <= 80),
  unit text not null default 'pcs' check (char_length(unit) between 1 and 20),
  qty numeric(14, 3) not null default 0,
  reorder_level numeric(14, 3) not null default 0 check (reorder_level >= 0),
  cost_rupees numeric(14, 2) check (cost_rupees >= 0),
  price_rupees numeric(14, 2) check (price_rupees >= 0),
  location text not null default '' check (char_length(location) <= 80),
  archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists inv_items_owner_idx on public.inv_items (owner_id, name);
create unique index if not exists inv_items_owner_sku_idx on public.inv_items (owner_id, lower(sku)) where sku <> '';

create table if not exists public.inv_moves (
  id bigserial primary key,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  item_id uuid not null references public.inv_items (id) on delete cascade,
  kind text not null check (kind in ('in', 'out', 'adjust')),
  qty numeric(14, 3) not null,
  balance_after numeric(14, 3) not null,
  note text not null default '' check (char_length(note) <= 300),
  created_at timestamptz not null default now()
);
create index if not exists inv_moves_owner_idx on public.inv_moves (owner_id, id desc);
create index if not exists inv_moves_item_idx on public.inv_moves (item_id, id desc);

create table if not exists public.crm_contacts (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  company text not null default '' check (char_length(company) <= 160),
  email text not null default '' check (char_length(email) <= 200),
  phone text not null default '' check (char_length(phone) <= 40),
  city text not null default '' check (char_length(city) <= 80),
  stage text not null default 'lead' check (stage in ('lead', 'prospect', 'client', 'inactive')),
  source text not null default '' check (char_length(source) <= 80),
  notes text not null default '' check (char_length(notes) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists crm_contacts_owner_idx on public.crm_contacts (owner_id, updated_at desc);

create table if not exists public.crm_deals (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  contact_id uuid not null references public.crm_contacts (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 160),
  value_rupees bigint check (value_rupees >= 0),
  stage text not null default 'new' check (stage in ('new', 'proposal', 'negotiation', 'won', 'lost')),
  expected_close date,
  resale_order_id uuid references public.resale_orders (id) on delete set null,
  notes text not null default '' check (char_length(notes) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists crm_deals_owner_idx on public.crm_deals (owner_id, updated_at desc);
create index if not exists crm_deals_contact_idx on public.crm_deals (contact_id);
create index if not exists crm_deals_resale_idx on public.crm_deals (resale_order_id) where resale_order_id is not null;

create table if not exists public.crm_activities (
  id bigserial primary key,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  contact_id uuid not null references public.crm_contacts (id) on delete cascade,
  kind text not null check (kind in ('call', 'email', 'meeting', 'note', 'task')),
  body text not null check (char_length(body) between 1 and 1000),
  due_on date,
  done boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists crm_activities_owner_idx on public.crm_activities (owner_id, done, due_on);
create index if not exists crm_activities_contact_idx on public.crm_activities (contact_id, id desc);

create table if not exists public.hr_employees (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  email text not null default '' check (char_length(email) <= 200),
  phone text not null default '' check (char_length(phone) <= 40),
  designation text not null default '' check (char_length(designation) <= 80),
  department text not null default '' check (char_length(department) <= 80),
  joined_on date,
  monthly_salary_rupees numeric(12, 2) check (monthly_salary_rupees >= 0),
  leave_quota int not null default 18 check (leave_quota between 0 and 365),
  status text not null default 'active' check (status in ('active', 'left')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists hr_employees_owner_idx on public.hr_employees (owner_id, name);

create table if not exists public.hr_attendance (
  employee_id uuid not null references public.hr_employees (id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  day date not null,
  status text not null check (status in ('present', 'absent', 'half_day', 'leave', 'wfh', 'holiday')),
  primary key (employee_id, day)
);
create index if not exists hr_attendance_owner_idx on public.hr_attendance (owner_id, day);

create table if not exists public.hr_leaves (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  employee_id uuid not null references public.hr_employees (id) on delete cascade,
  from_on date not null,
  to_on date not null,
  kind text not null check (kind in ('casual', 'sick', 'earned', 'unpaid')),
  reason text not null default '' check (char_length(reason) <= 500),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  check (to_on >= from_on and to_on - from_on <= 90)
);
create index if not exists hr_leaves_owner_idx on public.hr_leaves (owner_id, from_on desc);
create index if not exists hr_leaves_employee_idx on public.hr_leaves (employee_id);

-- ───────────────────────────── Read rules ─────────────────────────────
-- Only read rules; every change goes through a function below (Rules R8.1).

do $$
declare t text;
begin
  foreach t in array array['business_profiles', 'business_growth', 'business_problems', 'sourcing_requests', 'sourcing_invites',
                           'sourcing_quotes', 'deals', 'deal_documents', 'deal_quality_checks', 'engineer_requests', 'partner_catalog', 'resale_orders',
                           'inv_items', 'inv_moves', 'crm_contacts', 'crm_deals', 'crm_activities', 'hr_employees', 'hr_attendance', 'hr_leaves'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

drop policy if exists "own or team" on public.business_profiles;
create policy "own or team" on public.business_profiles for select using (user_id = (select auth.uid()) or (select public.is_team()));
drop policy if exists "own or team" on public.business_growth;
create policy "own or team" on public.business_growth for select using (user_id = (select auth.uid()) or (select public.is_team()));
-- Problems, sourcing, deals and resale orders: the team reads the tables; everyone else
-- uses functions that show only their side's prices (the commission stays between Jaipur Technology and each side).
do $$
declare t text;
begin
  foreach t in array array['business_problems', 'sourcing_requests', 'sourcing_invites', 'sourcing_quotes', 'deals', 'deal_documents',
                           'deal_quality_checks', 'engineer_requests', 'resale_orders'] loop
    execute format('drop policy if exists "team reads" on public.%I', t);
    execute format('create policy "team reads" on public.%I for select using ((select public.is_team()))', t);
  end loop;
  -- The free tools: the owner only. No team rule on purpose.
  foreach t in array array['inv_items', 'inv_moves', 'crm_contacts', 'crm_deals', 'crm_activities', 'hr_employees', 'hr_attendance', 'hr_leaves'] loop
    execute format('drop policy if exists "owner only" on public.%I', t);
    execute format('create policy "owner only" on public.%I for select using (owner_id = (select auth.uid()))', t);
  end loop;
end $$;
drop policy if exists "providers and team" on public.partner_catalog;
create policy "providers and team" on public.partner_catalog for select
  using ((select public.is_team()) or (active and (select public.my_role()) = 'provider'));

-- The four sections are for signed-in members only (Rules R11.1)
alter policy "catalog is public" on public.catalog_items using ((select auth.uid()) is not null and (active or (select public.is_team())));
alter policy "live listings are public" on public.listings using (
  (select auth.uid()) is not null
  and ((active and not hidden_by_admin and (by_platform or public.seller_approved(owner_id, kind))) or owner_id = (select auth.uid()) or (select public.is_team())));
alter policy "offers visible" on public.loan_offers using (
  (select auth.uid()) is not null
  and ((active and exists (select 1 from public.banks b where b.id = loan_offers.bank_id and b.active)) or bank_id = (select public.my_bank()) or (select public.is_team())));

-- ───────────────────────────── Helpers and JSON shapes ─────────────────────────────

create or replace function public.b2b_text(p jsonb, p_key text, p_max int) returns text
language sql immutable as $$
  select left(trim(coalesce(p ->> p_key, '')), p_max)
$$;

create or replace function public.b2b_rupees(p jsonb, p_num text, p_text text) returns bigint
language sql immutable as $$
  select coalesce(nullif(regexp_replace(coalesce(p ->> p_num, ''), '[^0-9]', '', 'g'), '')::numeric::bigint,
                  public.parse_rupees(regexp_replace(coalesce(p ->> p_text, ''), '\s*(\+|plus|incl|excl).*$', '', 'i')))
$$;

create or replace function public.b2b_slug(p_name text, p_user uuid) returns text
language sql immutable as $$
  select left(coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(p_name, '')), '[^a-z0-9]+', '-', 'g')), ''), 'business'), 60)
         || '-' || substr(md5(p_user::text), 1, 5)
$$;

-- Create the business profile the first time it's needed
create or replace function public.ensure_business(p_user uuid) returns public.business_profiles
language plpgsql security definer set search_path = public as $$
declare b public.business_profiles; p public.profiles; pp public.provider_profiles; v_name text;
begin
  select * into b from public.business_profiles where user_id = p_user;
  if b.user_id is not null then return b; end if;
  select * into p from public.profiles where id = p_user;
  if p.id is null or p.role not in ('customer', 'provider') then return null; end if;
  select * into pp from public.provider_profiles where user_id = p_user;
  v_name := coalesce(nullif(trim(pp.org_name), ''), nullif(trim(p.company), ''), nullif(trim(p.full_name), ''), 'My business');
  if char_length(v_name) < 2 then v_name := v_name || ' business'; end if;
  insert into public.business_profiles (user_id, slug, display_name, business_type, joined_on)
  values (p_user, public.b2b_slug(v_name, p_user), left(v_name, 160),
          case when p.role = 'provider' and pp.provider_kind = 'freelancer' then 'freelancer'
               when p.role = 'provider' and 'integration' = any (coalesce(pp.capabilities, '{}')) then 'system_house'
               when p.role = 'provider' then 'vendor' else 'manufacturer' end,
          p.created_at::date)
  on conflict (user_id) do nothing;
  select * into b from public.business_profiles where user_id = p_user;
  return b;
end $$;

-- The company name others see
create or replace function public.business_name(p_user uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select display_name from public.business_profiles where user_id = p_user),
                  nullif((select org_name from public.provider_profiles where user_id = p_user), ''),
                  nullif((select company from public.profiles where id = p_user), ''),
                  (select full_name from public.profiles where id = p_user))
$$;

-- p_view: 'team' sees everything; 'buyer' sees their price, never the supplier's price or the commission;
-- 'provider' sees their quote, their commission and their payout, never the client's price.
create or replace function public.deal_json(d public.deals, p_view text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', d.id, 'ref', d.ref, 'title', d.title, 'summary', d.summary, 'category', d.category, 'status', d.status,
    'timelineText', d.timeline_text, 'side', p_view,
    'signed', jsonb_build_object('buyer', d.buyer_signed_at, 'provider', d.provider_signed_at, 'jtc', d.jtc_signed_at),
    'deliveredAt', d.delivered_at, 'completedAt', d.completed_at, 'cancelReason', d.cancel_reason,
    'history', d.history, 'createdAt', d.created_at, 'updatedAt', d.updated_at,
    'qc', (select jsonb_build_object('total', count(*), 'passed', count(*) filter (where result = 'pass'),
                                     'failed', count(*) filter (where result = 'fail'))
           from public.deal_quality_checks q where q.deal_id = d.id),
    'qcEngineer', (select jsonb_build_object('name', p.full_name) from public.profiles p where p.id = d.qc_engineer_id))
  || case p_view
     when 'buyer' then jsonb_build_object('priceRupees', d.buyer_price_rupees, 'paidAt', d.buyer_paid_at,
                                          'supplier', coalesce(public.business_name(d.provider_id), 'Jaipur Technology'),
                                          'savingPct', case when d.market_rupees > d.buyer_price_rupees
                                                            then round(100.0 * (d.market_rupees - d.buyer_price_rupees) / d.market_rupees) end)
     when 'provider' then jsonb_build_object('quoteRupees', d.provider_price_rupees, 'commissionPct', d.provider_commission_pct,
                                             'payoutRupees', d.provider_payout_rupees, 'paidAt', d.provider_paid_at,
                                             'client', public.business_name(d.buyer_id))
     else jsonb_build_object('providerPriceRupees', d.provider_price_rupees, 'buyerCommissionPct', d.buyer_commission_pct,
                             'providerCommissionPct', d.provider_commission_pct, 'buyerPriceRupees', d.buyer_price_rupees,
                             'providerPayoutRupees', d.provider_payout_rupees,
                             'marginRupees', d.buyer_price_rupees - d.provider_payout_rupees, 'marketRupees', d.market_rupees,
                             'buyerPaidAt', d.buyer_paid_at, 'providerPaidAt', d.provider_paid_at,
                             'buyer', public.user_json(d.buyer_id) || jsonb_build_object('business', public.business_name(d.buyer_id)),
                             'provider', case when d.provider_id is not null then public.user_json(d.provider_id)
                                         || jsonb_build_object('business', public.business_name(d.provider_id)) end,
                             'qcEngineerId', d.qc_engineer_id,
                             'problemRef', (select ref from public.business_problems where id = d.problem_id),
                             'enquiryRef', (select ref from public.enquiries where id = d.enquiry_id),
                             'rfqRef', (select ref from public.sourcing_requests where id = d.rfq_id))
     end
$$;

create or replace function public.problem_json(b public.business_problems, p_team boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', b.id, 'ref', b.ref, 'title', b.title, 'details', b.details, 'category', b.category, 'nature', b.nature,
    'urgency', b.urgency, 'budgetText', b.budget_text, 'neededBy', b.needed_by, 'status', b.status,
    'declineReason', b.decline_reason, 'history', b.history, 'createdAt', b.created_at, 'updatedAt', b.updated_at,
    'offer', (select public.deal_json(d, case when p_team then 'team' else 'buyer' end) from public.deals d
              where d.problem_id = b.id and d.status <> 'cancelled' order by d.created_at desc limit 1))
  || case when p_team then jsonb_build_object(
       'teamNote', b.team_note, 'assignedTo', public.user_json(b.assigned_to),
       'owner', public.user_json(b.owner_id) || jsonb_build_object('business', public.business_name(b.owner_id),
                'role', (select role from public.profiles where id = b.owner_id)),
       'rfqs', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'ref', r.ref, 'status', r.status) order by r.created_at)
                         from public.sourcing_requests r where r.problem_id = b.id), '[]'::jsonb))
     else '{}'::jsonb end
$$;

create or replace function public.rfq_json(r public.sourcing_requests, p_team boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', r.id, 'ref', r.ref, 'title', r.title, 'spec', r.spec, 'category', r.category, 'quantity', r.quantity,
    'neededBy', r.needed_by, 'deliverCity', r.deliver_city, 'status', r.status, 'closesAt', r.closes_at,
    'open', r.status = 'open' and r.closes_at > now(), 'createdAt', r.created_at)
  || case when p_team then jsonb_build_object(
       'marketRupees', r.market_rupees,
       'buyer', case when r.buyer_id is not null then public.user_json(r.buyer_id) || jsonb_build_object('business', public.business_name(r.buyer_id)) end,
       'problemRef', (select ref from public.business_problems where id = r.problem_id),
       'enquiryRef', (select ref from public.enquiries where id = r.enquiry_id),
       'invited', (select count(*) from public.sourcing_invites i where i.rfq_id = r.id),
       'quoted', (select count(*) from public.sourcing_quotes q where q.rfq_id = r.id and q.status <> 'withdrawn'),
       'bestRupees', (select min(price_rupees) from public.sourcing_quotes q where q.rfq_id = r.id and q.status <> 'withdrawn'))
     else '{}'::jsonb end
$$;

create or replace function public.engineer_json(e public.engineer_requests, p_team boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', e.id, 'ref', e.ref, 'purpose', e.purpose, 'details', e.details, 'city', e.city, 'siteAddress', e.site_address,
    'preferredOn', e.preferred_on, 'status', e.status, 'visitAt', e.visit_at, 'report', e.report, 'feeText', e.fee_text,
    'engineer', (select jsonb_build_object('name', p.full_name, 'title', nullif(p.job_title, '')) from public.profiles p where p.id = e.engineer_id),
    'dealRef', (select ref from public.deals where id = e.deal_id), 'history', e.history, 'createdAt', e.created_at)
  || case when p_team then jsonb_build_object('engineerId', e.engineer_id,
       'requester', public.user_json(e.requester_id) || jsonb_build_object('business', public.business_name(e.requester_id))) else '{}'::jsonb end
$$;

create or replace function public.resale_json(r public.resale_orders, p_team boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', r.id, 'ref', r.ref, 'itemTitle', r.item_title, 'catalogId', r.catalog_id, 'priceUnit', r.price_unit,
    'unitPriceRupees', r.unit_price_rupees, 'quantity', r.quantity, 'months', r.months, 'amountRupees', r.amount_rupees,
    'status', r.status, 'fulfilmentNote', r.fulfilment_note, 'paidAt', r.paid_at, 'history', r.history,
    'createdAt', r.created_at, 'updatedAt', r.updated_at)
  || case when p_team then jsonb_build_object('reseller', public.user_json(r.reseller_id)
                                              || jsonb_build_object('business', public.business_name(r.reseller_id))) else '{}'::jsonb end
$$;

create or replace function public.catalog_json(c public.partner_catalog, p_team boolean) returns jsonb
language sql stable as $$
  select jsonb_build_object('id', c.id, 'ref', c.ref, 'title', c.title, 'kind', c.kind, 'category', c.category, 'summary', c.summary,
    'details', c.details, 'partnerPriceRupees', c.partner_price_rupees, 'priceUnit', c.price_unit,
    'suggestedPriceRupees', c.suggested_price_rupees, 'minQty', c.min_qty, 'active', c.active, 'updatedAt', c.updated_at)
$$;

-- ───────────────────────────── Business profiles and growth (Rules R11) ─────────────────────────────

-- Growth since joining, as percentages. Money stays with the owner and the team.
create or replace function public.business_growth_json(p_user uuid, p_numbers boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  with g as (select * from public.business_growth where user_id = p_user),
       f as (select * from g order by month limit 1),
       l as (select * from g order by month desc limit 1),
       rf as (select * from g where revenue_rupees > 0 order by month limit 1),
       rl as (select * from g where revenue_rupees is not null order by month desc limit 1)
  select jsonb_build_object(
    'months', (select count(*) from g),
    'revenuePct', (select round(100.0 * (rl.revenue_rupees - rf.revenue_rupees) / rf.revenue_rupees) from rf, rl where rf.month < rl.month),
    'teamPct', (select round(100.0 * (l.team_size - f.team_size) / nullif(f.team_size, 0)) from f, l where f.month < l.month),
    'clientsPct', (select round(100.0 * (l.clients - f.clients) / nullif(f.clients, 0)) from f, l where f.month < l.month),
    'series', coalesce((select jsonb_agg(jsonb_build_object('month', to_char(g.month, 'YYYY-MM'),
                         'revenueIndex', case when rf.revenue_rupees > 0 and g.revenue_rupees is not null then round(100.0 * g.revenue_rupees / rf.revenue_rupees) end,
                         'teamSize', g.team_size, 'clients', g.clients)
                         || case when p_numbers then jsonb_build_object('revenueRupees', g.revenue_rupees, 'note', g.note) else '{}'::jsonb end
                         order by g.month)
                        from g left join rf on true), '[]'::jsonb))
$$;

create or replace function public.business_metrics(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'dealsAsProvider', (select count(*) from public.deals where provider_id = p_user and status = 'completed'),
    'dealsAsBuyer', (select count(*) from public.deals where buyer_id = p_user and status = 'completed'),
    'dealsActive', (select count(*) from public.deals where (buyer_id = p_user or provider_id = p_user)
                    and status in ('offered', 'papers_sent', 'in_progress', 'quality_check', 'delivered')),
    'qualityChecksPassed', (select count(*) from public.deal_quality_checks q join public.deals d on d.id = q.deal_id
                            where d.provider_id = p_user and q.result = 'pass'),
    'problemsSolved', (select count(*) from public.business_problems where owner_id = p_user and status = 'solved'),
    'businessesReferred', (select count(*) from public.profiles where referred_by = p_user))
$$;

create or replace function public.business_public_json(b public.business_profiles, p_full boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'userId', case when p_full then b.user_id end, 'slug', b.slug, 'name', b.display_name, 'businessType', b.business_type,
    'industry', b.industry, 'city', b.city, 'about', b.about, 'foundedYear', b.founded_year, 'teamSize', b.team_size,
    'tier', b.tier, 'verified', b.verified, 'joinedOn', b.joined_on,
    'monthsInGroup', (extract(year from age(current_date, b.joined_on)) * 12 + extract(month from age(current_date, b.joined_on)))::int,
    'kind', (select case role when 'provider' then 'provider' else 'customer' end from public.profiles where id = b.user_id),
    'capabilities', coalesce((select to_jsonb(capabilities) from public.provider_profiles where user_id = b.user_id), '[]'::jsonb),
    'metrics', public.business_metrics(b.user_id),
    'growth', case when p_full or b.show_growth then public.business_growth_json(b.user_id, p_full) end)
  || case when p_full then jsonb_build_object('listed', b.listed, 'showGrowth', b.show_growth, 'referralCode', b.referral_code,
                                              'profileComplete', b.profile_completed_at is not null) else '{}'::jsonb end
$$;

create or replace function public.my_business() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  b := public.ensure_business(me.id);
  return public.business_public_json(b, true) || jsonb_build_object(
    'referredBy', (select public.business_name(me.referred_by) where me.referred_by is not null),
    'canClaimReferral', me.referred_by is null and me.created_at > now() - interval '14 days',
    'referrals', coalesce((select jsonb_agg(jsonb_build_object('name', public.business_name(p.id), 'joinedOn', p.created_at::date) order by p.created_at desc)
                           from (select * from public.profiles where referred_by = me.id order by created_at desc limit 100) p), '[]'::jsonb));
end $$;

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

create or replace function public.save_growth(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v_month date;
begin
  me := public.require_role(array['customer', 'provider']);
  perform public.ensure_business(me.id);
  begin v_month := to_date(p ->> 'month', 'YYYY-MM');
  exception when others then raise exception 'Pick a month.' using errcode = '22023'; end;
  if v_month is null or v_month > date_trunc('month', current_date) or v_month < date '2000-01-01' then
    raise exception 'Pick a month that has started.' using errcode = '22023';
  end if;
  if (select count(*) from public.business_growth where user_id = me.id) >= 240
     and not exists (select 1 from public.business_growth where user_id = me.id and month = v_month) then
    raise exception 'You can keep up to 20 years of monthly figures.' using errcode = '22023';
  end if;
  insert into public.business_growth (user_id, month, revenue_rupees, team_size, clients, note)
  values (me.id, v_month, public.b2b_rupees(p, 'revenueRupees', 'revenueText'), nullif(p ->> 'teamSize', '')::int,
          nullif(p ->> 'clients', '')::int, public.b2b_text(p, 'note', 300))
  on conflict (user_id, month) do update set revenue_rupees = excluded.revenue_rupees, team_size = excluded.team_size,
    clients = excluded.clients, note = excluded.note;
  return public.business_growth_json(me.id, true);
end $$;

create or replace function public.delete_growth(p_month text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  delete from public.business_growth where user_id = me.id and month = to_date(p_month, 'YYYY-MM');
  return public.business_growth_json(me.id, true);
end $$;

-- A member's public profile: members see listed businesses; the owner and the team always can
create or replace function public.business_view(p_slug text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  select * into b from public.business_profiles where slug = lower(p_slug);
  if b.user_id is null or not (b.listed or b.user_id = me.id or public.is_team()) then
    raise exception 'This business profile is not public.' using errcode = 'P0002';
  end if;
  return public.business_public_json(b, b.user_id = me.id or public.is_team())
         || jsonb_build_object('mine', b.user_id = me.id);
end $$;

create or replace function public.business_directory(p_q text default '', p_kind text default 'all') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_q text := '%' || lower(trim(coalesce(p_q, ''))) || '%';
begin
  perform public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  return coalesce((select jsonb_agg(x) from (
    select jsonb_build_object('slug', b.slug, 'name', b.display_name, 'businessType', b.business_type, 'industry', b.industry,
                              'city', b.city, 'tier', b.tier, 'verified', b.verified, 'joinedOn', b.joined_on,
                              'kind', case p.role when 'provider' then 'provider' else 'customer' end,
                              'growth', case when b.show_growth then (public.business_growth_json(b.user_id, false) - 'series') end) x
    from public.business_profiles b join public.profiles p on p.id = b.user_id and p.active and p.role in ('customer', 'provider')
    where b.listed and (p_q is null or trim(p_q) = '' or lower(b.display_name) like v_q or lower(b.industry) like v_q or lower(b.city) like v_q)
      and (p_kind = 'all' or (p_kind = 'provider') = (p.role = 'provider'))
    order by b.verified desc, b.tier = 'strategic' desc, b.tier = 'growth' desc, b.display_name
    limit 120) s), '[]'::jsonb);
end $$;

create or replace function public.claim_referral(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  if me.referred_by is not null then return jsonb_build_object('claimed', false, 'reason', 'already'); end if;
  if me.created_at < now() - interval '14 days' then return jsonb_build_object('claimed', false, 'reason', 'too_late'); end if;
  select * into b from public.business_profiles where referral_code = upper(trim(coalesce(p_code, '')));
  if b.user_id is null or b.user_id = me.id then return jsonb_build_object('claimed', false, 'reason', 'unknown'); end if;
  update public.profiles set referred_by = b.user_id where id = me.id;
  perform public.enqueue_email(b.user_id, null, 'update', 'A business joined through your invite',
    public.business_name(me.id) || ' joined the Jaipur Technology group through your invite link. Thank you for growing the group.', '', '/business');
  return jsonb_build_object('claimed', true, 'by', b.display_name);
end $$;

create or replace function public.admin_businesses(p_q text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_q text := '%' || lower(trim(coalesce(p_q, ''))) || '%';
begin
  perform public.require_role(array['staff', 'superadmin']);
  -- Make sure every provider has a profile, so the team can set tiers
  perform public.ensure_business(p.id) from public.profiles p
  where p.role = 'provider' and p.active and not exists (select 1 from public.business_profiles b where b.user_id = p.id);
  return coalesce((select jsonb_agg(x) from (
    select public.business_public_json(b, true) || jsonb_build_object(
             'user', public.user_json(b.user_id),
             -- Only whether each free tool is in use: what is inside stays private (Rules R16.2)
             'tools', jsonb_build_object('inventory', exists (select 1 from public.inv_items i where i.owner_id = b.user_id),
                                         'crm', exists (select 1 from public.crm_contacts c where c.owner_id = b.user_id),
                                         'hrm', exists (select 1 from public.hr_employees h where h.owner_id = b.user_id))) x
    from public.business_profiles b
    where p_q is null or trim(p_q) = '' or lower(b.display_name) like v_q or lower(b.city) like v_q or lower(b.slug) like v_q
    order by b.verified desc, b.tier = 'strategic' desc, b.tier = 'growth' desc, b.updated_at desc
    limit 300) s), '[]'::jsonb);
end $$;

create or replace function public.team_set_business(p_user uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['staff', 'superadmin']);
  b := public.ensure_business(p_user);
  if b.user_id is null then raise exception 'Business not found.' using errcode = 'P0002'; end if;
  if coalesce(p ->> 'tier', b.tier) not in ('member', 'growth', 'strategic') then raise exception 'Unknown tier.' using errcode = '22023'; end if;
  update public.business_profiles set tier = coalesce(p ->> 'tier', tier), verified = coalesce((p ->> 'verified')::boolean, verified), updated_at = now()
  where user_id = p_user returning * into b;
  if (p ->> 'verified')::boolean then
    perform public.enqueue_email(p_user, null, 'update', 'Your business is quality-verified by Jaipur Technology',
      'Jaipur Technology checked your business. Your profile now shows the verified mark to other members of the group.', '', '/business');
  end if;
  return public.business_public_json(b, true);
end $$;

-- ───────────────────────────── Problems (Rules R12) ─────────────────────────────

-- p keys: title, details, category, nature, urgency, budgetText, neededBy
create or replace function public.submit_problem(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_problems; v_title text := public.b2b_text(p, 'title', 160);
  v_details text := public.b2b_text(p, 'details', 4000);
begin
  me := public.require_role(array['customer', 'provider']);
  perform public.ensure_business(me.id);
  if char_length(v_title) < 5 then raise exception 'Give the problem a short title (5 characters or more).' using errcode = '22023'; end if;
  if char_length(v_details) < 20 then raise exception 'Describe the problem in a few sentences (20 characters or more).' using errcode = '22023'; end if;
  if coalesce(p ->> 'category', '') not in ('hardware', 'software', 'operations', 'people', 'finance', 'marketing', 'compliance', 'other') then
    raise exception 'Pick what kind of problem it is.' using errcode = '22023';
  end if;
  if coalesce(p ->> 'nature', '') not in ('operational', 'non_operational') then
    raise exception 'Say whether it stops or slows your daily work.' using errcode = '22023';
  end if;
  if (select count(*) from public.business_problems where owner_id = me.id
      and status in ('submitted', 'reviewing', 'sourcing', 'solution_offered', 'declined')) >= 20 then
    raise exception 'You have 20 open problems. Close or withdraw one first.' using errcode = '22023';
  end if;
  insert into public.business_problems (ref, owner_id, title, details, category, nature, urgency, budget_text, budget_rupees, needed_by, history)
  values (public.next_ref('PRB'), me.id, v_title, v_details, p ->> 'category', p ->> 'nature',
          case when p ->> 'urgency' in ('low', 'normal', 'high', 'critical') then p ->> 'urgency' else 'normal' end,
          public.b2b_text(p, 'budgetText', 80), public.b2b_rupees(p, 'budgetRupees', 'budgetText'),
          case when nullif(p ->> 'neededBy', '')::date >= current_date then (p ->> 'neededBy')::date end,
          jsonb_build_array(public.history_entry(me.full_name, public.side_of(me.role), 'submitted', 'Sent to Jaipur Technology')))
  returning * into b;
  perform public.notify_team('New problem ' || b.ref || ' (' || b.urgency || '): ' || b.title,
    public.business_name(me.id) || E' wrote about a ' || b.category || ' problem.' || E'\n\n' || left(b.details, 600), b.ref, '/admin?tab=problems');
  return public.problem_json(b, false);
end $$;

create or replace function public.my_problems() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  return coalesce((select jsonb_agg(public.problem_json(b, false) order by b.created_at desc)
                   from (select * from public.business_problems where owner_id = me.id order by created_at desc limit 200) b), '[]'::jsonb);
end $$;

create or replace function public.withdraw_problem(p_id uuid, p_reason text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_problems;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into b from public.business_problems where id = p_id and owner_id = me.id for update;
  if b.id is null then raise exception 'Problem not found.' using errcode = 'P0002'; end if;
  if b.status in ('accepted', 'solved', 'closed', 'withdrawn') then
    raise exception 'This problem can no longer be withdrawn.' using errcode = '22023';
  end if;
  update public.deals set status = 'cancelled', cancel_reason = 'The client withdrew the problem.', updated_at = now()
  where problem_id = b.id and status in ('draft', 'offered');
  update public.business_problems set status = 'withdrawn', updated_at = now(),
    history = history || public.history_entry(me.full_name, public.side_of(me.role), 'withdrawn', left(coalesce(p_reason, ''), 500))
  where id = b.id returning * into b;
  perform public.notify_team(b.ref || ' was withdrawn', b.title || E'\n\n' || coalesce(p_reason, ''), b.ref, '/admin?tab=problems');
  return public.problem_json(b, false);
end $$;

-- p_status: 'open' (default), 'all', or one status
create or replace function public.admin_problems(p_status text default 'open') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.problem_json(b.x, true) order by b.ord, (b.x).created_at desc) from (
    select x, case x.urgency when 'critical' then 0 when 'high' then 1 when 'normal' then 2 else 3 end ord
    from public.business_problems x
    where p_status = 'all' or x.status = p_status
       or (p_status = 'open' and x.status in ('submitted', 'reviewing', 'sourcing', 'solution_offered', 'declined', 'accepted'))
    order by (x.status = 'submitted') desc, x.created_at desc limit 300) b), '[]'::jsonb);
end $$;

-- p keys: status, teamNote, assignedTo, note
create or replace function public.team_update_problem(p_id uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_problems; v_status text := nullif(p ->> 'status', ''); v_note text := public.b2b_text(p, 'note', 1000);
  v_old text;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into b from public.business_problems where id = p_id for update;
  if b.id is null then raise exception 'Problem not found.' using errcode = 'P0002'; end if;
  v_old := b.status;
  if v_status is not null and v_status <> b.status then
    if not ((b.status = 'submitted' and v_status in ('reviewing', 'sourcing', 'closed'))
         or (b.status = 'reviewing' and v_status in ('sourcing', 'closed'))
         or (b.status = 'sourcing' and v_status in ('reviewing', 'closed'))
         or (b.status = 'declined' and v_status in ('reviewing', 'sourcing', 'closed'))
         or (b.status = 'accepted' and v_status = 'solved')) then
      raise exception 'A problem that is % cannot move to %.', public.status_label(b.status), public.status_label(v_status) using errcode = '22023';
    end if;
    if v_status = 'closed' and char_length(v_note) < 5 then
      raise exception 'Tell the business why you are closing it.' using errcode = '22023';
    end if;
  end if;
  if p ? 'assignedTo' and nullif(p ->> 'assignedTo', '') is not null
     and not exists (select 1 from public.profiles where id = (p ->> 'assignedTo')::uuid and role in ('staff', 'superadmin') and active) then
    raise exception 'Assign it to someone in the Jaipur Technology team.' using errcode = '22023';
  end if;
  update public.business_problems set
    status = coalesce(v_status, status),
    team_note = case when p ? 'teamNote' then public.b2b_text(p, 'teamNote', 4000) else team_note end,
    assigned_to = case when p ? 'assignedTo' then nullif(p ->> 'assignedTo', '')::uuid else assigned_to end,
    history = case when v_status is not null and v_status <> b.status or v_note <> ''
                   then history || public.history_entry(me.full_name, 'team', coalesce(v_status, b.status), v_note) else history end,
    updated_at = now()
  where id = b.id returning * into b;
  if v_status is not null and v_status <> v_old then
    perform public.enqueue_email(b.owner_id, null, 'update', b.ref || ' is now ' || public.status_label(b.status),
      'Jaipur Technology updated your problem "' || b.title || '": ' || public.status_label(b.status) || '.'
      || case when v_note <> '' then E'\n\n' || v_note else '' end, b.ref, '/problems');
  end if;
  return public.problem_json(b, true);
end $$;

-- ───────────────────────────── Sourcing: quotes from many Type 1 providers (Rules R13) ─────────────────────────────

-- p keys: problemId | enquiryId | buyerId, title, spec, category, quantity, neededBy, deliverCity, marketRupees, closesInDays
create or replace function public.team_create_rfq(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; r public.sourcing_requests; v_problem public.business_problems; v_enq public.enquiries; v_buyer uuid;
begin
  me := public.require_role(array['staff', 'superadmin']);
  if nullif(p ->> 'problemId', '') is not null then
    select * into v_problem from public.business_problems where id = (p ->> 'problemId')::uuid;
    if v_problem.id is null then raise exception 'Problem not found.' using errcode = 'P0002'; end if;
    if v_problem.status in ('accepted', 'solved', 'closed', 'withdrawn') then raise exception 'This problem is no longer open.' using errcode = '22023'; end if;
    v_buyer := v_problem.owner_id;
  elsif nullif(p ->> 'enquiryId', '') is not null then
    select * into v_enq from public.enquiries where id = (p ->> 'enquiryId')::uuid;
    if v_enq.id is null then raise exception 'Enquiry not found.' using errcode = 'P0002'; end if;
    v_buyer := v_enq.user_id;
  elsif nullif(p ->> 'buyerId', '') is not null then
    v_buyer := (p ->> 'buyerId')::uuid;
    if not exists (select 1 from public.profiles where id = v_buyer and role in ('customer', 'provider') and active) then
      raise exception 'Pick the business this is for.' using errcode = '22023';
    end if;
  end if;
  if char_length(public.b2b_text(p, 'title', 160)) < 5 or char_length(public.b2b_text(p, 'spec', 4000)) < 10 then
    raise exception 'Give the request a title and describe what is needed.' using errcode = '22023';
  end if;
  if coalesce(p ->> 'category', '') not in ('software', 'hardware', 'service', 'integration', 'visibility') then
    raise exception 'Pick a category.' using errcode = '22023';
  end if;
  insert into public.sourcing_requests (ref, problem_id, enquiry_id, buyer_id, title, spec, category, quantity, needed_by, deliver_city,
                                        market_rupees, closes_at, created_by)
  values (public.next_ref('RFQ'), v_problem.id, v_enq.id, v_buyer, public.b2b_text(p, 'title', 160), public.b2b_text(p, 'spec', 4000),
          p ->> 'category', public.b2b_text(p, 'quantity', 80), nullif(p ->> 'neededBy', '')::date, public.b2b_text(p, 'deliverCity', 80),
          nullif(public.b2b_rupees(p, 'marketRupees', 'marketText'), 0),
          now() + make_interval(days => greatest(1, least(coalesce(nullif(p ->> 'closesInDays', '')::int, 7), 60))), me.id)
  returning * into r;
  if v_problem.id is not null and v_problem.status in ('submitted', 'reviewing', 'declined') then
    update public.business_problems set status = 'sourcing', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'team', 'sourcing', 'Jaipur Technology is collecting quotes from its partners')
    where id = v_problem.id;
    perform public.enqueue_email(v_problem.owner_id, null, 'update', v_problem.ref || ': Jaipur Technology is collecting quotes',
      'Jaipur Technology is asking its partners for quotes on "' || v_problem.title || '". You will get one offer with the best result.', v_problem.ref, '/problems');
  end if;
  return public.rfq_json(r, true);
end $$;

-- Providers (or customers who supply) that fit a request, best first
create or replace function public.team_suggest_suppliers(p_rfq uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.sourcing_requests;
begin
  perform public.require_role(array['staff', 'superadmin']);
  select * into r from public.sourcing_requests where id = p_rfq;
  if r.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  return coalesce((select jsonb_agg(x) from (
    select public.user_json(p.id) || jsonb_build_object('business', public.business_name(p.id),
             'capabilities', coalesce(to_jsonb(pp.capabilities), '[]'::jsonb), 'verified', coalesce(b.verified, false),
             'dealsDone', (select count(*) from public.deals d where d.provider_id = p.id and d.status = 'completed'),
             'invited', exists (select 1 from public.sourcing_invites i where i.rfq_id = r.id and i.provider_id = p.id)) x
    from public.profiles p join public.provider_profiles pp on pp.user_id = p.id
    left join public.business_profiles b on b.user_id = p.id
    where p.role = 'provider' and p.active and r.category = any (pp.capabilities) and p.id is distinct from r.buyer_id
    order by coalesce(b.verified, false) desc, (select count(*) from public.deals d where d.provider_id = p.id and d.status = 'completed') desc, p.full_name
    limit 40) s), '[]'::jsonb);
end $$;

-- Invite chosen businesses to quote. Usually Type 1 providers; a Type 2 business can supply too (Rules R13.2)
create or replace function public.team_invite_suppliers(p_rfq uuid, p_ids uuid[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; r public.sourcing_requests; v uuid; n int := 0;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into r from public.sourcing_requests where id = p_rfq for update;
  if r.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  if r.status <> 'open' then raise exception 'This request is closed.' using errcode = '22023'; end if;
  if (select count(*) from public.sourcing_invites where rfq_id = r.id) + coalesce(array_length(p_ids, 1), 0) > 60 then
    raise exception 'Invite up to 60 businesses to one request.' using errcode = '22023';
  end if;
  foreach v in array coalesce(p_ids, '{}') loop
    if v = r.buyer_id then raise exception 'The business that needs this cannot quote for it.' using errcode = '22023'; end if;
    if not exists (select 1 from public.profiles where id = v and active and role in ('provider', 'customer')) then
      raise exception 'Only active businesses can be asked to quote.' using errcode = '22023';
    end if;
    insert into public.sourcing_invites (rfq_id, provider_id) values (r.id, v) on conflict do nothing;
    if found then
      n := n + 1;
      perform public.enqueue_email(v, null, 'update', 'Jaipur Technology asks you to quote: ' || r.ref,
        'Jaipur Technology has a requirement that fits your business: "' || r.title || '". Quotes close on ' || public.ist(r.closes_at)
        || '. Quotes go to Jaipur Technology, which runs the deal.', r.ref, '/quotes');
    end if;
  end loop;
  return jsonb_build_object('invited', n, 'rfq', public.rfq_json(r, true));
end $$;

create or replace function public.admin_rfqs(p_status text default 'open') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.rfq_json(r, true) order by r.created_at desc)
                   from (select * from public.sourcing_requests where p_status = 'all' or status = p_status
                         order by created_at desc limit 300) r), '[]'::jsonb);
end $$;

create or replace function public.admin_rfq_detail(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.sourcing_requests;
begin
  perform public.require_role(array['staff', 'superadmin']);
  select * into r from public.sourcing_requests where id = p_id;
  if r.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  return public.rfq_json(r, true) || jsonb_build_object(
    'invites', coalesce((select jsonb_agg(jsonb_build_object('provider', public.user_json(i.provider_id) || jsonb_build_object('business', public.business_name(i.provider_id)),
                                                             'status', i.status, 'declineReason', i.decline_reason, 'invitedAt', i.invited_at) order by i.invited_at)
                         from public.sourcing_invites i where i.rfq_id = r.id), '[]'::jsonb),
    'quotes', coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'priceRupees', q.price_rupees, 'priceText', q.price_text, 'leadDays', q.lead_days,
                                                            'warranty', q.warranty, 'validUntil', q.valid_until, 'notes', q.notes, 'status', q.status,
                                                            'updatedAt', q.updated_at,
                                                            'savingPct', case when r.market_rupees > q.price_rupees then round(100.0 * (r.market_rupees - q.price_rupees) / r.market_rupees) end,
                                                            'provider', public.user_json(q.provider_id) || jsonb_build_object('business', public.business_name(q.provider_id),
                                                              'verified', coalesce((select verified from public.business_profiles where user_id = q.provider_id), false)))
                                         order by q.status = 'withdrawn', q.price_rupees)
                        from public.sourcing_quotes q where q.rfq_id = r.id), '[]'::jsonb),
    'deal', (select public.deal_json(d, 'team') from public.deals d where d.rfq_id = r.id and d.status <> 'cancelled' order by d.created_at desc limit 1));
end $$;

create or replace function public.team_close_rfq(p_id uuid, p_status text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.sourcing_requests;
begin
  perform public.require_role(array['staff', 'superadmin']);
  if p_status not in ('closed', 'cancelled') then raise exception 'Close or cancel it.' using errcode = '22023'; end if;
  update public.sourcing_requests set status = p_status, updated_at = now() where id = p_id and status = 'open' returning * into r;
  if r.id is null then raise exception 'Only an open request can be closed.' using errcode = '22023'; end if;
  update public.sourcing_invites set status = 'not_selected' where rfq_id = r.id and status in ('invited', 'quoted');
  update public.sourcing_quotes set status = 'not_selected', updated_at = now() where rfq_id = r.id and status = 'submitted';
  return public.rfq_json(r, true);
end $$;

-- Requests I'm asked to quote on. Other quotes and the client's price are never shown (Rules R13.3)
create or replace function public.my_quote_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider', 'customer']);
  return coalesce((select jsonb_agg(x order by (x ->> 'open')::boolean desc, x ->> 'invitedAt' desc) from (
    select public.rfq_json(r, false) || jsonb_build_object('inviteStatus', i.status, 'invitedAt', i.invited_at, 'client', coalesce(public.business_name(r.buyer_id), 'Jaipur Technology'),
             'myQuote', (select jsonb_build_object('priceRupees', q.price_rupees, 'priceText', q.price_text, 'leadDays', q.lead_days,
                                                   'warranty', q.warranty, 'validUntil', q.valid_until, 'notes', q.notes, 'status', q.status, 'updatedAt', q.updated_at)
                         from public.sourcing_quotes q where q.rfq_id = r.id and q.provider_id = me.id)) x
    from (select * from public.sourcing_invites where provider_id = me.id order by invited_at desc limit 200) i
    join public.sourcing_requests r on r.id = i.rfq_id) s), '[]'::jsonb);
end $$;

-- p keys: priceRupees | priceText, leadDays, warranty, validUntil, notes
create or replace function public.submit_quote(p_rfq uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; r public.sourcing_requests; i public.sourcing_invites; v_price bigint; q public.sourcing_quotes;
begin
  me := public.require_role(array['provider', 'customer']);
  select * into i from public.sourcing_invites where rfq_id = p_rfq and provider_id = me.id;
  if i.rfq_id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  select * into r from public.sourcing_requests where id = p_rfq;
  if r.status <> 'open' or r.closes_at <= now() then raise exception 'Quotes for this request have closed.' using errcode = '22023'; end if;
  v_price := public.b2b_rupees(p, 'priceRupees', 'priceText');
  if v_price is null or v_price <= 0 then raise exception 'Enter your price in rupees, for example 2,40,000 or 2.4 Lakh.' using errcode = '22023'; end if;
  insert into public.sourcing_quotes (rfq_id, provider_id, price_rupees, price_text, lead_days, warranty, valid_until, notes)
  values (r.id, me.id, v_price, public.b2b_text(p, 'priceText', 80), nullif(p ->> 'leadDays', '')::int, public.b2b_text(p, 'warranty', 120),
          nullif(p ->> 'validUntil', '')::date, public.b2b_text(p, 'notes', 2000))
  on conflict (rfq_id, provider_id) do update set price_rupees = excluded.price_rupees, price_text = excluded.price_text,
    lead_days = excluded.lead_days, warranty = excluded.warranty, valid_until = excluded.valid_until, notes = excluded.notes,
    status = 'submitted', updated_at = now()
  returning * into q;
  update public.sourcing_invites set status = 'quoted', decline_reason = '' where rfq_id = r.id and provider_id = me.id;
  perform public.notify_team('Quote in for ' || r.ref || ': ₹' || to_char(v_price, 'FM99,99,99,99,999'),
    public.business_name(me.id) || ' quoted on "' || r.title || '".', r.ref, '/admin?tab=sourcing');
  return jsonb_build_object('ok', true, 'status', q.status);
end $$;

create or replace function public.decline_quote_request(p_rfq uuid, p_reason text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider', 'customer']);
  update public.sourcing_invites set status = 'declined', decline_reason = left(coalesce(p_reason, ''), 500)
  where rfq_id = p_rfq and provider_id = me.id and status in ('invited', 'quoted');
  if not found then raise exception 'This request can no longer be declined.' using errcode = '22023'; end if;
  update public.sourcing_quotes set status = 'withdrawn', updated_at = now() where rfq_id = p_rfq and provider_id = me.id and status = 'submitted';
  return jsonb_build_object('ok', true);
end $$;

-- ───────────────────────────── Deals with papers and quality checks (Rules R14) ─────────────────────────────

create or replace function public.deal_default_checks(p_deal uuid, p_category text) returns void
language sql security definer set search_path = public as $$
  insert into public.deal_quality_checks (deal_id, item, sort)
  select p_deal, item, ord from unnest(case p_category
    when 'hardware' then array['Model and specification match the order', 'Physical condition checked by a Jaipur Technology engineer',
                               'Power-on and function test passed on site', 'Warranty card, invoice and manuals handed over']
    when 'software' then array['Agreed features work as described', 'Tested on the client''s own setup by a Jaipur Technology engineer',
                               'Access, passwords and security reviewed', 'Source code, logins and handover notes delivered']
    else array['Work delivered as agreed in the deal papers', 'Checked on site by a Jaipur Technology engineer',
               'Client walkthrough done', 'Reports and handover notes delivered'] end) with ordinality as t(item, ord)
$$;

-- Award one quote: creates the deal between Jaipur Technology and each side (Rules R13.4)
-- p keys: title, summary, buyerCommissionPct, providerCommissionPct, timelineText
create or replace function public.team_award_quote(p_quote uuid, p jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; q public.sourcing_quotes; r public.sourcing_requests; d public.deals; s public.platform_settings;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into q from public.sourcing_quotes where id = p_quote;
  if q.id is null or q.status <> 'submitted' then raise exception 'Pick a quote that is still standing.' using errcode = '22023'; end if;
  select * into r from public.sourcing_requests where id = q.rfq_id for update;
  if r.status <> 'open' then raise exception 'This request is already decided.' using errcode = '22023'; end if;
  if r.buyer_id is null then raise exception 'Link this request to the business that needs it first.' using errcode = '22023'; end if;
  select * into s from public.platform_settings where id;
  insert into public.deals (ref, title, summary, category, buyer_id, provider_id, problem_id, enquiry_id, rfq_id, quote_id,
                            provider_price_rupees, buyer_commission_pct, provider_commission_pct, market_rupees, timeline_text, created_by, history)
  values (public.next_ref('JTD'), coalesce(nullif(public.b2b_text(p, 'title', 160), ''), r.title),
          coalesce(nullif(public.b2b_text(p, 'summary', 3000), ''), r.spec), r.category, r.buyer_id, q.provider_id,
          r.problem_id, r.enquiry_id, r.id, q.id, q.price_rupees,
          coalesce(nullif(p ->> 'buyerCommissionPct', '')::numeric, s.buyer_commission_pct),
          coalesce(nullif(p ->> 'providerCommissionPct', '')::numeric, s.provider_commission_pct),
          r.market_rupees, coalesce(nullif(public.b2b_text(p, 'timelineText', 120), ''), case when q.lead_days is not null then q.lead_days || ' days' else '' end),
          me.id, jsonb_build_array(public.history_entry(me.full_name, 'team', 'draft', 'Best quote picked from ' ||
            (select count(*) from public.sourcing_quotes x where x.rfq_id = r.id and x.status <> 'withdrawn') || ' quotes')))
  returning * into d;
  perform public.deal_default_checks(d.id, d.category);
  update public.sourcing_requests set status = 'awarded', updated_at = now() where id = r.id;
  update public.sourcing_quotes set status = case when id = q.id then 'awarded' else 'not_selected' end, updated_at = now()
  where rfq_id = r.id and status = 'submitted';
  update public.sourcing_invites set status = case when provider_id = q.provider_id then 'awarded' else 'not_selected' end
  where rfq_id = r.id and status in ('invited', 'quoted');
  perform public.enqueue_email(q.provider_id, null, 'update', 'Your quote for ' || r.ref || ' was picked',
    'Jaipur Technology picked your quote for "' || r.title || '". The deal papers between you and Jaipur Technology follow once the client confirms.', d.ref, '/deals');
  perform public.enqueue_email(i.provider_id, null, 'update', r.ref || ': another quote was picked',
    'Thank you for quoting on "' || r.title || '". Jaipur Technology went with another quote this time.', r.ref, '/quotes')
  from public.sourcing_invites i where i.rfq_id = r.id and i.status = 'not_selected';
  return public.deal_json(d, 'team');
end $$;

-- A deal without a request for quotes. p keys: buyerId, providerId, title, summary, category,
-- providerPriceRupees | providerPriceText, buyerCommissionPct, providerCommissionPct, marketRupees, timelineText, problemId, enquiryId
create or replace function public.team_create_deal(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deals; s public.platform_settings; v_buyer uuid := nullif(p ->> 'buyerId', '')::uuid;
  v_provider uuid := nullif(p ->> 'providerId', '')::uuid; v_price bigint := public.b2b_rupees(p, 'providerPriceRupees', 'providerPriceText');
begin
  me := public.require_role(array['staff', 'superadmin']);
  if nullif(p ->> 'problemId', '') is not null then
    select owner_id into v_buyer from public.business_problems where id = (p ->> 'problemId')::uuid;
  end if;
  if v_buyer is null or not exists (select 1 from public.profiles where id = v_buyer and role in ('customer', 'provider') and active) then
    raise exception 'Pick the business that is buying.' using errcode = '22023';
  end if;
  if v_provider is not null and (v_provider = v_buyer or not exists (select 1 from public.profiles where id = v_provider and role in ('customer', 'provider') and active)) then
    raise exception 'Pick a different business to supply it.' using errcode = '22023';
  end if;
  if v_price is null or v_price <= 0 then raise exception 'Enter the supplier''s price.' using errcode = '22023'; end if;
  if coalesce(p ->> 'category', '') not in ('software', 'hardware', 'service', 'integration', 'visibility') then raise exception 'Pick a category.' using errcode = '22023'; end if;
  if char_length(public.b2b_text(p, 'title', 160)) < 3 then raise exception 'Give the deal a title.' using errcode = '22023'; end if;
  select * into s from public.platform_settings where id;
  insert into public.deals (ref, title, summary, category, buyer_id, provider_id, problem_id, enquiry_id, provider_price_rupees,
                            buyer_commission_pct, provider_commission_pct, market_rupees, timeline_text, created_by, history)
  values (public.next_ref('JTD'), public.b2b_text(p, 'title', 160), public.b2b_text(p, 'summary', 3000), p ->> 'category', v_buyer, v_provider,
          nullif(p ->> 'problemId', '')::uuid, nullif(p ->> 'enquiryId', '')::uuid, v_price,
          coalesce(nullif(p ->> 'buyerCommissionPct', '')::numeric, s.buyer_commission_pct),
          coalesce(nullif(p ->> 'providerCommissionPct', '')::numeric, s.provider_commission_pct),
          nullif(public.b2b_rupees(p, 'marketRupees', 'marketText'), 0), public.b2b_text(p, 'timelineText', 120), me.id,
          jsonb_build_array(public.history_entry(me.full_name, 'team', 'draft', 'Deal drafted by Jaipur Technology')))
  returning * into d;
  perform public.deal_default_checks(d.id, d.category);
  return public.deal_json(d, 'team');
end $$;

-- While a deal is a draft or waiting for the client. p keys as team_create_deal (not buyer)
create or replace function public.team_save_deal(p_id uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deals; v_price bigint := public.b2b_rupees(p, 'providerPriceRupees', 'providerPriceText');
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into d from public.deals where id = p_id for update;
  if d.id is null then raise exception 'Deal not found.' using errcode = 'P0002'; end if;
  if d.status not in ('draft', 'offered') then raise exception 'The terms are fixed once papers go out.' using errcode = '22023'; end if;
  if nullif(p ->> 'providerId', '') is not null and ((p ->> 'providerId')::uuid = d.buyer_id
     or not exists (select 1 from public.profiles where id = (p ->> 'providerId')::uuid and role in ('customer', 'provider') and active)) then
    raise exception 'Pick a different business to supply it.' using errcode = '22023';
  end if;
  update public.deals set
    title = coalesce(nullif(public.b2b_text(p, 'title', 160), ''), title),
    summary = case when p ? 'summary' then public.b2b_text(p, 'summary', 3000) else summary end,
    provider_id = coalesce(nullif(p ->> 'providerId', '')::uuid, provider_id),
    provider_price_rupees = coalesce(nullif(v_price, 0), provider_price_rupees),
    buyer_commission_pct = coalesce(nullif(p ->> 'buyerCommissionPct', '')::numeric, buyer_commission_pct),
    provider_commission_pct = coalesce(nullif(p ->> 'providerCommissionPct', '')::numeric, provider_commission_pct),
    market_rupees = case when p ? 'marketRupees' or p ? 'marketText' then nullif(public.b2b_rupees(p, 'marketRupees', 'marketText'), 0) else market_rupees end,
    timeline_text = case when p ? 'timelineText' then public.b2b_text(p, 'timelineText', 120) else timeline_text end,
    qc_engineer_id = case when p ? 'qcEngineerId' then nullif(p ->> 'qcEngineerId', '')::uuid else qc_engineer_id end,
    updated_at = now()
  where id = d.id returning * into d;
  if d.qc_engineer_id is not null and not exists (select 1 from public.profiles where id = d.qc_engineer_id and role in ('staff', 'superadmin')) then
    raise exception 'The quality engineer must be in the Jaipur Technology team.' using errcode = '22023';
  end if;
  return public.deal_json(d, 'team');
end $$;

-- Team offers the deal to the client, who sees only the price to them (Rules R14.1)
create or replace function public.team_offer_deal(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deals;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into d from public.deals where id = p_id for update;
  if d.id is null or d.status <> 'draft' then raise exception 'Only a draft deal can be offered.' using errcode = '22023'; end if;
  if d.provider_id is null then raise exception 'Pick the business that will supply it first.' using errcode = '22023'; end if;
  update public.deals set status = 'offered', updated_at = now(),
    history = history || public.history_entry(me.full_name, 'team', 'offered', 'Offered to the client at ₹' || to_char(d.buyer_price_rupees, 'FM99,99,99,99,999'))
  where id = d.id returning * into d;
  if d.problem_id is not null then
    update public.business_problems set status = 'solution_offered', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'team', 'solution_offered', 'Solution offered: ' || d.title)
    where id = d.problem_id and status in ('submitted', 'reviewing', 'sourcing', 'declined');
  end if;
  perform public.enqueue_email(d.buyer_id, null, 'update', 'Your solution is ready: ' || d.ref,
    'Jaipur Technology has a solution for "' || d.title || '" at ₹' || to_char(d.buyer_price_rupees, 'FM99,99,99,99,999')
    || case when d.timeline_text <> '' then ', in ' || d.timeline_text else '' end || E'.\n\nAccept or decline it in Deals.', d.ref, '/deals');
  return public.deal_json(d, 'team');
end $$;

-- The client accepts (papers go out to both sides) or declines with a reason
create or replace function public.decide_deal(p_id uuid, p_decision text, p_reason text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deals;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into d from public.deals where id = p_id and buyer_id = me.id for update;
  if d.id is null then raise exception 'Deal not found.' using errcode = 'P0002'; end if;
  if d.status <> 'offered' then raise exception 'This deal is not waiting for your answer.' using errcode = '22023'; end if;
  if p_decision = 'accept' then
    update public.deals set status = 'papers_sent', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'customer', 'papers_sent', 'Client accepted. MOU and deal papers sent to both sides.')
    where id = d.id returning * into d;
    insert into public.deal_documents (deal_id, kind, party, title, needs_signature, added_by) values
      (d.id, 'mou', 'buyer', 'MOU between Jaipur Technology and the client', true, me.id),
      (d.id, 'mou', 'provider', 'MOU between Jaipur Technology and the supplier', true, me.id);
    update public.business_problems set status = 'accepted', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'customer', 'accepted', 'Accepted ' || d.ref)
    where id = d.problem_id;
    perform public.enqueue_email(d.buyer_id, null, 'update', 'Sign your MOU for ' || d.ref,
      'Thank you for accepting "' || d.title || '". Your MOU with Jaipur Technology is ready in Deals: print it, sign it, and add the signed copy there.', d.ref, '/deals');
    perform public.enqueue_email(d.provider_id, null, 'update', 'Sign your MOU for ' || d.ref,
      'The deal "' || d.title || '" is confirmed. Your MOU with Jaipur Technology is ready in Deals: print it, sign it, and add the signed copy there.', d.ref, '/deals');
    perform public.notify_team(d.ref || ' accepted by the client', d.title, d.ref, '/admin?tab=deals');
  elsif p_decision = 'decline' then
    if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Tell Jaipur Technology why, so it can find a better fit.' using errcode = '22023'; end if;
    update public.deals set status = 'cancelled', cancel_reason = left(p_reason, 1000), updated_at = now(),
      history = history || public.history_entry(me.full_name, 'customer', 'cancelled', 'Client declined: ' || left(p_reason, 500))
    where id = d.id returning * into d;
    update public.business_problems set status = 'declined', decline_reason = left(p_reason, 1000), updated_at = now(),
      history = history || public.history_entry(me.full_name, 'customer', 'declined', left(p_reason, 500))
    where id = d.problem_id and status = 'solution_offered';
    perform public.notify_team(d.ref || ' declined by the client', d.title || E'\n\nReason: ' || p_reason, d.ref, '/admin?tab=deals');
  else
    raise exception 'Accept or decline.' using errcode = '22023';
  end if;
  return public.deal_json(d, 'buyer');
end $$;

-- A side records the link to its signed copy (they sign it themselves, on paper or with their e-sign tool)
create or replace function public.record_signed_copy(p_doc uuid, p_url text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; doc public.deal_documents; d public.deals; v_side text;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into doc from public.deal_documents where id = p_doc for update;
  select * into d from public.deals where id = doc.deal_id;
  v_side := case when d.buyer_id = me.id then 'buyer' when d.provider_id = me.id then 'provider' end;
  if doc.id is null or v_side is null or doc.party not in (v_side, 'both') then raise exception 'Document not found.' using errcode = 'P0002'; end if;
  if not doc.needs_signature then raise exception 'This document does not need your signature.' using errcode = '22023'; end if;
  if d.status not in ('papers_sent', 'in_progress', 'quality_check', 'delivered') then raise exception 'This deal is not open for papers.' using errcode = '22023'; end if;
  if coalesce(p_url, '') !~ '^https://[^\s]{4,}$' or char_length(p_url) > 500 then
    raise exception 'Paste the https link to your signed copy (Google Drive, Dropbox, OneDrive or your e-sign tool).' using errcode = '22023';
  end if;
  update public.deal_documents set signed_url = p_url, signed_at = now(), signed_by = me.id where id = doc.id;
  if doc.kind = 'mou' then
    update public.deals set
      buyer_signed_at = case when v_side = 'buyer' then now() else buyer_signed_at end,
      provider_signed_at = case when v_side = 'provider' then now() else provider_signed_at end,
      history = history || public.history_entry(me.full_name, public.side_of(me.role), status, 'Signed MOU added by the ' || case v_side when 'buyer' then 'client' else 'supplier' end),
      updated_at = now()
    where id = d.id returning * into d;
  end if;
  perform public.notify_team(d.ref || ': signed copy added by the ' || case v_side when 'buyer' then 'client' else 'supplier' end, doc.title, d.ref, '/admin?tab=deals');
  return public.deal_json(d, v_side);
end $$;

-- Team moves the deal (Rules R14.3): papers_sent -> in_progress -> quality_check -> delivered; cancel with a reason
create or replace function public.team_deal_status(p_id uuid, p_status text, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deals; v_pending int; v_total int;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into d from public.deals where id = p_id for update;
  if d.id is null then raise exception 'Deal not found.' using errcode = 'P0002'; end if;
  select count(*), count(*) filter (where result <> 'pass') into v_total, v_pending from public.deal_quality_checks where deal_id = d.id;
  if p_status = 'in_progress' and d.status = 'papers_sent' then
    if d.buyer_signed_at is null or d.provider_signed_at is null then
      raise exception 'Both sides must add their signed MOU first.' using errcode = '22023';
    end if;
    update public.deals set jtc_signed_at = now() where id = d.id;
  elsif p_status = 'in_progress' and d.status = 'quality_check' then null;
  elsif p_status = 'quality_check' and d.status = 'in_progress' then
    if d.qc_engineer_id is null then raise exception 'Assign the Jaipur Technology engineer who will check the work.' using errcode = '22023'; end if;
  elsif p_status = 'delivered' and d.status = 'quality_check' then
    if v_total = 0 or v_pending > 0 then raise exception 'Every quality check must pass before handing over.' using errcode = '22023'; end if;
  elsif p_status = 'completed' and d.status = 'delivered' then
    if d.delivered_at > now() - interval '7 days' then
      raise exception 'The client confirms it, or you can complete it 7 days after hand-over.' using errcode = '22023';
    end if;
  elsif p_status = 'cancelled' and d.status not in ('delivered', 'completed', 'cancelled') then
    if char_length(trim(coalesce(p_note, ''))) < 5 then raise exception 'Give a reason for cancelling.' using errcode = '22023'; end if;
  else
    raise exception 'A deal that is % cannot move to %.', public.status_label(d.status), public.status_label(p_status) using errcode = '22023';
  end if;
  update public.deals set status = p_status, updated_at = now(),
    delivered_at = case when p_status = 'delivered' then now() else delivered_at end,
    completed_at = case when p_status = 'completed' then now() else completed_at end,
    cancel_reason = case when p_status = 'cancelled' then left(p_note, 1000) else cancel_reason end,
    history = history || public.history_entry(me.full_name, 'team', p_status, left(coalesce(p_note, ''), 1000))
  where id = d.id returning * into d;
  if p_status = 'completed' then
    update public.business_problems set status = 'solved', updated_at = now(),
      history = history || public.history_entry(me.full_name, 'team', 'solved', 'Completed ' || d.ref) where id = d.problem_id and status = 'accepted';
  end if;
  perform public.enqueue_email(u, null, 'update', d.ref || ' is now ' || public.status_label(d.status),
    '"' || d.title || '" is now ' || public.status_label(d.status) || '.' || case when coalesce(p_note, '') <> '' then E'\n\n' || p_note else '' end, d.ref, '/deals')
  from unnest(array_remove(array[d.buyer_id, d.provider_id], null)) u;
  return public.deal_json(d, 'team');
end $$;

-- The client confirms they received it; the deal is complete
create or replace function public.confirm_deal(p_id uuid, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deals;
begin
  me := public.require_role(array['customer', 'provider']);
  update public.deals set status = 'completed', completed_at = now(), updated_at = now(),
    history = history || public.history_entry(me.full_name, 'customer', 'completed', coalesce(nullif(left(p_note, 500), ''), 'Client confirmed hand-over'))
  where id = p_id and buyer_id = me.id and status = 'delivered' returning * into d;
  if d.id is null then raise exception 'Only a handed-over deal can be confirmed.' using errcode = '22023'; end if;
  update public.business_problems set status = 'solved', updated_at = now(),
    history = history || public.history_entry(me.full_name, 'customer', 'solved', 'Completed ' || d.ref) where id = d.problem_id and status = 'accepted';
  perform public.notify_team(d.ref || ' confirmed by the client', d.title, d.ref, '/admin?tab=deals');
  return public.deal_json(d, 'buyer');
end $$;

-- Quality checks: the team sets the list; its engineer records each result (Rules R14.5)
-- p_items: [{id?, item}] in order; pending ones not listed are removed
create or replace function public.team_set_checks(p_deal uuid, p_items jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deals; x jsonb; i int := 0; v_keep uuid[] := '{}'; v uuid;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into d from public.deals where id = p_deal for update;
  if d.id is null or d.status in ('delivered', 'completed', 'cancelled') then raise exception 'The checks are fixed for this deal.' using errcode = '22023'; end if;
  if jsonb_array_length(coalesce(p_items, '[]')) > 30 then raise exception 'Keep it to 30 checks.' using errcode = '22023'; end if;
  for x in select * from jsonb_array_elements(coalesce(p_items, '[]')) loop
    i := i + 1;
    if char_length(trim(coalesce(x ->> 'item', ''))) < 3 then continue; end if;
    if nullif(x ->> 'id', '') is not null then
      update public.deal_quality_checks set item = left(trim(x ->> 'item'), 200), sort = i where id = (x ->> 'id')::uuid and deal_id = d.id returning id into v;
    else
      insert into public.deal_quality_checks (deal_id, item, sort) values (d.id, left(trim(x ->> 'item'), 200), i) returning id into v;
    end if;
    if v is not null then v_keep := v_keep || v; end if;
    v := null;
  end loop;
  delete from public.deal_quality_checks where deal_id = d.id and result = 'pending' and not (id = any (v_keep));
  return public.deal_detail(d.id);
end $$;

create or replace function public.team_check_result(p_check uuid, p_result text, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; q public.deal_quality_checks; d public.deals;
begin
  me := public.require_role(array['staff', 'superadmin']);
  if p_result not in ('pass', 'fail', 'pending') then raise exception 'Pass or fail.' using errcode = '22023'; end if;
  select * into q from public.deal_quality_checks where id = p_check;
  select * into d from public.deals where id = q.deal_id;
  if d.id is null or d.status not in ('in_progress', 'quality_check') then raise exception 'Checks are recorded while the work is being done or checked.' using errcode = '22023'; end if;
  if p_result = 'fail' and char_length(trim(coalesce(p_note, ''))) < 3 then raise exception 'Say what failed.' using errcode = '22023'; end if;
  update public.deal_quality_checks set result = p_result, note = left(coalesce(p_note, ''), 500),
    checked_by = case when p_result = 'pending' then null else me.id end, checked_at = case when p_result = 'pending' then null else now() end
  where id = q.id;
  if p_result = 'fail' then
    perform public.enqueue_email(d.provider_id, null, 'update', d.ref || ': a quality check needs fixing',
      'Jaipur Technology''s engineer checked "' || q.item || '" and it needs work: ' || p_note, d.ref, '/deals');
  end if;
  return public.deal_detail(d.id);
end $$;

-- p keys: kind, party, title, url, needsSignature
create or replace function public.team_add_deal_document(p_deal uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deals;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into d from public.deals where id = p_deal;
  if d.id is null or d.status in ('draft', 'cancelled') then raise exception 'Add papers once the client has accepted.' using errcode = '22023'; end if;
  if coalesce(p ->> 'kind', '') not in ('deal_paper', 'purchase_order', 'invoice', 'quality_report', 'delivery_note', 'other', 'mou') then
    raise exception 'Pick the kind of document.' using errcode = '22023';
  end if;
  if coalesce(p ->> 'party', '') not in ('buyer', 'provider') then
    raise exception 'Say which side gets it: each side only sees its own papers with Jaipur Technology.' using errcode = '22023';
  end if;
  if coalesce(p ->> 'url', '') !~ '^https://[^\s]{4,}$' or char_length(p ->> 'url') > 500 then raise exception 'Paste the https link to the document.' using errcode = '22023'; end if;
  if (select count(*) from public.deal_documents where deal_id = d.id) >= 40 then raise exception 'A deal holds up to 40 documents.' using errcode = '22023'; end if;
  insert into public.deal_documents (deal_id, kind, party, title, url, needs_signature, added_by)
  values (d.id, p ->> 'kind', p ->> 'party', left(coalesce(nullif(trim(p ->> 'title'), ''), initcap(replace(p ->> 'kind', '_', ' '))), 160),
          p ->> 'url', coalesce((p ->> 'needsSignature')::boolean, false), me.id);
  perform public.enqueue_email(case p ->> 'party' when 'buyer' then d.buyer_id else d.provider_id end, null, 'update',
    'New document for ' || d.ref, 'Jaipur Technology added "' || coalesce(nullif(trim(p ->> 'title'), ''), p ->> 'kind') || '" to ' || d.ref || '.', d.ref, '/deals');
  return public.deal_detail(d.id);
end $$;

-- p_what: buyer_paid | provider_paid
create or replace function public.team_deal_payment(p_id uuid, p_what text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; d public.deals;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into d from public.deals where id = p_id for update;
  if d.id is null or d.status in ('draft', 'offered', 'cancelled') then raise exception 'Payments are recorded once papers are out.' using errcode = '22023'; end if;
  if p_what = 'buyer_paid' then
    update public.deals set buyer_paid_at = coalesce(buyer_paid_at, now()), updated_at = now(),
      history = history || public.history_entry(me.full_name, 'team', status, 'Payment from the client received') where id = d.id returning * into d;
  elsif p_what = 'provider_paid' then
    if d.status not in ('delivered', 'completed') then raise exception 'The supplier is paid after hand-over.' using errcode = '22023'; end if;
    update public.deals set provider_paid_at = coalesce(provider_paid_at, now()), updated_at = now(),
      history = history || public.history_entry(me.full_name, 'team', status, 'Supplier paid') where id = d.id returning * into d;
    perform public.enqueue_email(d.provider_id, null, 'update', 'Payout sent for ' || d.ref,
      'Jaipur Technology paid ₹' || to_char(d.provider_payout_rupees, 'FM99,99,99,99,999') || ' for "' || d.title || '".', d.ref, '/deals');
  else
    raise exception 'Unknown payment.' using errcode = '22023';
  end if;
  return public.deal_json(d, 'team');
end $$;

-- One deal, shaped for whoever asks (Rules R14.2)
create or replace function public.deal_detail(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; d public.deals; v_side text;
begin
  me := public.require_role(array['customer', 'provider', 'staff', 'superadmin']);
  select * into d from public.deals where id = p_id;
  v_side := case when me.role in ('staff', 'superadmin') then 'team' when d.buyer_id = me.id then 'buyer' when d.provider_id = me.id then 'provider' end;
  if d.id is null or v_side is null or (v_side = 'provider' and d.status = 'draft') then raise exception 'Deal not found.' using errcode = 'P0002'; end if;
  return public.deal_json(d, v_side) || jsonb_build_object(
    'company', (select jsonb_build_object('name', company_name, 'gstin', pay_gstin) from public.platform_settings where id),
    'party', case v_side when 'buyer' then public.user_json(me.id) || jsonb_build_object('business', public.business_name(me.id))
                         when 'provider' then public.user_json(me.id) || jsonb_build_object('business', public.business_name(me.id)) end,
    'documents', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'kind', x.kind, 'party', x.party, 'title', x.title, 'url', x.url,
                                                               'needsSignature', x.needs_signature, 'signedUrl', x.signed_url, 'signedAt', x.signed_at,
                                                               'createdAt', x.created_at) order by x.created_at)
                           from public.deal_documents x where x.deal_id = d.id and (v_side = 'team' or x.party in (v_side, 'both'))), '[]'::jsonb),
    'checks', coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'item', q.item, 'result', q.result, 'note', q.note, 'checkedAt', q.checked_at,
                                                            'checkedBy', (select full_name from public.profiles where id = q.checked_by)) order by q.sort)
                        from public.deal_quality_checks q where q.deal_id = d.id), '[]'::jsonb),
    'engineerVisits', coalesce((select jsonb_agg(public.engineer_json(e, v_side = 'team') order by e.created_at)
                                from public.engineer_requests e where e.deal_id = d.id and (v_side = 'team' or e.requester_id = me.id)), '[]'::jsonb));
end $$;

create or replace function public.my_deals() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  return coalesce((select jsonb_agg(x order by x ->> 'updatedAt' desc) from (
    select public.deal_json(d, 'buyer') x from (select * from public.deals where buyer_id = me.id and status <> 'draft' order by created_at desc limit 200) d
    union all
    select public.deal_json(d, 'provider') from (select * from public.deals where provider_id = me.id and status not in ('draft') order by created_at desc limit 200) d) s), '[]'::jsonb);
end $$;

create or replace function public.admin_deals(p_status text default 'open') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.deal_json(d, 'team') order by d.updated_at desc) from (
    select * from public.deals
    where p_status = 'all' or status = p_status or (p_status = 'open' and status not in ('completed', 'cancelled'))
    order by updated_at desc limit 300) d), '[]'::jsonb);
end $$;

-- ───────────────────────────── Jaipur Technology engineers (Rules R14.6) ─────────────────────────────

-- p keys: purpose, details, city, siteAddress, preferredOn, dealId
create or replace function public.request_engineer(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.engineer_requests; v_deal uuid := nullif(p ->> 'dealId', '')::uuid;
begin
  me := public.require_role(array['customer', 'provider']);
  if coalesce(p ->> 'purpose', '') not in ('inspection', 'installation', 'repair', 'maintenance', 'consultation', 'quality_check', 'training', 'other') then
    raise exception 'Pick what the engineer is needed for.' using errcode = '22023';
  end if;
  if char_length(public.b2b_text(p, 'details', 2000)) < 10 then raise exception 'Describe the work in a sentence or two.' using errcode = '22023'; end if;
  if char_length(public.b2b_text(p, 'city', 80)) < 2 then raise exception 'Enter the city.' using errcode = '22023'; end if;
  if v_deal is not null and not exists (select 1 from public.deals where id = v_deal and (buyer_id = me.id or provider_id = me.id)) then
    raise exception 'Deal not found.' using errcode = 'P0002';
  end if;
  if (select count(*) from public.engineer_requests where requester_id = me.id and status in ('requested', 'scheduled')) >= 10 then
    raise exception 'You have 10 engineer visits waiting. Close one first.' using errcode = '22023';
  end if;
  insert into public.engineer_requests (ref, requester_id, deal_id, purpose, details, city, site_address, preferred_on, history)
  values (public.next_ref('ENG'), me.id, v_deal, p ->> 'purpose', public.b2b_text(p, 'details', 2000), public.b2b_text(p, 'city', 80),
          public.b2b_text(p, 'siteAddress', 400), case when nullif(p ->> 'preferredOn', '')::date >= current_date then (p ->> 'preferredOn')::date end,
          jsonb_build_array(public.history_entry(me.full_name, public.side_of(me.role), 'requested', 'Engineer requested')))
  returning * into e;
  perform public.notify_team('Engineer requested ' || e.ref || ' (' || e.purpose || ', ' || e.city || ')',
    public.business_name(me.id) || E' needs an engineer.\n\n' || e.details, e.ref, '/admin?tab=engineers');
  return public.engineer_json(e, false);
end $$;

create or replace function public.my_engineer_requests() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  return coalesce((select jsonb_agg(public.engineer_json(e, false) order by e.created_at desc)
                   from (select * from public.engineer_requests where requester_id = me.id order by created_at desc limit 100) e), '[]'::jsonb);
end $$;

create or replace function public.cancel_engineer_request(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.engineer_requests;
begin
  me := public.require_role(array['customer', 'provider']);
  update public.engineer_requests set status = 'cancelled', updated_at = now(),
    history = history || public.history_entry(me.full_name, public.side_of(me.role), 'cancelled', 'Cancelled by the business')
  where id = p_id and requester_id = me.id and status in ('requested', 'scheduled') returning * into e;
  if e.id is null then raise exception 'This visit can no longer be cancelled.' using errcode = '22023'; end if;
  perform public.notify_team(e.ref || ' cancelled', e.details, e.ref, '/admin?tab=engineers');
  return public.engineer_json(e, false);
end $$;

create or replace function public.admin_engineer_requests(p_status text default 'open') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.engineer_json(e, true) order by e.status = 'requested' desc, e.visit_at nulls first, e.created_at desc)
                   from (select * from public.engineer_requests where p_status = 'all' or status = p_status
                           or (p_status = 'open' and status in ('requested', 'scheduled', 'visited'))
                         order by created_at desc limit 300) e), '[]'::jsonb);
end $$;

-- p keys: status, engineerId, visitAt, report, feeText, note
create or replace function public.team_update_engineer_request(p_id uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; e public.engineer_requests; v_status text := coalesce(nullif(p ->> 'status', ''), null); v_old text;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into e from public.engineer_requests where id = p_id for update;
  if e.id is null then raise exception 'Request not found.' using errcode = 'P0002'; end if;
  v_old := e.status;
  if v_status is not null and v_status <> e.status and not (
       (e.status = 'requested' and v_status in ('scheduled', 'cancelled'))
    or (e.status = 'scheduled' and v_status in ('scheduled', 'visited', 'cancelled'))
    or (e.status = 'visited' and v_status = 'closed')) then
    raise exception 'A visit that is % cannot move to %.', e.status, v_status using errcode = '22023';
  end if;
  if v_status = 'scheduled' and (nullif(p ->> 'engineerId', '') is null or nullif(p ->> 'visitAt', '') is null) then
    raise exception 'Pick the engineer and the visit time.' using errcode = '22023';
  end if;
  if nullif(p ->> 'engineerId', '') is not null and not exists (select 1 from public.profiles where id = (p ->> 'engineerId')::uuid and role in ('staff', 'superadmin') and active) then
    raise exception 'Engineers are part of the Jaipur Technology team.' using errcode = '22023';
  end if;
  if v_status = 'visited' and char_length(coalesce(nullif(public.b2b_text(p, 'report', 4000), ''), e.report)) < 10 then
    raise exception 'Write the visit report.' using errcode = '22023';
  end if;
  update public.engineer_requests set
    status = coalesce(v_status, status),
    engineer_id = coalesce(nullif(p ->> 'engineerId', '')::uuid, engineer_id),
    visit_at = coalesce(nullif(p ->> 'visitAt', '')::timestamptz, visit_at),
    report = case when p ? 'report' then public.b2b_text(p, 'report', 4000) else report end,
    fee_text = case when p ? 'feeText' then public.b2b_text(p, 'feeText', 80) else fee_text end,
    history = case when v_status is not null then history || public.history_entry(me.full_name, 'team', v_status, public.b2b_text(p, 'note', 500)) else history end,
    updated_at = now()
  where id = e.id returning * into e;
  if v_status is not null then
    perform public.enqueue_email(e.requester_id, null, 'update',
      case v_status when 'scheduled' then 'Engineer visit booked: ' || public.ist(e.visit_at) else e.ref || ' is now ' || v_status end,
      case v_status when 'scheduled' then (select full_name from public.profiles where id = e.engineer_id) || ' from Jaipur Technology will visit on ' || public.ist(e.visit_at) || '.'
                    when 'visited' then E'The engineer''s report:\n\n' || e.report
                    else 'Your engineer request ' || e.ref || ' is now ' || v_status || '.' end, e.ref, '/engineers');
  end if;
  return public.engineer_json(e, true);
end $$;

-- ───────────────────────────── Partner catalog and resale (Rules R15) ─────────────────────────────

create or replace function public.partner_catalog_list() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider', 'staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.catalog_json(c, me.role <> 'provider') order by c.kind, c.title)
                   from public.partner_catalog c where c.active or me.role <> 'provider'), '[]'::jsonb);
end $$;

-- p keys: id, title, kind, category, summary, details, partnerPriceRupees | partnerPriceText, priceUnit, suggestedPriceRupees, minQty, active
create or replace function public.team_save_catalog_item(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.partner_catalog; v_price bigint := public.b2b_rupees(p, 'partnerPriceRupees', 'partnerPriceText');
begin
  me := public.require_role(array['staff', 'superadmin']);
  if char_length(public.b2b_text(p, 'title', 160)) < 3 then raise exception 'Give it a name.' using errcode = '22023'; end if;
  if coalesce(p ->> 'kind', '') not in ('software', 'service', 'hardware', 'subscription') then raise exception 'Pick a kind.' using errcode = '22023'; end if;
  if coalesce(p ->> 'priceUnit', 'one_time') not in ('one_time', 'per_month', 'per_year', 'per_unit', 'per_user_month') then raise exception 'Pick how it is priced.' using errcode = '22023'; end if;
  if v_price is null or v_price <= 0 then raise exception 'Enter the partner price.' using errcode = '22023'; end if;
  if nullif(p ->> 'id', '') is null then
    insert into public.partner_catalog (ref, title, kind, category, summary, details, partner_price_rupees, price_unit, suggested_price_rupees, min_qty, active, created_by)
    values (public.next_ref('JTP'), public.b2b_text(p, 'title', 160), p ->> 'kind', public.b2b_text(p, 'category', 80), public.b2b_text(p, 'summary', 400),
            public.b2b_text(p, 'details', 4000), v_price, coalesce(p ->> 'priceUnit', 'one_time'), nullif(public.b2b_rupees(p, 'suggestedPriceRupees', 'suggestedPriceText'), 0),
            greatest(1, coalesce(nullif(p ->> 'minQty', '')::int, 1)), coalesce((p ->> 'active')::boolean, true), me.id)
    returning * into c;
  else
    update public.partner_catalog set title = public.b2b_text(p, 'title', 160), kind = p ->> 'kind', category = public.b2b_text(p, 'category', 80),
      summary = public.b2b_text(p, 'summary', 400), details = public.b2b_text(p, 'details', 4000), partner_price_rupees = v_price,
      price_unit = coalesce(p ->> 'priceUnit', price_unit), suggested_price_rupees = nullif(public.b2b_rupees(p, 'suggestedPriceRupees', 'suggestedPriceText'), 0),
      min_qty = greatest(1, coalesce(nullif(p ->> 'minQty', '')::int, min_qty)), active = coalesce((p ->> 'active')::boolean, active), updated_at = now()
    where id = (p ->> 'id')::uuid returning * into c;
    if c.id is null then raise exception 'Item not found.' using errcode = 'P0002'; end if;
  end if;
  return public.catalog_json(c, true);
end $$;

-- A Type 1 business orders in-house items to resell. Who they resell to is never asked (Rules R15.2)
create or replace function public.place_resale_order(p_item uuid, p_qty int, p_months int default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.partner_catalog; r public.resale_orders;
begin
  me := public.require_role(array['provider']);
  select * into c from public.partner_catalog where id = p_item and active;
  if c.id is null then raise exception 'This item is not available.' using errcode = 'P0002'; end if;
  if coalesce(p_qty, 0) < c.min_qty or p_qty > 100000 then raise exception 'Order at least % of this item.', c.min_qty using errcode = '22023'; end if;
  if c.price_unit in ('per_month', 'per_user_month') and (p_months is null or p_months not between 1 and 60) then
    raise exception 'Pick how many months (1 to 60).' using errcode = '22023';
  end if;
  if (select count(*) from public.resale_orders where reseller_id = me.id and status in ('placed', 'confirmed')) >= 50 then
    raise exception 'You have 50 orders waiting. Jaipur Technology will confirm them soon.' using errcode = '22023';
  end if;
  insert into public.resale_orders (ref, reseller_id, catalog_id, item_title, price_unit, unit_price_rupees, quantity, months, history)
  values (public.next_ref('RSL'), me.id, c.id, c.title, c.price_unit, c.partner_price_rupees, p_qty,
          case when c.price_unit in ('per_month', 'per_user_month') then p_months end,
          jsonb_build_array(public.history_entry(me.full_name, 'provider', 'placed', 'Ordered from Jaipur Technology at the partner price')))
  returning * into r;
  perform public.notify_team('Resale order ' || r.ref || ': ' || r.quantity || ' × ' || r.item_title,
    public.business_name(me.id) || ' ordered ₹' || to_char(r.amount_rupees, 'FM99,99,99,99,999') || ' at the partner price.', r.ref, '/admin?tab=catalog');
  return public.resale_json(r, false);
end $$;

create or replace function public.my_resale_orders() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['provider']);
  return coalesce((select jsonb_agg(public.resale_json(r, false) order by r.created_at desc)
                   from (select * from public.resale_orders where reseller_id = me.id order by created_at desc limit 200) r), '[]'::jsonb);
end $$;

create or replace function public.cancel_resale_order(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; r public.resale_orders;
begin
  me := public.require_role(array['provider']);
  update public.resale_orders set status = 'cancelled', updated_at = now(),
    history = history || public.history_entry(me.full_name, 'provider', 'cancelled', 'Cancelled before Jaipur Technology confirmed it')
  where id = p_id and reseller_id = me.id and status = 'placed' returning * into r;
  if r.id is null then raise exception 'Only an order Jaipur Technology hasn''t confirmed can be cancelled.' using errcode = '22023'; end if;
  return public.resale_json(r, false);
end $$;

create or replace function public.admin_resale_orders(p_status text default 'open') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return coalesce((select jsonb_agg(public.resale_json(r, true) order by r.status = 'placed' desc, r.created_at desc)
                   from (select * from public.resale_orders where p_status = 'all' or status = p_status
                           or (p_status = 'open' and status in ('placed', 'confirmed'))
                         order by created_at desc limit 300) r), '[]'::jsonb);
end $$;

-- p keys: status (confirmed | fulfilled | cancelled), fulfilmentNote, paid, note
create or replace function public.team_update_resale_order(p_id uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; r public.resale_orders; v_status text := nullif(p ->> 'status', ''); v_old text;
begin
  me := public.require_role(array['staff', 'superadmin']);
  select * into r from public.resale_orders where id = p_id for update;
  if r.id is null then raise exception 'Order not found.' using errcode = 'P0002'; end if;
  v_old := r.status;
  if v_status is not null and v_status <> r.status and not (
       (r.status = 'placed' and v_status in ('confirmed', 'cancelled'))
    or (r.status = 'confirmed' and v_status in ('fulfilled', 'cancelled'))) then
    raise exception 'An order that is % cannot move to %.', r.status, v_status using errcode = '22023';
  end if;
  update public.resale_orders set status = coalesce(v_status, status),
    fulfilment_note = case when p ? 'fulfilmentNote' then public.b2b_text(p, 'fulfilmentNote', 2000) else fulfilment_note end,
    paid_at = case when (p ->> 'paid')::boolean then coalesce(paid_at, now()) when p ? 'paid' then null else paid_at end,
    history = case when v_status is not null and v_status <> v_old then history || public.history_entry(me.full_name, 'team', v_status, public.b2b_text(p, 'note', 500)) else history end,
    updated_at = now()
  where id = r.id returning * into r;
  if v_status is not null and v_status <> v_old then
    perform public.enqueue_email(r.reseller_id, null, 'update', r.ref || ' is ' || v_status,
      'Your order for ' || r.quantity || ' × ' || r.item_title || ' is ' || v_status || '.'
      || case when r.fulfilment_note <> '' and v_status = 'fulfilled' then E'\n\n' || r.fulfilment_note else '' end, r.ref, '/resell');
  end if;
  return public.resale_json(r, true);
end $$;

-- ───────────────────────────── Free business tools (Rules R16) ─────────────────────────────
-- Only the business itself can read or change these rows. Jaipur Technology never reads them.

-- Inventory, HRM and to-do notes: every business (Type 1 and Type 2). CRM: Type 1 only (Rules R16.1)
create or replace function public.tools_me() returns public.profiles
language plpgsql stable security definer set search_path = public as $$
begin
  return public.require_role(array['customer', 'provider']);
end $$;

create or replace function public.tools_me_crm() returns public.profiles
language plpgsql stable security definer set search_path = public as $$
begin
  return public.require_role(array['provider']);
end $$;

create or replace function public.tools_info() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  return jsonb_build_object(
    'feeRupees', (select tools_fee_rupees from public.platform_settings where id),
    'inventory', jsonb_build_object('items', (select count(*) from public.inv_items where owner_id = me.id and not archived),
                                    'low', (select count(*) from public.inv_items where owner_id = me.id and not archived and reorder_level > 0 and qty <= reorder_level),
                                    'stockValue', (select coalesce(round(sum(qty * coalesce(cost_rupees, 0))), 0) from public.inv_items where owner_id = me.id and not archived)),
    'crm', jsonb_build_object('contacts', (select count(*) from public.crm_contacts where owner_id = me.id),
                              'openPipeline', (select coalesce(sum(value_rupees), 0) from public.crm_deals where owner_id = me.id and stage not in ('won', 'lost')),
                              'tasksDue', (select count(*) from public.crm_activities where owner_id = me.id and kind = 'task' and not done and due_on <= current_date)),
    'hrm', jsonb_build_object('employees', (select count(*) from public.hr_employees where owner_id = me.id and status = 'active'),
                              'presentToday', (select count(*) from public.hr_attendance where owner_id = me.id and day = current_date and status in ('present', 'wfh', 'half_day')),
                              'leavesPending', (select count(*) from public.hr_leaves where owner_id = me.id and status = 'pending')));
end $$;

-- Inventory
create or replace function public.inv_list(p_q text default '', p_archived boolean default false) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_q text := '%' || lower(trim(coalesce(p_q, ''))) || '%';
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'sku', i.sku, 'name', i.name, 'category', i.category, 'unit', i.unit, 'qty', i.qty,
                                                       'reorderLevel', i.reorder_level, 'costRupees', i.cost_rupees, 'priceRupees', i.price_rupees,
                                                       'location', i.location, 'archived', i.archived, 'low', i.reorder_level > 0 and i.qty <= i.reorder_level,
                                                       'updatedAt', i.updated_at) order by i.name)
                   from (select * from public.inv_items where owner_id = me.id and archived = p_archived
                           and (lower(name) like v_q or lower(sku) like v_q or lower(category) like v_q) order by name limit 2000) i), '[]'::jsonb);
end $$;

-- p keys: id, sku, name, category, unit, qty (new items only), reorderLevel, costRupees, priceRupees, location
create or replace function public.inv_save_item(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); i public.inv_items; v_qty numeric := coalesce(nullif(p ->> 'qty', '')::numeric, 0);
begin
  if char_length(public.b2b_text(p, 'name', 160)) < 1 then raise exception 'Enter the item name.' using errcode = '22023'; end if;
  if nullif(p ->> 'id', '') is null then
    if (select count(*) from public.inv_items where owner_id = me.id) >= 5000 then raise exception 'Up to 5,000 items.' using errcode = '22023'; end if;
    insert into public.inv_items (owner_id, sku, name, category, unit, qty, reorder_level, cost_rupees, price_rupees, location)
    values (me.id, public.b2b_text(p, 'sku', 60), public.b2b_text(p, 'name', 160), public.b2b_text(p, 'category', 80),
            coalesce(nullif(public.b2b_text(p, 'unit', 20), ''), 'pcs'), v_qty, coalesce(nullif(p ->> 'reorderLevel', '')::numeric, 0),
            nullif(p ->> 'costRupees', '')::numeric, nullif(p ->> 'priceRupees', '')::numeric, public.b2b_text(p, 'location', 80))
    returning * into i;
    if v_qty <> 0 then
      insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note) values (me.id, i.id, 'in', v_qty, v_qty, 'Opening stock');
    end if;
  else
    update public.inv_items set sku = public.b2b_text(p, 'sku', 60), name = public.b2b_text(p, 'name', 160), category = public.b2b_text(p, 'category', 80),
      unit = coalesce(nullif(public.b2b_text(p, 'unit', 20), ''), unit), reorder_level = coalesce(nullif(p ->> 'reorderLevel', '')::numeric, reorder_level),
      cost_rupees = nullif(p ->> 'costRupees', '')::numeric, price_rupees = nullif(p ->> 'priceRupees', '')::numeric,
      location = public.b2b_text(p, 'location', 80), archived = coalesce((p ->> 'archived')::boolean, archived), updated_at = now()
    where id = (p ->> 'id')::uuid and owner_id = me.id returning * into i;
    if i.id is null then raise exception 'Item not found.' using errcode = 'P0002'; end if;
  end if;
  return jsonb_build_object('id', i.id);
exception when unique_violation then
  raise exception 'Another item already uses that SKU.' using errcode = '23505';
end $$;

-- p_kind: in | out | adjust (adjust sets the count to p_qty)
create or replace function public.inv_move(p_item uuid, p_kind text, p_qty numeric, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); i public.inv_items; v_new numeric;
begin
  select * into i from public.inv_items where id = p_item and owner_id = me.id for update;
  if i.id is null then raise exception 'Item not found.' using errcode = 'P0002'; end if;
  if p_kind not in ('in', 'out', 'adjust') or p_qty is null or (p_kind <> 'adjust' and p_qty <= 0) or p_qty < 0 then
    raise exception 'Enter a quantity above zero.' using errcode = '22023';
  end if;
  v_new := case p_kind when 'in' then i.qty + p_qty when 'out' then i.qty - p_qty else p_qty end;
  if v_new < 0 then raise exception 'Only % % in stock.', i.qty, i.unit using errcode = '22023'; end if;
  update public.inv_items set qty = v_new, updated_at = now() where id = i.id;
  insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note)
  values (me.id, i.id, p_kind, case p_kind when 'adjust' then v_new - i.qty else p_qty end, v_new, left(coalesce(p_note, ''), 300));
  return jsonb_build_object('id', i.id, 'qty', v_new);
end $$;

create or replace function public.inv_moves_list(p_item uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'itemId', m.item_id, 'item', i.name, 'unit', i.unit, 'kind', m.kind, 'qty', m.qty,
                                                       'balanceAfter', m.balance_after, 'note', m.note, 'at', m.created_at) order by m.id desc)
                   from (select * from public.inv_moves where owner_id = me.id and (p_item is null or item_id = p_item) order by id desc limit 200) m
                   join public.inv_items i on i.id = m.item_id), '[]'::jsonb);
end $$;

-- CRM. These are the business's own clients (Type 4): Jaipur Technology never sees them.
create or replace function public.crm_list(p_q text default '') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me_crm(); v_q text := '%' || lower(trim(coalesce(p_q, ''))) || '%';
begin
  return jsonb_build_object(
    'contacts', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'company', c.company, 'email', c.email, 'phone', c.phone,
                                                              'city', c.city, 'stage', c.stage, 'source', c.source, 'notes', c.notes, 'updatedAt', c.updated_at,
                                                              'openTasks', (select count(*) from public.crm_activities a where a.contact_id = c.id and a.kind = 'task' and not a.done))
                                           order by c.updated_at desc)
                          from (select * from public.crm_contacts where owner_id = me.id
                                  and (lower(name) like v_q or lower(company) like v_q or lower(city) like v_q) order by updated_at desc limit 2000) c), '[]'::jsonb),
    'deals', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'contactId', d.contact_id, 'contact', c.name, 'company', c.company, 'title', d.title,
                                                           'valueRupees', d.value_rupees, 'stage', d.stage, 'expectedClose', d.expected_close, 'notes', d.notes,
                                                           'resaleOrderId', d.resale_order_id, 'resaleRef', (select ref from public.resale_orders r where r.id = d.resale_order_id),
                                                           'updatedAt', d.updated_at) order by d.updated_at desc)
                       from (select * from public.crm_deals where owner_id = me.id order by updated_at desc limit 2000) d join public.crm_contacts c on c.id = d.contact_id), '[]'::jsonb),
    'tasks', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'contactId', a.contact_id, 'contact', c.name, 'body', a.body, 'dueOn', a.due_on) order by a.due_on nulls last)
                       from (select * from public.crm_activities where owner_id = me.id and kind = 'task' and not done order by due_on nulls last limit 200) a
                       join public.crm_contacts c on c.id = a.contact_id), '[]'::jsonb));
end $$;

-- p keys: id, name, company, email, phone, city, stage, source, notes
create or replace function public.crm_save_contact(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me_crm(); c public.crm_contacts; v_stage text := coalesce(nullif(p ->> 'stage', ''), 'lead');
begin
  if char_length(public.b2b_text(p, 'name', 120)) < 1 then raise exception 'Enter a name.' using errcode = '22023'; end if;
  if v_stage not in ('lead', 'prospect', 'client', 'inactive') then raise exception 'Unknown stage.' using errcode = '22023'; end if;
  if nullif(p ->> 'id', '') is null then
    if (select count(*) from public.crm_contacts where owner_id = me.id) >= 20000 then raise exception 'Up to 20,000 contacts.' using errcode = '22023'; end if;
    insert into public.crm_contacts (owner_id, name, company, email, phone, city, stage, source, notes)
    values (me.id, public.b2b_text(p, 'name', 120), public.b2b_text(p, 'company', 160), public.b2b_text(p, 'email', 200), public.b2b_text(p, 'phone', 40),
            public.b2b_text(p, 'city', 80), v_stage, public.b2b_text(p, 'source', 80), public.b2b_text(p, 'notes', 2000)) returning * into c;
  else
    update public.crm_contacts set name = public.b2b_text(p, 'name', 120), company = public.b2b_text(p, 'company', 160), email = public.b2b_text(p, 'email', 200),
      phone = public.b2b_text(p, 'phone', 40), city = public.b2b_text(p, 'city', 80), stage = v_stage, source = public.b2b_text(p, 'source', 80),
      notes = public.b2b_text(p, 'notes', 2000), updated_at = now()
    where id = (p ->> 'id')::uuid and owner_id = me.id returning * into c;
    if c.id is null then raise exception 'Contact not found.' using errcode = 'P0002'; end if;
  end if;
  return jsonb_build_object('id', c.id);
end $$;

create or replace function public.crm_delete_contact(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me_crm();
begin
  delete from public.crm_contacts where id = p_id and owner_id = me.id;
  return jsonb_build_object('deleted', found);
end $$;

-- p keys: id, contactId, title, valueRupees, stage, expectedClose, resaleOrderId, notes
create or replace function public.crm_save_deal(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me_crm(); d public.crm_deals; v_stage text := coalesce(nullif(p ->> 'stage', ''), 'new');
  v_resale uuid := nullif(p ->> 'resaleOrderId', '')::uuid;
begin
  if not exists (select 1 from public.crm_contacts where id = nullif(p ->> 'contactId', '')::uuid and owner_id = me.id) then
    raise exception 'Pick the contact.' using errcode = '22023';
  end if;
  if v_stage not in ('new', 'proposal', 'negotiation', 'won', 'lost') then raise exception 'Unknown stage.' using errcode = '22023'; end if;
  if char_length(public.b2b_text(p, 'title', 160)) < 1 then raise exception 'Give the deal a title.' using errcode = '22023'; end if;
  if v_resale is not null and not exists (select 1 from public.resale_orders where id = v_resale and reseller_id = me.id) then
    raise exception 'That order is not yours.' using errcode = '22023';
  end if;
  if nullif(p ->> 'id', '') is null then
    if (select count(*) from public.crm_deals where owner_id = me.id) >= 20000 then raise exception 'Up to 20,000 deals.' using errcode = '22023'; end if;
    insert into public.crm_deals (owner_id, contact_id, title, value_rupees, stage, expected_close, resale_order_id, notes)
    values (me.id, (p ->> 'contactId')::uuid, public.b2b_text(p, 'title', 160), public.b2b_rupees(p, 'valueRupees', 'valueText'), v_stage,
            nullif(p ->> 'expectedClose', '')::date, v_resale, public.b2b_text(p, 'notes', 2000)) returning * into d;
  else
    update public.crm_deals set contact_id = (p ->> 'contactId')::uuid, title = public.b2b_text(p, 'title', 160),
      value_rupees = public.b2b_rupees(p, 'valueRupees', 'valueText'), stage = v_stage, expected_close = nullif(p ->> 'expectedClose', '')::date,
      resale_order_id = v_resale, notes = public.b2b_text(p, 'notes', 2000), updated_at = now()
    where id = (p ->> 'id')::uuid and owner_id = me.id returning * into d;
    if d.id is null then raise exception 'Deal not found.' using errcode = 'P0002'; end if;
  end if;
  if v_stage = 'won' then update public.crm_contacts set stage = 'client', updated_at = now() where id = d.contact_id and stage in ('lead', 'prospect'); end if;
  return jsonb_build_object('id', d.id);
end $$;

create or replace function public.crm_delete_deal(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me_crm();
begin
  delete from public.crm_deals where id = p_id and owner_id = me.id;
  return jsonb_build_object('deleted', found);
end $$;

-- p keys: contactId, kind, body, dueOn
create or replace function public.crm_add_activity(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me_crm(); v bigint;
begin
  if not exists (select 1 from public.crm_contacts where id = nullif(p ->> 'contactId', '')::uuid and owner_id = me.id) then
    raise exception 'Pick the contact.' using errcode = '22023';
  end if;
  if coalesce(p ->> 'kind', '') not in ('call', 'email', 'meeting', 'note', 'task') then raise exception 'Pick what it was.' using errcode = '22023'; end if;
  if char_length(public.b2b_text(p, 'body', 1000)) < 1 then raise exception 'Write a line about it.' using errcode = '22023'; end if;
  if (select count(*) from public.crm_activities where contact_id = (p ->> 'contactId')::uuid) >= 2000 then raise exception 'Up to 2,000 notes per contact.' using errcode = '22023'; end if;
  insert into public.crm_activities (owner_id, contact_id, kind, body, due_on, done)
  values (me.id, (p ->> 'contactId')::uuid, p ->> 'kind', public.b2b_text(p, 'body', 1000), nullif(p ->> 'dueOn', '')::date, p ->> 'kind' <> 'task')
  returning id into v;
  update public.crm_contacts set updated_at = now() where id = (p ->> 'contactId')::uuid;
  return jsonb_build_object('id', v);
end $$;

create or replace function public.crm_activities_for(p_contact uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me_crm();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'body', a.body, 'dueOn', a.due_on, 'done', a.done, 'at', a.created_at) order by a.id desc)
                   from (select * from public.crm_activities where owner_id = me.id and contact_id = p_contact order by id desc limit 200) a), '[]'::jsonb);
end $$;

create or replace function public.crm_task_done(p_id bigint, p_done boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me_crm();
begin
  update public.crm_activities set done = p_done where id = p_id and owner_id = me.id;
  return jsonb_build_object('ok', found);
end $$;

-- HRM
create or replace function public.hr_list() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  return jsonb_build_object(
    'employees', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name, 'email', e.email, 'phone', e.phone, 'designation', e.designation,
                                                               'department', e.department, 'joinedOn', e.joined_on, 'monthlySalaryRupees', e.monthly_salary_rupees,
                                                               'leaveQuota', e.leave_quota, 'status', e.status,
                                                               'leaveTaken', (select coalesce(sum(l.to_on - l.from_on + 1), 0) from public.hr_leaves l
                                                                              where l.employee_id = e.id and l.status = 'approved' and l.kind <> 'unpaid'
                                                                                and extract(year from l.from_on) = extract(year from current_date)))
                                            order by e.status, e.name)
                           from (select * from public.hr_employees where owner_id = me.id order by name limit 1000) e), '[]'::jsonb),
    'leaves', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'employeeId', l.employee_id, 'employee', e.name, 'fromOn', l.from_on, 'toOn', l.to_on,
                                                            'days', l.to_on - l.from_on + 1, 'kind', l.kind, 'reason', l.reason, 'status', l.status) order by l.from_on desc)
                        from (select * from public.hr_leaves where owner_id = me.id order by from_on desc limit 300) l join public.hr_employees e on e.id = l.employee_id), '[]'::jsonb),
    'payroll', (select jsonb_build_object('monthlyRupees', coalesce(sum(monthly_salary_rupees), 0), 'people', count(*))
                from public.hr_employees where owner_id = me.id and status = 'active'));
end $$;

-- p keys: id, name, email, phone, designation, department, joinedOn, monthlySalaryRupees, leaveQuota, status
create or replace function public.hr_save_employee(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); e public.hr_employees; v_status text := coalesce(nullif(p ->> 'status', ''), 'active');
begin
  if char_length(public.b2b_text(p, 'name', 120)) < 1 then raise exception 'Enter the name.' using errcode = '22023'; end if;
  if v_status not in ('active', 'left') then raise exception 'Unknown status.' using errcode = '22023'; end if;
  if nullif(p ->> 'id', '') is null then
    if (select count(*) from public.hr_employees where owner_id = me.id) >= 1000 then raise exception 'Up to 1,000 people.' using errcode = '22023'; end if;
    insert into public.hr_employees (owner_id, name, email, phone, designation, department, joined_on, monthly_salary_rupees, leave_quota, status)
    values (me.id, public.b2b_text(p, 'name', 120), public.b2b_text(p, 'email', 200), public.b2b_text(p, 'phone', 40), public.b2b_text(p, 'designation', 80),
            public.b2b_text(p, 'department', 80), nullif(p ->> 'joinedOn', '')::date, nullif(p ->> 'monthlySalaryRupees', '')::numeric,
            coalesce(nullif(p ->> 'leaveQuota', '')::int, 18), v_status) returning * into e;
  else
    update public.hr_employees set name = public.b2b_text(p, 'name', 120), email = public.b2b_text(p, 'email', 200), phone = public.b2b_text(p, 'phone', 40),
      designation = public.b2b_text(p, 'designation', 80), department = public.b2b_text(p, 'department', 80), joined_on = nullif(p ->> 'joinedOn', '')::date,
      monthly_salary_rupees = nullif(p ->> 'monthlySalaryRupees', '')::numeric, leave_quota = coalesce(nullif(p ->> 'leaveQuota', '')::int, leave_quota),
      status = v_status, updated_at = now()
    where id = (p ->> 'id')::uuid and owner_id = me.id returning * into e;
    if e.id is null then raise exception 'Person not found.' using errcode = 'P0002'; end if;
  end if;
  return jsonb_build_object('id', e.id);
end $$;

-- Attendance for one month: { employeeId: { 'YYYY-MM-DD': status } }
create or replace function public.hr_attendance_month(p_month text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_from date := to_date(p_month, 'YYYY-MM');
begin
  return coalesce((select jsonb_object_agg(employee_id, days) from (
    select employee_id, jsonb_object_agg(to_char(day, 'YYYY-MM-DD'), status) days from public.hr_attendance
    where owner_id = me.id and day >= v_from and day < (v_from + interval '1 month')::date group by employee_id) s), '{}'::jsonb);
end $$;

-- p_marks: { employeeId: status | null } for one day
create or replace function public.hr_mark_attendance(p_day date, p_marks jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); k text; v text; n int := 0;
begin
  if p_day > current_date + 31 or p_day < current_date - 400 then raise exception 'Pick a day within the last year.' using errcode = '22023'; end if;
  for k, v in select * from jsonb_each_text(coalesce(p_marks, '{}')) loop
    if not exists (select 1 from public.hr_employees where id = k::uuid and owner_id = me.id) then continue; end if;
    if v is null or v = '' then
      delete from public.hr_attendance where employee_id = k::uuid and day = p_day;
    elsif v in ('present', 'absent', 'half_day', 'leave', 'wfh', 'holiday') then
      insert into public.hr_attendance (employee_id, owner_id, day, status) values (k::uuid, me.id, p_day, v)
      on conflict (employee_id, day) do update set status = excluded.status;
      n := n + 1;
    end if;
  end loop;
  return jsonb_build_object('marked', n);
end $$;

-- p keys: employeeId, fromOn, toOn, kind, reason, status
create or replace function public.hr_save_leave(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); l public.hr_leaves;
begin
  if not exists (select 1 from public.hr_employees where id = nullif(p ->> 'employeeId', '')::uuid and owner_id = me.id) then
    raise exception 'Pick the person.' using errcode = '22023';
  end if;
  if coalesce(p ->> 'kind', '') not in ('casual', 'sick', 'earned', 'unpaid') then raise exception 'Pick the kind of leave.' using errcode = '22023'; end if;
  if nullif(p ->> 'fromOn', '') is null or nullif(p ->> 'toOn', '')::date < (p ->> 'fromOn')::date then
    raise exception 'Pick the dates.' using errcode = '22023';
  end if;
  insert into public.hr_leaves (owner_id, employee_id, from_on, to_on, kind, reason, status)
  values (me.id, (p ->> 'employeeId')::uuid, (p ->> 'fromOn')::date, (p ->> 'toOn')::date, p ->> 'kind', public.b2b_text(p, 'reason', 500),
          case when p ->> 'status' in ('pending', 'approved', 'rejected') then p ->> 'status' else 'pending' end) returning * into l;
  return jsonb_build_object('id', l.id);
exception when check_violation then
  raise exception 'A leave is up to 91 days.' using errcode = '22023';
end $$;

create or replace function public.hr_decide_leave(p_id uuid, p_status text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); l public.hr_leaves;
begin
  if p_status not in ('approved', 'rejected', 'pending') then raise exception 'Approve or reject.' using errcode = '22023'; end if;
  update public.hr_leaves set status = p_status where id = p_id and owner_id = me.id returning * into l;
  if l.id is null then raise exception 'Leave not found.' using errcode = 'P0002'; end if;
  if p_status = 'approved' then
    insert into public.hr_attendance (employee_id, owner_id, day, status)
    select l.employee_id, me.id, d::date, 'leave' from generate_series(l.from_on, l.to_on, interval '1 day') d
    on conflict (employee_id, day) do update set status = 'leave';
  end if;
  return jsonb_build_object('id', l.id, 'status', l.status);
end $$;

-- ───────────────────────────── Operations Center ─────────────────────────────

create or replace function public.admin_attention() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'enquiriesNew', (select count(*) from public.enquiries where status = 'submitted'),
    'briefsReady', (select count(*) from public.enquiries e join public.enquiry_briefs b on b.enquiry_id = e.id
                    where e.status = 'gathering_details' and b.goal <> '' and b.scope <> '' and b.budget_text <> '' and b.timeline_text <> ''),
    'proposalsDeclined', (select count(*) from public.enquiries where status = 'proposal_declined'),
    'meetingRequests', (select count(*) from public.meetings where status = 'requested'),
    'meetingsToday', (select count(*) from public.meetings where status in ('scheduled', 'live')
                      and (starts_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date),
    'loansToRoute', (select count(*) from public.loan_requests where status = 'submitted'),
    'ordersToForward', (select count(*) from public.market_requests where status = 'placed' and forwarded_at is null),
    'providerApplications', (select count(*) from public.seller_access where status = 'pending'),
    'ticketsOpen', (select count(*) from public.support_tickets where status in ('open', 'in_progress')),
    'ticketsOverdue', (select count(*) from public.support_tickets where first_response_at is null and status not in ('resolved', 'closed') and now() > first_response_due),
    'servicesDown', (select count(*) from public.customer_services where status = 'active' and health in ('down', 'degraded')),
    'deliveriesFailed', (select count(*) from public.deliveries where status = 'failed'),
    'projectsInReview', (select count(*) from public.projects where status = 'review'),
    'emailsFailed', (select count(*) from public.email_outbox where status = 'failed'),
    'emailsQueued', (select count(*) from public.email_outbox where status = 'queued'),
    'chatsAwaiting', public.chat_unread_total(),
    'problemsNew', (select count(*) from public.business_problems where status = 'submitted'),
    'problemsDeclined', (select count(*) from public.business_problems where status = 'declined'),
    'quotesIn', (select count(*) from public.sourcing_requests r where r.status = 'open'
                 and exists (select 1 from public.sourcing_quotes q where q.rfq_id = r.id and q.status = 'submitted')),
    'dealsToStart', (select count(*) from public.deals where status = 'papers_sent' and buyer_signed_at is not null and provider_signed_at is not null),
    'dealsInQuality', (select count(*) from public.deals where status = 'quality_check'),
    'engineerRequests', (select count(*) from public.engineer_requests where status = 'requested'),
    'resaleOrdersNew', (select count(*) from public.resale_orders where status = 'placed'));
end $$;

create or replace function public.admin_find_work(p_q text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_q text := lower(trim(coalesce(p_q, ''))); v_like text;
begin
  perform public.require_role(array['staff', 'superadmin']);
  if char_length(v_q) < 3 then raise exception 'Type at least 3 letters or a reference like GRW-109.' using errcode = '22023'; end if;
  v_like := '%' || replace(replace(v_q, '%', ''), '_', '') || '%';
  return coalesce((select jsonb_agg(x) from (
    (select jsonb_build_object('kind', 'enquiry', 'id', e.id, 'ref', e.ref, 'title', e.item, 'who', e.company, 'status', e.status, 'at', e.created_at) x
     from public.enquiries e where lower(e.ref) = v_q or lower(e.company) like v_like order by e.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'loan', 'id', l.id, 'ref', l.ref, 'title', l.offer_title, 'who', l.company, 'status', l.status, 'at', l.created_at)
     from public.loan_requests l where lower(l.ref) = v_q or lower(l.company) like v_like order by l.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'order', 'id', m.id, 'ref', m.ref, 'title', m.listing_title, 'who', m.company, 'status', m.status, 'at', m.created_at)
     from public.market_requests m where lower(m.ref) = v_q or lower(m.company) like v_like order by m.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'project', 'id', p.id, 'ref', p.ref, 'title', p.title, 'who', c.company, 'status', p.status, 'at', p.created_at)
     from public.projects p join public.profiles c on c.id = p.customer_id where lower(p.ref) = v_q or lower(p.title) like v_like or lower(c.company) like v_like
     order by p.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'ticket', 'id', k.id, 'ref', k.ref, 'title', k.subject, 'who', c.company, 'status', k.status, 'at', k.created_at)
     from public.support_tickets k join public.profiles c on c.id = k.opener_id where lower(k.ref) = v_q or lower(k.subject) like v_like
     order by k.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'delivery', 'id', d.id, 'ref', d.ref, 'title', d.items, 'who', c.company, 'status', d.status, 'at', d.created_at)
     from public.deliveries d join public.profiles c on c.id = d.customer_id where lower(d.ref) = v_q or lower(d.tracking_no) = v_q
     order by d.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'service', 'id', s.id, 'ref', s.ref, 'title', s.name, 'who', c.company, 'status', s.health, 'at', s.created_at)
     from public.customer_services s join public.profiles c on c.id = s.customer_id where lower(s.ref) = v_q or lower(s.name) like v_like
     order by s.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'meeting', 'id', mt.id, 'ref', mt.ref, 'title', mt.title, 'who', '', 'status', mt.status, 'at', mt.created_at)
     from public.meetings mt where lower(mt.ref) = v_q or lower(mt.title) like v_like order by mt.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'problem', 'id', b.id, 'ref', b.ref, 'title', b.title, 'who', public.business_name(b.owner_id), 'status', b.status, 'at', b.created_at)
     from public.business_problems b where lower(b.ref) = v_q or lower(b.title) like v_like order by b.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'rfq', 'id', r.id, 'ref', r.ref, 'title', r.title, 'who', '', 'status', r.status, 'at', r.created_at)
     from public.sourcing_requests r where lower(r.ref) = v_q or lower(r.title) like v_like order by r.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'deal', 'id', d.id, 'ref', d.ref, 'title', d.title, 'who', public.business_name(d.buyer_id), 'status', d.status, 'at', d.created_at)
     from public.deals d where lower(d.ref) = v_q or lower(d.title) like v_like order by d.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'engineer', 'id', e.id, 'ref', e.ref, 'title', e.purpose || ' · ' || e.city, 'who', public.business_name(e.requester_id), 'status', e.status, 'at', e.created_at)
     from public.engineer_requests e where lower(e.ref) = v_q order by e.created_at desc limit 15)
    union all
    (select jsonb_build_object('kind', 'resale', 'id', o.id, 'ref', o.ref, 'title', o.item_title, 'who', public.business_name(o.reseller_id), 'status', o.status, 'at', o.created_at)
     from public.resale_orders o where lower(o.ref) = v_q order by o.created_at desc limit 15)
  ) s), '[]'::jsonb);
end $$;

create or replace function public.b2b_settings() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return (select jsonb_build_object('buyerCommissionPct', buyer_commission_pct, 'providerCommissionPct', provider_commission_pct,
                                    'toolsFeeRupees', tools_fee_rupees) from public.platform_settings where id);
end $$;

-- Superadmin: the default commission on each side and the tools maintenance fee
create or replace function public.admin_save_b2b_settings(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['superadmin']);
  if coalesce(nullif(p ->> 'buyerCommissionPct', '')::numeric, 0) not between 0 and 50
     or coalesce(nullif(p ->> 'providerCommissionPct', '')::numeric, 0) not between 0 and 50 then
    raise exception 'Commission is between 0 and 50 percent.' using errcode = '22023';
  end if;
  if coalesce(nullif(p ->> 'toolsFeeRupees', '')::int, 0) not between 0 and 100000 then
    raise exception 'The tools fee is up to ₹1,00,000 a month.' using errcode = '22023';
  end if;
  update public.platform_settings set
    buyer_commission_pct = coalesce(nullif(p ->> 'buyerCommissionPct', '')::numeric, buyer_commission_pct),
    provider_commission_pct = coalesce(nullif(p ->> 'providerCommissionPct', '')::numeric, provider_commission_pct),
    tools_fee_rupees = coalesce(nullif(p ->> 'toolsFeeRupees', '')::int, tools_fee_rupees),
    updated_by_name = me.full_name, updated_at = now()
  where id;
  return public.b2b_settings();
end $$;

-- ───────────────────────────── Landing page numbers (anyone) ─────────────────────────────
-- Only rounded totals: nothing about any business, price or partner (Rules R11.4)

create or replace function public.public_ecosystem_stats() returns jsonb
language sql stable security definer set search_path = public as $$
  with d as (select status, market_rupees, buyer_price_rupees from public.deals where status in ('in_progress', 'quality_check', 'delivered', 'completed'))
  select jsonb_build_object(
    'businesses', (select count(*) from public.profiles where active and role in ('customer', 'provider')),
    'partners', (select count(*) from public.profiles where active and role in ('provider', 'partner')),
    'dealsDone', (select count(*) from d where status in ('delivered', 'completed')),
    'qualityChecks', (select count(*) from public.deal_quality_checks where result = 'pass'),
    'avgSavingPct', (select round(avg(100.0 * (market_rupees - buyer_price_rupees) / market_rupees))
                     from d where market_rupees > buyer_price_rupees),
    'engineerVisits', (select count(*) from public.engineer_requests where status in ('visited', 'closed')),
    'problemsSolved', (select count(*) from public.business_problems where status = 'solved'))
$$;

-- ───────────────────────────── Grants ─────────────────────────────

do $$
declare f text;
begin
  foreach f in array array[
    'my_business()', 'save_my_business(jsonb)', 'save_growth(jsonb)', 'delete_growth(text)', 'business_view(text)', 'business_directory(text,text)',
    'claim_referral(text)', 'admin_businesses(text)', 'team_set_business(uuid,jsonb)',
    'submit_problem(jsonb)', 'my_problems()', 'withdraw_problem(uuid,text)', 'admin_problems(text)', 'team_update_problem(uuid,jsonb)',
    'team_create_rfq(jsonb)', 'team_suggest_suppliers(uuid)', 'team_invite_suppliers(uuid,uuid[])', 'admin_rfqs(text)', 'admin_rfq_detail(uuid)',
    'team_close_rfq(uuid,text)', 'my_quote_requests()', 'submit_quote(uuid,jsonb)', 'decline_quote_request(uuid,text)',
    'team_award_quote(uuid,jsonb)', 'team_create_deal(jsonb)', 'team_save_deal(uuid,jsonb)', 'team_offer_deal(uuid)', 'decide_deal(uuid,text,text)',
    'record_signed_copy(uuid,text)', 'team_deal_status(uuid,text,text)', 'confirm_deal(uuid,text)', 'team_set_checks(uuid,jsonb)',
    'team_check_result(uuid,text,text)', 'team_add_deal_document(uuid,jsonb)', 'team_deal_payment(uuid,text)', 'deal_detail(uuid)', 'my_deals()', 'admin_deals(text)',
    'request_engineer(jsonb)', 'my_engineer_requests()', 'cancel_engineer_request(uuid)', 'admin_engineer_requests(text)', 'team_update_engineer_request(uuid,jsonb)',
    'partner_catalog_list()', 'team_save_catalog_item(jsonb)', 'place_resale_order(uuid,integer,integer)', 'my_resale_orders()', 'cancel_resale_order(uuid)',
    'admin_resale_orders(text)', 'team_update_resale_order(uuid,jsonb)',
    'tools_info()', 'inv_list(text,boolean)', 'inv_save_item(jsonb)', 'inv_move(uuid,text,numeric,text)', 'inv_moves_list(uuid)',
    'crm_list(text)', 'crm_save_contact(jsonb)', 'crm_delete_contact(uuid)', 'crm_save_deal(jsonb)', 'crm_delete_deal(uuid)', 'crm_add_activity(jsonb)',
    'crm_activities_for(uuid)', 'crm_task_done(bigint,boolean)',
    'hr_list()', 'hr_save_employee(jsonb)', 'hr_attendance_month(text)', 'hr_mark_attendance(date,jsonb)', 'hr_save_leave(jsonb)', 'hr_decide_leave(uuid,text)',
    'admin_attention()', 'admin_find_work(text)', 'b2b_settings()', 'admin_save_b2b_settings(jsonb)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  execute 'grant execute on function public.public_ecosystem_stats() to anon, authenticated';
  -- Internal helpers: only other functions call these
  foreach f in array array[
    'ensure_business(uuid)', 'business_name(uuid)', 'problem_json(public.business_problems,boolean)', 'deal_json(public.deals,text)',
    'rfq_json(public.sourcing_requests,boolean)', 'engineer_json(public.engineer_requests,boolean)', 'resale_json(public.resale_orders,boolean)',
    'business_growth_json(uuid,boolean)', 'business_metrics(uuid)', 'business_public_json(public.business_profiles,boolean)',
    'deal_default_checks(uuid,text)', 'tools_me()', 'tools_me_crm()'
  ] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  -- The four sections need a login (Rules R11.1)
  execute 'revoke execute on function public.market_listings(text) from public, anon';
end $$;

-- ════════════ Part 8: seed_b2b_demo(), used only by the demo seeds ════════════

-- Demo data for the v0.6 B2B ecosystem: business profiles and growth, problems,
-- requests for quotes, deals with papers and quality checks, engineer visits,
-- the partner catalog and resale orders, and free-tool data for Apex Controls.
-- Called by scripts/seed.mjs and the full demo seed after seed_platform_demo().
-- Only the service role can run it. It replaces the B2B demo data each time.
create or replace function public.seed_b2b_demo() returns text
language plpgsql security definer set search_path = public as $$
declare
  v_admin uuid; v_staff uuid; v_vikram uuid; v_meera uuid; v_apex uuid; v_mech uuid;
  b1 uuid; b2 uuid; b3 uuid; b4 uuid; r1 uuid; r2 uuid; r3 uuid; q uuid; d uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid;
  i1 uuid; i2 uuid; ro uuid; c uuid; e uuid; k int; v_missing text;
begin
  perform set_config('jt.mute_email', 'on', true);
  select string_agg(x, ', ') into v_missing from unnest(array['arjun.sharma@jaipurtech.in', 'pooja.rathi@jaipurtech.in', 'vikram@aravalliprecision.in',
    'meera@sitapuraauto.in', 'sales@apexcontrols.in', 'services@jaipurmechatronics.in']) x
  where not exists (select 1 from public.profiles p where p.email = x);
  if v_missing is not null then raise exception 'Create these sign-ins first (scripts/seed.mjs does it): %', v_missing; end if;
  select id into v_admin from public.profiles where email = 'arjun.sharma@jaipurtech.in';
  select id into v_staff from public.profiles where email = 'pooja.rathi@jaipurtech.in';
  select id into v_vikram from public.profiles where email = 'vikram@aravalliprecision.in';
  select id into v_meera from public.profiles where email = 'meera@sitapuraauto.in';
  select id into v_apex from public.profiles where email = 'sales@apexcontrols.in';
  select id into v_mech from public.profiles where email = 'services@jaipurmechatronics.in';
  update public.profiles set job_title = 'Quality Engineer, Jaipur Technology' where id = v_staff and job_title = '';

  delete from public.deals; delete from public.sourcing_requests; delete from public.business_problems;
  delete from public.engineer_requests; delete from public.resale_orders; delete from public.partner_catalog;
  delete from public.inv_items where owner_id = v_apex; delete from public.crm_contacts where owner_id = v_apex;
  delete from public.hr_employees where owner_id = v_apex; delete from public.business_growth where user_id in (v_apex, v_vikram, v_mech);
  update public.ref_counters set last_value = case prefix when 'PRB' then 900 when 'RFQ' then 800 when 'JTD' then 700 when 'RSL' then 600
                                                          when 'JTP' then 100 when 'ENG' then 300 else last_value end
  where prefix in ('PRB', 'RFQ', 'JTD', 'RSL', 'JTP', 'ENG');
  update public.platform_settings set buyer_commission_pct = 5, provider_commission_pct = 5 where id;

  -- Business profiles for every customer and provider
  perform public.ensure_business(p.id) from public.profiles p where p.role in ('customer', 'provider') and p.active;
  update public.business_profiles set joined_on = current_date - 400, tier = 'strategic', verified = true, city = 'Jaipur', industry = 'Industrial automation',
    founded_year = 2014, team_size = 42, about = 'PLCs, drives and control panels for factories across Rajasthan. Part of the Jaipur Technology group since last year.'
  where user_id = v_apex;
  update public.business_profiles set joined_on = current_date - 300, tier = 'growth', verified = true, city = 'Jaipur', industry = 'Software and IoT',
    founded_year = 2018, team_size = 18, about = 'Custom software, MES and IoT for small and mid-size manufacturers.'
  where user_id = v_mech;
  update public.business_profiles set joined_on = current_date - 360, tier = 'growth', city = 'Jaipur', industry = 'Precision machining',
    founded_year = 2009, team_size = 120, about = 'CNC machining of automotive and pump components.'
  where user_id = v_vikram;
  update public.business_profiles set joined_on = current_date - 200, city = 'Sitapura, Jaipur', industry = 'Auto components' where user_id = v_meera;
  -- Twelve months of figures: Apex grew after joining
  insert into public.business_growth (user_id, month, revenue_rupees, team_size, clients)
  select v_apex, (date_trunc('month', current_date) - make_interval(months => 12 - g))::date,
         round(1800000 * power(1.045, g)), 30 + g, 22 + 3 * g from generate_series(0, 12) g;
  insert into public.business_growth (user_id, month, revenue_rupees, team_size, clients)
  select v_mech, (date_trunc('month', current_date) - make_interval(months => 9 - g))::date,
         round(650000 * power(1.06, g)), 11 + (g * 7) / 9, 9 + 2 * g from generate_series(0, 9) g;
  insert into public.business_growth (user_id, month, revenue_rupees, team_size, clients)
  select v_vikram, (date_trunc('month', current_date) - make_interval(months => 11 - g))::date,
         round(7400000 * power(1.02, g)), 110 + g, 35 + g from generate_series(0, 11) g;
  update public.profiles set referred_by = v_apex where id = v_meera and referred_by is null;

  -- Problems
  insert into public.business_problems (ref, owner_id, title, details, category, nature, urgency, budget_text, budget_rupees, status, created_at, history)
  values ('PRB-901', v_vikram, 'CNC spindle keeps stopping on the night shift',
          'Two of our VMC machines stop with a spindle overload alarm between 1 and 3 AM. Day shift is fine. We lose about 60 parts a night.',
          'hardware', 'operational', 'high', 'Up to ₹3 Lakh', 300000, 'sourcing', now() - interval '3 days',
          jsonb_build_array(public.history_entry('Vikram Rathore', 'customer', 'submitted', 'Sent to Jaipur Technology'),
                            public.history_entry('Pooja Rathi', 'team', 'sourcing', 'Jaipur Technology is collecting quotes from its partners')))
  returning id into b1;
  insert into public.business_problems (ref, owner_id, title, details, category, nature, urgency, budget_text, status, created_at, history)
  values ('PRB-902', v_meera, 'Attendance and payroll live in five Excel sheets',
          'Our HR person spends four days a month joining attendance from the biometric machine with overtime and leave sheets. Mistakes every month.',
          'software', 'non_operational', 'normal', '₹1 to 2 Lakh', 'solution_offered', now() - interval '9 days',
          jsonb_build_array(public.history_entry('Meera Kulkarni', 'customer', 'submitted', 'Sent to Jaipur Technology'),
                            public.history_entry('Pooja Rathi', 'team', 'solution_offered', 'Solution offered: Attendance and payroll on one system')))
  returning id into b2;
  insert into public.business_problems (ref, owner_id, title, details, category, nature, urgency, budget_text, status, created_at, history)
  values ('PRB-903', v_apex, 'Field engineers need rugged tablets',
          'Our 20 service engineers fill paper job cards on site. We need rugged Android tablets that survive a shop floor, with a year of warranty.',
          'hardware', 'operational', 'normal', '₹6 Lakh', 'accepted', now() - interval '20 days',
          jsonb_build_array(public.history_entry('Karan Mehta', 'provider', 'submitted', 'Sent to Jaipur Technology'),
                            public.history_entry('Karan Mehta', 'provider', 'accepted', 'Accepted JTD-702')))
  returning id into b3;
  insert into public.business_problems (ref, owner_id, title, details, category, nature, urgency, status, created_at, history)
  values ('PRB-904', v_meera, 'Our website brings no enquiries',
          'We get maybe one enquiry a month from the website. Buyers find our competitors on Google first.',
          'marketing', 'non_operational', 'low', 'submitted', now() - interval '5 hours',
          jsonb_build_array(public.history_entry('Meera Kulkarni', 'customer', 'submitted', 'Sent to Jaipur Technology')))
  returning id into b4;

  -- RFQ-801: open, two quotes in
  insert into public.sourcing_requests (ref, problem_id, buyer_id, title, spec, category, quantity, deliver_city, market_rupees, closes_at, created_by, created_at)
  values ('RFQ-801', b1, v_vikram, 'Diagnose and fix spindle overload on 2 VMC machines',
          'Two vertical machining centres (Fanuc 0i-MF) stop with spindle overload alarms on the night shift only. Find the cause (cooling, supply voltage or drive) and fix it, with a 3-month guarantee.',
          'hardware', '2 machines', 'Jaipur', 290000, now() + interval '3 days', v_staff, now() - interval '2 days')
  returning id into r1;
  insert into public.sourcing_invites (rfq_id, provider_id, status, invited_at) values (r1, v_apex, 'quoted', now() - interval '2 days'), (r1, v_mech, 'quoted', now() - interval '2 days');
  insert into public.sourcing_quotes (rfq_id, provider_id, price_rupees, price_text, lead_days, warranty, notes, created_at, updated_at) values
    (r1, v_apex, 240000, '₹2.4 Lakh', 6, '3 months', 'Includes a voltage logger for one week and new drive fans if needed.', now() - interval '1 day', now() - interval '1 day'),
    (r1, v_mech, 215000, '₹2.15 Lakh', 9, '3 months', 'Thermal survey at night plus panel cooling retrofit.', now() - interval '20 hours', now() - interval '20 hours');

  -- RFQ-802 → JTD-701 offered to Meera
  insert into public.sourcing_requests (ref, problem_id, buyer_id, title, spec, category, quantity, deliver_city, market_rupees, status, closes_at, created_by, created_at)
  values ('RFQ-802', b2, v_meera, 'Attendance and payroll system for 180 workers',
          'Biometric attendance sync, shifts and overtime, leave and monthly payroll with PF and ESI reports. Training for one HR person.',
          'software', '180 workers', 'Jaipur', 210000, 'awarded', now() - interval '2 days', v_staff, now() - interval '8 days')
  returning id into r2;
  insert into public.sourcing_invites (rfq_id, provider_id, status, invited_at) values (r2, v_mech, 'awarded', now() - interval '8 days'), (r2, v_apex, 'declined', now() - interval '8 days');
  update public.sourcing_invites set decline_reason = 'Not our area' where rfq_id = r2 and provider_id = v_apex;
  insert into public.sourcing_quotes (rfq_id, provider_id, price_rupees, price_text, lead_days, warranty, notes, status, created_at)
  values (r2, v_mech, 150000, '₹1.5 Lakh', 21, '1 year support', 'Our PlantPulse HR module, set up and trained.', 'awarded', now() - interval '6 days') returning id into q;
  insert into public.deals (ref, title, summary, category, buyer_id, provider_id, problem_id, rfq_id, quote_id, provider_price_rupees, market_rupees,
                            timeline_text, status, created_by, created_at, history)
  values ('JTD-701', 'Attendance and payroll on one system',
          'Biometric attendance sync, shifts, overtime, leave and payroll with PF and ESI reports for 180 workers, set up and trained in 3 weeks.',
          'software', v_meera, v_mech, b2, r2, q, 150000, 210000, '3 weeks', 'offered', v_staff, now() - interval '2 days',
          jsonb_build_array(public.history_entry('Pooja Rathi', 'team', 'draft', 'Best quote picked from 1 quotes'),
                            public.history_entry('Pooja Rathi', 'team', 'offered', 'Offered to the client')))
  returning id into d;
  perform public.deal_default_checks(d, 'software');

  -- RFQ-803 → JTD-702: Apex buys tablets (Type 1 as a buyer), now in quality check
  insert into public.sourcing_requests (ref, problem_id, buyer_id, title, spec, category, quantity, deliver_city, market_rupees, status, closes_at, created_by, created_at)
  values ('RFQ-803', b3, v_apex, '20 rugged Android tablets with 1-year warranty',
          'IP65 rugged 10-inch Android tablets, 4G, with cases and chargers. One-year onsite warranty.', 'hardware', '20 units', 'Jaipur', 640000, 'awarded',
          now() - interval '15 days', v_staff, now() - interval '19 days')
  returning id into r3;
  insert into public.sourcing_invites (rfq_id, provider_id, status, invited_at) values (r3, v_mech, 'awarded', now() - interval '19 days');
  insert into public.sourcing_quotes (rfq_id, provider_id, price_rupees, price_text, lead_days, warranty, status, created_at)
  values (r3, v_mech, 520000, '₹5.2 Lakh', 10, '1 year onsite', 'awarded', now() - interval '17 days') returning id into q;
  insert into public.deals (ref, title, summary, category, buyer_id, provider_id, problem_id, rfq_id, quote_id, provider_price_rupees, market_rupees,
                            timeline_text, status, buyer_signed_at, provider_signed_at, jtc_signed_at, buyer_paid_at, qc_engineer_id, created_by, created_at, history)
  values ('JTD-702', '20 rugged tablets for field engineers', '20 IP65 rugged 10-inch 4G Android tablets with cases, chargers and one year of onsite warranty.',
          'hardware', v_apex, v_mech, b3, r3, q, 520000, 640000, '10 days', 'quality_check', now() - interval '12 days', now() - interval '12 days',
          now() - interval '11 days', now() - interval '10 days', v_staff, v_staff, now() - interval '15 days',
          jsonb_build_array(public.history_entry('Pooja Rathi', 'team', 'offered', 'Offered to the client'),
                            public.history_entry('Karan Mehta', 'provider', 'papers_sent', 'Client accepted. MOU and deal papers sent to both sides.'),
                            public.history_entry('Pooja Rathi', 'team', 'in_progress', 'Both MOUs signed'),
                            public.history_entry('Pooja Rathi', 'team', 'quality_check', 'Tablets arrived at the Jaipur Technology bench')))
  returning id into d;
  perform public.deal_default_checks(d, 'hardware');
  update public.deal_quality_checks set result = 'pass', checked_by = v_staff, checked_at = now() - interval '1 day', note = 'All 20 match the order'
  where deal_id = d and sort = 1;
  update public.deal_quality_checks set result = 'pass', checked_by = v_staff, checked_at = now() - interval '1 day', note = 'No damage'
  where deal_id = d and sort = 2;
  insert into public.deal_documents (deal_id, kind, party, title, needs_signature, signed_url, signed_at, signed_by) values
    (d, 'mou', 'buyer', 'MOU between Jaipur Technology and the client', true, 'https://drive.google.com/file/d/demo-apex-mou/view', now() - interval '12 days', v_apex),
    (d, 'mou', 'provider', 'MOU between Jaipur Technology and the supplier', true, 'https://drive.google.com/file/d/demo-mech-mou/view', now() - interval '12 days', v_mech);
  insert into public.deal_documents (deal_id, kind, party, title, url) values
    (d, 'purchase_order', 'provider', 'Purchase order JTD-702 to the supplier', 'https://drive.google.com/file/d/demo-po-702/view'),
    (d, 'invoice', 'buyer', 'Tax invoice from Jaipur Technology', 'https://drive.google.com/file/d/demo-invoice-702/view');

  -- JTD-700: a finished deal (hardware for Vikram from Apex)
  insert into public.deals (ref, title, summary, category, buyer_id, provider_id, provider_price_rupees, market_rupees, timeline_text, status,
                            buyer_signed_at, provider_signed_at, jtc_signed_at, buyer_paid_at, provider_paid_at, delivered_at, completed_at, qc_engineer_id,
                            created_by, created_at, history)
  values ('JTD-700', 'Panel retrofit for the heat-treatment line', 'New PLC panel, wiring and commissioning for the heat-treatment furnace line.',
          'hardware', v_vikram, v_apex, 380000, 470000, '3 weeks', 'completed', now() - interval '60 days', now() - interval '60 days', now() - interval '59 days',
          now() - interval '58 days', now() - interval '30 days', now() - interval '35 days', now() - interval '33 days', v_staff, v_admin, now() - interval '64 days',
          jsonb_build_array(public.history_entry('Arjun Sharma', 'team', 'delivered', 'Quality checks passed'),
                            public.history_entry('Vikram Rathore', 'customer', 'completed', 'Client confirmed hand-over')))
  returning id into d;
  perform public.deal_default_checks(d, 'hardware');
  update public.deal_quality_checks set result = 'pass', checked_by = v_staff, checked_at = now() - interval '36 days' where deal_id = d;

  -- Engineer visits
  insert into public.engineer_requests (ref, requester_id, purpose, details, city, site_address, preferred_on, status, engineer_id, visit_at, created_at, history)
  values ('ENG-301', v_vikram, 'inspection', 'Check the compressor and air lines before we add two machines.', 'Jaipur', 'Plot 14, VKI Area, Jaipur',
          current_date + 1, 'scheduled', v_staff, date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata' + interval '1 day 11 hours',
          now() - interval '1 day', jsonb_build_array(public.history_entry('Vikram Rathore', 'customer', 'requested', 'Engineer requested'),
                                                      public.history_entry('Pooja Rathi', 'team', 'scheduled', '')));
  insert into public.engineer_requests (ref, requester_id, purpose, details, city, status, created_at, history)
  values ('ENG-302', v_meera, 'installation', 'Install and test 3 biometric machines at the factory gates.', 'Sitapura, Jaipur', 'requested', now() - interval '3 hours',
          jsonb_build_array(public.history_entry('Meera Kulkarni', 'customer', 'requested', 'Engineer requested')));
  update public.ref_counters set last_value = 302 where prefix = 'ENG';
  update public.ref_counters set last_value = 904 where prefix = 'PRB';
  update public.ref_counters set last_value = 803 where prefix = 'RFQ';
  update public.ref_counters set last_value = 702 where prefix = 'JTD';

  -- Partner catalog: Jaipur Technology's own products for Type 1 to resell
  insert into public.partner_catalog (ref, title, kind, category, summary, details, partner_price_rupees, price_unit, suggested_price_rupees, min_qty, created_by) values
    ('JTP-101', 'JT Attendance Cloud', 'subscription', 'HR software', 'Biometric attendance, shifts and leave in the cloud.',
     'Works with common biometric machines. Mobile app for managers. Billed per user per month.', 60, 'per_user_month', 120, 10, v_admin),
    ('JTP-102', 'PlantPulse MES Core licence', 'software', 'Manufacturing', 'Production tracking and OEE for up to 20 machines.',
     'One-time licence with one year of updates. Setup by Jaipur Technology.', 180000, 'one_time', 250000, 1, v_admin),
    ('JTP-103', 'JT-100 Edge Gateway', 'hardware', 'IoT hardware', 'Connects PLCs and meters to the cloud over 4G or Ethernet.',
     'Modbus RTU/TCP and OPC-UA. DIN-rail mount. One-year warranty.', 14500, 'per_unit', 19900, 1, v_admin),
    ('JTP-104', 'Website and local SEO starter', 'service', 'Visibility', 'A 6-page website with Google Business setup.',
     'Built by Jaipur Technology''s visibility team within 15 working days.', 25000, 'one_time', 45000, 1, v_admin),
    ('JTP-105', 'Annual maintenance contract', 'service', 'Support', 'Quarterly visits by a Jaipur Technology engineer.',
     'Four preventive visits and priority support for one site.', 36000, 'per_year', 54000, 1, v_admin);
  update public.ref_counters set last_value = 105 where prefix = 'JTP';
  insert into public.resale_orders (ref, reseller_id, catalog_id, item_title, price_unit, unit_price_rupees, quantity, months, status, fulfilment_note, paid_at, created_at, history)
  select 'RSL-601', v_apex, id, title, price_unit, partner_price_rupees, 25, 12, 'fulfilled', 'Workspace "apex-client-1" is live. Login details were sent to your email.',
         now() - interval '20 days', now() - interval '25 days',
         jsonb_build_array(public.history_entry('Karan Mehta', 'provider', 'placed', 'Ordered from Jaipur Technology at the partner price'),
                           public.history_entry('Pooja Rathi', 'team', 'fulfilled', ''))
  from public.partner_catalog where ref = 'JTP-101' returning id into ro;
  insert into public.resale_orders (ref, reseller_id, catalog_id, item_title, price_unit, unit_price_rupees, quantity, status, created_at, history)
  select 'RSL-602', v_mech, id, title, price_unit, partner_price_rupees, 3, 'placed', now() - interval '2 hours',
         jsonb_build_array(public.history_entry('Priya Shekhawat', 'provider', 'placed', 'Ordered from Jaipur Technology at the partner price'))
  from public.partner_catalog where ref = 'JTP-103';
  update public.ref_counters set last_value = 602 where prefix = 'RSL';

  -- Apex's own free tools (only Apex can read these)
  insert into public.inv_items (owner_id, sku, name, category, unit, qty, reorder_level, cost_rupees, price_rupees, location) values
    (v_apex, 'PLC-S40', 'Aravalli Edge PLC S40', 'PLC', 'pcs', 14, 5, 61000, 84000, 'Rack A1'),
    (v_apex, 'HMI-7', '7-inch HMI panel', 'HMI', 'pcs', 3, 4, 18500, 26000, 'Rack A2'),
    (v_apex, 'VFD-5', '5 HP drive', 'Drives', 'pcs', 9, 3, 22000, 31000, 'Rack B1'),
    (v_apex, 'CBL-PR', 'Profinet cable', 'Cables', 'm', 420, 100, 85, 140, 'Bay 3'),
    (v_apex, 'MCB-32', 'MCB 32A', 'Switchgear', 'pcs', 60, 40, 310, 450, 'Bay 2'),
    (v_apex, 'SMPS-24', '24V SMPS 10A', 'Power', 'pcs', 2, 6, 2400, 3600, 'Rack B2');
  insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note, created_at)
  select v_apex, id, 'in', qty, qty, 'Opening stock', now() - interval '30 days' from public.inv_items where owner_id = v_apex;
  insert into public.crm_contacts (owner_id, name, company, email, phone, city, stage, source, notes) values
    (v_apex, 'Rakesh Jain', 'Jain Polymers', 'rakesh@jainpolymers.example', '', 'Jaipur', 'client', 'Referral', 'Uses JT Attendance Cloud through us') returning id into c1;
  insert into public.crm_contacts (owner_id, name, company, city, stage, source) values
    (v_apex, 'Sunita Rao', 'Rao Dairy Equipments', 'Ajmer', 'prospect', 'Trade fair') returning id into c2;
  insert into public.crm_contacts (owner_id, name, company, city, stage, source) values
    (v_apex, 'Imran Qureshi', 'Qureshi Steel Works', 'Bhiwadi', 'lead', 'Website') returning id into c3;
  insert into public.crm_contacts (owner_id, name, company, city, stage, source) values
    (v_apex, 'Deepa Nair', 'Nair Packaging', 'Jaipur', 'client', 'Cold call') returning id into c4;
  insert into public.crm_deals (owner_id, contact_id, title, value_rupees, stage, expected_close, resale_order_id) values
    (v_apex, c1, 'Attendance Cloud, 25 users, 1 year', 36000, 'won', current_date - 25, ro),
    (v_apex, c2, 'Panel automation for pasteuriser', 420000, 'proposal', current_date + 20, null),
    (v_apex, c3, 'Edge gateways for 6 furnaces', 120000, 'new', current_date + 45, null),
    (v_apex, c4, 'AMC for packaging line', 54000, 'negotiation', current_date + 10, null);
  insert into public.crm_activities (owner_id, contact_id, kind, body, due_on, done) values
    (v_apex, c2, 'task', 'Send revised proposal with drive options', current_date, false),
    (v_apex, c3, 'call', 'Interested in remote furnace monitoring', null, true),
    (v_apex, c4, 'task', 'Visit the plant with the AMC checklist', current_date + 3, false);
  insert into public.hr_employees (owner_id, name, designation, department, joined_on, monthly_salary_rupees, status) values
    (v_apex, 'Rahul Saini', 'Service engineer', 'Service', current_date - 900, 32000, 'active'),
    (v_apex, 'Pooja Kumawat', 'Service engineer', 'Service', current_date - 500, 30000, 'active'),
    (v_apex, 'Manish Sharma', 'Panel wireman', 'Production', current_date - 1200, 24000, 'active'),
    (v_apex, 'Neelam Gupta', 'Accounts', 'Office', current_date - 700, 28000, 'active'),
    (v_apex, 'Ajay Meena', 'Sales', 'Sales', current_date - 300, 35000, 'active');
  insert into public.hr_attendance (employee_id, owner_id, day, status)
  select id, v_apex, current_date, case when name = 'Manish Sharma' then 'absent' else 'present' end from public.hr_employees where owner_id = v_apex;
  insert into public.hr_leaves (owner_id, employee_id, from_on, to_on, kind, reason, status)
  select v_apex, id, current_date + 7, current_date + 8, 'casual', 'Family function', 'pending' from public.hr_employees where owner_id = v_apex and name = 'Rahul Saini';

  -- v0.7: the demo businesses above have filled in their company profile
  update public.business_profiles set profile_completed_at = coalesce(profile_completed_at, now()) where user_id in (select id from public.profiles where email like '%.example'
    or email in ('sales@apexcontrols.in', 'services@jaipurmechatronics.in', 'vikram@aravalliprecision.in', 'meera@sitapuraauto.in'));

  -- v0.7: kinds of institution and categories of offer (Finance), plus one NBFC and one insurer
  update public.banks set kind = case short_name when 'HDFC' then 'private_bank' when 'ICICI' then 'private_bank' when 'SBI' then 'public_bank'
                                                 when 'SIDBI' then 'development_bank' else kind end where short_name in ('HDFC', 'ICICI', 'SBI', 'SIDBI');
  update public.loan_offers set category = case when title ilike '%working capital%' then 'working_capital' when title ilike '%machinery%' or title ilike '%equipment%' then 'machinery_loan'
                                                else category end;
  insert into public.banks (name, short_name, kind) values ('Rajasthan MSME Finance (demo NBFC)', 'RMF', 'nbfc'), ('Aravali General Insurance (demo)', 'AGI', 'insurer')
  on conflict (name) do update set kind = excluded.kind;
  delete from public.loan_offers where bank_id in (select id from public.banks where short_name in ('RMF', 'AGI'));
  insert into public.loan_offers (bank_id, title, rate, cap, description, category, audiences)
  select b.id, x.title, x.rate, x.cap, x.descr, x.cat, x.aud from public.banks b join (values
    ('RMF', 'Invoice Discounting for Suppliers', '1.1% a month', 'Up to ₹50 Lakh · paid in 48 hours', 'Get paid against your approved invoices from large buyers.', 'invoice_finance', array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']),
    ('RMF', 'Small Business Term Loan', '13.5% p.a.', 'Up to ₹25 Lakh · 36 months', 'Unsecured loan for tools, vehicles and working needs of small firms and freelancers.', 'msme_loan', array['freelancer', 'system_house', 'company', 'vendor', 'dealer']),
    ('AGI', 'Factory Fire & Machinery Cover', 'From ₹9,500 a year', 'Sum insured up to ₹5 Cr', 'Covers your plant, machines and stock against fire, breakdown and natural disasters.', 'machinery_insurance', array['client', 'system_house', 'company', 'vendor', 'dealer']),
    ('AGI', 'Marine Transit Cover', '0.08% of cargo value', 'Per shipment or yearly', 'Insures goods while they travel by road, rail, sea or air.', 'marine_insurance', array['client', 'system_house', 'company', 'vendor', 'dealer']),
    ('AGI', 'Group Health Cover for Staff', 'From ₹4,200 per person a year', 'Up to ₹5 Lakh each', 'Health insurance for your team, managed from one place.', 'health_insurance', array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer'])
  ) as x(short, title, rate, cap, descr, cat, aud) on x.short = b.short_name;

  return 'B2B demo: 4 problems, 3 quote requests, 3 deals, 2 engineer visits, 5 partner catalog items and Apex Controls'' free tools';
end $$;

revoke execute on function public.seed_b2b_demo() from public, anon, authenticated;

-- ════════════ Part 9: offerings by profile type (who sees each section and offering, the Offerings screen, bank and insurer categories, to-do notes) ════════════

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

-- ════════════ Part 10: five kinds of business (clients, engineers, SIs, companies, vendors) and who sees each listed service, software and hardware ════════════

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

-- ════════════ Part 11: price list (MRP) for offerings per kind of business: plans, subscriptions and GST; dealers ════════════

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

-- ════════════ Part 12: member profile pages (what they offer, work done), registration type, description and address ════════════

-- Part 12 (v0.10): member profile pages, registration type, description and address.
-- * Registration asks what kind of member you are (Client, Engineer, Vendor, Dealer, SI or Company), a short
--   description and your address. The business profile is filled in from it straight away.
-- * Every member's profile page shows what they offer (their live listings, only those the viewer may see)
--   and the work they have done (entries they add themselves), with the group's own record of deals.
-- * The full address is seen only by the member and the Jaipur Technology team; others see the city.
-- Safe to run again, on its own on a v0.9 database or as part of the full schema file.

alter table public.business_profiles add column if not exists address text not null default '';
alter table public.business_profiles drop constraint if exists business_profiles_address_check;
alter table public.business_profiles add constraint business_profiles_address_check check (char_length(address) <= 300);

-- ───────────────────────────── Work done ─────────────────────────────
create table if not exists public.business_work (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  title text not null check (char_length(title) between 3 and 120),
  description text not null default '' check (char_length(description) <= 600),
  client_name text not null default '' check (char_length(client_name) <= 120),
  year int check (year between 1950 and 2100),
  sort int not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists business_work_user_idx on public.business_work (user_id, sort, created_at desc);
alter table public.business_work enable row level security;
drop policy if exists "own work or team" on public.business_work;
create policy "own work or team" on public.business_work for select using (user_id = (select auth.uid()) or (select public.is_team()));
revoke all on public.business_work from anon;
revoke insert, update, delete, truncate on public.business_work from authenticated;

create or replace function public.business_work_json(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'title', w.title, 'description', w.description, 'clientName', w.client_name, 'year', w.year)
                            order by w.sort, w.year desc nulls last, w.created_at desc), '[]'::jsonb)
  from public.business_work w where w.user_id = p_user
$$;

-- p keys: id (to edit), title, description, clientName, year
create or replace function public.save_my_work(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; w public.business_work; v_title text := left(trim(coalesce(p ->> 'title', '')), 120); v_year int;
begin
  me := public.require_role(array['customer', 'provider']);
  if char_length(v_title) < 3 then raise exception 'Give the work a title of at least 3 characters.' using errcode = '22023'; end if;
  begin v_year := nullif(p ->> 'year', '')::int; exception when others then raise exception 'Enter the year as four digits.' using errcode = '22023'; end;
  if v_year is not null and v_year not between 1950 and 2100 then raise exception 'Enter the year as four digits.' using errcode = '22023'; end if;
  if (select count(*) from public.business_work where user_id = me.id) >= 50 and nullif(p ->> 'id', '') is null then
    raise exception 'You can list up to 50 pieces of work.' using errcode = '22023';
  end if;
  if nullif(p ->> 'id', '') is null then
    insert into public.business_work (user_id, title, description, client_name, year)
    values (me.id, v_title, left(trim(coalesce(p ->> 'description', '')), 600), left(trim(coalesce(p ->> 'clientName', '')), 120), v_year)
    returning * into w;
  else
    update public.business_work set title = v_title, description = left(trim(coalesce(p ->> 'description', '')), 600),
      client_name = left(trim(coalesce(p ->> 'clientName', '')), 120), year = v_year
    where id = (p ->> 'id')::uuid and user_id = me.id returning * into w;
    if w.id is null then raise exception 'That entry is not there any more.' using errcode = 'P0002'; end if;
  end if;
  return public.business_work_json(me.id);
end $$;

create or replace function public.delete_my_work(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  delete from public.business_work where id = p_id and user_id = me.id;
  if not found then raise exception 'That entry is not there any more.' using errcode = 'P0002'; end if;
  return public.business_work_json(me.id);
end $$;

-- What a member offers, as the viewer may see it: their live listings that are ticked for the viewer's kind
-- (the team and bank officers see all live ones; the member sees all of their own)
create or replace function public.business_offerings_json(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  with me as (select public.my_audience() aud)
  select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'title', l.title, 'summary', l.summary, 'itemType', l.item_type, 'category', l.category,
                                                'pillar', l.pillar, 'price', l.price_text, 'kind', l.kind)
                            order by l.created_at desc), '[]'::jsonb)
  from public.listings l, me
  where l.owner_id = p_user and l.active and not l.hidden_by_admin and public.seller_approved(l.owner_id, l.kind)
    and (l.owner_id = auth.uid() or me.aud in ('team', 'bank') or me.aud = any (l.audiences))
$$;

-- The profile page: what they offer and the work they have done, added to the existing profile
create or replace function public.business_view(p_slug text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles; v_full boolean;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  select * into b from public.business_profiles where slug = lower(p_slug);
  if b.user_id is null or not (b.listed or b.user_id = me.id or public.is_team()) then
    raise exception 'This business profile is not public.' using errcode = 'P0002';
  end if;
  v_full := b.user_id = me.id or public.is_team();
  return public.business_public_json(b, v_full)
         || jsonb_build_object('mine', b.user_id = me.id, 'work', public.business_work_json(b.user_id), 'offerings', public.business_offerings_json(b.user_id))
         || case when v_full then jsonb_build_object('address', b.address) else '{}'::jsonb end;
end $$;

create or replace function public.my_business() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  b := public.ensure_business(me.id);
  return public.business_public_json(b, true) || jsonb_build_object(
    'address', b.address, 'work', public.business_work_json(me.id),
    'referredBy', (select public.business_name(me.referred_by) where me.referred_by is not null),
    'canClaimReferral', me.referred_by is null and me.created_at > now() - interval '14 days',
    'referrals', coalesce((select jsonb_agg(jsonb_build_object('name', public.business_name(p.id), 'joinedOn', p.created_at::date) order by p.created_at desc)
                           from (select * from public.profiles where referred_by = me.id order by created_at desc limit 100) p), '[]'::jsonb));
end $$;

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
    address = case when p ? 'address' then public.b2b_text(p, 'address', 300) else address end,
    founded_year = nullif(p ->> 'foundedYear', '')::int, team_size = nullif(p ->> 'teamSize', '')::int,
    listed = coalesce((p ->> 'listed')::boolean, listed), show_growth = coalesce((p ->> 'showGrowth')::boolean, show_growth),
    profile_completed_at = coalesce(profile_completed_at, now()), updated_at = now()
  where user_id = me.id returning * into b;
  return public.business_public_json(b, true);
end $$;

-- ───────────────────────────── Registration ─────────────────────────────
-- Sign-ups are still customers (Type 2); becoming a seller still needs the Superadmin's approval.
-- What kind of member they are, their description and address come from the sign-up form and fill in the
-- business profile at once, so they are not asked again at first login. A problem here never stops a sign-up.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_pillar text := new.raw_user_meta_data ->> 'pillar_interest'; v_type text := new.raw_user_meta_data ->> 'business_type'; b public.business_profiles;
begin
  insert into public.profiles (id, email, full_name, company, pillar_interest)
  values (
    new.id,
    coalesce(new.email, ''),
    left(coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), split_part(coalesce(new.email, ''), '@', 1)), 120),
    left(coalesce(trim(new.raw_user_meta_data ->> 'company'), ''), 160),
    case when v_pillar in ('grow', 'run', 'visibility', 'finance') then v_pillar else 'run' end
  )
  on conflict (id) do nothing;
  if v_type in ('manufacturer', 'vendor', 'dealer', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other') then
    begin
      b := public.ensure_business(new.id);
      if b.user_id is not null then
        update public.business_profiles set business_type = v_type,
          about = left(trim(coalesce(new.raw_user_meta_data ->> 'about', '')), 1200),
          address = left(trim(coalesce(new.raw_user_meta_data ->> 'address', '')), 300),
          city = left(trim(coalesce(new.raw_user_meta_data ->> 'city', '')), 80),
          profile_completed_at = now(), updated_at = now()
        where user_id = new.id;
      end if;
    exception when others then null; -- the profile step at first login covers it
    end;
  end if;
  return new;
end $$;

do $$
declare f text;
begin
  foreach f in array array['save_my_work(jsonb)', 'delete_my_work(uuid)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  foreach f in array array['business_work_json(uuid)', 'business_offerings_json(uuid)', 'handle_new_user()'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  execute 'grant select on public.business_work to authenticated';
end $$;

-- ════════════ Part 13: twelve kinds of member, how each joins, team approval, contact, learner and startup requests ════════════

-- Part 13 (v0.11): Jaipur Technology as a tech infrastructure provider. Twelve kinds of member, how each one joins,
-- approval by the team, what each member serves and their experience, and public contact, learner and startup requests.
-- * New kinds of member: repair partners, insurance agents, finance agents, and four organization partners
--   (finance, insurance, big industrial solution providers, OEMs). Existing kinds keep their codes and data.
-- * How each kind joins is a setting the Superadmin can change: direct (account opens at once), approval (account
--   opens but waits for the team before it is shown or given offerings) or request (send a request; the team
--   onboards them, then they create the account).
-- * A member waiting for approval can sign in and finish the profile, but is not shown to others and sees no
--   offerings or prices.
-- Safe to run again, on its own on a v0.10 database or as part of the full schema file.

-- ───────────────────────────── Kinds of member ─────────────────────────────
alter table public.business_profiles drop constraint if exists business_profiles_business_type_check;
alter table public.business_profiles add constraint business_profiles_business_type_check check (business_type in
  ('manufacturer', 'vendor', 'dealer', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other',
   'repair', 'insurance_agent', 'finance_agent', 'org_finance', 'org_insurance', 'org_solution', 'oem'));

alter table public.business_profiles add column if not exists member_status text not null default 'approved';
alter table public.business_profiles drop constraint if exists business_profiles_member_status_check;
alter table public.business_profiles add constraint business_profiles_member_status_check check (member_status in ('approved', 'pending', 'declined'));
alter table public.business_profiles add column if not exists status_note text not null default '';
alter table public.business_profiles add column if not exists status_changed_at timestamptz;
alter table public.business_profiles add column if not exists status_changed_by text not null default '';
alter table public.business_profiles add column if not exists serves text not null default '';
alter table public.business_profiles drop constraint if exists business_profiles_serves_check;
alter table public.business_profiles add constraint business_profiles_serves_check check (char_length(serves) <= 600);
alter table public.business_profiles add column if not exists experience_years int;
alter table public.business_profiles drop constraint if exists business_profiles_experience_check;
alter table public.business_profiles add constraint business_profiles_experience_check check (experience_years is null or experience_years between 0 and 80);
create index if not exists business_profiles_pending_idx on public.business_profiles (member_status) where member_status <> 'approved';

-- Offerings still follow the six audiences. New kinds map onto them until offerings are set per kind.
create or replace function public.audience_of_type(p_type text) returns text
language sql immutable as $$
  select case when p_type in ('system_house', 'company', 'vendor', 'dealer') then p_type
              when p_type in ('engineer', 'freelancer') then 'freelancer'
              when p_type in ('repair', 'insurance_agent', 'finance_agent') then 'vendor'
              when p_type in ('org_finance', 'org_insurance', 'org_solution', 'oem') then 'company'
              else 'client' end
$$;

create or replace function public.valid_business_type(p_type text) returns boolean
language sql immutable as $$
  select coalesce(p_type in ('manufacturer', 'vendor', 'dealer', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other',
                    'repair', 'insurance_agent', 'finance_agent', 'org_finance', 'org_insurance', 'org_solution', 'oem'), false)
$$;

-- How each kind joins. Visitors read it, so the Register page can show the right form.
create table if not exists public.member_type_settings (
  business_type text primary key check (public.valid_business_type(business_type)),
  onboarding text not null check (onboarding in ('direct', 'approval', 'request')),
  updated_at timestamptz not null default now(),
  updated_by_name text not null default ''
);
insert into public.member_type_settings (business_type, onboarding) values
  ('engineer', 'direct'), ('freelancer', 'direct'), ('company', 'direct'),
  ('repair', 'approval'), ('insurance_agent', 'approval'), ('finance_agent', 'approval'), ('vendor', 'approval'), ('dealer', 'approval'),
  ('system_house', 'request'),
  ('manufacturer', 'request'), ('trader', 'request'), ('service_company', 'request'), ('startup', 'request'), ('other', 'request'),
  ('org_finance', 'approval'), ('org_insurance', 'approval'), ('org_solution', 'approval'), ('oem', 'approval')
on conflict (business_type) do nothing;
alter table public.member_type_settings enable row level security;
drop policy if exists "everyone reads" on public.member_type_settings;
create policy "everyone reads" on public.member_type_settings for select using (true);
revoke insert, update, delete, truncate on public.member_type_settings from anon, authenticated;

create or replace function public.onboarding_of(p_type text) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select onboarding from public.member_type_settings where business_type = p_type), 'approval')
$$;

-- A member waiting for approval (or declined) sees no offerings, prices or sections: no audience at all
create or replace function public.my_audience() returns text
language sql stable security definer set search_path = public as $$
  select case
           when p.role in ('staff', 'superadmin') then 'team'
           when p.role = 'partner' then 'bank'
           when b.user_id is not null and b.member_status <> 'approved' then null
           when b.user_id is not null then public.audience_of_type(b.business_type)
           when p.role = 'provider' and pp.provider_kind = 'freelancer' then 'freelancer'
           when p.role = 'provider' then 'system_house'
           else 'client' end
  from public.profiles p
  left join public.provider_profiles pp on pp.user_id = p.id
  left join public.business_profiles b on b.user_id = p.id
  where p.id = auth.uid() and p.active
$$;

create or replace function public.my_access() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('audience', public.my_audience(), 'pillars', to_jsonb(public.my_pillars()),
    'businessType', (select business_type from public.business_profiles where user_id = auth.uid()),
    'memberStatus', coalesce((select member_status from public.business_profiles where user_id = auth.uid()), 'approved'),
    'statusNote', (select nullif(status_note, '') from public.business_profiles where user_id = auth.uid()),
    'profileComplete', case when (select role from public.profiles where id = auth.uid()) in ('customer', 'provider')
                            then coalesce((select profile_completed_at is not null from public.business_profiles where user_id = auth.uid()), false)
                            else true end,
    'advanced', cardinality(public.my_advanced_ids()) > 0)
$$;

-- ───────────────────────────── Contact, learner, startup and joining requests ─────────────────────────────
create table if not exists public.contact_requests (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('enquiry', 'join', 'learner', 'startup')),
  business_type text check (business_type is null or public.valid_business_type(business_type)),
  name text not null check (char_length(name) between 2 and 120),
  email text not null check (char_length(email) between 5 and 200),
  phone text not null default '' check (char_length(phone) <= 30),
  company text not null default '' check (char_length(company) <= 160),
  city text not null default '' check (char_length(city) <= 80),
  address text not null default '' check (char_length(address) <= 300),
  serves text not null default '' check (char_length(serves) <= 600),
  experience_years int check (experience_years is null or experience_years between 0 and 80),
  message text not null default '' check (char_length(message) <= 2000),
  status text not null default 'new' check (status in ('new', 'contacted', 'approved', 'declined', 'done')),
  team_note text not null default '' check (char_length(team_note) <= 600),
  handled_by_name text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists contact_requests_new_idx on public.contact_requests (status, created_at desc);
create index if not exists contact_requests_email_idx on public.contact_requests (lower(email), created_at desc);
alter table public.contact_requests enable row level security;
drop policy if exists "team only" on public.contact_requests;
create policy "team only" on public.contact_requests for select using ((select public.is_team()));
revoke all on public.contact_requests from anon;
revoke insert, update, delete, truncate on public.contact_requests from authenticated;

-- Anyone can send one; at most 5 from one email a day and 500 in all a day
create or replace function public.submit_contact_request(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_kind text := coalesce(p ->> 'kind', 'enquiry'); v_email text := lower(trim(coalesce(p ->> 'email', ''))); v_name text := trim(coalesce(p ->> 'name', ''));
        v_type text := nullif(p ->> 'businessType', ''); v_exp int; r public.contact_requests;
begin
  if v_kind not in ('enquiry', 'join', 'learner', 'startup') then raise exception 'Unknown kind of request.' using errcode = '22023'; end if;
  if char_length(v_name) < 2 then raise exception 'Enter your name.' using errcode = '22023'; end if;
  if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or char_length(v_email) > 200 then raise exception 'Enter a valid email address.' using errcode = '22023'; end if;
  if v_type is not null and not public.valid_business_type(v_type) then raise exception 'Pick what kind of member you are.' using errcode = '22023'; end if;
  if v_kind = 'join' and v_type is null then raise exception 'Pick what kind of member you are.' using errcode = '22023'; end if;
  if v_kind <> 'join' and char_length(trim(coalesce(p ->> 'message', ''))) < 5 then raise exception 'Write a short message.' using errcode = '22023'; end if;
  begin v_exp := nullif(p ->> 'experienceYears', '')::int; exception when others then raise exception 'Enter years of experience as a number.' using errcode = '22023'; end;
  if v_exp is not null and v_exp not between 0 and 80 then raise exception 'Enter years of experience as a number.' using errcode = '22023'; end if;
  if (select count(*) from public.contact_requests where lower(email) = v_email and created_at > now() - interval '1 day') >= 5 then
    raise exception 'We already have your requests from today. Our team will get back to you.' using errcode = '22023';
  end if;
  if (select count(*) from public.contact_requests where created_at > now() - interval '1 day') >= 500 then
    raise exception 'We are getting many requests right now. Please try again tomorrow or call us.' using errcode = '22023';
  end if;
  insert into public.contact_requests (kind, business_type, name, email, phone, company, city, address, serves, experience_years, message)
  values (v_kind, v_type, left(v_name, 120), v_email, left(trim(coalesce(p ->> 'phone', '')), 30), left(trim(coalesce(p ->> 'company', '')), 160),
          left(trim(coalesce(p ->> 'city', '')), 80), left(trim(coalesce(p ->> 'address', '')), 300), left(trim(coalesce(p ->> 'serves', '')), 600), v_exp,
          left(trim(coalesce(p ->> 'message', '')), 2000))
  returning * into r;
  return jsonb_build_object('ok', true, 'kind', r.kind);
end $$;

-- An approved joining request lets that email create an approved account of that kind
create or replace function public.join_approved(p_email text, p_type text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.contact_requests where kind = 'join' and status = 'approved' and lower(email) = lower(trim(coalesce(p_email, '')))
                 and (business_type = p_type or p_type is null))
$$;

-- ───────────────────────────── Registration ─────────────────────────────
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_pillar text := new.raw_user_meta_data ->> 'pillar_interest'; v_type text := new.raw_user_meta_data ->> 'business_type'; b public.business_profiles;
        v_mode text; v_status text; v_exp int;
begin
  insert into public.profiles (id, email, full_name, company, pillar_interest)
  values (
    new.id,
    coalesce(new.email, ''),
    left(coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), split_part(coalesce(new.email, ''), '@', 1)), 120),
    left(coalesce(trim(new.raw_user_meta_data ->> 'company'), ''), 160),
    case when v_pillar in ('grow', 'run', 'visibility', 'finance') then v_pillar else 'run' end
  )
  on conflict (id) do nothing;
  if public.valid_business_type(v_type) then
    begin
      v_mode := public.onboarding_of(v_type);
      v_status := case when v_mode = 'direct' or public.join_approved(new.email, v_type) then 'approved' else 'pending' end;
      begin v_exp := nullif(new.raw_user_meta_data ->> 'experience_years', '')::int; exception when others then v_exp := null; end;
      if v_exp is not null and v_exp not between 0 and 80 then v_exp := null; end if;
      b := public.ensure_business(new.id);
      if b.user_id is not null then
        update public.business_profiles set business_type = v_type,
          about = left(trim(coalesce(new.raw_user_meta_data ->> 'about', '')), 1200),
          address = left(trim(coalesce(new.raw_user_meta_data ->> 'address', '')), 300),
          city = left(trim(coalesce(new.raw_user_meta_data ->> 'city', '')), 80),
          serves = left(trim(coalesce(new.raw_user_meta_data ->> 'serves', '')), 600),
          experience_years = v_exp,
          member_status = v_status, status_changed_at = now(), status_changed_by = case when v_status = 'approved' then 'Registration' else '' end,
          listed = v_status = 'approved' and listed,
          profile_completed_at = now(), updated_at = now()
        where user_id = new.id;
      end if;
    exception when others then null; -- the profile step at first login covers it
    end;
  end if;
  return new;
end $$;

-- Saving the profile. Changing to a kind that needs the team's approval puts the account back to waiting,
-- unless that email was approved for it; the team's own decisions are never undone by a save.
create or replace function public.save_my_business(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles; v_name text := public.b2b_text(p, 'name', 160); v_type text; v_status text; v_exp int;
begin
  me := public.require_role(array['customer', 'provider']);
  b := public.ensure_business(me.id);
  if char_length(v_name) < 2 then raise exception 'Enter your business name.' using errcode = '22023'; end if;
  v_type := coalesce(nullif(p ->> 'businessType', ''), b.business_type);
  if not public.valid_business_type(v_type) then raise exception 'Pick a business type from the list.' using errcode = '22023'; end if;
  begin v_exp := nullif(p ->> 'experienceYears', '')::int; exception when others then raise exception 'Enter years of experience as a number.' using errcode = '22023'; end;
  if v_exp is not null and v_exp not between 0 and 80 then raise exception 'Enter years of experience as a number.' using errcode = '22023'; end if;
  v_status := b.member_status;
  if v_type <> b.business_type and me.role = 'customer' and b.member_status <> 'declined' then
    v_status := case when public.onboarding_of(v_type) = 'direct' or public.join_approved(me.email, v_type) then b.member_status else 'pending' end;
    if b.member_status = 'pending' and (public.onboarding_of(v_type) = 'direct' or public.join_approved(me.email, v_type)) then v_status := 'approved'; end if;
  end if;
  update public.business_profiles set
    display_name = v_name,
    business_type = v_type,
    industry = public.b2b_text(p, 'industry', 80), city = public.b2b_text(p, 'city', 80), about = public.b2b_text(p, 'about', 1200),
    address = case when p ? 'address' then public.b2b_text(p, 'address', 300) else address end,
    serves = case when p ? 'serves' then public.b2b_text(p, 'serves', 600) else serves end,
    experience_years = case when p ? 'experienceYears' then v_exp else experience_years end,
    founded_year = nullif(p ->> 'foundedYear', '')::int, team_size = nullif(p ->> 'teamSize', '')::int,
    listed = coalesce((p ->> 'listed')::boolean, listed), show_growth = coalesce((p ->> 'showGrowth')::boolean, show_growth),
    member_status = v_status,
    status_changed_at = case when v_status <> member_status then now() else status_changed_at end,
    status_changed_by = case when v_status <> member_status then 'Kind changed by the member' else status_changed_by end,
    profile_completed_at = coalesce(profile_completed_at, now()), updated_at = now()
  where user_id = me.id returning * into b;
  return public.business_public_json(b, true) || jsonb_build_object('address', b.address, 'serves', b.serves, 'experienceYears', b.experience_years, 'memberStatus', b.member_status);
end $$;

-- ───────────────────────────── Profile pages ─────────────────────────────
create or replace function public.business_view(p_slug text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles; v_full boolean;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  select * into b from public.business_profiles where slug = lower(p_slug);
  if b.user_id is null or not ((b.listed and b.member_status = 'approved') or b.user_id = me.id or public.is_team()) then
    raise exception 'This business profile is not public.' using errcode = 'P0002';
  end if;
  v_full := b.user_id = me.id or public.is_team();
  return public.business_public_json(b, v_full)
         || jsonb_build_object('mine', b.user_id = me.id, 'work', public.business_work_json(b.user_id), 'offerings', public.business_offerings_json(b.user_id),
                               'serves', b.serves, 'experienceYears', b.experience_years)
         || case when v_full then jsonb_build_object('address', b.address, 'memberStatus', b.member_status, 'statusNote', b.status_note) else '{}'::jsonb end;
end $$;

create or replace function public.my_business() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  b := public.ensure_business(me.id);
  return public.business_public_json(b, true) || jsonb_build_object(
    'address', b.address, 'serves', b.serves, 'experienceYears', b.experience_years, 'memberStatus', b.member_status, 'statusNote', b.status_note,
    'work', public.business_work_json(me.id),
    'referredBy', (select public.business_name(me.referred_by) where me.referred_by is not null),
    'canClaimReferral', me.referred_by is null and me.created_at > now() - interval '14 days',
    'referrals', coalesce((select jsonb_agg(jsonb_build_object('name', public.business_name(p.id), 'joinedOn', p.created_at::date) order by p.created_at desc)
                           from (select * from public.profiles where referred_by = me.id order by created_at desc limit 100) p), '[]'::jsonb));
end $$;

create or replace function public.business_directory(p_q text default '', p_kind text default 'all') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_q text := '%' || lower(trim(coalesce(p_q, ''))) || '%';
begin
  perform public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  return coalesce((select jsonb_agg(x) from (
    select jsonb_build_object('slug', b.slug, 'name', b.display_name, 'businessType', b.business_type, 'industry', b.industry,
                              'city', b.city, 'tier', b.tier, 'verified', b.verified, 'joinedOn', b.joined_on, 'serves', b.serves,
                              'kind', case p.role when 'provider' then 'provider' else 'customer' end,
                              'growth', case when b.show_growth then (public.business_growth_json(b.user_id, false) - 'series') end) x
    from public.business_profiles b join public.profiles p on p.id = b.user_id and p.active and p.role in ('customer', 'provider')
    where b.listed and b.member_status = 'approved'
      and (p_q is null or trim(p_q) = '' or lower(b.display_name) like v_q or lower(b.industry) like v_q or lower(b.city) like v_q or lower(b.serves) like v_q)
      and (p_kind = 'all' or (p_kind = 'provider') = (p.role = 'provider'))
    order by b.verified desc, b.tier = 'strategic' desc, b.tier = 'growth' desc, b.display_name
    limit 120) s), '[]'::jsonb);
end $$;

-- ───────────────────────────── The team: approvals, requests, joining rules ─────────────────────────────
create or replace function public.admin_member_queue() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'members', coalesce((select jsonb_agg(x order by (x ->> 'joinedAt') desc) from (
       select jsonb_build_object('userId', b.user_id, 'slug', b.slug, 'name', b.display_name, 'person', p.full_name, 'email', p.email, 'phone', p.phone,
                                 'businessType', b.business_type, 'status', b.member_status, 'statusNote', b.status_note, 'city', b.city, 'address', b.address,
                                 'serves', b.serves, 'about', b.about, 'experienceYears', b.experience_years, 'joinedAt', p.created_at,
                                 'projects', (select count(*) from public.business_work w where w.user_id = b.user_id)) x
       from public.business_profiles b join public.profiles p on p.id = b.user_id
       where b.member_status <> 'approved' order by p.created_at desc limit 300) s), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(to_jsonb(r) - 'updated_at' order by r.created_at desc) from (
       select * from public.contact_requests order by status in ('new', 'contacted') desc, created_at desc limit 300) r), '[]'::jsonb),
    'settings', coalesce((select jsonb_object_agg(business_type, onboarding) from public.member_type_settings), '{}'::jsonb));
end $$;

create or replace function public.admin_set_member_status(p_user uuid, p_status text, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['staff', 'superadmin']);
  if p_status not in ('approved', 'pending', 'declined') then raise exception 'Unknown status.' using errcode = '22023'; end if;
  update public.business_profiles set member_status = p_status, status_note = left(trim(coalesce(p_note, '')), 600),
    status_changed_at = now(), status_changed_by = me.full_name, updated_at = now(),
    listed = case when p_status = 'approved' and member_status <> 'approved' then true else listed end
  where user_id = p_user returning * into b;
  if b.user_id is null then raise exception 'That member is not there any more.' using errcode = 'P0002'; end if;
  return jsonb_build_object('userId', b.user_id, 'status', b.member_status);
end $$;

create or replace function public.admin_set_contact_request(p_id uuid, p_status text, p_note text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; r public.contact_requests;
begin
  me := public.require_role(array['staff', 'superadmin']);
  if p_status not in ('new', 'contacted', 'approved', 'declined', 'done') then raise exception 'Unknown status.' using errcode = '22023'; end if;
  update public.contact_requests set status = p_status, team_note = coalesce(left(trim(p_note), 600), team_note), handled_by_name = me.full_name, updated_at = now()
  where id = p_id returning * into r;
  if r.id is null then raise exception 'That request is not there any more.' using errcode = 'P0002'; end if;
  -- Approving someone who already made an account approves the account too
  if r.kind = 'join' and p_status = 'approved' then
    update public.business_profiles b set member_status = 'approved', listed = true, status_changed_at = now(), status_changed_by = me.full_name, updated_at = now()
    from public.profiles p where p.id = b.user_id and lower(p.email) = lower(r.email) and b.business_type = r.business_type and b.member_status = 'pending';
  end if;
  return to_jsonb(r);
end $$;

create or replace function public.admin_set_member_onboarding(p_type text, p_onboarding text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['superadmin']);
  if not public.valid_business_type(p_type) then raise exception 'Unknown kind of member.' using errcode = '22023'; end if;
  if p_onboarding not in ('direct', 'approval', 'request') then raise exception 'Unknown way of joining.' using errcode = '22023'; end if;
  insert into public.member_type_settings (business_type, onboarding, updated_at, updated_by_name) values (p_type, p_onboarding, now(), me.full_name)
  on conflict (business_type) do update set onboarding = excluded.onboarding, updated_at = now(), updated_by_name = me.full_name;
  return coalesce((select jsonb_object_agg(business_type, onboarding) from public.member_type_settings), '{}'::jsonb);
end $$;

-- ───────────────────────────── Editable public pages: contact, learners, startups ─────────────────────────────
alter table public.page_content drop constraint if exists page_content_key_check;
alter table public.page_content add constraint page_content_key_check check (key in ('landing', 'home', 'grow', 'run', 'visibility', 'finance', 'contact', 'learner', 'startups'));

create or replace function public.admin_save_page_content(p_key text, p_content jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v jsonb := '{}'::jsonb; k text; t text; old jsonb;
begin
  me := public.require_role(array['superadmin']);
  if p_key not in ('landing', 'home', 'grow', 'run', 'visibility', 'finance', 'contact', 'learner', 'startups') then raise exception 'That page cannot be edited.' using errcode = '22023'; end if;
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
declare f text;
begin
  foreach f in array array['admin_member_queue()', 'admin_set_member_status(uuid,text,text)', 'admin_set_contact_request(uuid,text,text)',
                           'admin_set_member_onboarding(text,text)', 'save_my_business(jsonb)', 'my_access()', 'my_business()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  foreach f in array array['submit_contact_request(jsonb)'] loop
    execute format('revoke execute on function public.%s from public', f);
    execute format('grant execute on function public.%s to anon, authenticated', f);
  end loop;
  foreach f in array array['join_approved(text,text)', 'handle_new_user()'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  execute 'grant select on public.member_type_settings to anon, authenticated';
  execute 'grant select on public.contact_requests to authenticated';
end $$;

-- ════════════ Part 14: typed roles, past work with companies and machines, known companies, team onboarding ════════════

-- Part 14 (v0.12): role you type, past work with companies and machines, known companies, team onboarding.
-- * Registration asks for a role (typed, with search) instead of a list of kinds. The role keeps its own words;
--   the kind of member behind it is chosen by the role.
-- * Engineers, agencies, repair partners and hardware or solution providers say what work they have done: the job,
--   the company and the machines. The team can search that later ("who has worked on this machine?").
-- * A company whose email domain is on the known-company list is not asked to prove past work.
-- * Clients register by themselves again; system integrators, banks, NBFCs, insurers, big solution providers and
--   OEMs are onboarded by the Jaipur Technology team (their kinds are "request" by default).
-- * Public numbers include how members who share their growth have grown, only when enough of them do.
-- Safe to run again, on its own after Part 13 or as part of the full schema file.

alter table public.business_profiles add column if not exists role_title text not null default '';
alter table public.business_profiles drop constraint if exists business_profiles_role_title_check;
alter table public.business_profiles add constraint business_profiles_role_title_check check (char_length(role_title) <= 120);
alter table public.business_profiles add column if not exists known_brand text not null default '';
alter table public.business_profiles add column if not exists onboarded_by text not null default '';
alter table public.business_work add column if not exists machines text not null default '';
alter table public.business_work drop constraint if exists business_work_machines_check;
alter table public.business_work add constraint business_work_machines_check check (char_length(machines) <= 300);

-- Clients register by themselves; partners JTC approaches are onboarded by the team. Only rows the Superadmin
-- has never changed are moved to the new defaults.
update public.member_type_settings set onboarding = 'direct' where updated_by_name = '' and business_type in ('manufacturer', 'trader', 'service_company', 'startup', 'other') and onboarding <> 'direct';
update public.member_type_settings set onboarding = 'request' where updated_by_name = '' and business_type in ('system_house', 'org_finance', 'org_insurance', 'org_solution', 'oem') and onboarding <> 'request';

-- ───────────────────────────── Known companies ─────────────────────────────
create table if not exists public.known_company_domains (
  domain text primary key check (domain ~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$' and char_length(domain) <= 120),
  brand text not null check (char_length(brand) between 2 and 120),
  added_by_name text not null default '',
  created_at timestamptz not null default now()
);
insert into public.known_company_domains (domain, brand) values
  ('tatasteel.com', 'Tata Steel'), ('tatamotors.com', 'Tata Motors'), ('tatapower.com', 'Tata Power'), ('tcs.com', 'Tata Consultancy Services'), ('tata.com', 'Tata Group'),
  ('mahindra.com', 'Mahindra'), ('techmahindra.com', 'Tech Mahindra'), ('larsentoubro.com', 'Larsen & Toubro'), ('lntecc.com', 'L&T Construction'),
  ('ril.com', 'Reliance Industries'), ('jio.com', 'Jio'), ('adani.com', 'Adani Group'), ('adaniports.com', 'Adani Ports'), ('vedanta.co.in', 'Vedanta'),
  ('hindalco.com', 'Hindalco'), ('adityabirla.com', 'Aditya Birla Group'), ('ultratechcement.com', 'UltraTech Cement'), ('shreecement.com', 'Shree Cement'),
  ('ambujacement.com', 'Ambuja Cements'), ('acclimited.com', 'ACC'), ('jkcement.com', 'JK Cement'), ('jklakshmicement.com', 'JK Lakshmi Cement'),
  ('wondercement.com', 'Wonder Cement'), ('dalmiacement.com', 'Dalmia Cement'), ('jsw.in', 'JSW Group'), ('sail.co.in', 'Steel Authority of India'),
  ('ntpc.co.in', 'NTPC'), ('ongc.co.in', 'ONGC'), ('iocl.com', 'Indian Oil'), ('bharatpetroleum.in', 'Bharat Petroleum'), ('hpcl.in', 'HPCL'),
  ('bhel.in', 'BHEL'), ('gail.co.in', 'GAIL'), ('coalindia.in', 'Coal India'), ('marutisuzuki.com', 'Maruti Suzuki'), ('heromotocorp.com', 'Hero MotoCorp'),
  ('bajajauto.com', 'Bajaj Auto'), ('tvsmotor.com', 'TVS Motor'), ('ashokleyland.com', 'Ashok Leyland'), ('eichermotors.com', 'Eicher Motors'),
  ('boschindia.com', 'Bosch India'), ('bosch.com', 'Bosch'), ('siemens.com', 'Siemens'), ('abb.com', 'ABB'), ('schneider-electric.com', 'Schneider Electric'),
  ('rockwellautomation.com', 'Rockwell Automation'), ('honeywell.com', 'Honeywell'), ('emerson.com', 'Emerson'), ('ge.com', 'GE'), ('mitsubishielectric.com', 'Mitsubishi Electric'),
  ('hitachi.com', 'Hitachi'), ('havells.com', 'Havells'), ('polycab.com', 'Polycab'), ('godrej.com', 'Godrej'), ('itcportal.com', 'ITC'),
  ('hul.co.in', 'Hindustan Unilever'), ('infosys.com', 'Infosys'), ('wipro.com', 'Wipro'), ('hcltech.com', 'HCLTech'), ('microsoft.com', 'Microsoft'),
  ('google.com', 'Google'), ('meta.com', 'Meta'), ('fb.com', 'Meta'), ('amazon.com', 'Amazon'), ('apple.com', 'Apple'), ('ibm.com', 'IBM'),
  ('oracle.com', 'Oracle'), ('sap.com', 'SAP'), ('samsung.com', 'Samsung'), ('lge.com', 'LG'), ('cummins.com', 'Cummins'), ('caterpillar.com', 'Caterpillar'),
  ('jcb.com', 'JCB'), ('hdfcbank.com', 'HDFC Bank'), ('icicibank.com', 'ICICI Bank'), ('sbi.co.in', 'State Bank of India'), ('axisbank.com', 'Axis Bank'),
  ('kotak.com', 'Kotak Mahindra Bank'), ('bajajfinserv.in', 'Bajaj Finserv'), ('sidbi.in', 'SIDBI'), ('licindia.in', 'LIC'), ('relianceindustries.com', 'Reliance Industries')
on conflict (domain) do nothing;
alter table public.known_company_domains enable row level security;
drop policy if exists "team reads" on public.known_company_domains;
create policy "team reads" on public.known_company_domains for select using ((select public.is_team()));
revoke all on public.known_company_domains from anon;
revoke insert, update, delete, truncate on public.known_company_domains from authenticated;

create or replace function public.email_domain(p_email text) returns text
language sql immutable as $$
  select nullif(lower(split_part(trim(coalesce(p_email, '')), '@', 2)), '')
$$;

-- The brand behind an email, if its domain or a parent domain is on the list (mail.tatasteel.com → Tata Steel)
create or replace function public.known_brand_of(p_email text) returns text
language sql stable security definer set search_path = public as $$
  select k.brand from public.known_company_domains k
  where public.email_domain(p_email) is not null
    and (public.email_domain(p_email) = k.domain or public.email_domain(p_email) like '%.' || k.domain)
  order by char_length(k.domain) desc limit 1
$$;

-- The Register page asks this to decide which questions to show. It answers only for the email it is given.
create or replace function public.known_company(p_email text) returns text
language sql stable security definer set search_path = public as $$
  select public.known_brand_of(p_email)
$$;

create or replace function public.admin_save_known_domain(p_domain text, p_brand text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v_domain text := lower(trim(coalesce(p_domain, '')));
begin
  me := public.require_role(array['superadmin']);
  v_domain := regexp_replace(regexp_replace(v_domain, '^https?://', ''), '^(www\.|.*@)', '');
  v_domain := split_part(v_domain, '/', 1);
  if v_domain !~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$' then raise exception 'Enter a domain like tatasteel.com.' using errcode = '22023'; end if;
  if char_length(trim(coalesce(p_brand, ''))) < 2 then raise exception 'Enter the company name.' using errcode = '22023'; end if;
  if v_domain in ('gmail.com', 'yahoo.com', 'outlook.com', 'hotmail.com', 'rediffmail.com', 'icloud.com', 'proton.me', 'protonmail.com', 'live.com', 'yahoo.co.in') then
    raise exception 'That is a personal email service, not a company domain.' using errcode = '22023';
  end if;
  insert into public.known_company_domains (domain, brand, added_by_name) values (v_domain, left(trim(p_brand), 120), me.full_name)
  on conflict (domain) do update set brand = excluded.brand, added_by_name = me.full_name;
  return jsonb_build_object('domain', v_domain, 'brand', left(trim(p_brand), 120));
end $$;

create or replace function public.admin_delete_known_domain(p_domain text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['superadmin']);
  delete from public.known_company_domains where domain = lower(trim(p_domain));
  return found;
end $$;

-- ───────────────────────────── Past work ─────────────────────────────
create or replace function public.business_work_json(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'title', w.title, 'description', w.description, 'clientName', w.client_name,
                                               'machines', w.machines, 'year', w.year)
                            order by w.sort, w.year desc nulls last, w.created_at desc), '[]'::jsonb)
  from public.business_work w where w.user_id = p_user
$$;

-- p keys: id (to edit), title, description, clientName, machines, year
create or replace function public.save_my_work(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; w public.business_work; v_title text := left(trim(coalesce(p ->> 'title', '')), 120); v_year int;
begin
  me := public.require_role(array['customer', 'provider']);
  if char_length(v_title) < 3 then raise exception 'Give the work a title of at least 3 characters.' using errcode = '22023'; end if;
  begin v_year := nullif(p ->> 'year', '')::int; exception when others then raise exception 'Enter the year as four digits.' using errcode = '22023'; end;
  if v_year is not null and v_year not between 1950 and 2100 then raise exception 'Enter the year as four digits.' using errcode = '22023'; end if;
  if (select count(*) from public.business_work where user_id = me.id) >= 50 and nullif(p ->> 'id', '') is null then
    raise exception 'You can list up to 50 pieces of work.' using errcode = '22023';
  end if;
  if nullif(p ->> 'id', '') is null then
    insert into public.business_work (user_id, title, description, client_name, machines, year)
    values (me.id, v_title, left(trim(coalesce(p ->> 'description', '')), 600), left(trim(coalesce(p ->> 'clientName', '')), 120),
            left(trim(coalesce(p ->> 'machines', '')), 300), v_year)
    returning * into w;
  else
    update public.business_work set title = v_title, description = left(trim(coalesce(p ->> 'description', '')), 600),
      client_name = left(trim(coalesce(p ->> 'clientName', '')), 120), machines = left(trim(coalesce(p ->> 'machines', '')), 300), year = v_year
    where id = (p ->> 'id')::uuid and user_id = me.id returning * into w;
    if w.id is null then raise exception 'That entry is not there any more.' using errcode = 'P0002'; end if;
  end if;
  return public.business_work_json(me.id);
end $$;

-- The team finds members by what they have worked on: a machine, a company, a kind of job (every word must match)
create or replace function public.admin_search_experience(p_q text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_words text[];
begin
  perform public.require_role(array['staff', 'superadmin']);
  v_words := array(select w from regexp_split_to_table(lower(trim(coalesce(p_q, ''))), '\s+') w where char_length(w) >= 2 limit 6);
  if cardinality(v_words) = 0 then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(x order by (x ->> 'hits')::int desc, x ->> 'name') from (
    select jsonb_build_object('userId', b.user_id, 'slug', b.slug, 'name', b.display_name, 'businessType', b.business_type, 'role', b.role_title,
             'status', b.member_status, 'city', b.city, 'email', p.email, 'phone', p.phone, 'serves', b.serves,
             'hits', (select count(*) from public.business_work w where w.user_id = b.user_id
                        and (select bool_and(lower(w.title || ' ' || w.description || ' ' || w.client_name || ' ' || w.machines) like '%' || t || '%') from unnest(v_words) t)),
             'work', coalesce((select jsonb_agg(jsonb_build_object('title', w.title, 'clientName', w.client_name, 'machines', w.machines, 'year', w.year))
                               from public.business_work w where w.user_id = b.user_id
                                 and (select bool_and(lower(w.title || ' ' || w.description || ' ' || w.client_name || ' ' || w.machines) like '%' || t || '%') from unnest(v_words) t)), '[]'::jsonb)) x
    from public.business_profiles b join public.profiles p on p.id = b.user_id and p.active
    where (select bool_and(lower(b.display_name || ' ' || b.serves || ' ' || b.about || ' ' || b.role_title || ' ' ||
                                 coalesce((select string_agg(w.title || ' ' || w.description || ' ' || w.client_name || ' ' || w.machines, ' ') from public.business_work w where w.user_id = b.user_id), ''))
                           like '%' || t || '%') from unnest(v_words) t)
    limit 100) s), '[]'::jsonb);
end $$;

-- ───────────────────────────── Registration ─────────────────────────────
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_pillar text := new.raw_user_meta_data ->> 'pillar_interest'; v_type text := new.raw_user_meta_data ->> 'business_type'; b public.business_profiles;
        v_mode text; v_status text; v_exp int; w jsonb; v_year int; n int := 0;
begin
  insert into public.profiles (id, email, full_name, company, pillar_interest, phone)
  values (
    new.id,
    coalesce(new.email, ''),
    left(coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), split_part(coalesce(new.email, ''), '@', 1)), 120),
    left(coalesce(trim(new.raw_user_meta_data ->> 'company'), ''), 160),
    case when v_pillar in ('grow', 'run', 'visibility', 'finance') then v_pillar else 'run' end,
    left(trim(coalesce(new.raw_user_meta_data ->> 'phone', '')), 40)
  )
  on conflict (id) do nothing;
  if public.valid_business_type(v_type) then
    begin
      v_mode := public.onboarding_of(v_type);
      v_status := case when v_mode = 'direct' or public.join_approved(new.email, v_type) then 'approved' else 'pending' end;
      begin v_exp := nullif(new.raw_user_meta_data ->> 'experience_years', '')::int; exception when others then v_exp := null; end;
      if v_exp is not null and v_exp not between 0 and 80 then v_exp := null; end if;
      b := public.ensure_business(new.id);
      if b.user_id is not null then
        update public.business_profiles set business_type = v_type,
          role_title = left(trim(coalesce(new.raw_user_meta_data ->> 'role_title', '')), 120),
          about = left(trim(coalesce(new.raw_user_meta_data ->> 'about', '')), 1200),
          address = left(trim(coalesce(new.raw_user_meta_data ->> 'address', '')), 300),
          city = left(trim(coalesce(new.raw_user_meta_data ->> 'city', '')), 80),
          serves = left(trim(coalesce(new.raw_user_meta_data ->> 'serves', '')), 600),
          experience_years = v_exp,
          known_brand = coalesce(public.known_brand_of(new.email), ''),
          member_status = v_status, status_changed_at = now(), status_changed_by = case when v_status = 'approved' then 'Registration' else '' end,
          listed = v_status = 'approved' and listed,
          profile_completed_at = now(), updated_at = now()
        where user_id = new.id;
        -- Past work given at registration (at most 10)
        if jsonb_typeof(new.raw_user_meta_data -> 'work') = 'array' then
          for w in select value from jsonb_array_elements(new.raw_user_meta_data -> 'work') loop
            exit when n >= 10;
            if char_length(trim(coalesce(w ->> 'title', ''))) >= 3 then
              begin v_year := nullif(w ->> 'year', '')::int; exception when others then v_year := null; end;
              if v_year is not null and v_year not between 1950 and 2100 then v_year := null; end if;
              insert into public.business_work (user_id, title, description, client_name, machines, year, sort)
              values (new.id, left(trim(w ->> 'title'), 120), left(trim(coalesce(w ->> 'description', '')), 600), left(trim(coalesce(w ->> 'clientName', '')), 120),
                      left(trim(coalesce(w ->> 'machines', '')), 300), v_year, n);
              n := n + 1;
            end if;
          end loop;
        end if;
      end if;
    exception when others then null; -- the profile step at first login covers it
    end;
  end if;
  return new;
end $$;

-- Saving the profile keeps Part 13's joining rules and adds the role
create or replace function public.save_my_business(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles; v_name text := public.b2b_text(p, 'name', 160); v_type text; v_status text; v_exp int;
begin
  me := public.require_role(array['customer', 'provider']);
  b := public.ensure_business(me.id);
  if char_length(v_name) < 2 then raise exception 'Enter your business name.' using errcode = '22023'; end if;
  v_type := coalesce(nullif(p ->> 'businessType', ''), b.business_type);
  if not public.valid_business_type(v_type) then raise exception 'Pick a business type from the list.' using errcode = '22023'; end if;
  begin v_exp := nullif(p ->> 'experienceYears', '')::int; exception when others then raise exception 'Enter years of experience as a number.' using errcode = '22023'; end;
  if v_exp is not null and v_exp not between 0 and 80 then raise exception 'Enter years of experience as a number.' using errcode = '22023'; end if;
  v_status := b.member_status;
  if v_type <> b.business_type and me.role = 'customer' and b.member_status <> 'declined' then
    v_status := case when public.onboarding_of(v_type) = 'direct' or public.join_approved(me.email, v_type) then b.member_status else 'pending' end;
    if b.member_status = 'pending' and (public.onboarding_of(v_type) = 'direct' or public.join_approved(me.email, v_type)) then v_status := 'approved'; end if;
  end if;
  update public.business_profiles set
    display_name = v_name,
    business_type = v_type,
    role_title = case when p ? 'roleTitle' then public.b2b_text(p, 'roleTitle', 120) else role_title end,
    industry = public.b2b_text(p, 'industry', 80), city = public.b2b_text(p, 'city', 80), about = public.b2b_text(p, 'about', 1200),
    address = case when p ? 'address' then public.b2b_text(p, 'address', 300) else address end,
    serves = case when p ? 'serves' then public.b2b_text(p, 'serves', 600) else serves end,
    experience_years = case when p ? 'experienceYears' then v_exp else experience_years end,
    founded_year = nullif(p ->> 'foundedYear', '')::int, team_size = nullif(p ->> 'teamSize', '')::int,
    listed = coalesce((p ->> 'listed')::boolean, listed), show_growth = coalesce((p ->> 'showGrowth')::boolean, show_growth),
    member_status = v_status,
    status_changed_at = case when v_status <> member_status then now() else status_changed_at end,
    status_changed_by = case when v_status <> member_status then 'Kind changed by the member' else status_changed_by end,
    profile_completed_at = coalesce(profile_completed_at, now()), updated_at = now()
  where user_id = me.id returning * into b;
  return public.business_public_json(b, true) || jsonb_build_object('address', b.address, 'serves', b.serves, 'experienceYears', b.experience_years,
    'memberStatus', b.member_status, 'roleTitle', b.role_title);
end $$;

create or replace function public.business_view(p_slug text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles; v_full boolean;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  select * into b from public.business_profiles where slug = lower(p_slug);
  if b.user_id is null or not ((b.listed and b.member_status = 'approved') or b.user_id = me.id or public.is_team()) then
    raise exception 'This business profile is not public.' using errcode = 'P0002';
  end if;
  v_full := b.user_id = me.id or public.is_team();
  return public.business_public_json(b, v_full)
         || jsonb_build_object('mine', b.user_id = me.id, 'work', public.business_work_json(b.user_id), 'offerings', public.business_offerings_json(b.user_id),
                               'serves', b.serves, 'experienceYears', b.experience_years, 'roleTitle', b.role_title)
         || case when v_full then jsonb_build_object('address', b.address, 'memberStatus', b.member_status, 'statusNote', b.status_note,
                                                     'knownBrand', nullif(b.known_brand, ''), 'onboardedBy', nullif(b.onboarded_by, '')) else '{}'::jsonb end;
end $$;

create or replace function public.my_business() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  b := public.ensure_business(me.id);
  return public.business_public_json(b, true) || jsonb_build_object(
    'address', b.address, 'serves', b.serves, 'experienceYears', b.experience_years, 'memberStatus', b.member_status, 'statusNote', b.status_note,
    'roleTitle', b.role_title, 'knownBrand', nullif(b.known_brand, ''),
    'work', public.business_work_json(me.id),
    'referredBy', (select public.business_name(me.referred_by) where me.referred_by is not null),
    'canClaimReferral', me.referred_by is null and me.created_at > now() - interval '14 days',
    'referrals', coalesce((select jsonb_agg(jsonb_build_object('name', public.business_name(p.id), 'joinedOn', p.created_at::date) order by p.created_at desc)
                           from (select * from public.profiles where referred_by = me.id order by created_at desc limit 100) p), '[]'::jsonb));
end $$;

-- The team's queue also shows the role and who onboarded
create or replace function public.admin_member_queue() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'members', coalesce((select jsonb_agg(x order by (x ->> 'joinedAt') desc) from (
       select jsonb_build_object('userId', b.user_id, 'slug', b.slug, 'name', b.display_name, 'person', p.full_name, 'email', p.email, 'phone', p.phone,
                                 'businessType', b.business_type, 'role', b.role_title, 'knownBrand', nullif(b.known_brand, ''), 'status', b.member_status,
                                 'statusNote', b.status_note, 'city', b.city, 'address', b.address,
                                 'serves', b.serves, 'about', b.about, 'experienceYears', b.experience_years, 'joinedAt', p.created_at,
                                 'projects', (select count(*) from public.business_work w where w.user_id = b.user_id)) x
       from public.business_profiles b join public.profiles p on p.id = b.user_id
       where b.member_status <> 'approved' order by p.created_at desc limit 300) s), '[]'::jsonb),
    'onboarded', coalesce((select jsonb_agg(x order by (x ->> 'joinedAt') desc) from (
       select jsonb_build_object('userId', b.user_id, 'slug', b.slug, 'name', b.display_name, 'email', p.email, 'businessType', b.business_type,
                                 'role', b.role_title, 'onboardedBy', b.onboarded_by, 'joinedAt', p.created_at) x
       from public.business_profiles b join public.profiles p on p.id = b.user_id
       where b.onboarded_by <> '' order by p.created_at desc limit 100) s), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(to_jsonb(r) - 'updated_at' order by r.created_at desc) from (
       select * from public.contact_requests order by status in ('new', 'contacted') desc, created_at desc limit 300) r), '[]'::jsonb),
    'settings', coalesce((select jsonb_object_agg(business_type, onboarding) from public.member_type_settings), '{}'::jsonb),
    'domains', case when public.my_role() = 'superadmin' then coalesce((select jsonb_agg(jsonb_build_object('domain', domain, 'brand', brand) order by brand) from public.known_company_domains), '[]'::jsonb) end);
end $$;

-- ───────────────────────────── Public numbers: how members grow ─────────────────────────────
-- Growth is shown only from members who chose to share it, and only when at least 3 of them have two months or more
create or replace function public.public_ecosystem_stats() returns jsonb
language sql stable security definer set search_path = public as $$
  with d as (select status, market_rupees, buyer_price_rupees from public.deals where status in ('in_progress', 'quality_check', 'delivered', 'completed')),
       g as (select (public.business_growth_json(b.user_id, false) ->> 'revenuePct')::numeric pct
             from public.business_profiles b join public.profiles p on p.id = b.user_id and p.active
             where b.show_growth and b.member_status = 'approved'),
       gg as (select pct from g where pct is not null)
  select jsonb_build_object(
    'businesses', (select count(*) from public.profiles where active and role in ('customer', 'provider')),
    'partners', (select count(*) from public.profiles where active and role in ('provider', 'partner')),
    'dealsDone', (select count(*) from d where status in ('delivered', 'completed')),
    'qualityChecks', (select count(*) from public.deal_quality_checks where result = 'pass'),
    'avgSavingPct', (select round(avg(100.0 * (market_rupees - buyer_price_rupees) / market_rupees)) from d where market_rupees > buyer_price_rupees),
    'engineerVisits', (select count(*) from public.engineer_requests where status in ('visited', 'closed')),
    'problemsSolved', (select count(*) from public.business_problems where status = 'solved'),
    'growthMembers', case when (select count(*) from gg) >= 3 then (select count(*) from gg) end,
    'growingMembers', case when (select count(*) from gg) >= 3 then (select count(*) from gg where pct > 0) end,
    'medianGrowthPct', case when (select count(*) from gg) >= 3 then (select round(percentile_cont(0.5) within group (order by pct)) from gg) end)
$$;

do $$
declare f text;
begin
  foreach f in array array['admin_save_known_domain(text,text)', 'admin_delete_known_domain(text)', 'admin_search_experience(text)', 'save_my_work(jsonb)',
                           'save_my_business(jsonb)', 'my_business()', 'business_view(text)', 'admin_member_queue()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  execute 'revoke execute on function public.known_company(text) from public';
  execute 'grant execute on function public.known_company(text) to anon, authenticated';
  execute 'revoke execute on function public.public_ecosystem_stats() from public';
  execute 'grant execute on function public.public_ecosystem_stats() to anon, authenticated';
  foreach f in array array['known_brand_of(text)', 'business_work_json(uuid)', 'handle_new_user()'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  execute 'grant select on public.known_company_domains to authenticated';
end $$;

-- ════════════ Part 15: Buy, Rent or Enquiry per offering, and purchase and rent requests ════════════

-- Part 15 (v0.14, Rules R26): each offering is bought, rented or enquired about, as the Superadmin sets it.
-- Buying and renting are free for now: the request is recorded for the team like an enquiry, and the offering is added
-- to the member's dashboard straight away ("What you have"), each with its own page. No money is taken here.
-- Plant Monitoring is added to Run as the first offering to buy. Adds only; keeps all data.

alter table public.catalog_items add column if not exists buy_mode text not null default 'enquiry';
alter table public.catalog_items drop constraint if exists catalog_items_buy_mode_check;
alter table public.catalog_items add constraint catalog_items_buy_mode_check check (buy_mode in ('enquiry', 'buy', 'rent', 'buy_rent'));

alter table public.enquiries add column if not exists kind text not null default 'enquiry';
alter table public.enquiries drop constraint if exists enquiries_kind_check;
alter table public.enquiries add constraint enquiries_kind_check check (kind in ('enquiry', 'buy', 'rent'));
alter table public.enquiries add column if not exists plan_name text not null default '';
alter table public.enquiries drop constraint if exists enquiries_plan_name_check;
alter table public.enquiries add constraint enquiries_plan_name_check check (char_length(plan_name) <= 120);
alter table public.enquiries add column if not exists quantity int;
alter table public.enquiries drop constraint if exists enquiries_quantity_check;
alter table public.enquiries add constraint enquiries_quantity_check check (quantity is null or quantity between 1 and 100000);

-- What each member has bought or rented. Only the member and the Jaipur Technology team see it.
create table if not exists public.member_offerings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  item_id bigint references public.catalog_items (id) on delete set null,
  pillar text not null check (pillar in ('grow', 'run', 'visibility', 'finance')),
  item_key text not null,
  title text not null check (char_length(title) <= 120),
  icon text not null default 'apps',
  kind text not null check (kind in ('buy', 'rent')),
  plan_name text not null default '' check (char_length(plan_name) <= 120),
  quantity int not null default 1 check (quantity between 1 and 100000),
  status text not null default 'active' check (status in ('active', 'paused', 'ended')),
  request_id uuid references public.enquiries (id) on delete set null,
  request_ref text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists member_offerings_user_idx on public.member_offerings (user_id, created_at desc);
alter table public.member_offerings enable row level security;
drop policy if exists "own or team" on public.member_offerings;
create policy "own or team" on public.member_offerings for select using (user_id = (select auth.uid()) or (select public.is_team()));
revoke insert, update, delete, truncate on public.member_offerings from anon, authenticated;
revoke all on public.member_offerings from anon;

create or replace function public.member_offering_json(m public.member_offerings) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', m.id, 'pillar', m.pillar, 'key', m.item_key, 'title', m.title, 'icon', m.icon, 'kind', m.kind,
    'planName', nullif(m.plan_name, ''), 'quantity', m.quantity, 'status', m.status, 'requestRef', nullif(m.request_ref, ''), 'since', m.created_at,
    'body', c.body, 'details', coalesce(c.details, '{}'::jsonb), 'providerName', coalesce(c.provider_name, ''))
  from (select 1) x left join public.catalog_items c on c.id = m.item_id
$$;

-- What the signed-in member has, newest first
create or replace function public.my_offerings() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  return coalesce((select jsonb_agg(public.member_offering_json(m) order by m.created_at desc) from public.member_offerings m where m.user_id = me.id and m.status <> 'ended'), '[]'::jsonb);
end $$;

-- One of them, for its own page
create or replace function public.my_offering(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; m public.member_offerings;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into m from public.member_offerings where id = p_id and user_id = me.id;
  if m.id is null then raise exception 'This is not in your account.' using errcode = 'P0002'; end if;
  return public.member_offering_json(m);
end $$;

-- The Superadmin sets what members can do with an offering
create or replace function public.admin_set_offering_mode(p_id bigint, p_mode text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items;
begin
  me := public.require_role(array['superadmin']);
  if p_mode not in ('enquiry', 'buy', 'rent', 'buy_rent') then raise exception 'Pick Enquiry, Buy, Rent, or Buy or Rent.' using errcode = '22023'; end if;
  update public.catalog_items set buy_mode = p_mode, updated_at = now() where id = p_id returning * into c;
  if c.id is null then raise exception 'That offering is not there any more.' using errcode = 'P0002'; end if;
  return jsonb_build_object('id', c.id, 'buyMode', c.buy_mode);
end $$;

-- A member asks to buy or rent an offering. It reaches the Superadmin like an enquiry, with the plan and quantity.
create or replace function public.submit_offering_order(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items; e public.enquiries; v_kind text := coalesce(p ->> 'kind', ''); v_qty int;
        v_plan text := ''; v_aud text; v_company text; v_email text; m public.member_offerings;
begin
  me := public.require_role(array['customer', 'provider']);
  if v_kind not in ('buy', 'rent') then raise exception 'Choose Buy or Rent.' using errcode = '22023'; end if;
  select * into c from public.catalog_items where pillar = p ->> 'pillar' and title = p ->> 'item' and active;
  if c.id is null then raise exception 'That offering is not in the catalog.' using errcode = '22023'; end if;
  if not (c.buy_mode = v_kind or (c.buy_mode = 'buy_rent' and v_kind in ('buy', 'rent'))) then
    raise exception 'This offering is not available to %. Send an enquiry instead.', case v_kind when 'buy' then 'buy' else 'rent' end using errcode = '22023';
  end if;
  v_aud := public.my_audience();
  if v_aud is null then raise exception 'Your account is waiting for approval by the Jaipur Technology team.' using errcode = '42501'; end if;
  begin v_qty := coalesce(nullif(p ->> 'quantity', '')::int, 1); exception when others then raise exception 'Enter the quantity as a number.' using errcode = '22023'; end;
  if v_qty not between 1 and 100000 then raise exception 'Enter a quantity between 1 and 100000.' using errcode = '22023'; end if;
  if nullif(p ->> 'planId', '') is not null then
    begin
      select plan_name into v_plan from public.offering_plans where id = (p ->> 'planId')::uuid and item_id = c.id and audience = v_aud;
    exception when others then v_plan := null; end;
    if v_plan is null then raise exception 'That plan is not offered to your business.' using errcode = '22023'; end if;
  end if;
  v_company := left(coalesce(nullif(trim(p ->> 'company'), ''), me.company), 160);
  if coalesce(v_company, '') = '' then raise exception 'Enter your company name.' using errcode = '22023'; end if;
  v_email := lower(trim(coalesce(p ->> 'contactEmail', '')));
  if v_email <> '' and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Enter a valid work email.' using errcode = '22023'; end if;
  insert into public.enquiries (ref, user_id, pillar, item, item_group, company, contact_email, notes, kind, plan_name, quantity, history)
  values (
    public.next_ref(case v_kind when 'buy' then 'BUY' else 'RNT' end), me.id, c.pillar, c.title, c.item_group, v_company,
    left(coalesce(nullif(v_email, ''), me.email), 200), left(trim(coalesce(p ->> 'notes', '')), 2000), v_kind, coalesce(v_plan, ''), v_qty,
    jsonb_build_array(public.history_entry(me.full_name, 'customer', 'submitted',
      case v_kind when 'buy' then 'Purchase request' else 'Rent request' end || ' sent to Superadmin'))
  ) returning * into e;
  -- Free for now: it is theirs straight away
  insert into public.member_offerings (user_id, item_id, pillar, item_key, title, icon, kind, plan_name, quantity, request_id, request_ref)
  values (me.id, c.id, c.pillar, c.key, c.title, c.icon, v_kind, coalesce(v_plan, ''), v_qty, e.id, e.ref) returning * into m;
  return public.enquiry_json(e, false) || jsonb_build_object('memberOfferingId', m.id);
end $$;

-- Enquiries now say whether they are a purchase or rent request, with the plan and quantity
create or replace function public.enquiry_json(e public.enquiries, p_admin boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', e.id, 'type', 'enquiry', 'ref', e.ref, 'pillar', e.pillar, 'item', e.item, 'itemGroup', e.item_group,
    'company', e.company, 'contactEmail', e.contact_email, 'notes', e.notes, 'amountText', e.amount_text,
    'status', e.status, 'assignedTo', e.assigned_to, 'history', e.history,
    'createdAt', e.created_at, 'updatedAt', e.updated_at,
    'kind', e.kind, 'planName', nullif(e.plan_name, ''), 'quantity', e.quantity,
    'flow', e.pillar <> 'finance' and e.kind = 'enquiry',
    'briefComplete', coalesce((select (public.brief_json(b) ->> 'complete')::boolean from public.enquiry_briefs b where b.enquiry_id = e.id), false),
    'proposal', (select jsonb_build_object('id', p.id, 'version', p.version, 'status', p.status, 'priceText', p.price_text)
                 from public.enquiry_proposals p where p.enquiry_id = e.id and p.status <> 'withdrawn' order by p.version desc limit 1),
    'projectRef', (select pr.ref from public.enquiry_proposals p join public.projects pr on pr.id = p.project_id
                   where p.enquiry_id = e.id and p.status = 'accepted' limit 1)
  ) || case when p_admin then jsonb_build_object('adminNote', e.admin_note, 'user', public.user_json(e.user_id)) else '{}'::jsonb end
$$;

-- The first offering to buy: Plant Monitoring under Run (added once; the Superadmin can edit or switch it off)
insert into public.catalog_items (pillar, key, item_group, tag, icon, title, body, sort, active, audiences, details, buy_mode)
select 'run', 'plant-monitoring', 'ops', 'MONITORING', 'monitor_heart', 'Plant Monitoring',
  'See your machines and lines in one place: what is running, what has stopped, alerts, and what needs attention.',
  coalesce((select max(sort) from public.catalog_items where pillar = 'run'), 0) + 1, true,
  array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']::text[],
  jsonb_build_object(
    'intro', 'Plant Monitoring puts every machine and line on one screen, so you know at a glance what is running and what needs you.',
    'steps', jsonb_build_array('Buy it here. It is free for now', 'Open it from your dashboard', 'Jaipur Technology connects your machines', 'Watch status, alerts and requirements'),
    'benefits', jsonb_build_array('Every machine and line on one screen', 'Alerts when something stops', 'A list of what each line needs next')),
  'buy'
where not exists (select 1 from public.catalog_items where pillar = 'run' and (key = 'plant-monitoring' or title = 'Plant Monitoring'));

do $$
begin
  execute 'revoke execute on function public.my_offerings() from public, anon';
  execute 'grant execute on function public.my_offerings() to authenticated';
  execute 'revoke execute on function public.my_offering(uuid) from public, anon';
  execute 'grant execute on function public.my_offering(uuid) to authenticated';
  execute 'revoke execute on function public.member_offering_json(public.member_offerings) from public, anon, authenticated';
  execute 'grant select on public.member_offerings to authenticated';
  execute 'revoke execute on function public.admin_set_offering_mode(bigint,text) from public, anon';
  execute 'grant execute on function public.admin_set_offering_mode(bigint,text) to authenticated';
  execute 'revoke execute on function public.submit_offering_order(jsonb) from public, anon';
  execute 'grant execute on function public.submit_offering_order(jsonb) to authenticated';
end $$;

-- ════════════ Part 16: a demo video link per offering, Undo for a free purchase, and suppliers kept from members ════════════

-- Part 16 (v0.14.1, Rules R26): a demo video link per offering, and Undo for a member's free purchase. Adds only.

-- Offering details keep an optional demo video link (https only)
create or replace function public.clean_details(p jsonb) returns jsonb
language sql immutable as $$
  select jsonb_build_object(
    'intro', left(trim(coalesce(p ->> 'intro', '')), 2000),
    'steps', coalesce((select jsonb_agg(left(trim(x), 200) order by n) from jsonb_array_elements_text(case when jsonb_typeof(p -> 'steps') = 'array' then p -> 'steps' else '[]' end) with ordinality t(x, n)
                       where trim(x) <> '' and n <= 8), '[]'::jsonb),
    'benefits', coalesce((select jsonb_agg(left(trim(x), 200) order by n) from jsonb_array_elements_text(case when jsonb_typeof(p -> 'benefits') = 'array' then p -> 'benefits' else '[]' end) with ordinality t(x, n)
                          where trim(x) <> '' and n <= 8), '[]'::jsonb))
  || case when trim(coalesce(p ->> 'video', '')) ~ '^https://[^\s<>"'']{4,}$' and length(trim(p ->> 'video')) <= 400 then jsonb_build_object('video', trim(p ->> 'video')) else '{}'::jsonb end
$$;

-- A member takes back something they just got by mistake: it leaves their dashboard and its request is withdrawn
create or replace function public.end_my_offering(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; m public.member_offerings;
begin
  me := public.require_role(array['customer', 'provider']);
  update public.member_offerings set status = 'ended', updated_at = now() where id = p_id and user_id = me.id and status <> 'ended' returning * into m;
  if m.id is null then raise exception 'This is not in your account.' using errcode = 'P0002'; end if;
  update public.enquiries set status = 'withdrawn', updated_at = now(),
    history = history || jsonb_build_array(public.history_entry(me.full_name, 'customer', 'withdrawn', 'Taken back by the member'))
  where id = m.request_id and user_id = me.id and status = 'submitted';
  return jsonb_build_object('id', m.id, 'status', m.status);
end $$;

do $$
begin
  execute 'revoke execute on function public.end_my_offering(uuid) from public, anon';
  execute 'grant execute on function public.end_my_offering(uuid) to authenticated';
end $$;

-- Members don't see who supplies an offering (R26.9). The supplier stays stored and the team still sees it.
create or replace function public.member_offering_json(m public.member_offerings) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', m.id, 'pillar', m.pillar, 'key', m.item_key, 'title', m.title, 'icon', m.icon, 'kind', m.kind,
    'planName', nullif(m.plan_name, ''), 'quantity', m.quantity, 'status', m.status, 'requestRef', nullif(m.request_ref, ''), 'since', m.created_at,
    'body', c.body, 'details', coalesce(c.details, '{}'::jsonb))
  from (select 1) x left join public.catalog_items c on c.id = m.item_id
$$;

create or replace function public.market_listings(p_pillar text) returns jsonb
language sql stable security definer set search_path = public as $$
  with me as (select public.my_audience() aud, public.my_pillars() pillars)
  select coalesce(jsonb_agg(case when me.aud = 'team' then public.listing_json(l) else public.listing_json(l) - 'provider' end
    order by l.by_platform desc, l.created_at desc), '[]'::jsonb)
  from public.listings l, me
  where auth.uid() is not null
    and l.active and not l.hidden_by_admin and (l.by_platform or public.seller_approved(l.owner_id, l.kind))
    and (me.aud in ('team', 'bank') or me.aud = any (l.audiences))
    and (nullif(p_pillar, '') is null or (l.pillar = p_pillar and (me.aud = 'team' or p_pillar = any (me.pillars))))
$$;

-- ════════════ Part 17: confirm before buying, a price breakdown and an order summary per order ════════════

-- Part 17 (v0.14.2, Rules R27): Buy and Rent ask for confirmation first, with a price breakdown, and every order keeps
-- an order summary the member can open again. Buying is still free: the amount charged today is always ₹0. Adds only.

alter table public.member_offerings add column if not exists order_summary jsonb not null default '{}'::jsonb;
alter table public.member_offerings add column if not exists rental_months int check (rental_months between 1 and 60);
-- One active copy of an offering per member, so a double tap cannot make two orders
create unique index if not exists member_offerings_one_active on public.member_offerings (user_id, item_id) where status <> 'ended' and item_id is not null;

-- The price of one order from the stored plan. No plan, no price: priceSet false and every amount null.
create or replace function public.order_breakdown(pl public.offering_plans, p_qty int, p_kind text, p_months int) returns jsonb
language sql stable set search_path = public as $$
  with x as (
    select pl.id is not null as priced,
      case when p_kind <> 'rent' or pl.billing = 'one_time' then 1
           when pl.billing = 'monthly' then p_months
           when pl.billing = 'quarterly' then ceil(p_months / 3.0)::int
           when pl.billing = 'half_yearly' then ceil(p_months / 6.0)::int
           else ceil(p_months / 12.0)::int end as periods)
  select case when not x.priced then jsonb_build_object('priceSet', false, 'chargedToday', 0)
  else jsonb_build_object('priceSet', true, 'planId', pl.id, 'planName', pl.plan_name, 'billing', pl.billing, 'gstPct', pl.gst_pct,
    'periods', x.periods, 'unitBase', pl.base_rupees, 'unitGst', pl.gst_rupees,
    'price', round(pl.base_rupees * p_qty * x.periods, 2),
    'setupFee', round(coalesce(pl.setup_fee_rupees, 0), 2),
    'gst', round(pl.gst_rupees * p_qty * x.periods + coalesce(pl.setup_fee_rupees, 0) * pl.gst_pct / 100, 2),
    'total', round(pl.total_rupees * p_qty * x.periods + coalesce(pl.setup_fee_rupees, 0) * (100 + pl.gst_pct) / 100, 2),
    'minMonths', pl.min_months, 'chargedToday', 0) end
  from x
$$;

-- What the confirm window shows: the member's own plans for the offering, the breakdown for their choice,
-- and whether it is already on their account
create or replace function public.offering_quote(p jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items; v_aud text; pl public.offering_plans; v_qty int; v_months int; v_kind text := coalesce(p ->> 'kind', 'buy');
begin
  me := public.require_role(array['customer', 'provider']);
  select * into c from public.catalog_items where pillar = p ->> 'pillar' and title = p ->> 'item' and active;
  if c.id is null then raise exception 'That offering is not in the catalog.' using errcode = '22023'; end if;
  v_aud := public.my_audience();
  if v_aud is null then raise exception 'Your account is waiting for approval by the Jaipur Technology team.' using errcode = '42501'; end if;
  v_qty := greatest(1, least(100000, coalesce(nullif(p ->> 'quantity', '')::int, 1)));
  v_months := greatest(1, least(60, coalesce(nullif(p ->> 'months', '')::int, 1)));
  if nullif(p ->> 'planId', '') is not null then
    select * into pl from public.offering_plans where id = (p ->> 'planId')::uuid and item_id = c.id and audience = v_aud and active;
  end if;
  if pl.id is null then
    select * into pl from public.offering_plans where item_id = c.id and audience = v_aud and active order by total_rupees, sort limit 1;
  end if;
  return jsonb_build_object(
    'item', c.title, 'icon', c.icon, 'body', c.body, 'includes', coalesce(c.details -> 'benefits', '[]'::jsonb), 'kind', v_kind,
    'quantity', v_qty, 'months', v_months,
    'plans', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', o.plan_name, 'total', o.total_rupees, 'billing', o.billing) order by o.total_rupees, o.sort)
                       from public.offering_plans o where o.item_id = c.id and o.audience = v_aud and o.active), '[]'::jsonb),
    'breakdown', public.order_breakdown(pl, v_qty, v_kind, v_months),
    'ownedId', (select m.id from public.member_offerings m where m.user_id = me.id and m.item_id = c.id and m.status <> 'ended' limit 1));
end $$;

-- Confirm purchase: the order is made only here. Same checks as before, plus one active copy per member,
-- the rental period, and an order summary kept with the order.
create or replace function public.submit_offering_order(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items; e public.enquiries; v_kind text := coalesce(p ->> 'kind', ''); v_qty int; v_months int;
        pl public.offering_plans; v_aud text; v_company text; v_email text; m public.member_offerings; v_sum jsonb;
begin
  me := public.require_role(array['customer', 'provider']);
  if v_kind not in ('buy', 'rent') then raise exception 'Choose Buy or Rent.' using errcode = '22023'; end if;
  select * into c from public.catalog_items where pillar = p ->> 'pillar' and title = p ->> 'item' and active;
  if c.id is null then raise exception 'That offering is not in the catalog.' using errcode = '22023'; end if;
  if not (c.buy_mode = v_kind or (c.buy_mode = 'buy_rent' and v_kind in ('buy', 'rent'))) then
    raise exception 'This offering is not available to %. Send an enquiry instead.', case v_kind when 'buy' then 'buy' else 'rent' end using errcode = '22023';
  end if;
  v_aud := public.my_audience();
  if v_aud is null then raise exception 'Your account is waiting for approval by the Jaipur Technology team.' using errcode = '42501'; end if;
  if exists (select 1 from public.member_offerings where user_id = me.id and item_id = c.id and status <> 'ended') then
    raise exception '% is already on your account.', c.title using errcode = '23505';
  end if;
  begin v_qty := coalesce(nullif(p ->> 'quantity', '')::int, 1); exception when others then raise exception 'Enter the quantity as a number.' using errcode = '22023'; end;
  if v_qty not between 1 and 100000 then raise exception 'Enter a quantity between 1 and 100000.' using errcode = '22023'; end if;
  v_months := null;
  if v_kind = 'rent' then
    begin v_months := coalesce(nullif(p ->> 'months', '')::int, 1); exception when others then raise exception 'Choose how many months to rent it for.' using errcode = '22023'; end;
    if v_months not between 1 and 60 then raise exception 'Choose a rental period between 1 and 60 months.' using errcode = '22023'; end if;
  end if;
  if nullif(p ->> 'planId', '') is not null then
    begin
      select * into pl from public.offering_plans where id = (p ->> 'planId')::uuid and item_id = c.id and audience = v_aud and active;
    exception when others then pl := null; end;
    if pl.id is null then raise exception 'That plan is not offered to your business.' using errcode = '22023'; end if;
  else
    select * into pl from public.offering_plans where item_id = c.id and audience = v_aud and active order by total_rupees, sort limit 1;
  end if;
  if v_kind = 'rent' and pl.id is not null and pl.min_months is not null and v_months < pl.min_months then
    raise exception 'This plan is rented for at least % months.', pl.min_months using errcode = '22023';
  end if;
  v_company := left(coalesce(nullif(trim(p ->> 'company'), ''), me.company), 160);
  if coalesce(v_company, '') = '' then raise exception 'Enter your company name.' using errcode = '22023'; end if;
  v_email := lower(trim(coalesce(p ->> 'contactEmail', '')));
  if v_email <> '' and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Enter a valid work email.' using errcode = '22023'; end if;
  insert into public.enquiries (ref, user_id, pillar, item, item_group, company, contact_email, notes, kind, plan_name, quantity, history)
  values (
    public.next_ref(case v_kind when 'buy' then 'BUY' else 'RNT' end), me.id, c.pillar, c.title, c.item_group, v_company,
    left(coalesce(nullif(v_email, ''), me.email), 200),
    left(trim(concat_ws(' ', case when v_months is not null then 'Rental period: ' || v_months || ' months.' end, nullif(trim(coalesce(p ->> 'notes', '')), ''))), 2000),
    v_kind, coalesce(pl.plan_name, ''), v_qty,
    jsonb_build_array(public.history_entry(me.full_name, 'customer', 'submitted',
      case v_kind when 'buy' then 'Purchase confirmed by the member' else 'Rent confirmed by the member' end))
  ) returning * into e;
  v_sum := public.order_breakdown(pl, v_qty, v_kind, coalesce(v_months, 1)) || jsonb_build_object(
    'orderNo', e.ref, 'date', e.created_at, 'kind', v_kind, 'item', c.title, 'pillar', c.pillar,
    'includes', coalesce(c.details -> 'benefits', '[]'::jsonb), 'quantity', v_qty, 'months', v_months,
    'buyer', jsonb_build_object('name', me.full_name, 'company', v_company, 'email', left(coalesce(nullif(v_email, ''), me.email), 200)));
  begin
    insert into public.member_offerings (user_id, item_id, pillar, item_key, title, icon, kind, plan_name, quantity, request_id, request_ref, order_summary, rental_months)
    values (me.id, c.id, c.pillar, c.key, c.title, c.icon, v_kind, coalesce(pl.plan_name, ''), v_qty, e.id, e.ref, v_sum, v_months) returning * into m;
  exception when unique_violation then
    raise exception '% is already on your account.', c.title using errcode = '23505';
  end;
  return public.enquiry_json(e, false) || jsonb_build_object('memberOfferingId', m.id, 'order', v_sum);
end $$;

-- The member's item and the team's request both carry the order summary
create or replace function public.member_offering_json(m public.member_offerings) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', m.id, 'pillar', m.pillar, 'key', m.item_key, 'title', m.title, 'icon', m.icon, 'kind', m.kind,
    'planName', nullif(m.plan_name, ''), 'quantity', m.quantity, 'status', m.status, 'requestRef', nullif(m.request_ref, ''), 'since', m.created_at,
    'months', m.rental_months, 'order', nullif(m.order_summary, '{}'::jsonb),
    'body', c.body, 'details', coalesce(c.details, '{}'::jsonb))
  from (select 1) x left join public.catalog_items c on c.id = m.item_id
$$;

create or replace function public.enquiry_json(e public.enquiries, p_admin boolean) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', e.id, 'type', 'enquiry', 'ref', e.ref, 'pillar', e.pillar, 'item', e.item, 'itemGroup', e.item_group,
    'company', e.company, 'contactEmail', e.contact_email, 'notes', e.notes, 'amountText', e.amount_text,
    'status', e.status, 'assignedTo', e.assigned_to, 'history', e.history,
    'createdAt', e.created_at, 'updatedAt', e.updated_at,
    'kind', e.kind, 'planName', nullif(e.plan_name, ''), 'quantity', e.quantity,
    'flow', e.pillar <> 'finance' and e.kind = 'enquiry',
    'briefComplete', coalesce((select (public.brief_json(b) ->> 'complete')::boolean from public.enquiry_briefs b where b.enquiry_id = e.id), false),
    'proposal', (select jsonb_build_object('id', p.id, 'version', p.version, 'status', p.status, 'priceText', p.price_text)
                 from public.enquiry_proposals p where p.enquiry_id = e.id and p.status <> 'withdrawn' order by p.version desc limit 1),
    'projectRef', (select pr.ref from public.enquiry_proposals p join public.projects pr on pr.id = p.project_id
                   where p.enquiry_id = e.id and p.status = 'accepted' limit 1),
    'order', (select nullif(m.order_summary, '{}'::jsonb) from public.member_offerings m where m.request_id = e.id limit 1),
    'memberOfferingId', (select m.id from public.member_offerings m where m.request_id = e.id and m.user_id = e.user_id limit 1)
  ) || case when p_admin then jsonb_build_object('adminNote', e.admin_note, 'user', public.user_json(e.user_id)) else '{}'::jsonb end
$$;

do $$
begin
  execute 'revoke execute on function public.offering_quote(jsonb) from public, anon';
  execute 'grant execute on function public.offering_quote(jsonb) to authenticated';
  execute 'revoke execute on function public.order_breakdown(public.offering_plans, int, text, int) from public, anon, authenticated';
end $$;

-- ════════════ Part 18: Tallyforge under Run: the member connects their own account and sees its reports ════════════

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

-- ════════════ Part 19: a cart: add offerings and confirm them together ════════════

-- Part 19 (v0.16, Rules R30): a cart. Members add offerings they can buy or rent, change the plan, quantity and rental
-- period there, and confirm them together in one go. Each item still becomes its own order (BUY- or RNT-, with its own
-- order summary), and the whole cart gets one cart order number (CRT-) with a combined summary. Buying is still free:
-- ₹0 is charged. Enquiry-only items cannot go in the cart, and neither can items already on the account. Adds only.

create table if not exists public.cart_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  item_id bigint not null references public.catalog_items (id) on delete cascade,
  kind text not null default 'buy' check (kind in ('buy', 'rent')),
  plan_id uuid references public.offering_plans (id) on delete set null,
  quantity int not null default 1 check (quantity between 1 and 100000),
  months int check (months between 1 and 60),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique (user_id, item_id)
);
create index if not exists cart_items_user_idx on public.cart_items (user_id, created_at);
alter table public.cart_items enable row level security;
revoke all on public.cart_items from anon, authenticated;

-- One line of the cart as the member sees it: the item, its plans, the price for their choice, and whether it can be
-- ordered now (ready), is already on their account (owned), or can no longer be bought (unavailable)
create or replace function public.cart_line_json(ci public.cart_items, p_aud text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.catalog_items; pl public.offering_plans; v_owned uuid; v_state text := 'ready'; v_note text;
begin
  select * into c from public.catalog_items where id = ci.item_id;
  select m.id into v_owned from public.member_offerings m where m.user_id = ci.user_id and m.item_id = ci.item_id and m.status <> 'ended' limit 1;
  if ci.plan_id is not null then
    select * into pl from public.offering_plans where id = ci.plan_id and item_id = c.id and audience = p_aud and active;
  end if;
  if pl.id is null then
    select * into pl from public.offering_plans where item_id = c.id and audience = p_aud and active order by total_rupees, sort limit 1;
  end if;
  if v_owned is not null then v_state := 'owned'; v_note := 'Already on your account';
  elsif not c.active or p_aud is null or not (p_aud = any (c.audiences)) then v_state := 'unavailable'; v_note := 'No longer offered to your business';
  elsif not (c.buy_mode = ci.kind or (c.buy_mode = 'buy_rent' and ci.kind in ('buy', 'rent'))) then
    v_state := 'unavailable'; v_note := case when c.buy_mode = 'enquiry' then 'Now by enquiry only' when c.buy_mode = 'rent' then 'Now for rent only' else 'Now to buy only' end;
  end if;
  return jsonb_build_object('itemId', c.id, 'pillar', c.pillar, 'key', c.key, 'title', c.title, 'icon', c.icon, 'body', c.body,
    'kind', ci.kind, 'buyMode', c.buy_mode, 'planId', pl.id, 'quantity', ci.quantity, 'months', ci.months, 'addedAt', ci.created_at,
    'state', v_state, 'note', v_note, 'ownedId', v_owned,
    'plans', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', o.plan_name, 'total', o.total_rupees, 'billing', o.billing) order by o.total_rupees, o.sort)
                       from public.offering_plans o where o.item_id = c.id and o.audience = p_aud and o.active), '[]'::jsonb),
    'breakdown', public.order_breakdown(pl, ci.quantity, ci.kind, coalesce(ci.months, 1)));
end $$;

-- The member's cart, with totals for the lines that can be ordered now
create or replace function public.my_cart() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; v_aud text; v_lines jsonb;
begin
  me := public.require_role(array['customer', 'provider']);
  v_aud := public.my_audience();
  select coalesce(jsonb_agg(public.cart_line_json(ci, v_aud) order by ci.created_at), '[]'::jsonb) into v_lines
    from public.cart_items ci where ci.user_id = me.id;
  return jsonb_build_object('lines', v_lines, 'count', jsonb_array_length(v_lines),
    'ready', (select count(*) from jsonb_array_elements(v_lines) l where l ->> 'state' = 'ready'),
    'totals', (select jsonb_build_object(
        'priced', count(*) filter (where (l -> 'breakdown' ->> 'priceSet')::boolean),
        'unpriced', count(*) filter (where not (l -> 'breakdown' ->> 'priceSet')::boolean),
        'price', coalesce(sum((l -> 'breakdown' ->> 'price')::numeric + (l -> 'breakdown' ->> 'setupFee')::numeric), 0),
        'gst', coalesce(sum((l -> 'breakdown' ->> 'gst')::numeric), 0),
        'total', coalesce(sum((l -> 'breakdown' ->> 'total')::numeric), 0),
        'chargedToday', 0)
      from jsonb_array_elements(v_lines) l where l ->> 'state' = 'ready'),
    'owned', coalesce((select jsonb_agg(distinct m.item_id) from public.member_offerings m where m.user_id = me.id and m.status <> 'ended' and m.item_id is not null), '[]'::jsonb),
    'awaitingApproval', v_aud is null);
end $$;

-- Add an item, or change a line: {pillar, item} or {itemId}, with kind, planId, quantity, months; {remove: true} takes it out
create or replace function public.cart_set(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items; v_aud text; ci public.cart_items; pl public.offering_plans;
        v_kind text; v_qty int; v_months int; v_plan uuid;
begin
  me := public.require_role(array['customer', 'provider']);
  begin
    if nullif(p ->> 'itemId', '') is not null then select * into c from public.catalog_items where id = (p ->> 'itemId')::bigint;
    else select * into c from public.catalog_items where pillar = p ->> 'pillar' and title = p ->> 'item'; end if;
  exception when others then c := null; end;
  if c.id is null then raise exception 'That offering is not in the catalog.' using errcode = '22023'; end if;
  select * into ci from public.cart_items where user_id = me.id and item_id = c.id;
  if coalesce((p ->> 'remove')::boolean, false) then
    delete from public.cart_items where id = ci.id;
    return public.my_cart();
  end if;

  v_aud := public.my_audience();
  if v_aud is null then raise exception 'Your account is waiting for approval by the Jaipur Technology team.' using errcode = '42501'; end if;
  if not c.active or not (v_aud = any (c.audiences)) then raise exception 'That offering is not in the catalog.' using errcode = '22023'; end if;
  v_kind := coalesce(nullif(p ->> 'kind', ''), ci.kind, case when c.buy_mode = 'rent' then 'rent' else 'buy' end);
  if not (c.buy_mode = v_kind or (c.buy_mode = 'buy_rent' and v_kind in ('buy', 'rent'))) then
    raise exception '% can’t go in the cart. Send an enquiry instead.', c.title using errcode = '22023';
  end if;
  if exists (select 1 from public.member_offerings where user_id = me.id and item_id = c.id and status <> 'ended') then
    raise exception '% is already on your account.', c.title using errcode = '23505';
  end if;
  if ci.id is null and (select count(*) from public.cart_items where user_id = me.id) >= 30 then
    raise exception 'Your cart holds 30 items at most. Confirm or remove some first.' using errcode = '22023';
  end if;
  begin v_qty := coalesce(nullif(p ->> 'quantity', '')::int, ci.quantity, 1); exception when others then raise exception 'Enter the quantity as a number.' using errcode = '22023'; end;
  if v_qty not between 1 and 100000 then raise exception 'Enter a quantity between 1 and 100000.' using errcode = '22023'; end if;
  v_plan := ci.plan_id;
  if nullif(p ->> 'planId', '') is not null then
    begin select * into pl from public.offering_plans where id = (p ->> 'planId')::uuid and item_id = c.id and audience = v_aud and active;
    exception when others then pl := null; end;
    if pl.id is null then raise exception 'That plan is not offered to your business.' using errcode = '22023'; end if;
    v_plan := pl.id;
  else
    select * into pl from public.offering_plans where id = v_plan;
    if pl.id is null then select * into pl from public.offering_plans where item_id = c.id and audience = v_aud and active order by total_rupees, sort limit 1; end if;
  end if;
  v_months := null;
  if v_kind = 'rent' then
    begin v_months := coalesce(nullif(p ->> 'months', '')::int, ci.months, pl.min_months, 1); exception when others then raise exception 'Choose how many months to rent it for.' using errcode = '22023'; end;
    if v_months not between 1 and 60 then raise exception 'Choose a rental period between 1 and 60 months.' using errcode = '22023'; end if;
    if pl.id is not null and pl.min_months is not null and v_months < pl.min_months then v_months := pl.min_months; end if;
  end if;
  insert into public.cart_items (user_id, item_id, kind, plan_id, quantity, months) values (me.id, c.id, v_kind, v_plan, v_qty, v_months)
  on conflict (user_id, item_id) do update set kind = excluded.kind, plan_id = excluded.plan_id, quantity = excluded.quantity, months = excluded.months, updated_at = now();
  return public.my_cart();
end $$;

-- Confirm the cart: every line that can be ordered becomes its own order, all in one go. If any of them fails,
-- nothing is ordered. Lines that can't be ordered (already owned, no longer sold) stay in the cart with their note.
create or replace function public.cart_checkout(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v_aud text; v_ref text; ci public.cart_items; l jsonb; r jsonb; v_n int; v_i int := 0; v_orders jsonb := '[]'::jsonb;
        v_expected int;
begin
  me := public.require_role(array['customer', 'provider']);
  v_aud := public.my_audience();
  if v_aud is null then raise exception 'Your account is waiting for approval by the Jaipur Technology team.' using errcode = '42501'; end if;
  -- Lock the member's cart so a second tap waits and then finds it empty
  perform 1 from public.cart_items where user_id = me.id for update;
  select count(*) into v_n from public.cart_items x where x.user_id = me.id and public.cart_line_json(x, v_aud) ->> 'state' = 'ready';
  if v_n = 0 then raise exception 'There is nothing in your cart to order.' using errcode = '22023'; end if;
  -- The page says how many items it showed; if that changed meanwhile, ask the member to look again
  v_expected := nullif(p ->> 'expected', '')::int;
  if v_expected is not null and v_expected <> v_n then raise exception 'Your cart changed. Check it again before confirming.' using errcode = '40001'; end if;
  v_ref := public.next_ref('CRT');
  for ci in select * from public.cart_items where user_id = me.id order by created_at loop
    l := public.cart_line_json(ci, v_aud);
    continue when l ->> 'state' <> 'ready';
    v_i := v_i + 1;
    begin
      r := public.submit_offering_order(jsonb_build_object('pillar', l ->> 'pillar', 'item', l ->> 'title', 'kind', ci.kind,
        'planId', l ->> 'planId', 'quantity', ci.quantity, 'months', ci.months, 'company', p ->> 'company', 'contactEmail', p ->> 'contactEmail',
        'notes', format('Cart order %s (item %s of %s).', v_ref, v_i, v_n)));
    exception when others then
      raise exception '%: %. Nothing was ordered.', l ->> 'title', sqlerrm using errcode = '22023';
    end;
    update public.member_offerings set order_summary = order_summary || jsonb_build_object('cart', jsonb_build_object('ref', v_ref, 'position', v_i, 'count', v_n))
      where id = (r ->> 'memberOfferingId')::uuid;
    delete from public.cart_items where id = ci.id;
    v_orders := v_orders || jsonb_build_object('ref', r ->> 'ref', 'memberOfferingId', r ->> 'memberOfferingId', 'item', l ->> 'title', 'kind', ci.kind,
      'total', r -> 'order' -> 'total', 'priceSet', r -> 'order' -> 'priceSet');
  end loop;
  return jsonb_build_object('ref', v_ref, 'orders', v_orders, 'cart', public.my_cart());
end $$;

-- The combined summary of one cart order, for the member who placed it (or the team)
create or replace function public.my_cart_order(p_ref text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; v_items jsonb; v_owner uuid;
begin
  me := public.require_role(array['customer', 'provider', 'staff', 'superadmin']);
  select m.user_id into v_owner from public.member_offerings m where m.order_summary -> 'cart' ->> 'ref' = p_ref limit 1;
  if v_owner is null or (v_owner <> me.id and me.role not in ('staff', 'superadmin')) then
    raise exception 'This order is not in your account.' using errcode = 'P0002';
  end if;
  select jsonb_agg(m.order_summary || jsonb_build_object('memberOfferingId', m.id) order by (m.order_summary -> 'cart' ->> 'position')::int) into v_items
    from public.member_offerings m where m.user_id = v_owner and m.order_summary -> 'cart' ->> 'ref' = p_ref;
  return jsonb_build_object('ref', p_ref, 'date', v_items -> 0 -> 'date', 'buyer', v_items -> 0 -> 'buyer', 'items', v_items,
    'totals', (select jsonb_build_object(
        'priced', count(*) filter (where (i ->> 'priceSet')::boolean), 'unpriced', count(*) filter (where not (i ->> 'priceSet')::boolean),
        'price', coalesce(sum((i ->> 'price')::numeric + coalesce((i ->> 'setupFee')::numeric, 0)), 0),
        'gst', coalesce(sum((i ->> 'gst')::numeric), 0), 'total', coalesce(sum((i ->> 'total')::numeric), 0), 'chargedToday', 0)
      from jsonb_array_elements(v_items) i));
end $$;

do $$
declare f text;
begin
  execute 'revoke execute on function public.cart_line_json(public.cart_items, text) from public, anon, authenticated';
  foreach f in array array['my_cart()', 'cart_set(jsonb)', 'cart_checkout(jsonb)', 'my_cart_order(text)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ════════════ Part 20: starter apps, pictures and video for offerings, prices by users and data ════════════

-- Part 20 (v0.17, Rules R31 to R33): Vikram Sir's list of 29 Dec.
-- 1. Starter apps: the Superadmin marks offerings that every new member gets as soon as their account is approved,
--    so their dashboard is not blank. Only new approvals get them; nobody's existing account is changed.
-- 2. Pictures and a short working video are uploaded and kept with each offering (Supabase Storage, offering-media).
-- 3. A plan can be priced by the number of users and by data: a price per extra user and per extra GB, each with an
--    allowance included. Left empty, a plan is priced as before. No rates are filled in here. Adds only.

-- 1. Starter apps ------------------------------------------------------------------------------------------------
alter table public.catalog_items add column if not exists starter boolean not null default false;

-- Give a member the starter apps offered to their kind of business that they don't have yet. Free, like buying now.
create or replace function public.grant_starter_apps(p_user uuid) returns int
language plpgsql security definer set search_path = public as $$
declare b public.business_profiles; pr public.profiles; v_aud text; c public.catalog_items; n int := 0; k int;
begin
  select * into b from public.business_profiles where user_id = p_user;
  select * into pr from public.profiles where id = p_user;
  if b.user_id is null or b.member_status <> 'approved' or pr.role not in ('customer', 'provider') then return 0; end if;
  v_aud := public.audience_of_type(b.business_type);
  for c in select * from public.catalog_items where starter and active and v_aud = any (audiences) order by pillar, sort loop
    continue when exists (select 1 from public.member_offerings where user_id = p_user and item_id = c.id and status <> 'ended');
    insert into public.member_offerings (user_id, item_id, pillar, item_key, title, icon, kind, plan_name, quantity, order_summary)
    values (p_user, c.id, c.pillar, c.key, c.title, c.icon, 'buy', '', 1, jsonb_build_object(
      'starter', true, 'date', now(), 'kind', 'buy', 'item', c.title, 'pillar', c.pillar, 'includes', coalesce(c.details -> 'benefits', '[]'::jsonb),
      'quantity', 1, 'priceSet', false, 'chargedToday', 0,
      'buyer', jsonb_build_object('name', pr.full_name, 'company', coalesce(nullif(pr.company, ''), b.display_name), 'email', pr.email)))
    on conflict do nothing;
    get diagnostics k = row_count; n := n + k;
  end loop;
  return n;
end $$;

-- When a member's account is approved (at registration for direct types, or later by the team), the starter apps arrive
create or replace function public.starter_apps_on_approval() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.member_status = 'approved' and (tg_op = 'INSERT' or old.member_status is distinct from 'approved') then
    perform public.grant_starter_apps(new.user_id);
  end if;
  return new;
end $$;
drop trigger if exists business_profiles_starter_apps on public.business_profiles;
create trigger business_profiles_starter_apps after insert or update of member_status on public.business_profiles
  for each row execute function public.starter_apps_on_approval();

create or replace function public.admin_set_offering_starter(p_id bigint, p_on boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.catalog_items;
begin
  perform public.require_role(array['superadmin']);
  update public.catalog_items set starter = coalesce(p_on, false), updated_at = now() where id = p_id returning * into c;
  if c.id is null then raise exception 'Offering not found.' using errcode = 'P0002'; end if;
  return jsonb_build_object('id', c.id, 'starter', c.starter);
end $$;

-- 2. Pictures and a working video ------------------------------------------------------------------------------
-- A public bucket: anyone can view the files (they show on the offering), only the Superadmin adds or removes them.
-- 50 MB a file at most, pictures (JPEG, PNG, WebP) and video (MP4, WebM) only.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('offering-media', 'offering-media', true, 52428800, array['image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'video/webm'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists "offering media: superadmin reads" on storage.objects;
create policy "offering media: superadmin reads" on storage.objects for select to authenticated
  using (bucket_id = 'offering-media' and (select public.is_superadmin()));
drop policy if exists "offering media: superadmin adds" on storage.objects;
create policy "offering media: superadmin adds" on storage.objects for insert to authenticated
  with check (bucket_id = 'offering-media' and (select public.is_superadmin()));
drop policy if exists "offering media: superadmin changes" on storage.objects;
create policy "offering media: superadmin changes" on storage.objects for update to authenticated
  using (bucket_id = 'offering-media' and (select public.is_superadmin())) with check (bucket_id = 'offering-media' and (select public.is_superadmin()));
drop policy if exists "offering media: superadmin removes" on storage.objects;
create policy "offering media: superadmin removes" on storage.objects for delete to authenticated
  using (bucket_id = 'offering-media' and (select public.is_superadmin()));

-- The offering keeps where its files are: up to 8 pictures and one video, as paths inside the bucket
create or replace function public.clean_details(p jsonb) returns jsonb
language sql immutable as $$
  select jsonb_build_object(
    'intro', left(trim(coalesce(p ->> 'intro', '')), 2000),
    'steps', coalesce((select jsonb_agg(left(trim(x), 200) order by n) from jsonb_array_elements_text(case when jsonb_typeof(p -> 'steps') = 'array' then p -> 'steps' else '[]' end) with ordinality t(x, n)
                       where trim(x) <> '' and n <= 8), '[]'::jsonb),
    'benefits', coalesce((select jsonb_agg(left(trim(x), 200) order by n) from jsonb_array_elements_text(case when jsonb_typeof(p -> 'benefits') = 'array' then p -> 'benefits' else '[]' end) with ordinality t(x, n)
                          where trim(x) <> '' and n <= 8), '[]'::jsonb))
  || case when trim(coalesce(p ->> 'video', '')) ~ '^https://[^\s<>"'']{4,}$' and length(trim(p ->> 'video')) <= 400 then jsonb_build_object('video', trim(p ->> 'video')) else '{}'::jsonb end
  || coalesce((select jsonb_build_object('images', jsonb_agg(x order by n)) from jsonb_array_elements_text(case when jsonb_typeof(p -> 'images') = 'array' then p -> 'images' else '[]' end) with ordinality t(x, n)
               where x ~ '^offerings/[a-z0-9-]{1,40}/[A-Za-z0-9_-]{1,80}[.](jpg|jpeg|png|webp)$' and n <= 8 having count(*) > 0), '{}'::jsonb)
  || case when coalesce(p ->> 'videoFile', '') ~ '^offerings/[a-z0-9-]{1,40}/[A-Za-z0-9_-]{1,80}[.](mp4|webm)$' then jsonb_build_object('videoFile', p ->> 'videoFile') else '{}'::jsonb end
$$;

-- 3. Price by users and data -------------------------------------------------------------------------------------
-- Each rate is per user (or per GB) for each billing period, beyond what the plan includes. Empty = not used.
alter table public.offering_plans add column if not exists per_user_rupees numeric(12, 2) check (per_user_rupees >= 0 and per_user_rupees < 10000000000);
alter table public.offering_plans add column if not exists included_users int check (included_users between 0 and 100000);
alter table public.offering_plans add column if not exists per_gb_rupees numeric(12, 2) check (per_gb_rupees >= 0 and per_gb_rupees < 10000000000);
alter table public.offering_plans add column if not exists included_gb int check (included_gb between 0 and 1000000);
alter table public.cart_items add column if not exists users int check (users between 1 and 100000);
alter table public.cart_items add column if not exists data_gb int check (data_gb between 0 and 1000000);

-- The Superadmin sets a plan's user and data rates (empty clears them)
create or replace function public.admin_set_plan_usage(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.offering_plans; v_pu numeric; v_iu int; v_pg numeric; v_ig int;
begin
  perform public.require_role(array['superadmin']);
  begin
    v_pu := round(nullif(regexp_replace(coalesce(p ->> 'perUser', ''), '[^0-9.]', '', 'g'), '')::numeric, 2);
    v_pg := round(nullif(regexp_replace(coalesce(p ->> 'perGb', ''), '[^0-9.]', '', 'g'), '')::numeric, 2);
    v_iu := nullif(regexp_replace(coalesce(p ->> 'includedUsers', ''), '[^0-9]', '', 'g'), '')::int;
    v_ig := nullif(regexp_replace(coalesce(p ->> 'includedGb', ''), '[^0-9]', '', 'g'), '')::int;
  exception when others then raise exception 'Enter the rates in rupees and the allowances as whole numbers.' using errcode = '22023'; end;
  if v_iu is not null and v_iu > 100000 then raise exception 'Users included: 100000 at most.' using errcode = '22023'; end if;
  if v_ig is not null and v_ig > 1000000 then raise exception 'Data included: 1000000 GB at most.' using errcode = '22023'; end if;
  update public.offering_plans set per_user_rupees = v_pu, included_users = case when v_pu is null then null else v_iu end,
    per_gb_rupees = v_pg, included_gb = case when v_pg is null then null else v_ig end, updated_at = now()
  where id = (p ->> 'id')::uuid returning * into r;
  if r.id is null then raise exception 'That plan is not there any more.' using errcode = 'P0002'; end if;
  return to_jsonb(r);
end $$;

-- The price of one order, now with users and data. Plans without these rates give exactly the old breakdown.
create or replace function public.order_breakdown(pl public.offering_plans, p_qty int, p_kind text, p_months int, p_users int, p_gb int) returns jsonb
language plpgsql stable set search_path = public as $$
declare v_periods int; v_users int; v_gb int; v_xu int := 0; v_xg int := 0; v_amt numeric := 0; v_base numeric := 0; v_gst numeric := 0; v_out jsonb;
begin
  if pl.id is null then return jsonb_build_object('priceSet', false, 'chargedToday', 0); end if;
  v_periods := case when p_kind <> 'rent' or pl.billing = 'one_time' then 1
                    when pl.billing = 'monthly' then p_months
                    when pl.billing = 'quarterly' then ceil(p_months / 3.0)::int
                    when pl.billing = 'half_yearly' then ceil(p_months / 6.0)::int
                    else ceil(p_months / 12.0)::int end;
  if pl.per_user_rupees is not null then
    v_users := greatest(1, coalesce(p_users, nullif(pl.included_users, 0), 1)); v_xu := greatest(0, v_users - coalesce(pl.included_users, 0));
  end if;
  if pl.per_gb_rupees is not null then
    v_gb := greatest(0, coalesce(p_gb, pl.included_gb, 0)); v_xg := greatest(0, v_gb - coalesce(pl.included_gb, 0));
  end if;
  v_amt := v_xu * coalesce(pl.per_user_rupees, 0) + v_xg * coalesce(pl.per_gb_rupees, 0);
  v_base := case when pl.price_includes_gst then round(v_amt * 100 / (100 + pl.gst_pct), 2) else v_amt end;
  v_gst := case when pl.price_includes_gst then v_amt - v_base else round(v_amt * pl.gst_pct / 100, 2) end;
  v_out := jsonb_build_object('priceSet', true, 'planId', pl.id, 'planName', pl.plan_name, 'billing', pl.billing, 'gstPct', pl.gst_pct,
    'periods', v_periods, 'unitBase', pl.base_rupees, 'unitGst', pl.gst_rupees,
    'price', round((pl.base_rupees + v_base) * p_qty * v_periods, 2),
    'setupFee', round(coalesce(pl.setup_fee_rupees, 0), 2),
    'gst', round((pl.gst_rupees + v_gst) * p_qty * v_periods + coalesce(pl.setup_fee_rupees, 0) * pl.gst_pct / 100, 2),
    'total', round((pl.total_rupees + v_base + v_gst) * p_qty * v_periods + coalesce(pl.setup_fee_rupees, 0) * (100 + pl.gst_pct) / 100, 2),
    'minMonths', pl.min_months, 'chargedToday', 0);
  if pl.per_user_rupees is not null then
    v_out := v_out || jsonb_build_object('users', v_users, 'includedUsers', coalesce(pl.included_users, 0), 'perUser', pl.per_user_rupees, 'extraUsers', v_xu,
      'includesGst', pl.price_includes_gst);
  end if;
  if pl.per_gb_rupees is not null then
    v_out := v_out || jsonb_build_object('dataGb', v_gb, 'includedGb', coalesce(pl.included_gb, 0), 'perGb', pl.per_gb_rupees, 'extraGb', v_xg,
      'includesGst', pl.price_includes_gst);
  end if;
  return v_out;
end $$;

-- The old four-part call gives the same result as before
create or replace function public.order_breakdown(pl public.offering_plans, p_qty int, p_kind text, p_months int) returns jsonb
language sql stable set search_path = public as $$ select public.order_breakdown(pl, p_qty, p_kind, p_months, null::int, null::int) $$;

-- The confirm window, a single order and the cart pass the number of users and the data on

create or replace function public.offering_quote(p jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items; v_aud text; pl public.offering_plans; v_qty int; v_months int; v_kind text := coalesce(p ->> 'kind', 'buy'); v_users int; v_gb int;
begin
  me := public.require_role(array['customer', 'provider']);
  select * into c from public.catalog_items where pillar = p ->> 'pillar' and title = p ->> 'item' and active;
  if c.id is null then raise exception 'That offering is not in the catalog.' using errcode = '22023'; end if;
  v_aud := public.my_audience();
  if v_aud is null then raise exception 'Your account is waiting for approval by the Jaipur Technology team.' using errcode = '42501'; end if;
  v_qty := greatest(1, least(100000, coalesce(nullif(p ->> 'quantity', '')::int, 1)));
  v_months := greatest(1, least(60, coalesce(nullif(p ->> 'months', '')::int, 1)));
  -- (greatest and least skip an empty value, so an empty one stays empty and the plan's allowance applies)
  begin v_users := nullif(p ->> 'users', '')::int; v_gb := nullif(p ->> 'dataGb', '')::int; exception when others then v_users := null; v_gb := null; end;
  if v_users is not null then v_users := least(100000, greatest(1, v_users)); end if;
  if v_gb is not null then v_gb := least(1000000, greatest(0, v_gb)); end if;
  if nullif(p ->> 'planId', '') is not null then
    select * into pl from public.offering_plans where id = (p ->> 'planId')::uuid and item_id = c.id and audience = v_aud and active;
  end if;
  if pl.id is null then
    select * into pl from public.offering_plans where item_id = c.id and audience = v_aud and active order by total_rupees, sort limit 1;
  end if;
  return jsonb_build_object(
    'item', c.title, 'icon', c.icon, 'body', c.body, 'includes', coalesce(c.details -> 'benefits', '[]'::jsonb), 'kind', v_kind,
    'quantity', v_qty, 'months', v_months,
    'plans', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', o.plan_name, 'total', o.total_rupees, 'billing', o.billing, 'perUser', o.per_user_rupees, 'includedUsers', o.included_users, 'perGb', o.per_gb_rupees, 'includedGb', o.included_gb) order by o.total_rupees, o.sort)
                       from public.offering_plans o where o.item_id = c.id and o.audience = v_aud and o.active), '[]'::jsonb),
    'breakdown', public.order_breakdown(pl, v_qty, v_kind, v_months, v_users, v_gb),
    'ownedId', (select m.id from public.member_offerings m where m.user_id = me.id and m.item_id = c.id and m.status <> 'ended' limit 1));
end $$;

create or replace function public.submit_offering_order(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items; e public.enquiries; v_kind text := coalesce(p ->> 'kind', ''); v_qty int; v_months int;
        pl public.offering_plans; v_aud text; v_company text; v_email text; m public.member_offerings; v_sum jsonb; v_users int; v_gb int;
begin
  me := public.require_role(array['customer', 'provider']);
  if v_kind not in ('buy', 'rent') then raise exception 'Choose Buy or Rent.' using errcode = '22023'; end if;
  select * into c from public.catalog_items where pillar = p ->> 'pillar' and title = p ->> 'item' and active;
  if c.id is null then raise exception 'That offering is not in the catalog.' using errcode = '22023'; end if;
  if not (c.buy_mode = v_kind or (c.buy_mode = 'buy_rent' and v_kind in ('buy', 'rent'))) then
    raise exception 'This offering is not available to %. Send an enquiry instead.', case v_kind when 'buy' then 'buy' else 'rent' end using errcode = '22023';
  end if;
  v_aud := public.my_audience();
  if v_aud is null then raise exception 'Your account is waiting for approval by the Jaipur Technology team.' using errcode = '42501'; end if;
  if exists (select 1 from public.member_offerings where user_id = me.id and item_id = c.id and status <> 'ended') then
    raise exception '% is already on your account.', c.title using errcode = '23505';
  end if;
  begin v_qty := coalesce(nullif(p ->> 'quantity', '')::int, 1); exception when others then raise exception 'Enter the quantity as a number.' using errcode = '22023'; end;
  if v_qty not between 1 and 100000 then raise exception 'Enter a quantity between 1 and 100000.' using errcode = '22023'; end if;
  v_months := null;
  if v_kind = 'rent' then
    begin v_months := coalesce(nullif(p ->> 'months', '')::int, 1); exception when others then raise exception 'Choose how many months to rent it for.' using errcode = '22023'; end;
    if v_months not between 1 and 60 then raise exception 'Choose a rental period between 1 and 60 months.' using errcode = '22023'; end if;
  end if;
  begin
    v_users := nullif(p ->> 'users', '')::int; v_gb := nullif(p ->> 'dataGb', '')::int;
  exception when others then raise exception 'Enter the number of users and the data as whole numbers.' using errcode = '22023'; end;
  if v_users is not null and v_users not between 1 and 100000 then raise exception 'Enter between 1 and 100000 users.' using errcode = '22023'; end if;
  if v_gb is not null and v_gb not between 0 and 1000000 then raise exception 'Enter the data in GB, from 0 to 1000000.' using errcode = '22023'; end if;
  if nullif(p ->> 'planId', '') is not null then
    begin
      select * into pl from public.offering_plans where id = (p ->> 'planId')::uuid and item_id = c.id and audience = v_aud and active;
    exception when others then pl := null; end;
    if pl.id is null then raise exception 'That plan is not offered to your business.' using errcode = '22023'; end if;
  else
    select * into pl from public.offering_plans where item_id = c.id and audience = v_aud and active order by total_rupees, sort limit 1;
  end if;
  if v_kind = 'rent' and pl.id is not null and pl.min_months is not null and v_months < pl.min_months then
    raise exception 'This plan is rented for at least % months.', pl.min_months using errcode = '22023';
  end if;
  v_company := left(coalesce(nullif(trim(p ->> 'company'), ''), me.company), 160);
  if coalesce(v_company, '') = '' then raise exception 'Enter your company name.' using errcode = '22023'; end if;
  v_email := lower(trim(coalesce(p ->> 'contactEmail', '')));
  if v_email <> '' and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Enter a valid work email.' using errcode = '22023'; end if;
  insert into public.enquiries (ref, user_id, pillar, item, item_group, company, contact_email, notes, kind, plan_name, quantity, history)
  values (
    public.next_ref(case v_kind when 'buy' then 'BUY' else 'RNT' end), me.id, c.pillar, c.title, c.item_group, v_company,
    left(coalesce(nullif(v_email, ''), me.email), 200),
    left(trim(concat_ws(' ', case when v_months is not null then 'Rental period: ' || v_months || ' months.' end,
      case when pl.per_user_rupees is not null then 'Users: ' || coalesce(v_users, pl.included_users, 1) || '.' end,
      case when pl.per_gb_rupees is not null then 'Data: ' || coalesce(v_gb, pl.included_gb, 0) || ' GB.' end,
      nullif(trim(coalesce(p ->> 'notes', '')), ''))), 2000),
    v_kind, coalesce(pl.plan_name, ''), v_qty,
    jsonb_build_array(public.history_entry(me.full_name, 'customer', 'submitted',
      case v_kind when 'buy' then 'Purchase confirmed by the member' else 'Rent confirmed by the member' end))
  ) returning * into e;
  v_sum := public.order_breakdown(pl, v_qty, v_kind, coalesce(v_months, 1), v_users, v_gb) || jsonb_build_object(
    'orderNo', e.ref, 'date', e.created_at, 'kind', v_kind, 'item', c.title, 'pillar', c.pillar,
    'includes', coalesce(c.details -> 'benefits', '[]'::jsonb), 'quantity', v_qty, 'months', v_months,
    'buyer', jsonb_build_object('name', me.full_name, 'company', v_company, 'email', left(coalesce(nullif(v_email, ''), me.email), 200)));
  begin
    insert into public.member_offerings (user_id, item_id, pillar, item_key, title, icon, kind, plan_name, quantity, request_id, request_ref, order_summary, rental_months)
    values (me.id, c.id, c.pillar, c.key, c.title, c.icon, v_kind, coalesce(pl.plan_name, ''), v_qty, e.id, e.ref, v_sum, v_months) returning * into m;
  exception when unique_violation then
    raise exception '% is already on your account.', c.title using errcode = '23505';
  end;
  return public.enquiry_json(e, false) || jsonb_build_object('memberOfferingId', m.id, 'order', v_sum);
end $$;

create or replace function public.cart_line_json(ci public.cart_items, p_aud text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.catalog_items; pl public.offering_plans; v_owned uuid; v_state text := 'ready'; v_note text;
begin
  select * into c from public.catalog_items where id = ci.item_id;
  select m.id into v_owned from public.member_offerings m where m.user_id = ci.user_id and m.item_id = ci.item_id and m.status <> 'ended' limit 1;
  if ci.plan_id is not null then
    select * into pl from public.offering_plans where id = ci.plan_id and item_id = c.id and audience = p_aud and active;
  end if;
  if pl.id is null then
    select * into pl from public.offering_plans where item_id = c.id and audience = p_aud and active order by total_rupees, sort limit 1;
  end if;
  if v_owned is not null then v_state := 'owned'; v_note := 'Already on your account';
  elsif not c.active or p_aud is null or not (p_aud = any (c.audiences)) then v_state := 'unavailable'; v_note := 'No longer offered to your business';
  elsif not (c.buy_mode = ci.kind or (c.buy_mode = 'buy_rent' and ci.kind in ('buy', 'rent'))) then
    v_state := 'unavailable'; v_note := case when c.buy_mode = 'enquiry' then 'Now by enquiry only' when c.buy_mode = 'rent' then 'Now for rent only' else 'Now to buy only' end;
  end if;
  return jsonb_build_object('itemId', c.id, 'pillar', c.pillar, 'key', c.key, 'title', c.title, 'icon', c.icon, 'body', c.body,
    'kind', ci.kind, 'buyMode', c.buy_mode, 'users', ci.users, 'dataGb', ci.data_gb, 'planId', pl.id, 'quantity', ci.quantity, 'months', ci.months, 'addedAt', ci.created_at,
    'state', v_state, 'note', v_note, 'ownedId', v_owned,
    'plans', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', o.plan_name, 'total', o.total_rupees, 'billing', o.billing, 'perUser', o.per_user_rupees, 'includedUsers', o.included_users, 'perGb', o.per_gb_rupees, 'includedGb', o.included_gb) order by o.total_rupees, o.sort)
                       from public.offering_plans o where o.item_id = c.id and o.audience = p_aud and o.active), '[]'::jsonb),
    'breakdown', public.order_breakdown(pl, ci.quantity, ci.kind, coalesce(ci.months, 1), ci.users, ci.data_gb));
end $$;

create or replace function public.cart_set(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; c public.catalog_items; v_aud text; ci public.cart_items; pl public.offering_plans;
        v_kind text; v_qty int; v_months int; v_plan uuid; v_users int; v_gb int;
begin
  me := public.require_role(array['customer', 'provider']);
  begin
    if nullif(p ->> 'itemId', '') is not null then select * into c from public.catalog_items where id = (p ->> 'itemId')::bigint;
    else select * into c from public.catalog_items where pillar = p ->> 'pillar' and title = p ->> 'item'; end if;
  exception when others then c := null; end;
  if c.id is null then raise exception 'That offering is not in the catalog.' using errcode = '22023'; end if;
  select * into ci from public.cart_items where user_id = me.id and item_id = c.id;
  if coalesce((p ->> 'remove')::boolean, false) then
    delete from public.cart_items where id = ci.id;
    return public.my_cart();
  end if;

  v_aud := public.my_audience();
  if v_aud is null then raise exception 'Your account is waiting for approval by the Jaipur Technology team.' using errcode = '42501'; end if;
  if not c.active or not (v_aud = any (c.audiences)) then raise exception 'That offering is not in the catalog.' using errcode = '22023'; end if;
  v_kind := coalesce(nullif(p ->> 'kind', ''), ci.kind, case when c.buy_mode = 'rent' then 'rent' else 'buy' end);
  if not (c.buy_mode = v_kind or (c.buy_mode = 'buy_rent' and v_kind in ('buy', 'rent'))) then
    raise exception '% can’t go in the cart. Send an enquiry instead.', c.title using errcode = '22023';
  end if;
  if exists (select 1 from public.member_offerings where user_id = me.id and item_id = c.id and status <> 'ended') then
    raise exception '% is already on your account.', c.title using errcode = '23505';
  end if;
  if ci.id is null and (select count(*) from public.cart_items where user_id = me.id) >= 30 then
    raise exception 'Your cart holds 30 items at most. Confirm or remove some first.' using errcode = '22023';
  end if;
  begin v_qty := coalesce(nullif(p ->> 'quantity', '')::int, ci.quantity, 1); exception when others then raise exception 'Enter the quantity as a number.' using errcode = '22023'; end;
  if v_qty not between 1 and 100000 then raise exception 'Enter a quantity between 1 and 100000.' using errcode = '22023'; end if;
  v_plan := ci.plan_id;
  if nullif(p ->> 'planId', '') is not null then
    begin select * into pl from public.offering_plans where id = (p ->> 'planId')::uuid and item_id = c.id and audience = v_aud and active;
    exception when others then pl := null; end;
    if pl.id is null then raise exception 'That plan is not offered to your business.' using errcode = '22023'; end if;
    v_plan := pl.id;
  else
    select * into pl from public.offering_plans where id = v_plan;
    if pl.id is null then select * into pl from public.offering_plans where item_id = c.id and audience = v_aud and active order by total_rupees, sort limit 1; end if;
  end if;
  begin
    v_users := coalesce(nullif(p ->> 'users', '')::int, ci.users); v_gb := coalesce(nullif(p ->> 'dataGb', '')::int, ci.data_gb);
  exception when others then raise exception 'Enter the number of users and the data as whole numbers.' using errcode = '22023'; end;
  if v_users is not null and v_users not between 1 and 100000 then raise exception 'Enter between 1 and 100000 users.' using errcode = '22023'; end if;
  if v_gb is not null and v_gb not between 0 and 1000000 then raise exception 'Enter the data in GB, from 0 to 1000000.' using errcode = '22023'; end if;
  v_months := null;
  if v_kind = 'rent' then
    begin v_months := coalesce(nullif(p ->> 'months', '')::int, ci.months, pl.min_months, 1); exception when others then raise exception 'Choose how many months to rent it for.' using errcode = '22023'; end;
    if v_months not between 1 and 60 then raise exception 'Choose a rental period between 1 and 60 months.' using errcode = '22023'; end if;
    if pl.id is not null and pl.min_months is not null and v_months < pl.min_months then v_months := pl.min_months; end if;
  end if;
  insert into public.cart_items (user_id, item_id, kind, plan_id, quantity, months, users, data_gb) values (me.id, c.id, v_kind, v_plan, v_qty, v_months, v_users, v_gb)
  on conflict (user_id, item_id) do update set kind = excluded.kind, plan_id = excluded.plan_id, quantity = excluded.quantity, months = excluded.months,
    users = excluded.users, data_gb = excluded.data_gb, updated_at = now();
  return public.my_cart();
end $$;

create or replace function public.cart_checkout(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v_aud text; v_ref text; ci public.cart_items; l jsonb; r jsonb; v_n int; v_i int := 0; v_orders jsonb := '[]'::jsonb;
        v_expected int;
begin
  me := public.require_role(array['customer', 'provider']);
  v_aud := public.my_audience();
  if v_aud is null then raise exception 'Your account is waiting for approval by the Jaipur Technology team.' using errcode = '42501'; end if;
  -- Lock the member's cart so a second tap waits and then finds it empty
  perform 1 from public.cart_items where user_id = me.id for update;
  select count(*) into v_n from public.cart_items x where x.user_id = me.id and public.cart_line_json(x, v_aud) ->> 'state' = 'ready';
  if v_n = 0 then raise exception 'There is nothing in your cart to order.' using errcode = '22023'; end if;
  -- The page says how many items it showed; if that changed meanwhile, ask the member to look again
  v_expected := nullif(p ->> 'expected', '')::int;
  if v_expected is not null and v_expected <> v_n then raise exception 'Your cart changed. Check it again before confirming.' using errcode = '40001'; end if;
  v_ref := public.next_ref('CRT');
  for ci in select * from public.cart_items where user_id = me.id order by created_at loop
    l := public.cart_line_json(ci, v_aud);
    continue when l ->> 'state' <> 'ready';
    v_i := v_i + 1;
    begin
      r := public.submit_offering_order(jsonb_build_object('pillar', l ->> 'pillar', 'item', l ->> 'title', 'kind', ci.kind,
        'planId', l ->> 'planId', 'quantity', ci.quantity, 'months', ci.months, 'users', ci.users, 'dataGb', ci.data_gb, 'company', p ->> 'company', 'contactEmail', p ->> 'contactEmail',
        'notes', format('Cart order %s (item %s of %s).', v_ref, v_i, v_n)));
    exception when others then
      raise exception '%: %. Nothing was ordered.', l ->> 'title', sqlerrm using errcode = '22023';
    end;
    update public.member_offerings set order_summary = order_summary || jsonb_build_object('cart', jsonb_build_object('ref', v_ref, 'position', v_i, 'count', v_n))
      where id = (r ->> 'memberOfferingId')::uuid;
    delete from public.cart_items where id = ci.id;
    v_orders := v_orders || jsonb_build_object('ref', r ->> 'ref', 'memberOfferingId', r ->> 'memberOfferingId', 'item', l ->> 'title', 'kind', ci.kind,
      'total', r -> 'order' -> 'total', 'priceSet', r -> 'order' -> 'priceSet');
  end loop;
  return jsonb_build_object('ref', v_ref, 'orders', v_orders, 'cart', public.my_cart());
end $$;

do $$
declare f text;
begin
  execute 'revoke execute on function public.order_breakdown(public.offering_plans, int, text, int, int, int) from public, anon, authenticated';
  execute 'revoke execute on function public.order_breakdown(public.offering_plans, int, text, int) from public, anon, authenticated';
  execute 'revoke execute on function public.grant_starter_apps(uuid) from public, anon, authenticated';
  execute 'revoke execute on function public.starter_apps_on_approval() from public, anon, authenticated';
  foreach f in array array['admin_set_offering_starter(bigint, boolean)', 'admin_set_plan_usage(jsonb)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ════════════ Part 21: the whole inventory: suppliers, customers, purchases, bills with GST, payments, reports ════════════

-- Part 21 (v0.18, Rules R34): the whole inventory. Until now it held items, stock in and out, and low-stock levels.
-- This adds suppliers and customers, purchases that bring stock in, bills that take stock out, payments and dues,
-- GST, reports, and adding items from a sheet. Every row is private to the business, as before (R16.2).
-- Adds only: items and stock movements that are already there keep their counts, prices and history.

-- ───────────────────────────── Tables ─────────────────────────────
alter table public.inv_items add column if not exists hsn text not null default '';
alter table public.inv_items drop constraint if exists inv_items_hsn_check;
alter table public.inv_items add constraint inv_items_hsn_check check (hsn ~ '^[0-9]{0,8}$');
alter table public.inv_items add column if not exists gst_pct numeric(5, 2) not null default 0;
alter table public.inv_items drop constraint if exists inv_items_gst_pct_check;
alter table public.inv_items add constraint inv_items_gst_pct_check check (gst_pct between 0 and 50);

-- What prints at the top of a bill, and how the business prices
create table if not exists public.inv_settings (
  owner_id uuid primary key references public.profiles (id) on delete cascade,
  bill_name text not null default '' check (char_length(bill_name) <= 160),
  address text not null default '' check (char_length(address) <= 300),
  phone text not null default '' check (char_length(phone) <= 40),
  email text not null default '' check (char_length(email) <= 200),
  gstin text not null default '' check (gstin = '' or gstin ~ '^[0-9]{2}[A-Z0-9]{13}$'),
  state text not null default '' check (state ~ '^([0-9]{2})?$'),
  prefix text not null default 'INV' check (prefix ~ '^[A-Z0-9]{1,5}$'),
  tax_inclusive boolean not null default false,
  terms text not null default '' check (char_length(terms) <= 600),
  updated_at timestamptz not null default now()
);

create table if not exists public.inv_parties (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('customer', 'supplier')),
  name text not null check (char_length(name) between 1 and 160),
  phone text not null default '' check (char_length(phone) <= 40),
  email text not null default '' check (char_length(email) <= 200),
  gstin text not null default '' check (gstin = '' or gstin ~ '^[0-9]{2}[A-Z0-9]{13}$'),
  state text not null default '' check (state ~ '^([0-9]{2})?$'),
  address text not null default '' check (char_length(address) <= 300),
  archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists inv_parties_owner_idx on public.inv_parties (owner_id, kind, name);

-- A bill (sale) or a purchase. Totals are worked out here, never taken from the browser.
create table if not exists public.inv_docs (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('sale', 'purchase')),
  ref text not null,
  status text not null check (status in ('ordered', 'received', 'final', 'cancelled')),
  party_id uuid references public.inv_parties (id) on delete set null,
  party jsonb not null default '{}'::jsonb,
  seller jsonb not null default '{}'::jsonb,
  doc_date date not null,
  due_on date,
  supplier_bill_no text not null default '' check (char_length(supplier_bill_no) <= 60),
  tax_inclusive boolean not null default false,
  inter_state boolean not null default false,
  taxable numeric(16, 2) not null default 0,
  tax numeric(16, 2) not null default 0,
  round_off numeric(6, 2) not null default 0,
  total numeric(16, 2) not null default 0 check (total >= 0),
  paid numeric(16, 2) not null default 0 check (paid >= 0),
  note text not null default '' check (char_length(note) <= 600),
  cancel_reason text not null default '' check (char_length(cancel_reason) <= 300),
  cancelled_at timestamptz,
  request_key uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((kind = 'sale' and status in ('final', 'cancelled')) or (kind = 'purchase' and status in ('ordered', 'received', 'cancelled')))
);
create unique index if not exists inv_docs_owner_ref_idx on public.inv_docs (owner_id, kind, ref);
create unique index if not exists inv_docs_request_key_idx on public.inv_docs (owner_id, request_key) where request_key is not null;
create index if not exists inv_docs_owner_date_idx on public.inv_docs (owner_id, kind, doc_date desc, created_at desc);
create index if not exists inv_docs_party_idx on public.inv_docs (party_id);

create table if not exists public.inv_doc_lines (
  id bigserial primary key,
  doc_id uuid not null references public.inv_docs (id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  line_no int not null,
  item_id uuid references public.inv_items (id) on delete set null,
  name text not null,
  sku text not null default '',
  hsn text not null default '',
  unit text not null default 'pcs',
  qty numeric(14, 3) not null check (qty > 0),
  rate numeric(14, 2) not null check (rate >= 0),
  discount_pct numeric(5, 2) not null default 0 check (discount_pct between 0 and 100),
  gst_pct numeric(5, 2) not null default 0 check (gst_pct between 0 and 50),
  taxable numeric(16, 2) not null,
  tax numeric(16, 2) not null,
  unit_cost numeric(14, 2)
);
create index if not exists inv_doc_lines_doc_idx on public.inv_doc_lines (doc_id, line_no);
create index if not exists inv_doc_lines_owner_idx on public.inv_doc_lines (owner_id);
create index if not exists inv_doc_lines_item_idx on public.inv_doc_lines (item_id);

create table if not exists public.inv_payments (
  id bigserial primary key,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  doc_id uuid not null references public.inv_docs (id) on delete cascade,
  amount numeric(16, 2) not null check (amount > 0),
  method text not null default 'cash' check (method in ('cash', 'upi', 'bank', 'card', 'cheque', 'other')),
  paid_on date not null,
  note text not null default '' check (char_length(note) <= 200),
  created_at timestamptz not null default now()
);
create index if not exists inv_payments_doc_idx on public.inv_payments (doc_id);
create index if not exists inv_payments_owner_idx on public.inv_payments (owner_id, paid_on desc);

-- The next number in each series, such as INV/26-27/
create table if not exists public.inv_counters (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  series text not null,
  last_value int not null default 0,
  primary key (owner_id, series)
);

-- A stock movement made by a bill or a purchase points back to it
alter table public.inv_moves add column if not exists doc_id uuid references public.inv_docs (id) on delete set null;
create index if not exists inv_moves_doc_idx on public.inv_moves (doc_id) where doc_id is not null;

-- The owner only. No team rule on purpose (R16.2). Every change goes through a function below.
do $$
declare t text;
begin
  foreach t in array array['inv_settings', 'inv_parties', 'inv_docs', 'inv_doc_lines', 'inv_payments', 'inv_counters'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "owner only" on public.%I', t);
    execute format('create policy "owner only" on public.%I for select using (owner_id = (select auth.uid()))', t);
    execute format('revoke insert, update, delete, truncate on public.%I from anon, authenticated', t);
    execute format('revoke all on public.%I from anon', t);
  end loop;
end $$;

-- ───────────────────────────── Helpers ─────────────────────────────
create or replace function public.inv_today() returns date
language sql stable set search_path = public as $$ select (now() at time zone 'Asia/Kolkata')::date $$;

-- A number typed by the member; empty gives the default, and nonsense gives a readable message
create or replace function public.inv_num(p jsonb, p_key text, p_label text, p_max numeric, p_default numeric default null) returns numeric
language plpgsql immutable set search_path = public as $$
declare v text := trim(coalesce(p ->> p_key, '')); n numeric;
begin
  if v = '' then return p_default; end if;
  if v !~ '^[0-9]{1,12}([.][0-9]+)?$' then raise exception '% must be a number, zero or more.', p_label using errcode = '22023'; end if;
  n := v::numeric;
  if n > p_max then raise exception '% is too large.', p_label using errcode = '22023'; end if;
  return n;
end $$;

create or replace function public.inv_date(p jsonb, p_key text, p_label text, p_default date) returns date
language plpgsql immutable set search_path = public as $$
begin
  if trim(coalesce(p ->> p_key, '')) = '' then return p_default; end if;
  if (p ->> p_key) !~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$' then raise exception 'Check the %.', p_label using errcode = '22023'; end if;
  return (p ->> p_key)::date;
exception when datetime_field_overflow or invalid_datetime_format then raise exception 'Check the %.', p_label using errcode = '22023';
end $$;

create or replace function public.inv_gstin(p jsonb) returns text
language plpgsql immutable set search_path = public as $$
declare v text := upper(regexp_replace(coalesce(p ->> 'gstin', ''), '\s', '', 'g'));
begin
  if v <> '' and v !~ '^[0-9]{2}[A-Z0-9]{13}$' then
    raise exception 'GSTIN is 15 characters, like 08AABCJ1234F1Z5.' using errcode = '22023';
  end if;
  return v;
end $$;

-- The member's bill details: what they saved, or what their profile already says until they save
create or replace function public.inv_settings_of(p_user uuid) returns public.inv_settings
language plpgsql stable security definer set search_path = public as $$
declare s public.inv_settings; pr public.profiles; b public.business_profiles; v_gst text;
begin
  select * into s from public.inv_settings where owner_id = p_user;
  if s.owner_id is not null then return s; end if;
  select * into pr from public.profiles where id = p_user;
  select * into b from public.business_profiles where user_id = p_user;
  select gstin into v_gst from public.payout_details where user_id = p_user;
  s.owner_id := p_user;
  s.bill_name := left(coalesce(nullif(pr.company, ''), nullif(b.display_name, ''), pr.full_name, ''), 160);
  s.address := left(coalesce(b.address, ''), 300);
  s.phone := coalesce(pr.phone, ''); s.email := left(coalesce(pr.email, ''), 200);
  s.gstin := case when coalesce(v_gst, '') ~ '^[0-9]{2}[A-Z0-9]{13}$' then v_gst else '' end;
  s.state := left(s.gstin, 2);
  s.prefix := 'INV'; s.tax_inclusive := false; s.terms := ''; s.updated_at := null;
  return s;
end $$;

create or replace function public.inv_settings_json(s public.inv_settings) returns jsonb
language sql immutable set search_path = public as $$
  select jsonb_build_object('billName', s.bill_name, 'address', s.address, 'phone', s.phone, 'email', s.email, 'gstin', s.gstin, 'state', s.state,
                            'prefix', s.prefix, 'taxInclusive', s.tax_inclusive, 'terms', s.terms, 'saved', s.updated_at is not null)
$$;

-- INV/26-27/0001: one run of numbers for each financial year (April to March), 16 characters at most
create or replace function public.inv_next_ref(p_user uuid, p_prefix text, p_on date) returns text
language plpgsql security definer set search_path = public as $$
declare y int := extract(year from p_on)::int - case when extract(month from p_on) < 4 then 1 else 0 end; v_series text; n int;
begin
  v_series := p_prefix || '/' || lpad((y % 100)::text, 2, '0') || '-' || lpad(((y + 1) % 100)::text, 2, '0') || '/';
  insert into public.inv_counters (owner_id, series, last_value) values (p_user, v_series, 1)
  on conflict (owner_id, series) do update set last_value = public.inv_counters.last_value + 1 returning last_value into n;
  return v_series || lpad(n::text, greatest(4, length(n::text)), '0');
end $$;

-- One line's taxable amount and tax. Within a state the tax is two equal halves (CGST and SGST).
create or replace function public.inv_line_tax(p_qty numeric, p_rate numeric, p_disc numeric, p_gst numeric, p_inclusive boolean, p_inter boolean,
                                               out o_taxable numeric, out o_tax numeric)
language plpgsql immutable set search_path = public as $$
declare v_net numeric;
begin
  v_net := round(p_qty * p_rate, 2);
  v_net := v_net - round(v_net * p_disc / 100, 2);
  if p_inclusive then
    o_tax := v_net - round(v_net * 100 / (100 + p_gst), 2);
    if not p_inter then o_tax := 2 * round(o_tax / 2, 2); end if;
    o_taxable := v_net - o_tax;
  else
    o_taxable := v_net;
    o_tax := case when p_inter then round(v_net * p_gst / 100, 2) else 2 * round(v_net * p_gst / 200, 2) end;
  end if;
end $$;

create or replace function public.inv_doc_row(d public.inv_docs) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object('id', d.id, 'kind', d.kind, 'ref', d.ref, 'status', d.status, 'partyId', d.party_id, 'party', coalesce(d.party ->> 'name', ''),
    'date', d.doc_date, 'dueOn', d.due_on, 'supplierBillNo', d.supplier_bill_no, 'total', d.total, 'paid', d.paid,
    'due', case when d.status in ('final', 'received') then d.total - d.paid else 0 end,
    'overdue', d.status in ('final', 'received') and d.total > d.paid and d.due_on < public.inv_today())
$$;

-- ───────────────────────────── Items ─────────────────────────────
-- All items show now (the list stopped at 2,000 while 5,000 could be added), with HSN and GST
create or replace function public.inv_list(p_q text default '', p_archived boolean default false) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_q text := lower(trim(coalesce(p_q, '')));
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'sku', i.sku, 'name', i.name, 'category', i.category, 'unit', i.unit, 'qty', i.qty,
                                                       'reorderLevel', i.reorder_level, 'costRupees', i.cost_rupees, 'priceRupees', i.price_rupees,
                                                       'location', i.location, 'archived', i.archived, 'low', i.reorder_level > 0 and i.qty <= i.reorder_level,
                                                       'hsn', i.hsn, 'gstPct', i.gst_pct, 'updatedAt', i.updated_at) order by lower(i.name), i.id)
                   from public.inv_items i where owner_id = me.id and archived = p_archived
                     and (v_q = '' or strpos(lower(name), v_q) > 0 or strpos(lower(sku), v_q) > 0 or strpos(lower(category), v_q) > 0)), '[]'::jsonb);
end $$;

-- p keys: id, sku, name, category, unit, qty (new items only), reorderLevel, costRupees, priceRupees, location, hsn, gstPct, archived
-- hsn and gstPct keep their value when the key is not sent
create or replace function public.inv_save_item(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); i public.inv_items; v_qty numeric := round(public.inv_num(p, 'qty', 'Opening stock', 9999999999, 0), 3);
        v_hsn text := regexp_replace(coalesce(p ->> 'hsn', ''), '\s', '', 'g'); v_gst numeric; v_re numeric; v_cost numeric; v_price numeric;
begin
  if char_length(public.b2b_text(p, 'name', 160)) < 1 then raise exception 'Enter the item name.' using errcode = '22023'; end if;
  if v_hsn !~ '^([0-9]{4}|[0-9]{6}|[0-9]{8})?$' then raise exception 'HSN code is 4, 6 or 8 digits.' using errcode = '22023'; end if;
  v_gst := public.inv_num(p, 'gstPct', 'GST', 50, 0);
  v_re := round(public.inv_num(p, 'reorderLevel', 'Reorder level', 9999999999), 3);
  v_cost := round(public.inv_num(p, 'costRupees', 'Cost', 99999999999), 2);
  v_price := round(public.inv_num(p, 'priceRupees', 'Selling price', 99999999999), 2);
  if nullif(p ->> 'id', '') is null then
    if (select count(*) from public.inv_items where owner_id = me.id) >= 5000 then raise exception 'Up to 5,000 items.' using errcode = '22023'; end if;
    insert into public.inv_items (owner_id, sku, name, category, unit, qty, reorder_level, cost_rupees, price_rupees, location, hsn, gst_pct)
    values (me.id, public.b2b_text(p, 'sku', 60), public.b2b_text(p, 'name', 160), public.b2b_text(p, 'category', 80),
            coalesce(nullif(public.b2b_text(p, 'unit', 20), ''), 'pcs'), v_qty, coalesce(v_re, 0), v_cost, v_price, public.b2b_text(p, 'location', 80), v_hsn, v_gst)
    returning * into i;
    if v_qty <> 0 then
      insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note) values (me.id, i.id, 'in', v_qty, v_qty, 'Opening stock');
    end if;
  else
    update public.inv_items set sku = public.b2b_text(p, 'sku', 60), name = public.b2b_text(p, 'name', 160), category = public.b2b_text(p, 'category', 80),
      unit = coalesce(nullif(public.b2b_text(p, 'unit', 20), ''), unit), reorder_level = coalesce(v_re, case when p ? 'reorderLevel' then 0 else reorder_level end),
      cost_rupees = v_cost, price_rupees = v_price, location = public.b2b_text(p, 'location', 80),
      hsn = case when p ? 'hsn' then v_hsn else hsn end, gst_pct = case when p ? 'gstPct' then v_gst else gst_pct end,
      archived = coalesce((p ->> 'archived')::boolean, archived), updated_at = now()
    where id = (p ->> 'id')::uuid and owner_id = me.id returning * into i;
    if i.id is null then raise exception 'Item not found.' using errcode = 'P0002'; end if;
  end if;
  return jsonb_build_object('id', i.id);
exception when unique_violation then
  raise exception 'Another item already uses that SKU.' using errcode = '23505';
end $$;

-- Hide an item that is no longer used, or bring it back. Its history stays.
create or replace function public.inv_archive_item(p_id uuid, p_on boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v uuid;
begin
  update public.inv_items set archived = coalesce(p_on, true), updated_at = now() where id = p_id and owner_id = me.id returning id into v;
  if v is null then raise exception 'Item not found.' using errcode = 'P0002'; end if;
  return jsonb_build_object('id', v);
end $$;

-- Add many items from a sheet, up to 1,000 rows a time. A row whose SKU is already there updates that item's details and
-- leaves its stock alone. Rows with a mistake are reported and skipped; the rest go in.
create or replace function public.inv_import_items(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); r jsonb; n int := 0; v_added int := 0; v_updated int := 0; v_err jsonb := '[]'::jsonb; i public.inv_items;
begin
  if jsonb_typeof(p) <> 'array' or jsonb_array_length(p) = 0 then raise exception 'The sheet has no rows.' using errcode = '22023'; end if;
  if jsonb_array_length(p) > 1000 then raise exception 'Up to 1,000 rows at a time.' using errcode = '22023'; end if;
  for r in select x from jsonb_array_elements(p) x loop
    n := n + 1; i := null;
    begin
      if trim(coalesce(r ->> 'sku', '')) <> '' then
        select * into i from public.inv_items where owner_id = me.id and lower(sku) = lower(public.b2b_text(r, 'sku', 60));
      end if;
      if i.id is null then
        perform public.inv_save_item(r - 'id' - 'archived'); v_added := v_added + 1;
      else -- a column left empty in the sheet keeps what the item has
        perform public.inv_save_item(jsonb_build_object('id', i.id, 'sku', i.sku, 'name', i.name, 'category', i.category, 'unit', i.unit, 'reorderLevel', i.reorder_level::text,
          'costRupees', i.cost_rupees::text, 'priceRupees', i.price_rupees::text, 'location', i.location, 'hsn', i.hsn, 'gstPct', i.gst_pct::text)
          || coalesce((select jsonb_object_agg(k, v) from jsonb_each_text(r - 'id' - 'qty' - 'sku' - 'archived') e(k, v) where trim(v) <> ''), '{}'::jsonb));
        v_updated := v_updated + 1;
      end if;
    exception when others then v_err := v_err || jsonb_build_object('row', n, 'name', left(coalesce(r ->> 'name', ''), 80), 'error', sqlerrm); end;
  end loop;
  return jsonb_build_object('added', v_added, 'updated', v_updated, 'errors', v_err);
end $$;

create or replace function public.inv_moves_list(p_item uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'itemId', m.item_id, 'item', i.name, 'unit', i.unit, 'kind', m.kind, 'qty', m.qty,
                                                       'balanceAfter', m.balance_after, 'note', m.note, 'docId', m.doc_id, 'at', m.created_at) order by m.id desc)
                   from (select * from public.inv_moves where owner_id = me.id and (p_item is null or item_id = p_item) order by id desc limit 200) m
                   join public.inv_items i on i.id = m.item_id), '[]'::jsonb);
end $$;

-- ───────────────────────────── Bill details, customers and suppliers ─────────────────────────────
create or replace function public.inv_settings_get() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin return public.inv_settings_json(public.inv_settings_of(me.id)); end $$;

create or replace function public.inv_save_settings(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); s public.inv_settings; v_gst text := public.inv_gstin(p); v_prefix text := upper(trim(coalesce(p ->> 'prefix', '')));
        v_state text := trim(coalesce(p ->> 'state', ''));
begin
  if public.b2b_text(p, 'billName', 160) = '' then raise exception 'Enter the business name to print on bills.' using errcode = '22023'; end if;
  if v_prefix = '' then v_prefix := 'INV'; end if;
  if v_prefix !~ '^[A-Z0-9]{1,5}$' then raise exception 'The bill number starts with 1 to 5 letters or digits, like INV.' using errcode = '22023'; end if;
  if v_gst <> '' then v_state := left(v_gst, 2); end if;
  if v_state !~ '^([0-9]{2})?$' then raise exception 'Pick your state.' using errcode = '22023'; end if;
  insert into public.inv_settings (owner_id, bill_name, address, phone, email, gstin, state, prefix, tax_inclusive, terms, updated_at)
  values (me.id, public.b2b_text(p, 'billName', 160), public.b2b_text(p, 'address', 300), public.b2b_text(p, 'phone', 40), public.b2b_text(p, 'email', 200),
          v_gst, v_state, v_prefix, coalesce((p ->> 'taxInclusive')::boolean, false), public.b2b_text(p, 'terms', 600), now())
  on conflict (owner_id) do update set bill_name = excluded.bill_name, address = excluded.address, phone = excluded.phone, email = excluded.email,
    gstin = excluded.gstin, state = excluded.state, prefix = excluded.prefix, tax_inclusive = excluded.tax_inclusive, terms = excluded.terms, updated_at = now()
  returning * into s;
  return public.inv_settings_json(s);
end $$;

-- due: what a customer still owes, or what is still owed to a supplier
create or replace function public.inv_parties_list(p_archived boolean default false) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'kind', t.kind, 'name', t.name, 'phone', t.phone, 'email', t.email, 'gstin', t.gstin,
                                                       'state', t.state, 'address', t.address, 'archived', t.archived, 'due', coalesce(d.due, 0), 'docs', coalesce(d.n, 0),
                                                       'lastOn', d.last_on) order by lower(t.name), t.id)
                   from public.inv_parties t
                   left join (select party_id, sum(total - paid) as due, count(*) as n, max(doc_date) as last_on from public.inv_docs
                              where owner_id = me.id and status in ('final', 'received') and party_id is not null group by party_id) d on d.party_id = t.id
                   where t.owner_id = me.id and t.archived = p_archived), '[]'::jsonb);
end $$;

create or replace function public.inv_save_party(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); t public.inv_parties; v_gst text := public.inv_gstin(p); v_state text := trim(coalesce(p ->> 'state', ''));
begin
  if public.b2b_text(p, 'name', 160) = '' then raise exception 'Enter the name.' using errcode = '22023'; end if;
  if v_gst <> '' then v_state := left(v_gst, 2); end if;
  if v_state !~ '^([0-9]{2})?$' then raise exception 'Pick the state.' using errcode = '22023'; end if;
  if nullif(p ->> 'id', '') is null then
    if coalesce(p ->> 'kind', '') not in ('customer', 'supplier') then raise exception 'Choose customer or supplier.' using errcode = '22023'; end if;
    if (select count(*) from public.inv_parties where owner_id = me.id) >= 10000 then raise exception 'Up to 10,000 customers and suppliers.' using errcode = '22023'; end if;
    insert into public.inv_parties (owner_id, kind, name, phone, email, gstin, state, address)
    values (me.id, p ->> 'kind', public.b2b_text(p, 'name', 160), public.b2b_text(p, 'phone', 40), public.b2b_text(p, 'email', 200), v_gst, v_state, public.b2b_text(p, 'address', 300))
    returning * into t;
  else
    update public.inv_parties set name = public.b2b_text(p, 'name', 160), phone = public.b2b_text(p, 'phone', 40), email = public.b2b_text(p, 'email', 200),
      gstin = v_gst, state = v_state, address = public.b2b_text(p, 'address', 300), archived = coalesce((p ->> 'archived')::boolean, archived), updated_at = now()
    where id = (p ->> 'id')::uuid and owner_id = me.id returning * into t;
    if t.id is null then raise exception 'That customer or supplier is not in your list.' using errcode = 'P0002'; end if;
  end if;
  return jsonb_build_object('id', t.id, 'kind', t.kind, 'name', t.name, 'phone', t.phone, 'email', t.email, 'gstin', t.gstin, 'state', t.state, 'address', t.address, 'due', 0);
end $$;

-- ───────────────────────────── Bills and purchases ─────────────────────────────
-- p keys: kind (sale | purchase), status (purchase only: ordered | received), id (an ordered purchase being changed or received),
--   partyId, partyName (a name typed for a one-time customer), date, dueOn, supplierBillNo, taxInclusive, note, requestKey,
--   lines [{itemId, qty, rate, discountPct, gstPct}], paid, method
-- A bill takes its stock out and a received purchase brings its stock in, in the same step as the document. If one line
-- cannot go through, nothing is saved.
create or replace function public.inv_save_doc(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); s public.inv_settings; d public.inv_docs; t public.inv_parties; i public.inv_items; l jsonb;
        v_kind text := coalesce(p ->> 'kind', ''); v_status text; v_key uuid; v_date date; v_due date; v_incl boolean; v_inter boolean; v_party jsonb; v_id uuid;
        v_qty numeric; v_rate numeric; v_disc numeric; v_gst numeric; v_tx record; v_taxable numeric := 0; v_tax numeric := 0; v_total numeric; v_paid numeric; v_cost numeric; n int := 0;
begin
  if v_kind not in ('sale', 'purchase') then raise exception 'Choose a bill or a purchase.' using errcode = '22023'; end if;
  v_status := case when v_kind = 'sale' then 'final' else coalesce(nullif(p ->> 'status', ''), 'received') end;
  if v_kind = 'purchase' and v_status not in ('ordered', 'received') then raise exception 'A purchase is ordered or received.' using errcode = '22023'; end if;
  v_key := nullif(p ->> 'requestKey', '')::uuid;
  -- One document at a time for a business, so a double tap or two open windows cannot save twice or mix up the count
  perform pg_advisory_xact_lock(hashtextextended('inv:' || me.id::text, 0));
  if v_key is not null then
    select * into d from public.inv_docs where owner_id = me.id and request_key = v_key;
    if d.id is not null then return public.inv_doc_row(d) || jsonb_build_object('repeated', true); end if;
  end if;
  if jsonb_typeof(p -> 'lines') is distinct from 'array' or jsonb_array_length(p -> 'lines') = 0 then raise exception 'Add at least one item.' using errcode = '22023'; end if;
  if jsonb_array_length(p -> 'lines') > 200 then raise exception 'Up to 200 items on one document.' using errcode = '22023'; end if;
  s := public.inv_settings_of(me.id);
  v_date := public.inv_date(p, 'date', 'date', public.inv_today());
  if v_date > public.inv_today() then raise exception 'The date cannot be in the future.' using errcode = '22023'; end if;
  v_due := public.inv_date(p, 'dueOn', 'payment due date', null);
  if v_due < v_date then raise exception 'The payment due date is before the bill date.' using errcode = '22023'; end if;
  v_incl := coalesce((p ->> 'taxInclusive')::boolean, s.tax_inclusive);

  if nullif(p ->> 'partyId', '') is not null then
    select * into t from public.inv_parties where id = (p ->> 'partyId')::uuid and owner_id = me.id;
    if t.id is null or t.kind <> (case v_kind when 'sale' then 'customer' else 'supplier' end) then
      raise exception 'That % is not in your list.', case v_kind when 'sale' then 'customer' else 'supplier' end using errcode = 'P0002'; end if;
    v_party := jsonb_build_object('name', t.name, 'phone', t.phone, 'email', t.email, 'gstin', t.gstin, 'state', t.state, 'address', t.address);
  else
    if v_kind = 'purchase' then raise exception 'Choose the supplier.' using errcode = '22023'; end if;
    v_party := jsonb_build_object('name', coalesce(nullif(public.b2b_text(p, 'partyName', 160), ''), 'Cash customer'));
  end if;
  v_inter := s.state <> '' and coalesce(v_party ->> 'state', '') <> '' and s.state <> v_party ->> 'state';

  if nullif(p ->> 'id', '') is not null then
    select * into d from public.inv_docs where id = (p ->> 'id')::uuid and owner_id = me.id for update;
    if d.id is null then raise exception 'That purchase is not in your account.' using errcode = 'P0002'; end if;
    if d.kind <> 'purchase' or v_kind <> 'purchase' or d.status <> 'ordered' then
      raise exception 'Only an order that has not arrived can be changed. Cancel this one and make a new one instead.' using errcode = '22023'; end if;
    delete from public.inv_doc_lines where doc_id = d.id;
    v_id := d.id;
  else
    insert into public.inv_docs (owner_id, kind, ref, status, doc_date) values (me.id, v_kind,
      public.inv_next_ref(me.id, case v_kind when 'sale' then s.prefix else 'PUR' end, v_date), v_status, v_date) returning id into v_id;
  end if;

  -- Lock the items in one order, then go through the lines
  perform 1 from public.inv_items where owner_id = me.id and id in (select nullif(x ->> 'itemId', '')::uuid from jsonb_array_elements(p -> 'lines') x) order by id for update;
  for l in select x from jsonb_array_elements(p -> 'lines') x loop
    n := n + 1;
    select * into i from public.inv_items where id = nullif(l ->> 'itemId', '')::uuid and owner_id = me.id;
    if i.id is null then raise exception 'Line %: pick an item from your list.', n using errcode = 'P0002'; end if;
    if i.archived then raise exception '% is hidden. Bring it back first.', i.name using errcode = '22023'; end if;
    v_qty := round(public.inv_num(l, 'qty', i.name || ': quantity', 9999999999, 0), 3);
    if v_qty <= 0 then raise exception '%: enter a quantity above zero.', i.name using errcode = '22023'; end if;
    v_rate := round(public.inv_num(l, 'rate', i.name || ': rate', 99999999999), 2);
    if v_rate is null then raise exception '%: enter the rate.', i.name using errcode = '22023'; end if;
    v_disc := round(public.inv_num(l, 'discountPct', i.name || ': discount', 100, 0), 2);
    v_gst := round(public.inv_num(l, 'gstPct', i.name || ': GST', 50, i.gst_pct), 2);
    -- A business with no GSTIN does not charge GST, so its bills carry none
    if v_kind = 'sale' and s.gstin = '' then v_gst := 0; end if;
    select * into v_tx from public.inv_line_tax(v_qty, v_rate, v_disc, v_gst, v_incl, v_inter);
    v_taxable := v_taxable + v_tx.o_taxable; v_tax := v_tax + v_tx.o_tax;
    v_cost := i.cost_rupees;
    if v_kind = 'purchase' then
      -- With a GSTIN the GST paid comes back as credit, so the cost is before GST; without one it is part of the cost
      v_cost := round((v_tx.o_taxable + case when s.gstin = '' then v_tx.o_tax else 0 end) / v_qty, 2);
    end if;
    insert into public.inv_doc_lines (doc_id, owner_id, line_no, item_id, name, sku, hsn, unit, qty, rate, discount_pct, gst_pct, taxable, tax, unit_cost)
    values (v_id, me.id, n, i.id, i.name, i.sku, i.hsn, i.unit, v_qty, v_rate, v_disc, v_gst, v_tx.o_taxable, v_tx.o_tax, v_cost);
    if v_kind = 'sale' then
      if i.qty < v_qty then raise exception '%: only % % in stock.', i.name, trim_scale(greatest(i.qty, 0)), i.unit using errcode = '22023'; end if;
      update public.inv_items set qty = qty - v_qty, updated_at = now() where id = i.id returning * into i;
      insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note, doc_id)
      select me.id, i.id, 'out', v_qty, i.qty, 'Bill ' || ref, v_id from public.inv_docs where id = v_id;
    elsif v_status = 'received' then
      -- The item's cost becomes the average of what was in stock and what arrived
      update public.inv_items set cost_rupees = case when cost_rupees is null or qty <= 0 then v_cost else round((qty * cost_rupees + v_qty * v_cost) / (qty + v_qty), 2) end,
        qty = qty + v_qty, updated_at = now() where id = i.id returning * into i;
      insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note, doc_id)
      select me.id, i.id, 'in', v_qty, i.qty, 'Purchase ' || ref, v_id from public.inv_docs where id = v_id;
    end if;
  end loop;

  v_total := round(v_taxable + v_tax, 0);
  if v_total > 9999999999999 then raise exception 'The total is too large.' using errcode = '22023'; end if;
  update public.inv_docs set status = v_status, party_id = t.id, party = v_party, seller = public.inv_settings_json(s) - 'saved' - 'taxInclusive' - 'prefix', doc_date = v_date, due_on = v_due,
    supplier_bill_no = case v_kind when 'purchase' then public.b2b_text(p, 'supplierBillNo', 60) else '' end, tax_inclusive = v_incl, inter_state = v_inter,
    taxable = v_taxable, tax = v_tax, round_off = v_total - v_taxable - v_tax, total = v_total, note = public.b2b_text(p, 'note', 600), request_key = v_key, updated_at = now()
  where id = v_id returning * into d;
  v_paid := round(public.inv_num(p, 'paid', 'Amount paid', 9999999999999, 0), 2);
  if v_status = 'ordered' and v_paid > 0 then raise exception 'Add the payment when the goods arrive.' using errcode = '22023'; end if;
  if v_paid > 0 then
    perform public.inv_add_payment(jsonb_build_object('docId', d.id, 'amount', v_paid::text, 'method', coalesce(p ->> 'method', 'cash'), 'paidOn', v_date));
    select * into d from public.inv_docs where id = v_id;
  end if;
  return public.inv_doc_row(d);
end $$;

-- Cancel a bill (its stock comes back) or a purchase (its stock goes out again). The document stays, marked cancelled.
create or replace function public.inv_cancel_doc(p_id uuid, p_reason text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); d public.inv_docs; l public.inv_doc_lines; i public.inv_items; v_old numeric;
begin
  perform pg_advisory_xact_lock(hashtextextended('inv:' || me.id::text, 0));
  select * into d from public.inv_docs where id = p_id and owner_id = me.id for update;
  if d.id is null then raise exception 'That document is not in your account.' using errcode = 'P0002'; end if;
  if d.status = 'cancelled' then return public.inv_doc_row(d); end if;
  if d.status in ('final', 'received') then
    perform 1 from public.inv_items where owner_id = me.id and id in (select item_id from public.inv_doc_lines where doc_id = d.id) order by id for update;
    for l in select * from public.inv_doc_lines where doc_id = d.id and item_id is not null order by line_no desc loop
      select * into i from public.inv_items where id = l.item_id;
      if d.kind = 'sale' then
        update public.inv_items set qty = qty + l.qty, updated_at = now() where id = i.id returning * into i;
        insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note, doc_id) values (me.id, i.id, 'in', l.qty, i.qty, 'Cancelled bill ' || d.ref, d.id);
      else
        if i.qty < l.qty then raise exception '%: only % % left, so this purchase cannot be taken back. Some of it was already used or sold.', i.name, trim_scale(greatest(i.qty, 0)), i.unit using errcode = '22023'; end if;
        -- Take this purchase back out of the average cost where the sums allow it
        v_old := case when i.qty > l.qty and i.cost_rupees is not null and l.unit_cost is not null then round((i.qty * i.cost_rupees - l.qty * l.unit_cost) / (i.qty - l.qty), 2) end;
        update public.inv_items set qty = qty - l.qty, cost_rupees = case when v_old > 0 then v_old else cost_rupees end, updated_at = now() where id = i.id returning * into i;
        insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note, doc_id) values (me.id, i.id, 'out', l.qty, i.qty, 'Cancelled purchase ' || d.ref, d.id);
      end if;
    end loop;
  end if;
  update public.inv_docs set status = 'cancelled', cancelled_at = now(), cancel_reason = left(trim(coalesce(p_reason, '')), 300), updated_at = now() where id = d.id returning * into d;
  return public.inv_doc_row(d);
end $$;

create or replace function public.inv_add_payment(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); d public.inv_docs; v numeric := round(public.inv_num(p, 'amount', 'Amount', 9999999999999, 0), 2); v_on date;
begin
  select * into d from public.inv_docs where id = nullif(p ->> 'docId', '')::uuid and owner_id = me.id for update;
  if d.id is null then raise exception 'That document is not in your account.' using errcode = 'P0002'; end if;
  if d.status not in ('final', 'received') then raise exception 'Payments go on a bill or a received purchase.' using errcode = '22023'; end if;
  if v <= 0 then raise exception 'Enter an amount above zero.' using errcode = '22023'; end if;
  if v > d.total - d.paid then raise exception 'Only ₹% is left to pay.', trim_scale(d.total - d.paid) using errcode = '22023'; end if;
  if coalesce(p ->> 'method', '') not in ('cash', 'upi', 'bank', 'card', 'cheque', 'other') then raise exception 'Choose how it was paid.' using errcode = '22023'; end if;
  v_on := public.inv_date(p, 'paidOn', 'payment date', public.inv_today());
  if v_on > public.inv_today() then raise exception 'The payment date cannot be in the future.' using errcode = '22023'; end if;
  insert into public.inv_payments (owner_id, doc_id, amount, method, paid_on, note) values (me.id, d.id, v, p ->> 'method', v_on, public.b2b_text(p, 'note', 200));
  update public.inv_docs set paid = paid + v, updated_at = now() where id = d.id returning * into d;
  return public.inv_doc_row(d);
end $$;

-- Take off a payment entered by mistake
create or replace function public.inv_remove_payment(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); d public.inv_docs; v_doc uuid; v numeric;
begin
  select doc_id into v_doc from public.inv_payments where id = p_id and owner_id = me.id;
  if v_doc is null then raise exception 'That payment is not there any more.' using errcode = 'P0002'; end if;
  select * into d from public.inv_docs where id = v_doc for update;
  if d.status = 'cancelled' then raise exception 'This one is cancelled, so its payments stay as they were.' using errcode = '22023'; end if;
  delete from public.inv_payments where id = p_id returning amount into v;
  if v is null then raise exception 'That payment is not there any more.' using errcode = 'P0002'; end if;
  update public.inv_docs set paid = paid - v, updated_at = now() where id = d.id returning * into d;
  return public.inv_doc_row(d);
end $$;

-- p keys: kind, q, show (all | due | ordered | cancelled), partyId. The newest 300 that fit, and how many fit in all.
create or replace function public.inv_docs_list(p jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_q text := lower(trim(coalesce(p ->> 'q', ''))); v_show text := coalesce(nullif(p ->> 'show', ''), 'all');
begin
  return (with f as (
    select d.* from public.inv_docs d where d.owner_id = me.id and (coalesce(p ->> 'kind', '') = '' or d.kind = p ->> 'kind')
      and (nullif(p ->> 'partyId', '') is null or d.party_id = (p ->> 'partyId')::uuid)
      and case v_show when 'due' then d.status in ('final', 'received') and d.total > d.paid when 'ordered' then d.status = 'ordered'
                      when 'cancelled' then d.status = 'cancelled' else true end
      and (v_q = '' or strpos(lower(d.ref), v_q) > 0 or strpos(lower(coalesce(d.party ->> 'name', '')), v_q) > 0 or strpos(lower(d.supplier_bill_no), v_q) > 0))
    select jsonb_build_object('total', (select count(*) from f),
      'rows', coalesce((select jsonb_agg(public.inv_doc_row(x::public.inv_docs) order by x.doc_date desc, x.created_at desc) from (select * from f order by doc_date desc, created_at desc limit 300) x), '[]'::jsonb)));
end $$;

create or replace function public.inv_doc(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); d public.inv_docs;
begin
  select * into d from public.inv_docs where id = p_id and owner_id = me.id;
  if d.id is null then raise exception 'This is not in your account.' using errcode = 'P0002'; end if;
  return public.inv_doc_row(d) || jsonb_build_object('partyFull', d.party, 'seller', d.seller, 'taxInclusive', d.tax_inclusive, 'interState', d.inter_state,
    'taxable', d.taxable, 'tax', d.tax, 'roundOff', d.round_off, 'note', d.note, 'cancelReason', d.cancel_reason, 'cancelledAt', d.cancelled_at, 'createdAt', d.created_at,
    'lines', coalesce((select jsonb_agg(jsonb_build_object('itemId', l.item_id, 'name', l.name, 'sku', l.sku, 'hsn', l.hsn, 'unit', l.unit, 'qty', l.qty, 'rate', l.rate,
                         'discountPct', l.discount_pct, 'gstPct', l.gst_pct, 'taxable', l.taxable, 'tax', l.tax) order by l.line_no) from public.inv_doc_lines l where l.doc_id = d.id), '[]'::jsonb),
    'payments', coalesce((select jsonb_agg(jsonb_build_object('id', y.id, 'amount', y.amount, 'method', y.method, 'paidOn', y.paid_on, 'note', y.note) order by y.paid_on, y.id)
                          from public.inv_payments y where y.doc_id = d.id), '[]'::jsonb));
end $$;

-- ───────────────────────────── Overview and reports ─────────────────────────────
create or replace function public.inv_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_from date := date_trunc('month', public.inv_today())::date;
begin
  return jsonb_build_object(
    'items', (select count(*) from public.inv_items where owner_id = me.id and not archived),
    'low', (select count(*) from public.inv_items where owner_id = me.id and not archived and reorder_level > 0 and qty <= reorder_level),
    'out', (select count(*) from public.inv_items where owner_id = me.id and not archived and qty <= 0),
    'stockValue', (select coalesce(round(sum(qty * coalesce(cost_rupees, 0)), 2), 0) from public.inv_items where owner_id = me.id and not archived),
    'noCost', (select count(*) from public.inv_items where owner_id = me.id and not archived and qty > 0 and cost_rupees is null),
    'salesMonth', (select coalesce(sum(total), 0) from public.inv_docs where owner_id = me.id and kind = 'sale' and status = 'final' and doc_date >= v_from),
    'billsMonth', (select count(*) from public.inv_docs where owner_id = me.id and kind = 'sale' and status = 'final' and doc_date >= v_from),
    'receivable', (select coalesce(sum(total - paid), 0) from public.inv_docs where owner_id = me.id and kind = 'sale' and status = 'final'),
    'payable', (select coalesce(sum(total - paid), 0) from public.inv_docs where owner_id = me.id and kind = 'purchase' and status = 'received'),
    'overdue', (select count(*) from public.inv_docs where owner_id = me.id and status in ('final', 'received') and total > paid and due_on < public.inv_today()),
    'onOrder', (select count(*) from public.inv_docs where owner_id = me.id and status = 'ordered'),
    -- Low items, with what is already on order and a quantity that brings them to twice the reorder level
    'lowItems', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'unit', x.unit, 'qty', x.qty, 'reorderLevel', x.reorder_level, 'onOrder', x.coming,
                            'suggest', greatest(ceil(x.reorder_level * 2 - greatest(x.qty, 0) - x.coming), 0)) order by x.qty / x.reorder_level, x.name)
                          from (select i.id, i.name, i.unit, i.qty, i.reorder_level,
                                  coalesce((select sum(l.qty) from public.inv_doc_lines l join public.inv_docs d on d.id = l.doc_id where l.item_id = i.id and d.status = 'ordered'), 0) as coming
                                from public.inv_items i where i.owner_id = me.id and not i.archived and i.reorder_level > 0 and i.qty <= i.reorder_level
                                order by i.qty / i.reorder_level, i.name limit 100) x), '[]'::jsonb),
    'recent', coalesce((select jsonb_agg(public.inv_doc_row(r::public.inv_docs) order by r.created_at desc) from (select * from public.inv_docs where owner_id = me.id order by created_at desc limit 6) r), '[]'::jsonb));
end $$;

-- Sales, profit, purchases and GST between two dates. Cancelled documents and orders that have not arrived are left out.
create or replace function public.inv_report(p_from date, p_to date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  if p_from is null or p_to is null or p_to < p_from then raise exception 'Check the dates.' using errcode = '22023'; end if;
  if p_to - p_from > 1100 then raise exception 'Choose up to three years.' using errcode = '22023'; end if;
  return (with d as (select * from public.inv_docs where owner_id = me.id and status in ('final', 'received') and doc_date between p_from and p_to),
       l as (select l.*, d.kind, d.inter_state from public.inv_doc_lines l join d on d.id = l.doc_id)
    select jsonb_build_object(
      'from', p_from, 'to', p_to,
      'sales', (select coalesce(sum(total), 0) from d where kind = 'sale'), 'bills', (select count(*) from d where kind = 'sale'),
      'salesBeforeTax', (select coalesce(sum(taxable), 0) from d where kind = 'sale'),
      'purchases', (select coalesce(sum(total), 0) from d where kind = 'purchase'), 'purchaseCount', (select count(*) from d where kind = 'purchase'),
      'received', (select coalesce(sum(paid), 0) from d where kind = 'sale'),
      -- Profit counts only lines whose cost was known when they were sold
      'profit', (select coalesce(sum(taxable - round(qty * unit_cost, 2)), 0) from l where kind = 'sale' and unit_cost is not null),
      'linesNoCost', (select count(*) from l where kind = 'sale' and unit_cost is null),
      'gst', coalesce((select jsonb_agg(jsonb_build_object('kind', g.kind, 'gstPct', g.gst_pct, 'taxable', g.taxable, 'cgst', g.half, 'sgst', g.half, 'igst', g.igst) order by g.kind desc, g.gst_pct)
                       from (select kind, gst_pct, sum(taxable) as taxable, coalesce(sum(tax) filter (where not inter_state), 0) / 2 as half, coalesce(sum(tax) filter (where inter_state), 0) as igst
                             from l where gst_pct > 0 group by kind, gst_pct) g), '[]'::jsonb),
      'top', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'unit', x.unit, 'qty', x.qty, 'sales', x.sales, 'profit', x.profit) order by x.sales desc, x.name)
                       from (select coalesce(i.name, min(l.name)) as name, min(l.unit) as unit, sum(l.qty) as qty, sum(l.taxable) as sales,
                                    case when bool_and(l.unit_cost is not null) then sum(l.taxable - round(l.qty * l.unit_cost, 2)) end as profit
                             from l left join public.inv_items i on i.id = l.item_id where l.kind = 'sale' group by l.item_id, i.name order by sum(l.taxable) desc limit 50) x), '[]'::jsonb),
      -- In stock but not sold in these dates
      'notMoving', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'unit', x.unit, 'qty', x.qty, 'value', x.value) order by x.value desc nulls last, x.name)
                             from (select i.name, i.unit, i.qty, round(i.qty * i.cost_rupees, 2) as value from public.inv_items i
                                   where i.owner_id = me.id and not i.archived and i.qty > 0 and i.id not in (select l.item_id from l where l.kind = 'sale' and l.item_id is not null)
                                   order by i.qty * coalesce(i.cost_rupees, 0) desc limit 50) x), '[]'::jsonb),
      'byMonth', coalesce((select jsonb_agg(jsonb_build_object('month', m.month, 'sales', m.sales, 'purchases', m.purchases) order by m.month)
                           from (select to_char(doc_date, 'YYYY-MM') as month, coalesce(sum(total) filter (where kind = 'sale'), 0) as sales, coalesce(sum(total) filter (where kind = 'purchase'), 0) as purchases
                                 from d group by 1) m), '[]'::jsonb)));
end $$;

-- ───────────────────────────── What View details says ─────────────────────────────
-- Filled only while it is still empty; the Superadmin can change it in Operations → Offerings
update public.catalog_items set details = jsonb_build_object(
    'intro', 'Know what you have, what is running low, who owes you and what you earned. Inventory opens straight from My Dashboard, on a phone or a computer.',
    'steps', jsonb_build_array('Add your items, one by one or from a sheet', 'Record purchases and the stock goes up', 'Make a bill and the stock comes down', 'See what is low, what is due and your profit'),
    'benefits', jsonb_build_array('Stock counts that follow every bill and purchase', 'Bills with GST that you can print or save as PDF', 'Money due from customers and to suppliers', 'Only your login can see it'))
where pillar = 'run' and key = 'inventory' and details = '{}'::jsonb;

-- ───────────────────────────── Grants ─────────────────────────────
do $$
declare f text;
begin
  foreach f in array array['inv_list(text,boolean)', 'inv_save_item(jsonb)', 'inv_archive_item(uuid,boolean)', 'inv_import_items(jsonb)', 'inv_moves_list(uuid)', 'inv_settings_get()',
    'inv_save_settings(jsonb)', 'inv_parties_list(boolean)', 'inv_save_party(jsonb)', 'inv_save_doc(jsonb)', 'inv_cancel_doc(uuid,text)', 'inv_add_payment(jsonb)',
    'inv_remove_payment(bigint)', 'inv_docs_list(jsonb)', 'inv_doc(uuid)', 'inv_overview()', 'inv_report(date,date)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  -- Helpers are only for the functions above
  foreach f in array array['inv_settings_of(uuid)', 'inv_next_ref(uuid,text,date)', 'inv_settings_json(public.inv_settings)', 'inv_doc_row(public.inv_docs)', 'inv_today()',
    'inv_num(jsonb,text,text,numeric,numeric)', 'inv_date(jsonb,text,text,date)', 'inv_gstin(jsonb)', 'inv_line_tax(numeric,numeric,numeric,numeric,boolean,boolean)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;

-- ════════════ Part 22: other platforms send items, stock, sales and purchases into the inventory over HTTP ════════════

-- Part 22 (v0.19, Rules R35): other platforms send data into the inventory over HTTP.
-- A business adds a platform (its website, shop app, accounting software) and gets a key for it. With that key the platform sends
-- items, stock changes, sales and purchases to /api/v1/..., which calls inv_api() below. Everything goes through the same functions
-- the Inventory page uses, as the business that owns the key, so the same rules hold and no other business can be reached.
-- Adds only: nothing that is already in the inventory changes.

-- ───────────────────────────── Tables ─────────────────────────────
-- The key itself is never stored, only its SHA-256. It is 244 random bits, so the hash can't be turned back.
create table if not exists public.inv_api_sources (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  key_hash text not null unique,
  key_hint text not null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  key_made_at timestamptz not null default now(),
  last_used_at timestamptz,
  win_start timestamptz not null default now(),
  win_count int not null default 0
);
create unique index if not exists inv_api_sources_owner_name_idx on public.inv_api_sources (owner_id, lower(name));

-- The sender's own number for each sale, purchase or stock change, so the same one sent twice is saved once
create table if not exists public.inv_api_refs (
  source_id uuid not null references public.inv_api_sources (id) on delete cascade,
  kind text not null check (kind in ('stock', 'sales', 'purchases')),
  reference text not null,
  body_hash text not null,
  doc_id uuid references public.inv_docs (id) on delete set null,
  result jsonb not null,
  created_at timestamptz not null default now(),
  primary key (source_id, kind, reference)
);
create index if not exists inv_api_refs_doc_idx on public.inv_api_refs (doc_id) where doc_id is not null;

-- What arrived and whether it was saved, shown to the business. What was sent is not kept here, only the reference.
create table if not exists public.inv_api_log (
  id bigserial primary key,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  source_id uuid not null references public.inv_api_sources (id) on delete cascade,
  kind text not null,
  reference text not null default '',
  ok boolean not null,
  message text not null default '',
  doc_id uuid references public.inv_docs (id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists inv_api_log_owner_idx on public.inv_api_log (owner_id, id desc);
create index if not exists inv_api_log_source_idx on public.inv_api_log (source_id, id desc);
create index if not exists inv_api_log_doc_idx on public.inv_api_log (doc_id) where doc_id is not null;

-- No browser reads or writes these directly; the functions below are the only way in
do $$
declare t text;
begin
  foreach t in array array['inv_api_sources', 'inv_api_refs', 'inv_api_log'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
  end loop;
end $$;
revoke all on sequence public.inv_api_log_id_seq from public, anon, authenticated;

-- ───────────────────────────── The business's side: platforms and keys ─────────────────────────────
create or replace function public.inv_api_new_secret() returns text
language sql volatile set search_path = public as $$
  select 'jtc_' || replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
$$;
create or replace function public.inv_api_hash(p text) returns text
language sql immutable set search_path = public as $$ select encode(sha256(convert_to(p, 'UTF8')), 'hex') $$;

create or replace function public.inv_api_list() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles := public.tools_me();
begin
  return jsonb_build_object(
    'platforms', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'hint', s.key_hint, 'active', s.active, 'lastUsedAt', s.last_used_at) order by s.active desc, lower(s.name))
                           from public.inv_api_sources s where s.owner_id = me.id), '[]'::jsonb),
    'log', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'platform', s.name, 'kind', l.kind, 'reference', l.reference, 'ok', l.ok, 'message', l.message, 'docId', l.doc_id, 'at', l.created_at) order by l.id desc)
                     from (select * from public.inv_api_log where owner_id = me.id order by id desc limit 50) l join public.inv_api_sources s on s.id = l.source_id), '[]'::jsonb));
end $$;

-- The answer is the only time the key is shown
create or replace function public.inv_api_add(p_name text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_name text := left(trim(coalesce(p_name, '')), 60); v_key text := public.inv_api_new_secret(); v_id uuid;
begin
  if v_name = '' then raise exception 'Enter the platform''s name.' using errcode = '22023'; end if;
  if (select count(*) from public.inv_api_sources where owner_id = me.id) >= 20 then raise exception 'Up to 20 platforms.' using errcode = '22023'; end if;
  insert into public.inv_api_sources (owner_id, name, key_hash, key_hint) values (me.id, v_name, public.inv_api_hash(v_key), right(v_key, 4)) returning id into v_id;
  return jsonb_build_object('id', v_id, 'name', v_name, 'key', v_key);
exception when unique_violation then raise exception 'You already have a platform with that name.' using errcode = '23505';
end $$;

-- A new key for the same platform. The old key stops at once; what it already sent still counts as sent.
create or replace function public.inv_api_new_key(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v_key text := public.inv_api_new_secret(); v_name text;
begin
  update public.inv_api_sources set key_hash = public.inv_api_hash(v_key), key_hint = right(v_key, 4), key_made_at = now(), active = true
  where id = p_id and owner_id = me.id returning name into v_name;
  if v_name is null then raise exception 'That platform is not in your account.' using errcode = 'P0002'; end if;
  return jsonb_build_object('id', p_id, 'name', v_name, 'key', v_key);
end $$;

create or replace function public.inv_api_stop(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles := public.tools_me(); v uuid;
begin
  update public.inv_api_sources set active = false where id = p_id and owner_id = me.id returning id into v;
  if v is null then raise exception 'That platform is not in your account.' using errcode = 'P0002'; end if;
  return jsonb_build_object('id', v);
end $$;

-- ───────────────────────────── Reading what was sent ─────────────────────────────
-- A misspelt or unknown field is refused by name, so nothing is lost without anyone noticing
create or replace function public.inv_api_check(p jsonb, p_where text, p_plain text[], p_nested text[] default '{}') returns void
language plpgsql immutable set search_path = public as $$
declare k text; v jsonb;
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception '% must be a JSON object, like {"sku": "A1"}.', p_where using errcode = '22023'; end if;
  for k, v in select * from jsonb_each(p) loop
    if k = any (p_nested) then continue; end if;
    if not k = any (p_plain) then raise exception '% has an unknown field "%". It can have: %.', p_where, left(k, 40), array_to_string(p_plain || p_nested, ', ') using errcode = '22023'; end if;
    if jsonb_typeof(v) in ('object', 'array') then raise exception '%: "%" must be plain text or a number.', p_where, k using errcode = '22023'; end if;
  end loop;
end $$;

-- A date, or a date with a time such as 2027-01-02T20:30:00Z, as the day in India
create or replace function public.inv_api_day(p jsonb, p_key text) returns text
language plpgsql stable set search_path = public as $$
declare v text := trim(coalesce(p ->> p_key, ''));
begin
  if v ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}[T ][0-9]{2}:[0-9]{2}' then
    if v ~ '(Z|[+-][0-9]{2}:?[0-9]{2})$' then return ((v::timestamptz) at time zone 'Asia/Kolkata')::date::text; end if;
    return left(v, 10);
  end if;
  if v <> '' and v !~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$' then raise exception '"%" must be a date like 2027-01-31.', p_key using errcode = '22023'; end if;
  return v;
exception when datetime_field_overflow or invalid_datetime_format then raise exception '"%" must be a date like 2027-01-31.', p_key using errcode = '22023';
end $$;

create or replace function public.inv_api_item(p_owner uuid, p_line jsonb, p_where text) returns public.inv_items
language plpgsql stable security definer set search_path = public as $$
declare v_sku text := trim(coalesce(p_line ->> 'sku', '')); i public.inv_items;
begin
  if v_sku = '' then raise exception '%: "sku" is missing.', p_where using errcode = '22023'; end if;
  select * into i from public.inv_items where owner_id = p_owner and lower(sku) = lower(v_sku) and sku <> '';
  if i.id is null then raise exception '%: no item has the SKU "%". Send it to /items first.', p_where, left(v_sku, 60) using errcode = 'P0002'; end if;
  return i;
end $$;

-- A state by its GST code (08), name (Rajasthan) or short form (RJ)
create or replace function public.inv_api_state(p text) returns text
language plpgsql immutable set search_path = public as $$
declare v text := lower(regexp_replace(trim(replace(coalesce(p, ''), '&', 'and')), '\s+', ' ', 'g')); v_code text;
        m constant jsonb := '{"jammu and kashmir": "01", "jk": "01", "himachal pradesh": "02", "hp": "02", "punjab": "03", "pb": "03", "chandigarh": "04", "ch": "04", "uttarakhand": "05", "uk": "05", "ut": "05", "haryana": "06", "hr": "06", "delhi": "07", "dl": "07", "rajasthan": "08", "rj": "08", "uttar pradesh": "09", "up": "09", "bihar": "10", "br": "10", "sikkim": "11", "sk": "11", "arunachal pradesh": "12", "ar": "12", "nagaland": "13", "nl": "13", "manipur": "14", "mn": "14", "mizoram": "15", "mz": "15", "tripura": "16", "tr": "16", "meghalaya": "17", "ml": "17", "assam": "18", "as": "18", "west bengal": "19", "wb": "19", "jharkhand": "20", "jh": "20", "odisha": "21", "od": "21", "or": "21", "orissa": "21", "chhattisgarh": "22", "cg": "22", "ct": "22", "madhya pradesh": "23", "mp": "23", "gujarat": "24", "gj": "24", "dadra and nagar haveli and daman and diu": "26", "dn": "26", "dd": "26", "dh": "26", "maharashtra": "27", "mh": "27", "karnataka": "29", "ka": "29", "goa": "30", "ga": "30", "lakshadweep": "31", "ld": "31", "kerala": "32", "kl": "32", "tamil nadu": "33", "tn": "33", "puducherry": "34", "py": "34", "pondicherry": "34", "andaman and nicobar islands": "35", "an": "35", "telangana": "36", "ts": "36", "tg": "36", "andhra pradesh": "37", "ap": "37", "ladakh": "38", "la": "38", "other territory": "97"}';
begin
  if v = '' then return ''; end if;
  v_code := case when v ~ '^[0-9]{1,2}$' then lpad(v, 2, '0') else m ->> v end;
  if v_code is null or not exists (select 1 from jsonb_each_text(m) where value = v_code) then
    raise exception '"state" is not an Indian state: "%". Send its name, or its GST code such as 08.', left(p, 40) using errcode = '22023'; end if;
  return v_code;
end $$;

-- The customer or supplier that was named: the one already in the list, or a new one.
-- The same GSTIN is the same party; otherwise the same name, as long as the phone numbers don't differ.
create or replace function public.inv_api_party(p_owner uuid, p_kind text, p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid; v_gst text; v_name text := public.b2b_text(p, 'name', 160); v_phone text := right(regexp_replace(coalesce(p ->> 'phone', ''), '[^0-9]', '', 'g'), 10);
begin
  perform public.inv_api_check(p, '"' || p_kind || '"', array['name', 'phone', 'email', 'gstin', 'state', 'address']);
  v_gst := public.inv_gstin(p);
  if v_gst <> '' then
    select id into v from public.inv_parties where owner_id = p_owner and kind = p_kind and gstin = v_gst order by archived, created_at limit 1;
    if v is not null then return v; end if;
  end if;
  if v_name = '' then raise exception '"%" needs a name.', p_kind using errcode = '22023'; end if;
  select id into v from public.inv_parties
  where owner_id = p_owner and kind = p_kind and lower(name) = lower(v_name) and (v_gst = '' or gstin = '')
    and (v_phone = '' or phone = '' or right(regexp_replace(phone, '[^0-9]', '', 'g'), 10) = v_phone)
  order by archived, (v_phone <> '' and right(regexp_replace(phone, '[^0-9]', '', 'g'), 10) = v_phone) desc, created_at limit 1;
  if v is not null and v_gst = '' then return v; end if;
  return (public.inv_save_party(p || jsonb_build_object('kind', p_kind, 'state', public.inv_api_state(p ->> 'state'))) ->> 'id')::uuid;
end $$;

-- ───────────────────────────── What a platform can send ─────────────────────────────
-- Items: new ones are added; one whose SKU is already there gets the details that were sent and keeps its stock
create or replace function public.inv_api_items(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_rows jsonb; r jsonb; x jsonb; n int := 0; v_added int := 0; v_updated int := 0; v_err jsonb := '[]'::jsonb;
begin
  if jsonb_typeof(p) = 'object' and p ? 'items' then perform public.inv_api_check(p, 'The message', '{}', array['items']); v_rows := p -> 'items'; else v_rows := p; end if;
  if jsonb_typeof(v_rows) = 'object' then v_rows := jsonb_build_array(v_rows); end if;
  if jsonb_typeof(v_rows) is distinct from 'array' or jsonb_array_length(v_rows) = 0 then raise exception 'Send one item, or "items" with a list.' using errcode = '22023'; end if;
  if jsonb_array_length(v_rows) > 500 then raise exception 'Up to 500 items at a time.' using errcode = '22023'; end if;
  for r in select e from jsonb_array_elements(v_rows) e loop
    n := n + 1;
    begin
      perform public.inv_api_check(r, 'Item ' || n, array['sku', 'name', 'category', 'unit', 'qty', 'warn_at', 'cost', 'price', 'gst', 'hsn', 'place']);
      if trim(coalesce(r ->> 'sku', '')) = '' then raise exception '"sku" is missing.' using errcode = '22023'; end if;
      x := public.inv_import_items(jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('sku', r ->> 'sku', 'name', r ->> 'name', 'category', r ->> 'category', 'unit', r ->> 'unit', 'qty', r ->> 'qty',
        'reorderLevel', r ->> 'warn_at', 'costRupees', r ->> 'cost', 'priceRupees', r ->> 'price', 'gstPct', r ->> 'gst', 'hsn', r ->> 'hsn', 'location', r ->> 'place'))));
      if jsonb_array_length(x -> 'errors') > 0 then raise exception '%', x #>> '{errors,0,error}' using errcode = '22023'; end if;
      v_added := v_added + (x ->> 'added')::int; v_updated := v_updated + (x ->> 'updated')::int;
    exception when sqlstate '22023' or sqlstate 'P0002' or sqlstate '23505' then
      v_err := v_err || jsonb_build_object('row', n, 'sku', left(coalesce(case when jsonb_typeof(r) = 'object' then r ->> 'sku' end, ''), 60), 'message', sqlerrm);
    end;
  end loop;
  return jsonb_build_object('ok', v_added + v_updated > 0, 'added', v_added, 'updated', v_updated, 'refused', v_err);
end $$;

-- Stock in, out, or a count that replaces the number. One change, or "lines" with several that go in together or not at all.
create or replace function public.inv_api_stock(p_owner uuid, p jsonb, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_lines jsonb; l jsonb; i public.inv_items; n int := 0; v_type text; v_qty numeric; r jsonb; v_out jsonb := '[]'::jsonb; w text;
begin
  perform public.inv_api_check(p, 'The message', array['reference', 'note', 'sku', 'type', 'qty'], array['lines']);
  v_lines := case when p ? 'lines' then p -> 'lines' else jsonb_build_array(jsonb_build_object('sku', p -> 'sku', 'type', p -> 'type', 'qty', p -> 'qty')) end;
  if jsonb_typeof(v_lines) is distinct from 'array' or jsonb_array_length(v_lines) = 0 then raise exception '"lines" must be a list.' using errcode = '22023'; end if;
  if jsonb_array_length(v_lines) > 200 then raise exception 'Up to 200 lines at a time.' using errcode = '22023'; end if;
  for l in select e from jsonb_array_elements(v_lines) e loop
    n := n + 1; w := 'Line ' || n;
    perform public.inv_api_check(l, w, array['sku', 'type', 'qty']);
    i := public.inv_api_item(p_owner, l, w);
    v_type := lower(trim(coalesce(l ->> 'type', '')));
    if v_type not in ('in', 'out', 'count') then raise exception '%: "type" must be in, out or count.', w using errcode = '22023'; end if;
    v_qty := round(public.inv_num(l, 'qty', w || ': qty', 9999999999), 3);
    if v_qty is null then raise exception '%: "qty" is missing.', w using errcode = '22023'; end if;
    begin r := public.inv_move(i.id, case v_type when 'count' then 'adjust' else v_type end, v_qty, p_note);
    exception when sqlstate '22023' then raise exception '% (%): %', w, i.sku, sqlerrm using errcode = '22023'; end;
    v_out := v_out || jsonb_build_object('sku', i.sku, 'in_stock', trim_scale((r ->> 'qty')::numeric));
  end loop;
  return jsonb_build_object('ok', true, 'lines', v_out);
end $$;

-- A sale makes a bill and a purchase brings stock in, exactly as on the page
create or replace function public.inv_api_doc(p_owner uuid, p_kind text, p jsonb, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_party_key text := case p_kind when 'sale' then 'customer' else 'supplier' end; v_lines jsonb := '[]'::jsonb; l jsonb; i public.inv_items; n int := 0; v_price text; w text;
        v_doc jsonb; v_id uuid; d public.inv_docs; v_paid numeric; v_incl text := lower(trim(coalesce(p ->> 'prices_include_gst', '')));
begin
  perform public.inv_api_check(p, 'The message', array['reference', 'date', 'due_date', 'prices_include_gst', 'paid', 'method', 'note'] || case p_kind when 'sale' then '{}'::text[] else array['status', 'bill_number'] end, array[v_party_key, 'lines']);
  if jsonb_typeof(p -> 'lines') is distinct from 'array' or jsonb_array_length(p -> 'lines') = 0 then raise exception '"lines" must be a list with at least one item.' using errcode = '22023'; end if;
  if jsonb_array_length(p -> 'lines') > 200 then raise exception 'Up to 200 lines at a time.' using errcode = '22023'; end if;
  if v_incl not in ('', 'true', 'false') then raise exception '"prices_include_gst" must be true or false.' using errcode = '22023'; end if;
  for l in select e from jsonb_array_elements(p -> 'lines') e loop
    n := n + 1; w := 'Line ' || n;
    perform public.inv_api_check(l, w, array['sku', 'qty', 'price', 'discount', 'gst']);
    i := public.inv_api_item(p_owner, l, w);
    v_price := nullif(trim(coalesce(l ->> 'price', '')), '');
    if v_price is null and p_kind = 'sale' then v_price := i.price_rupees::text; end if;
    if v_price is null then raise exception '% (%): "price" is missing.', w, i.sku using errcode = '22023'; end if;
    v_lines := v_lines || jsonb_strip_nulls(jsonb_build_object('itemId', i.id, 'qty', l ->> 'qty', 'rate', v_price, 'discountPct', l ->> 'discount', 'gstPct', l ->> 'gst'));
  end loop;
  v_paid := round(public.inv_num(p, 'paid', '"paid"', 9999999999999, 0), 2);
  v_doc := jsonb_build_object('kind', p_kind, 'lines', v_lines, 'date', public.inv_api_day(p, 'date'), 'dueOn', public.inv_api_day(p, 'due_date'), 'note', p_note);
  if v_incl <> '' then v_doc := v_doc || jsonb_build_object('taxInclusive', v_incl::boolean); end if;
  if p_kind = 'purchase' then v_doc := v_doc || jsonb_build_object('status', lower(trim(coalesce(p ->> 'status', 'received'))), 'supplierBillNo', p ->> 'bill_number'); end if;
  if jsonb_typeof(coalesce(p -> v_party_key, 'null'::jsonb)) <> 'null' then
    v_doc := v_doc || jsonb_build_object('partyId', public.inv_api_party(p_owner, v_party_key, p -> v_party_key));
  elsif p_kind = 'purchase' then raise exception '"supplier" is missing.' using errcode = '22023'; end if;
  v_id := (public.inv_save_doc(v_doc) ->> 'id')::uuid;
  select * into d from public.inv_docs where id = v_id;
  if v_paid > 0 then
    -- Totals are rounded to the rupee, so an amount within a rupee of the total is the whole total
    if abs(v_paid - d.total) < 1 then v_paid := d.total; end if;
    if v_paid > d.total then raise exception '"paid" is ₹% but the items come to ₹%. Leave delivery and other charges out.', trim_scale(v_paid), trim_scale(d.total) using errcode = '22023'; end if;
    perform public.inv_add_payment(jsonb_build_object('docId', d.id, 'amount', v_paid::text, 'method', coalesce(nullif(lower(trim(coalesce(p ->> 'method', ''))), ''), 'other'), 'paidOn', d.doc_date));
  end if;
  return jsonb_build_object('docId', d.id);
end $$;

create or replace function public.inv_api_doc_answer(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('ok', true, 'number', ref, 'status', case when kind = 'sale' and status = 'final' then 'saved' else status end, 'total', total, 'paid', paid,
                            'due', case when status in ('final', 'received') then total - paid else 0 end) from public.inv_docs where id = p_id
$$;

-- ───────────────────────────── The one way in ─────────────────────────────
-- Called by api/inventory.js with the key the platform sent. Always answers {status, body}; a refusal is an answer too, so it can be
-- noted for the business to see. Anyone may call it, and without a working key it does nothing.
create or replace function public.inv_api(p_key text, p_what text, p_body jsonb default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.inv_api_sources; v_ref text := ''; v_res jsonb; v_doc uuid; v_hash text; old public.inv_api_refs; v_msg text; v_code int; v_err text; v_note text;
        c1 text := current_setting('request.jwt.claims', true); c2 text := current_setting('request.jwt.claim.sub', true); v_log bigint;
begin
  if coalesce(p_key, '') !~ '^jtc_[0-9a-f]{64}$' then return jsonb_build_object('status', 401, 'body', jsonb_build_object('ok', false, 'error', 'bad_key', 'message', 'This key does not work. Check it, or make a new one in Inventory, Connect.')); end if;
  update public.inv_api_sources set last_used_at = now(), win_count = case when win_start < now() - interval '1 minute' then 1 else win_count + 1 end,
    win_start = case when win_start < now() - interval '1 minute' then now() else win_start end
  where key_hash = public.inv_api_hash(p_key) and active returning * into s;
  if s.id is null then return jsonb_build_object('status', 401, 'body', jsonb_build_object('ok', false, 'error', 'bad_key', 'message', 'This key does not work. Check it, or make a new one in Inventory, Connect.')); end if;
  if s.win_count > 120 then return jsonb_build_object('status', 429, 'body', jsonb_build_object('ok', false, 'error', 'too_many', 'message', 'Up to 120 messages a minute. Wait a minute and send it again.')); end if;

  if coalesce(p_what, '') not in ('check', 'items', 'stock', 'sales', 'purchases') then
    return jsonb_build_object('status', 404, 'body', jsonb_build_object('ok', false, 'error', 'not_found', 'message', 'Send to /items, /stock, /sales or /purchases.')); end if;

  -- From here on, act as the business that owns the key
  perform set_config('request.jwt.claim.sub', s.owner_id::text, true);
  perform set_config('request.jwt.claims', jsonb_build_object('sub', s.owner_id, 'role', 'authenticated')::text, true);
  begin
    perform public.tools_me();
    if p_what = 'check' then
      v_res := jsonb_build_object('ok', true, 'business', (public.inv_settings_of(s.owner_id)).bill_name, 'platform', s.name);
    elsif p_what = 'items' then
      perform pg_advisory_xact_lock(hashtextextended('inv:' || s.owner_id::text, 0));
      v_res := public.inv_api_items(p_body);
      v_msg := (v_res ->> 'added') || ' added, ' || (v_res ->> 'updated') || ' updated' || case when jsonb_array_length(v_res -> 'refused') > 0
        then ', ' || jsonb_array_length(v_res -> 'refused') || ' refused. Item ' || (v_res #>> '{refused,0,row}') || ': ' || (v_res #>> '{refused,0,message}') else '' end;
    else
      if jsonb_typeof(p_body) is distinct from 'object' then raise exception 'The message must be a JSON object.' using errcode = '22023'; end if;
      v_ref := trim(coalesce(case when jsonb_typeof(p_body -> 'reference') in ('string', 'number') then p_body ->> 'reference' end, ''));
      if v_ref = '' then raise exception '"reference" is missing. Send your own number for this, such as the order number, so it is never saved twice.' using errcode = '22023'; end if;
      if char_length(v_ref) > 80 then v_ref := left(v_ref, 80); raise exception '"reference" can be up to 80 characters.' using errcode = '22023'; end if;
      v_hash := public.inv_api_hash(p_body::text);
      perform pg_advisory_xact_lock(hashtextextended('inv:' || s.owner_id::text, 0));
      select * into old from public.inv_api_refs where source_id = s.id and kind = p_what and reference = v_ref;
      if old.source_id is not null then
        if old.body_hash <> v_hash then
          perform set_config('request.jwt.claims', coalesce(c1, ''), true); perform set_config('request.jwt.claim.sub', coalesce(c2, ''), true);
          insert into public.inv_api_log (owner_id, source_id, kind, reference, ok, message, doc_id) values (s.owner_id, s.id, p_what, v_ref, false, 'This reference was already saved with other details, so nothing changed.', old.doc_id);
          return jsonb_build_object('status', 409, 'body', jsonb_build_object('ok', false, 'error', 'already_saved', 'message', 'This reference was already saved with other details, so nothing changed. Use a new reference for a new one.', 'reference', v_ref));
        end if;
        v_res := case when old.doc_id is null then old.result else public.inv_api_doc_answer(old.doc_id) end || jsonb_build_object('reference', v_ref, 'repeated', true);
        perform set_config('request.jwt.claims', coalesce(c1, ''), true); perform set_config('request.jwt.claim.sub', coalesce(c2, ''), true);
        return jsonb_build_object('status', 200, 'body', v_res);
      end if;
      v_note := left(s.name || ' ' || v_ref || case when public.b2b_text(p_body, 'note', 500) <> '' then '. ' || public.b2b_text(p_body, 'note', 500) else '' end, 600);
      if p_what = 'stock' then
        v_res := public.inv_api_stock(s.owner_id, p_body, v_note);
        v_msg := (select string_agg(x ->> 'sku' || ': ' || (x ->> 'in_stock') || ' in stock', ', ') from (select x from jsonb_array_elements(v_res -> 'lines') x limit 3) t)
          || case when jsonb_array_length(v_res -> 'lines') > 3 then ' and ' || (jsonb_array_length(v_res -> 'lines') - 3) || ' more' else '' end;
      else
        v_doc := (public.inv_api_doc(s.owner_id, case p_what when 'sales' then 'sale' else 'purchase' end, p_body, v_note) ->> 'docId')::uuid;
        v_res := public.inv_api_doc_answer(v_doc);
        v_msg := (v_res ->> 'number') || ', ₹' || trim_scale((v_res ->> 'total')::numeric);
      end if;
      v_res := v_res || jsonb_build_object('reference', v_ref, 'repeated', false);
      insert into public.inv_api_refs (source_id, kind, reference, body_hash, doc_id, result) values (s.id, p_what, v_ref, v_hash, v_doc, v_res);
    end if;
    v_code := case when (v_res ->> 'ok')::boolean then 200 else 422 end;
    if v_code = 422 then v_res := v_res || jsonb_build_object('error', 'not_saved', 'message', v_res #>> '{refused,0,message}'); end if;
  exception
    when sqlstate '22023' or sqlstate 'P0002' or sqlstate '23505' then v_code := 422; v_err := 'not_saved'; v_msg := sqlerrm; v_doc := null;
    when sqlstate '40001' or sqlstate '40P01' or sqlstate '55P03' then v_code := 503; v_err := 'busy'; v_msg := 'Busy just now. Send it again in a minute.'; v_doc := null;
    when sqlstate '42501' or sqlstate '28000' then v_code := 403; v_err := 'not_allowed'; v_msg := 'This business''s account is not active.'; v_doc := null;
    when others then raise warning 'inv_api %: % %', p_what, sqlstate, sqlerrm; v_code := 500; v_err := 'server_error'; v_msg := 'Something went wrong on our side. Nothing was saved.'; v_doc := null;
  end;
  perform set_config('request.jwt.claims', coalesce(c1, ''), true); perform set_config('request.jwt.claim.sub', coalesce(c2, ''), true);
  if v_err is not null then v_res := jsonb_build_object('ok', false, 'error', v_err, 'message', v_msg) || case when v_ref <> '' then jsonb_build_object('reference', v_ref) else '{}'::jsonb end; end if;
  if p_what <> 'check' then
    insert into public.inv_api_log (owner_id, source_id, kind, reference, ok, message, doc_id) values (s.owner_id, s.id, p_what, v_ref, v_code = 200, left(coalesce(v_msg, ''), 400), v_doc) returning id into v_log;
    -- The newest 1,000 notes of each platform are enough
    if v_log % 50 = 0 then delete from public.inv_api_log where source_id = s.id and id < (select id from public.inv_api_log where source_id = s.id order by id desc offset 999 limit 1); end if;
  end if;
  return jsonb_build_object('status', v_code, 'body', v_res);
end $$;

-- ───────────────────────────── Grants ─────────────────────────────
do $$
declare f text;
begin
  foreach f in array array['inv_api_list()', 'inv_api_add(text)', 'inv_api_new_key(uuid)', 'inv_api_stop(uuid)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  foreach f in array array['inv_api_new_secret()', 'inv_api_hash(text)', 'inv_api_check(jsonb,text,text[],text[])', 'inv_api_day(jsonb,text)', 'inv_api_state(text)', 'inv_api_item(uuid,jsonb,text)', 'inv_api_party(uuid,text,jsonb)',
    'inv_api_items(jsonb)', 'inv_api_stock(uuid,jsonb,text)', 'inv_api_doc(uuid,text,jsonb,text)', 'inv_api_doc_answer(uuid)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  -- The platforms come in without a login; their key is checked inside
  revoke execute on function public.inv_api(text, text, jsonb) from public, authenticated;
  grant execute on function public.inv_api(text, text, jsonb) to anon;
end $$;
