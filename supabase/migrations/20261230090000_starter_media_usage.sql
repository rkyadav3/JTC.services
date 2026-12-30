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
