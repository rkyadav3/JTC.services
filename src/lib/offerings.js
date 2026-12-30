// v0.7: who sees which section and offering (Rules.md section 17), the Superadmin's Offerings screen,
// bank and insurer categories, and the personal to-do notes.
import { rpc } from './db.js';
import { supabase } from './supabase.js';

export const AUDIENCES = [['client', 'Clients'], ['freelancer', 'Engineers & freelancers'], ['system_house', 'System houses & SIs'], ['company', 'Companies'], ['vendor', 'Vendors'], ['dealer', 'Dealers & distributors']];
export const AUDIENCE_SHORT = { client: 'Clients', freelancer: 'Engineers', system_house: 'SIs', company: 'Companies', vendor: 'Vendors', dealer: 'Dealers' };
export const ALL_AUDIENCES = AUDIENCES.map(([v]) => v);
export const PILLARS = [['grow', 'Grow'], ['run', 'Run'], ['visibility', 'Visibility'], ['finance', 'Finance']];

export const INSTITUTION_KINDS = [
  ['public_bank', 'Public sector bank'], ['private_bank', 'Private bank'], ['cooperative_bank', 'Co-operative bank'], ['small_finance_bank', 'Small finance bank'],
  ['development_bank', 'Development bank'], ['nbfc', 'NBFC'], ['insurer', 'Insurance company'], ['bank', 'Bank'],
];
export const INSTITUTION_LABEL = Object.fromEntries(INSTITUTION_KINDS);
// Filter chips on the Finance page
export const INSTITUTION_GROUPS = [['all', 'All'], ['banks', 'Banks'], ['nbfc', 'NBFCs'], ['insurer', 'Insurance']];
export const institutionGroup = (kind) => (kind === 'nbfc' ? 'nbfc' : kind === 'insurer' ? 'insurer' : 'banks');

export const OFFER_CATEGORIES = [
  ['business_loan', 'Business loan', 'loan'], ['term_loan', 'Term loan', 'loan'], ['working_capital', 'Working capital', 'loan'],
  ['machinery_loan', 'Machinery loan', 'loan'], ['msme_loan', 'MSME loan', 'loan'], ['project_finance', 'Project finance', 'loan'],
  ['trade_finance', 'Trade finance', 'loan'], ['invoice_finance', 'Invoice finance', 'loan'], ['property_loan', 'Loan against property', 'loan'],
  ['business_insurance', 'Business insurance', 'insurance'], ['machinery_insurance', 'Machinery & fire cover', 'insurance'],
  ['fire_insurance', 'Fire insurance', 'insurance'], ['marine_insurance', 'Marine & transit cover', 'insurance'], ['health_insurance', 'Staff health cover', 'insurance'],
  ['liability_insurance', 'Liability insurance', 'insurance'], ['credit_insurance', 'Trade credit insurance', 'insurance'], ['other', 'Other', 'loan'],
];
export const CATEGORY_LABEL = Object.fromEntries(OFFER_CATEGORIES.map(([v, l]) => [v, l]));

// Groups inside each section, matching the database's list
export const SECTION_GROUPS = {
  grow: [['sales', 'Sales & Digital'], ['ai', 'AI & Systems'], ['service', 'Service & Support']],
  run: [['ops', 'Ops & Assets'], ['finance', 'Finance & Vendors'], ['people', 'People & Work'], ['platform', 'Support & Platform']],
  visibility: [['discovery', 'Discovery & Leads'], ['intel', 'Tenders & Intel'], ['outreach', 'Search & Outreach']],
  finance: [['capital', 'Capital & Lending'], ['trade', 'Trade & Credit'], ['risk', 'Risk & Compliance']],
};

// null access means the database is older than v0.7, so nothing is hidden
export const canOpen = (user, pillar) => !user?.access || (user.access.pillars || []).includes(pillar);

export const myAccess = () => rpc('my_access');

// Superadmin: offerings and sections
export async function adminCatalog(pillar) {
  const { data, error } = await supabase.from('catalog_items').select('*').eq('pillar', pillar).order('sort');
  if (error) throw error;
  return data.map((c) => ({ id: c.id, key: c.key, group: c.item_group, tag: c.tag, icon: c.icon, title: c.title, body: c.body, sort: c.sort,
    active: c.active, audiences: c.audiences || ['client'], details: c.details || {}, providerName: c.provider_name || '', buyMode: c.buy_mode || 'enquiry', starter: !!c.starter, edited: !!c.updated_at }));
}
// What members can do with an offering (v0.14, Rules R26), set by the Superadmin
export const BUY_MODES = [['enquiry', 'Enquiry', 'The card shows Send an Enquiry'], ['buy', 'Buy', 'The card shows Buy; it is added to the member’s account at once, free for now'], ['rent', 'Rent', 'The card shows Rent; it is added to the member’s account at once, free for now'], ['buy_rent', 'Buy or Rent', 'The card shows Buy, and View details also offers Rent']];
export const BUY_MODE_LABEL = Object.fromEntries(BUY_MODES.map(([v, l]) => [v, l]));
export async function pillarAccess() {
  const { data, error } = await supabase.from('pillar_access').select('*').order('pillar');
  if (error) throw error;
  return Object.fromEntries(data.map((r) => [r.pillar, r.audiences]));
}
export const adminSaveCatalogItem = (p) => rpc('admin_save_catalog_item', { p });
export const adminDeleteCatalogItem = (id) => rpc('admin_delete_catalog_item', { p_id: id });
export const adminSetCatalogActive = (id, active) => rpc('admin_set_catalog_active', { p_id: id, p_active: active });
export const adminSavePillarAccess = (pillar, audiences) => rpc('admin_save_pillar_access', { p_pillar: pillar, p_audiences: audiences });
export const adminSaveBank = (p) => rpc('admin_save_bank', { p });

// To-do and sticky notes (private to each login)
export const todoList = () => rpc('todo_list');
export const todoSave = (p) => rpc('todo_save', { p });
export const todoDelete = (id) => rpc('todo_delete', { p_id: id });

// ───────────── Price list (v0.9, Rules R19): plans per offering and per kind of business ─────────────
export const BILLING = [['one_time', 'One time', ''], ['monthly', 'Monthly', 'a month'], ['quarterly', 'Quarterly', 'a quarter'],
  ['half_yearly', 'Half-yearly', 'every 6 months'], ['yearly', 'Yearly', 'a year']];
export const BILLING_PER = Object.fromEntries(BILLING.map(([v, , per]) => [v, per]));
export const GST_RATES = [0, 3, 5, 12, 18, 28, 40];
const inr = new Intl.NumberFormat('en-IN', { maximumFractionDigits: 2 });
export const rupees = (n) => `₹${inr.format(Number(n || 0))}`;

const toPlan = (r) => ({
  id: r.id, itemId: r.item_id, audience: r.audience, providerName: r.provider_name || '', planName: r.plan_name, price: Number(r.price_rupees), billing: r.billing,
  gstPct: Number(r.gst_pct), includesGst: r.price_includes_gst, setupFee: Number(r.setup_fee_rupees), minMonths: r.min_months,
  features: r.features ? r.features.split('\n').map((x) => x.trim()).filter(Boolean) : [], note: r.note, sort: r.sort, active: r.active,
  base: Number(r.base_rupees), gst: Number(r.gst_rupees), total: Number(r.total_rupees), updatedAt: r.updated_at, updatedBy: r.updated_by_name,
  // Price by users and data (v0.17, R33): empty when the plan doesn't use them
  perUser: r.per_user_rupees == null ? null : Number(r.per_user_rupees), includedUsers: r.included_users ?? null,
  perGb: r.per_gb_rupees == null ? null : Number(r.per_gb_rupees), includedGb: r.included_gb ?? null,
  item: r.item ? { id: r.item.id, pillar: r.item.pillar, key: r.item.key, title: r.item.title, icon: r.item.icon, group: r.item.item_group } : null,
});
// The price list needs the v0.9 database update. Before it runs these return null, and screens say prices come later.
const notReady = (e) => /offering_plans|42P01|PGRST20[05]|schema cache/i.test(`${e?.code} ${e?.message}`);
export async function offeringPlans(itemId) {
  const { data, error } = await supabase.from('offering_plans').select('*').eq('item_id', itemId).order('audience').order('sort');
  if (error) { if (notReady(error)) return null; throw new Error(error.message); }
  return data.map(toPlan);
}
export async function allPlans() {
  const { data, error } = await supabase.from('offering_plans').select('id, item_id, audience, plan_name, price_rupees, billing, gst_pct, price_includes_gst, setup_fee_rupees, min_months, features, note, sort, active, base_rupees, gst_rupees, total_rupees, updated_at, per_user_rupees, included_users, per_gb_rupees, included_gb, item:catalog_items(id, pillar, key, title, icon, item_group, sort)').order('sort');
  if (error) { if (notReady(error)) return null; throw new Error(error.message); }
  return data.map(toPlan);
}
export const adminSavePlan = (p) => rpc('admin_save_offering_plan', { p });
export const adminDeletePlan = (id) => rpc('admin_delete_offering_plan', { p_id: id });
export const adminSetPlanUsage = (p) => rpc('admin_set_plan_usage', { p });
export const adminSetOfferingStarter = (id, on) => rpc('admin_set_offering_starter', { p_id: id, p_on: on });
export const adminSetOfferingProvider = (id, name) => rpc('admin_set_offering_provider', { p_id: id, p_name: name || '' });
// Who provides an offering or a plan: empty means Jaipur Technology
export const providerLabel = (name) => (name && name.trim() ? name.trim() : 'Jaipur Technology');

// ───────────── Advanced (v0.9, Rules R21): invite-only offerings and bundles ─────────────
const advNotReady = (e) => /advanced_|42P01|PGRST20[05]|schema cache/i.test(`${e?.code} ${e?.message}`);
const toAdv = (o) => ({
  id: o.id, key: o.key, kind: o.kind, title: o.title, body: o.body, icon: o.icon, providerName: o.provider_name || '',
  price: o.price_rupees === null ? null : Number(o.price_rupees), billing: o.billing, gstPct: Number(o.gst_pct), includesGst: o.price_includes_gst,
  active: o.active, sort: o.sort, items: (o.items || []).map((b) => b.item_id),
});
// For the Superadmin (all) and for an invited member (only theirs); null before the database update
export async function advancedOfferings() {
  const [{ data, error }, links] = await Promise.all([
    supabase.from('advanced_offerings').select('*').order('sort'),
    supabase.from('advanced_bundle_items').select('*'),
  ]);
  if (error || links.error) { const e = error || links.error; if (advNotReady(e)) return null; throw new Error(e.message); }
  return data.map((o) => toAdv({ ...o, items: links.data.filter((b) => b.bundle_id === o.id) }));
}
export async function advancedInvites(offeringId) {
  let q = supabase.from('advanced_invites').select('*, profile:profiles(full_name, company, email)').order('created_at');
  if (offeringId) q = q.eq('offering_id', offeringId);
  const { data, error } = await q;
  if (error) { if (advNotReady(error)) return null; throw new Error(error.message); }
  return data.map((i) => ({ id: i.id, offeringId: i.offering_id, note: i.note, price: i.price_rupees === null ? null : Number(i.price_rupees), billing: i.billing,
    gstPct: i.gst_pct === null ? null : Number(i.gst_pct), includesGst: i.price_includes_gst, name: i.profile?.full_name, company: i.profile?.company, email: i.profile?.email, createdAt: i.created_at }));
}
export async function advancedRequests() {
  const { data, error } = await supabase.from('advanced_requests').select('*, profile:profiles(full_name, company, email)').order('created_at', { ascending: false });
  if (error) { if (advNotReady(error)) return null; throw new Error(error.message); }
  return data;
}
export const adminSaveAdvanced = (p) => rpc('admin_save_advanced', { p });
export const adminDeleteAdvanced = (id) => rpc('admin_delete_advanced', { p_id: id });
export const adminInviteAdvanced = (p) => rpc('admin_invite_advanced', { p });
export const adminRevokeAdvanced = (id) => rpc('admin_revoke_advanced', { p_invite_id: id });
export const advancedRequest = (id, note) => rpc('advanced_request', { p_offering_id: id, p_note: note || '' });
export const adminSetAdvancedRequest = (id, status) => rpc('admin_set_advanced_request', { p_id: id, p_status: status });
// The GST lines for an Advanced price, shown the same way as the price list
export function priceParts(price, gstPct, includesGst) {
  const g = Number(gstPct || 0);
  if (includesGst) { const base = Math.round((price * 100 / (100 + g)) * 100) / 100; return { base, gst: Math.round((price - base) * 100) / 100, total: price }; }
  const gst = Math.round(price * g) / 100; return { base: price, gst, total: Math.round((price + gst) * 100) / 100 };
}
