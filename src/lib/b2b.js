// v0.6 B2B ecosystem: business profiles, problems, quotes, deals, engineers,
// the partner catalog and the free business tools (Rules.md sections 11 to 16).
import { rpc } from './db.js';
import { supabase } from './supabase.js';

// Business profiles and growth (R11)
export const myBusiness = () => rpc('my_business');
export const saveMyBusiness = (p) => rpc('save_my_business', { p });
export const saveMyWork = (p) => rpc('save_my_work', { p: { ...p, year: p.year === '' ? null : p.year } });
export const deleteMyWork = (id) => rpc('delete_my_work', { p_id: id });
export const saveGrowth = (p) => rpc('save_growth', { p });
export const deleteGrowth = (month) => rpc('delete_growth', { p_month: month });
export const businessView = (slug) => rpc('business_view', { p_slug: slug });
export const businessDirectory = (q = '', kind = 'all') => rpc('business_directory', { p_q: q, p_kind: kind });
export const claimReferral = (code) => rpc('claim_referral', { p_code: code });
export const adminBusinesses = (q = '') => rpc('admin_businesses', { p_q: q });
export const teamSetBusiness = (userId, p) => rpc('team_set_business', { p_user: userId, p });
export async function ecosystemStats() {
  const { data, error } = await supabase.rpc('public_ecosystem_stats');
  if (error) throw error;
  return data;
}

// Problems (R12)
export const submitProblem = (p) => rpc('submit_problem', { p });
export const myProblems = () => rpc('my_problems');
export const withdrawProblem = (id, reason) => rpc('withdraw_problem', { p_id: id, p_reason: reason || '' });
export const adminProblems = (status = 'open') => rpc('admin_problems', { p_status: status });
export const teamUpdateProblem = (id, p) => rpc('team_update_problem', { p_id: id, p });

// Sourcing (R13)
export const teamCreateRfq = (p) => rpc('team_create_rfq', { p });
export const teamSuggestSuppliers = (id) => rpc('team_suggest_suppliers', { p_rfq: id });
export const teamInviteSuppliers = (id, ids) => rpc('team_invite_suppliers', { p_rfq: id, p_ids: ids });
export const adminRfqs = (status = 'open') => rpc('admin_rfqs', { p_status: status });
export const adminRfqDetail = (id) => rpc('admin_rfq_detail', { p_id: id });
export const teamCloseRfq = (id, status) => rpc('team_close_rfq', { p_id: id, p_status: status });
export const myQuoteRequests = () => rpc('my_quote_requests');
export const submitQuote = (id, p) => rpc('submit_quote', { p_rfq: id, p });
export const declineQuoteRequest = (id, reason) => rpc('decline_quote_request', { p_rfq: id, p_reason: reason || '' });

// Deals (R14)
export const teamAwardQuote = (id, p = {}) => rpc('team_award_quote', { p_quote: id, p });
export const teamCreateDeal = (p) => rpc('team_create_deal', { p });
export const teamSaveDeal = (id, p) => rpc('team_save_deal', { p_id: id, p });
export const teamOfferDeal = (id) => rpc('team_offer_deal', { p_id: id });
export const decideDeal = (id, decision, reason) => rpc('decide_deal', { p_id: id, p_decision: decision, p_reason: reason || '' });
export const recordSignedCopy = (docId, url) => rpc('record_signed_copy', { p_doc: docId, p_url: url });
export const teamDealStatus = (id, status, note) => rpc('team_deal_status', { p_id: id, p_status: status, p_note: note || '' });
export const confirmDeal = (id, note) => rpc('confirm_deal', { p_id: id, p_note: note || '' });
export const teamSetChecks = (id, items) => rpc('team_set_checks', { p_deal: id, p_items: items });
export const teamCheckResult = (id, result, note) => rpc('team_check_result', { p_check: id, p_result: result, p_note: note || '' });
export const teamAddDealDocument = (id, p) => rpc('team_add_deal_document', { p_deal: id, p });
export const teamDealPayment = (id, what) => rpc('team_deal_payment', { p_id: id, p_what: what });
export const dealDetail = (id) => rpc('deal_detail', { p_id: id });
export const myDeals = () => rpc('my_deals');
export const adminDeals = (status = 'open') => rpc('admin_deals', { p_status: status });

// Engineers (R14.6)
export const requestEngineer = (p) => rpc('request_engineer', { p });
export const myEngineerRequests = () => rpc('my_engineer_requests');
export const cancelEngineerRequest = (id) => rpc('cancel_engineer_request', { p_id: id });
export const adminEngineerRequests = (status = 'open') => rpc('admin_engineer_requests', { p_status: status });
export const teamUpdateEngineerRequest = (id, p) => rpc('team_update_engineer_request', { p_id: id, p });

// Partner catalog and resale (R15)
export const partnerCatalog = () => rpc('partner_catalog_list');
export const teamSaveCatalogItem = (p) => rpc('team_save_catalog_item', { p });
export const placeResaleOrder = (id, qty, months) => rpc('place_resale_order', { p_item: id, p_qty: qty, p_months: months || null });
export const myResaleOrders = () => rpc('my_resale_orders');
export const cancelResaleOrder = (id) => rpc('cancel_resale_order', { p_id: id });
export const adminResaleOrders = (status = 'open') => rpc('admin_resale_orders', { p_status: status });
export const teamUpdateResaleOrder = (id, p) => rpc('team_update_resale_order', { p_id: id, p });

// Free business tools (R16): every row is private to the business
export const toolsInfo = () => rpc('tools_info');
export const invList = (q = '', archived = false) => rpc('inv_list', { p_q: q, p_archived: archived });
export const invSaveItem = (p) => rpc('inv_save_item', { p });
export const invMove = (id, kind, qty, note) => rpc('inv_move', { p_item: id, p_kind: kind, p_qty: qty, p_note: note || '' });
export const invMoves = (id = null) => rpc('inv_moves_list', { p_item: id });
export const crmList = (q = '') => rpc('crm_list', { p_q: q });
export const crmSaveContact = (p) => rpc('crm_save_contact', { p });
export const crmDeleteContact = (id) => rpc('crm_delete_contact', { p_id: id });
export const crmSaveDeal = (p) => rpc('crm_save_deal', { p });
export const crmDeleteDeal = (id) => rpc('crm_delete_deal', { p_id: id });
export const crmAddActivity = (p) => rpc('crm_add_activity', { p });
export const crmActivities = (id) => rpc('crm_activities_for', { p_contact: id });
export const crmTaskDone = (id, done) => rpc('crm_task_done', { p_id: id, p_done: done });
export const hrList = () => rpc('hr_list');
export const hrSaveEmployee = (p) => rpc('hr_save_employee', { p });
export const hrAttendanceMonth = (month) => rpc('hr_attendance_month', { p_month: month });
export const hrMarkAttendance = (day, marks) => rpc('hr_mark_attendance', { p_day: day, p_marks: marks });
export const hrSaveLeave = (p) => rpc('hr_save_leave', { p });
export const hrDecideLeave = (id, status) => rpc('hr_decide_leave', { p_id: id, p_status: status });

// Settings
export const b2bSettings = () => rpc('b2b_settings');
export const adminSaveB2bSettings = (p) => rpc('admin_save_b2b_settings', { p });

export const PROBLEM_CATEGORIES = [['hardware', 'Hardware'], ['software', 'Software'], ['operations', 'Operations'], ['people', 'People and HR'],
  ['finance', 'Money and finance'], ['marketing', 'Sales and marketing'], ['compliance', 'Compliance'], ['other', 'Something else']];
export const SOURCING_CATEGORIES = [['hardware', 'Hardware'], ['software', 'Software'], ['service', 'Service'], ['integration', 'System integration'], ['visibility', 'Visibility & SEO']];
export const BUSINESS_TYPES = [['manufacturer', 'Manufacturer'], ['vendor', 'Vendor'], ['dealer', 'Dealer or distributor'], ['system_house', 'System house'], ['company', 'Company'], ['engineer', 'Engineer'], ['freelancer', 'Freelancer'],
  ['service_company', 'Service company'], ['trader', 'Trader'], ['startup', 'Startup'], ['other', 'Other']];
export const ENGINEER_PURPOSES = [['inspection', 'Inspection'], ['installation', 'Installation'], ['repair', 'Repair'], ['maintenance', 'Maintenance'],
  ['consultation', 'Consultation'], ['quality_check', 'Quality check'], ['training', 'Training'], ['other', 'Something else']];
export const PRICE_UNIT = { one_time: 'one-time', per_month: 'a month', per_year: 'a year', per_unit: 'each', per_user_month: 'per user a month' };
export const DEAL_STEPS = [['offered', 'Offer'], ['papers_sent', 'MOU signed'], ['in_progress', 'Work'], ['quality_check', 'Quality check'], ['delivered', 'Handed over'], ['completed', 'Complete']];
