import { useEffect, useState } from 'react';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import { Field, FormError } from '../components/Field.jsx';
import Drawer from '../components/Drawer.jsx';
import Timeline from '../components/Timeline.jsx';
import Segmented from '../components/Segmented.jsx';
import { partnerDecide, partnerOverview, partnerSaveOffer, partnerSetOfferActive } from '../lib/db.js';
import { useToast } from '../components/Toast.jsx';
import { formatDateTime, timeAgo } from '../lib/format.js';
import { Link } from 'react-router-dom';
import { ChatDrawer } from '../components/Chat.jsx';
import { StatTile } from '../components/Work.jsx';
import { openLoanChat, openSupportChat, partnerStats } from '../lib/platform.js';
import { UpcomingMeetings } from '../components/Meetings.jsx';
import { ShowMore } from '../components/ShowMore.jsx';
import { CATEGORY_LABEL, OFFER_CATEGORIES } from '../lib/offerings.js';

const EMPTY_OFFER = { title: '', rate: '', cap: '', description: '', category: '' };

export default function PartnerPortal() {
  const toast = useToast();
  const [data, setData] = useState(null);
  const [error, setError] = useState('');
  const [showOffer, setShowOffer] = useState(false);
  const [offer, setOffer] = useState(EMPTY_OFFER);
  const [offerErr, setOfferErr] = useState('');
  const [filter, setFilter] = useState('open');
  const [open, setOpen] = useState(null);
  const [decision, setDecision] = useState({ kind: '', note: '', error: '', busy: false });

  const [stats, setStats] = useState(null);
  const [chat, setChat] = useState(null);
  const load = () => {
    partnerStats().then(setStats).catch(() => {});
    return partnerOverview().then(setData).catch((e) => setError(e.message));
  };
  const openChat = async (fn) => { try { setChat({ threadId: await fn() }); } catch (e) { toast(e.message, 'error'); } };
  useEffect(() => { load(); }, []);

  async function publish(e) {
    e.preventDefault();
    setOfferErr('');
    try {
      await partnerSaveOffer({ ...offer, category: offer.category || (data.bank?.kind === 'insurer' ? 'business_insurance' : 'business_loan') });
      setOffer(EMPTY_OFFER); setShowOffer(false);
      toast('Offer published to the Finance page.');
      load();
    } catch (err) { setOfferErr(err.message); }
  }

  async function toggleOffer(o) {
    try {
      await partnerSetOfferActive(o.id, !o.active);
      toast(o.active ? 'Offer paused. Customers no longer see it.' : 'Offer is live again.');
      load();
    } catch (err) { toast(err.message, 'error'); }
  }

  async function decide(e) {
    e.preventDefault();
    setDecision((d) => ({ ...d, busy: true, error: '' }));
    try {
      const loan = await partnerDecide(open.id, decision.kind, decision.note);
      toast(`#${loan.ref}: ${loan.status === 'term_sheet_issued' ? 'term sheet issued' : loan.status}.`);
      setOpen(loan);
      setDecision({ kind: '', note: '', error: '', busy: false });
      load();
    } catch (err) { setDecision((d) => ({ ...d, busy: false, error: err.message })); }
  }

  if (error) return <PageShell section="Bank Partner"><p className="text-light-error">{error}</p></PageShell>;
  if (!data) return <PageShell section="Bank Partner"><p className="text-light-on-surface-variant">Loading…</p></PageShell>;
  const insurer = data.bank?.kind === 'insurer';

  const loans = data.loans.filter((l) => (filter === 'open' ? ['routed', 'term_sheet_issued'].includes(l.status) : filter === 'decided' ? ['approved', 'declined'].includes(l.status) : true));
  const openCount = data.loans.filter((l) => ['routed', 'term_sheet_issued'].includes(l.status)).length;

  return (
    <PageShell section="Bank Partner" action={
      <>
        <button type="button" onClick={() => setChat({ inbox: true })} aria-label="Messages" className="jt-btn-secondary"><Icon name="forum" /><span className="hidden sm:inline">Messages</span></button>
        <button type="button" onClick={() => setShowOffer((s) => !s)} className="jt-btn-primary bg-light-tertiary hover:bg-light-tertiary-container"><Icon name={showOffer ? 'close' : 'add'} /><span className="hidden sm:inline">{showOffer ? 'Close' : 'Post New Offer'}</span></button>
      </>
    }>
      <section className="flex flex-col gap-gutter-xs animate-fade-up">
        <span className="font-mono text-label-sm text-light-tertiary">{insurer ? 'INSURER DESK' : 'FINANCIER / BANK DESK'} · {data.bank.name.toUpperCase()}</span>
        <h1 className="font-headline text-headline-lg text-light-on-surface">{insurer ? 'Partner Insurer Portal' : 'Partner Bank Portal'}</h1>
        <p className="font-body text-body-md text-light-on-surface-variant max-w-2xl text-pretty">Review loan applications that Jaipur Technology has checked and sent to you, publish credit offers, and issue term sheets. You talk to applicants through Jaipur Technology, so their email and phone number are not shown.</p>
      </section>

      {stats && (
        <section aria-label="Summary" className="grid grid-cols-2 lg:grid-cols-5 gap-gutter-md">
          <StatTile icon="pending_actions" label="Awaiting your decision" value={stats.awaiting} tone="text-light-tertiary" />
          <StatTile icon="description" label="Term sheets issued" value={stats.termSheets} />
          <StatTile icon="check_circle" label="Approved" value={stats.approved} tone="text-success" />
          <StatTile icon="cancel" label="Declined" value={stats.declined} tone="text-light-error" />
          <StatTile icon="groups" label="Clients" value={stats.clients} />
        </section>
      )}
      <div className="flex flex-wrap gap-gutter-sm">
        <button type="button" onClick={() => openChat(openSupportChat)} className="jt-btn-secondary"><Icon name="support_agent" />Message Jaipur Technology</button>
        <Link to="/support" className="jt-btn-secondary"><Icon name="confirmation_number" />Support Tickets{stats?.ticketsOpen ? ` (${stats.ticketsOpen} open)` : ''}</Link>
      </div>

      <UpcomingMeetings />

      {showOffer && (
        <section className="jt-card p-gutter-lg md:p-gutter-xl animate-fade-up">
          <form onSubmit={publish} className="flex flex-col gap-gutter-md">
            <h2 className="font-title text-title-lg text-light-on-surface">{insurer ? 'New Insurance Offer' : 'New Credit Offer'}</h2>
            <div className="grid grid-cols-1 md:grid-cols-4 gap-gutter-md">
              <Field label="Category" htmlFor="offer-cat">
                <select id="offer-cat" value={offer.category || (insurer ? 'business_insurance' : 'business_loan')} onChange={(e) => setOffer({ ...offer, category: e.target.value })} className="jt-input">
                  {OFFER_CATEGORIES.filter((c) => (insurer ? c[2] === 'insurance' : c[2] === 'loan')).map(([v, l]) => <option key={v} value={v}>{l}</option>)}
                </select>
              </Field>
              <Field label={insurer ? 'Product Name' : 'Credit Product Name'} htmlFor="offer-title"><input id="offer-title" required value={offer.title} onChange={(e) => setOffer({ ...offer, title: e.target.value })} placeholder={insurer ? 'e.g. Factory Fire Cover' : 'e.g. Plant Automation Term Loan'} className="jt-input" /></Field>
              <Field label={insurer ? 'Premium' : 'Interest Rate'} htmlFor="offer-rate"><input id="offer-rate" required value={offer.rate} onChange={(e) => setOffer({ ...offer, rate: e.target.value })} placeholder={insurer ? 'e.g. From ₹9,500 a year' : 'e.g. 8.6% p.a.'} className="jt-input" /></Field>
              <Field label={insurer ? 'Cover' : 'Max Limit & Tenure'} htmlFor="offer-cap"><input id="offer-cap" value={offer.cap} onChange={(e) => setOffer({ ...offer, cap: e.target.value })} placeholder="e.g. Up to ₹4 Cr · 48 mo" className="jt-input" /></Field>
            </div>
            <Field label="Short Description" htmlFor="offer-desc"><input id="offer-desc" value={offer.description} onChange={(e) => setOffer({ ...offer, description: e.target.value })} placeholder="Who it suits and what it finances" className="jt-input" maxLength={400} /></Field>
            <FormError error={offerErr} />
            <div className="flex justify-end"><button type="submit" className="jt-btn-primary bg-light-tertiary hover:bg-light-tertiary-container">Publish to Portal</button></div>
          </form>
        </section>
      )}

      <section className="jt-section-card">
        <div className="flex flex-wrap items-center justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
          <div className="flex flex-col gap-gutter-xs">
            <h2 className="font-title text-title-lg text-light-on-surface">Enquiries Routed via Superadmin</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">Applicants Jaipur Technology checked and sent to your desk.</p>
          </div>
          <Segmented value={filter} onChange={setFilter} options={[['open', `Awaiting Decision (${openCount})`], ['decided', 'Decided'], ['all', 'All']]} />
        </div>
        {loans.length === 0 ? (
          <p className="font-body text-body-md text-light-on-surface-variant py-gutter-md">No enquiries here. New ones appear once the Superadmin routes them to {data.bank.shortName}.</p>
        ) : (
          <ShowMore items={loans} label="applications">{(visible) => (
            <div className="overflow-x-auto">
              <table className="w-full text-left border-collapse min-w-[760px]">
                <thead>
                  <tr className="border-b border-light-outline-variant text-light-on-surface-variant">
                    {['APPLICANT', 'OFFER SELECTED', 'AMOUNT', 'ROUTED', 'STATUS', 'DECISION'].map((h, i) => <th key={h} className={`py-gutter-sm pr-gutter-md font-label text-label-sm ${i === 5 ? 'text-right pr-0' : ''}`}>{h}</th>)}
                  </tr>
                </thead>
                <tbody className="divide-y divide-light-outline-variant">
                  {visible.map((l) => (
                    <tr key={l.id} className="hover:bg-light-surface-container-low transition-colors duration-state-change">
                      <td className="py-gutter-md pr-gutter-md">
                        <div className="flex flex-col">
                          <span className="font-body text-body-md text-light-on-surface font-semibold">{l.company}</span>
                          <span className="font-body text-body-sm text-light-on-surface-variant">{l.applicant?.name}{l.purpose ? ` · ${l.purpose.slice(0, 40)}` : ''}</span>
                        </div>
                      </td>
                      <td className="py-gutter-md pr-gutter-md font-body text-body-sm text-light-on-surface">{l.offerTitle}</td>
                      <td className="py-gutter-md pr-gutter-md font-mono text-mono-md tabular-nums text-light-on-surface">{l.amountText}</td>
                      <td className="py-gutter-md pr-gutter-md font-mono text-label-sm text-light-on-surface-variant">{timeAgo(l.routedAt)}</td>
                      <td className="py-gutter-md pr-gutter-md"><StatusBadge status={l.status} /></td>
                      <td className="py-gutter-md text-right">
                        <button type="button" onClick={() => { setOpen(l); setDecision({ kind: l.status === 'routed' ? 'term_sheet' : '', note: '', error: '', busy: false }); }} className="jt-btn-soft hover:bg-light-tertiary">
                          {l.status === 'routed' ? 'Issue Term Sheet' : l.status === 'term_sheet_issued' ? 'Decide' : 'View'}
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}</ShowMore>
        )}
      </section>

      <section className="flex flex-col gap-gutter-md">
        <h2 className="font-headline text-headline-md text-light-on-surface">Your Active Offers on Jaipur Technology</h2>
        {data.offers.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">No offers yet. Use Post New Offer to list one on the Finance page.</p>}
        <ShowMore items={data.offers} label="offers">{(visible) => (
          <div className="grid grid-cols-1 md:grid-cols-3 gap-gutter-lg">
            {visible.map((o, i) => (
              <article key={o.id} style={{ animationDelay: `${i * 60}ms` }} className={`jt-card p-gutter-lg flex flex-col justify-between gap-gutter-md animate-fade-up ${o.active ? '' : 'opacity-70'}`}>
                <div className="flex flex-col gap-gutter-xs">
                  <div className="flex items-center justify-between gap-gutter-sm">
                    <span className="font-mono text-label-sm text-light-tertiary tabular-nums">{o.rate}</span>
                    <span className={`font-label text-label-sm ${o.active ? 'text-light-secondary' : 'text-light-on-surface-variant'}`}>{o.active ? 'Live' : 'Paused'}</span>
                  </div>
                  <h3 className="font-title text-title-md text-light-on-surface">{o.title}</h3>
                  <p className="font-body text-body-sm text-light-on-surface-variant">{CATEGORY_LABEL[o.category] || 'Loan'}{o.cap ? ` · ${o.cap}` : ''}</p>
                </div>
                <button type="button" onClick={() => toggleOffer(o)} className="jt-btn-soft self-start">{o.active ? 'Pause Offer' : 'Make Live'}</button>
              </article>
            ))}
          </div>
        )}</ShowMore>
      </section>

      <Drawer open={!!open} onClose={() => setOpen(null)} title={open ? `${open.company} · #${open.ref}` : ''}>
        {open && (
          <>
            <div className="flex items-center gap-gutter-sm"><StatusBadge status={open.status} /></div>
            <dl className="grid grid-cols-[auto,1fr] gap-x-gutter-md gap-y-gutter-xs font-body text-body-sm">
              <dt className="text-light-on-surface-variant">Applicant</dt><dd>{open.applicant?.name} · {open.applicant?.company}</dd>
              <dt className="text-light-on-surface-variant">Offer</dt><dd>{open.offerTitle}</dd>
              <dt className="text-light-on-surface-variant">Amount</dt><dd className="font-mono tabular-nums">{open.amountText}</dd>
              <dt className="text-light-on-surface-variant">Routed</dt><dd>{formatDateTime(open.routedAt)}</dd>
            </dl>
            {open.purpose && <p className="font-body text-body-md text-light-on-surface whitespace-pre-line">{open.purpose}</p>}
            {['routed', 'term_sheet_issued'].includes(open.status) && (
              <form onSubmit={decide} className="flex flex-col gap-gutter-md rounded-lg border border-light-outline-variant p-gutter-md">
                <p className="font-label text-label-lg text-light-on-surface">Your decision</p>
                <div className="flex flex-wrap gap-gutter-xs">
                  {[['term_sheet', 'Issue Term Sheet', open.status === 'routed'], ['approve', 'Approve', true], ['decline', 'Decline', true]].filter(([, , ok]) => ok).map(([k, label]) => (
                    <button key={k} type="button" onClick={() => setDecision((d) => ({ ...d, kind: k }))}
                      className={`px-gutter-md py-1.5 rounded font-label text-label-sm border transition-colors duration-state-change ${decision.kind === k ? 'bg-light-tertiary text-light-on-tertiary border-light-tertiary' : 'border-light-outline-variant text-light-on-surface hover:bg-light-surface-container-low'}`}>{label}</button>
                  ))}
                </div>
                <Field label={decision.kind === 'term_sheet' ? 'Key terms (rate, tenure, security)' : 'Note to applicant (optional)'} htmlFor="decision-note">
                  <textarea id="decision-note" rows={3} value={decision.note} onChange={(e) => setDecision((d) => ({ ...d, note: e.target.value }))} className="jt-input" maxLength={2000}
                    placeholder={decision.kind === 'term_sheet' ? 'e.g. 8.9% p.a., 48 months, hypothecation of financed machinery' : ''} />
                </Field>
                <FormError error={decision.error} />
                <button type="submit" disabled={!decision.kind || decision.busy} className="jt-btn-primary bg-light-tertiary hover:bg-light-tertiary-container">Send Decision</button>
              </form>
            )}
            <h4 className="font-label text-label-lg text-light-on-surface pt-gutter-sm">Timeline</h4>
            <button type="button" onClick={() => openChat(() => openLoanChat(open.id))} className="jt-btn-soft self-start"><Icon name="chat" />Chat with the applicant and Jaipur Technology</button>
            <Timeline history={open.history} />
          </>
        )}
      </Drawer>
      <ChatDrawer state={chat} onClose={() => setChat(null)} onOpenThread={(id) => setChat(id ? { threadId: id } : { inbox: true })} />
    </PageShell>
  );
}
