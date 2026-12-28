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
