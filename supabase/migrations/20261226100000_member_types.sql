-- Part 13 (v0.11): Jaipur Technology as a tech infrastructure provider. Twelve kinds of member, how each one joins,
-- approval by the team, what each member serves and their experience, and public contact, learner and startup requests.
-- * New kinds of member: repair partners, insurance agents, finance agents, and four organization partners
--   (finance, insurance, big industrial solution providers, OEMs). Existing kinds keep their codes and data.
-- * How each kind joins is a setting the Superadmin can change: direct (account opens at once), approval (account
--   opens but waits for the team before it is shown or given offerings) or request (send a request; the team
--   onboards them, then they create the account).
-- * A member waiting for approval can sign in and finish the profile, but is not shown to others and sees no
--   offerings or prices.
-- Safe to run again, on its own on a v0.10 database or as part of the full schema file.

-- ───────────────────────────── Kinds of member ─────────────────────────────
alter table public.business_profiles drop constraint if exists business_profiles_business_type_check;
alter table public.business_profiles add constraint business_profiles_business_type_check check (business_type in
  ('manufacturer', 'vendor', 'dealer', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other',
   'repair', 'insurance_agent', 'finance_agent', 'org_finance', 'org_insurance', 'org_solution', 'oem'));

alter table public.business_profiles add column if not exists member_status text not null default 'approved';
alter table public.business_profiles drop constraint if exists business_profiles_member_status_check;
alter table public.business_profiles add constraint business_profiles_member_status_check check (member_status in ('approved', 'pending', 'declined'));
alter table public.business_profiles add column if not exists status_note text not null default '';
alter table public.business_profiles add column if not exists status_changed_at timestamptz;
alter table public.business_profiles add column if not exists status_changed_by text not null default '';
alter table public.business_profiles add column if not exists serves text not null default '';
alter table public.business_profiles drop constraint if exists business_profiles_serves_check;
alter table public.business_profiles add constraint business_profiles_serves_check check (char_length(serves) <= 600);
alter table public.business_profiles add column if not exists experience_years int;
alter table public.business_profiles drop constraint if exists business_profiles_experience_check;
alter table public.business_profiles add constraint business_profiles_experience_check check (experience_years is null or experience_years between 0 and 80);
create index if not exists business_profiles_pending_idx on public.business_profiles (member_status) where member_status <> 'approved';

-- Offerings still follow the six audiences. New kinds map onto them until offerings are set per kind.
create or replace function public.audience_of_type(p_type text) returns text
language sql immutable as $$
  select case when p_type in ('system_house', 'company', 'vendor', 'dealer') then p_type
              when p_type in ('engineer', 'freelancer') then 'freelancer'
              when p_type in ('repair', 'insurance_agent', 'finance_agent') then 'vendor'
              when p_type in ('org_finance', 'org_insurance', 'org_solution', 'oem') then 'company'
              else 'client' end
$$;

create or replace function public.valid_business_type(p_type text) returns boolean
language sql immutable as $$
  select coalesce(p_type in ('manufacturer', 'vendor', 'dealer', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other',
                    'repair', 'insurance_agent', 'finance_agent', 'org_finance', 'org_insurance', 'org_solution', 'oem'), false)
$$;

-- How each kind joins. Visitors read it, so the Register page can show the right form.
create table if not exists public.member_type_settings (
  business_type text primary key check (public.valid_business_type(business_type)),
  onboarding text not null check (onboarding in ('direct', 'approval', 'request')),
  updated_at timestamptz not null default now(),
  updated_by_name text not null default ''
);
insert into public.member_type_settings (business_type, onboarding) values
  ('engineer', 'direct'), ('freelancer', 'direct'), ('company', 'direct'),
  ('repair', 'approval'), ('insurance_agent', 'approval'), ('finance_agent', 'approval'), ('vendor', 'approval'), ('dealer', 'approval'),
  ('system_house', 'request'),
  ('manufacturer', 'request'), ('trader', 'request'), ('service_company', 'request'), ('startup', 'request'), ('other', 'request'),
  ('org_finance', 'approval'), ('org_insurance', 'approval'), ('org_solution', 'approval'), ('oem', 'approval')
on conflict (business_type) do nothing;
alter table public.member_type_settings enable row level security;
drop policy if exists "everyone reads" on public.member_type_settings;
create policy "everyone reads" on public.member_type_settings for select using (true);
revoke insert, update, delete, truncate on public.member_type_settings from anon, authenticated;

create or replace function public.onboarding_of(p_type text) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select onboarding from public.member_type_settings where business_type = p_type), 'approval')
$$;

-- A member waiting for approval (or declined) sees no offerings, prices or sections: no audience at all
create or replace function public.my_audience() returns text
language sql stable security definer set search_path = public as $$
  select case
           when p.role in ('staff', 'superadmin') then 'team'
           when p.role = 'partner' then 'bank'
           when b.user_id is not null and b.member_status <> 'approved' then null
           when b.user_id is not null then public.audience_of_type(b.business_type)
           when p.role = 'provider' and pp.provider_kind = 'freelancer' then 'freelancer'
           when p.role = 'provider' then 'system_house'
           else 'client' end
  from public.profiles p
  left join public.provider_profiles pp on pp.user_id = p.id
  left join public.business_profiles b on b.user_id = p.id
  where p.id = auth.uid() and p.active
$$;

create or replace function public.my_access() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('audience', public.my_audience(), 'pillars', to_jsonb(public.my_pillars()),
    'businessType', (select business_type from public.business_profiles where user_id = auth.uid()),
    'memberStatus', coalesce((select member_status from public.business_profiles where user_id = auth.uid()), 'approved'),
    'statusNote', (select nullif(status_note, '') from public.business_profiles where user_id = auth.uid()),
    'profileComplete', case when (select role from public.profiles where id = auth.uid()) in ('customer', 'provider')
                            then coalesce((select profile_completed_at is not null from public.business_profiles where user_id = auth.uid()), false)
                            else true end,
    'advanced', cardinality(public.my_advanced_ids()) > 0)
$$;

-- ───────────────────────────── Contact, learner, startup and joining requests ─────────────────────────────
create table if not exists public.contact_requests (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('enquiry', 'join', 'learner', 'startup')),
  business_type text check (business_type is null or public.valid_business_type(business_type)),
  name text not null check (char_length(name) between 2 and 120),
  email text not null check (char_length(email) between 5 and 200),
  phone text not null default '' check (char_length(phone) <= 30),
  company text not null default '' check (char_length(company) <= 160),
  city text not null default '' check (char_length(city) <= 80),
  address text not null default '' check (char_length(address) <= 300),
  serves text not null default '' check (char_length(serves) <= 600),
  experience_years int check (experience_years is null or experience_years between 0 and 80),
  message text not null default '' check (char_length(message) <= 2000),
  status text not null default 'new' check (status in ('new', 'contacted', 'approved', 'declined', 'done')),
  team_note text not null default '' check (char_length(team_note) <= 600),
  handled_by_name text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists contact_requests_new_idx on public.contact_requests (status, created_at desc);
create index if not exists contact_requests_email_idx on public.contact_requests (lower(email), created_at desc);
alter table public.contact_requests enable row level security;
drop policy if exists "team only" on public.contact_requests;
create policy "team only" on public.contact_requests for select using ((select public.is_team()));
revoke all on public.contact_requests from anon;
revoke insert, update, delete, truncate on public.contact_requests from authenticated;

-- Anyone can send one; at most 5 from one email a day and 500 in all a day
create or replace function public.submit_contact_request(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_kind text := coalesce(p ->> 'kind', 'enquiry'); v_email text := lower(trim(coalesce(p ->> 'email', ''))); v_name text := trim(coalesce(p ->> 'name', ''));
        v_type text := nullif(p ->> 'businessType', ''); v_exp int; r public.contact_requests;
begin
  if v_kind not in ('enquiry', 'join', 'learner', 'startup') then raise exception 'Unknown kind of request.' using errcode = '22023'; end if;
  if char_length(v_name) < 2 then raise exception 'Enter your name.' using errcode = '22023'; end if;
  if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or char_length(v_email) > 200 then raise exception 'Enter a valid email address.' using errcode = '22023'; end if;
  if v_type is not null and not public.valid_business_type(v_type) then raise exception 'Pick what kind of member you are.' using errcode = '22023'; end if;
  if v_kind = 'join' and v_type is null then raise exception 'Pick what kind of member you are.' using errcode = '22023'; end if;
  if v_kind <> 'join' and char_length(trim(coalesce(p ->> 'message', ''))) < 5 then raise exception 'Write a short message.' using errcode = '22023'; end if;
  begin v_exp := nullif(p ->> 'experienceYears', '')::int; exception when others then raise exception 'Enter years of experience as a number.' using errcode = '22023'; end;
  if v_exp is not null and v_exp not between 0 and 80 then raise exception 'Enter years of experience as a number.' using errcode = '22023'; end if;
  if (select count(*) from public.contact_requests where lower(email) = v_email and created_at > now() - interval '1 day') >= 5 then
    raise exception 'We already have your requests from today. Our team will get back to you.' using errcode = '22023';
  end if;
  if (select count(*) from public.contact_requests where created_at > now() - interval '1 day') >= 500 then
    raise exception 'We are getting many requests right now. Please try again tomorrow or call us.' using errcode = '22023';
  end if;
  insert into public.contact_requests (kind, business_type, name, email, phone, company, city, address, serves, experience_years, message)
  values (v_kind, v_type, left(v_name, 120), v_email, left(trim(coalesce(p ->> 'phone', '')), 30), left(trim(coalesce(p ->> 'company', '')), 160),
          left(trim(coalesce(p ->> 'city', '')), 80), left(trim(coalesce(p ->> 'address', '')), 300), left(trim(coalesce(p ->> 'serves', '')), 600), v_exp,
          left(trim(coalesce(p ->> 'message', '')), 2000))
  returning * into r;
  return jsonb_build_object('ok', true, 'kind', r.kind);
end $$;

-- An approved joining request lets that email create an approved account of that kind
create or replace function public.join_approved(p_email text, p_type text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.contact_requests where kind = 'join' and status = 'approved' and lower(email) = lower(trim(coalesce(p_email, '')))
                 and (business_type = p_type or p_type is null))
$$;

-- ───────────────────────────── Registration ─────────────────────────────
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_pillar text := new.raw_user_meta_data ->> 'pillar_interest'; v_type text := new.raw_user_meta_data ->> 'business_type'; b public.business_profiles;
        v_mode text; v_status text; v_exp int;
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
  if public.valid_business_type(v_type) then
    begin
      v_mode := public.onboarding_of(v_type);
      v_status := case when v_mode = 'direct' or public.join_approved(new.email, v_type) then 'approved' else 'pending' end;
      begin v_exp := nullif(new.raw_user_meta_data ->> 'experience_years', '')::int; exception when others then v_exp := null; end;
      if v_exp is not null and v_exp not between 0 and 80 then v_exp := null; end if;
      b := public.ensure_business(new.id);
      if b.user_id is not null then
        update public.business_profiles set business_type = v_type,
          about = left(trim(coalesce(new.raw_user_meta_data ->> 'about', '')), 1200),
          address = left(trim(coalesce(new.raw_user_meta_data ->> 'address', '')), 300),
          city = left(trim(coalesce(new.raw_user_meta_data ->> 'city', '')), 80),
          serves = left(trim(coalesce(new.raw_user_meta_data ->> 'serves', '')), 600),
          experience_years = v_exp,
          member_status = v_status, status_changed_at = now(), status_changed_by = case when v_status = 'approved' then 'Registration' else '' end,
          listed = v_status = 'approved' and listed,
          profile_completed_at = now(), updated_at = now()
        where user_id = new.id;
      end if;
    exception when others then null; -- the profile step at first login covers it
    end;
  end if;
  return new;
end $$;

-- Saving the profile. Changing to a kind that needs the team's approval puts the account back to waiting,
-- unless that email was approved for it; the team's own decisions are never undone by a save.
create or replace function public.save_my_business(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles; v_name text := public.b2b_text(p, 'name', 160); v_type text; v_status text; v_exp int;
begin
  me := public.require_role(array['customer', 'provider']);
  b := public.ensure_business(me.id);
  if char_length(v_name) < 2 then raise exception 'Enter your business name.' using errcode = '22023'; end if;
  v_type := coalesce(nullif(p ->> 'businessType', ''), b.business_type);
  if not public.valid_business_type(v_type) then raise exception 'Pick a business type from the list.' using errcode = '22023'; end if;
  begin v_exp := nullif(p ->> 'experienceYears', '')::int; exception when others then raise exception 'Enter years of experience as a number.' using errcode = '22023'; end;
  if v_exp is not null and v_exp not between 0 and 80 then raise exception 'Enter years of experience as a number.' using errcode = '22023'; end if;
  v_status := b.member_status;
  if v_type <> b.business_type and me.role = 'customer' and b.member_status <> 'declined' then
    v_status := case when public.onboarding_of(v_type) = 'direct' or public.join_approved(me.email, v_type) then b.member_status else 'pending' end;
    if b.member_status = 'pending' and (public.onboarding_of(v_type) = 'direct' or public.join_approved(me.email, v_type)) then v_status := 'approved'; end if;
  end if;
  update public.business_profiles set
    display_name = v_name,
    business_type = v_type,
    industry = public.b2b_text(p, 'industry', 80), city = public.b2b_text(p, 'city', 80), about = public.b2b_text(p, 'about', 1200),
    address = case when p ? 'address' then public.b2b_text(p, 'address', 300) else address end,
    serves = case when p ? 'serves' then public.b2b_text(p, 'serves', 600) else serves end,
    experience_years = case when p ? 'experienceYears' then v_exp else experience_years end,
    founded_year = nullif(p ->> 'foundedYear', '')::int, team_size = nullif(p ->> 'teamSize', '')::int,
    listed = coalesce((p ->> 'listed')::boolean, listed), show_growth = coalesce((p ->> 'showGrowth')::boolean, show_growth),
    member_status = v_status,
    status_changed_at = case when v_status <> member_status then now() else status_changed_at end,
    status_changed_by = case when v_status <> member_status then 'Kind changed by the member' else status_changed_by end,
    profile_completed_at = coalesce(profile_completed_at, now()), updated_at = now()
  where user_id = me.id returning * into b;
  return public.business_public_json(b, true) || jsonb_build_object('address', b.address, 'serves', b.serves, 'experienceYears', b.experience_years, 'memberStatus', b.member_status);
end $$;

-- ───────────────────────────── Profile pages ─────────────────────────────
create or replace function public.business_view(p_slug text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles; v_full boolean;
begin
  me := public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  select * into b from public.business_profiles where slug = lower(p_slug);
  if b.user_id is null or not ((b.listed and b.member_status = 'approved') or b.user_id = me.id or public.is_team()) then
    raise exception 'This business profile is not public.' using errcode = 'P0002';
  end if;
  v_full := b.user_id = me.id or public.is_team();
  return public.business_public_json(b, v_full)
         || jsonb_build_object('mine', b.user_id = me.id, 'work', public.business_work_json(b.user_id), 'offerings', public.business_offerings_json(b.user_id),
                               'serves', b.serves, 'experienceYears', b.experience_years)
         || case when v_full then jsonb_build_object('address', b.address, 'memberStatus', b.member_status, 'statusNote', b.status_note) else '{}'::jsonb end;
end $$;

create or replace function public.my_business() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  b := public.ensure_business(me.id);
  return public.business_public_json(b, true) || jsonb_build_object(
    'address', b.address, 'serves', b.serves, 'experienceYears', b.experience_years, 'memberStatus', b.member_status, 'statusNote', b.status_note,
    'work', public.business_work_json(me.id),
    'referredBy', (select public.business_name(me.referred_by) where me.referred_by is not null),
    'canClaimReferral', me.referred_by is null and me.created_at > now() - interval '14 days',
    'referrals', coalesce((select jsonb_agg(jsonb_build_object('name', public.business_name(p.id), 'joinedOn', p.created_at::date) order by p.created_at desc)
                           from (select * from public.profiles where referred_by = me.id order by created_at desc limit 100) p), '[]'::jsonb));
end $$;

create or replace function public.business_directory(p_q text default '', p_kind text default 'all') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_q text := '%' || lower(trim(coalesce(p_q, ''))) || '%';
begin
  perform public.require_role(array['customer', 'provider', 'partner', 'staff', 'superadmin']);
  return coalesce((select jsonb_agg(x) from (
    select jsonb_build_object('slug', b.slug, 'name', b.display_name, 'businessType', b.business_type, 'industry', b.industry,
                              'city', b.city, 'tier', b.tier, 'verified', b.verified, 'joinedOn', b.joined_on, 'serves', b.serves,
                              'kind', case p.role when 'provider' then 'provider' else 'customer' end,
                              'growth', case when b.show_growth then (public.business_growth_json(b.user_id, false) - 'series') end) x
    from public.business_profiles b join public.profiles p on p.id = b.user_id and p.active and p.role in ('customer', 'provider')
    where b.listed and b.member_status = 'approved'
      and (p_q is null or trim(p_q) = '' or lower(b.display_name) like v_q or lower(b.industry) like v_q or lower(b.city) like v_q or lower(b.serves) like v_q)
      and (p_kind = 'all' or (p_kind = 'provider') = (p.role = 'provider'))
    order by b.verified desc, b.tier = 'strategic' desc, b.tier = 'growth' desc, b.display_name
    limit 120) s), '[]'::jsonb);
end $$;

-- ───────────────────────────── The team: approvals, requests, joining rules ─────────────────────────────
create or replace function public.admin_member_queue() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'members', coalesce((select jsonb_agg(x order by (x ->> 'joinedAt') desc) from (
       select jsonb_build_object('userId', b.user_id, 'slug', b.slug, 'name', b.display_name, 'person', p.full_name, 'email', p.email, 'phone', p.phone,
                                 'businessType', b.business_type, 'status', b.member_status, 'statusNote', b.status_note, 'city', b.city, 'address', b.address,
                                 'serves', b.serves, 'about', b.about, 'experienceYears', b.experience_years, 'joinedAt', p.created_at,
                                 'projects', (select count(*) from public.business_work w where w.user_id = b.user_id)) x
       from public.business_profiles b join public.profiles p on p.id = b.user_id
       where b.member_status <> 'approved' order by p.created_at desc limit 300) s), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(to_jsonb(r) - 'updated_at' order by r.created_at desc) from (
       select * from public.contact_requests order by status in ('new', 'contacted') desc, created_at desc limit 300) r), '[]'::jsonb),
    'settings', coalesce((select jsonb_object_agg(business_type, onboarding) from public.member_type_settings), '{}'::jsonb));
end $$;

create or replace function public.admin_set_member_status(p_user uuid, p_status text, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['staff', 'superadmin']);
  if p_status not in ('approved', 'pending', 'declined') then raise exception 'Unknown status.' using errcode = '22023'; end if;
  update public.business_profiles set member_status = p_status, status_note = left(trim(coalesce(p_note, '')), 600),
    status_changed_at = now(), status_changed_by = me.full_name, updated_at = now(),
    listed = case when p_status = 'approved' and member_status <> 'approved' then true else listed end
  where user_id = p_user returning * into b;
  if b.user_id is null then raise exception 'That member is not there any more.' using errcode = 'P0002'; end if;
  return jsonb_build_object('userId', b.user_id, 'status', b.member_status);
end $$;

create or replace function public.admin_set_contact_request(p_id uuid, p_status text, p_note text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; r public.contact_requests;
begin
  me := public.require_role(array['staff', 'superadmin']);
  if p_status not in ('new', 'contacted', 'approved', 'declined', 'done') then raise exception 'Unknown status.' using errcode = '22023'; end if;
  update public.contact_requests set status = p_status, team_note = coalesce(left(trim(p_note), 600), team_note), handled_by_name = me.full_name, updated_at = now()
  where id = p_id returning * into r;
  if r.id is null then raise exception 'That request is not there any more.' using errcode = 'P0002'; end if;
  -- Approving someone who already made an account approves the account too
  if r.kind = 'join' and p_status = 'approved' then
    update public.business_profiles b set member_status = 'approved', listed = true, status_changed_at = now(), status_changed_by = me.full_name, updated_at = now()
    from public.profiles p where p.id = b.user_id and lower(p.email) = lower(r.email) and b.business_type = r.business_type and b.member_status = 'pending';
  end if;
  return to_jsonb(r);
end $$;

create or replace function public.admin_set_member_onboarding(p_type text, p_onboarding text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles;
begin
  me := public.require_role(array['superadmin']);
  if not public.valid_business_type(p_type) then raise exception 'Unknown kind of member.' using errcode = '22023'; end if;
  if p_onboarding not in ('direct', 'approval', 'request') then raise exception 'Unknown way of joining.' using errcode = '22023'; end if;
  insert into public.member_type_settings (business_type, onboarding, updated_at, updated_by_name) values (p_type, p_onboarding, now(), me.full_name)
  on conflict (business_type) do update set onboarding = excluded.onboarding, updated_at = now(), updated_by_name = me.full_name;
  return coalesce((select jsonb_object_agg(business_type, onboarding) from public.member_type_settings), '{}'::jsonb);
end $$;

-- ───────────────────────────── Editable public pages: contact, learners, startups ─────────────────────────────
alter table public.page_content drop constraint if exists page_content_key_check;
alter table public.page_content add constraint page_content_key_check check (key in ('landing', 'home', 'grow', 'run', 'visibility', 'finance', 'contact', 'learner', 'startups'));

create or replace function public.admin_save_page_content(p_key text, p_content jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v jsonb := '{}'::jsonb; k text; t text; old jsonb;
begin
  me := public.require_role(array['superadmin']);
  if p_key not in ('landing', 'home', 'grow', 'run', 'visibility', 'finance', 'contact', 'learner', 'startups') then raise exception 'That page cannot be edited.' using errcode = '22023'; end if;
  if jsonb_typeof(p_content) <> 'object' then raise exception 'Nothing to save.' using errcode = '22023'; end if;
  if (select count(*) from jsonb_object_keys(p_content)) > 150 then raise exception 'Too many pieces of text on one page.' using errcode = '22023'; end if;
  for k, t in select key, value from jsonb_each_text(p_content) loop
    if k !~ '^[a-z0-9_.-]{1,60}$' then raise exception 'Unknown piece of text: %', left(k, 60) using errcode = '22023'; end if;
    t := regexp_replace(coalesce(t, ''), '[\x01-\x08\x0B\x0C\x0E-\x1F\x7F]', '', 'g');
    if char_length(t) > 3000 then raise exception 'One piece of text is longer than 3000 characters.' using errcode = '22023'; end if;
    if trim(t) <> '' then v := v || jsonb_build_object(k, t); end if;
  end loop;
  select content into old from public.page_content where key = p_key;
  if old is not null and old <> v then
    insert into public.page_content_history (key, content, saved_by_name)
    select p_key, old, coalesce((select updated_by_name from public.page_content where key = p_key), '');
    delete from public.page_content_history where key = p_key and id not in
      (select id from public.page_content_history where key = p_key order by saved_at desc, id desc limit 30);
  end if;
  insert into public.page_content (key, content, updated_at, updated_by_name) values (p_key, v, now(), me.full_name)
  on conflict (key) do update set content = excluded.content, updated_at = now(), updated_by_name = me.full_name;
  return v;
end $$;

do $$
declare f text;
begin
  foreach f in array array['admin_member_queue()', 'admin_set_member_status(uuid,text,text)', 'admin_set_contact_request(uuid,text,text)',
                           'admin_set_member_onboarding(text,text)', 'save_my_business(jsonb)', 'my_access()', 'my_business()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  foreach f in array array['submit_contact_request(jsonb)'] loop
    execute format('revoke execute on function public.%s from public', f);
    execute format('grant execute on function public.%s to anon, authenticated', f);
  end loop;
  foreach f in array array['join_approved(text,text)', 'handle_new_user()'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  execute 'grant select on public.member_type_settings to anon, authenticated';
  execute 'grant select on public.contact_requests to authenticated';
end $$;
