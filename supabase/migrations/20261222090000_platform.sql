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
