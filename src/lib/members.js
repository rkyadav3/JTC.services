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
  repair: 'approval', insurance_agent: 'approval', finance_agent: 'approval', vendor: 'approval', dealer: 'approval',
  system_house: 'request', manufacturer: 'request', trader: 'request', service_company: 'request', startup: 'request', other: 'request',
  org_finance: 'approval', org_insurance: 'approval', org_solution: 'approval', oem: 'approval',
};
export const ONBOARDING = [
  ['direct', 'Register directly', 'The account opens at once.'],
  ['approval', 'Register, team approves', 'They can sign in and fill in the profile; they are shown to others and see offerings once the team approves.'],
  ['request', 'Request only', 'They send a request; the sales team checks their work and onboards them, then they create the account.'],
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
