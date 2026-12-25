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
