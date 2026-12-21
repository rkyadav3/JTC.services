import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import Drawer from '../components/Drawer.jsx';
import Timeline from '../components/Timeline.jsx';
import Segmented from '../components/Segmented.jsx';
import { myRequests, withdrawRequest } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';
import { useToast } from '../components/Toast.jsx';
import { requestTag, requestTitle, timeAgo, formatDateTime } from '../lib/format.js';

const TAG_TONE = {
  run: 'bg-light-secondary-container text-light-on-secondary-container',
  finance: 'bg-light-surface-container-high text-light-on-surface',
  grow: 'bg-light-error-container text-light-on-error-container',
  visibility: 'bg-light-tertiary-container text-light-on-tertiary-container',
};
const ICON = { run: 'precision_manufacturing', finance: 'account_balance', grow: 'trending_up', visibility: 'visibility' };

function subline(item) {
  if (item.type === 'loan') {
    if (item.status === 'submitted') return `Sent to Superadmin · for ${item.bank?.name || 'bank'}`;
    return `Routed via Superadmin to ${item.bank?.name || 'bank'}`;
  }
  const parts = [item.notes?.split('\n')[0]?.slice(0, 80)];
  parts.push(item.assignedTo ? `Assigned to ${item.assignedTo}` : 'Sent to Superadmin');
  return parts.filter(Boolean).join(' · ');
}

export default function MyRequests() {
  const { user } = useAuth();
  const toast = useToast();
  const [items, setItems] = useState(null);
  const [filter, setFilter] = useState('all');
  const [open, setOpen] = useState(null);
  const [error, setError] = useState('');

  const load = () => myRequests().then(setItems).catch((e) => setError(e.message));
  useEffect(() => { load(); }, []);

  const shown = (items || []).filter((i) =>
    filter === 'all' ? true : filter === 'run' ? i.pillar === 'run' : filter === 'finance' ? i.pillar === 'finance' : ['grow', 'visibility'].includes(i.pillar));

  async function withdraw(item) {
    if (!window.confirm(`Withdraw #${item.ref}? The Superadmin and bank will see it as withdrawn.`)) return;
    try {
      await withdrawRequest(item.type === 'loan' ? 'loan' : 'enquiry', item.id);
      toast(`#${item.ref} withdrawn.`);
      setOpen(null);
      load();
    } catch (e) { toast(e.message, 'error'); }
  }

  const canWithdraw = (i) => (i.type === 'loan' ? ['submitted', 'routed'] : ['submitted', 'in_review']).includes(i.status);

  return (
    <PageShell section="My Requests" action={
      <Link to="/" className="jt-btn-primary hidden sm:inline-flex"><Icon name="add" /><span>New Enquiry</span></Link>
    }>
      <section className="flex flex-col gap-gutter-xs animate-fade-up">
        <span className="font-mono text-label-sm text-light-primary">USER REQUEST TRACKER</span>
        <h1 className="font-headline text-headline-lg text-light-on-surface">My Requests &amp; Enquiries</h1>
        <p className="font-body text-body-md text-light-on-surface-variant max-w-2xl text-pretty">
          Track every Grow, Run, Visibility, and Finance form you submitted, along with your Digital &amp; Physical Run product enquiries.
        </p>
      </section>

      <section className="jt-section-card">
        <div className="flex flex-wrap items-center justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
          <h2 className="font-title text-title-lg text-light-on-surface">Active Submissions</h2>
          <Segmented value={filter} onChange={setFilter} options={[['all', 'All'], ['run', 'Run'], ['finance', 'Finance'], ['services', 'Grow & Visibility']]} />
        </div>
        {error && <p className="text-light-error font-body text-body-md">{error}</p>}
        {items === null && !error && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
        {items && shown.length === 0 && (
          <div className="flex flex-col items-center text-center gap-gutter-sm py-gutter-xl">
            <Icon name="inbox" className="text-[32px] text-light-outline" />
            <p className="font-title text-title-md text-light-on-surface">Nothing here yet</p>
            <p className="font-body text-body-sm text-light-on-surface-variant max-w-sm">Enquire about a Run product, request a Grow brief or Visibility audit, or ask a partner bank for a loan.</p>
            <div className="flex flex-wrap justify-center gap-gutter-sm pt-gutter-xs">
              <Link to="/run/offerings" className="jt-btn-secondary">Run Offerings</Link>
              <Link to="/finance#enquiry" className="jt-btn-secondary">Capital &amp; Loans</Link>
            </div>
          </div>
        )}
        <ul className="flex flex-col gap-gutter-md">
          {shown.map((item, i) => (
            <li key={item.id} style={{ animationDelay: `${Math.min(i, 6) * 60}ms` }}
              className="rounded-lg border border-light-outline-variant p-gutter-md md:p-gutter-lg flex flex-col sm:flex-row sm:items-center justify-between gap-gutter-md animate-fade-up hover:bg-light-surface-container-low transition-colors duration-state-change">
              <div className="flex items-start gap-gutter-md min-w-0">
                <div className="w-10 h-10 rounded-md bg-light-surface-container-low flex items-center justify-center shrink-0 text-light-on-surface-variant">
                  <Icon name={ICON[item.pillar]} className="text-[20px]" />
                </div>
                <div className="flex flex-col gap-gutter-xs min-w-0">
                  <div className="flex flex-wrap items-center gap-gutter-sm">
                    <span className={`px-gutter-sm py-0.5 rounded-full font-label text-label-sm ${TAG_TONE[item.pillar]}`}>{requestTag(item)}</span>
                    <span className="font-mono text-label-sm text-light-on-surface-variant tabular-nums">#{item.ref}</span>
                    <span className="font-mono text-label-sm text-light-on-surface-variant">{timeAgo(item.createdAt)}</span>
                  </div>
                  <h3 className="font-title text-title-md text-light-on-surface">{requestTitle(item)}</h3>
                  <p className="font-body text-body-sm text-light-on-surface-variant truncate">{subline(item)}</p>
                </div>
              </div>
              <div className="flex items-center gap-gutter-sm shrink-0">
                <StatusBadge status={item.status} />
                <button type="button" onClick={() => setOpen(item)} className="jt-btn-soft">Details</button>
              </div>
            </li>
          ))}
        </ul>
      </section>

      <Drawer open={!!open} onClose={() => setOpen(null)} title={open ? `#${open.ref}` : ''}
        footer={open && canWithdraw(open) ? (
          <button type="button" onClick={() => withdraw(open)} className="jt-btn-secondary w-full text-light-error border-light-error/40">Withdraw Request</button>
        ) : null}>
        {open && (
          <>
            <div className="flex items-center gap-gutter-sm flex-wrap">
              <span className={`px-gutter-sm py-0.5 rounded-full font-label text-label-sm ${TAG_TONE[open.pillar]}`}>{requestTag(open)}</span>
              <StatusBadge status={open.status} />
            </div>
            <p className="font-title text-title-lg text-light-on-surface">{requestTitle(open)}</p>
            <dl className="grid grid-cols-[auto,1fr] gap-x-gutter-md gap-y-gutter-xs font-body text-body-sm">
              <dt className="text-light-on-surface-variant">Company</dt><dd className="text-light-on-surface">{open.company || user.company}</dd>
              {open.type === 'loan' && <><dt className="text-light-on-surface-variant">Bank</dt><dd>{open.bank?.name}</dd></>}
              {open.amountText && <><dt className="text-light-on-surface-variant">Amount</dt><dd className="font-mono tabular-nums">{open.amountText}</dd></>}
              <dt className="text-light-on-surface-variant">Submitted</dt><dd>{formatDateTime(open.createdAt)}</dd>
            </dl>
            {(open.notes || open.purpose) && <p className="font-body text-body-md text-light-on-surface whitespace-pre-line">{open.notes || open.purpose}</p>}
            {open.bankNote && (
              <div className="rounded bg-light-secondary-container/50 p-gutter-md">
                <p className="font-label text-label-md text-light-on-secondary-container">Message from {open.bank?.shortName || 'the bank'}</p>
                <p className="font-body text-body-sm text-light-on-surface whitespace-pre-line">{open.bankNote}</p>
              </div>
            )}
            <h4 className="font-label text-label-lg text-light-on-surface pt-gutter-sm">Timeline</h4>
            <Timeline history={open.history} />
          </>
        )}
      </Drawer>
    </PageShell>
  );
}
