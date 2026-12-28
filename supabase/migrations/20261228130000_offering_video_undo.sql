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
