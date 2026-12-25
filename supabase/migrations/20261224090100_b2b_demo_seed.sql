-- Demo data for the v0.6 B2B ecosystem: business profiles and growth, problems,
-- requests for quotes, deals with papers and quality checks, engineer visits,
-- the partner catalog and resale orders, and free-tool data for Apex Controls.
-- Called by scripts/seed.mjs and the full demo seed after seed_platform_demo().
-- Only the service role can run it. It replaces the B2B demo data each time.
create or replace function public.seed_b2b_demo() returns text
language plpgsql security definer set search_path = public as $$
declare
  v_admin uuid; v_staff uuid; v_vikram uuid; v_meera uuid; v_apex uuid; v_mech uuid;
  b1 uuid; b2 uuid; b3 uuid; b4 uuid; r1 uuid; r2 uuid; r3 uuid; q uuid; d uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid;
  i1 uuid; i2 uuid; ro uuid; c uuid; e uuid; k int; v_missing text;
begin
  perform set_config('jt.mute_email', 'on', true);
  select string_agg(x, ', ') into v_missing from unnest(array['arjun.sharma@jaipurtech.in', 'pooja.rathi@jaipurtech.in', 'vikram@aravalliprecision.in',
    'meera@sitapuraauto.in', 'sales@apexcontrols.in', 'services@jaipurmechatronics.in']) x
  where not exists (select 1 from public.profiles p where p.email = x);
  if v_missing is not null then raise exception 'Create these sign-ins first (scripts/seed.mjs does it): %', v_missing; end if;
  select id into v_admin from public.profiles where email = 'arjun.sharma@jaipurtech.in';
  select id into v_staff from public.profiles where email = 'pooja.rathi@jaipurtech.in';
  select id into v_vikram from public.profiles where email = 'vikram@aravalliprecision.in';
  select id into v_meera from public.profiles where email = 'meera@sitapuraauto.in';
  select id into v_apex from public.profiles where email = 'sales@apexcontrols.in';
  select id into v_mech from public.profiles where email = 'services@jaipurmechatronics.in';
  update public.profiles set job_title = 'Quality Engineer, Jaipur Technology' where id = v_staff and job_title = '';

  delete from public.deals; delete from public.sourcing_requests; delete from public.business_problems;
  delete from public.engineer_requests; delete from public.resale_orders; delete from public.partner_catalog;
  delete from public.inv_items where owner_id = v_apex; delete from public.crm_contacts where owner_id = v_apex;
  delete from public.hr_employees where owner_id = v_apex; delete from public.business_growth where user_id in (v_apex, v_vikram, v_mech);
  update public.ref_counters set last_value = case prefix when 'PRB' then 900 when 'RFQ' then 800 when 'JTD' then 700 when 'RSL' then 600
                                                          when 'JTP' then 100 when 'ENG' then 300 else last_value end
  where prefix in ('PRB', 'RFQ', 'JTD', 'RSL', 'JTP', 'ENG');
  update public.platform_settings set buyer_commission_pct = 5, provider_commission_pct = 5 where id;

  -- Business profiles for every customer and provider
  perform public.ensure_business(p.id) from public.profiles p where p.role in ('customer', 'provider') and p.active;
  update public.business_profiles set joined_on = current_date - 400, tier = 'strategic', verified = true, city = 'Jaipur', industry = 'Industrial automation',
    founded_year = 2014, team_size = 42, about = 'PLCs, drives and control panels for factories across Rajasthan. Part of the Jaipur Technology group since last year.'
  where user_id = v_apex;
  update public.business_profiles set joined_on = current_date - 300, tier = 'growth', verified = true, city = 'Jaipur', industry = 'Software and IoT',
    founded_year = 2018, team_size = 18, about = 'Custom software, MES and IoT for small and mid-size manufacturers.'
  where user_id = v_mech;
  update public.business_profiles set joined_on = current_date - 360, tier = 'growth', city = 'Jaipur', industry = 'Precision machining',
    founded_year = 2009, team_size = 120, about = 'CNC machining of automotive and pump components.'
  where user_id = v_vikram;
  update public.business_profiles set joined_on = current_date - 200, city = 'Sitapura, Jaipur', industry = 'Auto components' where user_id = v_meera;
  -- Twelve months of figures: Apex grew after joining
  insert into public.business_growth (user_id, month, revenue_rupees, team_size, clients)
  select v_apex, (date_trunc('month', current_date) - make_interval(months => 12 - g))::date,
         round(1800000 * power(1.045, g)), 30 + g, 22 + 3 * g from generate_series(0, 12) g;
  insert into public.business_growth (user_id, month, revenue_rupees, team_size, clients)
  select v_mech, (date_trunc('month', current_date) - make_interval(months => 9 - g))::date,
         round(650000 * power(1.06, g)), 11 + (g * 7) / 9, 9 + 2 * g from generate_series(0, 9) g;
  insert into public.business_growth (user_id, month, revenue_rupees, team_size, clients)
  select v_vikram, (date_trunc('month', current_date) - make_interval(months => 11 - g))::date,
         round(7400000 * power(1.02, g)), 110 + g, 35 + g from generate_series(0, 11) g;
  update public.profiles set referred_by = v_apex where id = v_meera and referred_by is null;

  -- Problems
  insert into public.business_problems (ref, owner_id, title, details, category, nature, urgency, budget_text, budget_rupees, status, created_at, history)
  values ('PRB-901', v_vikram, 'CNC spindle keeps stopping on the night shift',
          'Two of our VMC machines stop with a spindle overload alarm between 1 and 3 AM. Day shift is fine. We lose about 60 parts a night.',
          'hardware', 'operational', 'high', 'Up to ₹3 Lakh', 300000, 'sourcing', now() - interval '3 days',
          jsonb_build_array(public.history_entry('Vikram Rathore', 'customer', 'submitted', 'Sent to Jaipur Technology'),
                            public.history_entry('Pooja Rathi', 'team', 'sourcing', 'Jaipur Technology is collecting quotes from its partners')))
  returning id into b1;
  insert into public.business_problems (ref, owner_id, title, details, category, nature, urgency, budget_text, status, created_at, history)
  values ('PRB-902', v_meera, 'Attendance and payroll live in five Excel sheets',
          'Our HR person spends four days a month joining attendance from the biometric machine with overtime and leave sheets. Mistakes every month.',
          'software', 'non_operational', 'normal', '₹1 to 2 Lakh', 'solution_offered', now() - interval '9 days',
          jsonb_build_array(public.history_entry('Meera Kulkarni', 'customer', 'submitted', 'Sent to Jaipur Technology'),
                            public.history_entry('Pooja Rathi', 'team', 'solution_offered', 'Solution offered: Attendance and payroll on one system')))
  returning id into b2;
  insert into public.business_problems (ref, owner_id, title, details, category, nature, urgency, budget_text, status, created_at, history)
  values ('PRB-903', v_apex, 'Field engineers need rugged tablets',
          'Our 20 service engineers fill paper job cards on site. We need rugged Android tablets that survive a shop floor, with a year of warranty.',
          'hardware', 'operational', 'normal', '₹6 Lakh', 'accepted', now() - interval '20 days',
          jsonb_build_array(public.history_entry('Karan Mehta', 'provider', 'submitted', 'Sent to Jaipur Technology'),
                            public.history_entry('Karan Mehta', 'provider', 'accepted', 'Accepted JTD-702')))
  returning id into b3;
  insert into public.business_problems (ref, owner_id, title, details, category, nature, urgency, status, created_at, history)
  values ('PRB-904', v_meera, 'Our website brings no enquiries',
          'We get maybe one enquiry a month from the website. Buyers find our competitors on Google first.',
          'marketing', 'non_operational', 'low', 'submitted', now() - interval '5 hours',
          jsonb_build_array(public.history_entry('Meera Kulkarni', 'customer', 'submitted', 'Sent to Jaipur Technology')))
  returning id into b4;

  -- RFQ-801: open, two quotes in
  insert into public.sourcing_requests (ref, problem_id, buyer_id, title, spec, category, quantity, deliver_city, market_rupees, closes_at, created_by, created_at)
  values ('RFQ-801', b1, v_vikram, 'Diagnose and fix spindle overload on 2 VMC machines',
          'Two vertical machining centres (Fanuc 0i-MF) stop with spindle overload alarms on the night shift only. Find the cause (cooling, supply voltage or drive) and fix it, with a 3-month guarantee.',
          'hardware', '2 machines', 'Jaipur', 290000, now() + interval '3 days', v_staff, now() - interval '2 days')
  returning id into r1;
  insert into public.sourcing_invites (rfq_id, provider_id, status, invited_at) values (r1, v_apex, 'quoted', now() - interval '2 days'), (r1, v_mech, 'quoted', now() - interval '2 days');
  insert into public.sourcing_quotes (rfq_id, provider_id, price_rupees, price_text, lead_days, warranty, notes, created_at, updated_at) values
    (r1, v_apex, 240000, '₹2.4 Lakh', 6, '3 months', 'Includes a voltage logger for one week and new drive fans if needed.', now() - interval '1 day', now() - interval '1 day'),
    (r1, v_mech, 215000, '₹2.15 Lakh', 9, '3 months', 'Thermal survey at night plus panel cooling retrofit.', now() - interval '20 hours', now() - interval '20 hours');

  -- RFQ-802 → JTD-701 offered to Meera
  insert into public.sourcing_requests (ref, problem_id, buyer_id, title, spec, category, quantity, deliver_city, market_rupees, status, closes_at, created_by, created_at)
  values ('RFQ-802', b2, v_meera, 'Attendance and payroll system for 180 workers',
          'Biometric attendance sync, shifts and overtime, leave and monthly payroll with PF and ESI reports. Training for one HR person.',
          'software', '180 workers', 'Jaipur', 210000, 'awarded', now() - interval '2 days', v_staff, now() - interval '8 days')
  returning id into r2;
  insert into public.sourcing_invites (rfq_id, provider_id, status, invited_at) values (r2, v_mech, 'awarded', now() - interval '8 days'), (r2, v_apex, 'declined', now() - interval '8 days');
  update public.sourcing_invites set decline_reason = 'Not our area' where rfq_id = r2 and provider_id = v_apex;
  insert into public.sourcing_quotes (rfq_id, provider_id, price_rupees, price_text, lead_days, warranty, notes, status, created_at)
  values (r2, v_mech, 150000, '₹1.5 Lakh', 21, '1 year support', 'Our PlantPulse HR module, set up and trained.', 'awarded', now() - interval '6 days') returning id into q;
  insert into public.deals (ref, title, summary, category, buyer_id, provider_id, problem_id, rfq_id, quote_id, provider_price_rupees, market_rupees,
                            timeline_text, status, created_by, created_at, history)
  values ('JTD-701', 'Attendance and payroll on one system',
          'Biometric attendance sync, shifts, overtime, leave and payroll with PF and ESI reports for 180 workers, set up and trained in 3 weeks.',
          'software', v_meera, v_mech, b2, r2, q, 150000, 210000, '3 weeks', 'offered', v_staff, now() - interval '2 days',
          jsonb_build_array(public.history_entry('Pooja Rathi', 'team', 'draft', 'Best quote picked from 1 quotes'),
                            public.history_entry('Pooja Rathi', 'team', 'offered', 'Offered to the client')))
  returning id into d;
  perform public.deal_default_checks(d, 'software');

  -- RFQ-803 → JTD-702: Apex buys tablets (Type 1 as a buyer), now in quality check
  insert into public.sourcing_requests (ref, problem_id, buyer_id, title, spec, category, quantity, deliver_city, market_rupees, status, closes_at, created_by, created_at)
  values ('RFQ-803', b3, v_apex, '20 rugged Android tablets with 1-year warranty',
          'IP65 rugged 10-inch Android tablets, 4G, with cases and chargers. One-year onsite warranty.', 'hardware', '20 units', 'Jaipur', 640000, 'awarded',
          now() - interval '15 days', v_staff, now() - interval '19 days')
  returning id into r3;
  insert into public.sourcing_invites (rfq_id, provider_id, status, invited_at) values (r3, v_mech, 'awarded', now() - interval '19 days');
  insert into public.sourcing_quotes (rfq_id, provider_id, price_rupees, price_text, lead_days, warranty, status, created_at)
  values (r3, v_mech, 520000, '₹5.2 Lakh', 10, '1 year onsite', 'awarded', now() - interval '17 days') returning id into q;
  insert into public.deals (ref, title, summary, category, buyer_id, provider_id, problem_id, rfq_id, quote_id, provider_price_rupees, market_rupees,
                            timeline_text, status, buyer_signed_at, provider_signed_at, jtc_signed_at, buyer_paid_at, qc_engineer_id, created_by, created_at, history)
  values ('JTD-702', '20 rugged tablets for field engineers', '20 IP65 rugged 10-inch 4G Android tablets with cases, chargers and one year of onsite warranty.',
          'hardware', v_apex, v_mech, b3, r3, q, 520000, 640000, '10 days', 'quality_check', now() - interval '12 days', now() - interval '12 days',
          now() - interval '11 days', now() - interval '10 days', v_staff, v_staff, now() - interval '15 days',
          jsonb_build_array(public.history_entry('Pooja Rathi', 'team', 'offered', 'Offered to the client'),
                            public.history_entry('Karan Mehta', 'provider', 'papers_sent', 'Client accepted. MOU and deal papers sent to both sides.'),
                            public.history_entry('Pooja Rathi', 'team', 'in_progress', 'Both MOUs signed'),
                            public.history_entry('Pooja Rathi', 'team', 'quality_check', 'Tablets arrived at the Jaipur Technology bench')))
  returning id into d;
  perform public.deal_default_checks(d, 'hardware');
  update public.deal_quality_checks set result = 'pass', checked_by = v_staff, checked_at = now() - interval '1 day', note = 'All 20 match the order'
  where deal_id = d and sort = 1;
  update public.deal_quality_checks set result = 'pass', checked_by = v_staff, checked_at = now() - interval '1 day', note = 'No damage'
  where deal_id = d and sort = 2;
  insert into public.deal_documents (deal_id, kind, party, title, needs_signature, signed_url, signed_at, signed_by) values
    (d, 'mou', 'buyer', 'MOU between Jaipur Technology and the client', true, 'https://drive.google.com/file/d/demo-apex-mou/view', now() - interval '12 days', v_apex),
    (d, 'mou', 'provider', 'MOU between Jaipur Technology and the supplier', true, 'https://drive.google.com/file/d/demo-mech-mou/view', now() - interval '12 days', v_mech);
  insert into public.deal_documents (deal_id, kind, party, title, url) values
    (d, 'purchase_order', 'provider', 'Purchase order JTD-702 to the supplier', 'https://drive.google.com/file/d/demo-po-702/view'),
    (d, 'invoice', 'buyer', 'Tax invoice from Jaipur Technology', 'https://drive.google.com/file/d/demo-invoice-702/view');

  -- JTD-700: a finished deal (hardware for Vikram from Apex)
  insert into public.deals (ref, title, summary, category, buyer_id, provider_id, provider_price_rupees, market_rupees, timeline_text, status,
                            buyer_signed_at, provider_signed_at, jtc_signed_at, buyer_paid_at, provider_paid_at, delivered_at, completed_at, qc_engineer_id,
                            created_by, created_at, history)
  values ('JTD-700', 'Panel retrofit for the heat-treatment line', 'New PLC panel, wiring and commissioning for the heat-treatment furnace line.',
          'hardware', v_vikram, v_apex, 380000, 470000, '3 weeks', 'completed', now() - interval '60 days', now() - interval '60 days', now() - interval '59 days',
          now() - interval '58 days', now() - interval '30 days', now() - interval '35 days', now() - interval '33 days', v_staff, v_admin, now() - interval '64 days',
          jsonb_build_array(public.history_entry('Arjun Sharma', 'team', 'delivered', 'Quality checks passed'),
                            public.history_entry('Vikram Rathore', 'customer', 'completed', 'Client confirmed hand-over')))
  returning id into d;
  perform public.deal_default_checks(d, 'hardware');
  update public.deal_quality_checks set result = 'pass', checked_by = v_staff, checked_at = now() - interval '36 days' where deal_id = d;

  -- Engineer visits
  insert into public.engineer_requests (ref, requester_id, purpose, details, city, site_address, preferred_on, status, engineer_id, visit_at, created_at, history)
  values ('ENG-301', v_vikram, 'inspection', 'Check the compressor and air lines before we add two machines.', 'Jaipur', 'Plot 14, VKI Area, Jaipur',
          current_date + 1, 'scheduled', v_staff, date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata' + interval '1 day 11 hours',
          now() - interval '1 day', jsonb_build_array(public.history_entry('Vikram Rathore', 'customer', 'requested', 'Engineer requested'),
                                                      public.history_entry('Pooja Rathi', 'team', 'scheduled', '')));
  insert into public.engineer_requests (ref, requester_id, purpose, details, city, status, created_at, history)
  values ('ENG-302', v_meera, 'installation', 'Install and test 3 biometric machines at the factory gates.', 'Sitapura, Jaipur', 'requested', now() - interval '3 hours',
          jsonb_build_array(public.history_entry('Meera Kulkarni', 'customer', 'requested', 'Engineer requested')));
  update public.ref_counters set last_value = 302 where prefix = 'ENG';
  update public.ref_counters set last_value = 904 where prefix = 'PRB';
  update public.ref_counters set last_value = 803 where prefix = 'RFQ';
  update public.ref_counters set last_value = 702 where prefix = 'JTD';

  -- Partner catalog: Jaipur Technology's own products for Type 1 to resell
  insert into public.partner_catalog (ref, title, kind, category, summary, details, partner_price_rupees, price_unit, suggested_price_rupees, min_qty, created_by) values
    ('JTP-101', 'JT Attendance Cloud', 'subscription', 'HR software', 'Biometric attendance, shifts and leave in the cloud.',
     'Works with common biometric machines. Mobile app for managers. Billed per user per month.', 60, 'per_user_month', 120, 10, v_admin),
    ('JTP-102', 'PlantPulse MES Core licence', 'software', 'Manufacturing', 'Production tracking and OEE for up to 20 machines.',
     'One-time licence with one year of updates. Setup by Jaipur Technology.', 180000, 'one_time', 250000, 1, v_admin),
    ('JTP-103', 'JT-100 Edge Gateway', 'hardware', 'IoT hardware', 'Connects PLCs and meters to the cloud over 4G or Ethernet.',
     'Modbus RTU/TCP and OPC-UA. DIN-rail mount. One-year warranty.', 14500, 'per_unit', 19900, 1, v_admin),
    ('JTP-104', 'Website and local SEO starter', 'service', 'Visibility', 'A 6-page website with Google Business setup.',
     'Built by Jaipur Technology''s visibility team within 15 working days.', 25000, 'one_time', 45000, 1, v_admin),
    ('JTP-105', 'Annual maintenance contract', 'service', 'Support', 'Quarterly visits by a Jaipur Technology engineer.',
     'Four preventive visits and priority support for one site.', 36000, 'per_year', 54000, 1, v_admin);
  update public.ref_counters set last_value = 105 where prefix = 'JTP';
  insert into public.resale_orders (ref, reseller_id, catalog_id, item_title, price_unit, unit_price_rupees, quantity, months, status, fulfilment_note, paid_at, created_at, history)
  select 'RSL-601', v_apex, id, title, price_unit, partner_price_rupees, 25, 12, 'fulfilled', 'Workspace "apex-client-1" is live. Login details were sent to your email.',
         now() - interval '20 days', now() - interval '25 days',
         jsonb_build_array(public.history_entry('Karan Mehta', 'provider', 'placed', 'Ordered from Jaipur Technology at the partner price'),
                           public.history_entry('Pooja Rathi', 'team', 'fulfilled', ''))
  from public.partner_catalog where ref = 'JTP-101' returning id into ro;
  insert into public.resale_orders (ref, reseller_id, catalog_id, item_title, price_unit, unit_price_rupees, quantity, status, created_at, history)
  select 'RSL-602', v_mech, id, title, price_unit, partner_price_rupees, 3, 'placed', now() - interval '2 hours',
         jsonb_build_array(public.history_entry('Priya Shekhawat', 'provider', 'placed', 'Ordered from Jaipur Technology at the partner price'))
  from public.partner_catalog where ref = 'JTP-103';
  update public.ref_counters set last_value = 602 where prefix = 'RSL';

  -- Apex's own free tools (only Apex can read these)
  insert into public.inv_items (owner_id, sku, name, category, unit, qty, reorder_level, cost_rupees, price_rupees, location) values
    (v_apex, 'PLC-S40', 'Aravalli Edge PLC S40', 'PLC', 'pcs', 14, 5, 61000, 84000, 'Rack A1'),
    (v_apex, 'HMI-7', '7-inch HMI panel', 'HMI', 'pcs', 3, 4, 18500, 26000, 'Rack A2'),
    (v_apex, 'VFD-5', '5 HP drive', 'Drives', 'pcs', 9, 3, 22000, 31000, 'Rack B1'),
    (v_apex, 'CBL-PR', 'Profinet cable', 'Cables', 'm', 420, 100, 85, 140, 'Bay 3'),
    (v_apex, 'MCB-32', 'MCB 32A', 'Switchgear', 'pcs', 60, 40, 310, 450, 'Bay 2'),
    (v_apex, 'SMPS-24', '24V SMPS 10A', 'Power', 'pcs', 2, 6, 2400, 3600, 'Rack B2');
  insert into public.inv_moves (owner_id, item_id, kind, qty, balance_after, note, created_at)
  select v_apex, id, 'in', qty, qty, 'Opening stock', now() - interval '30 days' from public.inv_items where owner_id = v_apex;
  insert into public.crm_contacts (owner_id, name, company, email, phone, city, stage, source, notes) values
    (v_apex, 'Rakesh Jain', 'Jain Polymers', 'rakesh@jainpolymers.example', '', 'Jaipur', 'client', 'Referral', 'Uses JT Attendance Cloud through us') returning id into c1;
  insert into public.crm_contacts (owner_id, name, company, city, stage, source) values
    (v_apex, 'Sunita Rao', 'Rao Dairy Equipments', 'Ajmer', 'prospect', 'Trade fair') returning id into c2;
  insert into public.crm_contacts (owner_id, name, company, city, stage, source) values
    (v_apex, 'Imran Qureshi', 'Qureshi Steel Works', 'Bhiwadi', 'lead', 'Website') returning id into c3;
  insert into public.crm_contacts (owner_id, name, company, city, stage, source) values
    (v_apex, 'Deepa Nair', 'Nair Packaging', 'Jaipur', 'client', 'Cold call') returning id into c4;
  insert into public.crm_deals (owner_id, contact_id, title, value_rupees, stage, expected_close, resale_order_id) values
    (v_apex, c1, 'Attendance Cloud, 25 users, 1 year', 36000, 'won', current_date - 25, ro),
    (v_apex, c2, 'Panel automation for pasteuriser', 420000, 'proposal', current_date + 20, null),
    (v_apex, c3, 'Edge gateways for 6 furnaces', 120000, 'new', current_date + 45, null),
    (v_apex, c4, 'AMC for packaging line', 54000, 'negotiation', current_date + 10, null);
  insert into public.crm_activities (owner_id, contact_id, kind, body, due_on, done) values
    (v_apex, c2, 'task', 'Send revised proposal with drive options', current_date, false),
    (v_apex, c3, 'call', 'Interested in remote furnace monitoring', null, true),
    (v_apex, c4, 'task', 'Visit the plant with the AMC checklist', current_date + 3, false);
  insert into public.hr_employees (owner_id, name, designation, department, joined_on, monthly_salary_rupees, status) values
    (v_apex, 'Rahul Saini', 'Service engineer', 'Service', current_date - 900, 32000, 'active'),
    (v_apex, 'Pooja Kumawat', 'Service engineer', 'Service', current_date - 500, 30000, 'active'),
    (v_apex, 'Manish Sharma', 'Panel wireman', 'Production', current_date - 1200, 24000, 'active'),
    (v_apex, 'Neelam Gupta', 'Accounts', 'Office', current_date - 700, 28000, 'active'),
    (v_apex, 'Ajay Meena', 'Sales', 'Sales', current_date - 300, 35000, 'active');
  insert into public.hr_attendance (employee_id, owner_id, day, status)
  select id, v_apex, current_date, case when name = 'Manish Sharma' then 'absent' else 'present' end from public.hr_employees where owner_id = v_apex;
  insert into public.hr_leaves (owner_id, employee_id, from_on, to_on, kind, reason, status)
  select v_apex, id, current_date + 7, current_date + 8, 'casual', 'Family function', 'pending' from public.hr_employees where owner_id = v_apex and name = 'Rahul Saini';

  -- v0.7: the demo businesses above have filled in their company profile
  update public.business_profiles set profile_completed_at = coalesce(profile_completed_at, now()) where user_id in (select id from public.profiles where email like '%.example'
    or email in ('sales@apexcontrols.in', 'services@jaipurmechatronics.in', 'vikram@aravalliprecision.in', 'meera@sitapuraauto.in'));

  -- v0.7: kinds of institution and categories of offer (Finance), plus one NBFC and one insurer
  update public.banks set kind = case short_name when 'HDFC' then 'private_bank' when 'ICICI' then 'private_bank' when 'SBI' then 'public_bank'
                                                 when 'SIDBI' then 'development_bank' else kind end where short_name in ('HDFC', 'ICICI', 'SBI', 'SIDBI');
  update public.loan_offers set category = case when title ilike '%working capital%' then 'working_capital' when title ilike '%machinery%' or title ilike '%equipment%' then 'machinery_loan'
                                                else category end;
  insert into public.banks (name, short_name, kind) values ('Rajasthan MSME Finance (demo NBFC)', 'RMF', 'nbfc'), ('Aravali General Insurance (demo)', 'AGI', 'insurer')
  on conflict (name) do update set kind = excluded.kind;
  delete from public.loan_offers where bank_id in (select id from public.banks where short_name in ('RMF', 'AGI'));
  insert into public.loan_offers (bank_id, title, rate, cap, description, category, audiences)
  select b.id, x.title, x.rate, x.cap, x.descr, x.cat, x.aud from public.banks b join (values
    ('RMF', 'Invoice Discounting for Suppliers', '1.1% a month', 'Up to ₹50 Lakh · paid in 48 hours', 'Get paid against your approved invoices from large buyers.', 'invoice_finance', array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer']),
    ('RMF', 'Small Business Term Loan', '13.5% p.a.', 'Up to ₹25 Lakh · 36 months', 'Unsecured loan for tools, vehicles and working needs of small firms and freelancers.', 'msme_loan', array['freelancer', 'system_house', 'company', 'vendor', 'dealer']),
    ('AGI', 'Factory Fire & Machinery Cover', 'From ₹9,500 a year', 'Sum insured up to ₹5 Cr', 'Covers your plant, machines and stock against fire, breakdown and natural disasters.', 'machinery_insurance', array['client', 'system_house', 'company', 'vendor', 'dealer']),
    ('AGI', 'Marine Transit Cover', '0.08% of cargo value', 'Per shipment or yearly', 'Insures goods while they travel by road, rail, sea or air.', 'marine_insurance', array['client', 'system_house', 'company', 'vendor', 'dealer']),
    ('AGI', 'Group Health Cover for Staff', 'From ₹4,200 per person a year', 'Up to ₹5 Lakh each', 'Health insurance for your team, managed from one place.', 'health_insurance', array['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer'])
  ) as x(short, title, rate, cap, descr, cat, aud) on x.short = b.short_name;

  return 'B2B demo: 4 problems, 3 quote requests, 3 deals, 2 engineer visits, 5 partner catalog items and Apex Controls'' free tools';
end $$;

revoke execute on function public.seed_b2b_demo() from public, anon, authenticated;
