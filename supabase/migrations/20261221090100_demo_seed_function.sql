-- Demo data loader. Only the service role can run it (scripts/seed.mjs calls it after
-- creating the demo sign-ins). It wipes requests, offers and banks, then loads the data
-- shown in the Stitch screens. Safe to run again.
create or replace function public.seed_demo_data() returns text
language plpgsql security definer set search_path = public as $$
declare
  v_admin uuid; v_vikram uuid; v_meera uuid; v_rohan uuid; v_ananya uuid;
  v_hdfc uuid; v_sidbi uuid; v_icici uuid; v_sbi uuid;
  o_hdfc uuid; o_sidbi uuid;
  v_missing text;
begin
  select string_agg(e, ', ') into v_missing from unnest(array[
    'arjun.sharma@jaipurtech.in', 'vikram@aravalliprecision.in', 'meera@sitapuraauto.in', 'rohan@kukasforgings.in',
    'ananya@bhiwadisteel.in', 'credit.desk@hdfcbank-partner.in', 'machinery@sidbi-partner.in',
    'corporate@icici-partner.in', 'sme@sbi-partner.in']) e
  where not exists (select 1 from public.profiles p where p.email = e);
  if v_missing is not null then
    raise exception 'Create these sign-ins first (scripts/seed.mjs does it): %', v_missing;
  end if;

  delete from public.loan_requests;
  delete from public.enquiries;
  update public.profiles set bank_id = null, role = 'customer' where role = 'partner';
  delete from public.loan_offers;
  delete from public.banks;
  update public.ref_counters set last_value = case prefix when 'GRW' then 108 when 'RUN' then 209 when 'VIS' then 304 when 'FCO' then 500 when 'FIN' then 414 else last_value end;
  update public.portal_content set pillars = (select pillars from public.portal_content where key = 'default_pillars') where key = 'pillars';

  insert into public.banks (name, short_name) values ('HDFC Bank Industrial Desk', 'HDFC') returning id into v_hdfc;
  insert into public.banks (name, short_name) values ('SIDBI Machinery Finance', 'SIDBI') returning id into v_sidbi;
  insert into public.banks (name, short_name) values ('ICICI Corporate Credit', 'ICICI') returning id into v_icici;
  insert into public.banks (name, short_name) values ('State Bank of India SME', 'SBI') returning id into v_sbi;

  update public.profiles set role = 'superadmin', active = true, full_name = 'Arjun Sharma', company = 'Jaipur Technology', job_title = 'Director of Operations', phone = '+91 98290 44120', last_seen_at = now() - interval '1 minute'
    where email = 'arjun.sharma@jaipurtech.in' returning id into v_admin;
  update public.profiles set role = 'customer', active = true, full_name = 'Vikram Rathore', company = 'Aravalli Precision Works', pillar_interest = 'grow', last_seen_at = now() - interval '2 minutes'
    where email = 'vikram@aravalliprecision.in' returning id into v_vikram;
  update public.profiles set role = 'customer', active = true, full_name = 'Meera Kulkarni', company = 'Sitapura Auto Parts', pillar_interest = 'run', last_seen_at = now() - interval '9 minutes'
    where email = 'meera@sitapuraauto.in' returning id into v_meera;
  update public.profiles set role = 'customer', active = true, full_name = 'Rohan Deshmukh', company = 'Kukas Forgings Pvt Ltd', pillar_interest = 'visibility', last_seen_at = now() - interval '24 minutes'
    where email = 'rohan@kukasforgings.in' returning id into v_rohan;
  update public.profiles set role = 'customer', active = true, full_name = 'Ananya Verma', company = 'Bhiwadi Steel Tubes', pillar_interest = 'finance', last_seen_at = now() - interval '41 minutes'
    where email = 'ananya@bhiwadisteel.in' returning id into v_ananya;
  update public.profiles set role = 'partner', active = true, bank_id = v_hdfc, full_name = 'Neha Agarwal', company = 'HDFC Bank Industrial Desk', job_title = 'Credit Manager' where email = 'credit.desk@hdfcbank-partner.in';
  update public.profiles set role = 'partner', active = true, bank_id = v_sidbi, full_name = 'Sanjay Iyer', company = 'SIDBI Machinery Finance', job_title = 'Relationship Manager' where email = 'machinery@sidbi-partner.in';
  update public.profiles set role = 'partner', active = true, bank_id = v_icici, full_name = 'Kavita Menon', company = 'ICICI Corporate Credit', job_title = 'Credit Officer' where email = 'corporate@icici-partner.in';
  update public.profiles set role = 'partner', active = true, bank_id = v_sbi, full_name = 'Rajesh Gupta', company = 'State Bank of India SME', job_title = 'SME Branch Head' where email = 'sme@sbi-partner.in';

  insert into public.loan_offers (bank_id, title, rate, cap, description) values
    (v_hdfc, 'HDFC Industrial Equipment Loan', '8.9% p.a.', 'Up to ₹5 Cr · 60-month tenure', 'Term financing for CNC machines, PLC retrofits, and automated assembly lines.') returning id into o_hdfc;
  insert into public.loan_offers (bank_id, title, rate, cap, description) values
    (v_sidbi, 'SIDBI Machinery Modernization Credit', '8.4% p.a.', 'Up to ₹3 Cr · MSME Priority', 'Low-interest credit line tailored for manufacturing upgrades and energy-efficient plant hardware.') returning id into o_sidbi;
  insert into public.loan_offers (bank_id, title, rate, cap, description) values
    (v_icici, 'ICICI Working Capital Line', '9.2% p.a.', 'Revolving OD · 48-hr sanction', 'Flexible overdraft for raw material procurement, vendor payables, and seasonal plant runs.');

  insert into public.enquiries (ref, user_id, pillar, item, item_group, company, contact_email, notes, status, assigned_to, history, created_at) values
    ('GRW-108', v_vikram, 'grow', 'CRM', 'sales', 'Aravalli Precision Works', 'vikram@aravalliprecision.in',
     'CRM and ERP connector for 3 distributors; migrate 4 legacy PLC lines without downtime.', 'in_review', 'Grow Lead Architect',
     jsonb_build_array(
       jsonb_build_object('at', now() - interval '3 hours', 'byName', 'Vikram Rathore', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin'),
       jsonb_build_object('at', now() - interval '1 hour', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'in_review', 'note', 'Assigned to Grow Lead Architect')),
     now() - interval '3 hours'),
    ('VIS-304', v_rohan, 'visibility', 'Tender Discovery', 'intel', 'Kukas Forgings Pvt Ltd', 'rohan@kukasforgings.in',
     'PSU and GeM tenders for forged flanges in West and North India.', 'submitted', '',
     jsonb_build_array(jsonb_build_object('at', now() - interval '24 minutes', 'byName', 'Rohan Deshmukh', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin')),
     now() - interval '24 minutes'),
    ('RUN-208', v_vikram, 'run', 'Inventory', 'ops', 'Aravalli Precision Works', 'vikram@aravalliprecision.in',
     '3 plant licences', 'submitted', '',
     jsonb_build_array(jsonb_build_object('at', now() - interval '95 minutes', 'byName', 'Vikram Rathore', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin')),
     now() - interval '95 minutes'),
    ('RUN-209', v_meera, 'run', 'Attendance', 'people', 'Sitapura Auto Parts', 'meera@sitapuraauto.in',
     'Biometric attendance for 140 staff across 2 shifts at Sitapura Line 2.', 'submitted', '',
     jsonb_build_array(jsonb_build_object('at', now() - interval '9 minutes', 'byName', 'Meera Kulkarni', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin')),
     now() - interval '9 minutes');

  insert into public.loan_requests (ref, user_id, offer_id, bank_id, offer_title, amount_text, amount_rupees, company, purpose, history, created_at) values
    ('FIN-412', v_ananya, o_hdfc, v_hdfc, 'HDFC Industrial Equipment Loan', '₹1.8 Cr', 18000000, 'Bhiwadi Steel Tubes', 'CNC equipment term loan for expansion',
     jsonb_build_array(jsonb_build_object('at', now() - interval '41 minutes', 'byName', 'Ananya Verma', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin for HDFC')),
     now() - interval '41 minutes'),
    ('FIN-413', v_rohan, o_sidbi, v_sidbi, 'SIDBI Machinery Modernization Credit', '₹85 Lakh', 8500000, 'Kukas Forgings Pvt Ltd', 'PLC retrofit',
     jsonb_build_array(jsonb_build_object('at', now() - interval '70 minutes', 'byName', 'Rohan Deshmukh', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin for SIDBI')),
     now() - interval '70 minutes');

  -- One loan already routed to HDFC, so the partner and customer demos show the full journey.
  insert into public.loan_requests (ref, user_id, offer_id, bank_id, offer_title, amount_text, amount_rupees, company, purpose, status, routed_at, history, created_at) values
    ('FIN-414', v_vikram, o_hdfc, v_hdfc, 'HDFC Industrial Equipment Loan', '₹1.5 Cr', 15000000, 'Aravalli Precision Works', 'Hydraulic press line and two CNC machining centres',
     'routed', now() - interval '2 hours',
     jsonb_build_array(
       jsonb_build_object('at', now() - interval '1 day', 'byName', 'Vikram Rathore', 'byRole', 'customer', 'status', 'submitted', 'note', 'Sent to Superadmin for HDFC'),
       jsonb_build_object('at', now() - interval '2 hours', 'byName', 'Arjun Sharma', 'byRole', 'superadmin', 'status', 'routed', 'note', 'Documents checked, routed to HDFC Bank Industrial Desk')),
     now() - interval '1 day');

  return 'Demo data loaded';
end $$;

revoke execute on function public.seed_demo_data() from public, anon, authenticated;
grant execute on function public.seed_demo_data() to service_role;
