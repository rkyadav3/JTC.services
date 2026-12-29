// Every call to Supabase goes through here, so pages get plain data or a readable error.
import { supabase } from './supabase.js';

export class ApiError extends Error {
  constructor(message, code) {
    super(message);
    this.code = code;
    this.fields = {};
  }
}

const FRIENDLY = [
  [/Invalid login credentials/i, 'Email or password is incorrect.'],
  [/Email not confirmed/i, 'Please confirm your email first. Check your inbox for the link from Supabase.'],
  [/User already registered/i, 'An account with this email already exists. Try logging in.'],
  [/Password should be at least/i, 'Password must be at least 8 characters.'],
  [/rate limit|too many/i, 'Too many attempts. Please wait a few minutes and try again.'],
  [/Failed to fetch|NetworkError|Load failed/i, 'Cannot reach Supabase. Check your internet connection and the Supabase URL in .env.local.'],
  [/JWT expired|invalid JWT/i, 'Your session has ended. Log in again.'],
  [/permission denied/i, 'Your account cannot do this.'],
];

export function friendly(err) {
  const msg = err?.message || String(err);
  for (const [re, text] of FRIENDLY) if (re.test(msg)) return text;
  return msg;
}

function check({ data, error }) {
  if (error) throw new ApiError(friendly(error), error.code);
  return data;
}

// Calls that only read data. Anything else may queue an email, so the app asks
// the server to send queued emails a few seconds later (api/email/flush.js).
const READ_ONLY = /^(my_|todo_list|business_|deal_detail|partner_catalog_list|tools_info|inv_list|inv_moves_list|crm_list|crm_activities_for|hr_list|hr_attendance_month|b2b_settings|public_ecosystem|team_suggest_suppliers|admin_(problems|rfqs|rfq_detail|deals|engineer_requests|resale_orders|businesses)|get_|enquiry_detail|meeting_detail|list_meetings|public_|known_company|market_listings|offering_quote|cart_set|admin_service_connections|chat_history|chat_unread|customer_overview|provider_overview|partner_(overview|stats)|seller_requests|provider_|assigned_tickets|team_find_people|order_payment_details|touch_last_seen|mark_chat_read|admin_(member_queue|search_experience|requests|find_work|summary|tracking|attention|projects|deliveries|services|tickets|email_log|market_requests|seller_requests|profile_activity))/;
let flushTimer = null;
export function kickEmail() {
  clearTimeout(flushTimer);
  flushTimer = setTimeout(async () => {
    try {
      const { data } = await supabase.auth.getSession();
      const token = data?.session?.access_token;
      if (!token) return;
      await fetch('/api/email/flush', { method: 'POST', headers: { Authorization: `Bearer ${token}` } });
    } catch { /* the daily job sends anything left */ }
  }, 3000);
}

export const rpc = async (fn, args) => {
  const out = check(await supabase.rpc(fn, args));
  if (!READ_ONLY.test(fn)) kickEmail();
  return out;
};

// ---- shapes ----
export function toUser(p, authUser) {
  if (!p) return null;
  return {
    id: p.id,
    name: p.full_name,
    email: p.email,
    role: p.role,
    company: p.company,
    jobTitle: p.job_title,
    phone: p.phone,
    pillarInterest: p.pillar_interest,
    defaultLanding: p.default_landing,
    bank: p.bank ? { id: p.bank.id, name: p.bank.name, shortName: p.bank.short_name } : p.bank_id ? { id: p.bank_id } : null,
    preferences: p.preferences || {},
    active: p.active,
    lastSeenAt: p.last_seen_at,
    createdAt: p.created_at,
    lastLoginAt: authUser?.last_sign_in_at || null,
  };
}
const toOffer = (o) => ({
  id: o.id, title: o.title, rate: o.rate, cap: o.cap, description: o.description, active: o.active, createdAt: o.created_at,
  category: o.category || 'business_loan', audiences: o.audiences || ['client', 'freelancer', 'system_house', 'company', 'vendor', 'dealer'],
  bank: o.bank ? { id: o.bank.id, name: o.bank.name, shortName: o.bank.short_name, kind: o.bank.kind || 'bank' } : { id: o.bank_id },
});
const toBank = (b) => ({ id: b.id, name: b.name, shortName: b.short_name, active: b.active, kind: b.kind || 'bank' });
const toCatalog = (c) => ({ id: c.id, pillar: c.pillar, providerName: c.provider_name || '', key: c.key, group: c.item_group, tag: c.tag, icon: c.icon, title: c.title, body: c.body, details: c.details || {}, audiences: c.audiences || null, buyMode: c.buy_mode || 'enquiry', serviceReports: !!c.service_reports });

// ---- public ----
export async function getProfile(userId) {
  return check(await supabase.from('profiles').select('*, bank:banks(id, name, short_name)').eq('id', userId).single());
}
export async function getContent() {
  const rows = check(await supabase.from('portal_content').select('pillars, updated_at').eq('key', 'pillars'));
  return rows[0]?.pillars || null;
}
export async function getCatalog(pillar) {
  const rows = check(await supabase.from('catalog_items').select('id, pillar, key, item_group, tag, icon, title, body, sort, active, audiences, details, buy_mode, service_reports').eq('pillar', pillar).eq('active', true).order('sort'));
  return rows.map(toCatalog);
}
export async function getBanks() {
  return check(await supabase.from('banks').select('*').eq('active', true).order('name')).map(toBank);
}
export async function getPublicOffers() {
  const rows = check(await supabase.from('loan_offers').select('*, bank:banks(id, name, short_name, kind, active)').eq('active', true).order('created_at'));
  return rows.filter((o) => o.bank?.active !== false).map(toOffer);
}

// Members get offerings without who supplies them (R26.9); the team reads them with adminCatalog
// ---- customer ----
export const submitEnquiry = (b) => rpc('submit_enquiry', {
  p_pillar: b.pillar, p_item: b.item, p_company: b.company || '', p_contact_email: b.contactEmail || '', p_notes: b.notes || '', p_amount_text: b.amountText || '',
});
export const myOfferings = () => rpc('my_offerings');
export const myOffering = (id) => rpc('my_offering', { p_id: id });
export const endMyOffering = (id) => rpc('end_my_offering', { p_id: id });
export const offeringQuote = (p) => rpc('offering_quote', { p });
export const myServiceConnection = (id) => rpc('my_service_connection', { p_member_offering_id: id });
export const adminServiceConnections = () => rpc('admin_service_connections');
export const submitOfferingOrder = (p) => rpc('submit_offering_order', { p });
// The cart (v0.16, R30)
export const myCart = () => rpc('my_cart');
export const cartSet = (p) => rpc('cart_set', { p });
export const cartCheckout = (p) => rpc('cart_checkout', { p });
export const myCartOrder = (ref) => rpc('my_cart_order', { p_ref: ref });
export const adminSetOfferingMode = (id, mode) => rpc('admin_set_offering_mode', { p_id: id, p_mode: mode });
export const submitLoan = (b) => rpc('submit_loan_request', { p_offer_id: b.offerId, p_amount_text: b.amountText, p_company: b.company, p_purpose: b.purpose || '' });
export const myRequests = () => rpc('my_requests');
export const withdrawRequest = (type, id) => rpc('withdraw_request', { p_type: type, p_id: id });

// ---- account ----
export const updateMyProfile = (fields) => rpc('update_my_profile', { p: fields });
export const touchLastSeen = () => supabase.rpc('touch_last_seen').then(() => {}, () => {});
export const deactivateMe = () => rpc('deactivate_me');

// ---- partner ----
export const partnerOverview = () => rpc('partner_overview');
export const partnerSaveOffer = (o) => rpc('partner_save_offer', { p_id: o.id || null, p_title: o.title, p_rate: o.rate, p_cap: o.cap || '', p_description: o.description || '', p_active: o.active ?? true, p_category: o.category || null });
export const partnerSetOfferActive = (id, active) => rpc('partner_set_offer_active', { p_id: id, p_active: active });
export const partnerDecide = (id, decision, note) => rpc('partner_decide', { p_id: id, p_decision: decision, p_note: note || '' });

// ---- superadmin ----
export const adminSummary = () => rpc('admin_summary');
export const adminRequests = (pillar = 'all') => rpc('admin_requests', { p_pillar: pillar });
export const adminUpdateEnquiry = (id, b) => rpc('admin_update_enquiry', { p_id: id, p_status: b.status ?? null, p_assigned_to: b.assignedTo ?? null, p_admin_note: b.adminNote ?? null, p_note: b.note || '' });
export const adminRouteLoan = (id, note) => rpc('admin_route_loan', { p_id: id, p_note: note || '', p_bank_id: null });
export const adminSetUser = (id, b) => rpc('admin_set_user', { p_id: id, p_role: b.role ?? null, p_active: b.active ?? null, p_bank_id: b.bankId ?? null });
export const adminSaveOffer = (o) => rpc('admin_save_offer', { p_id: o.id || null, p_bank_id: o.bankId, p_title: o.title, p_rate: o.rate, p_cap: o.cap || '', p_description: o.description || '', p_active: o.active ?? true, p_category: o.category || null, p_audiences: o.audiences || null });
export const adminSetOfferActive = (id, active) => rpc('admin_set_offer_active', { p_id: id, p_active: active });
export const adminSaveContent = (pillars) => rpc('admin_save_content', { p_pillars: pillars });
export const adminResetContent = () => rpc('admin_reset_content');
export async function adminOffers() {
  return check(await supabase.from('loan_offers').select('*, bank:banks(id, name, short_name, kind)').order('created_at')).map(toOffer);
}
export async function adminBanks() {
  return check(await supabase.from('banks').select('*').order('name')).map(toBank);
}
export async function adminUsers({ q = '', role = 'all' } = {}) {
  let query = supabase.from('profiles').select('*, bank:banks(id, name, short_name)').order('created_at', { ascending: false }).limit(500);
  if (role !== 'all') query = query.eq('role', role);
  const term = q.trim().replace(/[%,()*]/g, ' ').trim();
  if (term) query = query.or(`full_name.ilike.%${term}%,email.ilike.%${term}%,company.ilike.%${term}%`);
  return check(await query).map((p) => toUser(p));
}
export async function adminCreateUser(body) {
  const { data } = await supabase.auth.getSession();
  const res = await fetch('/api/admin/create-user', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${data.session?.access_token || ''}` },
    body: JSON.stringify(body),
  });
  let json = null;
  try { json = await res.json(); } catch { /* not JSON */ }
  if (!res.ok) throw new ApiError(json?.error || `Adding the user failed (${res.status}).`);
  return json;
}
