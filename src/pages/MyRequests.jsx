import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import Drawer from '../components/Drawer.jsx';
import Timeline from '../components/Timeline.jsx';
import Segmented from '../components/Segmented.jsx';
import { myRequests, withdrawRequest } from '../lib/db.js';
import { cancelMarketRequest, myMarketRequests, orderPaymentDetails } from '../lib/market.js';
import { ChatDrawer } from '../components/Chat.jsx';
import { openLoanChat, openOrderChat } from '../lib/platform.js';
import { useAuth } from '../lib/auth.jsx';
import { useToast } from '../components/Toast.jsx';
import { EnquiryFlowPanel } from '../components/EnquiryFlow.jsx';
import { requestTag, requestTitle, timeAgo, formatDateTime } from '../lib/format.js';
import { ShowMore } from '../components/ShowMore.jsx';

const TAG_TONE = {
  run: 'bg-light-secondary-container text-light-on-secondary-container',
  finance: 'bg-light-surface-container-high text-light-on-surface',
  grow: 'bg-light-error-container text-light-on-error-container',
  visibility: 'bg-light-tertiary-container text-light-on-tertiary-container',
  market: 'bg-light-surface-container-high text-light-tertiary',
};
const ICON = { run: 'precision_manufacturing', finance: 'account_balance', grow: 'trending_up', visibility: 'visibility', market: 'storefront' };

function subline(item) {
  if (item.type === 'market') {
    const who = item.kind === 'order' ? 'Purchase order' : 'Enquiry';
    return [who, item.price, item.sellerNote].filter(Boolean).join(' · ');
  }
  if (item.type === 'loan') {
    if (item.status === 'submitted') return `With Jaipur Technology · for ${item.bank?.name || 'bank'}`;
    return `Sent by Jaipur Technology to ${item.bank?.name || 'bank'}`;
  }
  if (item.status === 'gathering_details') return 'Jaipur Technology has questions for you · open to reply and fill in the brief';
  if (item.status === 'proposal_sent') return `Proposal ready${item.proposal?.priceText ? ` · ${item.proposal.priceText}` : ''} · open to accept or decline`;
  if (item.status === 'accepted' && item.projectRef) return `Proposal accepted · project ${item.projectRef} started`;
  const parts = [item.notes?.split('\n')[0]?.slice(0, 80)];
  parts.push(item.assignedTo ? `Assigned to ${item.assignedTo}` : 'With Jaipur Technology');
  return parts.filter(Boolean).join(' · ');
}

export default function MyRequests() {
  const { user } = useAuth();
  const toast = useToast();
  const [items, setItems] = useState(null);
  const [filter, setFilter] = useState('all');
  const [open, setOpen] = useState(null);
  const [error, setError] = useState('');

  const [pay, setPay] = useState(null);
  const [chat, setChat] = useState(null);
  const load = () => Promise.all([myRequests(), myMarketRequests()])
    .then(([a, b]) => setItems([...a, ...b.map((m) => ({ ...m, pillar: 'market' }))].sort((x, y) => new Date(y.createdAt) - new Date(x.createdAt))))
    .catch((e) => setError(e.message));
  useEffect(() => { load(); }, []);
  useEffect(() => {
    setPay(null);
    if (open?.type === 'market' && open.kind === 'order' && ['accepted', 'fulfilled'].includes(open.status)) {
      orderPaymentDetails(open.id).then(setPay).catch(() => setPay(null));
    }
  }, [open]);

  const shown = (items || []).filter((i) =>
    filter === 'all' ? true : filter === 'services' ? ['grow', 'visibility'].includes(i.pillar) : i.pillar === filter);

  async function withdraw(item) {
    const who = item.type === 'market' ? 'Jaipur Technology' : 'Jaipur Technology and the bank';
    if (!window.confirm(`${item.type === 'market' ? 'Cancel' : 'Withdraw'} #${item.ref}? ${who} will see it as ${item.type === 'market' ? 'cancelled' : 'withdrawn'}.`)) return;
    try {
      if (item.type === 'market') await cancelMarketRequest(item.id);
      else await withdrawRequest(item.type === 'loan' ? 'loan' : 'enquiry', item.id);
      toast(`#${item.ref} ${item.type === 'market' ? 'cancelled' : 'withdrawn'}.`);
      setOpen(null);
      load();
    } catch (e) { toast(e.message, 'error'); }
  }

  const canWithdraw = (i) => (i.type === 'market' ? ['placed', 'forwarded', 'accepted'] : i.type === 'loan' ? ['submitted', 'routed'] : ['submitted', 'in_review', 'gathering_details', 'proposal_sent', 'proposal_declined']).includes(i.status);
  async function chatAbout(item) {
    try { setChat({ threadId: await (item.type === 'loan' ? openLoanChat(item.id) : openOrderChat(item.id)), inboxBack: false }); } catch (e) { toast(e.message, 'error'); }
  }

  return (
    <PageShell section="My Requests" action={
      <Link to="/dashboard" className="jt-btn-primary hidden sm:inline-flex"><Icon name="add" /><span>New Enquiry</span></Link>
    }>
      <section className="flex flex-col gap-gutter-xs animate-fade-up">
        <span className="font-mono text-label-sm text-light-primary">USER REQUEST TRACKER</span>
        <h1 className="font-headline text-headline-lg text-light-on-surface">My Requests &amp; Enquiries</h1>
        <p className="font-body text-body-md text-light-on-surface-variant max-w-2xl text-pretty">
          Track every Grow, Run, Visibility, and Finance form you submitted, plus your Partner Solutions orders and enquiries. Projects, deliveries and services are on <Link to="/dashboard" className="text-light-primary hover:underline">My Dashboard</Link>.
        </p>
      </section>

      <section className="jt-section-card">
        <div className="flex flex-wrap items-center justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
          <h2 className="font-title text-title-lg text-light-on-surface">Active Submissions</h2>
          <Segmented value={filter} onChange={setFilter} options={[['all', 'All'], ['run', 'Run Products'], ['finance', 'Finance'], ['services', 'Grow & Visibility'], ['market', 'Partner Solutions']]} />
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
        <ShowMore items={shown} label="requests">{(visible) => (
          <ul className="flex flex-col gap-gutter-md">
            {visible.map((item, i) => (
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
        )}</ShowMore>
      </section>

      <Drawer open={!!open} onClose={() => setOpen(null)} title={open ? `#${open.ref}` : ''} wide={open?.type === 'enquiry' && open?.flow}
        footer={open && canWithdraw(open) ? (
          <button type="button" onClick={() => withdraw(open)} className="jt-btn-secondary w-full text-light-error border-light-error/40">{open.type === 'market' ? 'Cancel Order' : 'Withdraw Request'}</button>
        ) : null}>
        {open && (
          <>
            <div className="flex items-center gap-gutter-sm flex-wrap">
              <span className={`px-gutter-sm py-0.5 rounded-full font-label text-label-sm ${TAG_TONE[open.pillar]}`}>{requestTag(open)}</span>
              <StatusBadge status={open.status} />
            </div>
            <p className="font-title text-title-lg text-light-on-surface">{requestTitle(open)}</p>
            {open.memberOfferingId && <Link to={`/my/${open.memberOfferingId}/order`} className="jt-btn-secondary self-start"><Icon name="receipt_long" />Order Summary</Link>}
            <dl className="grid grid-cols-[auto,1fr] gap-x-gutter-md gap-y-gutter-xs font-body text-body-sm">
              <dt className="text-light-on-surface-variant">Company</dt><dd className="text-light-on-surface">{open.company || user.company}</dd>
              {open.type === 'loan' && <><dt className="text-light-on-surface-variant">Bank</dt><dd>{open.bank?.name}</dd></>}
              {open.type === 'market' && <><dt className="text-light-on-surface-variant">Price</dt><dd className="font-mono tabular-nums">{open.price}</dd></>}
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
            {open.sellerNote && (
              <div className="rounded bg-light-secondary-container/50 p-gutter-md">
                <p className="font-label text-label-md text-light-on-secondary-container">Message about your order</p>
                <p className="font-body text-body-sm text-light-on-surface whitespace-pre-line">{open.sellerNote}</p>
              </div>
            )}
            {pay && (
              <div className="rounded border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-xs">
                <p className="font-label text-label-md text-light-on-surface">How to pay Jaipur Technology</p>
                {pay.configured ? (
                  <dl className="grid grid-cols-[auto,1fr] gap-x-gutter-md gap-y-1 font-body text-body-sm">
                    {pay.beneficiary && <><dt className="text-light-on-surface-variant">Beneficiary</dt><dd>{pay.beneficiary}</dd></>}
                    {pay.upiId && <><dt className="text-light-on-surface-variant">UPI ID</dt><dd className="font-mono">{pay.upiId}</dd></>}
                    {pay.accountNumber && <><dt className="text-light-on-surface-variant">Account</dt><dd className="font-mono">{pay.accountNumber}</dd></>}
                    {pay.ifsc && <><dt className="text-light-on-surface-variant">IFSC</dt><dd className="font-mono">{pay.ifsc}</dd></>}
                    {pay.gstin && <><dt className="text-light-on-surface-variant">GSTIN</dt><dd className="font-mono">{pay.gstin}</dd></>}
                  </dl>
                ) : <p className="font-body text-body-sm text-light-on-surface-variant">Jaipur Technology will share payment details in the chat for this order.</p>}
                {pay.note && <p className="font-body text-body-sm text-light-on-surface">{pay.note}</p>}
                <p className="font-body text-body-sm text-light-on-surface-variant">You pay Jaipur Technology, never anyone else directly. Quote {pay.reference || `#${open.ref}`} as the payment reference. If anyone asks you to pay somewhere else, tell us in chat first.</p>
              </div>
            )}
            {open.type === 'enquiry' && open.flow && (
              <EnquiryFlowPanel enquiryId={open.id} who="customer"
                onChanged={(d) => { setOpen((o) => (o ? { ...o, status: d.status, history: d.history } : o)); load(); }}
                onOpenThread={(id) => setChat({ threadId: id, inboxBack: false })} />
            )}
            {(open.type === 'market' || open.type === 'loan') && (
              <button type="button" onClick={() => chatAbout(open)} className="jt-btn-soft self-start"><Icon name="chat" className="text-[16px]" />Chat about #{open.ref}</button>
            )}
            <h4 className="font-label text-label-lg text-light-on-surface pt-gutter-sm">Timeline</h4>
            <Timeline history={open.history} />
          </>
        )}
      </Drawer>
      <ChatDrawer state={chat} onClose={() => setChat(null)} onOpenThread={(id) => setChat(id ? { threadId: id } : { inbox: true })} />
    </PageShell>
  );
}
