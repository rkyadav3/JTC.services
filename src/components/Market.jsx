import { useCallback, useEffect, useRef, useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import Icon from './Icon.jsx';
import Drawer, { Modal } from './Drawer.jsx';
import { Field, FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { timeAgo } from '../lib/format.js';
import {
  KIND_LABEL, TYPE_LABEL, chatHistory, getListings, myChats, openListingChat, openSupportChat, placeMarketRequest, sendChat,
} from '../lib/market.js';

const BUY_LABEL = { software: 'Buy License', hardware: 'Buy Product', service: 'Buy Service', product: 'Buy Product' };
const TYPE_TONE = { software: 'text-light-secondary', hardware: 'text-light-tertiary', service: 'text-light-primary', product: 'text-light-tertiary' };

export function useListings(pillar) {
  const [listings, setListings] = useState(null);
  const [error, setError] = useState('');
  const load = useCallback(async () => {
    try { setListings(await getListings({ pillar })); setError(''); } catch (e) { setError(e.message); setListings([]); }
  }, [pillar]);
  useEffect(() => { load(); }, [load]);
  return { listings, error, reload: load };
}

export function ListingCard({ listing, onBuy, onEnquire, onChat, compact = false, adminAction }) {
  return (
    <article className={`rounded-lg border border-light-outline-variant ${compact ? 'p-gutter-md bg-light-surface-container-low/40' : 'p-gutter-lg bg-light-surface-container-lowest'} flex flex-col justify-between gap-gutter-md transition-transform duration-state-change ease-state-change hover:-translate-y-0.5 animate-fade-up`}>
      <div className="flex flex-col gap-gutter-xs">
        <div className="flex items-center justify-between gap-gutter-sm">
          <span className={`font-mono text-label-sm ${TYPE_TONE[listing.itemType] || 'text-light-on-surface-variant'}`}>
            {(TYPE_LABEL[listing.itemType] || listing.itemType).toUpperCase()} · {(KIND_LABEL[listing.kind] || listing.kind).toUpperCase()}
          </span>
          <span className="font-mono text-label-sm text-light-on-surface tabular-nums text-right">{listing.price}</span>
        </div>
        <h3 className="font-title text-title-md text-light-on-surface">{listing.title}</h3>
        <p className="font-body text-body-sm text-light-on-surface-variant">
          By {listing.provider}{listing.summary && !compact ? ` · ${listing.summary}` : ''}
        </p>
        {listing.category && !compact && <p className="font-label text-label-sm text-light-on-surface-variant">{listing.category}</p>}
      </div>
      <div className="flex items-center justify-between gap-gutter-sm pt-gutter-xs border-t border-light-outline-variant">
        <div className="flex items-center gap-gutter-sm">
          <button type="button" onClick={() => onEnquire(listing)} className="font-label text-label-sm text-light-on-surface-variant hover:text-light-primary transition-colors duration-state-change">Enquire</button>
          {onChat && (
            <button type="button" onClick={() => onChat(listing)} className="inline-flex items-center gap-1 font-label text-label-sm text-light-tertiary hover:underline">
              <Icon name="chat" className="text-[15px]" />Chat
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

  const gate = (why) => {
    if (!user) { setSignIn(why); return false; }
    if (user.role === 'partner') { toast('Partner bank accounts cannot buy in the marketplace. Use a customer account.', 'error'); return false; }
    return true;
  };
  const onBuy = (l) => {
    if (!gate(`Please sign in to purchase "${l.title}" (${TYPE_LABEL[l.itemType] || l.itemType}).`)) return;
    if (user.role !== 'customer') { toast('Superadmin accounts cannot place orders. Use a customer account.', 'error'); return; }
    if (l.ownerId === user.id) { toast('This is your own listing.', 'error'); return; }
    setBuy(l);
  };
  const onEnquire = (l) => {
    if (!gate(`Please sign in to send an enquiry about "${l.title}".`)) return;
    if (user.role !== 'customer') { toast('Superadmin accounts cannot place enquiries. Use a customer account.', 'error'); return; }
    if (l.ownerId === user.id) { toast('This is your own listing.', 'error'); return; }
    setEnquire(l);
  };
  const onChat = async (l) => {
    if (!gate(`Please sign in to chat with ${l.provider}.`)) return;
    if (l.ownerId === user.id) { toast('This is your own listing.', 'error'); return; }
    try { setChat({ threadId: await openListingChat(l.id) }); } catch (e) { toast(e.message, 'error'); }
  };
  const openInbox = () => {
    if (!gate('Please sign in to use platform chat.')) return;
    setChat({ inbox: true });
  };

  const Dialogs = (
    <>
      <Modal open={!!signIn} title="Sign In to Buy" onClose={() => setSignIn(null)}>
        <p className="font-body text-body-md text-light-on-surface-variant">{signIn} You must be signed in to buy, enquire or chat with Jaipur Technology providers.</p>
        <div className="flex justify-end gap-gutter-sm">
          <button type="button" onClick={() => setSignIn(null)} className="jt-btn-secondary">Cancel</button>
          <Link to="/login" state={{ from: location.pathname + location.hash }} className="jt-btn-primary">Go to Sign In</Link>
        </div>
      </Modal>
      <OrderDialog listing={buy} buyerRole={buyerRole} onClose={() => setBuy(null)} />
      <EnquiryDialog listing={enquire} buyerRole={buyerRole} onClose={() => setEnquire(null)} />
      <ChatDrawer state={chat} onClose={() => setChat(null)} onOpenThread={(id) => setChat({ threadId: id })} />
    </>
  );
  return { onBuy, onEnquire, onChat, openInbox, Dialogs };
}

function OrderDialog({ listing, buyerRole, onClose }) {
  const { user } = useAuth();
  const toast = useToast();
  const [notes, setNotes] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [done, setDone] = useState(null);
  useEffect(() => { setNotes(''); setError(''); setDone(null); }, [listing]);
  if (!listing) return null;
  async function submit(e) {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      const r = await placeMarketRequest({ kind: 'order', listingId: listing.id, buyerRole, company: user.company, contactEmail: user.email, notes });
      setDone(r);
      toast(`Purchase order #${r.ref} sent to ${listing.provider}.`);
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  return (
    <Modal open title={done ? 'Purchase Order Sent' : 'Confirm Purchase Order'} onClose={onClose}>
      {done ? (
        <div className="flex flex-col gap-gutter-md">
          <p className="font-body text-body-md text-light-on-surface">
            Order <span className="font-mono">#{done.ref}</span> for {listing.title} went to {listing.provider}. They confirm it and share how to pay. No payment is taken on this portal.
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
          <p className="font-body text-body-sm text-light-on-surface-variant">
            This sends a purchase order to {listing.provider} as {user.company || user.name}. No money is charged here; the provider confirms the order and shares their payment details with you.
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
      toast(`Enquiry #${r.ref} sent to ${listing.provider}.`);
      onClose();
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }));
  return (
    <Modal open title="Enquire About Offering" onClose={onClose}>
      <form onSubmit={submit} className="flex flex-col gap-gutter-md">
        <span className="font-mono text-label-sm text-light-tertiary">DIRECT PROVIDER ENQUIRY · SUPERADMIN TRACKED</span>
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

// Inbox of my chat threads, or one thread. Messages refresh every few seconds while open.
export function ChatDrawer({ state, onClose, onOpenThread }) {
  const { user } = useAuth();
  const [threads, setThreads] = useState(null);
  const [thread, setThread] = useState(null);
  const [text, setText] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const box = useRef(null);
  const threadId = state?.threadId;

  useEffect(() => {
    if (!state) { setThread(null); setThreads(null); setError(''); return undefined; }
    let alive = true;
    const load = async () => {
      try {
        if (threadId) { const t = await chatHistory(threadId); if (alive) setThread(t); }
        else { const list = await myChats(); if (alive) setThreads(list); }
        if (alive) setError('');
      } catch (e) { if (alive) setError(e.message); }
    };
    load();
    const timer = setInterval(load, 5000);
    return () => { alive = false; clearInterval(timer); };
  }, [state, threadId]);

  useEffect(() => { if (box.current) box.current.scrollTop = box.current.scrollHeight; }, [thread?.messages?.length]);

  async function send(e) {
    e.preventDefault();
    if (!text.trim()) return;
    setBusy(true);
    try {
      const m = await sendChat(threadId, text);
      setThread((t) => ({ ...t, messages: [...(t?.messages || []), m] }));
      setText('');
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  async function support() {
    try { onOpenThread(await openSupportChat()); } catch (err) { setError(err.message); }
  }

  const title = threadId
    ? (thread ? `${thread.other?.name || 'Chat'}${thread.topic ? ` · ${thread.topic}` : ''}` : 'Provider Chat')
    : 'Platform Chat';
  return (
    <Drawer open={!!state} title={title} onClose={onClose}
      footer={threadId ? (
        <form onSubmit={send} className="flex gap-gutter-sm border-t border-light-outline-variant pt-gutter-md">
          <input id="chat-input" aria-label="Message" value={text} onChange={(e) => setText(e.target.value)} maxLength={2000} placeholder="Message on platform..." className="jt-input flex-1" />
          <button type="submit" disabled={busy || !text.trim()} className="jt-btn-primary">Send</button>
        </form>
      ) : null}>
      <span className="font-mono text-label-sm text-light-tertiary">IN-PLATFORM CHAT · SECURE</span>
      <FormError error={error} />
      {threadId ? (
        <div ref={box} className="flex-1 flex flex-col gap-gutter-sm overflow-y-auto max-h-[60vh]">
          {state?.inboxBack !== false && (
            <button type="button" onClick={() => onOpenThread(null)} className="self-start inline-flex items-center gap-1 font-label text-label-sm text-light-on-surface-variant hover:text-light-primary">
              <Icon name="arrow_back" className="text-[16px]" />All chats
            </button>
          )}
          {thread?.other?.company && <p className="font-body text-body-sm text-light-on-surface-variant">{thread.other.company}</p>}
          {!thread && !error && <p className="font-body text-body-sm text-light-on-surface-variant">Loading…</p>}
          {thread?.messages?.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">No messages yet. Say hello.</p>}
          {thread?.messages?.map((m) => {
            const mine = m.senderId === user?.id;
            return (
              <div key={m.id} className={`max-w-[85%] rounded-lg px-gutter-md py-gutter-sm ${mine ? 'self-end bg-light-primary text-light-on-primary' : 'self-start bg-light-surface-container-low text-light-on-surface'}`}>
                <p className={`font-label text-label-sm ${mine ? 'text-light-on-primary-container' : 'text-light-on-surface-variant'}`}>{mine ? 'You' : m.senderName} · {timeAgo(m.createdAt)}</p>
                <p className="font-body text-body-md whitespace-pre-wrap break-words">{m.body}</p>
              </div>
            );
          })}
        </div>
      ) : (
        <div className="flex flex-col gap-gutter-sm">
          {user?.role !== 'superadmin' && (
            <button type="button" onClick={support} className="jt-btn-secondary self-start"><Icon name="support_agent" /><span>Message Jaipur Technology Superadmin</span></button>
          )}
          {threads === null && !error && <p className="font-body text-body-sm text-light-on-surface-variant">Loading…</p>}
          {threads?.length === 0 && (
            <p className="font-body text-body-sm text-light-on-surface-variant">No chats yet. Open Chat on any listing to message its provider.</p>
          )}
          {threads?.map((t) => (
            <button key={t.id} type="button" onClick={() => onOpenThread(t.id)}
              className="text-left rounded-lg border border-light-outline-variant p-gutter-md hover:bg-light-surface-container-low transition-colors duration-state-change">
              <div className="flex items-center justify-between gap-gutter-sm">
                <span className="font-title text-title-md text-light-on-surface truncate">
                  {t.mine ? t.other?.name : `${t.starter?.name} ↔ ${t.recipient?.name}`}
                </span>
                <span className="font-mono text-label-sm text-light-on-surface-variant shrink-0">{timeAgo(t.lastMessageAt)}</span>
              </div>
              {t.topic && <p className="font-label text-label-sm text-light-tertiary truncate">{t.topic}</p>}
              {t.lastMessage && <p className="font-body text-body-sm text-light-on-surface-variant truncate">{t.lastMessage.senderName}: {t.lastMessage.body}</p>}
            </button>
          ))}
        </div>
      )}
    </Drawer>
  );
}

// "Grow Products, Software & Services" section on a pillar page
export function PillarMarketplace({ pillar, title, tone = 'text-light-primary' }) {
  const { listings, error } = useListings(pillar);
  const actions = useMarketActions();
  if (listings && listings.length === 0 && !error) return null;
  return (
    <section aria-labelledby={`${pillar}-marketplace-heading`} className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-lg animate-fade-up">
      <div className="flex flex-wrap items-end justify-between gap-gutter-md">
        <div className="flex flex-col gap-gutter-xs">
          <span className={`font-mono text-label-sm ${tone}`}>APPROVED PROVIDERS · MARKETPLACE</span>
          <h2 id={`${pillar}-marketplace-heading`} className="font-title text-title-lg text-light-on-surface">{title}</h2>
        </div>
        <Link to="/marketplace" className={`font-label text-label-md ${tone} hover:underline`}>Open Full Marketplace →</Link>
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
