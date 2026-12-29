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
