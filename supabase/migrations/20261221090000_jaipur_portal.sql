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
