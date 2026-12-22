// Type 1 and Type 2 businesses write about problems they face. Only Jaipur Technology reads them (Rules R12).
import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import { FormError } from '../components/Field.jsx';
import { Modal } from '../components/Drawer.jsx';
import Timeline from '../components/Timeline.jsx';
import { useToast } from '../components/Toast.jsx';
import { ShowMore } from '../components/ShowMore.jsx';
import { Empty } from '../components/Work.jsx';
import { PageIntro, ProblemForm } from '../components/B2B.jsx';
import { decideDeal, myProblems, PROBLEM_CATEGORIES, withdrawProblem } from '../lib/b2b.js';
import { rupees, timeAgo } from '../lib/format.js';

const CAT = Object.fromEntries(PROBLEM_CATEGORIES);

export default function Problems() {
  const toast = useToast();
  const [list, setList] = useState(null);
  const [error, setError] = useState('');
  const [adding, setAdding] = useState(false);
  const [decline, setDecline] = useState(null);
  const [reason, setReason] = useState('');
  const load = useCallback(() => myProblems().then(setList).catch((e) => setError(e.message)), []);
  useEffect(() => { load(); }, [load]);

  async function accept(p) {
    try { await decideDeal(p.offer.id, 'accept'); toast(`Accepted. Your MOU for ${p.offer.ref} is ready in Deals.`); load(); } catch (e) { toast(e.message, 'error'); }
  }
  async function sendDecline(e) {
    e.preventDefault();
    try { await decideDeal(decline.offer.id, 'decline', reason); toast('Jaipur Technology will look for a better fit.'); setDecline(null); setReason(''); load(); } catch (err) { toast(err.message, 'error'); }
  }
  async function withdraw(p) {
    if (!window.confirm(`Withdraw ${p.ref}? Jaipur Technology stops working on it.`)) return;
    try { await withdrawProblem(p.id, ''); toast(`${p.ref} withdrawn.`); load(); } catch (e) { toast(e.message, 'error'); }
  }

  return (
    <PageShell section="Problems" action={!adding && <button type="button" onClick={() => setAdding(true)} className="jt-btn-primary"><Icon name="add" />Tell Us a Problem</button>}>
      <PageIntro eyebrow="ONLY JAIPUR TECHNOLOGY SEES THIS" title="Problems we solve for you"
        text="Hardware or software, operational or not: write what's in your way. Jaipur Technology asks the right businesses in its group for quotes, checks quality with its own engineers, and comes back with one offer." />
      {adding && <ProblemForm onSaved={() => { setAdding(false); load(); }} onCancel={() => setAdding(false)} />}
      <FormError error={error} />
      {list && list.length === 0 && !adding && <Empty>No problems yet. Press "Tell Us a Problem" to start.</Empty>}
      {list && (
        <ShowMore items={list} label="problems">{(visible) => (
          <ul className="flex flex-col gap-gutter-md">
            {visible.map((p) => (
              <li key={p.id} className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
                <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
                  <span className="flex flex-wrap items-center gap-gutter-xs">
                    <span className="font-mono text-label-sm text-light-on-surface-variant">{p.ref}</span>
                    <StatusBadge status={p.status} />
                    <span className="font-label text-label-sm text-light-on-surface-variant">{CAT[p.category]} · {p.nature === 'operational' ? 'Affects operations' : 'Not urgent for operations'} · {p.urgency}</span>
                  </span>
                  <span className="font-mono text-label-sm text-light-on-surface-variant">{timeAgo(p.createdAt)}</span>
                </div>
                <h2 className="font-title text-title-md text-light-on-surface">{p.title}</h2>
                <p className="font-body text-body-sm text-light-on-surface-variant whitespace-pre-line">{p.details}</p>
                {p.offer && p.offer.status === 'offered' && (
                  <section aria-label="Offer" className="rounded-lg border border-light-primary/40 bg-light-primary/5 p-gutter-md flex flex-col gap-gutter-xs">
                    <span className="font-mono text-label-sm text-light-primary">SOLUTION FROM JAIPUR TECHNOLOGY · {p.offer.ref}</span>
                    <p className="font-title text-title-md text-light-on-surface">{p.offer.title}</p>
                    <p className="font-body text-body-sm text-light-on-surface-variant whitespace-pre-line">{p.offer.summary}</p>
                    <p className="font-body text-body-md text-light-on-surface">
                      <b className="font-mono tabular-nums">{rupees(p.offer.priceRupees)}</b> plus GST{p.offer.timelineText ? `, ${p.offer.timelineText}` : ''}
                      {p.offer.savingPct ? <span className="text-success"> · about {p.offer.savingPct}% below the usual market price</span> : null}
                    </p>
                    <p className="font-body text-body-sm text-light-on-surface-variant">Supplied by {p.offer.supplier}, quality-checked by a Jaipur Technology engineer before hand-over.</p>
                    <div className="flex flex-wrap gap-gutter-sm pt-gutter-xs">
                      <button type="button" onClick={() => accept(p)} className="jt-btn-primary"><Icon name="handshake" />Accept and Get the MOU</button>
                      <button type="button" onClick={() => setDecline(p)} className="jt-btn-secondary">Decline</button>
                    </div>
                  </section>
                )}
                {p.offer && p.offer.status !== 'offered' && p.offer.status !== 'cancelled' && (
                  <Link to={`/deals/${p.offer.id}`} className="jt-btn-soft self-start"><Icon name="handshake" />Open deal {p.offer.ref}</Link>
                )}
                {p.declineReason && p.status === 'declined' && <p className="font-body text-body-sm text-light-on-surface-variant">You declined: “{p.declineReason}”. Jaipur Technology is looking again.</p>}
                <details>
                  <summary className="font-label text-label-sm text-light-on-surface-variant cursor-pointer">History</summary>
                  <div className="pt-gutter-sm"><Timeline history={p.history} /></div>
                </details>
                {!['accepted', 'solved', 'closed', 'withdrawn'].includes(p.status) && (
                  <button type="button" onClick={() => withdraw(p)} className="font-label text-label-sm text-light-error hover:underline self-start">Withdraw</button>
                )}
              </li>
            ))}
          </ul>
        )}</ShowMore>
      )}
      <Modal open={!!decline} title="Decline this offer?" onClose={() => setDecline(null)}>
        <form onSubmit={sendDecline} className="flex flex-col gap-gutter-md">
          <label htmlFor="dc-reason" className="font-body text-body-md text-light-on-surface-variant">Tell Jaipur Technology why, so it can find a better fit.</label>
          <textarea id="dc-reason" required minLength={3} maxLength={1000} rows={3} value={reason} onChange={(e) => setReason(e.target.value)} className="jt-input" />
          <div className="flex justify-end gap-gutter-sm">
            <button type="button" onClick={() => setDecline(null)} className="jt-btn-secondary">Cancel</button>
            <button type="submit" className="jt-btn-primary">Decline</button>
          </div>
        </form>
      </Modal>
    </PageShell>
  );
}
