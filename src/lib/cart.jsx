// The cart (v0.16, Rules R30). Members add offerings they can buy or rent, change the plan, quantity and rental period
// here, and confirm them together. Each item becomes its own order with its own summary, and the cart gets one cart
// order number with a combined summary. Buying is free for now: ₹0 today. Enquiry-only items never go in the cart.
import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { Modal } from '../components/Drawer.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { useToast } from '../components/Toast.jsx';
import { useAuth } from './auth.jsx';
import { cartCheckout, cartSet, myCart } from './db.js';
import { rupees } from './offerings.js';

const CartContext = createContext({ enabled: false });
export const useCart = () => useContext(CartContext);
const KIND = { buy: 'Buy', rent: 'Rent' };

export function CartProvider({ children }) {
  const { user } = useAuth();
  const toast = useToast();
  const member = !!user && ['customer', 'provider'].includes(user.role) && (!user.access?.memberStatus || user.access.memberStatus === 'approved');
  const [cart, setCart] = useState(null);
  // The cart shows only once it has loaded, so the page works as before until the database has the cart
  const enabled = member && !!cart;
  const [open, setOpen] = useState(false);
  const [orders, setOrders] = useState(0); // goes up after each cart order, so lists of what members have reload
  const refresh = useCallback(() => (member ? myCart().then(setCart).catch(() => {}) : Promise.resolve()), [member]);
  useEffect(() => { if (member) refresh(); else setCart(null); }, [member, user?.id]); // eslint-disable-line react-hooks/exhaustive-deps
  const set = useCallback(async (p) => { const c = await cartSet(p); setCart(c); return c; }, []);
  // Add from a card, the details popup or the confirm window; the item keeps its plan, quantity and months
  const add = useCallback(async (item, opts = {}) => {
    try {
      const kind = opts.kind || (item.buyMode === 'rent' ? 'rent' : 'buy');
      const c = await set({ pillar: item.pillar, item: item.title, kind, planId: opts.planId || undefined, quantity: opts.quantity, months: kind === 'rent' ? opts.months : undefined, users: opts.users, dataGb: opts.dataGb });
      toast(`${item.title} is in your cart (${c.count} item${c.count === 1 ? '' : 's'}).`);
      return true;
    } catch (e) { toast(e.message, 'error'); return false; }
  }, [set, toast]);
  const value = useMemo(() => ({
    enabled, cart, count: cart?.count || 0, refresh, set, add, openCart: () => setOpen(true), orders, ordered: () => setOrders((n) => n + 1),
    inCart: (id) => !!cart?.lines?.some((l) => String(l.itemId) === String(id)),
    owned: (id) => !!cart?.owned?.some((x) => String(x) === String(id)),
  }), [enabled, cart, refresh, set, add, orders]);
  return (
    <CartContext.Provider value={value}>
      {children}
      {enabled && <CartDialog open={open} onClose={() => setOpen(false)} />}
    </CartContext.Provider>
  );
}

// The header button: the cart and how many items are in it
export function CartButton() {
  const { enabled, count, openCart } = useCart();
  if (!enabled) return null;
  return (
    <button type="button" onClick={openCart} aria-label={`Cart, ${count} item${count === 1 ? '' : 's'}`}
      className="relative inline-flex items-center justify-center w-10 h-10 rounded-full bg-light-surface-container-low hover:bg-light-surface-container transition-colors duration-state-change">
      <Icon name="shopping_cart" className="text-[22px] text-light-on-surface" />
      {count > 0 && <span aria-hidden="true" className="absolute -top-1 -right-1 min-w-[18px] h-[18px] px-1 rounded-full bg-light-primary text-light-on-primary font-mono text-[10px] leading-[18px] text-center">{count > 99 ? '99+' : count}</span>}
    </button>
  );
}

function Money({ b }) {
  if (!b?.priceSet) return <span className="font-body text-body-sm text-light-on-surface-variant">Price not set yet</span>;
  return <span className="font-mono tabular-nums text-body-md text-light-on-surface">{rupees(b.total)}</span>;
}
const lineFacts = (l) => [KIND[l.kind], l.breakdown?.planName, `Qty ${l.quantity}`, l.kind === 'rent' && l.months ? `${l.months} month${l.months > 1 ? 's' : ''}` : null,
  l.breakdown?.perUser != null ? `${l.breakdown.users} users` : null, l.breakdown?.perGb != null ? `${l.breakdown.dataGb} GB` : null].filter(Boolean).join(' · ');

// One line of the cart, with its own plan, quantity and rental period
function Line({ l, busy, onSet, onRemove }) {
  const [qty, setQty] = useState(String(l.quantity));
  useEffect(() => setQty(String(l.quantity)), [l.quantity]);
  const b = l.breakdown || {};
  const [users, setUsers] = useState(String(b.users ?? '')); const [gb, setGb] = useState(String(b.dataGb ?? ''));
  useEffect(() => { setUsers(String(b.users ?? '')); setGb(String(b.dataGb ?? '')); }, [b.users, b.dataGb]);
  const saveNum = (v, key, min, max, was) => { const n = Math.max(min, Math.min(max, parseInt(v, 10) || min)); if (n !== was) onSet({ itemId: l.itemId, [key]: n }); return String(n); };
  const ready = l.state === 'ready';
  const min = l.breakdown?.minMonths || 1;
  const saveQty = () => { const n = Math.max(1, Math.min(100000, parseInt(qty, 10) || 1)); setQty(String(n)); if (n !== l.quantity) onSet({ itemId: l.itemId, quantity: n }); };
  return (
    <li className="py-gutter-md flex flex-col gap-gutter-sm border-b border-light-outline-variant last:border-b-0">
      <div className="flex items-start gap-gutter-sm">
        <span className="w-10 h-10 rounded-full bg-light-surface-container-low flex items-center justify-center shrink-0"><Icon name={l.icon} className="text-[22px] text-light-primary" /></span>
        <div className="flex flex-col flex-1 min-w-0">
          <p className="font-title text-title-md text-light-on-surface">{l.title}</p>
          <p className="font-body text-body-sm text-light-on-surface-variant">{ready ? KIND[l.kind] : l.note}</p>
        </div>
        <div className="flex flex-col items-end gap-1 shrink-0">
          {ready && <Money b={l.breakdown} />}
          <button type="button" disabled={busy} onClick={() => onRemove(l)} aria-label={`Remove ${l.title}`} className="inline-flex items-center gap-1 font-label text-label-md text-light-error hover:underline"><Icon name="delete" className="text-[18px]" />Remove</button>
        </div>
      </div>
      {ready ? (
        <div className="grid grid-cols-2 sm:grid-cols-3 gap-gutter-sm sm:pl-[52px]">
          {l.plans.length > 1 && (
            <Field label="Plan" htmlFor={`cart-plan-${l.itemId}`}><select id={`cart-plan-${l.itemId}`} disabled={busy} value={l.planId || ''} onChange={(e) => onSet({ itemId: l.itemId, planId: e.target.value })} className="jt-input">{l.plans.map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}</select></Field>
          )}
          <Field label="Quantity" htmlFor={`cart-qty-${l.itemId}`}>
            <input id={`cart-qty-${l.itemId}`} type="number" inputMode="numeric" min={1} max={100000} value={qty} disabled={busy}
              onChange={(e) => setQty(e.target.value)} onBlur={saveQty} onKeyDown={(e) => e.key === 'Enter' && saveQty()} className="jt-input" />
          </Field>
          {b.perUser != null && (
            <Field label="Users" htmlFor={`cart-users-${l.itemId}`}><input id={`cart-users-${l.itemId}`} type="number" inputMode="numeric" min={1} max={100000} value={users} disabled={busy}
              onChange={(e) => setUsers(e.target.value)} onBlur={() => setUsers(saveNum(users, 'users', 1, 100000, b.users))} onKeyDown={(e) => e.key === 'Enter' && setUsers(saveNum(users, 'users', 1, 100000, b.users))} className="jt-input" /></Field>
          )}
          {b.perGb != null && (
            <Field label="Data (GB)" htmlFor={`cart-gb-${l.itemId}`}><input id={`cart-gb-${l.itemId}`} type="number" inputMode="numeric" min={0} max={1000000} value={gb} disabled={busy}
              onChange={(e) => setGb(e.target.value)} onBlur={() => setGb(saveNum(gb, 'dataGb', 0, 1000000, b.dataGb))} onKeyDown={(e) => e.key === 'Enter' && setGb(saveNum(gb, 'dataGb', 0, 1000000, b.dataGb))} className="jt-input" /></Field>
          )}
          {l.kind === 'rent' && (
            <Field label="Rental period" htmlFor={`cart-months-${l.itemId}`}><select id={`cart-months-${l.itemId}`} disabled={busy} value={l.months || min} onChange={(e) => onSet({ itemId: l.itemId, months: Number(e.target.value) })} className="jt-input">
              {[...new Set([min, 1, 3, 6, 12, 24, l.months || min])].filter((m) => m >= min).sort((a, b) => a - b).map((m) => <option key={m} value={m}>{m} month{m > 1 ? 's' : ''}</option>)}
            </select></Field>
          )}
          {l.buyMode === 'buy_rent' && (
            <Field label="Buy or rent" htmlFor={`cart-kind-${l.itemId}`}><select id={`cart-kind-${l.itemId}`} disabled={busy} value={l.kind} onChange={(e) => onSet({ itemId: l.itemId, kind: e.target.value })} className="jt-input"><option value="buy">Buy</option><option value="rent">Rent</option></select></Field>
          )}
        </div>
      ) : l.ownedId ? <Link to={`/my/${l.ownedId}`} className="font-label text-label-md text-light-primary hover:underline sm:pl-[52px]">Open it on your account</Link> : null}
    </li>
  );
}

function Totals({ t, count }) {
  return (
    <dl className="rounded-lg bg-light-surface-container-low p-gutter-md flex flex-col gap-1 font-body text-body-sm">
      <div className="flex justify-between gap-gutter-md"><dt className="text-light-on-surface-variant">Items to order</dt><dd className="font-mono tabular-nums">{count}</dd></div>
      {t.priced > 0 && <>
        <div className="flex justify-between gap-gutter-md"><dt className="text-light-on-surface-variant">Price</dt><dd className="font-mono tabular-nums">{rupees(t.price)}</dd></div>
        <div className="flex justify-between gap-gutter-md"><dt className="text-light-on-surface-variant">GST</dt><dd className="font-mono tabular-nums">{rupees(t.gst)}</dd></div>
        <div className="flex justify-between gap-gutter-md"><dt className="text-light-on-surface-variant">Total</dt><dd className="font-mono tabular-nums">{rupees(t.total)}</dd></div>
        <div className="flex justify-between gap-gutter-md text-success"><dt>Free for now</dt><dd className="font-mono tabular-nums">− {rupees(t.total)}</dd></div>
      </>}
      {t.unpriced > 0 && <p className="text-light-on-surface-variant">{t.unpriced === count ? 'No price is set yet for these items.' : `${t.unpriced} item${t.unpriced > 1 ? 's have' : ' has'} no price set yet.`}</p>}
      <div className="flex justify-between gap-gutter-md border-t border-light-outline-variant pt-gutter-sm mt-1"><dt className="text-body-md font-semibold text-light-on-surface">You pay today</dt><dd className="font-mono tabular-nums text-title-md text-light-on-surface">₹0</dd></div>
    </dl>
  );
}

function CartDialog({ open, onClose }) {
  const { user } = useAuth();
  const toast = useToast();
  const { cart, set, refresh, ordered } = useCart();
  const [step, setStep] = useState('list'); // list | confirm | done
  const [busy, setBusy] = useState(false); const [error, setError] = useState('');
  const [company, setCompany] = useState(''); const [done, setDone] = useState(null);
  const tapped = useRef(false);
  useEffect(() => { if (open) { setStep('list'); setError(''); setDone(null); setCompany(user?.company || ''); refresh(); } }, [open]); // eslint-disable-line react-hooks/exhaustive-deps
  const lines = cart?.lines || [];
  const ready = lines.filter((l) => l.state === 'ready');
  const others = lines.filter((l) => l.state !== 'ready');

  const change = async (p) => { setBusy(true); setError(''); try { await set(p); } catch (e) { setError(e.message); await refresh(); } finally { setBusy(false); } };
  const remove = (l) => change({ itemId: l.itemId, remove: true });
  async function confirm() {
    if (tapped.current) return; tapped.current = true; // a second tap makes no second order
    setBusy(true); setError('');
    try {
      const r = await cartCheckout({ expected: ready.length, company: user?.company ? undefined : company });
      setDone(r); setStep('done'); refresh(); ordered(); toast(`Cart order #${r.ref} confirmed.`);
    } catch (e) { setError(e.message); await refresh(); if (/changed/i.test(e.message)) setStep('list'); }
    finally { setBusy(false); tapped.current = false; }
  }

  let title = 'Your cart'; let body; let footer;
  if (step === 'done' && done) {
    title = 'Order confirmed';
    body = (
      <div className="flex flex-col gap-gutter-md">
        <div className="flex flex-col items-center text-center gap-gutter-xs py-gutter-sm">
          <Icon name="task_alt" className="text-[40px] text-success" />
          <p className="font-title text-title-lg text-light-on-surface">Cart order #{done.ref} confirmed</p>
          <p className="font-body text-body-md text-light-on-surface-variant max-w-md">{done.orders.length} item{done.orders.length > 1 ? 's are' : ' is'} on your account now. It is free for now, so nothing was charged.</p>
        </div>
        <ul className="flex flex-col divide-y divide-light-outline-variant rounded-lg border border-light-outline-variant">
          {done.orders.map((o) => (
            <li key={o.ref} className="flex items-center justify-between gap-gutter-sm px-gutter-md py-gutter-sm">
              <span className="flex flex-col min-w-0"><span className="font-label text-label-lg text-light-on-surface">{o.item}</span><span className="font-mono text-label-sm text-light-on-surface-variant">#{o.ref} · {KIND[o.kind]}</span></span>
              <Link to={`/my/${o.memberOfferingId}`} onClick={onClose} className="font-label text-label-md text-light-primary hover:underline shrink-0">Open It</Link>
            </li>
          ))}
        </ul>
        {done.cart?.count > 0 && <p className="font-body text-body-sm text-light-on-surface-variant">{done.cart.count} item{done.cart.count > 1 ? 's stay' : ' stays'} in your cart because {done.cart.count > 1 ? 'they' : 'it'} can’t be ordered now.</p>}
      </div>
    );
    footer = (
      <>
        <Link to={`/my/cart/${done.ref}`} onClick={onClose} className="jt-btn-secondary mr-auto"><Icon name="receipt_long" />Order Summary</Link>
        <Link to="/dashboard" onClick={onClose} className="jt-btn-primary">My Dashboard</Link>
      </>
    );
  } else if (step === 'confirm') {
    title = 'Confirm your order';
    body = (
      <>
        <p className="font-body text-body-md text-light-on-surface-variant">Each item becomes its own order on your account, and the whole cart gets one order number.</p>
        <ul className="flex flex-col divide-y divide-light-outline-variant rounded-lg border border-light-outline-variant">
          {ready.map((l) => (
            <li key={l.itemId} className="flex items-start justify-between gap-gutter-sm px-gutter-md py-gutter-sm">
              <span className="flex flex-col min-w-0"><span className="font-label text-label-lg text-light-on-surface">{l.title}</span><span className="font-body text-body-sm text-light-on-surface-variant">{lineFacts(l)}</span></span>
              <Money b={l.breakdown} />
            </li>
          ))}
        </ul>
        {others.length > 0 && <p className="font-body text-body-sm text-light-on-surface-variant">Not included: {others.map((l) => `${l.title} (${l.note.toLowerCase()})`).join(', ')}.</p>}
        {!user?.company && <Field label="Company name" htmlFor="cart-company"><input id="cart-company" value={company} onChange={(e) => setCompany(e.target.value)} className="jt-input" autoComplete="organization" /></Field>}
        <Totals t={cart.totals} count={ready.length} />
        <FormError error={error} />
      </>
    );
    footer = (
      <>
        <button type="button" onClick={() => setStep('list')} className="jt-btn-secondary mr-auto"><Icon name="arrow_back" />Cart</button>
        <button type="button" disabled={busy || !ready.length} onClick={confirm} className="jt-btn-primary"><Icon name="check" />{busy ? 'Confirming…' : `Confirm Purchase (${ready.length})`}</button>
      </>
    );
  } else {
    body = !cart ? <p className="font-body text-body-md text-light-on-surface-variant">Loading your cart…</p>
      : !lines.length ? (
        <div className="flex flex-col items-center text-center gap-gutter-xs py-gutter-lg">
          <Icon name="shopping_cart" className="text-[40px] text-light-outline" />
          <p className="font-title text-title-md text-light-on-surface">Your cart is empty</p>
          <p className="font-body text-body-sm text-light-on-surface-variant max-w-sm">Add offerings from Grow, Run and Visibility with the cart button, then confirm them together.</p>
        </div>
      ) : (
        <>
          <ul className="flex flex-col">{lines.map((l) => <Line key={l.itemId} l={l} busy={busy} onSet={change} onRemove={remove} />)}</ul>
          {ready.length > 0 && <Totals t={cart.totals} count={ready.length} />}
          <FormError error={error} />
        </>
      );
    footer = (
      <>
        <button type="button" onClick={onClose} className="jt-btn-secondary mr-auto">{lines.length ? 'Keep Shopping' : 'Close'}</button>
        {lines.length > 0 && <button type="button" disabled={busy || !ready.length} onClick={() => { setError(''); setStep('confirm'); }} className="jt-btn-primary"><span>Review Order</span><Icon name="arrow_forward" /></button>}
      </>
    );
  }
  return <Modal open={open} title={title} onClose={onClose} wide footer={footer}>{body}</Modal>;
}

