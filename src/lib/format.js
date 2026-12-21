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
  placed: { label: 'Placed', tone: 'neutral' },
  accepted: { label: 'Accepted', tone: 'teal' },
  fulfilled: { label: 'Fulfilled', tone: 'success' },
  cancelled: { label: 'Cancelled', tone: 'muted' },
  pending: { label: 'Pending Approval', tone: 'warning' },
  rejected: { label: 'Rejected', tone: 'error' },
  revoked: { label: 'Revoked', tone: 'error' },
};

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
  if (item.type === 'market') return item.kind === 'order' ? 'Marketplace · Order' : 'Marketplace · Enquiry';
  if (item.type === 'loan') return 'Finance · Bank Loan';
  return `${PILLAR_LABEL[item.pillar]} · Offering`;
}
