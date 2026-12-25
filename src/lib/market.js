// Marketplace data: listings, selling access, orders, enquiries, chat and payment details.
import { supabase } from './supabase.js';
import { ApiError, friendly, rpc } from './db.js';

function check({ data, error }) {
  if (error) throw new ApiError(friendly(error), error.code);
  return data;
}

export const SELLER = {
  vendor: {
    label: 'Vendor', console: 'Vendor Console', path: '/vendor', itemTypes: [['software', 'Software'], ['hardware', 'Hardware']],
    categories: ['SCADA & MES', 'AI & Analytics', 'PLC & Controllers', 'Edge & IIoT Gateways', 'Sensors & Instrumentation'],
    focus: ['Selling Software & Hardware', 'Selling Software Only', 'Selling Hardware Only'],
  },
  pines: {
    label: 'Pines Provider', console: 'Pines Console', path: '/pines', itemTypes: [['service', 'Service']],
    categories: ['Automation & Retrofit', 'Commissioning & Installation', 'AMC & Maintenance', 'Engineering & Digital', 'Training & Support'],
    focus: ['Automation & Retrofit services', 'AMC & Maintenance services', 'Engineering & Digital services'],
  },
  reseller: {
    label: 'Reseller / SI / Engineer', console: 'Reseller Listings', path: '/marketplace#my-listings', itemTypes: [['service', 'Service / Project'], ['product', 'Product Listing']],
    categories: ['Panels & Wiring', 'Turnkey Projects', 'Field Engineering', 'Resale Products'],
    focus: ['System House / SI', 'Field Engineer'],
  },
};

export const TYPE_LABEL = { software: 'Software', hardware: 'Hardware', service: 'Service', product: 'Product' };
export const KIND_LABEL = { vendor: 'Vendor', pines: 'Pines', reseller: 'Reseller' };

export const toListing = (l) => ({
  id: l.id, ownerId: l.owner_id ?? l.ownerId, kind: l.kind, itemType: l.item_type ?? l.itemType, category: l.category,
  pillar: l.pillar, title: l.title, summary: l.summary, price: l.price_text ?? l.price, provider: l.provider_name ?? l.provider,
  active: l.active, hiddenByAdmin: l.hidden_by_admin ?? l.hiddenByAdmin, createdAt: l.created_at ?? l.createdAt,
  live: l.live ?? (l.active && !(l.hidden_by_admin ?? l.hiddenByAdmin)), byPlatform: l.by_platform ?? l.byPlatform ?? false,
  audiences: l.audiences || null,
});

// Who can see a listing, in words ("Everyone", or "Vendors and companies")
export function audienceText(aud, short) {
  if (!aud || aud.length >= Object.keys(short).length) return 'Every kind of business';
  const order = Object.keys(short);
  const names = [...aud].sort((a, b) => order.indexOf(a) - order.indexOf(b)).map((a) => short[a] || a);
  return names.length > 1 ? `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}` : names[0];
}

// Live listings anyone can browse (the database only returns approved, active ones to visitors)
export async function getListings({ pillar } = {}) {
  return (await rpc('market_listings', { p_pillar: pillar || '' })).map(toListing);
}
export async function getMyListings(userId) {
  return check(await supabase.from('listings').select('*').eq('owner_id', userId).order('created_at', { ascending: false })).map(toListing);
}
export async function adminListings() {
  return check(await supabase.from('listings').select('*').order('created_at', { ascending: false })).map(toListing);
}

export const mySellerStatus = () => rpc('my_seller_status');
export const requestSellerAccess = (kind, b) => rpc('request_seller_access', {
  p_kind: kind, p_org: b.org, p_focus: b.focus || '', p_gst: b.gst || '', p_note: b.note || '', p_provider_kind: b.providerKind || 'organization',
});
// p_audiences needs the v0.8 schema; before it runs, the listing saves without it and stays visible to everyone
export async function saveListing(b) {
  const args = {
    p_id: b.id || null, p_kind: b.kind, p_item_type: b.itemType, p_category: b.category || '', p_pillar: b.pillar || '',
    p_title: b.title, p_summary: b.summary || '', p_price: b.price, p_active: b.active ?? true,
  };
  if (!b.audiences) return rpc('save_listing', args);
  try { return await rpc('save_listing', { ...args, p_audiences: b.audiences }); }
  catch (e) {
    if (e.code === 'PGRST202' || /save_listing|function/i.test(e.message)) return rpc('save_listing', args);
    throw e;
  }
}
export const setListingActive = (id, active) => rpc('set_listing_active', { p_id: id, p_active: active });
export const deleteListing = (id) => rpc('delete_listing', { p_id: id });

export const placeMarketRequest = (b) => rpc('place_market_request', {
  p_kind: b.kind, p_listing_id: b.listingId, p_buyer_role: b.buyerRole || 'manufacturer',
  p_company: b.company || '', p_contact_email: b.contactEmail || '', p_notes: b.notes || '', p_ship_to: b.shipTo || '',
});
export const myMarketRequests = () => rpc('my_market_requests');
export const sellerRequests = () => rpc('seller_requests');
export const sellerUpdateRequest = (id, status, note) => rpc('seller_update_request', { p_id: id, p_status: status, p_note: note || '' });
export const cancelMarketRequest = (id) => rpc('cancel_market_request', { p_id: id });
export const orderPaymentDetails = (id) => rpc('order_payment_details', { p_id: id });

export async function getMyPayout(userId) {
  const rows = check(await supabase.from('payout_details').select('*').eq('user_id', userId));
  const d = rows[0];
  return d ? { beneficiary: d.beneficiary, upiId: d.upi_id, accountNumber: d.account_number, ifsc: d.ifsc, gstin: d.gstin, updatedAt: d.updated_at } : null;
}
export const savePayout = (b) => rpc('save_payout_details', { p_beneficiary: b.beneficiary, p_upi: b.upiId, p_account: b.accountNumber, p_ifsc: b.ifsc, p_gstin: b.gstin });

export const adminSellerRequests = () => rpc('admin_seller_requests');
export const adminDecideSeller = (id, decision, note) => rpc('admin_decide_seller_access', { p_id: id, p_decision: decision, p_note: note || '' });
export const adminSetListingHidden = (id, hidden) => rpc('admin_set_listing_hidden', { p_id: id, p_hidden: hidden });
export const adminMarketRequests = () => rpc('admin_market_requests');

// Chat lives in platform.js (v0.4); these names stay for older imports
export { myChats, chatHistory, sendChat, openListingChat, openSupportChat, openOrderChat as openRequestChat } from './platform.js';
