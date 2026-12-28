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
