import { useCallback, useEffect, useMemo, useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import Segmented from '../components/Segmented.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import { useToast } from '../components/Toast.jsx';
import { ListingCard, useListings, useMarketActions } from '../components/Market.jsx';
import { useAuth } from '../lib/auth.jsx';
import { PILLAR_LABEL } from '../lib/format.js';
import {
  SELLER, TYPE_LABEL, adminSetListingHidden, audienceText, deleteListing, getMyListings, mySellerStatus, requestSellerAccess, saveListing, setListingActive,
} from '../lib/market.js';
import { ShowMore } from '../components/ShowMore.jsx';
import AudiencePicker from '../components/AudiencePicker.jsx';
import { ALL_AUDIENCES, AUDIENCE_SHORT } from '../lib/offerings.js';

const ROLES = [
  { key: 'si', badge: 'System House / SI · Marketplace', tag: 'Reseller + Vendor', icon: 'lan', title: 'System Houses & SIs', text: 'Buy from all providers, or list your own projects & products on your page (subject to Superadmin approval).' },
  { key: 'engineer', badge: 'Engineer · Reseller & Marketplace', tag: 'Reseller + Vendor', icon: 'engineering', title: 'Engineers', text: 'Source field hardware & software, or request approval to list your own engineering projects.' },
  { key: 'manufacturer', badge: 'Manufacturing End Customer · Marketplace', tag: 'End Customer', icon: 'factory', title: 'Manufacturing Companies', text: 'Browse and purchase from all approved Vendors, Pines providers, and SIs.' },
];
const FILTERS = [['all', 'All'], ['hardware', 'Hardware'], ['software', 'Software'], ['service', 'Services']];

export default function Marketplace() {
  const { user } = useAuth();
  const toast = useToast();
  const [role, setRole] = useState('si');
  const [filter, setFilter] = useState('all');
  const { listings, error, reload } = useListings();
  const actions = useMarketActions({ buyerRole: role });
  const location = useLocation();

  useEffect(() => {
    if (location.hash === '#my-listings') setTimeout(() => document.getElementById('my-listings')?.scrollIntoView({ behavior: 'smooth' }), 300);
  }, [location.hash]);

  const shown = useMemo(() => (listings || []).filter((l) => filter === 'all'
    || (filter === 'hardware' ? ['hardware', 'product'].includes(l.itemType) : l.itemType === filter)), [listings, filter]);
  const r = ROLES.find((x) => x.key === role);

  async function hide(l) {
    try { await adminSetListingHidden(l.id, true); toast(`"${l.title}" hidden from the marketplace.`); reload(); } catch (e) { toast(e.message, 'error'); }
  }

  return (
    <PageShell section="Marketplace" action={
      <button type="button" onClick={actions.openInbox} aria-label="Chat" className="jt-btn-secondary"><Icon name="chat" /><span className="hidden sm:inline">Chat</span></button>
    }>
      <section className="flex flex-col gap-gutter-sm animate-fade-up">
        <span className="font-mono text-label-sm text-light-tertiary">UNIFIED MARKETPLACE · BUYERS, RESELLERS &amp; END CUSTOMERS</span>
        <h1 className="font-display text-display-lg-mobile md:text-display-lg text-light-on-surface">All Providers Marketplace</h1>
        <p className="font-body text-body-lg text-light-on-surface-variant max-w-3xl text-pretty">
          System Houses &amp; SIs, Engineers, and Manufacturing End Customers can browse Jaipur Technology&apos;s own services and every approved provider&apos;s Software, Hardware, and Services here. You buy from Jaipur Technology, which works with the provider for you, so there is one place to pay, track and get support. Sign in is required to buy.
        </p>
      </section>

      <section aria-label="Who is buying" className="flex flex-col gap-gutter-md">
        <span className="self-start px-gutter-md py-1 rounded-full bg-light-tertiary-container text-light-on-tertiary-container font-label text-label-sm">{r.badge}</span>
        <div className="grid grid-cols-1 md:grid-cols-3 gap-gutter-md">
          {ROLES.map((x, i) => (
            <button key={x.key} type="button" onClick={() => setRole(x.key)} aria-pressed={role === x.key}
              style={{ animationDelay: `${i * 60}ms` }}
              className={`text-left jt-card p-gutter-lg flex flex-col gap-gutter-sm transition-transform duration-state-change ease-state-change hover:-translate-y-0.5 active:scale-[0.99] animate-fade-up ${role === x.key ? 'border-2 border-light-tertiary' : 'border border-light-outline-variant'}`}>
              <div className="flex items-center justify-between">
                <Icon name={x.icon} className="text-[24px] text-light-tertiary" />
                <span className="font-mono text-label-sm text-light-on-surface-variant">{x.tag}</span>
              </div>
              <h2 className="font-title text-title-lg text-light-on-surface">{x.title}</h2>
              <p className="font-body text-body-sm text-light-on-surface-variant">{x.text}</p>
            </button>
          ))}
        </div>
      </section>

      <section aria-labelledby="mkt-heading" className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-lg">
        <div className="flex flex-wrap items-end justify-between gap-gutter-md">
          <div className="flex flex-col gap-gutter-xs">
            <h2 id="mkt-heading" className="font-title text-title-lg text-light-on-surface">All Providers Products &amp; Services</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">Browse all approved Vendor software/hardware, Pines services, and SI offerings. Sign in to complete a purchase.</p>
          </div>
          <Segmented value={filter} onChange={setFilter} options={FILTERS} />
        </div>
        <FormError error={error} />
        {!listings && !error && <p className="font-body text-body-sm text-light-on-surface-variant">Loading the marketplace…</p>}
        {listings && shown.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">No approved offerings here yet.</p>}
        <ShowMore items={shown} resetKey={filter} label="offerings">{(visible) => (
          <div id="marketplace-grid" className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-gutter-md">
            {visible.map((l) => (
              <ListingCard key={l.id} listing={l} onBuy={actions.onBuy} onEnquire={actions.onEnquire} onChat={actions.onChat}
                adminAction={user?.role === 'superadmin' ? (
                  <button type="button" onClick={() => hide(l)} className="font-label text-label-sm text-light-error hover:underline">Hide</button>
                ) : null} />
            ))}
          </div>
        )}</ShowMore>
      </section>

      {role !== 'manufacturer' && <ResellerPanel role={role} onChanged={reload} />}
      {actions.Dialogs}
    </PageShell>
  );
}

function ResellerPanel({ role, onChanged }) {
  const { user } = useAuth();
  const toast = useToast();
  const location = useLocation();
  const [status, setStatus] = useState(undefined);
  const [mine, setMine] = useState([]);
  const [error, setError] = useState('');
  const [open, setOpen] = useState(false);
  const [req, setReq] = useState({ org: '', gst: '' });
  const [form, setForm] = useState({ title: '', itemType: 'service', price: '', pillar: '', summary: '', audiences: ALL_AUDIENCES });
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    if (!user || user.role === 'partner') return;
    try {
      const s = await mySellerStatus();
      setStatus(s.reseller);
      setMine((await getMyListings(user.id)).filter((l) => l.kind === 'reseller'));
    } catch (e) { setError(e.message); }
  }, [user]);
  useEffect(() => { load(); }, [load]);
  useEffect(() => { setReq((r) => ({ ...r, org: r.org || user?.company || '' })); }, [user]);

  const approved = ['staff', 'superadmin'].includes(user?.role) || status?.status === 'approved';
  const pending = status?.status === 'pending';

  async function sendRequest(e) {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      await requestSellerAccess('reseller', { org: req.org, gst: req.gst, focus: role === 'engineer' ? 'Field Engineer' : 'System House / SI', note: 'List own Services & Products in Marketplace' });
      toast('Your provider application was sent to the Jaipur Technology Superadmin.');
      load();
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  async function publish(e) {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      if (form.audiences.length === 0) throw new Error('Pick at least one kind of business who can see it.');
      const l = await saveListing({ kind: 'reseller', itemType: form.itemType, title: form.title, price: form.price, pillar: form.pillar, summary: form.summary, audiences: form.audiences, category: form.itemType === 'service' ? 'Turnkey Projects' : 'Resale Products' });
      toast(`"${l.title}" published to your page & Marketplace.`);
      setForm({ title: '', itemType: 'service', price: '', pillar: '', summary: '', audiences: ALL_AUDIENCES });
      setOpen(false);
      load(); onChanged();
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  async function toggle(l) {
    try { await setListingActive(l.id, !l.active); load(); onChanged(); } catch (err) { toast(err.message, 'error'); }
  }
  async function remove(l) {
    if (!window.confirm(`Delete "${l.title}" from the marketplace? This cannot be undone.`)) return;
    try { await deleteListing(l.id); toast('Listing deleted.'); load(); onChanged(); } catch (err) { toast(err.message, 'error'); }
  }
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }));

  return (
    <section id="my-listings" aria-labelledby="reseller-heading" className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-lg scroll-mt-24">
      <div className="flex flex-wrap items-start justify-between gap-gutter-md">
        <div className="flex flex-col gap-gutter-xs">
          <span className="font-mono text-label-sm text-light-tertiary">MY PROJECTS &amp; RESELLER LISTINGS · SUPERADMIN APPROVAL</span>
          <h2 id="reseller-heading" className="font-title text-title-lg text-light-on-surface">My Listed Services &amp; Products</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant max-w-2xl">System Houses, SIs, and Engineers can list their own projects here (not others&apos;) once approved by Superadmin.</p>
        </div>
        {user && approved && (
          <button type="button" onClick={() => setOpen((o) => !o)} className="jt-btn-primary">{open ? 'Cancel' : '+ List My Project'}</button>
        )}
        {user && !approved && pending && <button type="button" disabled className="jt-btn-secondary">Awaiting Superadmin Approval</button>}
      </div>

      {!user && (
        <p className="font-body text-body-md text-light-on-surface-variant">
          <Link to="/login" state={{ from: location.pathname + '#my-listings' }} className="text-light-primary font-label hover:underline">Sign in</Link> to request reseller access or manage your listings.
        </p>
      )}
      {user?.role === 'partner' && <p className="font-body text-body-sm text-light-on-surface-variant">Partner bank accounts cannot list in the marketplace.</p>}
      <FormError error={error} />

      {user && user.role !== 'partner' && status !== undefined && !approved && !pending && (
        <form onSubmit={sendRequest} className="grid grid-cols-1 md:grid-cols-3 gap-gutter-md items-end">
          {status && ['rejected', 'revoked'].includes(status.status) && (
            <p className="md:col-span-3 font-body text-body-sm text-light-error">
              Your last request was {status.status}{status.note ? `: ${status.note}` : '.'} You can send a new one.
            </p>
          )}
          <Field label="Company / Firm Name" htmlFor="res-org"><input id="res-org" required minLength={2} maxLength={160} value={req.org} onChange={(e) => setReq({ ...req, org: e.target.value })} className="jt-input" /></Field>
          <Field label="GST / Registration ID" htmlFor="res-gst"><input id="res-gst" maxLength={40} value={req.gst} onChange={(e) => setReq({ ...req, gst: e.target.value })} className="jt-input" placeholder="Optional" /></Field>
          <button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Sending…' : 'Request Reseller Access'}</button>
        </form>
      )}

      {open && approved && (
        <form onSubmit={publish} className="grid grid-cols-1 md:grid-cols-4 gap-gutter-md items-end animate-fade-up">
          <Field label="Project / Service / Product Name" htmlFor="res-title"><input id="res-title" required minLength={3} maxLength={140} value={form.title} onChange={set('title')} className="jt-input" /></Field>
          <Field label="Listing Type" htmlFor="res-kind">
            <select id="res-kind" value={form.itemType} onChange={set('itemType')} className="jt-input">
              {SELLER.reseller.itemTypes.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
            </select>
          </Field>
          <Field label="Rate / Price" htmlFor="res-price"><input id="res-price" required maxLength={60} value={form.price} onChange={set('price')} className="jt-input" placeholder="₹75,000 / bay" /></Field>
          <Field label="Section" htmlFor="res-pillar">
            <select id="res-pillar" value={form.pillar} onChange={set('pillar')} className="jt-input">
              <option value="">Marketplace only</option>
              {['grow', 'run', 'visibility', 'finance'].map((p) => <option key={p} value={p}>{PILLAR_LABEL[p]}</option>)}
            </select>
          </Field>
          <div className="md:col-span-4">
            <AudiencePicker id="res-aud" value={form.audiences} onChange={(a) => setForm({ ...form, audiences: a })}
              hint="Only the kinds of business you tick can see, order or ask about it." />
          </div>
          <div className="md:col-span-3">
            <Field label="Short Description" htmlFor="res-summary"><input id="res-summary" maxLength={600} value={form.summary} onChange={set('summary')} className="jt-input" placeholder="Scope, standards, delivery time" /></Field>
          </div>
          <button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Publishing…' : 'Publish'}</button>
        </form>
      )}

      {mine.length > 0 && (
        <ShowMore items={mine} label="listings">{(visible) => (
          <div className="grid grid-cols-1 md:grid-cols-3 gap-gutter-md">
            {visible.map((l) => (
              <article key={l.id} className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-xs">
                <div className="flex items-center justify-between gap-gutter-sm">
                  <span className="font-mono text-label-sm text-light-tertiary">{(TYPE_LABEL[l.itemType] || '').toUpperCase()} · {role === 'engineer' ? 'ENGINEER' : 'SI'}</span>
                  <span className={`font-mono text-label-sm ${l.active && !l.hiddenByAdmin ? 'text-light-secondary' : 'text-light-on-surface-variant'}`}>
                    {l.hiddenByAdmin ? 'HIDDEN BY ADMIN' : l.active ? 'ACTIVE' : 'PAUSED'}
                  </span>
                </div>
                <h3 className="font-title text-title-md text-light-on-surface">{l.title}</h3>
                <p className="font-body text-body-sm text-light-on-surface-variant">Owner: My Account · {l.price}{l.audiences ? ` · Seen by ${audienceText(l.audiences, AUDIENCE_SHORT)}` : ''}</p>
                <div className="flex gap-gutter-md pt-gutter-xs">
                  <button type="button" onClick={() => toggle(l)} className="font-label text-label-sm text-light-on-surface-variant hover:text-light-primary">{l.active ? 'Pause' : 'Resume'}</button>
                  <button type="button" onClick={() => remove(l)} className="font-label text-label-sm text-light-error hover:underline">Delete</button>
                </div>
              </article>
            ))}
          </div>
        )}</ShowMore>
      )}
      {user && approved && mine.length === 0 && !open && <p className="font-body text-body-sm text-light-on-surface-variant">You have no listings yet. Use + List My Project to add one.</p>}
      {status && <div className="flex items-center gap-gutter-sm"><span className="font-label text-label-sm text-light-on-surface-variant">Reseller access:</span><StatusBadge status={status.status} /></div>}
    </section>
  );
}
