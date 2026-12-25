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
