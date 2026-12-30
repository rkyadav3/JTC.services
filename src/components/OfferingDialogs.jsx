// Offering popups (v0.14.2, Rules R26, R27). A card has View details and one main button: Buy (or Rent) when the
// Superadmin lets members buy it, otherwise Send an Enquiry. Buy opens a confirm window with the plan, quantity, rental
// period and price breakdown; only Confirm makes the order, and it keeps an order summary. Free for now: ₹0 today.
import { useCallback, useEffect, useRef, useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import Icon from './Icon.jsx';
import { Modal } from './Drawer.jsx';
import { Field, FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { offeringQuote, submitEnquiry, submitLoan, submitOfferingOrder } from '../lib/db.js';
import { PriceBreakdown } from './OrderSummary.jsx';
import { SampleReport } from './ForgeService.jsx';
import { SECTION_GROUPS } from '../lib/offerings.js';
import { DIVISIONS } from '../data/divisions.js';
import { useCart } from '../lib/cart.jsx';
import { mediaUrl } from '../lib/media.js';

// The main action of an offering: buy or rent when the Superadmin allows it, otherwise an enquiry
export const mainAction = (item) => (item?.buyMode === 'rent' ? ['rent', 'Rent', 'event_repeat'] : ['buy', 'buy_rent'].includes(item?.buyMode) ? ['buy', 'Buy', 'shopping_cart'] : ['enquiry', 'Send an Enquiry', 'send']);
export const canBuy = (item) => ['buy', 'rent', 'buy_rent'].includes(item?.buyMode);
const NOTES = {
  grow: ['What you need', 'Your plant or business, the scope and when you need it.'],
  run: ['Quantity or plant requirement', 'For example 4 units for Sitapura Line 2.'],
  visibility: ['Target markets and channels', 'Industrial corridors, directories or search terms you want to be found for.'],
  finance: ['Purpose', 'For example 2 CNC machines for Line 4.'],
};

const canAct = (user) => !!user && ['customer', 'provider'].includes(user.role);
const waiting = (user) => user?.access?.memberStatus && user.access.memberStatus !== 'approved';

// A demo video link the Superadmin added: YouTube and Vimeo play inside the popup, a video file plays as is
export function videoEmbed(url) {
  const u = String(url || '').trim();
  if (!/^https:\/\//.test(u)) return null;
  let m = u.match(/^https:\/\/(?:www\.|m\.)?youtube\.com\/(?:watch\?(?:.*&)?v=|shorts\/|embed\/)([A-Za-z0-9_-]{6,20})/) || u.match(/^https:\/\/youtu\.be\/([A-Za-z0-9_-]{6,20})/);
  if (m) return { kind: 'frame', src: `https://www.youtube-nocookie.com/embed/${m[1]}` };
  m = u.match(/^https:\/\/(?:www\.)?vimeo\.com\/(\d{4,12})/);
  if (m) return { kind: 'frame', src: `https://player.vimeo.com/video/${m[1]}` };
  if (/\.(mp4|webm)(\?.*)?$/i.test(u)) return { kind: 'file', src: u };
  return { kind: 'link', src: u };
}
function Video({ url, title }) {
  const v = videoEmbed(url);
  if (!v) return null;
  if (v.kind === 'link') return <a href={v.src} target="_blank" rel="noopener noreferrer" className="jt-btn-secondary self-start"><Icon name="play_circle" />Watch the demo video</a>;
  return (
    <div className="rounded-lg overflow-hidden bg-black aspect-video shrink-0">
      {v.kind === 'frame'
        ? <iframe src={v.src} title={`${title}: demo video`} className="w-full h-full" allow="accelerometer; encrypted-media; picture-in-picture; fullscreen" allowFullScreen loading="lazy" />
        : <video src={v.src} controls preload="metadata" className="w-full h-full"><track kind="captions" /></video>}
    </div>
  );
}

// The application's pictures (R32): a row to swipe through; a tap opens a picture large
function Pictures({ paths, title }) {
  const [big, setBig] = useState(null);
  return (
    <Section icon="photo_library" title="Pictures">
      <ul className="flex gap-gutter-sm overflow-x-auto snap-x snap-mandatory pb-1 -mx-1 px-1">
        {paths.map((p, i) => (
          <li key={p} className="snap-start shrink-0 w-[78%] sm:w-[46%]">
            <button type="button" onClick={() => setBig(i)} className="block w-full rounded-md overflow-hidden border border-light-outline-variant" aria-label={`Open picture ${i + 1} of ${paths.length}`}>
              <img src={mediaUrl(p)} alt={`${title}, picture ${i + 1}`} loading="lazy" className="w-full aspect-video object-cover" />
            </button>
          </li>
        ))}
      </ul>
      {big !== null && (
        <div role="group" aria-label={`Picture ${big + 1} of ${paths.length}`} className="flex flex-col gap-gutter-xs">
          <img src={mediaUrl(paths[big])} alt={`${title}, picture ${big + 1}`} className="w-full rounded-md border border-light-outline-variant" />
          <div className="flex items-center justify-between">
            <button type="button" disabled={big === 0} onClick={() => setBig(big - 1)} className="jt-btn-secondary"><Icon name="arrow_back" />Previous</button>
            <button type="button" onClick={() => setBig(null)} className="font-label text-label-md text-light-primary hover:underline">Close</button>
            <button type="button" disabled={big === paths.length - 1} onClick={() => setBig(big + 1)} className="jt-btn-secondary">Next<Icon name="arrow_forward" /></button>
          </div>
        </div>
      )}
    </Section>
  );
}

function NotABusiness() {
  const { user } = useAuth();
  const location = useLocation();
  if (user) return <p className="font-body text-body-sm text-light-on-surface-variant">Business accounts buy and send enquiries. You are signed in as {user.role === 'partner' ? 'a partner bank officer' : 'the Jaipur Technology team'}.</p>;
  return (
    <>
      <Link to="/signup" className="jt-btn-secondary">Register</Link>
      <Link to="/login" state={{ from: location.pathname }} className="jt-btn-primary">Log In</Link>
    </>
  );
}

function Section({ icon, title, children }) {
  return (
    <section className="flex flex-col gap-gutter-xs">
      <h3 className="font-title text-title-md text-light-on-surface flex items-center gap-gutter-xs"><Icon name={icon} className="text-[20px] text-light-primary" />{title}</h3>
      {children}
    </section>
  );
}

function Details({ pillar, item }) {
  const det = item.details || {};
  const group = Object.fromEntries(SECTION_GROUPS[pillar] || [])[item.group];
  return (
    <>
      <div className="rounded-lg bg-light-surface-container-low p-gutter-lg flex items-start gap-gutter-md shrink-0">
        <span className="w-14 h-14 rounded-full bg-light-surface-container-lowest flex items-center justify-center shrink-0 soft-card-shadow"><Icon name={item.icon} className="text-[30px] text-light-primary" /></span>
        <div className="flex flex-col gap-1 min-w-0">
          <span className="font-label text-label-sm text-light-on-surface-variant">{DIVISIONS[pillar].section}{group ? ` · ${group}` : ''}</span>
          {item.body && <p className="font-body text-body-md text-light-on-surface text-pretty">{item.body}</p>}
        </div>
      </div>
      {det.videoFile ? (
        <div className="rounded-lg overflow-hidden bg-black aspect-video shrink-0"><video src={mediaUrl(det.videoFile)} controls preload="metadata" playsInline className="w-full h-full" aria-label={`${item.title}: working video`}><track kind="captions" /></video></div>
      ) : det.video && <Video url={det.video} title={item.title} />}
      {det.images?.length > 0 && <Pictures paths={det.images} title={item.title} />}
      {det.intro && <Section icon="lightbulb" title="Why it helps your business"><p className="font-body text-body-md text-light-on-surface-variant whitespace-pre-line text-pretty">{det.intro}</p></Section>}
      {det.steps?.length > 0 && (
        <Section icon="route" title="How it works">
          <ol className="flex flex-col gap-gutter-sm">
            {det.steps.map((s, i) => <li key={i} className="flex gap-gutter-sm font-body text-body-md text-light-on-surface"><span className="w-6 h-6 rounded-full bg-light-primary text-white font-label text-label-sm flex items-center justify-center shrink-0">{i + 1}</span><span className="pt-0.5">{s}</span></li>)}
          </ol>
        </Section>
      )}
      {det.benefits?.length > 0 && (
        <Section icon="verified" title="What you get">
          <ul className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-xs">{det.benefits.map((b) => <li key={b} className="flex items-start gap-gutter-xs font-body text-body-md"><Icon name="check_circle" className="text-[20px] text-success shrink-0" />{b}</li>)}</ul>
        </Section>
      )}
      {item.serviceReports && (
        <Section icon="monitoring" title="What you’ll see here">
          <p className="font-body text-body-md text-light-on-surface-variant">Each machine’s health in plain words, its readings over time against its limits, what needs attention, and its alerts. Every number has an “i” that explains it.</p>
          <SampleReport />
        </Section>
      )}
      {!det.intro && !det.steps?.length && !det.benefits?.length && !det.video && !det.videoFile && !det.images?.length && (
        <p className="font-body text-body-sm text-light-on-surface-variant">Send an enquiry and Jaipur Technology tells you more about it.</p>
      )}
    </>
  );
}

function EnquiryForm({ pillar, item, f, setF }) {
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  return (
    <div className="flex flex-col gap-gutter-md">
      <p className="font-body text-body-md text-light-on-surface-variant">About <b className="text-light-on-surface">{item.title}</b>. It goes to the Jaipur Technology team.</p>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
        <Field label="Company Name" htmlFor="eq-company"><input id="eq-company" required value={f.company} onChange={set('company')} className="jt-input" /></Field>
        <Field label="Work Email" htmlFor="eq-email"><input id="eq-email" type="email" value={f.email} onChange={set('email')} className="jt-input" /></Field>
      </div>
      {pillar === 'finance' && <Field label="Amount (optional)" htmlFor="eq-amount" hint="For example ₹1.5 Cr or 85 Lakh"><input id="eq-amount" maxLength={40} value={f.amount} onChange={set('amount')} className="jt-input" /></Field>}
      <Field label={NOTES[pillar][0]} htmlFor="eq-notes" hint={NOTES[pillar][1]}><textarea id="eq-notes" rows={4} maxLength={2000} value={f.notes} onChange={set('notes')} className="jt-input" /></Field>
    </div>
  );
}

function Done({ icon, title, text, children }) {
  return (
    <div role="status" className="flex flex-col gap-gutter-sm items-start">
      <Icon name={icon} className="text-[40px] text-success" />
      <p className="font-title text-title-lg text-light-on-surface">{title}</p>
      <p className="font-body text-body-md text-light-on-surface-variant">{text}</p>
      {children}
    </div>
  );
}

// One hook for a page: open(item) shows details, act(item) runs the card's main button
export function useOfferingDialogs(pillar, { onDone } = {}) {
  const { user } = useAuth();
  const toast = useToast();
  const cart = useCart();
  const [view, setView] = useState(null); // { item, step: details | enquiry | bought | sent, result }
  const [f, setF] = useState({ company: '', email: '', notes: '', amount: '' });
  const [error, setError] = useState(''); const [busy, setBusy] = useState(false);
  // After a purchase the page refreshes when the popup closes, so the popup is not taken away while it is open
  const viewRef = useRef(null); viewRef.current = view;
  const close = useCallback(() => { const v = viewRef.current; setView(null); setError(''); if (v?.step === 'bought') onDone?.(v.result, 'buy'); }, [onDone]);
  const open = useCallback((item) => { setError(''); setView({ item, step: 'details' }); }, []);
  const startEnquiry = useCallback((item) => { setError(''); setF({ company: user?.company || '', email: user?.email || '', notes: '', amount: '' }); setView({ item, step: 'enquiry' }); }, [user]);

  // Buy or Rent first opens the confirm window; nothing is ordered until Confirm
  const startBuy = useCallback((item, kind) => {
    setError(''); setView({ item, step: 'confirm', kind: kind || (item.buyMode === 'rent' ? 'rent' : 'buy'), planId: '', quantity: 1, months: 1, users: '', dataGb: '', q: null });
  }, []);
  const quoteKey = view?.step === 'confirm' ? `${view.item.title}|${view.kind}|${view.planId}|${view.quantity}|${view.months}|${view.users}|${view.dataGb}` : '';
  useEffect(() => {
    if (!quoteKey) return undefined;
    let alive = true;
    const v = viewRef.current;
    offeringQuote({ pillar, item: v.item.title, kind: v.kind, planId: v.planId, quantity: v.quantity, months: v.months, users: v.users, dataGb: v.dataGb })
      .then((q) => { if (!alive) return; setView((cur) => {
        if (cur?.step !== 'confirm') return cur;
        // A rental shorter than the plan allows moves up to the plan's minimum
        const min = q.breakdown?.minMonths; if (cur.kind === 'rent' && min && cur.months < min) return { ...cur, months: min, q };
        return { ...cur, q, planId: cur.planId || q.breakdown?.planId || '' };
      }); })
      .catch((err) => { if (alive) setError(/offering_quote|schema cache|could not find/i.test(err.message) ? 'Buying opens after Jaipur Technology’s next update. You can send an enquiry now.' : err.message); });
    return () => { alive = false; };
  }, [quoteKey, pillar]);

  async function confirm() {
    if (busy) return; // a second tap makes no second order
    const v = view; setError(''); setBusy(true);
    try {
      const r = await submitOfferingOrder({ pillar, item: v.item.title, kind: v.kind, planId: v.planId, quantity: v.quantity, months: v.kind === 'rent' ? v.months : undefined, users: v.q?.breakdown?.users, dataGb: v.q?.breakdown?.dataGb });
      setView({ item: v.item, step: 'bought', kind: v.kind, result: r }); toast(`Order #${r.ref} confirmed.`); cart.refresh?.();
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }

  // The card's main button
  const act = useCallback((item) => {
    if (!canAct(user) || waiting(user)) { open(item); return; }
    const [k] = mainAction(item);
    if (k === 'enquiry') startEnquiry(item); else startBuy(item, k);
  }, [user, open, startEnquiry, startBuy]);

  async function sendEnquiry() {
    setError(''); setBusy(true);
    try { const r = await submitEnquiry({ pillar, item: view.item.title, company: f.company, contactEmail: f.email, notes: f.notes, amountText: f.amount }); setView({ ...view, step: 'sent', result: r }); toast(`Enquiry #${r.ref} sent.`); onDone?.(r, 'enquiry'); }
    catch (err) { setError(err.message); } finally { setBusy(false); }
  }

  let title = ''; let body = null; let footer = null;
  if (view) {
    const it = view.item;
    if (view.step === 'details') {
      title = it.title;
      body = <><Details pillar={pillar} item={it} /><FormError error={error} /></>;
      footer = !canAct(user) ? <NotABusiness />
        : waiting(user) ? <p className="font-body text-body-sm text-light-on-surface-variant">You can buy and send enquiries once the Jaipur Technology team approves your account.</p>
          : (
            <>
              <button type="button" onClick={() => startEnquiry(it)} className={canBuy(it) ? 'jt-btn-secondary' : 'jt-btn-primary'}><Icon name="send" />Send an Enquiry</button>
              {cart.enabled && canBuy(it) && !cart.owned(it.id) && (cart.inCart(it.id)
                ? <button type="button" onClick={() => { close(); cart.openCart(); }} className="jt-btn-secondary"><Icon name="shopping_cart_checkout" />View Cart</button>
                : <button type="button" onClick={() => cart.add({ ...it, pillar })} className="jt-btn-secondary"><Icon name="add_shopping_cart" />Add to Cart</button>)}
              {it.buyMode === 'buy_rent' && <button type="button" onClick={() => startBuy(it, 'rent')} className="jt-btn-secondary"><Icon name="event_repeat" />Rent</button>}
              {canBuy(it) && <button type="button" onClick={() => startBuy(it, it.buyMode === 'rent' ? 'rent' : 'buy')} className="jt-btn-primary"><Icon name={it.buyMode === 'rent' ? 'event_repeat' : 'shopping_cart'} />{it.buyMode === 'rent' ? 'Rent' : 'Buy'}</button>}
            </>
          );
    } else if (view.step === 'enquiry') {
      title = `Enquiry: ${it.title}`;
      body = <><EnquiryForm pillar={pillar} item={it} f={f} setF={setF} /><FormError error={error} /></>;
      footer = (
        <>
          <button type="button" onClick={() => setView({ item: it, step: 'details' })} className="jt-btn-secondary mr-auto"><Icon name="arrow_back" />Details</button>
          <button type="button" disabled={busy} onClick={sendEnquiry} className="jt-btn-primary"><span>{busy ? 'Sending…' : 'Send Enquiry'}</span><Icon name="send" /></button>
        </>
      );
    } else if (view.step === 'confirm') {
      const q = view.q; const rent = view.kind === 'rent'; const set = (k) => (e) => setView({ ...view, [k]: e.target.value });
      const min = q?.breakdown?.minMonths || 1;
      title = rent ? `Rent: ${it.title}` : `Buy: ${it.title}`;
      body = !q ? <><p className="font-body text-body-md text-light-on-surface-variant">Loading the price…</p><FormError error={error} /></> : (
        <>
          <div className="flex items-start gap-gutter-md">
            <span className="w-12 h-12 rounded-full bg-light-surface-container-low flex items-center justify-center shrink-0"><Icon name={it.icon} className="text-[26px] text-light-primary" /></span>
            <div className="flex flex-col gap-1 min-w-0"><p className="font-title text-title-md text-light-on-surface">{it.title}</p>{it.body && <p className="font-body text-body-sm text-light-on-surface-variant text-pretty">{it.body}</p>}</div>
          </div>
          {q.ownedId ? (
            <div role="status" className="rounded-lg border border-light-outline-variant bg-light-surface-container-low p-gutter-md flex flex-col gap-gutter-xs">
              <p className="font-title text-title-md text-light-on-surface flex items-center gap-gutter-xs"><Icon name="task_alt" className="text-[22px] text-success" />This is already on your account</p>
              <p className="font-body text-body-sm text-light-on-surface-variant">You don’t need to order it again. Open it from your dashboard.</p>
            </div>
          ) : (
            <>
              {q.includes?.length > 0 && (
                <div className="flex flex-col gap-gutter-xs">
                  <p className="font-label text-label-md text-light-on-surface">What’s included</p>
                  <ul className="grid grid-cols-1 sm:grid-cols-2 gap-x-gutter-md gap-y-1">{q.includes.map((x) => <li key={x} className="flex items-start gap-gutter-xs font-body text-body-sm"><Icon name="check" className="text-[18px] text-success shrink-0" />{x}</li>)}</ul>
                </div>
              )}
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-gutter-md">
                {q.plans.length > 1 && (
                  <Field label="Plan" htmlFor="ord-plan"><select id="ord-plan" value={view.planId} onChange={set('planId')} className="jt-input">{q.plans.map((pl) => <option key={pl.id} value={pl.id}>{pl.name}</option>)}</select></Field>
                )}
                <Field label="Quantity" htmlFor="ord-qty"><input id="ord-qty" type="number" inputMode="numeric" min={1} max={100000} value={view.quantity} onChange={(e) => setView({ ...view, quantity: Math.max(1, Math.min(100000, parseInt(e.target.value, 10) || 1)) })} className="jt-input" /></Field>
                {q.breakdown?.perUser != null && (
                  <Field label="Number of users" htmlFor="ord-users"><input id="ord-users" type="number" inputMode="numeric" min={1} max={100000} value={view.users === '' ? q.breakdown.users : view.users} onChange={(e) => setView({ ...view, users: Math.max(1, Math.min(100000, parseInt(e.target.value, 10) || 1)) })} className="jt-input" /></Field>
                )}
                {q.breakdown?.perGb != null && (
                  <Field label="Data (GB)" htmlFor="ord-gb"><input id="ord-gb" type="number" inputMode="numeric" min={0} max={1000000} value={view.dataGb === '' ? q.breakdown.dataGb : view.dataGb} onChange={(e) => setView({ ...view, dataGb: Math.max(0, Math.min(1000000, parseInt(e.target.value, 10) || 0)) })} className="jt-input" /></Field>
                )}
                {rent && (
                  <Field label="Rental period" htmlFor="ord-months"><select id="ord-months" value={view.months} onChange={(e) => setView({ ...view, months: Number(e.target.value) })} className="jt-input">
                    {[...new Set([min, 1, 3, 6, 12, 24])].filter((m) => m >= min).sort((a, b2) => a - b2).map((m) => <option key={m} value={m}>{m} month{m > 1 ? 's' : ''}</option>)}
                  </select></Field>
                )}
              </div>
              <div className="rounded-lg bg-light-surface-container-low p-gutter-md"><PriceBreakdown b={q.breakdown} kind={view.kind} quantity={view.quantity} months={rent ? view.months : null} /></div>
            </>
          )}
          <FormError error={error} />
        </>
      );
      footer = (
        <>
          <button type="button" onClick={close} className="jt-btn-secondary mr-auto">Cancel</button>
          {q && !q.ownedId && cart.enabled && <button type="button" disabled={busy} onClick={async () => { if (await cart.add({ ...it, pillar }, { kind: view.kind, planId: view.planId, quantity: view.quantity, months: view.months, users: q?.breakdown?.users, dataGb: q?.breakdown?.dataGb })) close(); }} className="jt-btn-secondary"><Icon name="add_shopping_cart" />Add to Cart</button>}
          {q?.ownedId ? <Link to={`/my/${q.ownedId}`} className="jt-btn-primary">Open It</Link>
            : <button type="button" disabled={busy || !q} onClick={confirm} className="jt-btn-primary"><Icon name="check" />{busy ? 'Confirming…' : rent ? 'Confirm Rent' : 'Confirm Purchase'}</button>}
        </>
      );
    } else if (view.step === 'bought') {
      title = it.title;
      body = <Done icon="task_alt" title={`Order #${view.result.ref} confirmed`} text={`${it.title} is on your account now. It is free for now, so nothing was charged. You can open the order summary any time from the item.`}><FormError error={error} /></Done>;
      footer = (
        <>
          <Link to={`/my/${view.result.memberOfferingId}/order`} className="jt-btn-secondary mr-auto"><Icon name="receipt_long" />Order Summary</Link>
          <Link to={`/my/${view.result.memberOfferingId}`} className="jt-btn-primary">Open It</Link>
        </>
      );
    } else {
      title = `Enquiry: ${it.title}`;
      body = <Done icon="mark_email_read" title={`Enquiry sent · #${view.result.ref}`} text="Jaipur Technology gets back to you. You can follow it in My Requests." />;
      footer = (
        <>
          <Link to="/my-requests" className="jt-btn-secondary mr-auto">My Requests</Link>
          <button type="button" onClick={close} className="jt-btn-primary">Done</button>
        </>
      );
    }
  }
  const dialogs = <Modal open={!!view} title={title} onClose={close} wide footer={footer}>{body}</Modal>;
  return { open, act, dialogs, busy };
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
  async function submit() {
    setError(''); setBusy(true);
    try { const r = await submitLoan({ offerId: offer.id, amountText: f.amount, company: f.company, purpose: f.purpose }); setResult(r); toast(`Enquiry #${r.ref} sent.`); }
    catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  const footer = !offer ? null : result
    ? <><Link to="/my-requests" className="jt-btn-secondary mr-auto">My Requests</Link><button type="button" onClick={() => setOffer(null)} className="jt-btn-primary">Done</button></>
    : !canAct(user) ? <NotABusiness />
      : <button type="button" disabled={busy} onClick={submit} className="jt-btn-primary"><span>{busy ? 'Sending…' : 'Send Enquiry'}</span><Icon name="send" /></button>;
  return {
    open,
    dialogs: (
      <Modal open={!!offer} title={offer ? `Enquiry: ${offer.title}` : ''} onClose={() => setOffer(null)} wide footer={footer}>
        {offer && (result
          ? <Done icon="mark_email_read" title={`Enquiry sent · #${result.ref}`} text={`Jaipur Technology checks it and sends it to ${offer.bank.name}. You can follow it in My Requests.`} />
          : canAct(user) && (
            <div className="flex flex-col gap-gutter-md">
              <p className="font-body text-body-md text-light-on-surface-variant">{offer.bank.name} · {offer.rate}{offer.cap ? ` · ${offer.cap}` : ''}. Jaipur Technology checks it and sends it to the bank. This is an enquiry, not a loan application.</p>
              <Field label="Required Amount" htmlFor="ln-amount" hint="For example ₹1.5 Cr, 85 Lakh or 2,50,00,000"><input id="ln-amount" required maxLength={40} value={f.amount} onChange={set('amount')} className="jt-input" /></Field>
              <Field label="Company Name" htmlFor="ln-company"><input id="ln-company" required value={f.company} onChange={set('company')} className="jt-input" /></Field>
              <Field label="Purpose (optional)" htmlFor="ln-purpose"><textarea id="ln-purpose" rows={3} maxLength={1000} value={f.purpose} onChange={set('purpose')} className="jt-input" /></Field>
              <FormError error={error} />
            </div>
          ))}
      </Modal>
    ),
  };
}
