-- Load-test data: 1 lakh (100,000) customers and everything they'd create.
-- FOR A SEPARATE STAGING SUPABASE PROJECT ONLY. Never run this on the live site:
-- it adds about 550 MB, more than the Free plan's 500 MB database limit.
-- See LOADTEST.md. Run it after jaipur-portal-supabase-schema.sql.
-- It works in the SQL Editor and with psql. If the SQL Editor times out, lower
-- n_customers below (for example to 20000) or use psql:
--   psql "$STAGING_DB_URL" -v ON_ERROR_STOP=1 -f scripts/loadtest/seed_1lakh.sql
-- To remove it again, run scripts/loadtest/remove_loadtest_data.sql.
--
-- Every login is  lt-<type>-<number>@loadtest.example  with password  Demo@1234
-- (e.g. lt-customer-000001@loadtest.example, lt-provider-0001@loadtest.example,
-- lt-staff-01@loadtest.example). Addresses end in .example, so no email is sent.
-- Running it again first deletes the previous load-test data.

set statement_timeout = 0;
set jt.mute_email = 'on';

do $$
declare
  n_customers int := 100000;   -- change for a smaller or bigger test
  n_providers int := greatest(n_customers / 200, 10);
  n_officers int := greatest(n_customers / 2000, 4);
  n_staff int := 20;
  v_hash text := extensions.crypt('Demo@1234', extensions.gen_salt('bf'));
  v_banks uuid[];
begin
  raise notice 'Removing earlier load-test data';
  delete from public.meetings where title like 'LT %';
  delete from public.chat_threads where title like 'LT %';
  delete from auth.users where email like 'lt-%@loadtest.example';
  delete from public.profiles where email like 'lt-%@loadtest.example';

  raise notice 'Creating % customers, % providers, % bank officers and % team members', n_customers, n_providers, n_officers, n_staff;
  create temp table lt_people on commit drop as
    select gen_random_uuid() id, 'customer' role, format('lt-customer-%s@loadtest.example', lpad(i::text, 6, '0')) email,
           format('Customer %s', i) name, format('LT Company %s', i) company, i n from generate_series(1, n_customers) i
    union all select gen_random_uuid(), 'provider', format('lt-provider-%s@loadtest.example', lpad(i::text, 4, '0')), format('Provider %s', i), format('LT Provider %s', i), i from generate_series(1, n_providers) i
    union all select gen_random_uuid(), 'partner', format('lt-bank-%s@loadtest.example', lpad(i::text, 3, '0')), format('Bank Officer %s', i), '', i from generate_series(1, n_officers) i
    union all select gen_random_uuid(), 'staff', format('lt-staff-%s@loadtest.example', lpad(i::text, 2, '0')), format('Team Member %s', i), 'Jaipur Technology', i from generate_series(1, n_staff) i;

  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
                          created_at, updated_at, confirmation_token, email_change, email_change_token_new, recovery_token)
  select '00000000-0000-0000-0000-000000000000', id, 'authenticated', 'authenticated', email, v_hash, now(),
         '{"provider": "email", "providers": ["email"]}'::jsonb, jsonb_build_object('full_name', name, 'company', company),
         now() - interval '90 days', now(), '', '', '', ''
  from lt_people;
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  select gen_random_uuid(), id, id::text, jsonb_build_object('sub', id::text, 'email', email, 'email_verified', true, 'phone_verified', false),
         'email', now(), now() - interval '90 days', now()
  from lt_people;
  insert into public.profiles (id, email, full_name, company) select id, email, name, company from lt_people on conflict (id) do nothing;

  select array_agg(id order by name) into v_banks from public.banks where active;
  if v_banks is null then raise exception 'Run the demo seed or add a bank first.'; end if;
  update public.profiles p set role = x.role, bank_id = case when x.role = 'partner' then v_banks[1 + (x.n % array_length(v_banks, 1))] end,
         last_seen_at = now() - (x.n % 600) * interval '1 minute'
  from lt_people x where x.id = p.id and x.role <> 'customer';
  insert into public.provider_profiles (user_id, provider_kind, org_name, capabilities, support_scopes)
  select id, case when n % 3 = 0 then 'freelancer' else 'organization' end, company,
         case n % 4 when 0 then array['software'] when 1 then array['hardware'] when 2 then array['service', 'integration'] else array['visibility'] end,
         case when n % 5 = 0 then array['hardware', 'delivery'] else '{}'::text[] end
  from lt_people where role = 'provider'
  on conflict (user_id) do update set provider_kind = excluded.provider_kind, org_name = excluded.org_name,
    capabilities = excluded.capabilities, support_scopes = excluded.support_scopes;
  insert into public.seller_access (user_id, kind, org_name, status, provider_kind)
  select id, case when n % 2 = 0 then 'vendor' else 'pines' end, company, 'approved', 'organization' from lt_people where role = 'provider';

  create temp table lt_c on commit drop as select id, n, company from lt_people where role = 'customer';
  create temp table lt_p on commit drop as select id, n, company from lt_people where role = 'provider';
  create index on lt_c (n); create index on lt_p (n);

  raise notice 'Enquiries, briefs and proposals';
  insert into public.enquiries (ref, user_id, pillar, item, company, notes, status, created_at)
  select format('LT-E%s', g), c.id, (array['grow', 'run', 'visibility', 'finance'])[1 + g % 4], 'Load test item ' || (g % 40), c.company, 'Load test enquiry',
         (array['submitted', 'in_review', 'gathering_details', 'proposal_sent', 'accepted', 'proposal_declined', 'closed', 'withdrawn'])[1 + g % 8],
         now() - (g % 365) * interval '1 day'
  from generate_series(1, n_customers * 2) g join lt_c c on c.n = 1 + (g % n_customers);
  insert into public.enquiry_briefs (enquiry_id, goal, scope, budget_text, timeline_text)
  select id, 'Load test goal', 'Load test scope', '₹5 Lakh', '8 weeks' from public.enquiries where ref like 'LT-E%' and status in ('gathering_details', 'proposal_sent', 'accepted');
  insert into public.enquiry_proposals (enquiry_id, version, scope, price_text, price_rupees, milestones, status)
  select id, 1, 'Load test scope of work', '₹5 Lakh', 500000, '[{"title": "Phase one"}, {"title": "Phase two"}]'::jsonb,
         case status when 'accepted' then 'accepted' when 'proposal_declined' then 'declined' else 'sent' end
  from public.enquiries where ref like 'LT-E%' and status in ('proposal_sent', 'accepted', 'proposal_declined');

  raise notice 'Loans';
  insert into public.loan_requests (ref, user_id, bank_id, offer_title, amount_text, amount_rupees, company, status, routed_at, created_at)
  select format('LT-F%s', g), c.id, v_banks[1 + g % array_length(v_banks, 1)], 'Load test loan', '₹50 Lakh', 5000000, c.company,
         (array['submitted', 'routed', 'term_sheet_issued', 'approved', 'declined', 'withdrawn'])[1 + g % 6],
         case when g % 6 between 1 and 4 then now() - (g % 90) * interval '1 day' end, now() - (g % 120) * interval '1 day'
  from generate_series(1, n_customers / 2) g join lt_c c on c.n = 1 + ((g * 7) % n_customers);

  raise notice 'Listings and marketplace orders';
  insert into public.listings (owner_id, kind, item_type, category, pillar, title, summary, price_text, provider_name, active)
  select p.id, case when p.n % 2 = 0 then 'vendor' else 'pines' end, (array['software', 'hardware', 'service', 'product'])[1 + k % 4], 'General',
         (array['grow', 'run', 'visibility'])[1 + k % 3], format('LT %s offering %s', p.company, k), 'Load test listing', '₹40,000', p.company, true
  from lt_p p cross join generate_series(1, 5) k;
  insert into public.market_requests (ref, kind, buyer_id, seller_id, listing_title, item_type, provider_name, price_text, company, status, forwarded_at, ship_to, created_at)
  select format('LT-O%s', g), case when g % 3 = 0 then 'enquiry' else 'order' end, c.id, p.id, 'LT item', 'software', p.company, '₹40,000', c.company,
         (array['placed', 'forwarded', 'accepted', 'fulfilled', 'declined', 'cancelled'])[1 + g % 6],
         case when g % 6 <> 0 then now() - (g % 60) * interval '1 day' end, 'Load test address', now() - (g % 200) * interval '1 day'
  from generate_series(1, n_customers) g
  join lt_c c on c.n = 1 + ((g * 13) % n_customers)
  join lt_p p on p.n = 1 + (g % n_providers);

  raise notice 'Projects, milestones and members';
  insert into public.projects (ref, customer_id, pillar, title, status, value_text, start_on, due_on, created_at)
  select format('LT-P%s', g), c.id, (array['grow', 'run', 'visibility'])[1 + g % 3], format('LT project %s', g),
         (array['planning', 'in_progress', 'on_hold', 'review', 'completed', 'cancelled'])[1 + g % 6], '₹5 Lakh',
         current_date - (g % 90), current_date + (g % 120), now() - (g % 180) * interval '1 day'
  from generate_series(1, n_customers / 5) g join lt_c c on c.n = 1 + ((g * 3) % n_customers);
  insert into public.project_milestones (project_id, title, due_on, status, sort)
  select pr.id, 'Milestone ' || k, current_date + k * 10, (array['pending', 'in_progress', 'done'])[1 + k % 3], k
  from public.projects pr cross join generate_series(1, 4) k where pr.ref like 'LT-P%';
  insert into public.project_members (project_id, user_id, role_label)
  select pr.id, p.id, 'Lead'
  from (select id, row_number() over () rn from public.projects where ref like 'LT-P%') pr join lt_p p on p.n = 1 + (pr.rn % n_providers);

  raise notice 'Deliveries, services and tickets';
  insert into public.deliveries (ref, customer_id, shipper_id, items, ship_to, status, created_at)
  select format('LT-D%s', g), c.id, p.id, '2 x LT hardware', 'Load test address',
         (array['preparing', 'dispatched', 'in_transit', 'out_for_delivery', 'delivered', 'failed'])[1 + g % 6], now() - (g % 60) * interval '1 day'
  from generate_series(1, n_customers / 10) g join lt_c c on c.n = 1 + ((g * 11) % n_customers) join lt_p p on p.n = 1 + (g % n_providers);
  insert into public.customer_services (ref, customer_id, provider_id, name, plan, status, health, created_at)
  select format('LT-S%s', g), c.id, p.id, format('LT service %s', g), 'Standard', case when g % 10 = 0 then 'ended' else 'active' end,
         (array['operational', 'operational', 'operational', 'degraded', 'down', 'unknown'])[1 + g % 6], now() - (g % 300) * interval '1 day'
  from generate_series(1, n_customers * 3 / 10) g join lt_c c on c.n = 1 + ((g * 17) % n_customers) join lt_p p on p.n = 1 + (g % n_providers);
  insert into public.support_tickets (ref, opener_id, opener_side, category, subject, priority, status, assigned_to, first_response_due, first_response_at, created_at)
  select format('LT-T%s', g), c.id, 'customer', (array['order', 'project', 'delivery', 'service', 'billing', 'other'])[1 + g % 6], format('LT ticket %s', g),
         (array['low', 'normal', 'high', 'urgent'])[1 + g % 4], (array['open', 'in_progress', 'waiting_on_user', 'resolved', 'closed'])[1 + g % 5],
         case when g % 4 = 0 then p.id end, now() - (g % 30) * interval '1 day' + interval '1 day',
         case when g % 5 > 0 then now() - (g % 30) * interval '1 day' end, now() - (g % 30) * interval '1 day'
  from generate_series(1, n_customers / 2) g join lt_c c on c.n = 1 + ((g * 19) % n_customers) join lt_p p on p.n = 1 + (g % n_providers);

  raise notice 'Chats: one per order, 5 messages each';
  insert into public.chat_threads (starter_id, kind, title, topic, order_id, last_message_at, created_at)
  select m.buyer_id, 'order', 'LT ' || m.ref, 'LT ' || m.ref, m.id, m.created_at + interval '2 hours', m.created_at
  from public.market_requests m where m.ref like 'LT-O%';
  insert into public.chat_participants (thread_id, user_id, side, last_read_at, joined_at)
  select t.id, m.buyer_id, 'customer', t.created_at + interval '1 hour', t.created_at from public.chat_threads t join public.market_requests m on m.id = t.order_id where t.title like 'LT %'
  union all
  select t.id, m.seller_id, 'provider', t.created_at + interval '1 hour', t.created_at from public.chat_threads t join public.market_requests m on m.id = t.order_id where t.title like 'LT %' and m.forwarded_at is not null;
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at)
  select t.id, case when k % 2 = 0 then t.starter_id end, case when k % 2 = 0 then 'Customer' else 'Jaipur Technology' end,
         'Load test message ' || k, t.created_at + k * interval '20 minutes'
  from public.chat_threads t cross join generate_series(1, 5) k where t.title like 'LT %';

  raise notice 'Meetings';
  insert into public.meetings (ref, title, status, starts_at, duration_min, host_id, created_at)
  select format('LT-M%s', g), format('LT meeting %s', g), (array['scheduled', 'ended', 'cancelled', 'scheduled'])[1 + g % 4],
         now() + ((g % 60) - 30) * interval '1 day', 30, s.id, now() - interval '40 days'
  from generate_series(1, n_customers / 5) g join (select id, n from lt_people where role = 'staff') s on s.n = 1 + (g % n_staff);
  insert into public.meeting_participants (meeting_id, user_id, side, response)
  select m.id, c.id, 'customer', 'accepted' from (select id, row_number() over () rn from public.meetings where ref like 'LT-M%') m join lt_c c on c.n = 1 + ((m.rn * 23) % n_customers)
  union all
  select m.id, m.host_id, 'team', 'accepted' from public.meetings m where m.ref like 'LT-M%';
end $$;

analyze;
select 'customers' what, count(*) from public.profiles where email like 'lt-customer-%'
union all select 'enquiries', count(*) from public.enquiries
union all select 'loans', count(*) from public.loan_requests
union all select 'orders', count(*) from public.market_requests
union all select 'projects', count(*) from public.projects
union all select 'tickets', count(*) from public.support_tickets
union all select 'chat messages', count(*) from public.chat_messages
union all select 'meetings', count(*) from public.meetings;
