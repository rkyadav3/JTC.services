import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from './Icon.jsx';
import Segmented from './Segmented.jsx';
import { StatusBadge } from './Badges.jsx';
import { FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import { timeAgo } from '../lib/format.js';
import { SELLER, adminDecideSeller, adminSellerRequests } from '../lib/market.js';
import { useAuth } from '../lib/auth.jsx';
import { ShowMore } from './ShowMore.jsx';

export function MarketplaceLinks() {
  const cards = [
    { to: '/pines', eyebrow: 'PINES DASHBOARD', title: 'List Services', text: 'Manage engineering, automation, and AMC service listings.', icon: 'engineering', tone: 'text-light-primary' },
    { to: '/vendor', eyebrow: 'VENDOR DASHBOARD', title: 'Software & Hardware', text: 'Vendors list software and hardware products by category.', icon: 'inventory_2', tone: 'text-light-secondary' },
    { to: '/marketplace', eyebrow: 'BUYERS DASHBOARD', title: 'SIs, Engineers & Plants', text: 'System Houses, Engineers (Reseller/Vendor mode), and End Customers.', icon: 'storefront', tone: 'text-light-tertiary' },
  ];
  return (
    <section aria-label="Partner Solutions dashboards" className="grid grid-cols-1 md:grid-cols-3 gap-gutter-lg">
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
  const { user } = useAuth();
  const isSuper = user?.role === 'superadmin';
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
          <h2 id="roles-heading" className="font-title text-title-lg text-light-on-surface">Provider Applications (Type 1)</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant max-w-2xl">
            Freelancers and organizations apply to sell as Vendors (software and hardware), Pines providers (services) or System Houses and Resellers. Approving turns the login into a provider with its own dashboard. Only the Superadmin decides.
            <span className="ml-gutter-sm font-mono text-label-sm text-light-primary">RBAC Gate</span>
          </p>
        </div>
        <Segmented value={view} onChange={setView} options={[['pending', `Pending (${pending})`], ['approved', 'Approved'], ['all', 'All']]} />
      </div>
      <FormError error={error} />
      {items && shown.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">{view === 'pending' ? 'No requests waiting for you.' : 'Nothing here yet.'}</p>}
      <ShowMore items={shown} label="requests">{(visible) => (
        <div className="grid grid-cols-1 md:grid-cols-3 gap-gutter-md">
          {visible.map((a) => (
            <article key={a.id} className="rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col justify-between gap-gutter-md animate-fade-up">
              <div className="flex flex-col gap-gutter-xs">
                <div className="flex items-center justify-between gap-gutter-sm">
                  <span className="px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low font-label text-label-sm text-light-on-surface">{KIND_BADGE[a.kind]} · {a.providerKind === 'freelancer' ? 'Engineer or freelancer' : 'System house or company'}</span>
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
                {isSuper && a.status === 'pending' && <>
                  <button type="button" onClick={() => decide(a, 'approve')} className="flex-1 jt-btn-primary">Approve</button>
                  <button type="button" onClick={() => decide(a, 'reject')} className="jt-btn-secondary">Reject</button>
                </>}
                {isSuper && a.status === 'approved' && <button type="button" onClick={() => decide(a, 'revoke')} className="jt-btn-secondary text-light-error">Revoke</button>}
                <button type="button" onClick={() => onChat(a.user)} className="jt-btn-soft" aria-label={`Chat with ${a.user?.name}`}><Icon name="chat" className="text-[16px]" /></button>
              </div>
            </article>
          ))}
        </div>
      )}</ShowMore>
    </section>
  );
}
