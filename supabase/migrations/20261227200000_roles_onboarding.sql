-- Part 14 (v0.12): role you type, past work with companies and machines, known companies, team onboarding.
-- * Registration asks for a role (typed, with search) instead of a list of kinds. The role keeps its own words;
--   the kind of member behind it is chosen by the role.
-- * Engineers, agencies, repair partners and hardware or solution providers say what work they have done: the job,
--   the company and the machines. The team can search that later ("who has worked on this machine?").
-- * A company whose email domain is on the known-company list is not asked to prove past work.
-- * Clients register by themselves again; system integrators, banks, NBFCs, insurers, big solution providers and
--   OEMs are onboarded by the Jaipur Technology team (their kinds are "request" by default).
-- * Public numbers include how members who share their growth have grown, only when enough of them do.
-- Safe to run again, on its own after Part 13 or as part of the full schema file.

alter table public.business_profiles add column if not exists role_title text not null default '';
alter table public.business_profiles drop constraint if exists business_profiles_role_title_check;
alter table public.business_profiles add constraint business_profiles_role_title_check check (char_length(role_title) <= 120);
alter table public.business_profiles add column if not exists known_brand text not null default '';
alter table public.business_profiles add column if not exists onboarded_by text not null default '';
alter table public.business_work add column if not exists machines text not null default '';
alter table public.business_work drop constraint if exists business_work_machines_check;
alter table public.business_work add constraint business_work_machines_check check (char_length(machines) <= 300);

-- Clients register by themselves; partners JTC approaches are onboarded by the team. Only rows the Superadmin
-- has never changed are moved to the new defaults.
update public.member_type_settings set onboarding = 'direct' where updated_by_name = '' and business_type in ('manufacturer', 'trader', 'service_company', 'startup', 'other') and onboarding <> 'direct';
update public.member_type_settings set onboarding = 'request' where updated_by_name = '' and business_type in ('system_house', 'org_finance', 'org_insurance', 'org_solution', 'oem') and onboarding <> 'request';

-- ───────────────────────────── Known companies ─────────────────────────────
create table if not exists public.known_company_domains (
  domain text primary key check (domain ~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$' and char_length(domain) <= 120),
  brand text not null check (char_length(brand) between 2 and 120),
  added_by_name text not null default '',
  created_at timestamptz not null default now()
);
insert into public.known_company_domains (domain, brand) values
  ('tatasteel.com', 'Tata Steel'), ('tatamotors.com', 'Tata Motors'), ('tatapower.com', 'Tata Power'), ('tcs.com', 'Tata Consultancy Services'), ('tata.com', 'Tata Group'),
  ('mahindra.com', 'Mahindra'), ('techmahindra.com', 'Tech Mahindra'), ('larsentoubro.com', 'Larsen & Toubro'), ('lntecc.com', 'L&T Construction'),
  ('ril.com', 'Reliance Industries'), ('jio.com', 'Jio'), ('adani.com', 'Adani Group'), ('adaniports.com', 'Adani Ports'), ('vedanta.co.in', 'Vedanta'),
  ('hindalco.com', 'Hindalco'), ('adityabirla.com', 'Aditya Birla Group'), ('ultratechcement.com', 'UltraTech Cement'), ('shreecement.com', 'Shree Cement'),
  ('ambujacement.com', 'Ambuja Cements'), ('acclimited.com', 'ACC'), ('jkcement.com', 'JK Cement'), ('jklakshmicement.com', 'JK Lakshmi Cement'),
  ('wondercement.com', 'Wonder Cement'), ('dalmiacement.com', 'Dalmia Cement'), ('jsw.in', 'JSW Group'), ('sail.co.in', 'Steel Authority of India'),
  ('ntpc.co.in', 'NTPC'), ('ongc.co.in', 'ONGC'), ('iocl.com', 'Indian Oil'), ('bharatpetroleum.in', 'Bharat Petroleum'), ('hpcl.in', 'HPCL'),
  ('bhel.in', 'BHEL'), ('gail.co.in', 'GAIL'), ('coalindia.in', 'Coal India'), ('marutisuzuki.com', 'Maruti Suzuki'), ('heromotocorp.com', 'Hero MotoCorp'),
  ('bajajauto.com', 'Bajaj Auto'), ('tvsmotor.com', 'TVS Motor'), ('ashokleyland.com', 'Ashok Leyland'), ('eichermotors.com', 'Eicher Motors'),
  ('boschindia.com', 'Bosch India'), ('bosch.com', 'Bosch'), ('siemens.com', 'Siemens'), ('abb.com', 'ABB'), ('schneider-electric.com', 'Schneider Electric'),
  ('rockwellautomation.com', 'Rockwell Automation'), ('honeywell.com', 'Honeywell'), ('emerson.com', 'Emerson'), ('ge.com', 'GE'), ('mitsubishielectric.com', 'Mitsubishi Electric'),
  ('hitachi.com', 'Hitachi'), ('havells.com', 'Havells'), ('polycab.com', 'Polycab'), ('godrej.com', 'Godrej'), ('itcportal.com', 'ITC'),
  ('hul.co.in', 'Hindustan Unilever'), ('infosys.com', 'Infosys'), ('wipro.com', 'Wipro'), ('hcltech.com', 'HCLTech'), ('microsoft.com', 'Microsoft'),
  ('google.com', 'Google'), ('meta.com', 'Meta'), ('fb.com', 'Meta'), ('amazon.com', 'Amazon'), ('apple.com', 'Apple'), ('ibm.com', 'IBM'),
  ('oracle.com', 'Oracle'), ('sap.com', 'SAP'), ('samsung.com', 'Samsung'), ('lge.com', 'LG'), ('cummins.com', 'Cummins'), ('caterpillar.com', 'Caterpillar'),
  ('jcb.com', 'JCB'), ('hdfcbank.com', 'HDFC Bank'), ('icicibank.com', 'ICICI Bank'), ('sbi.co.in', 'State Bank of India'), ('axisbank.com', 'Axis Bank'),
  ('kotak.com', 'Kotak Mahindra Bank'), ('bajajfinserv.in', 'Bajaj Finserv'), ('sidbi.in', 'SIDBI'), ('licindia.in', 'LIC'), ('relianceindustries.com', 'Reliance Industries')
on conflict (domain) do nothing;
alter table public.known_company_domains enable row level security;
drop policy if exists "team reads" on public.known_company_domains;
create policy "team reads" on public.known_company_domains for select using ((select public.is_team()));
revoke all on public.known_company_domains from anon;
revoke insert, update, delete, truncate on public.known_company_domains from authenticated;

create or replace function public.email_domain(p_email text) returns text
language sql immutable as $$
  select nullif(lower(split_part(trim(coalesce(p_email, '')), '@', 2)), '')
$$;

-- The brand behind an email, if its domain or a parent domain is on the list (mail.tatasteel.com → Tata Steel)
create or replace function public.known_brand_of(p_email text) returns text
language sql stable security definer set search_path = public as $$
  select k.brand from public.known_company_domains k
  where public.email_domain(p_email) is not null
    and (public.email_domain(p_email) = k.domain or public.email_domain(p_email) like '%.' || k.domain)
  order by char_length(k.domain) desc limit 1
$$;

-- The Register page asks this to decide which questions to show. It answers only for the email it is given.
create or replace function public.known_company(p_email text) returns text
language sql stable security definer set search_path = public as $$
  select public.known_brand_of(p_email)
$$;

create or replace function public.admin_save_known_domain(p_domain text, p_brand text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; v_domain text := lower(trim(coalesce(p_domain, '')));
begin
  me := public.require_role(array['superadmin']);
  v_domain := regexp_replace(regexp_replace(v_domain, '^https?://', ''), '^(www\.|.*@)', '');
  v_domain := split_part(v_domain, '/', 1);
  if v_domain !~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$' then raise exception 'Enter a domain like tatasteel.com.' using errcode = '22023'; end if;
  if char_length(trim(coalesce(p_brand, ''))) < 2 then raise exception 'Enter the company name.' using errcode = '22023'; end if;
  if v_domain in ('gmail.com', 'yahoo.com', 'outlook.com', 'hotmail.com', 'rediffmail.com', 'icloud.com', 'proton.me', 'protonmail.com', 'live.com', 'yahoo.co.in') then
    raise exception 'That is a personal email service, not a company domain.' using errcode = '22023';
  end if;
  insert into public.known_company_domains (domain, brand, added_by_name) values (v_domain, left(trim(p_brand), 120), me.full_name)
  on conflict (domain) do update set brand = excluded.brand, added_by_name = me.full_name;
  return jsonb_build_object('domain', v_domain, 'brand', left(trim(p_brand), 120));
end $$;

create or replace function public.admin_delete_known_domain(p_domain text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  perform public.require_role(array['superadmin']);
  delete from public.known_company_domains where domain = lower(trim(p_domain));
  return found;
end $$;

-- ───────────────────────────── Past work ─────────────────────────────
create or replace function public.business_work_json(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'title', w.title, 'description', w.description, 'clientName', w.client_name,
                                               'machines', w.machines, 'year', w.year)
                            order by w.sort, w.year desc nulls last, w.created_at desc), '[]'::jsonb)
  from public.business_work w where w.user_id = p_user
$$;

-- p keys: id (to edit), title, description, clientName, machines, year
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
    insert into public.business_work (user_id, title, description, client_name, machines, year)
    values (me.id, v_title, left(trim(coalesce(p ->> 'description', '')), 600), left(trim(coalesce(p ->> 'clientName', '')), 120),
            left(trim(coalesce(p ->> 'machines', '')), 300), v_year)
    returning * into w;
  else
    update public.business_work set title = v_title, description = left(trim(coalesce(p ->> 'description', '')), 600),
      client_name = left(trim(coalesce(p ->> 'clientName', '')), 120), machines = left(trim(coalesce(p ->> 'machines', '')), 300), year = v_year
    where id = (p ->> 'id')::uuid and user_id = me.id returning * into w;
    if w.id is null then raise exception 'That entry is not there any more.' using errcode = 'P0002'; end if;
  end if;
  return public.business_work_json(me.id);
end $$;

-- The team finds members by what they have worked on: a machine, a company, a kind of job (every word must match)
create or replace function public.admin_search_experience(p_q text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_words text[];
begin
  perform public.require_role(array['staff', 'superadmin']);
  v_words := array(select w from regexp_split_to_table(lower(trim(coalesce(p_q, ''))), '\s+') w where char_length(w) >= 2 limit 6);
  if cardinality(v_words) = 0 then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(x order by (x ->> 'hits')::int desc, x ->> 'name') from (
    select jsonb_build_object('userId', b.user_id, 'slug', b.slug, 'name', b.display_name, 'businessType', b.business_type, 'role', b.role_title,
             'status', b.member_status, 'city', b.city, 'email', p.email, 'phone', p.phone, 'serves', b.serves,
             'hits', (select count(*) from public.business_work w where w.user_id = b.user_id
                        and (select bool_and(lower(w.title || ' ' || w.description || ' ' || w.client_name || ' ' || w.machines) like '%' || t || '%') from unnest(v_words) t)),
             'work', coalesce((select jsonb_agg(jsonb_build_object('title', w.title, 'clientName', w.client_name, 'machines', w.machines, 'year', w.year))
                               from public.business_work w where w.user_id = b.user_id
                                 and (select bool_and(lower(w.title || ' ' || w.description || ' ' || w.client_name || ' ' || w.machines) like '%' || t || '%') from unnest(v_words) t)), '[]'::jsonb)) x
    from public.business_profiles b join public.profiles p on p.id = b.user_id and p.active
    where (select bool_and(lower(b.display_name || ' ' || b.serves || ' ' || b.about || ' ' || b.role_title || ' ' ||
                                 coalesce((select string_agg(w.title || ' ' || w.description || ' ' || w.client_name || ' ' || w.machines, ' ') from public.business_work w where w.user_id = b.user_id), ''))
                           like '%' || t || '%') from unnest(v_words) t)
    limit 100) s), '[]'::jsonb);
end $$;

-- ───────────────────────────── Registration ─────────────────────────────
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_pillar text := new.raw_user_meta_data ->> 'pillar_interest'; v_type text := new.raw_user_meta_data ->> 'business_type'; b public.business_profiles;
        v_mode text; v_status text; v_exp int; w jsonb; v_year int; n int := 0;
begin
  insert into public.profiles (id, email, full_name, company, pillar_interest, phone)
  values (
    new.id,
    coalesce(new.email, ''),
    left(coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), split_part(coalesce(new.email, ''), '@', 1)), 120),
    left(coalesce(trim(new.raw_user_meta_data ->> 'company'), ''), 160),
    case when v_pillar in ('grow', 'run', 'visibility', 'finance') then v_pillar else 'run' end,
    left(trim(coalesce(new.raw_user_meta_data ->> 'phone', '')), 40)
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
          role_title = left(trim(coalesce(new.raw_user_meta_data ->> 'role_title', '')), 120),
          about = left(trim(coalesce(new.raw_user_meta_data ->> 'about', '')), 1200),
          address = left(trim(coalesce(new.raw_user_meta_data ->> 'address', '')), 300),
          city = left(trim(coalesce(new.raw_user_meta_data ->> 'city', '')), 80),
          serves = left(trim(coalesce(new.raw_user_meta_data ->> 'serves', '')), 600),
          experience_years = v_exp,
          known_brand = coalesce(public.known_brand_of(new.email), ''),
          member_status = v_status, status_changed_at = now(), status_changed_by = case when v_status = 'approved' then 'Registration' else '' end,
          listed = v_status = 'approved' and listed,
          profile_completed_at = now(), updated_at = now()
        where user_id = new.id;
        -- Past work given at registration (at most 10)
        if jsonb_typeof(new.raw_user_meta_data -> 'work') = 'array' then
          for w in select value from jsonb_array_elements(new.raw_user_meta_data -> 'work') loop
            exit when n >= 10;
            if char_length(trim(coalesce(w ->> 'title', ''))) >= 3 then
              begin v_year := nullif(w ->> 'year', '')::int; exception when others then v_year := null; end;
              if v_year is not null and v_year not between 1950 and 2100 then v_year := null; end if;
              insert into public.business_work (user_id, title, description, client_name, machines, year, sort)
              values (new.id, left(trim(w ->> 'title'), 120), left(trim(coalesce(w ->> 'description', '')), 600), left(trim(coalesce(w ->> 'clientName', '')), 120),
                      left(trim(coalesce(w ->> 'machines', '')), 300), v_year, n);
              n := n + 1;
            end if;
          end loop;
        end if;
      end if;
    exception when others then null; -- the profile step at first login covers it
    end;
  end if;
  return new;
end $$;

-- Saving the profile keeps Part 13's joining rules and adds the role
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
    role_title = case when p ? 'roleTitle' then public.b2b_text(p, 'roleTitle', 120) else role_title end,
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
  return public.business_public_json(b, true) || jsonb_build_object('address', b.address, 'serves', b.serves, 'experienceYears', b.experience_years,
    'memberStatus', b.member_status, 'roleTitle', b.role_title);
end $$;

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
                               'serves', b.serves, 'experienceYears', b.experience_years, 'roleTitle', b.role_title)
         || case when v_full then jsonb_build_object('address', b.address, 'memberStatus', b.member_status, 'statusNote', b.status_note,
                                                     'knownBrand', nullif(b.known_brand, ''), 'onboardedBy', nullif(b.onboarded_by, '')) else '{}'::jsonb end;
end $$;

create or replace function public.my_business() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.profiles; b public.business_profiles;
begin
  me := public.require_role(array['customer', 'provider']);
  b := public.ensure_business(me.id);
  return public.business_public_json(b, true) || jsonb_build_object(
    'address', b.address, 'serves', b.serves, 'experienceYears', b.experience_years, 'memberStatus', b.member_status, 'statusNote', b.status_note,
    'roleTitle', b.role_title, 'knownBrand', nullif(b.known_brand, ''),
    'work', public.business_work_json(me.id),
    'referredBy', (select public.business_name(me.referred_by) where me.referred_by is not null),
    'canClaimReferral', me.referred_by is null and me.created_at > now() - interval '14 days',
    'referrals', coalesce((select jsonb_agg(jsonb_build_object('name', public.business_name(p.id), 'joinedOn', p.created_at::date) order by p.created_at desc)
                           from (select * from public.profiles where referred_by = me.id order by created_at desc limit 100) p), '[]'::jsonb));
end $$;

-- The team's queue also shows the role and who onboarded
create or replace function public.admin_member_queue() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_role(array['staff', 'superadmin']);
  return jsonb_build_object(
    'members', coalesce((select jsonb_agg(x order by (x ->> 'joinedAt') desc) from (
       select jsonb_build_object('userId', b.user_id, 'slug', b.slug, 'name', b.display_name, 'person', p.full_name, 'email', p.email, 'phone', p.phone,
                                 'businessType', b.business_type, 'role', b.role_title, 'knownBrand', nullif(b.known_brand, ''), 'status', b.member_status,
                                 'statusNote', b.status_note, 'city', b.city, 'address', b.address,
                                 'serves', b.serves, 'about', b.about, 'experienceYears', b.experience_years, 'joinedAt', p.created_at,
                                 'projects', (select count(*) from public.business_work w where w.user_id = b.user_id)) x
       from public.business_profiles b join public.profiles p on p.id = b.user_id
       where b.member_status <> 'approved' order by p.created_at desc limit 300) s), '[]'::jsonb),
    'onboarded', coalesce((select jsonb_agg(x order by (x ->> 'joinedAt') desc) from (
       select jsonb_build_object('userId', b.user_id, 'slug', b.slug, 'name', b.display_name, 'email', p.email, 'businessType', b.business_type,
                                 'role', b.role_title, 'onboardedBy', b.onboarded_by, 'joinedAt', p.created_at) x
       from public.business_profiles b join public.profiles p on p.id = b.user_id
       where b.onboarded_by <> '' order by p.created_at desc limit 100) s), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(to_jsonb(r) - 'updated_at' order by r.created_at desc) from (
       select * from public.contact_requests order by status in ('new', 'contacted') desc, created_at desc limit 300) r), '[]'::jsonb),
    'settings', coalesce((select jsonb_object_agg(business_type, onboarding) from public.member_type_settings), '{}'::jsonb),
    'domains', case when public.my_role() = 'superadmin' then coalesce((select jsonb_agg(jsonb_build_object('domain', domain, 'brand', brand) order by brand) from public.known_company_domains), '[]'::jsonb) end);
end $$;

-- ───────────────────────────── Public numbers: how members grow ─────────────────────────────
-- Growth is shown only from members who chose to share it, and only when at least 3 of them have two months or more
create or replace function public.public_ecosystem_stats() returns jsonb
language sql stable security definer set search_path = public as $$
  with d as (select status, market_rupees, buyer_price_rupees from public.deals where status in ('in_progress', 'quality_check', 'delivered', 'completed')),
       g as (select (public.business_growth_json(b.user_id, false) ->> 'revenuePct')::numeric pct
             from public.business_profiles b join public.profiles p on p.id = b.user_id and p.active
             where b.show_growth and b.member_status = 'approved'),
       gg as (select pct from g where pct is not null)
  select jsonb_build_object(
    'businesses', (select count(*) from public.profiles where active and role in ('customer', 'provider')),
    'partners', (select count(*) from public.profiles where active and role in ('provider', 'partner')),
    'dealsDone', (select count(*) from d where status in ('delivered', 'completed')),
    'qualityChecks', (select count(*) from public.deal_quality_checks where result = 'pass'),
    'avgSavingPct', (select round(avg(100.0 * (market_rupees - buyer_price_rupees) / market_rupees)) from d where market_rupees > buyer_price_rupees),
    'engineerVisits', (select count(*) from public.engineer_requests where status in ('visited', 'closed')),
    'problemsSolved', (select count(*) from public.business_problems where status = 'solved'),
    'growthMembers', case when (select count(*) from gg) >= 3 then (select count(*) from gg) end,
    'growingMembers', case when (select count(*) from gg) >= 3 then (select count(*) from gg where pct > 0) end,
    'medianGrowthPct', case when (select count(*) from gg) >= 3 then (select round(percentile_cont(0.5) within group (order by pct)) from gg) end)
$$;

do $$
declare f text;
begin
  foreach f in array array['admin_save_known_domain(text,text)', 'admin_delete_known_domain(text)', 'admin_search_experience(text)', 'save_my_work(jsonb)',
                           'save_my_business(jsonb)', 'my_business()', 'business_view(text)', 'admin_member_queue()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  execute 'revoke execute on function public.known_company(text) from public';
  execute 'grant execute on function public.known_company(text) to anon, authenticated';
  execute 'revoke execute on function public.public_ecosystem_stats() from public';
  execute 'grant execute on function public.public_ecosystem_stats() to anon, authenticated';
  foreach f in array array['known_brand_of(text)', 'business_work_json(uuid)', 'handle_new_user()'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  execute 'grant select on public.known_company_domains to authenticated';
end $$;
