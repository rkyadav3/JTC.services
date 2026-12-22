// v0.4 platform data: dashboards, projects, deliveries, services, support,
// chat, email and Jaipur Technology's tracking. Every call is a database
// function that checks who is calling (see Rules.md).
import { rpc } from './db.js';

export const isTeam = (u) => u && (u.role === 'staff' || u.role === 'superadmin');
export const ROLE_LABEL = {
  customer: 'Customer', provider: 'Provider', partner: 'Bank / NBFC', staff: 'Jaipur Technology Team', superadmin: 'Superadmin',
};
export const TYPE_OF_ROLE = { provider: 'Type 1 · Partner', partner: 'Type 1 · Partner', customer: 'Type 2 · Customer', staff: 'Type 3 · Jaipur Technology', superadmin: 'Type 3 · Jaipur Technology' };

// Dashboards
export const customerOverview = () => rpc('customer_overview');
export const providerOverview = () => rpc('provider_overview');
export const partnerStats = () => rpc('partner_stats');
export const adminTracking = () => rpc('admin_tracking');
export const adminTrackingCustomers = () => rpc('admin_tracking_customers');
export const adminAttention = () => rpc('admin_attention');
export const adminProfileActivity = (id) => rpc('admin_profile_activity', { p_user: id });
export const teamFindPeople = (role = 'any', q = '') => rpc('team_find_people', { p_role: role, p_q: q });

// Settings and email
export const publicSettings = () => rpc('public_settings');
export const getSettings = () => rpc('get_settings');
export const saveSettings = (b) => rpc('admin_save_settings', { p: b });
export const myEmailPreferences = () => rpc('my_email_preferences');
export const saveEmailPreferences = (chat, updates) => rpc('save_email_preferences', { p_chat: chat, p_updates: updates });
export const adminEmailLog = (status = 'all', limit = 100) => rpc('admin_email_log', { p_status: status, p_limit: limit });
export const adminRetryEmail = (id) => rpc('admin_retry_email', { p_id: id });
export const adminSendTestEmail = (to) => rpc('admin_send_test_email', { p_to: to });

// Chat
export const myChats = () => rpc('my_chats');
export const chatHistory = (thread, after = null) => rpc('chat_history', { p_thread: thread, p_after: after });
export const sendChat = (thread, body) => rpc('send_chat', { p_thread: thread, p_body: body });
export const markChatRead = (thread) => rpc('mark_chat_read', { p_thread: thread });
export const chatUnreadTotal = () => rpc('chat_unread_total');
export const openListingChat = (listingId) => rpc('open_listing_chat', { p_listing_id: listingId });
export const openSupportChat = () => rpc('open_support_chat');
export const openOrderChat = (id) => rpc('open_order_chat', { p_order: id });
export const openProjectChat = (id) => rpc('open_project_chat', { p_project: id });
export const openLoanChat = (id) => rpc('open_loan_chat', { p_loan: id });
export const teamOpenDirectChat = (userId) => rpc('team_open_direct_chat', { p_user: userId });
export const teamAddToThread = (thread, userId) => rpc('team_add_to_thread', { p_thread: thread, p_user: userId });

// Orders (team side)
export const adminHandleMarketRequest = (id, action, note = '') => rpc('admin_handle_market_request', { p_id: id, p_action: action, p_note: note });
export const teamSetPayout = (kind, id, userId, status) => rpc('team_set_payout', { p_kind: kind, p_id: id, p_user: userId || null, p_status: status });

// Projects
export const myProjects = () => rpc('my_projects');
export const providerProjects = () => rpc('provider_projects');
export const adminProjects = () => rpc('admin_projects');
export const teamSaveProject = (p) => rpc('team_save_project', { p });
export const teamSetProjectMembers = (id, members) => rpc('team_set_project_members', { p_project: id, p_members: members });
export const saveMilestone = (projectId, id, title, due) => rpc('save_milestone', { p_project: projectId, p_id: id || null, p_title: title, p_due: due || null });
export const deleteMilestone = (id) => rpc('delete_milestone', { p_id: id });
export const setMilestoneStatus = (id, status) => rpc('set_milestone_status', { p_id: id, p_status: status });
export const postProjectUpdate = (id, body, visibility = 'customer') => rpc('post_project_update', { p_project: id, p_body: body, p_visibility: visibility });
export const memberUpdateProject = (id, b) => rpc('member_update_project', {
  p_project: id, p_status: b.status || null, p_progress: b.progress ?? null, p_goal_current: b.goalCurrent ?? null, p_note: b.note || '',
});
export const customerProjectDecision = (id, decision, note = '') => rpc('customer_project_decision', { p_project: id, p_decision: decision, p_note: note });

// Deliveries
export const teamCreateDelivery = (p) => rpc('team_create_delivery', { p });
export const teamAssignShipper = (id, shipper) => rpc('team_assign_shipper', { p_id: id, p_shipper: shipper || null });
export const updateDelivery = (id, b) => rpc('update_delivery', {
  p_id: id, p_status: b.status, p_courier: b.courier || null, p_tracking: b.trackingNo || null, p_expected: b.expectedOn || null, p_note: b.note || '',
});
export const confirmDeliveryReceived = (id, note = '') => rpc('confirm_delivery_received', { p_id: id, p_note: note });
export const adminDeliveries = () => rpc('admin_deliveries');

// Services
export const teamSaveService = (p) => rpc('team_save_service', { p });
export const updateServiceHealth = (id, health, note = '') => rpc('update_service_health', { p_id: id, p_health: health, p_note: note });
export const adminServices = () => rpc('admin_services');
export async function runHealthCheck(token) {
  const r = await fetch('/api/health/check', { method: 'POST', headers: { Authorization: `Bearer ${token}` } });
  const out = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(out.error || 'The uptime check is available once the app runs on Vercel.');
  return out;
}

// Support
export const openTicket = (b) => rpc('open_ticket', { p_category: b.category, p_subject: b.subject, p_body: b.body, p_priority: b.priority || 'normal', p_related_ref: b.relatedRef || '' });
export const myTickets = () => rpc('my_tickets');
export const assignedTickets = () => rpc('assigned_tickets');
export const adminTickets = (filter = 'open') => rpc('admin_tickets', { p_filter: filter });
export const teamUpdateTicket = (id, b) => rpc('team_update_ticket', {
  p_id: id, p_status: b.status || null, p_priority: b.priority || null, p_assign: b.assign || null, p_unassign: !!b.unassign, p_note: b.note || '',
});
export const assigneeUpdateTicket = (id, status, note = '') => rpc('assignee_update_ticket', { p_id: id, p_status: status, p_note: note });
export const ticketOpenerAction = (id, action) => rpc('ticket_opener_action', { p_id: id, p_action: action });

// Providers
export const adminSetProviderProfile = (userId, b) => rpc('admin_set_provider_profile', {
  p_user: userId, p_kind: b.providerKind, p_org: b.orgName || '', p_capabilities: b.capabilities || [], p_scopes: b.supportScopes || [],
});
export const saveMyProviderAbout = (about) => rpc('save_my_provider_about', { p_about: about });

export const TICKET_CATEGORIES = [
  ['order', 'Order'], ['project', 'Project'], ['delivery', 'Delivery'], ['hardware', 'Hardware'], ['software', 'Software'],
  ['service', 'Service'], ['finance', 'Finance'], ['visibility', 'Visibility'], ['billing', 'Billing & payouts'], ['account', 'Account'], ['other', 'Other'],
];
export const PRIORITIES = [['low', 'Low · 72 h'], ['normal', 'Normal · 24 h'], ['high', 'High · 8 h'], ['urgent', 'Urgent · 2 h']];
export const HEALTH = {
  operational: { label: 'Operational', tone: 'success', icon: 'check_circle' },
  degraded: { label: 'Degraded', tone: 'warning', icon: 'warning' },
  down: { label: 'Down', tone: 'error', icon: 'error' },
  maintenance: { label: 'Maintenance', tone: 'info', icon: 'build' },
  unknown: { label: 'Not checked yet', tone: 'muted', icon: 'help' },
};
export const DELIVERY_STEPS = ['preparing', 'dispatched', 'in_transit', 'out_for_delivery', 'delivered'];
export const CAPABILITIES = [['software', 'Software'], ['hardware', 'Hardware'], ['service', 'Services'], ['integration', 'System integration'], ['visibility', 'Visibility & SEO']];
export const SUPPORT_SCOPES = [['hardware', 'Hardware'], ['software', 'Software'], ['service', 'Service'], ['delivery', 'Delivery'], ['visibility', 'Visibility']];

// v0.5 enquiry flow: gathering details → brief → proposal → accept (Rules R9)
export const enquiryDetail = (id) => rpc('enquiry_detail', { p_id: id });
export const openEnquiryChat = (id) => rpc('open_enquiry_chat', { p_id: id });
export const teamStartDiscovery = (id, questions) => rpc('team_start_discovery', { p_id: id, p_questions: questions });
export const saveEnquiryBrief = (id, b) => rpc('save_enquiry_brief', { p_id: id, p: b });
export const teamSendProposal = (id, p) => rpc('team_send_proposal', { p_id: id, p });
export const teamWithdrawProposal = (id) => rpc('team_withdraw_proposal', { p_proposal: id });
export const decideProposal = (id, decision, reason = '') => rpc('decide_proposal', { p_proposal: id, p_decision: decision, p_reason: reason });
export const FLOW_STEPS = [
  ['submitted', 'Enquiry'], ['gathering_details', 'Gathering details'], ['proposal_sent', 'Proposal'], ['accepted', 'Accepted'],
];
export function flowStep(status) {
  if (['accepted'].includes(status)) return 3;
  if (['proposal_sent', 'quote_sent'].includes(status)) return 2;
  if (['gathering_details', 'proposal_declined'].includes(status)) return 1;
  return 0;
}
export const DISCOVERY_QUESTIONS = `Thanks for your enquiry. Before we write a proposal, a few questions:
1. What result do you want, and how will you measure it?
2. Who will use it, and how many people?
3. Which systems must it work with (ERP, Tally, website, machines)?
4. What budget range and go-live date do you have in mind?
5. Do you have files we should see (price lists, drawings, current reports)? Add links in the brief.`;

// v0.5 meetings (Rules R10)
export const listMeetings = (scope = 'upcoming') => rpc('list_meetings', { p_scope: scope });
export const meetingDetail = (id) => rpc('meeting_detail', { p_id: id });
export const requestMeeting = (b) => rpc('request_meeting', { p: b });
export const teamScheduleMeeting = (b) => rpc('team_schedule_meeting', { p: b });
export const respondMeeting = (id, response) => rpc('respond_meeting', { p_id: id, p_response: response });
export const teamCancelMeeting = (id, reason) => rpc('team_cancel_meeting', { p_id: id, p_reason: reason });
export const teamEndMeeting = (id, notes) => rpc('team_end_meeting', { p_id: id, p_notes: notes });
export async function getMeetingPass(meetingId, token) {
  const r = await fetch('/api/meetings/join', {
    method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` }, body: JSON.stringify({ meetingId }),
  });
  let data = {};
  try { data = await r.json(); } catch { /* not json */ }
  if (!r.ok) { const e = new Error(data.error || 'Could not open the meeting room.'); e.notConfigured = !!data.notConfigured; throw e; }
  return data;
}
export const adminFindWork = (q) => rpc('admin_find_work', { p_q: q });
