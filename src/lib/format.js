export const STATUS = {
  submitted: { label: 'Submitted', tone: 'neutral' },
  in_review: { label: 'In Review', tone: 'info' },
  quote_sent: { label: 'Quote Sent', tone: 'teal' },
  dispatch_approved: { label: 'Dispatch Approved', tone: 'success' },
  closed: { label: 'Closed', tone: 'neutral' },
  withdrawn: { label: 'Withdrawn', tone: 'muted' },
  routed: { label: 'Routed to Bank', tone: 'info' },
  term_sheet_issued: { label: 'Term Sheet Issued', tone: 'teal' },
  approved: { label: 'Approved', tone: 'success' },
  declined: { label: 'Declined', tone: 'error' },
  placed: { label: 'With Jaipur Technology', tone: 'neutral' },
  forwarded: { label: 'Sent to Provider', tone: 'info' },
  accepted: { label: 'Accepted', tone: 'teal' },
  fulfilled: { label: 'Fulfilled', tone: 'success' },
  cancelled: { label: 'Cancelled', tone: 'muted' },
  pending: { label: 'Pending Approval', tone: 'warning' },
  paid: { label: 'Paid', tone: 'success' },
  rejected: { label: 'Rejected', tone: 'error' },
  revoked: { label: 'Revoked', tone: 'error' },
  planning: { label: 'Planning', tone: 'neutral' },
  in_progress: { label: 'In Progress', tone: 'info' },
  on_hold: { label: 'On Hold', tone: 'warning' },
  review: { label: 'Ready for Review', tone: 'teal' },
  completed: { label: 'Completed', tone: 'success' },
  preparing: { label: 'Preparing', tone: 'neutral' },
  dispatched: { label: 'Dispatched', tone: 'info' },
  in_transit: { label: 'In Transit', tone: 'info' },
  out_for_delivery: { label: 'Out for Delivery', tone: 'teal' },
  delivered: { label: 'Delivered', tone: 'success' },
  failed: { label: 'Failed', tone: 'error' },
  returned: { label: 'Returned', tone: 'muted' },
  open: { label: 'Open', tone: 'warning' },
  waiting_on_user: { label: 'Waiting on You', tone: 'teal' },
  resolved: { label: 'Resolved', tone: 'success' },
  active: { label: 'Active', tone: 'success' },
  paused: { label: 'Paused', tone: 'muted' },
  ended: { label: 'Ended', tone: 'muted' },
  operational: { label: 'Operational', tone: 'success' },
  degraded: { label: 'Degraded', tone: 'warning' },
  down: { label: 'Down', tone: 'error' },
  maintenance: { label: 'Maintenance', tone: 'info' },
  unknown: { label: 'Not checked yet', tone: 'muted' },
  not_due: { label: 'Payout Not Due', tone: 'muted' },
  queued: { label: 'Queued', tone: 'neutral' },
  sending: { label: 'Sending', tone: 'info' },
  sent: { label: 'Sent', tone: 'success' },
  skipped: { label: 'Skipped', tone: 'muted' },
  gathering_details: { label: 'Gathering Details', tone: 'info' },
  proposal_sent: { label: 'Proposal Sent', tone: 'teal' },
  proposal_declined: { label: 'Proposal Declined', tone: 'warning' },
  superseded: { label: 'Replaced', tone: 'muted' },
  requested: { label: 'Requested', tone: 'warning' },
  scheduled: { label: 'Scheduled', tone: 'info' },
  live: { label: 'Live Now', tone: 'success' },
  expired: { label: 'Expired', tone: 'muted' },
  // v0.6 B2B
  reviewing: { label: 'Being Reviewed', tone: 'info' },
  sourcing: { label: 'Getting Quotes', tone: 'info' },
  solution_offered: { label: 'Solution Ready', tone: 'teal' },
  solved: { label: 'Solved', tone: 'success' },
  draft: { label: 'Draft', tone: 'neutral' },
  offered: { label: 'Offered', tone: 'teal' },
  papers_sent: { label: 'Papers to Sign', tone: 'warning' },
  quality_check: { label: 'Quality Check', tone: 'info' },
  awarded: { label: 'Awarded', tone: 'success' },
  invited: { label: 'Quote Requested', tone: 'warning' },
  quoted: { label: 'Quoted', tone: 'info' },
  not_selected: { label: 'Not Selected', tone: 'muted' },
  visited: { label: 'Visited', tone: 'success' },
  confirmed: { label: 'Confirmed', tone: 'info' },
  pass: { label: 'Passed', tone: 'success' },
  fail: { label: 'Needs Fixing', tone: 'error' },
  lead: { label: 'Lead', tone: 'neutral' },
  prospect: { label: 'Prospect', tone: 'info' },
  client: { label: 'Client', tone: 'success' },
  inactive: { label: 'Inactive', tone: 'muted' },
  new: { label: 'New', tone: 'neutral' },
  proposal: { label: 'Proposal', tone: 'info' },
  negotiation: { label: 'Negotiation', tone: 'warning' },
  won: { label: 'Won', tone: 'success' },
  lost: { label: 'Lost', tone: 'muted' },
  left: { label: 'Left', tone: 'muted' },
};

// ₹ in Indian grouping: 12,34,567
export function rupees(n) {
  if (n === null || n === undefined || n === '') return '—';
  return '₹' + Math.round(Number(n)).toLocaleString('en-IN');
}

// ₹ in words people use: 2.4 Lakh, 1.2 Cr
export function rupeesShort(n) {
  if (n === null || n === undefined || n === '') return '—';
  const v = Number(n);
  if (v >= 1e7) return `₹${Number((v / 1e7).toFixed(2))} Cr`;
  if (v >= 1e5) return `₹${Number((v / 1e5).toFixed(2))} Lakh`;
  return rupees(v);
}

export function formatDate(date) {
  if (!date) return '—';
  return new Date(date).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' });
}

export const PILLAR_LABEL = { grow: 'Grow', run: 'Run', visibility: 'Visibility', finance: 'Finance' };

export function timeAgo(date) {
  if (!date) return '—';
  const s = Math.max(0, (Date.now() - new Date(date).getTime()) / 1000);
  if (s < 60) return 'just now';
  if (s < 3600) return `${Math.floor(s / 60)} min ago`;
  if (s < 86400) return `${Math.floor(s / 3600)} h ago`;
  if (s < 86400 * 30) return `${Math.floor(s / 86400)} d ago`;
  return new Date(date).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' });
}

export function formatDateTime(date) {
  if (!date) return '—';
  return new Date(date).toLocaleString('en-IN', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
}

export function requestTitle(item) {
  if (item.type === 'market') return item.title;
  if (item.type === 'loan') return `${item.offerTitle} (${item.amountText})`;
  return item.amountText ? `${item.item} (${item.amountText})` : item.item;
}

export function requestTag(item) {
  if (item.type === 'market') return item.kind === 'order' ? 'Partner Solutions · Order' : 'Partner Solutions · Enquiry';
  if (item.type === 'loan') return 'Finance · Bank Loan';
  return `${PILLAR_LABEL[item.pillar]} · Offering`;
}
