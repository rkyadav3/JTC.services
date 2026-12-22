// Operations Center panels for the v0.6 B2B ecosystem (Jaipur Technology team)
import { useCallback, useEffect, useState } from 'react';
import Icon from './Icon.jsx';
import Segmented from './Segmented.jsx';
import Drawer, { Modal } from './Drawer.jsx';
import Timeline from './Timeline.jsx';
import { Field, FormError } from './Field.jsx';
import { StatusBadge } from './Badges.jsx';
import { useToast } from './Toast.jsx';
import { ShowMore } from './ShowMore.jsx';
import { Empty } from './Work.jsx';
import { PersonPicker } from './Ops.jsx';
import { DealStepper, GrowthBadges } from './B2B.jsx';
import { useAuth } from '../lib/auth.jsx';
import {
  adminBusinesses, adminDeals, adminEngineerRequests, adminProblems, adminResaleOrders, adminRfqDetail, adminRfqs, adminSaveB2bSettings, b2bSettings,
  dealDetail, ENGINEER_PURPOSES, partnerCatalog, PRICE_UNIT, PROBLEM_CATEGORIES, SOURCING_CATEGORIES, teamAddDealDocument, teamAwardQuote, teamCheckResult,
  teamCloseRfq, teamCreateDeal, teamCreateRfq, teamDealPayment, teamDealStatus, teamInviteSuppliers, teamOfferDeal, teamSaveCatalogItem, teamSaveDeal,
  teamSetBusiness, teamSetChecks, teamSuggestSuppliers, teamUpdateEngineerRequest, teamUpdateProblem, teamUpdateResaleOrder,
} from '../lib/b2b.js';
import { formatDate, formatDateTime, rupees, timeAgo } from '../lib/format.js';

const CAT = Object.fromEntries(PROBLEM_CATEGORIES);
const PURPOSE = Object.fromEntries(ENGINEER_PURPOSES);

function useList(fn, arg) {
  const [data, setData] = useState(null);
  const [error, setError] = useState('');
  const load = useCallback(async () => { try { setData(await fn(arg)); setError(''); } catch (e) { setError(e.message); } }, [fn, arg]);
  useEffect(() => { load(); }, [load]);
  return { data, error, reload: load };
}

function Heading({ title, text, children }) {
  return (
    <div className="flex flex-wrap items-end justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
      <div className="flex flex-col gap-gutter-xs max-w-3xl">
        <h2 className="font-title text-title-lg text-light-on-surface">{title}</h2>
        {text && <p className="font-body text-body-sm text-light-on-surface-variant">{text}</p>}
      </div>
      {children}
    </div>
  );
}

// ───────── Problems (R12) ─────────

export function ProblemsPanel({ onGo }) {
  const toast = useToast();
  const [filter, setFilter] = useState('open');
  const { data, error, reload } = useList(adminProblems, filter);
  const [open, setOpen] = useState(null);
  const [note, setNote] = useState('');
  const [rfq, setRfq] = useState(null);
  const current = open && (data || []).find((p) => p.id === open);
  async function update(body, msg) { try { await teamUpdateProblem(current.id, body); toast(msg); setNote(''); reload(); } catch (e) { toast(e.message, 'error'); } }
  async function createRfq(e) {
    e.preventDefault();
    try { await teamCreateRfq(rfq); toast('Request for quotes created. Invite suppliers in Sourcing.'); setRfq(null); reload(); onGo?.('sourcing'); } catch (err) { toast(err.message, 'error'); }
  }
  return (
    <section className="jt-section-card">
      <Heading title="Problems businesses face" text="Only Jaipur Technology sees these. Review each one, collect quotes from the right businesses, and send one offer back.">
        <Segmented value={filter} onChange={setFilter} options={[['open', 'Open'], ['submitted', 'New'], ['solved', 'Solved'], ['all', 'All']]} />
      </Heading>
      <FormError error={error} />
      {data && data.length === 0 && <Empty>Nothing here.</Empty>}
      <ShowMore items={data || []} resetKey={filter} label="problems">{(visible) => (
        <ul className="flex flex-col divide-y divide-light-outline-variant">
          {visible.map((p) => (
            <li key={p.id} className="py-gutter-md flex flex-col md:flex-row md:items-center justify-between gap-gutter-sm">
              <button type="button" onClick={() => setOpen(p.id)} className="text-left flex flex-col gap-gutter-xs min-w-0">
                <span className="flex flex-wrap items-center gap-gutter-xs">
                  <span className="font-mono text-label-sm text-light-on-surface-variant">{p.ref}</span><StatusBadge status={p.status} />
                  <span className={`font-label text-label-sm ${['high', 'critical'].includes(p.urgency) ? 'text-light-error' : 'text-light-on-surface-variant'}`}>{p.urgency}</span>
                  <span className="font-label text-label-sm text-light-tertiary">{CAT[p.category]} · {p.nature === 'operational' ? 'operational' : 'non-operational'}</span>
                </span>
                <span className="font-title text-title-md text-light-on-surface">{p.title}</span>
                <span className="font-body text-body-sm text-light-on-surface-variant">{p.owner.business} ({p.owner.role === 'provider' ? 'Type 1' : 'Type 2'}) · {timeAgo(p.createdAt)}{p.budgetText ? ` · budget ${p.budgetText}` : ''}</span>
              </button>
              <button type="button" onClick={() => setOpen(p.id)} className="jt-btn-soft shrink-0">Open</button>
            </li>
          ))}
        </ul>
      )}</ShowMore>
      <Drawer open={!!current} title={current ? `${current.ref} · ${current.title}` : ''} onClose={() => setOpen(null)} wide>
        {current && (
          <div className="flex flex-col gap-gutter-md">
            <p className="font-body text-body-sm text-light-on-surface-variant">{current.owner.business} · {current.owner.name} · {current.owner.email}</p>
            <p className="font-body text-body-md whitespace-pre-line">{current.details}</p>
            <Field label="Team note (only the team sees it)" htmlFor="pb-tn">
              <textarea id="pb-tn" rows={2} defaultValue={current.teamNote} key={current.id} onBlur={(e) => e.target.value !== current.teamNote && update({ teamNote: e.target.value }, 'Note saved.')} className="jt-input" />
            </Field>
            <div className="flex flex-wrap gap-gutter-sm">
              {current.status === 'submitted' && <button type="button" onClick={() => update({ status: 'reviewing', note: 'Jaipur Technology is looking at it' }, 'Marked as being reviewed.')} className="jt-btn-secondary">Start Review</button>}
              {['submitted', 'reviewing', 'declined', 'sourcing'].includes(current.status) && (
                <button type="button" onClick={() => setRfq({ problemId: current.id, title: current.title, spec: current.details, category: ['hardware', 'software'].includes(current.category) ? current.category : 'service', quantity: '', deliverCity: '', marketText: '', closesInDays: 7 })} className="jt-btn-primary"><Icon name="request_quote" />Get Quotes</button>
              )}
              {current.status === 'accepted' && <button type="button" onClick={() => update({ status: 'solved', note: 'Solved' }, 'Marked solved.')} className="jt-btn-secondary">Mark Solved</button>}
            </div>
            {current.rfqs.length > 0 && <p className="font-body text-body-sm">Requests for quotes: {current.rfqs.map((r) => `${r.ref} (${r.status})`).join(', ')}</p>}
            {current.offer && <p className="font-body text-body-sm">Deal {current.offer.ref}: <StatusBadge status={current.offer.status} /> {rupees(current.offer.buyerPriceRupees)} to the client</p>}
            {!['closed', 'solved', 'withdrawn', 'accepted'].includes(current.status) && (
              <form onSubmit={(e) => { e.preventDefault(); update({ status: 'closed', note }, 'Closed.'); }} className="flex flex-wrap gap-gutter-xs">
                <label htmlFor="pb-close" className="sr-only">Reason for closing</label>
                <input id="pb-close" value={note} onChange={(e) => setNote(e.target.value)} placeholder="Reason, sent to the business" className="jt-input flex-1 min-w-[200px]" />
                <button type="submit" className="jt-btn-secondary text-light-error">Close Problem</button>
              </form>
            )}
            <Timeline history={current.history} />
          </div>
        )}
      </Drawer>
      <Modal open={!!rfq} title="New request for quotes" onClose={() => setRfq(null)}>
        {rfq && <RfqForm value={rfq} onChange={setRfq} onSubmit={createRfq} />}
      </Modal>
    </section>
  );
}

function RfqForm({ value: f, onChange, onSubmit }) {
  const set = (k) => (e) => onChange({ ...f, [k]: e.target.value });
  return (
    <form onSubmit={onSubmit} className="grid grid-cols-2 gap-gutter-md">
      <p className="col-span-2 font-body text-body-sm text-light-on-surface-variant">Write the requirement the way suppliers should read it. They each quote privately to Jaipur Technology.</p>
      <div className="col-span-2"><Field label="Title" htmlFor="rq-t"><input id="rq-t" required minLength={5} maxLength={160} value={f.title} onChange={set('title')} className="jt-input" /></Field></div>
      <div className="col-span-2"><Field label="What's needed" htmlFor="rq-s"><textarea id="rq-s" required minLength={10} maxLength={4000} rows={4} value={f.spec} onChange={set('spec')} className="jt-input" /></Field></div>
      <Field label="Category" htmlFor="rq-c"><select id="rq-c" value={f.category} onChange={set('category')} className="jt-input">{SOURCING_CATEGORIES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
      <Field label="Quantity" htmlFor="rq-q"><input id="rq-q" maxLength={80} value={f.quantity} onChange={set('quantity')} className="jt-input" /></Field>
      <Field label="Deliver to city" htmlFor="rq-city"><input id="rq-city" maxLength={80} value={f.deliverCity} onChange={set('deliverCity')} className="jt-input" /></Field>
      <Field label="Usual market price (team only)" htmlFor="rq-m" hint="Used to show the client how much they save."><input id="rq-m" value={f.marketText} onChange={set('marketText')} className="jt-input" placeholder="3 Lakh" /></Field>
      <Field label="Quotes close in (days)" htmlFor="rq-d"><input id="rq-d" type="number" min="1" max="60" value={f.closesInDays} onChange={set('closesInDays')} className="jt-input" /></Field>
      <div className="col-span-2 flex justify-end"><button type="submit" className="jt-btn-primary">Create Request</button></div>
    </form>
  );
}

// ───────── Sourcing (R13) ─────────

export function SourcingPanel({ onGo }) {
  const toast = useToast();
  const [filter, setFilter] = useState('open');
  const { data, error, reload } = useList(adminRfqs, filter);
  const [open, setOpen] = useState(null);
  const [d, setD] = useState(null);
  const [sug, setSug] = useState([]);
  const [pick, setPick] = useState([]);
  const [extra, setExtra] = useState(null);
  const [award, setAward] = useState(null);
  const [cfg, setCfg] = useState(null);
  const [create, setCreate] = useState(null);
  useEffect(() => { b2bSettings().then(setCfg).catch(() => {}); }, []);
  const loadOne = useCallback(async (id) => {
    try { const [x, s] = await Promise.all([adminRfqDetail(id), teamSuggestSuppliers(id)]); setD(x); setSug(s); setPick([]); } catch (e) { toast(e.message, 'error'); }
  }, [toast]);
  useEffect(() => { if (open) loadOne(open); else setD(null); }, [open, loadOne]);
  async function invite(ids) {
    try { const r = await teamInviteSuppliers(d.id, ids); toast(`${r.invited} asked to quote.`); setExtra(null); loadOne(d.id); reload(); } catch (e) { toast(e.message, 'error'); }
  }
  async function doAward(e) {
    e.preventDefault();
    try { await teamAwardQuote(award.quote.id, award); toast('Deal drafted. Check it and offer it to the client in Deals.'); setAward(null); setOpen(null); reload(); onGo?.('deals'); } catch (err) { toast(err.message, 'error'); }
  }
  async function close(status) { try { await teamCloseRfq(d.id, status); toast('Closed.'); setOpen(null); reload(); } catch (e) { toast(e.message, 'error'); } }
  return (
    <section className="jt-section-card">
      <Heading title="Sourcing: quotes from the group" text="Ask the right Type 1 businesses (or a Type 2 business that makes it) for quotes. Each quote comes only to Jaipur Technology. Pick the best and it becomes a deal.">
        <div className="flex flex-wrap gap-gutter-sm items-center">
          <Segmented value={filter} onChange={setFilter} options={[['open', 'Open'], ['awarded', 'Awarded'], ['all', 'All']]} />
          <button type="button" onClick={() => setCreate({ buyerId: null, title: '', spec: '', category: 'hardware', quantity: '', deliverCity: '', marketText: '', closesInDays: 7 })} className="jt-btn-primary"><Icon name="add" />New Request</button>
        </div>
      </Heading>
      <FormError error={error} />
      {data && data.length === 0 && <Empty>No requests here.</Empty>}
      <ShowMore items={data || []} resetKey={filter} label="requests">{(visible) => (
        <ul className="flex flex-col divide-y divide-light-outline-variant">
          {visible.map((r) => (
            <li key={r.id} className="py-gutter-md flex flex-col md:flex-row md:items-center justify-between gap-gutter-sm">
              <div className="flex flex-col gap-gutter-xs min-w-0">
                <span className="flex flex-wrap items-center gap-gutter-xs"><span className="font-mono text-label-sm text-light-on-surface-variant">{r.ref}</span><StatusBadge status={r.status} />{r.problemRef && <span className="font-label text-label-sm text-light-tertiary">from {r.problemRef}</span>}</span>
                <span className="font-title text-title-md text-light-on-surface">{r.title}</span>
                <span className="font-body text-body-sm text-light-on-surface-variant">For {r.buyer?.business || '—'} · {r.invited} asked · {r.quoted} quoted{r.bestRupees ? ` · best ${rupees(r.bestRupees)}` : ''}{r.marketRupees ? ` · market ${rupees(r.marketRupees)}` : ''} · closes {formatDateTime(r.closesAt)}</span>
              </div>
              <button type="button" onClick={() => setOpen(r.id)} className="jt-btn-soft shrink-0">Open</button>
            </li>
          ))}
        </ul>
      )}</ShowMore>
      <Drawer open={!!open} title={d ? `${d.ref} · ${d.title}` : 'Loading…'} onClose={() => setOpen(null)} wide>
        {d && (
          <div className="flex flex-col gap-gutter-md">
            <p className="font-body text-body-md whitespace-pre-line">{d.spec}</p>
            <p className="font-body text-body-sm text-light-on-surface-variant">For {d.buyer?.business} · {d.quantity} · {d.deliverCity} · market {rupees(d.marketRupees)}</p>
            <h3 className="font-title text-title-md">Quotes ({d.quotes.length})</h3>
            {d.quotes.length === 0 ? <p className="font-body text-body-sm text-light-on-surface-variant">No quotes yet.</p> : (
              <div className="overflow-x-auto">
                <table className="w-full text-left min-w-[640px]">
                  <thead><tr className="border-b border-light-outline-variant font-label text-label-sm text-light-on-surface-variant">{['SUPPLIER', 'PRICE', 'DAYS', 'WARRANTY', 'SAVES', ''].map((h) => <th key={h} className="py-gutter-sm pr-gutter-md">{h}</th>)}</tr></thead>
                  <tbody className="divide-y divide-light-outline-variant">
                    {d.quotes.map((q, i) => (
                      <tr key={q.id} className={i === 0 && q.status === 'submitted' ? 'bg-success/5' : ''}>
                        <td className="py-gutter-sm pr-gutter-md"><span className="font-label text-label-md">{q.provider.business}</span>{q.provider.verified && <Icon name="verified" className="text-light-primary text-[16px] align-middle ml-1" />}{q.notes && <span className="block font-body text-body-sm text-light-on-surface-variant">{q.notes}</span>}</td>
                        <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{rupees(q.priceRupees)}</td>
                        <td className="py-gutter-sm pr-gutter-md font-mono">{q.leadDays ?? '—'}</td>
                        <td className="py-gutter-sm pr-gutter-md font-body text-body-sm">{q.warranty || '—'}</td>
                        <td className="py-gutter-sm pr-gutter-md font-mono text-success">{q.savingPct != null ? `${q.savingPct}%` : '—'}</td>
                        <td className="py-gutter-sm text-right">{d.status === 'open' && q.status === 'submitted' ? <button type="button" onClick={() => setAward({ quote: q, buyerCommissionPct: cfg?.buyerCommissionPct ?? 5, providerCommissionPct: cfg?.providerCommissionPct ?? 5, title: d.title, timelineText: q.leadDays != null ? `${q.leadDays} days` : '' })} className="jt-btn-primary">Pick</button> : <StatusBadge status={q.status} />}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
            <h3 className="font-title text-title-md">Asked to quote ({d.invites.length})</h3>
            <ul className="flex flex-col gap-1">{d.invites.map((i) => <li key={i.provider.id} className="font-body text-body-sm flex items-center gap-gutter-xs">{i.provider.business} <StatusBadge status={i.status} />{i.declineReason ? <span className="text-light-on-surface-variant">“{i.declineReason}”</span> : null}</li>)}</ul>
            {d.status === 'open' && (
              <>
                <h3 className="font-title text-title-md">Ask more suppliers</h3>
                {sug.filter((s) => !s.invited).length === 0 ? <p className="font-body text-body-sm text-light-on-surface-variant">Everyone who lists this skill has been asked.</p> : (
                  <ul className="flex flex-col gap-1">
                    {sug.filter((s) => !s.invited).map((s) => (
                      <li key={s.id}><label className="inline-flex items-center gap-gutter-xs font-body text-body-sm">
                        <input type="checkbox" checked={pick.includes(s.id)} onChange={(e) => setPick(e.target.checked ? [...pick, s.id] : pick.filter((x) => x !== s.id))} />
                        {s.business}{s.verified ? ' ✓' : ''} · {s.dealsDone} deals done · {s.capabilities.join(', ')}
                      </label></li>
                    ))}
                  </ul>
                )}
                <div className="flex flex-wrap gap-gutter-sm">
                  <button type="button" disabled={!pick.length} onClick={() => invite(pick)} className="jt-btn-primary">Ask {pick.length || ''} to Quote</button>
                  <button type="button" onClick={() => setExtra({ id: null })} className="jt-btn-secondary">Ask Another Business</button>
                  <button type="button" onClick={() => close('closed')} className="jt-btn-secondary">Close Without Picking</button>
                </div>
              </>
            )}
            {d.deal && <p className="font-body text-body-sm">Deal {d.deal.ref} <StatusBadge status={d.deal.status} /></p>}
          </div>
        )}
      </Drawer>
      <Modal open={!!extra} title="Ask another business" onClose={() => setExtra(null)}>
        {extra && (
          <div className="flex flex-col gap-gutter-md">
            <p className="font-body text-body-sm text-light-on-surface-variant">Usually a Type 1 provider; a Type 2 business that makes it can quote too.</p>
            <PersonPicker id="rq-extra" label="Business" role="any" value={extra.id} onChange={(v) => setExtra({ id: v })} />
            <button type="button" disabled={!extra.id} onClick={() => invite([extra.id])} className="jt-btn-primary self-end">Ask to Quote</button>
          </div>
        )}
      </Modal>
      <Modal open={!!award} title="Pick this quote" onClose={() => setAward(null)}>
        {award && (
          <form onSubmit={doAward} className="grid grid-cols-2 gap-gutter-md">
            <p className="col-span-2 font-body text-body-md">{award.quote.provider.business} quoted <b className="font-mono">{rupees(award.quote.priceRupees)}</b>.</p>
            <Field label="Commission from the client (%)" htmlFor="aw-b"><input id="aw-b" type="number" min="0" max="50" step="0.5" value={award.buyerCommissionPct} onChange={(e) => setAward({ ...award, buyerCommissionPct: e.target.value })} className="jt-input" /></Field>
            <Field label="Commission from the supplier (%)" htmlFor="aw-p"><input id="aw-p" type="number" min="0" max="50" step="0.5" value={award.providerCommissionPct} onChange={(e) => setAward({ ...award, providerCommissionPct: e.target.value })} className="jt-input" /></Field>
            <p className="col-span-2 font-body text-body-sm text-light-on-surface-variant">
              Client pays {rupees(award.quote.priceRupees * (1 + award.buyerCommissionPct / 100))} · supplier gets {rupees(award.quote.priceRupees * (1 - award.providerCommissionPct / 100))} · Jaipur Technology keeps {rupees(award.quote.priceRupees * (award.buyerCommissionPct / 100 + award.providerCommissionPct / 100))}
            </p>
            <div className="col-span-2"><Field label="Deal title" htmlFor="aw-t"><input id="aw-t" value={award.title} onChange={(e) => setAward({ ...award, title: e.target.value })} className="jt-input" /></Field></div>
            <Field label="Timeline" htmlFor="aw-tl"><input id="aw-tl" value={award.timelineText} onChange={(e) => setAward({ ...award, timelineText: e.target.value })} className="jt-input" /></Field>
            <div className="col-span-2 flex justify-end gap-gutter-sm"><button type="button" onClick={() => setAward(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Draft the Deal</button></div>
          </form>
        )}
      </Modal>
      <Modal open={!!create} title="New request for quotes" onClose={() => setCreate(null)}>
        {create && (
          <div className="flex flex-col gap-gutter-md">
            <PersonPicker id="rq-buyer" label="Business that needs it" role="any" value={create.buyerId} onChange={(v) => setCreate({ ...create, buyerId: v })} />
            <RfqForm value={create} onChange={setCreate} onSubmit={async (e) => { e.preventDefault(); try { await teamCreateRfq(create); toast('Created.'); setCreate(null); reload(); } catch (err) { toast(err.message, 'error'); } }} />
          </div>
        )}
      </Modal>
    </section>
  );
}

// ───────── Deals (R14) ─────────

export function DealsPanel() {
  const toast = useToast();
  const [filter, setFilter] = useState('open');
  const { data, error, reload } = useList(adminDeals, filter);
  const [open, setOpen] = useState(null);
  const [d, setD] = useState(null);
  const [edit, setEdit] = useState(null);
  const [doc, setDoc] = useState(null);
  const [checks, setChecks] = useState(null);
  const [fail, setFail] = useState(null);
  const [create, setCreate] = useState(null);
  const loadOne = useCallback(async (id) => { try { setD(await dealDetail(id)); } catch (e) { toast(e.message, 'error'); } }, [toast]);
  useEffect(() => { if (open) loadOne(open); else setD(null); }, [open, loadOne]);
  async function act(fn, msg) { try { await fn(); toast(msg); loadOne(d.id); reload(); } catch (e) { toast(e.message, 'error'); } }
  const next = { papers_sent: ['in_progress', 'Countersign and Start Work'], in_progress: ['quality_check', 'Send to Quality Check'], quality_check: ['delivered', 'Hand Over'] };
  return (
    <section className="jt-section-card">
      <Heading title="Deals" text="Each deal is two agreements: the client with Jaipur Technology, and Jaipur Technology with the supplier. Commission comes from both sides. A Jaipur Technology engineer checks every deal before hand-over.">
        <div className="flex flex-wrap gap-gutter-sm items-center">
          <Segmented value={filter} onChange={setFilter} options={[['open', 'Open'], ['draft', 'Drafts'], ['quality_check', 'Quality check'], ['completed', 'Completed'], ['all', 'All']]} />
          <button type="button" onClick={() => setCreate({ buyerId: null, providerId: null, title: '', summary: '', category: 'hardware', providerPriceText: '', marketText: '', timelineText: '' })} className="jt-btn-primary"><Icon name="add" />New Deal</button>
        </div>
      </Heading>
      <FormError error={error} />
      {data && data.length === 0 && <Empty>No deals here.</Empty>}
      <ShowMore items={data || []} resetKey={filter} label="deals">{(visible) => (
        <ul className="flex flex-col divide-y divide-light-outline-variant">
          {visible.map((x) => (
            <li key={x.id} className="py-gutter-md flex flex-col md:flex-row md:items-center justify-between gap-gutter-sm">
              <div className="flex flex-col gap-gutter-xs min-w-0">
                <span className="flex flex-wrap items-center gap-gutter-xs"><span className="font-mono text-label-sm text-light-on-surface-variant">{x.ref}</span><StatusBadge status={x.status} />{x.problemRef && <span className="font-label text-label-sm text-light-tertiary">{x.problemRef}</span>}</span>
                <span className="font-title text-title-md text-light-on-surface">{x.title}</span>
                <span className="font-body text-body-sm text-light-on-surface-variant">{x.buyer.business} ← {x.provider?.business || 'supplier not picked'} · client {rupees(x.buyerPriceRupees)} · supplier {rupees(x.providerPayoutRupees)} · <b className="text-success">margin {rupees(x.marginRupees)}</b></span>
              </div>
              <button type="button" onClick={() => setOpen(x.id)} className="jt-btn-soft shrink-0">Open</button>
            </li>
          ))}
        </ul>
      )}</ShowMore>
      <Drawer open={!!open} title={d ? `${d.ref} · ${d.title}` : 'Loading…'} onClose={() => setOpen(null)} wide>
        {d && (
          <div className="flex flex-col gap-gutter-md">
            <DealStepper status={d.status} />
            <dl className="grid grid-cols-2 md:grid-cols-3 gap-gutter-sm font-body text-body-sm">
              <div><dt className="text-light-on-surface-variant">Client</dt><dd className="font-label text-label-md">{d.buyer.business}</dd></div>
              <div><dt className="text-light-on-surface-variant">Supplier</dt><dd className="font-label text-label-md">{d.provider?.business || '—'}</dd></div>
              <div><dt className="text-light-on-surface-variant">Quality engineer</dt><dd className="font-label text-label-md">{d.qcEngineer?.name || 'Not assigned'}</dd></div>
              <div><dt className="text-light-on-surface-variant">Supplier's price</dt><dd className="font-mono">{rupees(d.providerPriceRupees)}</dd></div>
              <div><dt className="text-light-on-surface-variant">Client pays (+{d.buyerCommissionPct}%)</dt><dd className="font-mono">{rupees(d.buyerPriceRupees)}{d.buyerPaidAt ? ' · paid' : ''}</dd></div>
              <div><dt className="text-light-on-surface-variant">Supplier gets (−{d.providerCommissionPct}%)</dt><dd className="font-mono">{rupees(d.providerPayoutRupees)}{d.providerPaidAt ? ' · paid' : ''}</dd></div>
              <div><dt className="text-light-on-surface-variant">Jaipur Technology margin</dt><dd className="font-mono text-success">{rupees(d.marginRupees)}</dd></div>
              <div><dt className="text-light-on-surface-variant">Market price</dt><dd className="font-mono">{rupees(d.marketRupees)}</dd></div>
              <div><dt className="text-light-on-surface-variant">Timeline</dt><dd>{d.timelineText || '—'}</dd></div>
            </dl>
            <div className="flex flex-wrap gap-gutter-sm">
              {['draft', 'offered'].includes(d.status) && <button type="button" onClick={() => setEdit({ title: d.title, summary: d.summary, providerId: d.provider?.id || null, providerPriceText: String(d.providerPriceRupees), buyerCommissionPct: d.buyerCommissionPct, providerCommissionPct: d.providerCommissionPct, marketText: d.marketRupees ? String(d.marketRupees) : '', timelineText: d.timelineText, qcEngineerId: d.qcEngineerId })} className="jt-btn-secondary">Edit Terms</button>}
              {!['draft', 'offered'].includes(d.status) && !['completed', 'cancelled'].includes(d.status) && <button type="button" onClick={() => setEdit({ qcEngineerId: d.qcEngineerId, onlyEngineer: true })} className="jt-btn-secondary">Quality Engineer</button>}
              {d.status === 'draft' && <button type="button" onClick={() => act(() => teamOfferDeal(d.id), 'Offered to the client.')} className="jt-btn-primary"><Icon name="send" />Offer to Client</button>}
              {next[d.status] && <button type="button" onClick={() => act(() => teamDealStatus(d.id, next[d.status][0]), 'Updated.')} className="jt-btn-primary">{next[d.status][1]}</button>}
              {d.status === 'quality_check' && <button type="button" onClick={() => act(() => teamDealStatus(d.id, 'in_progress', 'Sent back for fixes'), 'Sent back to work.')} className="jt-btn-secondary">Send Back to Work</button>}
              {d.status === 'delivered' && <button type="button" onClick={() => act(() => teamDealStatus(d.id, 'completed'), 'Completed.')} className="jt-btn-secondary">Complete (after 7 days)</button>}
              {!['draft', 'offered', 'cancelled'].includes(d.status) && !d.buyerPaidAt && <button type="button" onClick={() => act(() => teamDealPayment(d.id, 'buyer_paid'), 'Client payment recorded.')} className="jt-btn-secondary">Client Paid</button>}
              {['delivered', 'completed'].includes(d.status) && !d.providerPaidAt && <button type="button" onClick={() => act(() => teamDealPayment(d.id, 'provider_paid'), 'Supplier payout recorded.')} className="jt-btn-secondary">Supplier Paid</button>}
              {!['delivered', 'completed', 'cancelled'].includes(d.status) && <button type="button" onClick={() => { const r = window.prompt('Why cancel? Both sides are told.'); if (r) act(() => teamDealStatus(d.id, 'cancelled', r), 'Cancelled.'); }} className="jt-btn-secondary text-light-error">Cancel</button>}
            </div>
            {d.status === 'papers_sent' && <p className="font-body text-body-sm text-light-on-surface-variant">MOU signed copies: client {d.signed.buyer ? '✓' : 'waiting'} · supplier {d.signed.provider ? '✓' : 'waiting'}</p>}
            <section className="flex flex-col gap-gutter-xs">
              <div className="flex items-center justify-between"><h3 className="font-title text-title-md">Papers</h3>{!['draft', 'cancelled'].includes(d.status) && <button type="button" onClick={() => setDoc({ kind: 'deal_paper', party: 'buyer', title: '', url: '', needsSignature: false })} className="jt-btn-soft"><Icon name="add" />Add Paper</button>}</div>
              {d.documents.length === 0 ? <p className="font-body text-body-sm text-light-on-surface-variant">Papers appear when the client accepts.</p> : d.documents.map((x) => (
                <p key={x.id} className="font-body text-body-sm"><span className="font-label text-label-sm text-light-tertiary">{x.party === 'buyer' ? 'Client' : x.party === 'provider' ? 'Supplier' : 'Both'}</span> {x.title}
                  {x.url && <> · <a href={x.url} target="_blank" rel="noreferrer noopener" className="text-light-primary underline">open</a></>}
                  {x.needsSignature && (x.signedUrl ? <> · <a href={x.signedUrl} target="_blank" rel="noreferrer noopener" className="text-success underline">signed copy</a></> : ' · waiting for signature')}</p>
              ))}
            </section>
            <section className="flex flex-col gap-gutter-xs">
              <div className="flex items-center justify-between"><h3 className="font-title text-title-md">Quality checks</h3>{!['delivered', 'completed', 'cancelled'].includes(d.status) && <button type="button" onClick={() => setChecks(d.checks.map((c) => ({ id: c.id, item: c.item })))} className="jt-btn-soft">Edit List</button>}</div>
              {d.checks.map((c) => (
                <div key={c.id} className="flex flex-wrap items-center justify-between gap-gutter-sm py-1 border-b border-light-outline-variant">
                  <span className="font-body text-body-sm">{c.item}{c.note ? <span className="text-light-on-surface-variant"> · {c.note}</span> : null}{c.checkedBy ? <span className="text-light-on-surface-variant"> · {c.checkedBy}</span> : null}</span>
                  <span className="flex items-center gap-1">
                    {c.result === 'pending' ? <span className="font-label text-label-sm text-light-on-surface-variant">Not checked yet</span> : <StatusBadge status={c.result} />}
                    {['in_progress', 'quality_check'].includes(d.status) && c.result !== 'pass' && <>
                      <button type="button" onClick={() => act(() => teamCheckResult(c.id, 'pass'), 'Passed.')} className="jt-btn-soft">Pass</button>
                      <button type="button" onClick={() => setFail({ id: c.id, note: '' })} className="jt-btn-soft">Fail</button>
                    </>}
                  </span>
                </div>
              ))}
            </section>
            {d.engineerVisits.length > 0 && <p className="font-body text-body-sm">Engineer visits: {d.engineerVisits.map((v) => `${v.ref} (${v.status})`).join(', ')}</p>}
            <Timeline history={d.history} />
          </div>
        )}
      </Drawer>
      <Modal open={!!edit} title="Deal terms" onClose={() => setEdit(null)}>
        {edit && (
          <form onSubmit={(e) => { e.preventDefault(); const body = { ...edit }; delete body.onlyEngineer; act(() => teamSaveDeal(d.id, body), 'Saved.').then(() => setEdit(null)); }} className="grid grid-cols-2 gap-gutter-md">
            {!edit.onlyEngineer && <>
              <div className="col-span-2"><Field label="Title" htmlFor="de-t"><input id="de-t" value={edit.title} onChange={(e) => setEdit({ ...edit, title: e.target.value })} className="jt-input" /></Field></div>
              <div className="col-span-2"><Field label="What's included (both sides see this)" htmlFor="de-s"><textarea id="de-s" rows={3} value={edit.summary} onChange={(e) => setEdit({ ...edit, summary: e.target.value })} className="jt-input" /></Field></div>
              <div className="col-span-2"><PersonPicker id="de-p" label="Supplier" role="any" value={edit.providerId} onChange={(v) => setEdit({ ...edit, providerId: v })} /></div>
              <Field label="Supplier's price (₹)" htmlFor="de-pp"><input id="de-pp" value={edit.providerPriceText} onChange={(e) => setEdit({ ...edit, providerPriceText: e.target.value })} className="jt-input" /></Field>
              <Field label="Market price (₹)" htmlFor="de-m"><input id="de-m" value={edit.marketText} onChange={(e) => setEdit({ ...edit, marketText: e.target.value })} className="jt-input" /></Field>
              <Field label="Commission from client (%)" htmlFor="de-bc"><input id="de-bc" type="number" min="0" max="50" step="0.5" value={edit.buyerCommissionPct} onChange={(e) => setEdit({ ...edit, buyerCommissionPct: e.target.value })} className="jt-input" /></Field>
              <Field label="Commission from supplier (%)" htmlFor="de-pc"><input id="de-pc" type="number" min="0" max="50" step="0.5" value={edit.providerCommissionPct} onChange={(e) => setEdit({ ...edit, providerCommissionPct: e.target.value })} className="jt-input" /></Field>
              <Field label="Timeline" htmlFor="de-tl"><input id="de-tl" value={edit.timelineText} onChange={(e) => setEdit({ ...edit, timelineText: e.target.value })} className="jt-input" /></Field>
            </>}
            <div className="col-span-2"><PersonPicker id="de-qc" label="Quality engineer (Jaipur Technology team)" role="team" value={edit.qcEngineerId} onChange={(v) => setEdit({ ...edit, qcEngineerId: v || '' })} allowNone noneLabel="Not assigned" /></div>
            <div className="col-span-2 flex justify-end gap-gutter-sm"><button type="button" onClick={() => setEdit(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Save</button></div>
          </form>
        )}
      </Modal>
      <Modal open={!!doc} title="Add a paper" onClose={() => setDoc(null)}>
        {doc && (
          <form onSubmit={(e) => { e.preventDefault(); act(() => teamAddDealDocument(d.id, doc), 'Added.').then(() => setDoc(null)); }} className="grid grid-cols-2 gap-gutter-md">
            <Field label="Kind" htmlFor="dc-k"><select id="dc-k" value={doc.kind} onChange={(e) => setDoc({ ...doc, kind: e.target.value })} className="jt-input">{[['deal_paper', 'Deal paper'], ['purchase_order', 'Purchase order'], ['invoice', 'Invoice'], ['quality_report', 'Quality report'], ['delivery_note', 'Delivery note'], ['mou', 'MOU'], ['other', 'Other']].map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
            <Field label="For" htmlFor="dc-p"><select id="dc-p" value={doc.party} onChange={(e) => setDoc({ ...doc, party: e.target.value })} className="jt-input"><option value="buyer">The client</option><option value="provider">The supplier</option></select></Field>
            <div className="col-span-2"><Field label="Title" htmlFor="dc-t"><input id="dc-t" maxLength={160} value={doc.title} onChange={(e) => setDoc({ ...doc, title: e.target.value })} className="jt-input" /></Field></div>
            <div className="col-span-2"><Field label="Link (https)" htmlFor="dc-u"><input id="dc-u" type="url" required value={doc.url} onChange={(e) => setDoc({ ...doc, url: e.target.value })} className="jt-input" placeholder="https://drive.google.com/…" /></Field></div>
            <label className="col-span-2 inline-flex items-center gap-gutter-xs font-body text-body-sm"><input type="checkbox" checked={doc.needsSignature} onChange={(e) => setDoc({ ...doc, needsSignature: e.target.checked })} />They need to sign it and add the signed copy</label>
            <div className="col-span-2 flex justify-end gap-gutter-sm"><button type="button" onClick={() => setDoc(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Add</button></div>
          </form>
        )}
      </Modal>
      <Modal open={!!checks} title="Quality checks" onClose={() => setChecks(null)}>
        {checks && (
          <form onSubmit={(e) => { e.preventDefault(); act(() => teamSetChecks(d.id, checks), 'Checks saved.').then(() => setChecks(null)); }} className="flex flex-col gap-gutter-sm">
            {checks.map((c, i) => (
              <div key={c.id || `n${i}`} className="flex gap-gutter-xs">
                <input aria-label={`Check ${i + 1}`} value={c.item} onChange={(e) => setChecks(checks.map((x, j) => (j === i ? { ...x, item: e.target.value } : x)))} className="jt-input flex-1" />
                <button type="button" aria-label="Remove" onClick={() => setChecks(checks.filter((_, j) => j !== i))} className="jt-btn-soft"><Icon name="close" /></button>
              </div>
            ))}
            <button type="button" onClick={() => setChecks([...checks, { item: '' }])} className="jt-btn-soft self-start"><Icon name="add" />Add Check</button>
            <div className="flex justify-end gap-gutter-sm"><button type="button" onClick={() => setChecks(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Save</button></div>
          </form>
        )}
      </Modal>
      <Modal open={!!fail} title="What failed?" onClose={() => setFail(null)}>
        {fail && (
          <form onSubmit={(e) => { e.preventDefault(); act(() => teamCheckResult(fail.id, 'fail', fail.note), 'Recorded. The supplier is told what to fix.').then(() => setFail(null)); }} className="flex flex-col gap-gutter-md">
            <textarea aria-label="What failed" required minLength={3} rows={3} value={fail.note} onChange={(e) => setFail({ ...fail, note: e.target.value })} className="jt-input" />
            <div className="flex justify-end gap-gutter-sm"><button type="button" onClick={() => setFail(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Record</button></div>
          </form>
        )}
      </Modal>
      <Modal open={!!create} title="New deal" onClose={() => setCreate(null)}>
        {create && (
          <form onSubmit={async (e) => { e.preventDefault(); try { const x = await teamCreateDeal(create); toast(`${x.ref} drafted.`); setCreate(null); reload(); setOpen(x.id); } catch (err) { toast(err.message, 'error'); } }} className="grid grid-cols-2 gap-gutter-md">
            <div className="col-span-2"><PersonPicker id="nd-b" label="Client (buying)" role="any" value={create.buyerId} onChange={(v) => setCreate({ ...create, buyerId: v })} /></div>
            <div className="col-span-2"><PersonPicker id="nd-p" label="Supplier" role="any" value={create.providerId} onChange={(v) => setCreate({ ...create, providerId: v })} /></div>
            <div className="col-span-2"><Field label="Title" htmlFor="nd-t"><input id="nd-t" required value={create.title} onChange={(e) => setCreate({ ...create, title: e.target.value })} className="jt-input" /></Field></div>
            <div className="col-span-2"><Field label="What's included" htmlFor="nd-s"><textarea id="nd-s" rows={3} value={create.summary} onChange={(e) => setCreate({ ...create, summary: e.target.value })} className="jt-input" /></Field></div>
            <Field label="Category" htmlFor="nd-c"><select id="nd-c" value={create.category} onChange={(e) => setCreate({ ...create, category: e.target.value })} className="jt-input">{SOURCING_CATEGORIES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
            <Field label="Supplier's price (₹)" htmlFor="nd-pp"><input id="nd-pp" required value={create.providerPriceText} onChange={(e) => setCreate({ ...create, providerPriceText: e.target.value })} className="jt-input" /></Field>
            <Field label="Market price (₹)" htmlFor="nd-m"><input id="nd-m" value={create.marketText} onChange={(e) => setCreate({ ...create, marketText: e.target.value })} className="jt-input" /></Field>
            <Field label="Timeline" htmlFor="nd-tl"><input id="nd-tl" value={create.timelineText} onChange={(e) => setCreate({ ...create, timelineText: e.target.value })} className="jt-input" /></Field>
            <div className="col-span-2 flex justify-end gap-gutter-sm"><button type="button" onClick={() => setCreate(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Draft Deal</button></div>
          </form>
        )}
      </Modal>
    </section>
  );
}

// ───────── Engineers (R14.6) ─────────

export function EngineersPanel() {
  const toast = useToast();
  const [filter, setFilter] = useState('open');
  const { data, error, reload } = useList(adminEngineerRequests, filter);
  const [edit, setEdit] = useState(null);
  async function save(e) {
    e.preventDefault();
    try { await teamUpdateEngineerRequest(edit.id, edit.body); toast('Updated. The business is emailed.'); setEdit(null); reload(); } catch (err) { toast(err.message, 'error'); }
  }
  const toLocal = (iso) => (iso ? new Date(new Date(iso).getTime() + 5.5 * 3600e3).toISOString().slice(0, 16) : '');
  return (
    <section className="jt-section-card">
      <Heading title="Engineer visits" text="Businesses ask for a qualified Jaipur Technology engineer. Book one, then record the visit report, which the business keeps.">
        <Segmented value={filter} onChange={setFilter} options={[['open', 'Open'], ['requested', 'To book'], ['all', 'All']]} />
      </Heading>
      <FormError error={error} />
      {data && data.length === 0 && <Empty>Nothing here.</Empty>}
      <ShowMore items={data || []} resetKey={filter} label="visits">{(visible) => (
        <ul className="flex flex-col divide-y divide-light-outline-variant">
          {visible.map((r) => (
            <li key={r.id} className="py-gutter-md flex flex-col md:flex-row md:items-center justify-between gap-gutter-sm">
              <div className="flex flex-col gap-gutter-xs min-w-0">
                <span className="flex flex-wrap items-center gap-gutter-xs"><span className="font-mono text-label-sm text-light-on-surface-variant">{r.ref}</span><StatusBadge status={r.status} /><span className="font-label text-label-sm text-light-tertiary">{PURPOSE[r.purpose]} · {r.city}</span>{r.dealRef && <span className="font-label text-label-sm">for {r.dealRef}</span>}</span>
                <span className="font-body text-body-md">{r.details}</span>
                <span className="font-body text-body-sm text-light-on-surface-variant">{r.requester.business}{r.siteAddress ? ` · ${r.siteAddress}` : ''}{r.preferredOn ? ` · prefers ${formatDate(r.preferredOn)}` : ''}{r.visitAt ? ` · visit ${formatDateTime(r.visitAt)} by ${r.engineer?.name}` : ''}</span>
              </div>
              {['requested', 'scheduled', 'visited'].includes(r.status) && (
                <button type="button" onClick={() => setEdit({ id: r.id, r, body: { status: r.status === 'requested' ? 'scheduled' : r.status === 'scheduled' ? 'visited' : 'closed', engineerId: r.engineerId, visitAt: toLocal(r.visitAt), report: r.report, feeText: r.feeText } })} className="jt-btn-primary shrink-0">
                  {r.status === 'requested' ? 'Book' : r.status === 'scheduled' ? 'Write Report' : 'Close'}
                </button>
              )}
            </li>
          ))}
        </ul>
      )}</ShowMore>
      <Modal open={!!edit} title={edit ? `${edit.r.ref} · ${PURPOSE[edit.r.purpose]}` : ''} onClose={() => setEdit(null)}>
        {edit && (
          <form onSubmit={save} className="flex flex-col gap-gutter-md">
            <Field label="Status" htmlFor="eg-s"><select id="eg-s" value={edit.body.status} onChange={(e) => setEdit({ ...edit, body: { ...edit.body, status: e.target.value } })} className="jt-input">{['scheduled', 'visited', 'closed', 'cancelled'].map((s) => <option key={s} value={s}>{s}</option>)}</select></Field>
            {['scheduled'].includes(edit.body.status) && <>
              <PersonPicker id="eg-e" label="Engineer" role="team" value={edit.body.engineerId} onChange={(v) => setEdit({ ...edit, body: { ...edit.body, engineerId: v } })} />
              <Field label="Visit (IST)" htmlFor="eg-t"><input id="eg-t" type="datetime-local" required value={edit.body.visitAt} onChange={(e) => setEdit({ ...edit, body: { ...edit.body, visitAt: e.target.value } })} className="jt-input" /></Field>
              <Field label="Visit fee shown to the business (optional)" htmlFor="eg-f"><input id="eg-f" maxLength={80} value={edit.body.feeText} onChange={(e) => setEdit({ ...edit, body: { ...edit.body, feeText: e.target.value } })} className="jt-input" placeholder="₹1,500 + GST" /></Field>
            </>}
            {['visited', 'closed'].includes(edit.body.status) && <Field label="Visit report" htmlFor="eg-r"><textarea id="eg-r" rows={5} value={edit.body.report} onChange={(e) => setEdit({ ...edit, body: { ...edit.body, report: e.target.value } })} className="jt-input" /></Field>}
            <div className="flex justify-end gap-gutter-sm"><button type="button" onClick={() => setEdit(null)} className="jt-btn-secondary">Cancel</button>
              <button type="submit" onClick={() => { if (edit.body.visitAt && !edit.body.visitAt.endsWith('+05:30')) edit.body.visitAt = `${edit.body.visitAt}:00+05:30`; }} className="jt-btn-primary">Save</button></div>
          </form>
        )}
      </Modal>
    </section>
  );
}

// ───────── Partner catalog and resale orders (R15) ─────────

const EMPTY_ITEM = { title: '', kind: 'software', category: '', summary: '', details: '', partnerPriceText: '', priceUnit: 'one_time', suggestedPriceText: '', minQty: 1, active: true };

export function CatalogPanel() {
  const toast = useToast();
  const [tab, setTab] = useState('orders');
  const { data: items, reload: reloadItems } = useList(partnerCatalog);
  const { data: orders, error, reload } = useList(adminResaleOrders, tab === 'all' ? 'all' : 'open');
  const [form, setForm] = useState(null);
  const [edit, setEdit] = useState(null);
  async function saveItem(e) { e.preventDefault(); try { await teamSaveCatalogItem(form); toast('Saved.'); setForm(null); reloadItems(); } catch (err) { toast(err.message, 'error'); } }
  async function saveOrder(e) { e.preventDefault(); try { await teamUpdateResaleOrder(edit.id, edit.body); toast('Updated.'); setEdit(null); reload(); } catch (err) { toast(err.message, 'error'); } }
  return (
    <section className="jt-section-card">
      <Heading title="Partner catalog and resale" text="Jaipur Technology's own products that Type 1 partners resell to their clients. Partners pay the partner price; who they sell to stays with them.">
        <div className="flex flex-wrap gap-gutter-sm items-center">
          <Segmented value={tab} onChange={setTab} options={[['orders', 'Orders to handle'], ['all', 'All orders'], ['items', 'Products']]} />
          <button type="button" onClick={() => setForm({ ...EMPTY_ITEM })} className="jt-btn-primary"><Icon name="add" />New Product</button>
        </div>
      </Heading>
      <FormError error={error} />
      {tab === 'items' && items && (
        <ShowMore items={items} label="products">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {visible.map((c) => (
              <li key={c.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                <span className="min-w-0"><span className="block font-label text-label-md">{c.title}{!c.active && ' (hidden)'}</span><span className="block font-body text-body-sm text-light-on-surface-variant">{c.ref} · {c.kind} · partner {rupees(c.partnerPriceRupees)} {PRICE_UNIT[c.priceUnit]}{c.suggestedPriceRupees ? ` · suggested ${rupees(c.suggestedPriceRupees)}` : ''}</span></span>
                <button type="button" onClick={() => setForm({ ...EMPTY_ITEM, ...c, partnerPriceText: String(c.partnerPriceRupees), suggestedPriceText: c.suggestedPriceRupees ? String(c.suggestedPriceRupees) : '' })} className="jt-btn-soft">Edit</button>
              </li>
            ))}
          </ul>
        )}</ShowMore>
      )}
      {tab !== 'items' && orders && (orders.length === 0 ? <Empty>No orders here.</Empty> : (
        <ShowMore items={orders} resetKey={tab} label="orders">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {visible.map((o) => (
              <li key={o.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                <span className="min-w-0"><span className="flex flex-wrap items-center gap-gutter-xs"><span className="font-mono text-label-sm text-light-on-surface-variant">{o.ref}</span><StatusBadge status={o.status} />{o.paidAt && <StatusBadge status="paid" />}</span>
                  <span className="block font-body text-body-md">{o.quantity} × {o.itemTitle}{o.months ? ` × ${o.months} months` : ''} · <b className="font-mono">{rupees(o.amountRupees)}</b></span>
                  <span className="block font-body text-body-sm text-light-on-surface-variant">{o.reseller.business} · {timeAgo(o.createdAt)}</span></span>
                {['placed', 'confirmed'].includes(o.status) || !o.paidAt ? <button type="button" onClick={() => setEdit({ id: o.id, o, body: { status: o.status === 'placed' ? 'confirmed' : o.status === 'confirmed' ? 'fulfilled' : o.status, fulfilmentNote: o.fulfilmentNote, paid: !!o.paidAt } })} className="jt-btn-soft">Update</button> : null}
              </li>
            ))}
          </ul>
        )}</ShowMore>
      ))}
      <Modal open={!!form} title={form?.id ? 'Edit product' : 'New product'} onClose={() => setForm(null)}>
        {form && (
          <form onSubmit={saveItem} className="grid grid-cols-2 gap-gutter-md">
            <div className="col-span-2"><Field label="Name" htmlFor="pc-t"><input id="pc-t" required value={form.title} onChange={(e) => setForm({ ...form, title: e.target.value })} className="jt-input" /></Field></div>
            <Field label="Kind" htmlFor="pc-k"><select id="pc-k" value={form.kind} onChange={(e) => setForm({ ...form, kind: e.target.value })} className="jt-input">{['software', 'service', 'hardware', 'subscription'].map((k) => <option key={k} value={k}>{k}</option>)}</select></Field>
            <Field label="Category" htmlFor="pc-c"><input id="pc-c" value={form.category} onChange={(e) => setForm({ ...form, category: e.target.value })} className="jt-input" /></Field>
            <div className="col-span-2"><Field label="Summary" htmlFor="pc-s"><input id="pc-s" maxLength={400} value={form.summary} onChange={(e) => setForm({ ...form, summary: e.target.value })} className="jt-input" /></Field></div>
            <div className="col-span-2"><Field label="Details" htmlFor="pc-d"><textarea id="pc-d" rows={3} value={form.details} onChange={(e) => setForm({ ...form, details: e.target.value })} className="jt-input" /></Field></div>
            <Field label="Partner price (₹)" htmlFor="pc-p"><input id="pc-p" required value={form.partnerPriceText} onChange={(e) => setForm({ ...form, partnerPriceText: e.target.value })} className="jt-input" /></Field>
            <Field label="Priced" htmlFor="pc-u"><select id="pc-u" value={form.priceUnit} onChange={(e) => setForm({ ...form, priceUnit: e.target.value })} className="jt-input">{Object.entries(PRICE_UNIT).map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
            <Field label="Suggested resale price (₹)" htmlFor="pc-sp"><input id="pc-sp" value={form.suggestedPriceText} onChange={(e) => setForm({ ...form, suggestedPriceText: e.target.value })} className="jt-input" /></Field>
            <Field label="Minimum quantity" htmlFor="pc-m"><input id="pc-m" type="number" min="1" value={form.minQty} onChange={(e) => setForm({ ...form, minQty: e.target.value })} className="jt-input" /></Field>
            <label className="col-span-2 inline-flex items-center gap-gutter-xs font-body text-body-sm"><input type="checkbox" checked={form.active} onChange={(e) => setForm({ ...form, active: e.target.checked })} />Partners can see and order it</label>
            <div className="col-span-2 flex justify-end gap-gutter-sm"><button type="button" onClick={() => setForm(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Save</button></div>
          </form>
        )}
      </Modal>
      <Modal open={!!edit} title={edit ? `${edit.o.ref} · ${edit.o.reseller.business}` : ''} onClose={() => setEdit(null)}>
        {edit && (
          <form onSubmit={saveOrder} className="flex flex-col gap-gutter-md">
            <Field label="Status" htmlFor="ro-s"><select id="ro-s" value={edit.body.status} onChange={(e) => setEdit({ ...edit, body: { ...edit.body, status: e.target.value } })} className="jt-input">{['placed', 'confirmed', 'fulfilled', 'cancelled'].map((s) => <option key={s} value={s}>{s}</option>)}</select></Field>
            <Field label="Note to the partner (licence details, delivery)" htmlFor="ro-n"><textarea id="ro-n" rows={3} value={edit.body.fulfilmentNote} onChange={(e) => setEdit({ ...edit, body: { ...edit.body, fulfilmentNote: e.target.value } })} className="jt-input" /></Field>
            <label className="inline-flex items-center gap-gutter-xs font-body text-body-sm"><input type="checkbox" checked={edit.body.paid} onChange={(e) => setEdit({ ...edit, body: { ...edit.body, paid: e.target.checked } })} />Partner has paid</label>
            <div className="flex justify-end gap-gutter-sm"><button type="button" onClick={() => setEdit(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Save</button></div>
          </form>
        )}
      </Modal>
    </section>
  );
}

// ───────── Businesses (R11) ─────────

export function BusinessesPanel() {
  const toast = useToast();
  const { user } = useAuth();
  const [q, setQ] = useState('');
  const [list, setList] = useState(null);
  const [cfg, setCfg] = useState(null);
  const load = useCallback(() => adminBusinesses(q).then(setList).catch((e) => toast(e.message, 'error')), [q, toast]);
  useEffect(() => { const t = setTimeout(load, 250); return () => clearTimeout(t); }, [load]);
  useEffect(() => { b2bSettings().then(setCfg).catch(() => {}); }, []);
  async function setB(b, body) { try { await teamSetBusiness(b.userId, body); toast('Saved.'); load(); } catch (e) { toast(e.message, 'error'); } }
  return (
    <section className="jt-section-card">
      <Heading title="Businesses in the group" text="Every business's relationship with Jaipur Technology. Set tiers and the quality-verified mark. You see whether each free tool is in use, never what is inside it.">
        <input aria-label="Search businesses" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search name or city" className="jt-input w-60" />
      </Heading>
      {cfg && (
        <form onSubmit={async (e) => { e.preventDefault(); try { setCfg(await adminSaveB2bSettings(cfg)); toast('Saved.'); } catch (err) { toast(err.message, 'error'); } }} className="flex flex-wrap items-end gap-gutter-sm rounded-lg bg-light-surface-container-low p-gutter-md">
          <Field label="Default commission from clients (%)" htmlFor="cf-b"><input id="cf-b" disabled={user?.role !== 'superadmin'} type="number" min="0" max="50" step="0.5" value={cfg.buyerCommissionPct} onChange={(e) => setCfg({ ...cfg, buyerCommissionPct: e.target.value })} className="jt-input w-28" /></Field>
          <Field label="Default commission from suppliers (%)" htmlFor="cf-p"><input id="cf-p" disabled={user?.role !== 'superadmin'} type="number" min="0" max="50" step="0.5" value={cfg.providerCommissionPct} onChange={(e) => setCfg({ ...cfg, providerCommissionPct: e.target.value })} className="jt-input w-28" /></Field>
          <Field label="Free tools maintenance fee (₹ a month, 0 = free)" htmlFor="cf-f"><input id="cf-f" disabled={user?.role !== 'superadmin'} type="number" min="0" max="100000" value={cfg.toolsFeeRupees} onChange={(e) => setCfg({ ...cfg, toolsFeeRupees: e.target.value })} className="jt-input w-28" /></Field>
          {user?.role === 'superadmin' && <button type="submit" className="jt-btn-secondary">Save</button>}
        </form>
      )}
      {list && list.length === 0 && <Empty>No businesses found.</Empty>}
      <ShowMore items={list || []} resetKey={q} label="businesses">{(visible) => (
        <ul className="flex flex-col divide-y divide-light-outline-variant">
          {visible.map((b) => (
            <li key={b.userId} className="py-gutter-sm flex flex-col md:flex-row md:items-center justify-between gap-gutter-sm">
              <span className="min-w-0 flex flex-col gap-1">
                <a href={`/business/${b.slug}`} className="font-label text-label-md text-light-on-surface hover:underline">{b.name}{b.verified ? ' ✓' : ''}</a>
                <span className="font-body text-body-sm text-light-on-surface-variant">{b.kind === 'provider' ? 'Type 1' : 'Type 2'} · joined {formatDate(b.joinedOn)} · {b.metrics.dealsAsProvider + b.metrics.dealsAsBuyer} deals · tools: {['inventory', 'crm', 'hrm'].filter((t) => b.tools[t]).join(', ') || 'none'}</span>
                <GrowthBadges growth={b.growth} />
              </span>
              <span className="flex flex-wrap items-center gap-gutter-xs shrink-0">
                <select aria-label={`Tier for ${b.name}`} value={b.tier} onChange={(e) => setB(b, { tier: e.target.value })} className="jt-input w-40"><option value="member">Member</option><option value="growth">Growth partner</option><option value="strategic">Strategic partner</option></select>
                <button type="button" onClick={() => setB(b, { verified: !b.verified })} className={b.verified ? 'jt-btn-soft' : 'jt-btn-secondary'}>{b.verified ? 'Remove Verified' : 'Mark Verified'}</button>
              </span>
            </li>
          ))}
        </ul>
      )}</ShowMore>
    </section>
  );
}
