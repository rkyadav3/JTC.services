-- Demo data for the v0.4 platform: a team member, projects and goals,
-- deliveries, services and their health, support tickets and chats.
-- Called by scripts/seed.mjs after seed_demo_data() and seed_marketplace_demo().
-- Only the service role can run it. It wipes projects, deliveries, services,
-- tickets, chats and the email log, then loads the demo set. No emails are sent
-- while it runs, and the demo domains are added to the email skip list.
create or replace function public.seed_platform_demo() returns text
language plpgsql security definer set search_path = public as $$
declare
  v_admin uuid; v_staff uuid; v_vikram uuid; v_meera uuid; v_rohan uuid; v_ananya uuid; v_apex uuid; v_mech uuid; v_neha uuid;
  o_plc uuid; l_mes uuid; v_fin414 uuid;
  p1 uuid; p2 uuid; p3 uuid; p4 uuid; d1 uuid; s1 uuid; s2 uuid; k1 uuid; k2 uuid; k3 uuid; k4 uuid; t uuid; v_missing text;
begin
  perform set_config('jt.mute_email', 'on', true);
  select string_agg(e, ', ') into v_missing from unnest(array['pooja.rathi@jaipurtech.in', 'sales@apexcontrols.in', 'services@jaipurmechatronics.in']) e
  where not exists (select 1 from public.profiles p where p.email = e);
  if v_missing is not null then
    raise exception 'Create these sign-ins first (scripts/seed.mjs does it): %', v_missing;
  end if;

  if to_regclass('public.meetings') is not null then
    delete from public.meetings;
    update public.ref_counters set last_value = 6003 where prefix = 'MTG';
  end if;
  delete from public.chat_threads;
  delete from public.support_tickets;
  delete from public.service_checks;
  delete from public.customer_services;
  delete from public.deliveries;
  delete from public.projects;
  delete from public.email_outbox;
  update public.ref_counters set last_value = case prefix when 'PRJ' then 2004 when 'DLV' then 3002 when 'SRV' then 4004 when 'SUP' then 5004 else last_value end
  where prefix in ('PRJ', 'DLV', 'SRV', 'SUP');
  update public.platform_settings set email_skip_domains = (
    select array_agg(distinct d) from unnest(email_skip_domains || array['jaipurtech.in', 'aravalliprecision.in', 'sitapuraauto.in', 'kukasforgings.in',
      'bhiwadisteel.in', 'hdfcbank-partner.in', 'sidbi-partner.in', 'icici-partner.in', 'sbi-partner.in', 'apexcontrols.in',
      'jaipurmechatronics.in', 'rajputanasi.in']) d)
  where id;

  select id into v_admin from public.profiles where email = 'arjun.sharma@jaipurtech.in';
  update public.profiles set role = 'staff', active = true, bank_id = null, full_name = 'Pooja Rathi', company = 'Jaipur Technology', job_title = 'Customer Success Lead', last_seen_at = now() - interval '3 minutes'
    where email = 'pooja.rathi@jaipurtech.in' returning id into v_staff;
  select id into v_vikram from public.profiles where email = 'vikram@aravalliprecision.in';
  select id into v_meera from public.profiles where email = 'meera@sitapuraauto.in';
  select id into v_rohan from public.profiles where email = 'rohan@kukasforgings.in';
  select id into v_ananya from public.profiles where email = 'ananya@bhiwadisteel.in';
  select id into v_apex from public.profiles where email = 'sales@apexcontrols.in';
  select id into v_mech from public.profiles where email = 'services@jaipurmechatronics.in';
  select id into v_neha from public.profiles where email = 'credit.desk@hdfcbank-partner.in';
  select id into o_plc from public.market_requests where ref = 'ORD-1001';
  select id into l_mes from public.listings where title = 'PlantPulse MES Core' limit 1;
  select id into v_fin414 from public.loan_requests where ref = 'FIN-414';
  update public.provider_profiles set capabilities = array['service', 'integration', 'visibility'] where user_id = v_mech;

  -- Jaipur Technology's own Run catalogue (Rules R2.5)
  delete from public.listings where by_platform;
  insert into public.listings (owner_id, kind, item_type, category, pillar, title, summary, price_text, provider_name, by_platform, created_at) values
    (v_admin, 'pines', 'service', 'Managed Services', 'run', 'Managed Plant Cloud & Backups', 'Jaipur Technology hosts, patches and backs up your plant apps with a 99.5% uptime target.', '₹9,500 / month', 'Jaipur Technology', true, now() - interval '5 days'),
    (v_admin, 'pines', 'service', 'Managed Services', 'run', 'Run Desk: Support for Your Apps', 'One support desk for every Run app you use, with response targets by priority.', '₹4,000 / month', 'Jaipur Technology', true, now() - interval '5 days');

  -- Projects
  insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, start_on, due_on, source_ref, created_by, created_at, updated_at)
  values ('PRJ-2001', v_vikram, 'grow', 'CRM & ERP Connector for Distributors',
          'CRM for three distributors with a two-way ERP connector, built by Jaipur Mechatronics under Jaipur Technology.',
          'in_progress', '₹6.5 Lakh', current_date - 21, current_date + 24, 'GRW-105', v_admin, now() - interval '21 days', now() - interval '2 hours')
  returning id into p1;
  insert into public.project_members (project_id, user_id, role_label, added_at) values (p1, v_mech, 'Integration partner', now() - interval '21 days');
  insert into public.project_milestones (project_id, title, due_on, status, sort, done_at) values
    (p1, 'Requirements and data map signed off', current_date - 14, 'done', 1, now() - interval '14 days'),
    (p1, 'CRM set up with distributor pipelines', current_date - 4, 'done', 2, now() - interval '5 days'),
    (p1, 'ERP connector: orders and stock sync', current_date + 10, 'in_progress', 3, null),
    (p1, 'User training and go-live', current_date + 24, 'pending', 4, null);
  insert into public.project_updates (project_id, author_id, author_name, author_side, body, visibility, created_at) values
    (p1, v_admin, 'Arjun Sharma', 'team', 'Project started by Jaipur Technology from GRW-105.', 'customer', now() - interval '21 days'),
    (p1, v_mech, 'Priya Shekhawat', 'provider', 'CRM pipelines for all three distributors are live in the test space.', 'customer', now() - interval '5 days'),
    (p1, v_mech, 'Priya Shekhawat', 'provider', 'ERP vendor API is slow on bulk stock reads; batching it nightly.', 'internal', now() - interval '2 days'),
    (p1, v_staff, 'Pooja Rathi', 'team', 'Order sync works end to end in testing. Stock sync is next.', 'customer', now() - interval '2 hours');

  insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, start_on, due_on, goal_metric, goal_target, goal_current, created_by, created_at, updated_at)
  values ('PRJ-2002', v_rohan, 'visibility', 'Tender & Lead Visibility Programme',
          'Monthly tender discovery, catalogue SEO and buyer outreach for forged flanges.',
          'in_progress', '₹45,000 / month', current_date - 40, current_date + 50, 'Qualified tender leads per month', 40, 26, v_admin, now() - interval '40 days', now() - interval '1 day')
  returning id into p2;
  insert into public.project_members (project_id, user_id, role_label, added_at) values (p2, v_mech, 'SEO and catalogue', now() - interval '40 days');
  insert into public.project_milestones (project_id, title, due_on, status, sort, done_at) values
    (p2, 'Catalogue and product pages audit', current_date - 30, 'done', 1, now() - interval '30 days'),
    (p2, 'GeM and CPPP tender alerts live', current_date - 20, 'done', 2, now() - interval '21 days'),
    (p2, 'Reach 40 qualified leads a month', current_date + 50, 'in_progress', 3, null);
  insert into public.project_updates (project_id, author_id, author_name, author_side, body, visibility, created_at) values
    (p2, v_mech, 'Priya Shekhawat', 'provider', 'November closed at 26 qualified leads, up from 11 in October.', 'customer', now() - interval '1 day');

  insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, start_on, due_on, created_by, created_at, updated_at)
  values ('PRJ-2003', v_meera, 'run', 'Attendance & Shift Roster Roll-out',
          'Biometric attendance for 140 staff across two shifts, with terminals supplied by Apex Controls India.',
          'review', '₹2.1 Lakh', current_date - 30, current_date + 2, v_admin, now() - interval '30 days', now() - interval '3 hours')
  returning id into p3;
  insert into public.project_members (project_id, user_id, role_label, added_at) values (p3, v_apex, 'Hardware supplier', now() - interval '30 days');
  insert into public.project_milestones (project_id, title, due_on, status, sort, done_at) values
    (p3, 'Shift rules and roster set up', current_date - 20, 'done', 1, now() - interval '21 days'),
    (p3, 'Six biometric terminals installed', current_date - 6, 'done', 2, now() - interval '6 days'),
    (p3, 'Two weeks of parallel run', current_date - 1, 'done', 3, now() - interval '1 day');
  insert into public.project_updates (project_id, author_id, author_name, author_side, body, visibility, created_at) values
    (p3, v_staff, 'Pooja Rathi', 'team', 'All milestones are done. Please check the attendance reports and accept the work, or ask for changes.', 'customer', now() - interval '3 hours');

  insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, created_by, created_at, updated_at)
  values ('PRJ-2004', v_ananya, 'grow', 'Quotation Automation for Steel Tubes', 'Dynamic tube pricing by grade, size and freight, with PDF quotes.',
          'planning', '₹3.8 Lakh', v_staff, now() - interval '6 hours', now() - interval '6 hours')
  returning id into p4;

  -- Deliveries
  insert into public.deliveries (ref, customer_id, shipper_id, order_id, items, ship_to, status, courier, tracking_no, expected_on, history, created_at, updated_at)
  values ('DLV-3001', v_vikram, v_apex, o_plc, '4 × Aravalli Edge PLC S40', 'Plot G-112, Sitapura Industrial Area, Jaipur 302022',
          'in_transit', 'Safexpress', 'SFX-JPR-448120', current_date + 3,
          jsonb_build_array(
            jsonb_build_object('at', now() - interval '2 days', 'byName', 'Pooja Rathi', 'byRole', 'staff', 'status', 'preparing', 'note', 'Delivery set up by Jaipur Technology'),
            jsonb_build_object('at', now() - interval '1 day', 'byName', 'Karan Mehta (Apex Controls India)', 'byRole', 'provider', 'status', 'dispatched', 'note', 'Packed with test certificates'),
            jsonb_build_object('at', now() - interval '5 hours', 'byName', 'Karan Mehta (Apex Controls India)', 'byRole', 'provider', 'status', 'in_transit', 'note', 'Left the Jaipur hub')),
          now() - interval '2 days', now() - interval '5 hours')
  returning id into d1;
  insert into public.deliveries (ref, customer_id, shipper_id, project_id, items, ship_to, status, courier, tracking_no, expected_on, history, created_at, updated_at)
  values ('DLV-3002', v_meera, v_apex, p3, '6 × biometric attendance terminals', 'Sitapura Auto Parts, Line 2, RIICO Industrial Area, Sitapura, Jaipur 302022',
          'delivered', 'Blue Dart', 'BD-77341209', current_date - 8,
          jsonb_build_array(
            jsonb_build_object('at', now() - interval '12 days', 'byName', 'Pooja Rathi', 'byRole', 'staff', 'status', 'preparing', 'note', 'Delivery set up by Jaipur Technology'),
            jsonb_build_object('at', now() - interval '10 days', 'byName', 'Karan Mehta (Apex Controls India)', 'byRole', 'provider', 'status', 'dispatched', 'note', ''),
            jsonb_build_object('at', now() - interval '8 days', 'byName', 'Karan Mehta (Apex Controls India)', 'byRole', 'provider', 'status', 'delivered', 'note', 'Signed for at the Line 2 gate')),
          now() - interval '12 days', now() - interval '8 days');

  -- Services and health
  insert into public.customer_services (ref, customer_id, provider_id, name, plan, status, health, notes, last_change_at, created_at)
  values ('SRV-4001', v_vikram, v_apex, 'PlantPulse MES Core', 'Annual · 3 lines', 'active', 'operational', '', now() - interval '9 days', now() - interval '60 days') returning id into s1;
  insert into public.customer_services (ref, customer_id, provider_id, name, plan, status, health, notes, last_change_at, created_at)
  values ('SRV-4002', v_meera, null, 'Attendance Cloud', '140 staff · 2 shifts', 'active', 'degraded', 'Hosted by Jaipur Technology', now() - interval '50 minutes', now() - interval '28 days') returning id into s2;
  insert into public.customer_services (ref, customer_id, provider_id, name, plan, status, health, created_at)
  values ('SRV-4003', v_rohan, v_mech, 'Tender Radar Alerts', 'Monthly', 'active', 'operational', now() - interval '35 days');
  insert into public.customer_services (ref, customer_id, provider_id, name, plan, status, health, monitor_url, created_at)
  values ('SRV-4004', v_vikram, null, 'Distributor Portal Hosting', 'Managed Plant Cloud', 'active', 'unknown', 'https://example.com', now() - interval '2 days');
  insert into public.service_events (service_id, health, note, by_name, by_side, created_at) values
    (s1, 'operational', 'Service set up', 'Arjun Sharma', 'team', now() - interval '60 days'),
    (s1, 'maintenance', 'Historian upgrade, 30 minutes', 'Karan Mehta · Apex Controls India', 'provider', now() - interval '9 days' - interval '40 minutes'),
    (s1, 'operational', 'Upgrade finished', 'Karan Mehta · Apex Controls India', 'provider', now() - interval '9 days'),
    (s2, 'operational', 'Service set up', 'Pooja Rathi', 'team', now() - interval '28 days'),
    (s2, 'degraded', 'Punches sync up to 10 minutes late at shift change. We are adding capacity.', 'Pooja Rathi · Jaipur Technology', 'team', now() - interval '50 minutes');

  -- Support tickets (Rules R5)
  insert into public.support_tickets (ref, opener_id, opener_side, category, related_ref, subject, priority, status, assigned_to, first_response_due, first_response_at, history, created_at, updated_at)
  values ('SUP-5001', v_meera, 'customer', 'service', 'SRV-4002', 'Attendance sync is slow at shift change', 'high', 'in_progress', v_staff,
          now() - interval '2 hours' + interval '8 hours', now() - interval '80 minutes',
          jsonb_build_array(jsonb_build_object('at', now() - interval '2 hours', 'byName', 'Meera Kulkarni', 'byRole', 'customer', 'status', 'open', 'note', 'Ticket opened'),
                            jsonb_build_object('at', now() - interval '90 minutes', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'open', 'note', 'Assigned to Pooja Rathi')),
          now() - interval '2 hours', now() - interval '50 minutes') returning id into k1;
  insert into public.support_tickets (ref, opener_id, opener_side, category, related_ref, subject, priority, status, assigned_to, first_response_due, history, created_at, updated_at)
  values ('SUP-5002', v_vikram, 'customer', 'delivery', 'DLV-3001', 'Can the PLCs arrive before 28 December?', 'normal', 'open', v_apex,
          now() - interval '30 hours' + interval '24 hours',
          jsonb_build_array(jsonb_build_object('at', now() - interval '30 hours', 'byName', 'Vikram Rathore', 'byRole', 'customer', 'status', 'open', 'note', 'Ticket opened'),
                            jsonb_build_object('at', now() - interval '29 hours', 'byName', 'Pooja Rathi', 'byRole', 'staff', 'status', 'open', 'note', 'Assigned to Karan Mehta')),
          now() - interval '30 hours', now() - interval '29 hours') returning id into k2;
  insert into public.support_tickets (ref, opener_id, opener_side, category, related_ref, subject, priority, status, assigned_to, first_response_due, first_response_at, resolved_at, history, created_at, updated_at)
  values ('SUP-5003', v_apex, 'provider', 'billing', 'ORD-1001', 'When is the payout for ORD-1001?', 'low', 'resolved', v_admin,
          now() - interval '3 days' + interval '72 hours', now() - interval '2 days', now() - interval '2 days',
          jsonb_build_array(jsonb_build_object('at', now() - interval '3 days', 'byName', 'Karan Mehta', 'byRole', 'provider', 'status', 'open', 'note', 'Ticket opened'),
                            jsonb_build_object('at', now() - interval '2 days', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'resolved', 'note', 'Payout is due once the order is fulfilled')),
          now() - interval '3 days', now() - interval '2 days') returning id into k3;
  insert into public.support_tickets (ref, opener_id, opener_side, category, subject, priority, status, first_response_due, history, created_at, updated_at)
  values ('SUP-5004', v_neha, 'bank', 'account', 'Please add a second HDFC credit officer', 'normal', 'open',
          now() - interval '20 minutes' + interval '24 hours',
          jsonb_build_array(jsonb_build_object('at', now() - interval '20 minutes', 'byName', 'Neha Agarwal', 'byRole', 'partner', 'status', 'open', 'note', 'Ticket opened')),
          now() - interval '20 minutes', now() - interval '20 minutes') returning id into k4;

  -- Chats: every one runs through Jaipur Technology (Rules R2.4)
  t := public.chat_thread_for('ticket', k1, 'SUP-5001 · Attendance sync is slow at shift change', v_meera);
  perform public.chat_add(t, v_staff);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_meera, 'Meera Kulkarni · Sitapura Auto Parts', 'At the 6 AM shift change, punches show up 8 to 10 minutes late on the dashboard.', now() - interval '2 hours'),
    (t, v_staff, 'Pooja Rathi · Jaipur Technology', 'Thanks Meera. We see the queue backing up at shift change and are adding capacity today.', now() - interval '80 minutes'),
    (t, v_meera, 'Meera Kulkarni · Sitapura Auto Parts', 'Thank you. Payroll closes on the 30th, so we need it fixed before then.', now() - interval '50 minutes');
  t := public.chat_thread_for('ticket', k2, 'SUP-5002 · Can the PLCs arrive before 28 December?', v_vikram);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_vikram, 'Vikram Rathore · Aravalli Precision Works', 'Our line trial is on the 29th. Can the four PLCs reach Sitapura before the 28th?', now() - interval '30 hours');
  t := public.chat_thread_for('ticket', k3, 'SUP-5003 · When is the payout for ORD-1001?', v_apex);
  perform public.chat_add(t, v_admin);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_apex, 'Karan Mehta · Apex Controls India', 'When will Jaipur Technology release the payout for ORD-1001?', now() - interval '3 days'),
    (t, v_admin, 'Arjun Sharma · Jaipur Technology', 'Payouts go out within 7 days of an order being marked fulfilled. ORD-1001 is still on its way.', now() - interval '2 days');
  t := public.chat_thread_for('ticket', k4, 'SUP-5004 · Please add a second HDFC credit officer', v_neha);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_neha, 'Neha Agarwal · HDFC Bank Industrial Desk', 'Rahul from our Malviya Nagar desk will also review Jaipur Technology applications. Can you give him a login?', now() - interval '20 minutes');

  t := public.chat_thread_for('order', o_plc, 'ORD-1001 · Aravalli Edge PLC S40', v_vikram);
  perform public.chat_add(t, v_staff);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, masked, created_at) values
    (t, v_vikram, 'Vikram Rathore · Aravalli Precision Works', 'Does the S40 support Profinet as well as Modbus TCP?', false, now() - interval '4 hours'),
    (t, v_apex, 'Karan Mehta · Apex Controls India', 'Modbus TCP and OPC-UA out of the box. Profinet needs the PN-2 add-on card. Call me on [phone hidden] for details.', true, now() - interval '3 hours'),
    (t, v_staff, 'Pooja Rathi · Jaipur Technology', 'Vikram, if you need the PN-2 card we can add it to this order. Just say so here.', false, now() - interval '2 hours');

  t := public.chat_thread_for('project', p1, 'PRJ-2001 · CRM & ERP Connector for Distributors', v_vikram);
  perform public.chat_add(t, v_admin);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_mech, 'Priya Shekhawat · Jaipur Mechatronics', 'Order sync is working in test. Can someone from stores check the stock numbers on Thursday?', now() - interval '3 hours'),
    (t, v_vikram, 'Vikram Rathore · Aravalli Precision Works', 'Yes, Sunil from stores will check on Thursday morning.', now() - interval '2 hours');

  t := public.chat_thread_for('loan', v_fin414, 'FIN-414 · HDFC Industrial Equipment Loan', v_vikram);
  perform public.chat_add(t, v_admin);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_admin, 'Arjun Sharma · Jaipur Technology', 'Neha, the audited financials for the last two years are attached to FIN-414 in the portal.', now() - interval '100 minutes'),
    (t, v_neha, 'Neha Agarwal · HDFC Bank Industrial Desk', 'Thank you. We will share the term sheet within two working days.', now() - interval '40 minutes');

  insert into public.chat_threads (starter_id, kind, listing_id, title, topic, last_message_at, created_at)
  values (v_meera, 'listing', l_mes, 'Question about PlantPulse MES Core', 'PlantPulse MES Core', now() - interval '1 day', now() - interval '1 day' - interval '2 hours')
  returning id into t;
  perform public.chat_add(t, v_meera);
  perform public.chat_add(t, v_staff);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, is_system, created_at) values
    (t, null, 'Jaipur Technology', 'Ask Jaipur Technology anything about PlantPulse MES Core. We check with the provider and answer here.', true, now() - interval '1 day' - interval '2 hours'),
    (t, v_meera, 'Meera Kulkarni · Sitapura Auto Parts', 'Does PlantPulse work with our existing Siemens S7-1200 PLCs?', false, now() - interval '1 day' - interval '2 hours'),
    (t, v_staff, 'Pooja Rathi · Jaipur Technology', 'Yes. Apex Controls confirmed it reads S7-1200 tags over OPC-UA with no extra hardware.', false, now() - interval '1 day');

  t := public.open_support_chat_for(v_rohan);
  insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
    (t, v_rohan, 'Rohan Deshmukh · Kukas Forgings Pvt Ltd', 'Can we add the Gujarat GeM portal to the tender alerts?', now() - interval '25 minutes');


  -- v0.5: the enquiry flow and meetings (skipped if that part of the schema isn't there)
  if to_regclass('public.enquiry_proposals') is not null then
    -- GRW-108: Jaipur Technology is gathering details; Vikram has filled the brief
    update public.enquiries set status = 'gathering_details', assigned_to = 'Pooja Rathi',
      history = history || jsonb_build_array(jsonb_build_object('at', now() - interval '50 minutes', 'byName', 'Pooja Rathi', 'byRole', 'staff',
        'status', 'gathering_details', 'note', 'Jaipur Technology has a few questions for you in the enquiry chat. You can also fill in the brief.'))
    where ref = 'GRW-108';
    insert into public.enquiry_briefs (enquiry_id, goal, scope, budget_text, timeline_text, links, updated_by, updated_by_name, updated_by_side, updated_at)
    select e.id, 'Distributors see stock and place orders without calling us.',
           'CRM for 3 distributors, ERP connector for orders and stock, move 4 legacy PLC lines without downtime.',
           '₹5-8 Lakh', 'Live before the April sales season',
           '[{"label": "Current distributor order sheet", "url": "https://drive.google.com/file/d/demo-order-sheet/view"}]'::jsonb,
           v_vikram, 'Vikram Rathore', 'customer', now() - interval '20 minutes'
    from public.enquiries e where e.ref = 'GRW-108';
    t := public.chat_thread_for('enquiry', (select id from public.enquiries where ref = 'GRW-108'), 'GRW-108 · CRM', v_vikram);
    perform public.chat_add(t, v_staff);
    insert into public.chat_messages (thread_id, sender_id, sender_name, body, is_system, created_at) values
      (t, null, 'Jaipur Technology', 'Talk to Jaipur Technology about CRM here. We ask what we need to know, then send you a proposal.', true, now() - interval '51 minutes'),
      (t, v_staff, 'Pooja Rathi · Jaipur Technology', E'Thanks Vikram. A few questions before we write the proposal:\n1. Which ERP do you use today?\n2. How many people at each distributor will log in?\n3. Is there a date you must go live by?', false, now() - interval '50 minutes'),
      (t, v_vikram, 'Vikram Rathore · Aravalli Precision Works', 'Tally Prime. About 5 people per distributor. We want it live before April. I have filled in the brief too.', false, now() - interval '20 minutes');

    -- RUN-209: proposal sent to Meera, waiting for her answer
    update public.enquiries set status = 'proposal_sent', assigned_to = 'Pooja Rathi',
      history = history || jsonb_build_array(jsonb_build_object('at', now() - interval '3 minutes', 'byName', 'Pooja Rathi', 'byRole', 'staff',
        'status', 'proposal_sent', 'note', 'Proposal sent: ₹1.9 Lakh + GST a year, 3 milestones'))
    where ref = 'RUN-209';
    insert into public.enquiry_briefs (enquiry_id, goal, scope, budget_text, timeline_text, updated_by, updated_by_name, updated_by_side, updated_at)
    select e.id, 'Accurate attendance for 140 staff on 2 shifts.', 'Biometric devices at 2 gates, shift rules, monthly payroll export.',
           'Under ₹2.5 Lakh a year', 'Before the next payroll cycle', v_staff, 'Pooja Rathi', 'team', now() - interval '6 minutes'
    from public.enquiries e where e.ref = 'RUN-209';
    insert into public.enquiry_proposals (enquiry_id, version, scope, price_text, price_rupees, timeline_text, valid_until, milestones, terms, created_by, created_by_name, created_at)
    select e.id, 1, 'Run Attendance for 140 staff: 2 biometric devices at the Line 2 gates, shift and overtime rules, and a monthly payroll export. Includes setup, training for 2 supervisors and support through Jaipur Technology.',
           '₹1.9 Lakh + GST a year', 190000, '3 weeks', current_date + 14,
           jsonb_build_array(jsonb_build_object('title', 'Devices installed at both gates', 'dueOn', current_date + 7, 'amountText', '₹60,000'),
                             jsonb_build_object('title', 'Shift rules and staff enrolled', 'dueOn', current_date + 14, 'amountText', ''),
                             jsonb_build_object('title', 'First payroll export checked', 'dueOn', current_date + 21, 'amountText', '')),
           'Billed yearly. Devices stay with Sitapura Auto Parts.', v_staff, 'Pooja Rathi', now() - interval '3 minutes'
    from public.enquiries e where e.ref = 'RUN-209';
    t := public.chat_thread_for('enquiry', (select id from public.enquiries where ref = 'RUN-209'), 'RUN-209 · Attendance', v_meera);
    perform public.chat_system_message(t, 'Jaipur Technology sent a proposal (₹1.9 Lakh + GST a year). Open the enquiry in My Requests to read it and accept or decline.');

    -- Meetings: one tomorrow, one waiting to be scheduled, one held yesterday with notes
    insert into public.meetings (ref, title, agenda, status, starts_at, duration_min, host_id, enquiry_id, created_at)
    select 'MTG-6001', 'CRM discovery call with Aravalli', 'Walk through the distributor order flow and the Tally setup.', 'scheduled',
           date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata' + interval '1 day 11 hours', 45, v_staff, e.id, now() - interval '40 minutes'
    from public.enquiries e where e.ref = 'GRW-108';
    insert into public.meeting_participants (meeting_id, user_id, side, response)
    select m.id, x.u, x.s, x.r from public.meetings m, (values (v_staff, 'team', 'accepted'), (v_vikram, 'customer', 'accepted')) x(u, s, r) where m.ref = 'MTG-6001';
    insert into public.meetings (ref, title, agenda, status, preferred_times, requested_by, enquiry_id, created_at)
    select 'MTG-6002', 'Walk through the attendance proposal', 'Questions on the devices and payroll export.', 'requested', 'Any weekday after 3 PM',
           v_meera, e.id, now() - interval '2 minutes'
    from public.enquiries e where e.ref = 'RUN-209';
    insert into public.meeting_participants (meeting_id, user_id, side, response)
    select m.id, v_meera, 'customer', 'accepted' from public.meetings m where m.ref = 'MTG-6002';
    insert into public.meetings (ref, title, agenda, status, starts_at, duration_min, host_id, project_id, notes, started_at, ended_at, created_at)
    values ('MTG-6003', 'PRJ-2001 weekly check-in', 'ERP connector progress and blockers.', 'ended', now() - interval '1 day', 30, v_staff, p1,
            E'Sync fix for slow ERP API ships Thursday.\nVikram to share the distributor list by Friday.', now() - interval '1 day', now() - interval '1 day' + interval '28 minutes', now() - interval '3 days');
    insert into public.meeting_participants (meeting_id, user_id, side, response, first_joined_at, last_joined_at)
    select m.id, x.u, x.s, 'accepted', now() - interval '1 day', now() - interval '1 day'
    from public.meetings m, (values (v_staff, 'team'), (v_vikram, 'customer'), (v_mech, 'provider')) x(u, s) where m.ref = 'MTG-6003';
  end if;

  -- Thread times follow their latest message; read markers make some unread
  update public.chat_threads ct set last_message_at = coalesce((select max(created_at) from public.chat_messages m where m.thread_id = ct.id), ct.last_message_at);
  update public.chat_participants cp set last_read_at = coalesce((select max(created_at) from public.chat_messages m where m.thread_id = cp.thread_id and m.sender_id = cp.user_id), now() - interval '30 days');
  update public.chat_participants set joined_at = now() - interval '30 days';

  return 'Platform demo loaded';
end $$;

-- Seed helper: the direct thread between someone and Jaipur Technology
create or replace function public.open_support_chat_for(p_user uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid;
begin
  select id into v from public.chat_threads where kind = 'direct' and starter_id = p_user order by created_at limit 1;
  if v is null then
    insert into public.chat_threads (starter_id, kind, title, topic) values (p_user, 'direct', 'Jaipur Technology', 'Jaipur Technology') returning id into v;
  end if;
  perform public.chat_add(v, p_user);
  return v;
end $$;

revoke execute on function public.seed_platform_demo() from public, anon, authenticated;
grant execute on function public.seed_platform_demo() to service_role;
revoke execute on function public.open_support_chat_for(uuid) from public, anon, authenticated;
