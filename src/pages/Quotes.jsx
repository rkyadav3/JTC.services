// Requests for quotes that Jaipur Technology sends to businesses in its group (Rules R13)
import { useCallback, useEffect, useState } from 'react';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { useToast } from '../components/Toast.jsx';
import { ShowMore } from '../components/ShowMore.jsx';
import { Empty } from '../components/Work.jsx';
import { PageIntro } from '../components/B2B.jsx';
import { declineQuoteRequest, myQuoteRequests, SOURCING_CATEGORIES, submitQuote } from '../lib/b2b.js';
import { formatDate, formatDateTime, rupees } from '../lib/format.js';

const CAT = Object.fromEntries(SOURCING_CATEGORIES);

function QuoteForm({ rfq, onDone }) {
  const toast = useToast();
  const q = rfq.myQuote;
  const [f, setF] = useState({ priceText: q ? String(q.priceRupees) : '', leadDays: q?.leadDays ?? '', warranty: q?.warranty || '', validUntil: q?.validUntil || '', notes: q?.notes || '' });
  const [error, setError] = useState('');
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  async function send(e) {
    e.preventDefault(); setError('');
    try { await submitQuote(rfq.id, f); toast(q ? 'Quote updated.' : 'Quote sent to Jaipur Technology.'); onDone(); } catch (err) { setError(err.message); }
  }
  return (
    <form onSubmit={send} className="flex flex-col gap-gutter-sm rounded-lg bg-light-surface-container-low p-gutter-md">
      <FormError error={error} />
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-gutter-sm">
        <Field label="Your price (₹, before GST)" htmlFor={`qp-${rfq.id}`}><input id={`qp-${rfq.id}`} required value={f.priceText} onChange={set('priceText')} className="jt-input" placeholder="2,40,000 or 2.4 Lakh" /></Field>
        <Field label="Days to deliver" htmlFor={`ql-${rfq.id}`}><input id={`ql-${rfq.id}`} type="number" min="0" max="730" value={f.leadDays} onChange={set('leadDays')} className="jt-input" /></Field>
        <Field label="Warranty" htmlFor={`qw-${rfq.id}`}><input id={`qw-${rfq.id}`} maxLength={120} value={f.warranty} onChange={set('warranty')} className="jt-input" placeholder="1 year onsite" /></Field>
        <Field label="Valid until" htmlFor={`qv-${rfq.id}`}><input id={`qv-${rfq.id}`} type="date" value={f.validUntil || ''} onChange={set('validUntil')} className="jt-input" /></Field>
      </div>
      <Field label="Notes for Jaipur Technology" htmlFor={`qn-${rfq.id}`}><textarea id={`qn-${rfq.id}`} rows={2} maxLength={2000} value={f.notes} onChange={set('notes')} className="jt-input" /></Field>
      <button type="submit" className="jt-btn-primary self-start"><Icon name="request_quote" />{q ? 'Update Quote' : 'Send Quote'}</button>
    </form>
  );
}

export default function Quotes() {
  const toast = useToast();
  const [list, setList] = useState(null);
  const [error, setError] = useState('');
  const [open, setOpen] = useState(null);
  const load = useCallback(() => myQuoteRequests().then(setList).catch((e) => setError(e.message)), []);
  useEffect(() => { load(); }, [load]);
  async function decline(r) {
    const reason = window.prompt('Tell Jaipur Technology why (optional):', '');
    if (reason === null) return;
    try { await declineQuoteRequest(r.id, reason); toast('Declined.'); load(); } catch (e) { toast(e.message, 'error'); }
  }
  return (
    <PageShell section="Quote Requests">
      <PageIntro eyebrow="WORK FROM JAIPUR TECHNOLOGY" title="Quote requests"
        text="Jaipur Technology asks a few businesses for quotes on each requirement. Your quote goes only to Jaipur Technology; nobody else sees it. If yours is picked, Jaipur Technology sends you the deal and its MOU." />
      <FormError error={error} />
      {list && list.length === 0 && <Empty>No quote requests yet. Jaipur Technology invites businesses whose skills fit each requirement.</Empty>}
      {list && (
        <ShowMore items={list} label="requests">{(visible) => (
          <ul className="flex flex-col gap-gutter-md">
            {visible.map((r) => (
              <li key={r.id} className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
                <div className="flex flex-wrap items-center gap-gutter-xs">
                  <span className="font-mono text-label-sm text-light-on-surface-variant">{r.ref}</span>
                  <span className="font-label text-label-sm text-light-tertiary">{CAT[r.category]}</span>
                  <StatusBadge status={r.open ? r.inviteStatus : (r.inviteStatus === 'invited' ? 'closed' : r.inviteStatus)} />
                </div>
                <h2 className="font-title text-title-md text-light-on-surface">{r.title}</h2>
                <p className="font-body text-body-sm text-light-on-surface-variant whitespace-pre-line">{r.spec}</p>
                <p className="font-body text-body-sm text-light-on-surface">
                  For {r.client}{r.quantity ? ` · ${r.quantity}` : ''}{r.deliverCity ? ` · ${r.deliverCity}` : ''}{r.neededBy ? ` · needed by ${formatDate(r.neededBy)}` : ''}
                  {' · '}{r.open ? `quotes close ${formatDateTime(r.closesAt)}` : 'closed'}
                </p>
                {r.myQuote && <p className="font-body text-body-sm text-light-on-surface">Your quote: <b className="font-mono">{rupees(r.myQuote.priceRupees)}</b>{r.myQuote.leadDays != null ? ` in ${r.myQuote.leadDays} days` : ''} <StatusBadge status={r.myQuote.status === 'submitted' ? 'quoted' : r.myQuote.status} /></p>}
                {r.open && ['invited', 'quoted'].includes(r.inviteStatus) && (
                  open === r.id ? <QuoteForm rfq={r} onDone={() => { setOpen(null); load(); }} /> : (
                    <div className="flex flex-wrap gap-gutter-sm">
                      <button type="button" onClick={() => setOpen(r.id)} className="jt-btn-primary"><Icon name="request_quote" />{r.myQuote ? 'Change My Quote' : 'Quote'}</button>
                      <button type="button" onClick={() => decline(r)} className="jt-btn-secondary">Not for Us</button>
                    </div>
                  )
                )}
              </li>
            ))}
          </ul>
        )}</ShowMore>
      )}
    </PageShell>
  );
}
