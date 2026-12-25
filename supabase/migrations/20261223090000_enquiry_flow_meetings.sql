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
