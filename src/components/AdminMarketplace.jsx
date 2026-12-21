import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from './Icon.jsx';
import Segmented from './Segmented.jsx';
import { StatusBadge } from './Badges.jsx';
import { FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import { timeAgo } from '../lib/format.js';
import { SELLER, adminDecideSeller, adminListings, adminMarketRequests, adminSellerRequests, adminSetListingHidden, openChatWith } from '../lib/market.js';

export function MarketplaceLinks() {
  const cards = [
    { to: '/pines', eyebrow: 'PINES DASHBOARD', title: 'List Services', text: 'Manage engineering, automation, and AMC service listings.', icon: 'engineering', tone: 'text-light-primary' },
    { to: '/vendor', eyebrow: 'VENDOR DASHBOARD', title: 'Software & Hardware', text: 'Vendors list software and hardware products by category.', icon: 'inventory_2', tone: 'text-light-secondary' },
    { to: '/marketplace', eyebrow: 'BUYERS DASHBOARD', title: 'SIs, Engineers & Plants', text: 'System Houses, Engineers (Reseller/Vendor mode), and End Customers.', icon: 'storefront', tone: 'text-light-tertiary' },
  ];
  return (
    <section aria-label="Marketplace dashboards" className="grid grid-cols-1 md:grid-cols-3 gap-gutter-lg">
      {cards.map((c, i) => (
        <Link key={c.to} to={c.to} style={{ animationDelay: `${i * 60}ms` }}
          className="jt-card p-gutter-lg border border-light-outline-variant flex items-start gap-gutter-md transition-transform duration-state-change ease-state-change hover:-translate-y-0.5 active:scale-[0.99] animate-fade-up">
          <Icon name={c.icon} className={`text-[28px] ${c.tone}`} />
          <div className="flex flex-col gap-gutter-xs">
            <span className={`font-mono text-label-sm ${c.tone}`}>{c.eyebrow}</span>
            <h2 className="font-title text-title-md text-light-on-surface">{c.title}</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">{c.text}</p>
          </div>
        </Link>
      ))}
    </section>
  );
}

const KIND_BADGE = { vendor: 'Vendor (SW & HW)', pines: 'Pines Provider', reseller: 'Reseller / SI / Eng' };

export function RoleApprovals({ onChat }) {
  const toast = useToast();
  const [items, setItems] = useState(null);
  const [view, setView] = useState('pending');
  const [error, setError] = useState('');
  const load = useCallback(async () => {
    try { setItems(await adminSellerRequests()); setError(''); } catch (e) { setError(e.message); }
  }, []);
  useEffect(() => { load(); }, [load]);
  async function decide(a, decision) {
    let note = '';
    if (decision !== 'approve') {
      note = window.prompt(decision === 'reject' ? 'Reason for rejecting (the applicant sees this):' : 'Reason for revoking access (the provider sees this):') ?? null;
      if (note === null) return;
    }
    try {
      await adminDecideSeller(a.id, decision, note);
      toast(decision === 'approve' ? `Approved ${a.orgName} for ${SELLER[a.kind].label} publishing.` : decision === 'reject' ? `Rejected ${a.orgName}'s request.` : `Revoked ${a.orgName}'s access; their listings are hidden.`);
      load();
    } catch (e) { toast(e.message, 'error'); }
  }
  const shown = (items || []).filter((a) => (view === 'pending' ? a.status === 'pending' : view === 'approved' ? a.status === 'approved' : true));
  const pending = (items || []).filter((a) => a.status === 'pending').length;
  return (
    <section aria-labelledby="roles-heading" className="jt-section-card">
      <div className="flex flex-wrap items-end justify-between gap-gutter-md">
        <div>
          <h2 id="roles-heading" className="font-title text-title-lg text-light-on-surface">Role Access &amp; Publishing Approvals</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant max-w-2xl">
            Vendors (Software &amp; Hardware), Pines Providers, and System Houses/Resellers require Superadmin approval before listing on their own dashboard.
            <span className="ml-gutter-sm font-mono text-label-sm text-light-primary">RBAC Gate</span>
          </p>
        </div>
        <Segmented value={view} onChange={setView} options={[['pending', `Pending (${pending})`], ['approved', 'Approved'], ['all', 'All']]} />
      </div>
      <FormError error={error} />
      {items && shown.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">{view === 'pending' ? 'No requests waiting for you.' : 'Nothing here yet.'}</p>}
      <div className="grid grid-cols-1 md:grid-cols-3 gap-gutter-md">
        {shown.map((a) => (
          <article key={a.id} className="rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col justify-between gap-gutter-md animate-fade-up">
            <div className="flex flex-col gap-gutter-xs">
              <div className="flex items-center justify-between gap-gutter-sm">
                <span className="px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low font-label text-label-sm text-light-on-surface">{KIND_BADGE[a.kind]}</span>
                <StatusBadge status={a.status} />
              </div>
              <h3 className="font-title text-title-md text-light-on-surface">{a.orgName}</h3>
              <p className="font-body text-body-sm text-light-on-surface-variant">
                {a.user?.name} · {a.user?.email}{a.focus ? ` · ${a.focus}` : ''}{a.gstId ? ` · GST ${a.gstId}` : ''}
              </p>
              {a.note && <p className="font-body text-body-sm text-light-on-surface">“{a.note}”</p>}
              <p className="font-body text-body-sm text-light-on-surface-variant">Requested {timeAgo(a.createdAt)}{a.decidedByName ? ` · decided by ${a.decidedByName}` : ''}</p>
            </div>
            <div className="flex gap-gutter-sm">
              {a.status === 'pending' && <>
                <button type="button" onClick={() => decide(a, 'approve')} className="flex-1 jt-btn-primary">Approve</button>
                <button type="button" onClick={() => decide(a, 'reject')} className="jt-btn-secondary">Reject</button>
              </>}
              {a.status === 'approved' && <button type="button" onClick={() => decide(a, 'revoke')} className="jt-btn-secondary text-light-error">Revoke</button>}
              <button type="button" onClick={() => onChat(a.user)} className="jt-btn-soft" aria-label={`Chat with ${a.user?.name}`}><Icon name="chat" className="text-[16px]" /></button>
            </div>
          </article>
        ))}
      </div>
    </section>
  );
}

export function MarketOrders({ onChat }) {
  const toast = useToast();
  const [orders, setOrders] = useState(null);
  const [listings, setListings] = useState([]);
  const [tab, setTab] = useState('orders');
  const [error, setError] = useState('');
  const load = useCallback(async () => {
    try { const [o, l] = await Promise.all([adminMarketRequests(), adminListings()]); setOrders(o); setListings(l); setError(''); } catch (e) { setError(e.message); }
  }, []);
  useEffect(() => { load(); }, [load]);
  async function hide(l, hidden) {
    try { await adminSetListingHidden(l.id, hidden); toast(hidden ? `"${l.title}" hidden from the marketplace.` : `"${l.title}" visible again.`); load(); } catch (e) { toast(e.message, 'error'); }
  }
  return (
    <section aria-labelledby="mkt-admin-heading" className="jt-section-card">
      <div className="flex flex-wrap items-end justify-between gap-gutter-md">
        <div>
          <h2 id="mkt-admin-heading" className="font-title text-title-lg text-light-on-surface">Marketplace Orders &amp; Listings</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Every purchase order and enquiry between buyers and providers, and every listing, with the option to hide one.</p>
        </div>
        <Segmented value={tab} onChange={setTab} options={[['orders', `Orders & Enquiries${orders ? ` (${orders.length})` : ''}`], ['listings', `Listings (${listings.length})`]]} />
      </div>
      <FormError error={error} />
      {tab === 'orders' && (
        <div className="overflow-x-auto">
          <table className="w-full text-left">
            <thead>
              <tr className="border-b border-light-outline-variant font-label text-label-sm text-light-on-surface-variant">
                <th className="py-gutter-sm pr-gutter-md">REF</th><th className="py-gutter-sm pr-gutter-md">BUYER</th><th className="py-gutter-sm pr-gutter-md">OFFERING &amp; PROVIDER</th>
                <th className="py-gutter-sm pr-gutter-md">STATUS</th><th className="py-gutter-sm pr-gutter-md">PLACED</th><th className="py-gutter-sm text-right">ACTION</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-light-outline-variant">
              {orders?.length === 0 && <tr><td colSpan={6} className="py-gutter-md font-body text-body-md text-light-on-surface-variant">No marketplace orders yet.</td></tr>}
              {orders?.map((o) => (
                <tr key={o.id} className="align-top">
                  <td className="py-gutter-md pr-gutter-md font-mono text-label-md text-light-on-surface whitespace-nowrap">#{o.ref}<br /><span className="font-label text-label-sm text-light-tertiary">{o.kind === 'order' ? 'Order' : 'Enquiry'}</span></td>
                  <td className="py-gutter-md pr-gutter-md"><p className="font-label text-label-md text-light-on-surface">{o.buyer?.name}</p><p className="font-body text-body-sm text-light-on-surface-variant">{o.company}</p></td>
                  <td className="py-gutter-md pr-gutter-md"><p className="font-body text-body-md text-light-on-surface">{o.title}</p><p className="font-body text-body-sm text-light-on-surface-variant">{o.provider} · {o.price}</p></td>
                  <td className="py-gutter-md pr-gutter-md"><StatusBadge status={o.status} /></td>
                  <td className="py-gutter-md pr-gutter-md font-mono text-label-sm text-light-on-surface-variant whitespace-nowrap">{timeAgo(o.createdAt)}</td>
                  <td className="py-gutter-md text-right whitespace-nowrap">
                    <button type="button" onClick={() => onChat(o.buyer, o.title)} className="jt-btn-soft">Chat Buyer</button>{' '}
                    {o.seller && <button type="button" onClick={() => onChat(o.seller, o.title)} className="jt-btn-soft">Chat Seller</button>}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {tab === 'listings' && (
        <ul className="divide-y divide-light-outline-variant">
          {listings.map((l) => (
            <li key={l.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
              <div className="min-w-0">
                <p className="font-title text-title-md text-light-on-surface">{l.title}</p>
                <p className="font-body text-body-sm text-light-on-surface-variant">{l.provider} · {SELLER[l.kind]?.label} · {l.price}{l.active ? '' : ' · paused by owner'}</p>
              </div>
              <button type="button" onClick={() => hide(l, !l.hiddenByAdmin)} className={l.hiddenByAdmin ? 'jt-btn-soft' : 'jt-btn-secondary text-light-error'}>
                {l.hiddenByAdmin ? 'Show Again' : 'Hide'}
              </button>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}

export async function adminOpenChat(user, topic, setChat, toast) {
  if (!user?.id) return;
  try { setChat({ threadId: await openChatWith(user.id, topic || 'Jaipur Technology Superadmin') }); } catch (e) { toast(e.message, 'error'); }
}
