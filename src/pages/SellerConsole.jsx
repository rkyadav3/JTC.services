import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import Segmented from '../components/Segmented.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import { Modal } from '../components/Drawer.jsx';
import { useToast } from '../components/Toast.jsx';
import { ChatDrawer } from '../components/Chat.jsx';
import { isTeam, openOrderChat } from '../lib/platform.js';
import { useAuth } from '../lib/auth.jsx';
import { PILLAR_LABEL, timeAgo } from '../lib/format.js';
import {
  SELLER, TYPE_LABEL, audienceText, deleteListing, getMyListings, getMyPayout, mySellerStatus, requestSellerAccess,
  saveListing, sellerRequests, sellerUpdateRequest, setListingActive,
} from '../lib/market.js';
import { ShowMore } from '../components/ShowMore.jsx';
import AudiencePicker from '../components/AudiencePicker.jsx';
import { ALL_AUDIENCES, AUDIENCE_SHORT } from '../lib/offerings.js';

const COPY = {
  vendor: {
    section: 'Vendor Dashboard', eyebrow: 'ROLE-BASED ACCESS · VENDOR DASHBOARD', title: 'Software & Hardware Vendor Console',
    text: 'Only approved Software & Hardware sellers can publish products here, on request basis subject to Superadmin approval. Your page displays only your own listed products and projects.',
    noun: 'Product', nounPlural: 'Products', listTitle: 'My Listed Software & Hardware Products', formTitle: 'Publish Software or Hardware Product',
    namePh: 'e.g. EdgeGate Pro X400', pricePh: 'e.g. ₹28,500 / unit', specLabel: 'Technical Summary', specPh: 'Key specs, protocols (OPC-UA, Modbus, MQTT), and warranty...',
    priceLabel: 'Unit Price / License', typeLabel: 'Vendor Type',
  },
  pines: {
    section: 'Pines Dashboard', eyebrow: 'ROLE-BASED ACCESS · PINES DASHBOARD', title: 'Engineering, Automation & AMC Services Console',
    text: 'Only approved Pines providers can publish services here, on request basis subject to Superadmin approval. Your page displays only your own listed services.',
    noun: 'Service', nounPlural: 'Services', listTitle: 'My Listed Services', formTitle: 'Publish Engineering or Automation Service',
    namePh: 'e.g. Legacy SCADA Modernization', pricePh: 'e.g. Fixed Scope or ₹1,85,000 / line', specLabel: 'Scope & SLA', specPh: 'What is included, response time, standards, and warranty...',
    priceLabel: 'Rate / SLA', typeLabel: 'Service Type',
  },
};
const EMPTY = (kind) => ({ id: null, title: '', itemType: SELLER[kind].itemTypes[0][0], category: SELLER[kind].categories[0], price: '', summary: '', pillar: '', audiences: ALL_AUDIENCES });

export default function SellerConsole({ kind }) {
  const c = COPY[kind];
  const cfg = SELLER[kind];
  const { user } = useAuth();
  const toast = useToast();
  const [status, setStatus] = useState(undefined);
  const [listings, setListings] = useState([]);
  const [requests, setRequests] = useState([]);
  const [payout, setPayout] = useState(undefined);
  const [error, setError] = useState('');
  const [filter, setFilter] = useState('all');
  const [form, setForm] = useState(EMPTY(kind));
  const [formOpen, setFormOpen] = useState(false);
  const [req, setReq] = useState({ org: user?.company || '', focus: cfg.focus[0], gst: '', providerKind: 'organization' });
  const [busy, setBusy] = useState(false);
  const [decision, setDecision] = useState(null); // { request, status }
  const [chat, setChat] = useState(null);
  const formRef = useRef(null);

  const isAdmin = isTeam(user);
  const approved = isAdmin || status?.status === 'approved';

  const load = useCallback(async () => {
    try {
      const s = await mySellerStatus();
      setStatus(s[kind]);
      const mine = (await getMyListings(user.id)).filter((l) => l.kind === kind);
      setListings(mine);
      const ids = new Set(mine.map((l) => l.id));
      // Providers see orders once Jaipur Technology forwards them (Rules R2.1)
      setRequests(s.role === 'provider' ? (await sellerRequests()).filter((r) => ids.has(r.listingId)) : []);
      setPayout(s.role === 'provider' ? await getMyPayout(user.id) : undefined);
      setError('');
    } catch (e) { setError(e.message); }
  }, [kind, user.id]);
  useEffect(() => { load(); }, [load]);

  const shown = useMemo(() => listings.filter((l) => filter === 'all' || l.itemType === filter), [listings, filter]);

  function startNew() { setForm(EMPTY(kind)); setFormOpen(true); setTimeout(() => formRef.current?.scrollIntoView({ behavior: 'smooth', block: 'center' }), 50); }
  function edit(l) {
    setForm({ id: l.id, title: l.title, itemType: l.itemType, category: l.category || cfg.categories[0], price: l.price, summary: l.summary || '', pillar: l.pillar || '', audiences: l.audiences || ALL_AUDIENCES });
    setFormOpen(true);
    setTimeout(() => formRef.current?.scrollIntoView({ behavior: 'smooth', block: 'center' }), 50);
  }

  async function sendRequest(e) {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      await requestSellerAccess(kind, req);
      toast('Your provider application was sent to the Jaipur Technology Superadmin.');
      load();
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  async function publish(e) {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      if (form.audiences.length === 0) { toast('Pick at least one kind of business who can see it.', 'error'); return; }
      const l = await saveListing({ ...form, kind });
      toast(form.id ? `"${l.title}" updated.` : `"${l.title}" published to your page and the Marketplace.`);
      setForm(EMPTY(kind)); setFormOpen(false);
      load();
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  async function toggle(l) {
    try { await setListingActive(l.id, !l.active); toast(l.active ? 'Listing paused.' : 'Listing live again.'); load(); } catch (err) { toast(err.message, 'error'); }
  }
  async function remove(l) {
    if (!window.confirm(`Delete "${l.title}"? This cannot be undone. Past orders keep their details.`)) return;
    try { await deleteListing(l.id); toast('Listing deleted.'); load(); } catch (err) { toast(err.message, 'error'); }
  }
  async function chatWith(r) {
    try { setChat({ threadId: await openOrderChat(r.id), inboxBack: false }); } catch (err) { toast(err.message, 'error'); }
  }
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }));
  const open = requests.filter((r) => ['forwarded', 'accepted'].includes(r.status)).length;

  return (
    <PageShell section={c.section} action={
      <>
        <Link to="/marketplace" className="jt-btn-secondary hidden md:inline-flex"><Icon name="storefront" /><span>Partner Solutions</span></Link>
        {approved && <button type="button" onClick={startNew} aria-label={`List ${c.noun}`} className="jt-btn-primary"><Icon name="add" /><span className="hidden sm:inline">List {c.noun}</span></button>}
      </>
    }>
      <section className="flex flex-col md:flex-row md:items-end justify-between gap-gutter-lg animate-fade-up">
        <div className="flex flex-col gap-gutter-sm max-w-3xl">
          <span className="font-mono text-label-sm text-light-primary">{c.eyebrow}</span>
          <h1 className="font-headline text-headline-lg text-light-on-surface">{c.title}</h1>
          <p className="font-body text-body-md text-light-on-surface-variant text-pretty">{c.text}</p>
        </div>
        <div className="flex gap-gutter-md">
          <div className="jt-card px-gutter-lg py-gutter-md flex flex-col"><span className="font-headline text-headline-md text-light-primary tabular-nums">{listings.length}</span><span className="font-body text-body-sm text-light-on-surface-variant">My Listed {c.nounPlural}</span></div>
          <div className="jt-card px-gutter-lg py-gutter-md flex flex-col"><span className="font-headline text-headline-md text-light-secondary tabular-nums">{open}</span><span className="font-body text-body-sm text-light-on-surface-variant">Open Orders &amp; Enquiries</span></div>
        </div>
      </section>

      <FormError error={error} />

      {status !== undefined && !approved && (
        <section className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-md border-l-4 border-warning animate-fade-up">
          <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
            <h2 className="font-title text-title-lg text-light-on-surface">Selling Access Requires Superadmin Approval</h2>
            <StatusBadge status={status?.status || 'pending'} />
          </div>
          {status?.status === 'pending' ? (
            <p className="font-body text-body-md text-light-on-surface-variant">
              Your request for {status.orgName} was sent {timeAgo(status.createdAt)}. Publishing unlocks automatically once the Superadmin approves it.
            </p>
          ) : (
            <>
              <p className="font-body text-body-md text-light-on-surface-variant">
                To list {kind === 'vendor' ? 'Software or Hardware products' : 'engineering, automation or AMC services'}, apply as an engineer or freelancer, or as a system house or company. Once the Superadmin approves you, this login becomes a provider login with its own Provider Dashboard and a profile other members can see. You can still buy with the same login.
              </p>
              {status && ['rejected', 'revoked'].includes(status.status) && (
                <p className="font-body text-body-sm text-light-error">Your last request was {status.status}{status.note ? `: ${status.note}` : '.'} You can send a new one.</p>
              )}
              <form onSubmit={sendRequest} className="grid grid-cols-1 md:grid-cols-5 gap-gutter-md items-end">
                <Field label="You are a" htmlFor="req-provider-kind">
                  <select id="req-provider-kind" value={req.providerKind} onChange={(e) => setReq({ ...req, providerKind: e.target.value })} className="jt-input">
                    <option value="organization">System house or company</option><option value="freelancer">Engineer or freelancer</option>
                  </select>
                </Field>
                <Field label="Company / Vendor Name" htmlFor="req-vendor-org"><input id="req-vendor-org" required minLength={2} maxLength={160} value={req.org} onChange={(e) => setReq({ ...req, org: e.target.value })} className="jt-input" placeholder="Company / Vendor Name" /></Field>
                <Field label="What You Sell" htmlFor="req-vendor-focus">
                  <select id="req-vendor-focus" value={req.focus} onChange={(e) => setReq({ ...req, focus: e.target.value })} className="jt-input">
                    {cfg.focus.map((f) => <option key={f}>{f}</option>)}
                  </select>
                </Field>
                <Field label="GST / Registration ID" htmlFor="req-vendor-gst"><input id="req-vendor-gst" maxLength={40} value={req.gst} onChange={(e) => setReq({ ...req, gst: e.target.value })} className="jt-input" placeholder="GST / Registration ID" /></Field>
                <button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Sending…' : 'Send to Superadmin'}</button>
              </form>
            </>
          )}
        </section>
      )}

      {approved && formOpen && (
        <section ref={formRef} className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-md animate-fade-up">
          <div className="flex items-center justify-between gap-gutter-sm">
            <div>
              <h2 className="font-title text-title-lg text-light-on-surface">{form.id ? `Edit ${c.noun}` : c.formTitle}</h2>
              <p className="font-body text-body-sm text-light-on-surface-variant">Published to your own {c.section.replace(' Dashboard', '')} page and synced to the Buyers Marketplace.</p>
            </div>
            <button type="button" onClick={() => setFormOpen(false)} aria-label="Close form" className="p-1 text-light-on-surface-variant hover:text-light-on-surface"><Icon name="close" /></button>
          </div>
          <form onSubmit={publish} className="grid grid-cols-1 md:grid-cols-2 gap-gutter-md">
            <Field label={`${c.noun} Name`} htmlFor="prod-name"><input id="prod-name" required minLength={3} maxLength={140} value={form.title} onChange={set('title')} className="jt-input" placeholder={c.namePh} /></Field>
            <Field label={c.typeLabel} htmlFor="prod-type">
              <select id="prod-type" value={form.itemType} onChange={set('itemType')} className="jt-input" disabled={cfg.itemTypes.length === 1}>
                {cfg.itemTypes.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
              </select>
            </Field>
            <Field label="Category" htmlFor="prod-category">
              <select id="prod-category" value={form.category} onChange={set('category')} className="jt-input">
                {cfg.categories.map((x) => <option key={x}>{x}</option>)}
              </select>
            </Field>
            <Field label={c.priceLabel} htmlFor="prod-price"><input id="prod-price" required maxLength={60} value={form.price} onChange={set('price')} className="jt-input" placeholder={c.pricePh} /></Field>
            <Field label="Section" htmlFor="prod-pillar" hint="Also lists it on that section's page: Grow, Run, Visibility or Finance.">
              <select id="prod-pillar" value={form.pillar} onChange={set('pillar')} className="jt-input">
                <option value="">Partner Solutions only</option>
                {['grow', 'run', 'visibility', 'finance'].map((p) => <option key={p} value={p}>{PILLAR_LABEL[p]}</option>)}
              </select>
            </Field>
            <div className="md:col-span-2">
              <AudiencePicker id="prod-aud" value={form.audiences} onChange={(a) => setForm({ ...form, audiences: a })}
                hint="Only the kinds of business you tick can see, order or ask about it. You and Jaipur Technology always see it." />
            </div>
            <div className="md:col-span-2">
              <Field label={c.specLabel} htmlFor="prod-spec"><textarea id="prod-spec" rows={3} maxLength={600} value={form.summary} onChange={set('summary')} className="jt-input" placeholder={c.specPh} /></Field>
            </div>
            <div className="md:col-span-2 flex justify-end gap-gutter-sm">
              <button type="button" onClick={() => setFormOpen(false)} className="jt-btn-secondary">Cancel</button>
              <button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Saving…' : form.id ? 'Save Changes' : `Publish ${c.noun}`}</button>
            </div>
          </form>
        </section>
      )}

      {approved && payout === null && (
        <div className="rounded bg-light-surface-container-low p-gutter-md flex flex-wrap items-center justify-between gap-gutter-sm">
          <p className="font-body text-body-sm text-light-on-surface-variant"><Icon name="info" className="text-[18px] text-light-tertiary mr-1" />Buyers pay Jaipur Technology. Add your payout details so Jaipur Technology can pay you for fulfilled orders.</p>
          <Link to="/dashboard?tab=payouts" className="font-label text-label-md text-light-primary hover:underline">Add Payout Details</Link>
        </div>
      )}

      <section aria-labelledby="my-list-heading" className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-lg">
        <div className="flex flex-wrap items-end justify-between gap-gutter-md">
          <div>
            <h2 id="my-list-heading" className="font-title text-title-lg text-light-on-surface">{c.listTitle}</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">Showing only your own published {c.nounPlural.toLowerCase()} (other providers&apos; pages are isolated).</p>
          </div>
          {cfg.itemTypes.length > 1 && <Segmented value={filter} onChange={setFilter} options={[['all', 'All'], ...cfg.itemTypes]} />}
        </div>
        {shown.length === 0 && (
          <p className="font-body text-body-md text-light-on-surface-variant">
            {approved ? `No ${c.nounPlural.toLowerCase()} yet. Use List ${c.noun} to publish your first one.` : `Your ${c.nounPlural.toLowerCase()} appear here once your access is approved.`}
          </p>
        )}
        <ShowMore items={shown} resetKey={filter} label="listings">{(visible) => (
          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-gutter-md">
            {visible.map((l, i) => (
              <article key={l.id} style={{ animationDelay: `${Math.min(i, 5) * 60}ms` }} className="rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col justify-between gap-gutter-md animate-fade-up">
                <div className="flex flex-col gap-gutter-xs">
                  <div className="flex items-center justify-between gap-gutter-sm">
                    <span className="font-mono text-label-sm text-light-secondary">{TYPE_LABEL[l.itemType]} · {l.category}</span>
                    <span className={`font-mono text-label-sm ${l.hiddenByAdmin ? 'text-light-error' : l.active ? 'text-success' : 'text-light-on-surface-variant'}`}>
                      {l.hiddenByAdmin ? 'Hidden by Admin' : l.active ? 'Live' : 'Paused'}
                    </span>
                  </div>
                  <h3 className="font-title text-title-md text-light-on-surface">{l.title}</h3>
                  {l.summary && <p className="font-body text-body-sm text-light-on-surface-variant">{l.summary}</p>}
                </div>
                <div className="flex items-center justify-between gap-gutter-sm pt-gutter-xs border-t border-light-outline-variant">
                  <span className="font-mono text-label-sm text-light-primary tabular-nums">{l.price}</span>
                  <div className="flex items-center gap-gutter-md">
                    <button type="button" onClick={() => edit(l)} className="font-label text-label-sm text-light-on-surface-variant hover:text-light-primary">Edit</button>
                    <button type="button" onClick={() => toggle(l)} className="font-label text-label-sm text-light-on-surface-variant hover:text-light-primary">{l.active ? 'Pause' : 'Resume'}</button>
                    <button type="button" onClick={() => remove(l)} className="font-label text-label-sm text-light-error hover:underline">Delete</button>
                  </div>
                </div>
                <p className="font-body text-body-sm text-light-on-surface-variant">Owner: My Account{l.pillar ? ` · Also on ${PILLAR_LABEL[l.pillar]}` : ''}{l.audiences ? ` · Seen by ${audienceText(l.audiences, AUDIENCE_SHORT)}` : ''}</p>
              </article>
            ))}
          </div>
        )}</ShowMore>
      </section>

      <section aria-labelledby="orders-heading" className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-md">
        <div>
          <h2 id="orders-heading" className="font-title text-title-lg text-light-on-surface">Orders &amp; Enquiries for My {c.nounPlural}</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Jaipur Technology checks every order and enquiry first, then sends it here. Accept or decline each one. The buyer pays Jaipur Technology, and Jaipur Technology pays you once it is fulfilled.</p>
        </div>
        {requests.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">No orders or enquiries yet.</p>}
        <ShowMore items={requests} label="orders">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {visible.map((r) => (
              <li key={r.id} className="py-gutter-md flex flex-col md:flex-row md:items-center justify-between gap-gutter-md">
                <div className="flex flex-col gap-gutter-xs min-w-0">
                  <div className="flex flex-wrap items-center gap-gutter-sm">
                    <span className="font-mono text-label-sm text-light-on-surface-variant">#{r.ref}</span>
                    <span className="font-label text-label-sm text-light-tertiary">{r.kind === 'order' ? 'Purchase Order' : 'Enquiry'}</span>
                    <StatusBadge status={r.status} />
                  </div>
                  <p className="font-title text-title-md text-light-on-surface">{r.title}</p>
                  <p className="font-body text-body-sm text-light-on-surface-variant">{r.buyer?.name} · {r.buyer?.company || r.company} · {timeAgo(r.createdAt)}{r.shipTo ? ` · Ship to ${r.shipTo}` : ''}</p>
                  {r.notes && <p className="font-body text-body-sm text-light-on-surface">“{r.notes}”</p>}
                  {r.sellerNote && <p className="font-body text-body-sm text-light-secondary">Your note: {r.sellerNote}</p>}
                </div>
                <div className="flex flex-wrap items-center gap-gutter-sm shrink-0">
                  <button type="button" onClick={() => chatWith(r)} className="jt-btn-soft"><Icon name="chat" className="text-[16px]" />Chat</button>
                  {r.status === 'forwarded' && <button type="button" onClick={() => setDecision({ request: r, status: 'accepted' })} className="jt-btn-primary">Accept</button>}
                  {r.status === 'accepted' && <button type="button" onClick={() => setDecision({ request: r, status: 'fulfilled' })} className="jt-btn-primary">Mark Fulfilled</button>}
                  {['forwarded', 'accepted'].includes(r.status) && <button type="button" onClick={() => setDecision({ request: r, status: 'declined' })} className="jt-btn-secondary">Decline</button>}
                </div>
              </li>
            ))}
          </ul>
        )}</ShowMore>
      </section>

      <DecisionDialog decision={decision} onClose={() => setDecision(null)} onDone={() => { setDecision(null); load(); }} />
      <ChatDrawer state={chat} onClose={() => setChat(null)} onOpenThread={(id) => setChat(id ? { threadId: id } : { inbox: true })} />
    </PageShell>
  );
}

const DECISION_TEXT = {
  accepted: { title: 'Accept Request', button: 'Accept', ph: 'e.g. Confirmed: ships from Jaipur in 12 working days.' },
  fulfilled: { title: 'Mark as Fulfilled', button: 'Mark Fulfilled', ph: 'e.g. Delivered and installed on 14 March.' },
  declined: { title: 'Decline Request', button: 'Decline', ph: 'e.g. Out of stock until April.' },
};

function DecisionDialog({ decision, onClose, onDone }) {
  const toast = useToast();
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  useEffect(() => { setNote(''); setError(''); }, [decision]);
  if (!decision) return null;
  const t = DECISION_TEXT[decision.status];
  async function submit(e) {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      const r = await sellerUpdateRequest(decision.request.id, decision.status, note);
      toast(`#${r.ref} ${decision.status}.`);
      onDone();
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  return (
    <Modal open title={`${t.title} #${decision.request.ref}`} onClose={onClose}>
      <form onSubmit={submit} className="flex flex-col gap-gutter-md">
        <p className="font-body text-body-md text-light-on-surface-variant">{decision.request.title} for {decision.request.buyer?.company || decision.request.company}. The buyer and Jaipur Technology see your note.</p>
        <Field label="Note to the buyer" htmlFor="decision-note"><textarea id="decision-note" rows={3} maxLength={2000} value={note} onChange={(e) => setNote(e.target.value)} className="jt-input" placeholder={t.ph} /></Field>
        <FormError error={error} />
        <div className="flex justify-end gap-gutter-sm">
          <button type="button" onClick={onClose} className="jt-btn-secondary">Cancel</button>
          <button type="submit" disabled={busy} className={decision.status === 'declined' ? 'jt-btn-secondary text-light-error' : 'jt-btn-primary'}>{busy ? 'Saving…' : t.button}</button>
        </div>
      </form>
    </Modal>
  );
}
