-- ════════════════════════════════════════════════════════════════════════════
-- Jaipur Technology portal: FULL demo data
--
-- Paste the whole file into Supabase → SQL Editor → New query → Run.
-- Run it AFTER jaipur-portal-supabase-schema.sql.
--
-- What it does
--   * Creates (or refreshes) about 60 demo logins. Every demo login uses the
--     password  Demo@1234  and is already email-confirmed.
--   * Replaces ALL requests, loans, bank offers, banks, marketplace data and
--     platform data (projects, deliveries, services, support tickets, chats,
--     email log) with a large demo set covering all three profile types:
--     Type 1 providers and banks, Type 2 customers, Type 3 Jaipur Technology.
--   * Leaves every other account alone (for example your own superadmin).
--   * Sends no email while it runs, and adds the demo domains to the email
--     skip list, so the portal never emails a demo address.
--
-- The bulk demo addresses end in ".example", a domain reserved for examples,
-- so no real inbox can ever receive mail for them. All bank, UPI and GSTIN
-- values are fake (IFSC codes start with DEMO). Rates and offers are sample
-- content, not real bank terms.
--
-- Safe to run again: it rebuilds the same demo set each time.
-- Don't run it on a live site with real customers; it deletes their requests.
-- ════════════════════════════════════════════════════════════════════════════

create extension if not exists pgcrypto with schema extensions;
select set_config('jt.mute_email', 'on', false);

-- Temporary helper: create a confirmed email+password login, or reset an existing one
create or replace function public.demo_login(p_email text, p_name text) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid; v_email text := lower(p_email);
begin
  select id into v from auth.users where lower(email) = v_email;
  if v is null then
    v := gen_random_uuid();
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                            raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                            confirmation_token, email_change, email_change_token_new, recovery_token)
    values ('00000000-0000-0000-0000-000000000000', v, 'authenticated', 'authenticated', v_email,
            extensions.crypt('Demo@1234', extensions.gen_salt('bf')), now(),
            '{"provider": "email", "providers": ["email"]}'::jsonb, jsonb_build_object('full_name', p_name),
            now() - interval '60 days', now(), '', '', '', '');
    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), v, v::text,
            jsonb_build_object('sub', v::text, 'email', v_email, 'email_verified', true, 'phone_verified', false),
            'email', now(), now() - interval '60 days', now());
  else
    update auth.users
    set encrypted_password = extensions.crypt('Demo@1234', extensions.gen_salt('bf')),
        email_confirmed_at = coalesce(email_confirmed_at, now()), updated_at = now()
    where id = v;
  end if;
  -- The sign-up hook normally makes the profile; make sure it exists either way
  insert into public.profiles (id, email, full_name) values (v, v_email, left(p_name, 120))
  on conflict (id) do update set full_name = excluded.full_name, active = true;
  return v;
end $$;
revoke execute on function public.demo_login(text, text) from public, anon, authenticated;

do $$
declare
  -- people and companies (all invented)
  first_names text[] := array['Aarav','Ishita','Kabir','Nandini','Rahul','Sneha','Aditya','Pooja','Manish','Kavya','Harsh','Ritu','Siddharth','Anjali','Gaurav',
                              'Yash','Tanvi','Akash','Divya','Rohit','Shreya','Nikhil','Bhavna','Saurabh','Priyanka','Varun','Meghna','Deepak','Sakshi','Tarun'];
  last_names  text[] := array['Sharma','Agarwal','Jain','Rathore','Shekhawat','Gupta','Mathur','Choudhary','Saini','Khandelwal','Meena','Joshi','Bansal','Purohit','Mehta'];
  companies   text[] := array['Sanganer Tooling Works','Mansarovar Castings','Vishwakarma Forge Industries','Kota Polymers','Bhilwara Spinning Mills',
                              'Neemrana Auto Components','Alwar Steel Fabricators','Ajmer Precision Gears','Udaipur Marble Machinery','Jodhpur Handicraft Exports',
                              'Bikaner Food Processing','Sikar Agro Equipments','Chittor Cement Packaging','Pali Textile Dyeing','Bhiwadi Electro Motors',
                              'Reengus Pipes & Fittings','Tonk Solar Structures','Kishangarh Stone Cutters','Banswara Yarns','Hindaun Bearings',
                              'Dausa Pumps & Valves','Sitapura Plastics','Jaipur SEZ Electronics','Ramganj Packaging','Vatika Pharma Machines',
                              'Malviya Nagar Instruments','Phulera Rail Components','Kukas Moulds','Chomu Dairy Equipment','Bagru Print Works'];
  titles      text[] := array['Plant Head','Operations Manager','Managing Director','Production Engineer','Maintenance Lead','Purchase Manager','CFO','Automation Engineer'];
  pillars     text[] := array['grow','run','visibility','finance'];
  leads       text[] := array['Grow Lead Architect','Run Automation Lead','Visibility Lead','Finance Desk Lead'];
  notes_grow  text[] := array['Need a quote-ready website and catalog for 140 SKUs.','Want WhatsApp RFQ capture before the March trade fair.',
                              'Looking to connect Tally with our order desk.','Proposal templates for export customers in three currencies.',
                              'AMC renewals keep slipping; need reminders and SLA tracking.'];
  notes_run   text[] := array['2 shifts, 180 staff, biometric attendance at both gates.','Inventory across 3 warehouses with reorder alerts.',
                              'Vendor POs and GRN matching for 60 suppliers.','Field service tickets for 40 installed machines.',
                              'Payroll with PF/ESI for contract and permanent staff.'];
  notes_vis   text[] := array['Tenders for pumps and valves in PSU refineries.','Find plant heads at auto OEMs in NCR and Pune.',
                              'Google Business and SEO for 4 branch locations.','Track competitor pricing on GeM.',
                              'Lead scoring for 2,000 trade-fair contacts.'];
  notes_fin   text[] := array['Working capital for a ₹3 Cr export order.','Invoice financing against two OEM receivables.',
                              'GST and cashflow health check before a term loan.','Supply chain finance for 25 dealers.',
                              'Equipment finance for a new CNC cell.'];
  amounts     text[] := array['₹45 Lakh','₹1.2 Cr','₹2.5 Cr','₹80 Lakh','₹3 Cr','₹65 Lakh','₹1.8 Cr','₹95 Lakh','₹4 Cr','₹55 Lakh'];
  purposes    text[] := array['Two CNC machining centres','Hydraulic press line','Rooftop solar 500 kW','Raw material for export order',
                              'Injection moulding machines','Warehouse racking and forklifts','Paint shop automation','Working capital top-up'];

  -- marketplace providers: org | first name | last name | kind | focus
  sellers text[] := array[
    'Shekhawati Drives & Automation|Rakesh|Shekhawat|vendor|Selling Software & Hardware|approved',
    'Rajasthan IIoT Labs|Ankita|Mathur|vendor|Selling Software & Hardware|approved',
    'Marudhar Sensors|Vikas|Choudhary|vendor|Selling Hardware Only|approved',
    'Thar Software Systems|Ritika|Bansal|vendor|Selling Software Only|approved',
    'Pink City Controls|Mohit|Agarwal|vendor|Selling Software & Hardware|approved',
    'Amber Automation Services|Suresh|Saini|pines|Automation & Retrofit services|approved',
    'Jal Mahal Engineering|Komal|Joshi|pines|Engineering & Digital services|approved',
    'Hawa Mahal Retrofit Co|Imran|Qureshi|pines|Automation & Retrofit services|approved',
    'Nahargarh AMC Services|Lalit|Meena|pines|AMC & Maintenance services|approved',
    'Aravali System Integrators|Jitendra|Rathore|reseller|System House / SI|approved',
    'Mewar Panel Builders|Hemant|Purohit|reseller|System House / SI|approved',
    'Desert Field Engineers|Pallavi|Khandelwal|reseller|Field Engineer|approved',
    'Kota Edge Devices|Naveen|Gupta|vendor|Selling Hardware Only|pending',
    'Jaisalmer Commissioning Crew|Farhan|Sheikh|pines|Automation & Retrofit services|pending',
    'Pushkar SI Partners|Ajay|Sharma|reseller|System House / SI|pending',
    'Quick Deals Traders|Sunil|Verma|vendor|Selling Hardware Only|rejected'];

  -- title | type | category | pillar | price | summary
  vendor_items text[] := array[
    'EdgeGate Pro X400|hardware|Edge & IIoT Gateways|run|₹28,500 / unit|OPC-UA, Modbus and MQTT gateway with 3-year warranty.',
    'SmartMeter E3 Energy Logger|hardware|Sensors & Instrumentation|run|₹9,800 / unit|Three-phase energy logging with 1-second trends.',
    'VibeSense Wireless Vibration Node|hardware|Sensors & Instrumentation|run|₹14,200 / unit|Battery node that flags bearing faults early.',
    'Micro PLC M12|hardware|PLC & Controllers|run|₹11,500 / unit|Compact PLC with 12 I/O for packaging machines.',
    'Line OEE Dashboard|software|SCADA & MES|run|₹60,000 / yr|Live OEE, downtime reasons and shift reports.',
    'Batch Genealogy Tracker|software|SCADA & MES|run|₹85,000 / yr|Lot-level traceability from raw material to dispatch.',
    'Quote Builder for Fabricators|software|AI & Analytics|grow|₹24,000 / yr|BOM-based quotes with weight and labour costing.',
    'Dealer Order Portal|software|AI & Analytics|grow|₹36,000 / yr|B2B ordering with tiered prices and credit limits.',
    'Spec Sheet Generator|software|AI & Analytics|grow|₹18,000 / yr|Turns product data into branded PDF datasheets.',
    'Tender Alert Engine|software|AI & Analytics|visibility|₹15,000 / yr|Daily GeM and PSU tender matches by HSN code.',
    'Buyer Intent Radar|software|AI & Analytics|visibility|₹28,000 / yr|Spots companies researching your product category.',
    'Smart Cashflow Dashboard|software|AI & Analytics|finance|₹30,000 / yr|Bank and GST data turned into a 13-week cash view.',
    'Temperature Sensor PT100 Kit|hardware|Sensors & Instrumentation|run|₹2,400 / unit|Class A probe with 4-20 mA transmitter.',
    'HMI Panel 10-inch|hardware|PLC & Controllers|run|₹32,000 / unit|Touch HMI with web view and alarm history.',
    'Machine Downtime Tablet App|software|SCADA & MES|run|₹12,000 / yr|Operators log stoppages with one tap.',
    'Industrial Router 4G Dual SIM|hardware|Edge & IIoT Gateways|run|₹16,900 / unit|Failover router with VPN for remote PLC access.',
    'AI Visual Inspection Starter|software|AI & Analytics|run|₹1.5L / yr|Camera-based defect detection for one line.',
    'Price List Sync for Distributors|software|AI & Analytics|grow|₹9,600 / yr|Keeps dealer price lists in step with your ERP.',
    'Flow Meter Ultrasonic FM-50|hardware|Sensors & Instrumentation|run|₹48,000 / unit|Clamp-on meter for water and chemicals.',
    'SEO Content Kit for Manufacturers|software|AI & Analytics|visibility|₹21,000 / yr|Product page templates tuned for buyer searches.'];
  pines_items text[] := array[
    'PLC Migration S5 to S7|service|Automation & Retrofit|run|Fixed Scope|Code conversion, I/O mapping and weekend cut-over.',
    'VFD Retrofit for Pumps|service|Automation & Retrofit|run|₹18,000 / drive|Drive sizing, panel work and energy report.',
    'Annual PLC & Panel AMC|service|AMC & Maintenance|run|₹65,000 / yr|Quarterly visits, backups and 24-hour breakdown response.',
    'Compressed Air Leak Audit|service|AMC & Maintenance|run|₹22,000 / audit|Ultrasonic survey with savings report.',
    'SCADA Dashboard Build|service|Engineering & Digital|run|₹1,20,000 / project|Ignition or WinCC screens with historian.',
    'Line Commissioning Support|service|Commissioning & Installation|run|₹9,500 / day|Engineer on site for start-up and FAT/SAT.',
    'Electrical Panel Thermography|service|AMC & Maintenance|run|₹15,000 / visit|IR scan of panels with hotspot report.',
    'Product Photography & 3D Renders|service|Engineering & Digital|grow|₹30,000 / 20 SKUs|Catalog-ready photos and rotating 3D views.',
    'ERP Rollout for MSMEs|service|Engineering & Digital|grow|₹2,40,000 / project|Tally or Odoo setup with data migration.',
    'Operator Training on New Line|service|Training & Support|grow|₹12,000 / batch|Two-day hands-on course with SOP booklet.',
    'B2B Directory Listing Setup|service|Engineering & Digital|visibility|₹18,000 / pkg|IndiaMART, TradeIndia and GeM catalog setup.',
    'LinkedIn Outreach for Plant Heads|service|Engineering & Digital|visibility|₹25,000 / mo|Targeted outreach with weekly reports.',
    'Robot Cell Integration|service|Automation & Retrofit|run|On Request|Pick-and-place cell design, guarding and PLC logic.',
    'Boiler Automation Retrofit|service|Automation & Retrofit|run|₹3,50,000 / boiler|Burner management and remote monitoring.',
    'Safety PLC Validation|service|Commissioning & Installation|run|₹40,000 / machine|SIL review and test report.',
    'Remote Support Retainer|service|Training & Support|run|₹8,000 / mo|Remote PLC and HMI help within 2 hours.'];
  reseller_items text[] := array[
    'Turnkey MCC Panel Supply|service|Panels & Wiring|run|₹2,80,000 / panel|Type-tested motor control centres with drawings.',
    'PLC Panel with Wiring|service|Panels & Wiring|run|₹75,000 / bay|Panel build, ferruling and loop testing.',
    'Refurbished Servo Drives|product|Resale Products|run|₹21,000 / unit|Tested drives with 6-month warranty.',
    'Brownfield Plant Automation|service|Turnkey Projects|run|On Request|Survey, design and phased automation.',
    'Spare Parts Kit for CNC|product|Resale Products|run|₹14,500 / kit|Common sensors, relays and fuses for VMCs.',
    'Instrument Calibration Visit|service|Field Engineering|run|₹6,500 / visit|On-site calibration with NABL-traceable certificates.',
    'Cable Tray & Cabling Contract|service|Turnkey Projects|run|₹420 / metre|Supply and laying with test reports.',
    'Machine Relocation & Re-commissioning|service|Field Engineering|run|₹55,000 / machine|Dismantle, shift, level and restart.',
    'Industrial Wi-Fi Survey|service|Field Engineering|visibility|₹28,000 / site|Heat-map survey and access point plan.'];
  chat_lines text[] := array[
    'Can you share the datasheet and lead time?|Sure, attaching it here. Lead time is about 10 working days.',
    'Is installation included in the price?|Installation is extra, about ₹6,000 per day on site in Jaipur.',
    'Do you offer a demo before we buy?|Yes, we can do an online demo this week. Thursday 11 AM works?',
    'What warranty do you give?|Standard 12 months, and you can extend it to 36 months.',
    'Can you match this to our Siemens S7-1200 setup?|Yes, we have done that at two plants in Sitapura.',
    'Need GST invoice with our Rajasthan GSTIN.|No problem, please share the GSTIN and billing address.'];

  -- working variables
  v_admin uuid; v_ids uuid[] := '{}'; v_cust uuid[] := '{}'; v_cust_name text[] := '{}'; v_cust_co text[] := '{}';
  v_bank uuid; v_banks uuid[]; v_offer record; v_offers uuid[]; v_item record; v_listing record; v_listings uuid[];
  v_id uuid; v_seller uuid; v_sellers uuid[] := '{}'; v_seller_org text[] := '{}'; v_seller_kind text[] := '{}'; v_seller_status text[] := '{}';
  v_name text; v_email text; v_org text; v_slug text; v_pillar text; v_status text; v_kind text; v_note text; v_ref text;
  v_hist jsonb; v_at timestamptz; v_partner record; v_thread uuid; v_parts text[]; i int; j int; k int; n int;
  v_staff uuid; v_prov uuid[]; v_prov_kind text[]; v_proj uuid; v_ms int; v_done int; v_order record; v_ticket uuid;
  proj_titles text[] := array['Distributor CRM roll-out|grow','B2B ordering portal|grow','Quotation automation|grow','AMC renewal tracker|grow',
                              'ERP and Tally connector|grow','Tender discovery programme|visibility','Catalogue SEO and buyer outreach|visibility',
                              'GeM vendor listing and bids|visibility','Inventory and stores set-up|run','Attendance and shift rosters|run',
                              'Purchase order approvals|run','Plant analytics dashboards|run'];
  svc_names text[] := array['Inventory Cloud','Attendance Cloud','Billing & GST Invoicing','Customer Support Desk','Plant Analytics','Email Platform',
                            'Purchase Orders','Knowledge Base','Asset Tracker','Mobile App'];
  ticket_lines text[] := array[
    'order|Order still shows as with Jaipur Technology|We placed it yesterday. When will it go to the provider?',
    'delivery|Courier has not updated tracking for 3 days|The tracking page shows the same hub since Monday.',
    'service|Reports are loading slowly|The daily production report takes over a minute to open.',
    'hardware|Gateway keeps rebooting|The edge gateway restarts every few hours since the firmware update.',
    'billing|Need a corrected GST invoice|Our GSTIN on the last invoice is wrong. Please reissue.',
    'project|Can we add one more distributor?|We signed a fourth distributor and want them in the CRM too.',
    'finance|Bank asked for extra documents|HDFC asked for the last two years of ITRs. Can you pass them on?',
    'account|Please add a login for our purchase manager|Our purchase manager needs a login to track orders.',
    'software|Login page shows an error on mobile|On Android Chrome the login button does nothing.',
    'visibility|Leads from GeM look duplicated|Several leads in this week''s list are the same tender.'];
begin
  if to_regclass('public.listings') is null then
    raise exception 'Run jaipur-portal-supabase-schema.sql first (the marketplace tables are missing).';
  end if;

  -- 1. The core demo accounts, then the standard demo data
  perform public.demo_login(e, nm) from (values
    ('arjun.sharma@jaipurtech.in','Arjun Sharma'),('vikram@aravalliprecision.in','Vikram Rathore'),('meera@sitapuraauto.in','Meera Kulkarni'),
    ('rohan@kukasforgings.in','Rohan Deshmukh'),('ananya@bhiwadisteel.in','Ananya Verma'),('credit.desk@hdfcbank-partner.in','Neha Agarwal'),
    ('machinery@sidbi-partner.in','Sanjay Iyer'),('corporate@icici-partner.in','Kavita Menon'),('sme@sbi-partner.in','Rajesh Gupta'),
    ('sales@apexcontrols.in','Karan Mehta'),('services@jaipurmechatronics.in','Priya Shekhawat'),('projects@rajputanasi.in','Devendra Singh'),
    ('pooja.rathi@jaipurtech.in','Pooja Rathi')) as t(e, nm);
  perform public.seed_demo_data();
  perform public.seed_marketplace_demo();
  perform public.seed_platform_demo();
  perform public.seed_b2b_demo();
  select id into v_admin from public.profiles where email = 'arjun.sharma@jaipurtech.in';
  select id into v_staff from public.profiles where email = 'pooja.rathi@jaipurtech.in';

  -- 2. Thirty more customers
  for i in 1 .. array_length(companies, 1) loop
    v_name := first_names[i] || ' ' || last_names[1 + (i * 7) % array_length(last_names, 1)];
    v_slug := lower(regexp_replace(split_part(companies[i], ' ', 1), '[^a-zA-Z]', '', 'g'));
    v_email := lower(first_names[i]) || '.' || lower(last_names[1 + (i * 7) % array_length(last_names, 1)]) || '@' || v_slug || '.example';
    v_id := public.demo_login(v_email, v_name);
    update public.profiles
    set role = 'customer', active = true, bank_id = null, company = companies[i], job_title = titles[1 + i % array_length(titles, 1)],
        pillar_interest = pillars[1 + i % 4], last_seen_at = now() - (i * 11) * interval '1 minute'
    where id = v_id;
    v_cust := v_cust || v_id; v_cust_name := v_cust_name || v_name; v_cust_co := v_cust_co || companies[i];
  end loop;
  -- the original four demo customers join the pool too
  for v_item in select id, full_name, company from public.profiles
                where email in ('vikram@aravalliprecision.in','meera@sitapuraauto.in','rohan@kukasforgings.in','ananya@bhiwadisteel.in') loop
    v_cust := v_cust || v_item.id; v_cust_name := v_cust_name || v_item.full_name; v_cust_co := v_cust_co || v_item.company;
  end loop;
  n := array_length(v_cust, 1);

  -- 3. Four more banks, their officers, and more offers
  for v_item in select * from (values
      ('Axis Bank MSME Desk','AXIS','credit@axis-msme.example','Rhea Kapoor','8.75% p.a.','Up to ₹4 Cr · 84-month tenure','Axis Plant Expansion Loan','Term loans for new lines, sheds and utilities.','9.4% p.a.','Revolving · 30-day setup','Axis Export Packing Credit','Pre-shipment finance against confirmed export orders.'),
      ('Kotak Business Banking','KOTAK','sme@kotak-business.example','Aman Malhotra','9.1% p.a.','Up to ₹2 Cr · 60-month tenure','Kotak Machinery Finance','Finance for CNC, moulding and press machines.','8.95% p.a.','Up to ₹1.5 Cr','Kotak Solar Rooftop Loan','Rooftop solar for factories with net-metering support.'),
      ('Bank of Baroda Industrial','BOB','industry@bob-desk.example','Sunita Rao','8.6% p.a.','Up to ₹5 Cr · CGTMSE cover','BoB MSME Term Loan','Collateral-light term loans under CGTMSE.','9.0% p.a.','Revolving OD','BoB Working Capital Line','Cash credit against stock and receivables.'),
      ('Tata Capital SME Finance','TATA CAP','sme@tatacap-desk.example','Vivek Nair','10.5% p.a.','Up to ₹75 Lakh · 48-hr sanction','Tata Capital Invoice Discounting','Funds against approved OEM invoices.','11.0% p.a.','Up to ₹50 Lakh','Tata Capital Unsecured Business Loan','Quick unsecured loans for MSMEs with 2+ years vintage.')
    ) as b(name, short, email, officer, r1, c1, t1, d1, r2, c2, t2, d2) loop
    insert into public.banks (name, short_name) values (v_item.name, v_item.short) returning id into v_bank;
    v_id := public.demo_login(v_item.email, v_item.officer);
    update public.profiles set role = 'partner', active = true, bank_id = v_bank, company = v_item.name, job_title = 'Credit Manager',
      last_seen_at = now() - interval '3 hours' where id = v_id;
    insert into public.loan_offers (bank_id, title, rate, cap, description) values
      (v_bank, v_item.t1, v_item.r1, v_item.c1, v_item.d1), (v_bank, v_item.t2, v_item.r2, v_item.c2, v_item.d2);
  end loop;
  insert into public.loan_offers (bank_id, title, rate, cap, description)
  select b.id, x.title, x.rate, x.cap, x.descr from (values
    ('HDFC','HDFC Solar Plant Loan','8.5% p.a.','Up to ₹2 Cr','Finance for rooftop and ground-mount captive solar.'),
    ('SIDBI','SIDBI Green Efficiency Loan','7.9% p.a.','Up to ₹1 Cr','For energy-efficient motors, VFDs and compressors.'),
    ('ICICI','ICICI Supply Chain Finance','9.0% p.a.','Dealer & vendor programs','Short-term finance across your dealer network.'),
    ('SBI','SBI e-Mudra Business Loan','8.8% p.a.','Up to ₹10 Lakh','Quick loans for small machine purchases.')) as x(short, title, rate, cap, descr)
  join public.banks b on b.short_name = x.short;

  -- 4. Pillar enquiries (about 120)
  for i in reverse 120 .. 1 loop
    v_pillar := case when i % 9 = 0 then 'finance' else pillars[1 + i % 3] end;
    select * into v_item from public.catalog_items where pillar = v_pillar order by sort offset (i * 7) % (select count(*) from public.catalog_items where pillar = v_pillar) limit 1;
    k := 1 + (i * 5) % n;
    v_at := now() - (i * 9) * interval '1 hour' - (i % 7) * interval '13 minutes';
    v_status := (array['submitted','submitted','submitted','in_review','in_review','quote_sent','quote_sent','closed','submitted','withdrawn'])[1 + i % 10];
    v_note := case v_pillar when 'grow' then notes_grow[1 + i % 5] when 'run' then notes_run[1 + i % 5] when 'visibility' then notes_vis[1 + i % 5] else notes_fin[1 + i % 5] end;
    v_hist := jsonb_build_array(jsonb_build_object('at', v_at, 'byName', v_cust_name[k], 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin'));
    if v_status in ('in_review', 'quote_sent', 'closed') then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '3 hours', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'in_review', 'note', 'Assigned to ' || leads[1 + i % 4]);
    end if;
    if v_status in ('quote_sent', 'closed') then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '1 day', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'quote_sent',
                                             'note', 'Quote: ₹' || (40 + (i * 13) % 260) || ',000 for phase 1');
    end if;
    if v_status = 'closed' then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '4 days', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'closed', 'note', 'Customer accepted the quote');
    elsif v_status = 'withdrawn' then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '5 hours', 'byName', v_cust_name[k], 'byRole', 'customer', 'status', 'withdrawn', 'note', 'Withdrawn by customer');
    end if;
    insert into public.enquiries (ref, user_id, pillar, item, item_group, company, contact_email, notes, amount_text, status, assigned_to, admin_note, history, created_at, updated_at)
    values (public.next_ref(case v_pillar when 'grow' then 'GRW' when 'run' then 'RUN' when 'visibility' then 'VIS' else 'FCO' end),
            v_cust[k], v_pillar, v_item.title, v_item.item_group, v_cust_co[k], (select email from public.profiles where id = v_cust[k]), v_note,
            case when v_pillar = 'finance' then amounts[1 + i % 10] else '' end, v_status,
            case when v_status in ('in_review', 'quote_sent', 'closed') then leads[1 + i % 4] else '' end,
            case when v_status in ('quote_sent', 'closed') then 'Quote: ₹' || (40 + (i * 13) % 260) || ',000 for phase 1' else '' end,
            v_hist, v_at, v_at + interval '1 day');
  end loop;

  -- 5. Bank loan enquiries (about 35)
  select array_agg(o.id order by o.created_at, o.title) into v_offers from public.loan_offers o where o.active;
  for i in reverse 35 .. 1 loop
    select o.*, b.name as bank_name into v_offer from public.loan_offers o join public.banks b on b.id = o.bank_id
    where o.id = v_offers[1 + (i * 3) % array_length(v_offers, 1)];
    select full_name into v_partner from public.profiles where bank_id = v_offer.bank_id and role = 'partner' order by created_at limit 1;
    k := 1 + (i * 7) % n;
    v_at := now() - (i * 17) * interval '1 hour';
    v_status := (array['submitted','routed','term_sheet_issued','approved','submitted','routed','declined','approved','term_sheet_issued','withdrawn'])[1 + i % 10];
    v_hist := jsonb_build_array(jsonb_build_object('at', v_at, 'byName', v_cust_name[k], 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin for ' || v_offer.bank_name));
    if v_status <> 'submitted' and v_status <> 'withdrawn' then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '6 hours', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'routed', 'note', 'KYC and GST checked, routed to ' || v_offer.bank_name);
    end if;
    if v_status in ('term_sheet_issued', 'approved') then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '2 days', 'byName', coalesce(v_partner.full_name, 'Bank officer'), 'byRole', 'partner', 'status', 'term_sheet_issued',
                                             'note', v_offer.rate || ', ' || (36 + (i % 4) * 12) || ' months');
    end if;
    if v_status = 'approved' then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '5 days', 'byName', coalesce(v_partner.full_name, 'Bank officer'), 'byRole', 'partner', 'status', 'approved', 'note', 'Sanction letter issued');
    elsif v_status = 'declined' then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '3 days', 'byName', coalesce(v_partner.full_name, 'Bank officer'), 'byRole', 'partner', 'status', 'declined', 'note', 'DSCR below 1.25 for the requested amount');
    elsif v_status = 'withdrawn' then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '8 hours', 'byName', v_cust_name[k], 'byRole', 'customer', 'status', 'withdrawn', 'note', 'Withdrawn by customer');
    end if;
    insert into public.loan_requests (ref, user_id, offer_id, bank_id, offer_title, amount_text, amount_rupees, company, purpose, status,
                                      routed_at, decided_at, bank_note, admin_note, history, created_at, updated_at)
    values (public.next_ref('FIN'), v_cust[k], v_offer.id, v_offer.bank_id, v_offer.title, amounts[1 + i % 10], public.parse_rupees(amounts[1 + i % 10]),
            v_cust_co[k], purposes[1 + i % 8], v_status,
            case when v_status in ('routed', 'term_sheet_issued', 'approved', 'declined') then v_at + interval '6 hours' end,
            case when v_status in ('approved', 'declined') then v_at + interval '4 days' end,
            case v_status when 'term_sheet_issued' then v_offer.rate || ', ' || (36 + (i % 4) * 12) || ' months, processing fee 0.5%'
                          when 'approved' then 'Sanction letter issued. Disbursal after site visit.'
                          when 'declined' then 'DSCR below 1.25 for the requested amount. Happy to look at a smaller limit.' else '' end,
            case when v_status <> 'submitted' then 'KYC and GST checked' else '' end,
            v_hist, v_at, v_at + interval '1 day');
  end loop;

  -- 6. Marketplace providers and their access requests
  for i in 1 .. array_length(sellers, 1) loop
    v_parts := string_to_array(sellers[i], '|');
    v_org := v_parts[1];
    v_slug := lower(regexp_replace(v_org, '[^a-zA-Z]', '', 'g'));
    v_email := lower(v_parts[2]) || '@' || left(v_slug, 24) || '.example';
    v_seller := public.demo_login(v_email, v_parts[2] || ' ' || v_parts[3]);
    update public.profiles set role = case when v_parts[6] = 'approved' then 'provider' else 'customer' end, active = true, bank_id = null, company = v_org, job_title = 'Founder',
      pillar_interest = case v_parts[4] when 'vendor' then 'run' when 'pines' then 'grow' else 'visibility' end,
      last_seen_at = now() - (i * 17) * interval '1 minute' where id = v_seller;
    insert into public.seller_access (user_id, kind, provider_kind, org_name, focus, gst_id, note, status, decided_by_name, decided_at, created_at)
    values (v_seller, v_parts[4], case when v_parts[5] = 'Field Engineer' or i % 5 = 0 then 'freelancer' else 'organization' end, v_org, v_parts[5], '08DEMO' || lpad(i::text, 9, '0'),
            case v_parts[6] when 'rejected' then 'GST certificate did not match the company name' else 'Requested from the ' || initcap(v_parts[4]) || ' console' end,
            v_parts[6], case when v_parts[6] = 'pending' then '' else 'Arjun Sharma' end,
            case when v_parts[6] = 'pending' then null else now() - (20 - i) * interval '1 day' end,
            case when v_parts[6] = 'pending' then now() - i * interval '2 hours' else now() - (25 - i) * interval '1 day' end);
    if v_parts[6] = 'approved' then
      -- Type 1 provider profile; some also carry support duties for Jaipur Technology (Rules R1.6)
      insert into public.provider_profiles (user_id, provider_kind, org_name, capabilities, support_scopes, about)
      values (v_seller, case when v_parts[5] = 'Field Engineer' or i % 5 = 0 then 'freelancer' else 'organization' end, v_org,
              case v_parts[4] when 'vendor' then array['software', 'hardware'] when 'pines' then array['service', 'visibility'] else array['integration', 'service'] end,
              case when v_parts[4] = 'vendor' and i % 2 = 1 then array['hardware', 'delivery'] when v_parts[4] = 'pines' and i % 2 = 0 then array['service']
                   when v_parts[4] = 'reseller' and i % 2 = 0 then array['software'] else '{}'::text[] end,
              'Jaipur-based ' || lower(v_parts[5]) || '.')
      on conflict (user_id) do update set provider_kind = excluded.provider_kind, org_name = excluded.org_name, capabilities = excluded.capabilities,
        support_scopes = excluded.support_scopes, about = excluded.about;
      insert into public.payout_details (user_id, beneficiary, upi_id, account_number, ifsc, gstin)
      values (v_seller, v_org || ' Pvt Ltd', left(v_slug, 20) || '@demo', '9999' || lpad((i * 7919)::text, 8, '0'),
              'DEMO0' || lpad(i::text, 6, '0'), '08DEMO' || lpad(i::text, 9, '0'));
    end if;
    v_sellers := v_sellers || v_seller; v_seller_org := v_seller_org || v_org; v_seller_kind := v_seller_kind || v_parts[4]; v_seller_status := v_seller_status || v_parts[6];
  end loop;

  -- 7. Listings for approved providers (round-robin over each kind's catalogue)
  for i in 1 .. array_length(v_sellers, 1) loop
    continue when v_seller_status[i] <> 'approved';
    j := (select count(*) from unnest(v_seller_kind[1:i]) x where x = v_seller_kind[i]); -- this provider's position within its kind
    k := (select count(*) from unnest(v_seller_kind) x where x = v_seller_kind[i]) - (select count(*) from generate_subscripts(v_seller_kind, 1) s
          where v_seller_kind[s] = v_seller_kind[i] and v_seller_status[s] <> 'approved');                   -- approved providers of this kind
    foreach v_note in array case v_seller_kind[i] when 'vendor' then vendor_items when 'pines' then pines_items else reseller_items end loop
      v_parts := string_to_array(v_note, '|');
      continue when (array_position(case v_seller_kind[i] when 'vendor' then vendor_items when 'pines' then pines_items else reseller_items end, v_note) - 1) % k <> j - 1;
      insert into public.listings (owner_id, kind, item_type, category, pillar, title, summary, price_text, provider_name, active, created_at, updated_at)
      values (v_sellers[i], v_seller_kind[i], v_parts[2], v_parts[3], v_parts[4], v_parts[1], v_parts[6], v_parts[5], v_seller_org[i],
              (array_position(case v_seller_kind[i] when 'vendor' then vendor_items when 'pines' then pines_items else reseller_items end, v_note)) % 9 <> 0,
              now() - (i + length(v_note) % 20) * interval '1 day', now() - (length(v_note) % 5) * interval '1 day');
    end loop;
  end loop;

  -- 8. Orders and enquiries from customers to live listings (about 60)
  select array_agg(l.id order by l.created_at, l.title) into v_listings from public.listings l
  where l.active and not l.hidden_by_admin and public.seller_approved(l.owner_id, l.kind);
  for i in reverse 60 .. 1 loop
    select * into v_listing from public.listings where id = v_listings[1 + (i * 11) % array_length(v_listings, 1)];
    k := 1 + (i * 3) % n;
    continue when v_listing.owner_id = v_cust[k];
    v_kind := case when i % 3 = 0 then 'enquiry' else 'order' end;
    v_status := case v_kind when 'order' then (array['placed','accepted','fulfilled','accepted','forwarded','fulfilled','declined','cancelled'])[1 + i % 8]
                            else (array['placed','accepted','forwarded','declined'])[1 + i % 4] end;
    v_at := now() - (i * 5) * interval '1 hour';
    v_hist := jsonb_build_array(jsonb_build_object('at', v_at, 'byName', v_cust_name[k], 'byRole', 'customer', 'status', 'placed',
                                                   'note', case v_kind when 'order' then 'Purchase order sent to Jaipur Technology for ' else 'Enquiry sent to Jaipur Technology about ' end || v_listing.title));
    if v_status <> 'placed' then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '2 hours', 'byName', case when i % 2 = 0 then 'Pooja Rathi' else 'Arjun Sharma' end,
                                             'byRole', case when i % 2 = 0 then 'staff' else 'superadmin' end, 'status', 'forwarded',
                                             'note', 'Checked by Jaipur Technology and sent to ' || v_listing.provider_name);
    end if;
    v_note := case v_status
      when 'accepted' then 'Confirmed. Dispatch or start within ' || (3 + i % 10) || ' working days.'
      when 'fulfilled' then 'Delivered and signed off.'
      when 'declined' then 'Sorry, we cannot meet the requested timeline this month.' else '' end;
    if v_status in ('accepted', 'fulfilled') then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '4 hours', 'byName', v_listing.provider_name, 'byRole', 'seller', 'status', 'accepted', 'note', 'Confirmed. Dispatch or start within ' || (3 + i % 10) || ' working days.');
    end if;
    if v_status = 'fulfilled' then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '6 days', 'byName', v_listing.provider_name, 'byRole', 'seller', 'status', 'fulfilled', 'note', v_note);
    elsif v_status = 'declined' then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '5 hours', 'byName', v_listing.provider_name, 'byRole', 'seller', 'status', 'declined', 'note', v_note);
    elsif v_status = 'cancelled' then
      v_hist := v_hist || jsonb_build_object('at', v_at + interval '2 hours', 'byName', v_cust_name[k], 'byRole', 'customer', 'status', 'cancelled', 'note', 'Cancelled by buyer');
    end if;
    insert into public.market_requests (ref, kind, buyer_id, listing_id, seller_id, listing_title, item_type, provider_name, price_text, buyer_role,
                                        company, contact_email, notes, status, seller_note, history, created_at, updated_at,
                                        forwarded_at, ship_to, payout_status)
    values (public.next_ref(case v_kind when 'order' then 'ORD' else 'MKT' end), v_kind, v_cust[k], v_listing.id, v_listing.owner_id,
            v_listing.title, v_listing.item_type, v_listing.provider_name, v_listing.price_text, (array['si','engineer','manufacturer'])[1 + i % 3],
            v_cust_co[k], (select email from public.profiles where id = v_cust[k]),
            case v_kind when 'order' then (1 + i % 6) || ' units for our ' || (array['Line 1','Line 2','new plant','Sitapura unit','RIICO unit'])[1 + i % 5]
                        else 'Please share price for ' || (2 + i % 8) || ' units and delivery time to Jaipur.' end,
            v_status, v_note, v_hist, v_at, v_at + interval '4 hours',
            case when v_status <> 'placed' then v_at + interval '2 hours' end,
            case when v_kind = 'order' and v_listing.item_type in ('hardware', 'product')
                 then (array['Line 1','Line 2','Main plant','Stores','Unit 2'])[1 + i % 5] || ', ' || v_cust_co[k] || ', RIICO Industrial Area, Rajasthan 3020' || lpad((i % 90)::text, 2, '0') else '' end,
            case when v_status = 'fulfilled' and v_kind = 'order' then (array['pending','paid'])[1 + i % 2] else 'not_due' end);
  end loop;

  -- 9. Chats, all through Jaipur Technology (Rules R2.4): order threads with the
  --    buyer, the provider and the team, and direct threads with Jaipur Technology
  i := 0;
  for v_order in select m.* from public.market_requests m
                 where m.forwarded_at is not null and m.status not in ('declined', 'cancelled') and m.seller_id is not null
                   and m.ref not in ('ORD-1001')
                 order by m.created_at desc limit 24 loop
    i := i + 1;
    v_parts := string_to_array(chat_lines[1 + i % array_length(chat_lines, 1)], '|');
    v_at := now() - (i * 3) * interval '1 hour';
    v_thread := public.chat_thread_for('order', v_order.id, v_order.ref || ' · ' || v_order.listing_title, v_order.buyer_id);
    insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
      (v_thread, v_order.buyer_id, (select full_name || ' · ' || company from public.profiles where id = v_order.buyer_id), v_parts[1], v_at),
      (v_thread, v_order.seller_id, (select full_name || ' · ' || company from public.profiles where id = v_order.seller_id), v_parts[2], v_at + interval '40 minutes');
    if i % 3 = 0 then
      perform public.chat_add(v_thread, v_staff);
      insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at)
      values (v_thread, v_staff, 'Pooja Rathi · Jaipur Technology', 'Jaipur Technology here. We will confirm the final price and dates on this order today.', v_at + interval '55 minutes');
    end if;
  end loop;
  for i in 1 .. 6 loop
    k := 1 + (i * 9) % n;
    v_at := now() - i * interval '5 hours';
    v_thread := public.open_support_chat_for(v_cust[k]);
    perform public.chat_add(v_thread, case when i % 2 = 0 then v_staff else v_admin end);
    insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at) values
      (v_thread, v_cust[k], v_cust_name[k] || ' · ' || v_cust_co[k], (array['How do I become a provider on the marketplace?','Can you speed up our loan routing?',
                                                   'Who handles AMC for the Run modules?','We need two more logins for our team.',
                                                   'Can we pay for ORD orders by NEFT?','Is there a demo of the attendance app?'])[i], v_at),
      (v_thread, case when i % 2 = 0 then v_staff else v_admin end,
       case when i % 2 = 0 then 'Pooja Rathi · Jaipur Technology' else 'Arjun Sharma · Jaipur Technology' end,
       (array['Open Become a Provider from your menu and apply as a freelancer or organization. We review it within a day.',
              'Routed it just now. HDFC usually replies within two working days.',
              'Jaipur Technology looks after AMC. We will set up your visit schedule this week.',
              'Ask them to sign up, then we will link them to your company.',
              'Yes. The payment details are in My Requests once the order is accepted.',
              'Yes, we can show it on a call on Thursday at 11 AM.'])[i], v_at + interval '20 minutes');
  end loop;

  -- providers by what they can do, for projects, services and tickets below
  select array_agg(p.user_id order by p.org_name), array_agg(a.kind order by p.org_name) into v_prov, v_prov_kind
  from public.provider_profiles p join lateral (select kind from public.seller_access s where s.user_id = p.user_id and s.status = 'approved' limit 1) a on true;

  -- 10. Projects and goals (about 24)
  for i in 1 .. 24 loop
    k := 1 + (i * 5) % n;
    v_parts := string_to_array(proj_titles[1 + i % array_length(proj_titles, 1)], '|');
    v_status := (array['in_progress','planning','in_progress','review','completed','in_progress','on_hold','completed'])[1 + i % 8];
    v_at := now() - (10 + i * 3) * interval '1 day';
    insert into public.projects (ref, customer_id, pillar, title, summary, status, value_text, start_on, due_on, goal_metric, goal_target, goal_current,
                                 created_by, created_at, updated_at, completed_at)
    values (public.next_ref('PRJ'), v_cust[k], v_parts[2], v_parts[1] || ' for ' || v_cust_co[k],
            'Delivered by Jaipur Technology' || case when i % 4 = 0 then ' with its own team.' else ' with a partner provider.' end,
            v_status, (array['₹2.4 Lakh','₹6 Lakh','₹45,000 / month','₹3.2 Lakh','₹1.1 Lakh','₹9 Lakh'])[1 + i % 6],
            v_at::date, (v_at + interval '75 days')::date,
            case when v_parts[2] = 'visibility' then (array['Qualified leads per month','Tenders matched per month','Catalogue pages ranking'])[1 + i % 3] else '' end,
            case when v_parts[2] = 'visibility' then 40 + (i % 3) * 20 end,
            case when v_parts[2] = 'visibility' then 8 + (i * 7) % 45 end,
            case when i % 2 = 0 then v_staff else v_admin end, v_at, now() - (i % 6) * interval '1 day',
            case when v_status = 'completed' then now() - (i % 6) * interval '1 day' end)
    returning id into v_proj;
    v_ms := 3 + i % 2;
    v_done := case v_status when 'planning' then 0 when 'review' then v_ms when 'completed' then v_ms else (i % v_ms) end;
    for j in 1 .. v_ms loop
      insert into public.project_milestones (project_id, title, due_on, status, sort, done_at)
      values (v_proj, (array['Requirements signed off','Set-up and data import','Build and testing','Training and go-live'])[j],
              (v_at + (j * 18) * interval '1 day')::date,
              case when j <= v_done then 'done' when j = v_done + 1 and v_status = 'in_progress' then 'in_progress' else 'pending' end, j,
              case when j <= v_done then v_at + (j * 17) * interval '1 day' end);
    end loop;
    if i % 4 <> 0 then
      j := 1 + (i * 3) % array_length(v_prov, 1);
      insert into public.project_members (project_id, user_id, role_label, payout_status)
      values (v_proj, v_prov[j], (array['Delivery partner','Integration partner','Hardware supplier'])[1 + i % 3],
              case when v_status = 'completed' then (array['pending','paid'])[1 + i % 2] else 'not_due' end)
      on conflict do nothing;
    end if;
    insert into public.project_updates (project_id, author_id, author_name, author_side, body, visibility, created_at) values
      (v_proj, v_staff, 'Pooja Rathi', 'team', 'Project started by Jaipur Technology.', 'customer', v_at),
      (v_proj, v_staff, 'Pooja Rathi', 'team', (array['Kick-off done. Next: data import.','First milestone is done. On track for the due date.',
                                                       'Waiting for the customer''s user list.','Ready for the customer to check.'])[1 + i % 4], 'customer', v_at + interval '12 days');
    if i % 3 = 0 then
      insert into public.project_updates (project_id, author_id, author_name, author_side, body, visibility, created_at)
      values (v_proj, v_admin, 'Arjun Sharma', 'team', 'Partner asked for two more days on testing. Customer not told yet.', 'internal', v_at + interval '14 days');
    end if;
  end loop;

  -- 11. Hardware deliveries for accepted and fulfilled orders
  i := 0;
  for v_order in select m.* from public.market_requests m
                 where m.kind = 'order' and m.status in ('accepted', 'fulfilled') and m.item_type in ('hardware', 'product') and m.ship_to <> ''
                 order by m.created_at loop
    i := i + 1;
    v_status := case when v_order.status = 'fulfilled' then 'delivered' else (array['preparing','dispatched','in_transit','out_for_delivery','failed'])[1 + i % 5] end;
    insert into public.deliveries (ref, customer_id, shipper_id, order_id, items, ship_to, status, courier, tracking_no, expected_on, received_at, history, created_at, updated_at)
    values (public.next_ref('DLV'), v_order.buyer_id, case when i % 3 = 0 then null else v_order.seller_id end, v_order.id,
            (1 + i % 4) || ' × ' || v_order.listing_title, v_order.ship_to, v_status,
            case when v_status = 'preparing' then '' else (array['Blue Dart','Safexpress','Delhivery','DTDC'])[1 + i % 4] end,
            case when v_status = 'preparing' then '' else 'DEMO-' || lpad((40000 + i * 137)::text, 6, '0') end,
            (now() + ((i % 6) - 2) * interval '1 day')::date,
            case when v_status = 'delivered' and i % 2 = 0 then now() - interval '1 day' end,
            jsonb_build_array(jsonb_build_object('at', v_order.updated_at, 'byName', 'Pooja Rathi', 'byRole', 'staff', 'status', 'preparing', 'note', 'Delivery set up by Jaipur Technology'))
            || case when v_status <> 'preparing' then jsonb_build_array(jsonb_build_object('at', v_order.updated_at + interval '1 day', 'byName', v_order.provider_name, 'byRole', 'provider',
                       'status', v_status, 'note', case v_status when 'failed' then 'Nobody at the gate to receive it. Will retry.' else '' end)) else '[]'::jsonb end,
            v_order.updated_at, now() - (i % 4) * interval '1 day');
  end loop;

  -- 12. Services and their health (about 30)
  for i in 1 .. 30 loop
    k := 1 + (i * 7) % n;
    v_status := (array['operational','operational','operational','degraded','operational','maintenance','operational','down','operational','operational'])[1 + i % 10];
    j := 1 + (i * 5) % array_length(v_prov, 1);
    insert into public.customer_services (ref, customer_id, provider_id, name, plan, status, health, last_change_at, created_at)
    values (public.next_ref('SRV'), v_cust[k], case when i % 3 = 0 then null else v_prov[j] end, svc_names[1 + i % array_length(svc_names, 1)],
            (array['Monthly','Annual · 1 plant','Annual · 3 plants','50 users'])[1 + i % 4], case when i % 13 = 0 then 'paused' else 'active' end,
            v_status, now() - (i % 9) * interval '1 day' - (i % 5) * interval '1 hour', now() - (30 + i) * interval '1 day')
    returning id into v_id;
    insert into public.service_events (service_id, health, note, by_name, by_side, created_at) values
      (v_id, 'operational', 'Service set up', 'Pooja Rathi', 'team', now() - (30 + i) * interval '1 day');
    if v_status <> 'operational' then
      insert into public.service_events (service_id, health, note, by_name, by_side, created_at)
      values (v_id, v_status, case v_status when 'degraded' then 'Slower than usual at shift change. Adding capacity.'
                                            when 'maintenance' then 'Planned upgrade tonight, 30 minutes.'
                                            else 'Not responding since this morning. The team is on it.' end,
              case when i % 3 = 0 then 'Pooja Rathi · Jaipur Technology' else 'Provider support' end, case when i % 3 = 0 then 'team' else 'provider' end,
              now() - (i % 9) * interval '1 day' - (i % 5) * interval '1 hour');
    end if;
  end loop;

  -- 13. Support tickets from customers, providers and banks (about 28)
  for i in 1 .. 28 loop
    v_parts := string_to_array(ticket_lines[1 + i % array_length(ticket_lines, 1)], '|');
    v_status := (array['open','in_progress','waiting_on_user','resolved','closed','in_progress','open'])[1 + i % 7];
    v_at := now() - (i * 7) * interval '1 hour';
    if i % 7 = 0 then
      v_id := v_prov[1 + i % array_length(v_prov, 1)]; v_kind := 'provider';
    elsif i % 9 = 0 then
      select id into v_id from public.profiles where role = 'partner' and active order by email offset (i % 4) limit 1; v_kind := 'bank';
    else
      v_id := v_cust[1 + (i * 11) % n]; v_kind := 'customer';
    end if;
    insert into public.support_tickets (ref, opener_id, opener_side, category, subject, priority, status, assigned_to, first_response_due, first_response_at,
                                        resolved_at, closed_at, history, created_at, updated_at)
    values (public.next_ref('SUP'), v_id, v_kind, v_parts[1], v_parts[2], (array['normal','high','low','urgent','normal'])[1 + i % 5], v_status,
            case when v_status = 'open' and i % 2 = 1 then null
                 when v_parts[1] in ('hardware', 'delivery') then (select user_id from public.provider_profiles where support_scopes && array['hardware', 'delivery'] order by org_name limit 1)
                 when i % 2 = 0 then v_staff else v_admin end,
            v_at + case (array['normal','high','low','urgent','normal'])[1 + i % 5] when 'urgent' then interval '2 hours' when 'high' then interval '8 hours' when 'low' then interval '72 hours' else interval '24 hours' end,
            case when v_status <> 'open' then v_at + interval '90 minutes' end,
            case when v_status in ('resolved', 'closed') then v_at + interval '1 day' end,
            case when v_status = 'closed' then v_at + interval '2 days' end,
            jsonb_build_array(jsonb_build_object('at', v_at, 'byName', (select full_name from public.profiles where id = v_id), 'byRole', v_kind, 'status', 'open', 'note', 'Ticket opened')),
            v_at, v_at + interval '2 hours')
    returning id into v_ticket;
    v_thread := public.chat_thread_for('ticket', v_ticket, (select ref from public.support_tickets where id = v_ticket) || ' · ' || v_parts[2], v_id);
    insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at)
    values (v_thread, v_id, (select full_name || ' · ' || company from public.profiles where id = v_id), v_parts[3], v_at);
    if v_status <> 'open' then
      perform public.chat_add(v_thread, v_staff);
      insert into public.chat_messages (thread_id, sender_id, sender_name, body, created_at)
      values (v_thread, v_staff, 'Pooja Rathi · Jaipur Technology',
              case v_status when 'waiting_on_user' then 'Thanks. Could you send a screenshot or the reference number so we can check?'
                            when 'resolved' then 'This is fixed now. Please reopen the ticket if you still see it.'
                            when 'closed' then 'Done. Closing this ticket.' else 'We are looking into it and will update you here today.' end,
              v_at + interval '90 minutes');
    end if;
  end loop;

  -- Thread times follow their latest message; people have read what they sent
  update public.chat_threads ct set last_message_at = coalesce((select max(created_at) from public.chat_messages m where m.thread_id = ct.id), ct.last_message_at);
  update public.chat_participants cp set last_read_at = coalesce((select max(created_at) from public.chat_messages m where m.thread_id = cp.thread_id and m.sender_id = cp.user_id), now() - interval '30 days');
  -- v0.7: what kind each demo institution is, and each offer's category
  update public.banks set kind = case short_name when 'AXIS' then 'private_bank' when 'KOTAK' then 'private_bank' when 'BOB' then 'public_bank'
                                                 when 'TATA CAP' then 'nbfc' else kind end where kind = 'bank';
  update public.loan_offers set category = case when title ilike '%working capital%' or title ilike '%overdraft%' then 'working_capital'
                                                when title ilike '%machinery%' or title ilike '%equipment%' then 'machinery_loan'
                                                when title ilike '%invoice%' or title ilike '%bill discount%' then 'invoice_finance'
                                                when title ilike '%term%' then 'term_loan' when title ilike '%trade%' or title ilike '%letter of credit%' then 'trade_finance'
                                                else category end where category = 'business_loan';
end $$;

drop function public.demo_login(text, text);
select set_config('jt.mute_email', '', false);

-- Summary of what is now in the database
select 'logins' as what, count(*) as how_many from public.profiles
union all select 'banks', count(*) from public.banks
union all select 'bank offers', count(*) from public.loan_offers
union all select 'pillar enquiries', count(*) from public.enquiries
union all select 'loan requests', count(*) from public.loan_requests
union all select 'type 1 providers', count(*) from public.profiles where role = 'provider'
union all select 'type 3 team (staff and superadmin)', count(*) from public.profiles where role in ('staff', 'superadmin')
union all select 'provider applications', count(*) from public.seller_access
union all select 'marketplace listings', count(*) from public.listings
union all select 'marketplace orders & enquiries', count(*) from public.market_requests
union all select 'chat threads', count(*) from public.chat_threads
union all select 'chat messages', count(*) from public.chat_messages
union all select 'projects', count(*) from public.projects
union all select 'hardware deliveries', count(*) from public.deliveries
union all select 'services', count(*) from public.customer_services
union all select 'support tickets', count(*) from public.support_tickets
union all select 'emails queued by the seed', count(*) from public.email_outbox;
