// Offering popups (v0.14, Rules R26). "View details" opens the offering on the same page. Its button follows what the
// Superadmin set: Enquiry closes the details and opens an enquiry already about this offering; Buy or Rent opens the
// purchase window straight away. Buying and renting are free for now: nothing is charged, the request reaches the
// Superadmin like an enquiry, and the offering is added to the member's dashboard at once.
import { useCallback, useEffect, useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import Icon from './Icon.jsx';
import { Modal } from './Drawer.jsx';
import { Field, FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import { PlanCards } from './OfferingPrices.jsx';
import { useAuth } from '../lib/auth.jsx';
import { submitEnquiry, submitLoan, submitOfferingOrder } from '../lib/db.js';
import { offeringPlans, providerLabel, SECTION_GROUPS } from '../lib/offerings.js';
import { DIVISIONS } from '../data/divisions.js';

const MODE_BUTTONS = { enquiry: [['enquiry', 'Send an Enquiry', 'send']], buy: [['buy', 'Buy', 'shopping_cart']], rent: [['rent', 'Rent', 'event_repeat']], buy_rent: [['buy', 'Buy', 'shopping_cart'], ['rent', 'Rent', 'event_repeat']] };
export const modeButtons = (item) => MODE_BUTTONS[item?.buyMode] || MODE_BUTTONS.enquiry;
const NOTES = {
  grow: ['What you need', 'Your plant or business, the scope and when you need it.'],
  run: ['Quantity or plant requirement', 'For example 4 units for Sitapura Line 2.'],
  visibility: ['Target markets and channels', 'Industrial corridors, directories or search terms you want to be found for.'],
  finance: ['Purpose', 'For example 2 CNC machines for Line 4.'],
};

const canAct = (user) => !!user && ['customer', 'provider'].includes(user.role);
const waiting = (user) => user?.access?.memberStatus && user.access.memberStatus !== 'approved';

function NotABusiness() {
  const { user } = useAuth();
  const location = useLocation();
  if (user) {
    return <p className="rounded bg-light-surface-container-low p-gutter-md font-body text-body-sm text-light-on-surface-variant">Business accounts send enquiries and purchase requests. You are signed in as {user.role === 'partner' ? 'a partner bank officer' : 'the Jaipur Technology team'}.</p>;
  }
  return (
    <div className="flex flex-wrap gap-gutter-sm">
      <Link to="/login" state={{ from: location.pathname }} className="jt-btn-primary">Log In</Link>
      <Link to="/signup" className="jt-btn-secondary">Register</Link>
    </div>
  );
}

function Sent({ result, kind, onClose }) {
  const bought = kind === 'buy' || kind === 'rent';
  return (
    <div role="status" className="rounded-lg bg-light-secondary-container text-light-on-secondary-container p-gutter-md flex flex-col gap-gutter-sm animate-fade-up">
      <p className="flex items-center gap-gutter-sm font-label text-label-lg"><Icon name="task_alt" className="text-[22px]" />
        {bought ? (result.memberOfferingId ? 'Added to your dashboard' : kind === 'buy' ? 'Purchase request sent' : 'Rent request sent') : 'Enquiry sent'} · <span className="font-mono tabular-nums">#{result.ref}</span></p>
      <p className="font-body text-body-sm">{bought ? 'Nothing was charged. It is free for now.' : 'Jaipur Technology gets back to you.'} {bought && result.memberOfferingId ? 'You can open it from your dashboard.' : 'You can follow it in My Requests.'}</p>
      <div className="flex flex-wrap gap-gutter-sm">
        {bought && result.memberOfferingId
          ? <Link to={`/my/${result.memberOfferingId}`} className="jt-btn-primary">Open It</Link>
          : <Link to="/my-requests" className="jt-btn-secondary !bg-white">Open My Requests</Link>}
        <button type="button" onClick={onClose} className="font-label text-label-md underline">Close</button>
      </div>
    </div>
  );
}

// Plans for this business (a business sees only its own kind's prices)
function usePlans(item) {
  const [plans, setPlans] = useState(undefined);
  useEffect(() => { if (!item) return; setPlans(undefined); offeringPlans(item.id).then((p) => setPlans((p || []).filter((x) => x.active !== false))).catch(() => setPlans([])); }, [item]);
  return plans;
}

function Details({ pillar, item, onAction }) {
  const { user } = useAuth();
  const plans = usePlans(item);
  const det = item.details || {};
  const group = Object.fromEntries(SECTION_GROUPS[pillar] || [])[item.group];
  const team = user && !canAct(user);
  return (
    <>
      <div className="flex items-start gap-gutter-md">
        <span className="w-12 h-12 rounded-full bg-light-surface-container-low flex items-center justify-center shrink-0"><Icon name={item.icon} className="text-[26px] text-light-primary" /></span>
        <div className="flex flex-col gap-0.5 min-w-0">
          <span className="font-mono text-label-sm text-light-on-surface-variant">{DIVISIONS[pillar].section.toUpperCase()}{group ? ` · ${group.toUpperCase()}` : ''}{item.tag ? ` · ${item.tag}` : ''}</span>
          <p className="font-label text-label-md text-light-primary">by {providerLabel(item.providerName)}</p>
        </div>
      </div>
      {item.body && <p className="font-body text-body-lg text-light-on-surface text-pretty">{item.body}</p>}
      {det.intro && <p className="font-body text-body-md text-light-on-surface-variant whitespace-pre-line">{det.intro}</p>}
      {det.steps?.length > 0 && (
        <div className="flex flex-col gap-gutter-xs">
          <h3 className="font-title text-title-md text-light-on-surface">How it runs</h3>
          <ol className="flex flex-col gap-gutter-xs">
            {det.steps.map((s, i) => <li key={i} className="flex gap-gutter-sm font-body text-body-md"><span className="w-6 h-6 rounded-full bg-light-primary text-white font-label text-label-sm flex items-center justify-center shrink-0">{i + 1}</span>{s}</li>)}
          </ol>
        </div>
      )}
      {det.benefits?.length > 0 && (
        <div className="flex flex-col gap-gutter-xs">
          <h3 className="font-title text-title-md text-light-on-surface">What you get</h3>
          <ul className="flex flex-col gap-gutter-xs">{det.benefits.map((b) => <li key={b} className="flex items-start gap-gutter-sm font-body text-body-md"><Icon name="check_circle" className="text-[20px] text-success shrink-0" />{b}</li>)}</ul>
        </div>
      )}
      {plans?.length > 0 && !team && (item.buyMode || 'enquiry') === 'enquiry' && (
        <div className="flex flex-col gap-gutter-xs">
          <h3 className="font-title text-title-md text-light-on-surface">Plans and prices</h3>
          <PlanCards plans={plans} empty="" />
        </div>
      )}
      <div className="sticky bottom-0 -mx-gutter-lg sm:-mx-gutter-xl -mb-gutter-lg px-gutter-lg sm:px-gutter-xl py-gutter-md bg-light-surface-container-lowest border-t border-light-outline-variant flex flex-wrap gap-gutter-sm justify-end">
        {!canAct(user) ? <NotABusiness />
          : waiting(user) ? <p className="font-body text-body-sm text-light-on-surface-variant">You can send enquiries and requests once the Jaipur Technology team approves your account.</p>
            : (<>{item.buyMode && item.buyMode !== 'enquiry' && <span className="mr-auto self-center font-label text-label-md text-success flex items-center gap-1"><Icon name="redeem" className="text-[18px]" />Free for now</span>}{modeButtons(item).map(([k, label, icon], i) => (
              <button key={k} type="button" onClick={() => onAction(k)} className={i === 0 ? 'jt-btn-primary' : 'jt-btn-secondary'}><Icon name={icon} />{label}</button>
            ))}</>)}
      </div>
    </>
  );
}

function EnquiryForm({ pillar, item, onSent }) {
  const { user } = useAuth();
  const [f, setF] = useState({ company: user?.company || '', email: user?.email || '', notes: '', amount: '' });
  const [error, setError] = useState(''); const [busy, setBusy] = useState(false);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  async function submit(e) {
    e.preventDefault(); setError(''); setBusy(true);
    try { onSent(await submitEnquiry({ pillar, item: item.title, company: f.company, contactEmail: f.email, notes: f.notes, amountText: f.amount }), 'enquiry'); }
    catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  return (
    <form onSubmit={submit} className="flex flex-col gap-gutter-md" noValidate>
      <p className="font-body text-body-md text-light-on-surface-variant">About <b className="text-light-on-surface">{item.title}</b>, by {providerLabel(item.providerName)}. It goes to the Jaipur Technology team.</p>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
        <Field label="Company Name" htmlFor="eq-company"><input id="eq-company" required value={f.company} onChange={set('company')} className="jt-input" /></Field>
        <Field label="Work Email" htmlFor="eq-email"><input id="eq-email" type="email" value={f.email} onChange={set('email')} className="jt-input" /></Field>
      </div>
      {pillar === 'finance' && <Field label="Amount (optional)" htmlFor="eq-amount" hint="For example ₹1.5 Cr or 85 Lakh"><input id="eq-amount" maxLength={40} value={f.amount} onChange={set('amount')} className="jt-input" /></Field>}
      <Field label={NOTES[pillar][0]} htmlFor="eq-notes" hint={NOTES[pillar][1]}><textarea id="eq-notes" rows={4} maxLength={2000} value={f.notes} onChange={set('notes')} className="jt-input" /></Field>
      <FormError error={error} />
      <button type="submit" disabled={busy} className="jt-btn-primary self-end"><span>{busy ? 'Sending…' : 'Send Enquiry'}</span><Icon name="send" /></button>
    </form>
  );
}

function OrderForm({ pillar, item, kind, onSent, onEnquire }) {
  const { user } = useAuth();
  const plans = usePlans(item);
  const [f, setF] = useState({ planId: '', quantity: '1', company: user?.company || '', email: user?.email || '', notes: '' });
  const [error, setError] = useState(''); const [notReady, setNotReady] = useState(false); const [busy, setBusy] = useState(false);
  useEffect(() => { if (plans?.length && !f.planId) setF((x) => ({ ...x, planId: plans[0].id })); }, [plans]); // eslint-disable-line react-hooks/exhaustive-deps
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  async function submit(e) {
    e.preventDefault(); setError(''); setBusy(true);
    try {
      onSent(await submitOfferingOrder({ pillar, item: item.title, kind, planId: f.planId || null, quantity: f.quantity, company: f.company, contactEmail: f.email, notes: f.notes }), kind);
    } catch (err) {
      if (err.code === 'PGRST202' || /submit_offering_order|schema cache|could not find/i.test(err.message)) setNotReady(true);
      else setError(err.message);
    } finally { setBusy(false); }
  }
  if (notReady) {
    return (
      <div className="flex flex-col gap-gutter-sm">
        <p className="font-body text-body-md text-light-on-surface">Buying and renting open after Jaipur Technology’s next update. You can send an enquiry about {item.title} now.</p>
        <button type="button" onClick={onEnquire} className="jt-btn-primary self-start"><Icon name="send" />Send an Enquiry</button>
      </div>
    );
  }
  return (
    <form onSubmit={submit} className="flex flex-col gap-gutter-md" noValidate>
      <p className="font-body text-body-md text-light-on-surface-variant"><b className="text-light-on-surface">{item.title}</b>, by {providerLabel(item.providerName)}.</p>
      {plans === undefined ? <p className="font-body text-body-sm text-light-on-surface-variant">Loading plans…</p>
        : plans.length > 0 ? (
          <Field label="Plan" htmlFor="od-plan">
            <select id="od-plan" value={f.planId} onChange={set('planId')} className="jt-input">
              {plans.map((p) => <option key={p.id} value={p.id}>{p.planName}</option>)}
            </select>
          </Field>
        ) : null}
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-gutter-md">
        <Field label="Quantity" htmlFor="od-qty"><input id="od-qty" type="number" min="1" max="100000" value={f.quantity} onChange={set('quantity')} className="jt-input" /></Field>
        <div className="sm:col-span-2"><Field label="Company Name" htmlFor="od-company"><input id="od-company" required value={f.company} onChange={set('company')} className="jt-input" /></Field></div>
      </div>
      <Field label="Work Email" htmlFor="od-email"><input id="od-email" type="email" value={f.email} onChange={set('email')} className="jt-input" /></Field>
      <Field label="Notes (optional)" htmlFor="od-notes" hint={kind === 'rent' ? 'For how long, and where it should go.' : 'Delivery place, timing or anything else.'}><textarea id="od-notes" rows={3} maxLength={2000} value={f.notes} onChange={set('notes')} className="jt-input" /></Field>
      <p className="rounded-lg bg-light-surface-container-low p-gutter-md font-body text-body-md text-light-on-surface flex gap-gutter-xs"><Icon name="redeem" className="text-[20px] text-success shrink-0" />Free for now. Nothing is charged, and it is added to your dashboard straight away.</p>
      <FormError error={error} />
      <button type="submit" disabled={busy} className="jt-btn-primary self-end"><span>{busy ? 'Please wait…' : kind === 'rent' ? 'Rent It Free' : 'Get It Free'}</span><Icon name={kind === 'rent' ? 'event_repeat' : 'shopping_cart'} /></button>
    </form>
  );
}

// One hook for a page: open(item) shows its details; the action buttons move to the next popup
export function useOfferingDialogs(pillar, { onDone } = {}) {
  const toast = useToast();
  const [view, setView] = useState(null); // { item, step: details|enquiry|buy|rent, result }
  const open = useCallback((item, step = 'details') => setView({ item, step }), []);
  const close = useCallback(() => setView(null), []);
  const onSent = (result, kind) => { setView((v) => ({ ...v, result, sentKind: kind })); toast(kind === 'enquiry' ? `Enquiry #${result.ref} sent.` : `${view?.item?.title || 'It'} is added to your dashboard.`); onDone?.(result, kind); };
  const title = !view ? '' : view.step === 'details' ? view.item.title : view.step === 'enquiry' ? `Enquiry: ${view.item.title}` : `${view.step === 'buy' ? 'Buy' : 'Rent'}: ${view.item.title}`;
  const dialogs = (
    <Modal open={!!view} title={title} onClose={close} wide>
      {view && (view.result ? <Sent result={view.result} kind={view.sentKind} onClose={close} />
        : view.step === 'details' ? <Details pillar={pillar} item={view.item} onAction={(k) => setView({ item: view.item, step: k })} />
          : view.step === 'enquiry' ? <EnquiryForm pillar={pillar} item={view.item} onSent={onSent} />
            : <OrderForm pillar={pillar} item={view.item} kind={view.step} onSent={onSent} onEnquire={() => setView({ item: view.item, step: 'enquiry' })} />)}
    </Modal>
  );
  return { open, dialogs };
}

// Finance: an offer from a bank, NBFC or insurer, asked about in a popup
export function useLoanDialog() {
  const { user } = useAuth();
  const toast = useToast();
  const [offer, setOffer] = useState(null);
  const [f, setF] = useState({ amount: '', company: '', purpose: '' });
  const [error, setError] = useState(''); const [busy, setBusy] = useState(false); const [result, setResult] = useState(null);
  const open = useCallback((o) => { setOffer(o); setResult(null); setError(''); setF({ amount: '', company: user?.company || '', purpose: '' }); }, [user]);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  async function submit(e) {
    e.preventDefault(); setError(''); setBusy(true);
    try { const r = await submitLoan({ offerId: offer.id, amountText: f.amount, company: f.company, purpose: f.purpose }); setResult(r); toast(`Enquiry #${r.ref} sent.`); }
    catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  return {
    open,
    dialogs: (
      <Modal open={!!offer} title={offer ? `Enquiry: ${offer.title}` : ''} onClose={() => setOffer(null)} wide>
        {offer && (result ? <Sent result={result} kind="loan" onClose={() => setOffer(null)} />
          : !canAct(user) ? <NotABusiness />
            : (
              <form onSubmit={submit} className="flex flex-col gap-gutter-md" noValidate>
                <p className="font-body text-body-md text-light-on-surface-variant">{offer.bank.name} · {offer.rate}{offer.cap ? ` · ${offer.cap}` : ''}. Jaipur Technology checks it and sends it to the bank. This is an enquiry, not a loan application.</p>
                <Field label="Required Amount" htmlFor="ln-amount" hint="For example ₹1.5 Cr, 85 Lakh or 2,50,00,000"><input id="ln-amount" required maxLength={40} value={f.amount} onChange={set('amount')} className="jt-input" /></Field>
                <Field label="Company Name" htmlFor="ln-company"><input id="ln-company" required value={f.company} onChange={set('company')} className="jt-input" /></Field>
                <Field label="Purpose (optional)" htmlFor="ln-purpose"><textarea id="ln-purpose" rows={3} maxLength={1000} value={f.purpose} onChange={set('purpose')} className="jt-input" /></Field>
                <FormError error={error} />
                <button type="submit" disabled={busy} className="jt-btn-primary self-end"><span>{busy ? 'Sending…' : 'Send Enquiry'}</span><Icon name="send" /></button>
              </form>
            ))}
      </Modal>
    ),
  };
}
