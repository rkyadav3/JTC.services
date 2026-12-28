import { useCallback, useEffect, useState } from 'react';
import { ChatDrawer } from './Chat.jsx';
import { Link, useLocation } from 'react-router-dom';
import Icon from './Icon.jsx';
import { Modal } from './Drawer.jsx';
import { Field, FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { KIND_LABEL, TYPE_LABEL, getListings, openListingChat, placeMarketRequest } from '../lib/market.js';

const BUY_LABEL = { software: 'Buy License', hardware: 'Buy Product', service: 'Buy Service', product: 'Buy Product' };
const TYPE_TONE = { software: 'text-light-secondary', hardware: 'text-light-tertiary', service: 'text-light-primary', product: 'text-light-tertiary' };

// Kept for the visit per account and section, so moving between sections shows them at once (R26.10)
const listingCache = new Map();
export function useListings(pillar) {
  const { user } = useAuth();
  const k = `${user?.id || 'guest'}:${pillar || ''}`;
  const [listings, setListings] = useState(() => listingCache.get(k) || null);
  const [error, setError] = useState('');
  const load = useCallback(async () => {
    try { const l = await getListings({ pillar }); listingCache.set(k, l); setListings(l); setError(''); } catch (e) { setError(e.message); setListings((cur) => cur || []); }
  }, [pillar, k]);
  useEffect(() => { setListings(listingCache.get(k) || null); load(); }, [load, k]);
  return { listings, error, reload: load };
}

export function ListingCard({ listing, onBuy, onEnquire, onChat, compact = false, adminAction }) {
  return (
    <article className={`rounded-lg border border-light-outline-variant ${compact ? 'p-gutter-md bg-light-surface-container-low/40' : 'p-gutter-lg bg-light-surface-container-lowest'} flex flex-col justify-between gap-gutter-md transition-transform duration-state-change ease-state-change hover:-translate-y-0.5 animate-fade-up`}>
      <div className="flex flex-col gap-gutter-xs">
        <div className={`flex items-center gap-gutter-sm ${compact ? 'justify-end' : 'justify-between'}`}>
          {!compact && <span className={`font-mono text-label-sm ${TYPE_TONE[listing.itemType] || 'text-light-on-surface-variant'}`}>
            {(TYPE_LABEL[listing.itemType] || listing.itemType).toUpperCase()} · {(KIND_LABEL[listing.kind] || listing.kind).toUpperCase()}
          </span>}
          <span className="font-mono text-label-sm text-light-on-surface tabular-nums text-right">{listing.price}</span>
        </div>
        <h3 className="font-title text-title-md text-light-on-surface">{listing.title}</h3>
        <p className="font-body text-body-sm text-light-on-surface-variant">
          {/* Who supplies it is shown to the team only (R26.9) */}
          {adminAction ? (listing.byPlatform ? 'By Jaipur Technology' : `By ${listing.provider}`) : ''}{adminAction && listing.summary && !compact ? ' · ' : ''}{listing.summary && !compact ? listing.summary : ''}
        </p>
        {listing.category && !compact && <p className="font-label text-label-sm text-light-on-surface-variant">{listing.category}</p>}
      </div>
      <div className="flex items-center justify-between gap-gutter-sm pt-gutter-xs border-t border-light-outline-variant">
        <div className="flex items-center gap-gutter-sm">
          <button type="button" onClick={() => onEnquire(listing)} className="font-label text-label-sm text-light-on-surface-variant hover:text-light-primary transition-colors duration-state-change">Enquire</button>
          {onChat && (
            <button type="button" onClick={() => onChat(listing)} className="inline-flex items-center gap-1 font-label text-label-sm text-light-tertiary hover:underline">
              <Icon name="chat" className="text-[15px]" />Ask
            </button>
          )}
          {adminAction}
        </div>
        <button type="button" onClick={() => onBuy(listing)} className="px-gutter-md py-1.5 rounded bg-light-primary text-light-on-primary font-label text-label-sm hover:bg-light-primary-container transition-colors duration-state-change active:scale-[0.98]">
          {BUY_LABEL[listing.itemType] || 'Buy'}
        </button>
      </div>
    </article>
  );
}

// Buy, enquire and chat, with the sign-in step for visitors. Render <MarketActions.Dialogs /> once.
export function useMarketActions({ buyerRole = 'manufacturer' } = {}) {
  const { user } = useAuth();
  const toast = useToast();
  const location = useLocation();
  const [signIn, setSignIn] = useState(null); // text
  const [buy, setBuy] = useState(null); // listing
  const [enquire, setEnquire] = useState(null); // listing
  const [chat, setChat] = useState(null); // { threadId } | { inbox: true }

  // Rules R1.1: businesses buy. Type 2 customers and Type 1 providers both buy; banks and the team do not.
  const NOT_CUSTOMER = { partner: 'Bank and NBFC logins cannot order from Partner Solutions. Use a business login.' };
  const gate = (why) => {
    if (!user) { setSignIn(why); return false; }
    if (!['customer', 'provider'].includes(user.role)) { toast(NOT_CUSTOMER[user.role] || 'Jaipur Technology team logins cannot place orders. Use a business login.', 'error'); return false; }
    return true;
  };
  const onBuy = (l) => {
    if (!gate(`Please sign in to purchase "${l.title}" (${TYPE_LABEL[l.itemType] || l.itemType}).`)) return;
    setBuy(l);
  };
  const onEnquire = (l) => {
    if (!gate(`Please sign in to send an enquiry about "${l.title}".`)) return;
    setEnquire(l);
  };
  // Questions about a listing go to Jaipur Technology (Rules R2.4)
  const onChat = async (l) => {
    if (!gate(`Please sign in to ask Jaipur Technology about ${l.title}.`)) return;
    try { setChat({ threadId: await openListingChat(l.id) }); } catch (e) { toast(e.message, 'error'); }
  };
  const openInbox = () => {
    if (!user) { setSignIn('Please sign in to use platform chat.'); return; }
    setChat({ inbox: true });
  };

  const Dialogs = (
    <>
      <Modal open={!!signIn} title="Sign In to Buy" onClose={() => setSignIn(null)}>
        <p className="font-body text-body-md text-light-on-surface-variant">{signIn} You must be signed in to buy, enquire or ask Jaipur Technology about an offering.</p>
        <div className="flex justify-end gap-gutter-sm">
          <button type="button" onClick={() => setSignIn(null)} className="jt-btn-secondary">Cancel</button>
          <Link to="/login" state={{ from: location.pathname + location.hash }} className="jt-btn-primary">Go to Sign In</Link>
        </div>
      </Modal>
      <OrderDialog listing={buy} buyerRole={buyerRole} onClose={() => setBuy(null)} />
      <EnquiryDialog listing={enquire} buyerRole={buyerRole} onClose={() => setEnquire(null)} />
      <ChatDrawer state={chat} onClose={() => setChat(null)} onOpenThread={(id) => setChat(id ? { threadId: id } : { inbox: true })} />
    </>
  );
  return { onBuy, onEnquire, onChat, openInbox, Dialogs };
}

function OrderDialog({ listing, buyerRole, onClose }) {
  const { user } = useAuth();
  const toast = useToast();
  const [notes, setNotes] = useState('');
  const [shipTo, setShipTo] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [done, setDone] = useState(null);
  useEffect(() => { setNotes(''); setShipTo(''); setError(''); setDone(null); }, [listing]);
  const physical = listing && ['hardware', 'product'].includes(listing.itemType);
  if (!listing) return null;
  async function submit(e) {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      const r = await placeMarketRequest({ kind: 'order', listingId: listing.id, buyerRole, company: user.company, contactEmail: user.email, notes, shipTo });
      setDone(r);
      toast(`Purchase order #${r.ref} sent to Jaipur Technology.`);
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  return (
    <Modal open title={done ? 'Purchase Order Sent' : 'Confirm Purchase Order'} onClose={onClose}>
      {done ? (
        <div className="flex flex-col gap-gutter-md">
          <p className="font-body text-body-md text-light-on-surface">
            Order <span className="font-mono">#{done.ref}</span> for {listing.title} went to Jaipur Technology. We check it with {listing.byPlatform ? 'our team' : listing.provider} and confirm it. Once it is accepted, My Requests shows how to pay Jaipur Technology. No payment is taken on this portal.
          </p>
          <div className="flex justify-end gap-gutter-sm">
            <button type="button" onClick={onClose} className="jt-btn-secondary">Keep Browsing</button>
            <Link to="/my-requests" className="jt-btn-primary">View in My Requests</Link>
          </div>
        </div>
      ) : (
        <form onSubmit={submit} className="flex flex-col gap-gutter-md">
          <div className="rounded-md bg-light-surface-container-low p-gutter-md flex flex-col gap-gutter-xs">
            <span className="font-mono text-label-sm text-light-on-surface-variant">{(TYPE_LABEL[listing.itemType] || '').toUpperCase()} · {listing.provider}</span>
            <span className="font-title text-title-md text-light-on-surface">{listing.title}</span>
            <span className="font-mono text-mono-md text-light-primary tabular-nums">{listing.price}</span>
          </div>
          <Field label="Quantity & delivery details" htmlFor="order-notes" hint="For example: 4 units for Sitapura Line 2, needed in 3 weeks.">
            <textarea id="order-notes" rows={3} maxLength={2000} value={notes} onChange={(e) => setNotes(e.target.value)} className="jt-input" placeholder="Specify quantity, delivery timeline, or integration scope..." />
          </Field>
          {physical && (
            <Field label="Delivery address" htmlFor="order-ship" hint="Where the hardware should be delivered. Only Jaipur Technology and the shipper see it.">
              <textarea id="order-ship" required minLength={10} rows={2} maxLength={400} value={shipTo} onChange={(e) => setShipTo(e.target.value)} className="jt-input" placeholder="Plot, area, city, PIN code" />
            </Field>
          )}
          <p className="font-body text-body-sm text-light-on-surface-variant">
            This sends a purchase order to Jaipur Technology as {user.company || user.name}. Jaipur Technology handles the order with {listing.byPlatform ? 'its own team' : listing.provider}, and you pay Jaipur Technology once it is accepted. No money is charged here.
          </p>
          <FormError error={error} />
          <div className="flex justify-end gap-gutter-sm">
            <button type="button" onClick={onClose} className="jt-btn-secondary">Cancel</button>
            <button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Sending…' : 'Place Purchase Order'}</button>
          </div>
        </form>
      )}
    </Modal>
  );
}

function EnquiryDialog({ listing, buyerRole, onClose }) {
  const { user } = useAuth();
  const toast = useToast();
  const [form, setForm] = useState({ company: '', email: '', notes: '' });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  useEffect(() => { setForm({ company: user?.company || '', email: user?.email || '', notes: '' }); setError(''); }, [listing, user]);
  if (!listing) return null;
  async function submit(e) {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      const r = await placeMarketRequest({ kind: 'enquiry', listingId: listing.id, buyerRole, company: form.company, contactEmail: form.email, notes: form.notes });
      toast(`Enquiry #${r.ref} sent to Jaipur Technology.`);
      onClose();
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }));
  return (
    <Modal open title="Enquire About Offering" onClose={onClose}>
      <form onSubmit={submit} className="flex flex-col gap-gutter-md">
        <span className="font-mono text-label-sm text-light-tertiary">ENQUIRY TO JAIPUR TECHNOLOGY · TRACKED</span>
        <Field label="Offering / Product" htmlFor="mkt-enq-item"><input id="mkt-enq-item" readOnly value={listing.title} className="jt-input bg-light-surface-container-low" /></Field>
        <Field label="Company / Provider" htmlFor="mkt-enq-provider"><input id="mkt-enq-provider" readOnly value={listing.provider} className="jt-input bg-light-surface-container-low" /></Field>
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
          <Field label="Your Company" htmlFor="mkt-enq-company"><input id="mkt-enq-company" value={form.company} onChange={set('company')} maxLength={160} className="jt-input" placeholder="Jaipur Industrial Works" /></Field>
          <Field label="Work Email" htmlFor="mkt-enq-email"><input id="mkt-enq-email" type="email" value={form.email} onChange={set('email')} maxLength={200} className="jt-input" placeholder="buyer@company.in" /></Field>
        </div>
        <Field label="Requirements & Quantity" htmlFor="mkt-enq-notes">
          <textarea id="mkt-enq-notes" required minLength={3} rows={3} maxLength={2000} value={form.notes} onChange={set('notes')} className="jt-input" placeholder="Specify quantity, delivery timeline, or integration scope..." />
        </Field>
        <FormError error={error} />
        <div className="flex justify-end gap-gutter-sm">
          <button type="button" onClick={onClose} className="jt-btn-secondary">Cancel</button>
          <button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Sending…' : 'Submit Enquiry'}</button>
        </div>
      </form>
    </Modal>
  );
}

export { ChatDrawer } from './Chat.jsx';

// "Grow Products, Software & Services" section on a pillar page
export function PillarMarketplace({ pillar, title, tone = 'text-light-primary' }) {
  const { listings, error } = useListings(pillar);
  const actions = useMarketActions();
  if (listings && listings.length === 0 && !error) return null;
  return (
    <section aria-labelledby={`${pillar}-marketplace-heading`} className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-lg animate-fade-up">
      <div className="flex flex-wrap items-end justify-between gap-gutter-md">
        <div className="flex flex-col gap-gutter-xs">
          <h2 id={`${pillar}-marketplace-heading`} className="font-title text-title-lg text-light-on-surface">{title}</h2>
        </div>
      </div>
      {error && <FormError error={error} />}
      {!listings && !error && <p className="font-body text-body-sm text-light-on-surface-variant">Loading offerings…</p>}
      {listings && listings.length > 0 && (
        <div className="grid grid-cols-1 md:grid-cols-3 gap-gutter-md">
          {listings.slice(0, 6).map((l) => (
            <ListingCard key={l.id} listing={l} compact onBuy={actions.onBuy} onEnquire={actions.onEnquire} />
          ))}
        </div>
      )}
      {actions.Dialogs}
    </section>
  );
}
