// The twelve kinds of member (v0.11, Rules R23). Jaipur Technology is a tech infrastructure provider, not a marketplace:
// every member makes a profile of what they serve, their projects and their experience, and the team decides who joins how.
// Codes are the database's business types; older codes (freelancer, dealer, trader...) stay valid and sit in the nearest group.
import { supabase } from './supabase.js';
import { rpc } from './db.js';

export const MEMBER_GROUPS = [
  { id: 'engineers', title: 'Engineers and engineering agencies', text: 'Register directly with Jaipur Technology.', icon: 'engineering' },
  { id: 'partners', title: 'Vendors and service partners', text: 'Register and fill in your profile; our team checks your work and approves you.', icon: 'handshake' },
  { id: 'si', title: 'System integrators', text: 'Send a request; our sales team checks your work and onboards you.', icon: 'hub' },
  { id: 'clients', title: 'Companies and clients', text: 'Send an enquiry, or our sales team onboards you.', icon: 'factory' },
  { id: 'orgs', title: 'Organization partners', text: 'For institutions and large providers. Our team onboards you as a partner.', icon: 'account_balance' },
];

// n: Pawan's numbering. offered: shown on the Register page.
export const MEMBER_TYPES = [
  { n: 1, code: 'engineer', group: 'engineers', icon: 'person', label: 'Solo Engineer', text: 'An engineer who takes on work directly', offered: true },
  { n: 2, code: 'company', group: 'engineers', icon: 'groups', label: 'Engineering Services Agency', text: 'A team that delivers engineering services for clients', offered: true },
  { n: 3, code: 'repair', group: 'partners', icon: 'build', label: 'Repair Service Partner', text: 'You repair machines, drives, panels or electronics', offered: true },
  { n: 4, code: 'insurance_agent', group: 'partners', icon: 'shield', label: 'Insurance Agent', text: 'You arrange insurance for plants and businesses', offered: true },
  { n: 5, code: 'finance_agent', group: 'partners', icon: 'payments', label: 'Finance Provider', text: 'You arrange loans, leasing or credit', offered: true },
  { n: 6, code: 'vendor', group: 'partners', icon: 'precision_manufacturing', label: 'Industrial Hardware or Solution Provider', text: 'You make or supply industrial hardware or complete solutions', offered: true },
  { n: 7, code: 'system_house', group: 'si', icon: 'hub', label: 'System Integrator or System House', text: 'You integrate automation and deliver projects', offered: true },
  { n: 8, code: 'manufacturer', group: 'clients', icon: 'factory', label: 'Company or Client', text: 'A plant or business that needs technology', offered: true },
  { n: 9, code: 'org_finance', group: 'orgs', icon: 'account_balance', label: 'Finance Organization', text: 'A bank, NBFC or other lender', offered: true },
  { n: 10, code: 'org_insurance', group: 'orgs', icon: 'health_and_safety', label: 'Insurance Company', text: 'An insurer working with industry', offered: true },
  { n: 11, code: 'org_solution', group: 'orgs', icon: 'domain', label: 'Big Industrial Solution Provider', text: 'A large provider of industrial solutions', offered: true },
  { n: 12, code: 'oem', group: 'orgs', icon: 'settings_suggest', label: 'OEM Provider', text: 'An original equipment manufacturer', offered: true },
  // Older kinds, kept for existing accounts
  { code: 'freelancer', group: 'engineers', icon: 'person', label: 'Solo Engineer (freelancer)' },
  { code: 'dealer', group: 'partners', icon: 'local_shipping', label: 'Dealer or Distributor (hardware)' },
  { code: 'service_company', group: 'clients', icon: 'factory', label: 'Company or Client (service business)' },
  { code: 'trader', group: 'clients', icon: 'factory', label: 'Company or Client (trader)' },
  { code: 'startup', group: 'clients', icon: 'rocket_launch', label: 'Company or Client (startup)' },
  { code: 'other', group: 'clients', icon: 'factory', label: 'Company or Client (other)' },
];
export const OFFERED_TYPES = MEMBER_TYPES.filter((t) => t.offered);
export const memberType = (code) => MEMBER_TYPES.find((t) => t.code === code);
export const memberLabel = (code) => memberType(code)?.label || 'Not set';
export const groupOf = (code) => memberType(code)?.group || 'clients';

// How each kind joins, as set by the Superadmin. Used until the database says otherwise.
export const DEFAULT_ONBOARDING = {
  engineer: 'direct', freelancer: 'direct', company: 'direct',
  manufacturer: 'direct', trader: 'direct', service_company: 'direct', startup: 'direct', other: 'direct',
  repair: 'approval', insurance_agent: 'approval', finance_agent: 'approval', vendor: 'approval', dealer: 'approval',
  system_house: 'request', org_finance: 'request', org_insurance: 'request', org_solution: 'request', oem: 'request',
};
export const ONBOARDING = [
  ['direct', 'Register directly', 'The account opens at once.'],
  ['approval', 'Register, team approves', 'They can sign in and fill in the profile; they are shown to others and see offerings once the team approves.'],
  ['request', 'Register, sales team verifies', 'They register themselves; the sales team checks their work and organization, then approves them.'],
];
export const ONBOARDING_LABEL = Object.fromEntries(ONBOARDING.map(([v, l]) => [v, l]));

// Before the v0.11 database update there are no joining rules, and everyone registers directly as before
export async function onboardingRules() {
  const { data, error } = await supabase.from('member_type_settings').select('business_type, onboarding');
  if (error || !data) return null;
  return { ...DEFAULT_ONBOARDING, ...Object.fromEntries(data.map((r) => [r.business_type, r.onboarding])) };
}
export const submitContactRequest = (p) => rpc('submit_contact_request', { p });
export const adminMemberQueue = () => rpc('admin_member_queue');
export const adminSetMemberStatus = (userId, status, note = '') => rpc('admin_set_member_status', { p_user: userId, p_status: status, p_note: note });
export const adminSetContactRequest = (id, status, note = null) => rpc('admin_set_contact_request', { p_id: id, p_status: status, p_note: note });
export const adminSetMemberOnboarding = (type, mode) => rpc('admin_set_member_onboarding', { p_type: type, p_onboarding: mode });

// ───────────── Roles (v0.12, Rules R24): people type or pick their role; it maps to the kind of member behind it ─────────────
// cat decides the pages of the Register form and their questions. Everyone registers themselves (v0.13); how each
// kind joins (direct or checked by the team) is still the Superadmin's setting. Finance bodies are never asked for past work.
export const ROLE_CATS = {
  engineer: { label: 'Engineer', type: 'engineer', work: 'required', icon: 'engineering', hint: 'Solo engineers and technicians' },
  agency: { label: 'Engineering services agency', type: 'company', work: 'required', icon: 'groups', hint: 'Teams that deliver engineering work' },
  repair: { label: 'Repair or service partner', type: 'repair', work: 'required', icon: 'build', hint: 'Repair, AMC and breakdown service' },
  vendor: { label: 'Hardware or solution provider', type: 'vendor', work: 'required', icon: 'precision_manufacturing', hint: 'Suppliers, dealers and machine builders' },
  agent: { label: 'Insurance or finance agent', type: 'insurance_agent', work: 'none', icon: 'shield', hint: 'Agents, brokers, DSAs and advisors' },
  client: { label: 'Company or client', type: 'manufacturer', work: 'optional', icon: 'factory', hint: 'Plants and businesses that need technology' },
  integrator: { label: 'System integrator', type: 'system_house', work: 'required', icon: 'hub', hint: 'SIs and system houses' },
  finorg: { label: 'Bank, NBFC or insurance company', type: 'org_finance', work: 'none', icon: 'account_balance', hint: 'Lenders and insurers' },
  oem: { label: 'OEM or large solution provider', type: 'oem', work: 'optional', icon: 'settings_suggest', hint: 'Equipment makers and big solution companies' },
};
// Categories shown as options on Register, and offered for a role in a person's own words
export const SELF_CATS = ['engineer', 'agency', 'repair', 'vendor', 'agent', 'client', 'integrator', 'finorg', 'oem'];

const R = (cat, type, labels, kw = '') => labels.map((label) => ({ label, cat, type: type || ROLE_CATS[cat].type, kw }));
export const ROLES = [
  ...R('engineer', 'engineer', ['Automation Engineer', 'PLC Programmer', 'SCADA Engineer', 'HMI Developer', 'Instrumentation Engineer', 'Electrical Engineer',
    'Mechanical Engineer', 'Maintenance Engineer', 'Commissioning Engineer', 'Field Service Engineer', 'Robotics Engineer', 'Control Systems Engineer',
    'Process Engineer', 'Design Engineer (CAD)', 'Embedded Systems Engineer', 'Industrial IoT Engineer', 'Industrial Software Engineer', 'Data and AI Engineer',
    'Industrial Network Engineer', 'Safety Engineer', 'Quality Engineer', 'Project Engineer', 'Panel Design Engineer', 'Drives and Motion Engineer',
    'Energy Auditor', 'Civil or Structural Engineer', 'Electronics Engineer', 'Hydraulics and Pneumatics Engineer', 'Freelance Engineer', 'Consulting Engineer',
    'Technician', 'Electrician', 'Fitter', 'Welder'], 'engineering engg technical freelancer solo'),
  ...R('agency', 'company', ['Engineering Services Agency', 'Automation Services Company', 'Software Development Agency', 'Design and Drafting Agency',
    'Installation and Commissioning Agency', 'Technician Manpower Agency', 'IT Services Company', 'Testing and Calibration Lab', 'Turnkey Project Contractor',
    'Electrical Contractor'], 'agency company firm services team contractor'),
  ...R('repair', 'repair', ['Repair Service Partner', 'VFD and Drive Repair', 'PLC and Card Repair', 'Electronics Repair', 'Motor Rewinding', 'Hydraulic Repair',
    'CNC and Machine Tool Repair', 'HVAC Repair', 'Instrument Calibration and Repair', 'Pump and Compressor Repair', 'Panel Maintenance (AMC)', 'Breakdown Service'],
  'repair service maintenance fix amc servicing'),
  ...R('vendor', 'vendor', ['Industrial Hardware Supplier', 'Automation Products Supplier', 'Sensor and Instrumentation Supplier', 'Electrical Panel Manufacturer',
    'Machine Builder', 'Hardware and Software Solution Provider', 'Spare Parts Supplier', 'Cable and Wiring Supplier', 'Industrial Computer Supplier',
    'Robotics Supplier', 'Metal and Raw Material Supplier', 'Industrial Software Product Company'], 'vendor supplier manufacturer provider solution hardware product'),
  ...R('vendor', 'dealer', ['Authorised Dealer or Distributor', 'Channel Partner', 'Reseller'], 'dealer distributor reseller trading'),
  ...R('agent', 'insurance_agent', ['Insurance Agent', 'Insurance Broker', 'Insurance Advisor'], 'insurance policy cover agent'),
  ...R('agent', 'finance_agent', ['Loan Agent (DSA)', 'Finance Consultant', 'Leasing Agent', 'Chartered Accountant'], 'loan finance credit dsa agent ca'),
  ...R('client', 'manufacturer', ['Manufacturing Company', 'Plant Owner', 'Factory Manager', 'Production Head', 'Purchase Manager', 'Maintenance Head', 'Plant Head',
    'Operations Manager', 'Company Director'], 'company client factory plant buyer owner industry'),
  ...R('client', 'startup', ['Startup Founder'], 'startup founder'),
  ...R('client', 'trader', ['Trader'], 'trading'),
  ...R('client', 'service_company', ['Service Business'], 'services'),
  ...R('client', 'other', ['Business Owner'], 'business'),
  ...R('integrator', 'system_house', ['System Integrator', 'System House'], 'si integration integrator'),
  ...R('finorg', 'org_finance', ['Bank', 'NBFC', 'Financial Institution'], 'bank nbfc lender finance'),
  ...R('finorg', 'org_insurance', ['Insurance Company'], 'insurer insurance'),
  ...R('oem', 'org_solution', ['Big Industrial Solution Provider'], 'large enterprise solution'),
  ...R('oem', 'oem', ['OEM (Original Equipment Manufacturer)'], 'oem equipment original'),
];

// Search like a search engine: every word typed must match the start of a word, a part of the name, or a related word
const norm = (s) => String(s || '').toLowerCase().replace(/[^a-z0-9\s]/g, ' ').replace(/\s+/g, ' ').trim();
// Short or common spellings people type for a role
const ALIAS = { ing: 'eng', engg: 'eng', enginer: 'engineer', enginear: 'engineer', mech: 'mechanical', elec: 'electrical', insta: 'instrument', automtion: 'automation' };
// One letter wrong, missing or extra (for words of five letters or more)
const near = (a, b) => {
  if (Math.abs(a.length - b.length) > 1) return false;
  let i = 0; let j = 0; let edits = 0;
  while (i < a.length && j < b.length) {
    if (a[i] === b[j]) { i++; j++; continue; }
    if (++edits > 1) return false;
    if (a.length > b.length) i++; else if (b.length > a.length) j++; else { i++; j++; }
  }
  return edits + (a.length - i) + (b.length - j) <= 1;
};
export function searchRoles(q, { limit = 10 } = {}) {
  const words = norm(q).split(' ').filter(Boolean).map((w) => ALIAS[w] || w);
  if (!words.length) return [];
  const out = [];
  for (const r of ROLES) {
    const label = norm(r.label); const lw = label.split(' '); const kw = norm(`${r.kw} ${ROLE_CATS[r.cat].label}`);
    let score = 0; let all = true;
    for (const w of words) {
      const kws = kw.split(' ');
      if (lw.some((x) => x.startsWith(w))) score += 4;
      else if (kws.includes(w)) score += 3;
      else if (label.includes(w)) score += 2;
      else if (kws.some((x) => x.startsWith(w))) score += 1;
      else if (w.length >= 5 && lw.some((x) => near(w, x.slice(0, w.length)) || near(w, x.slice(0, w.length + 1)) || near(w, x))) score += 1;
      else { all = false; break; }
    }
    if (all) out.push({ ...r, score: score + (label === norm(q) ? 5 : 0) });
  }
  return out.sort((a, b) => b.score - a.score || a.label.length - b.label.length).slice(0, limit);
}
export const roleCategory = (type) => ROLES.find((r) => r.type === type)?.cat || 'client';
// The kind of member behind an occupation typed in a person's own words: the best match for all the words, else the best
// match for any one word, else a company or client (v0.13, R25.3)
export function inferRole(text) {
  const label = String(text || '').trim().slice(0, 120);
  if (label.length < 2) return null;
  const exact = ROLES.find((r) => r.label.toLowerCase() === label.toLowerCase());
  if (exact) return { label: exact.label, cat: exact.cat, type: exact.type };
  let best = searchRoles(label, { limit: 1 })[0];
  if (!best) for (const w of label.split(/\s+/).filter((x) => x.length >= 3)) { const r = searchRoles(w, { limit: 1 })[0]; if (r) { best = r; break; } }
  const cat = best?.cat || 'client';
  return { label, cat, type: best?.type || ROLE_CATS[cat].type, own: true };
}

// Which company an email belongs to, when it is on the known-company list (before the v0.12 update: never)
export async function knownCompany(email) {
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(String(email || '').trim())) return null;
  try { return (await rpc('known_company', { p_email: String(email).trim() })) || null; } catch { return null; }
}
export const adminSearchExperience = (q) => rpc('admin_search_experience', { p_q: q });
export const adminSaveKnownDomain = (domain, brand) => rpc('admin_save_known_domain', { p_domain: domain, p_brand: brand });
export const adminDeleteKnownDomain = (domain) => rpc('admin_delete_known_domain', { p_domain: domain });

// The team onboards a member themselves (server function; needs the service role key on the server)
export async function onboardMember(body) {
  const { data } = await supabase.auth.getSession();
  const res = await fetch('/api/admin/onboard-member', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${data.session?.access_token || ''}` },
    body: JSON.stringify(body),
  });
  let json = null;
  try { json = await res.json(); } catch { /* not JSON */ }
  if (!res.ok) throw new Error(json?.error || `Onboarding failed (${res.status}).`);
  return json;
}
