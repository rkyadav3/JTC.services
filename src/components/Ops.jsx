// Operations Center panels for Jaipur Technology (staff and Superadmin).
// Rules R2.1 (forwarding), R4 (tracking), R5 (support), R7 (email), R1.6 (provider duties).
import { useCallback, useEffect, useState } from 'react';
import Icon from './Icon.jsx';
import { INSTITUTION_LABEL } from '../lib/offerings.js';
import Segmented from './Segmented.jsx';
import Drawer, { Modal } from './Drawer.jsx';
import Timeline from './Timeline.jsx';
import { Field, FormError } from './Field.jsx';
import { StatusBadge } from './Badges.jsx';
import { useToast } from './Toast.jsx';
import { DeliveryCard, Empty, ProjectCard, ServiceCard, StatTile, TicketCard } from './Work.jsx';
import { useAuth } from '../lib/auth.jsx';
import { supabase } from '../lib/supabase.js';
import { formatDateTime, timeAgo } from '../lib/format.js';
import { adminListings, adminMarketRequests, adminSetListingHidden, SELLER } from '../lib/market.js';
import {
  adminFindWork,
  CAPABILITIES, PRIORITIES, SUPPORT_SCOPES, adminAttention, adminDeliveries, adminEmailLog, adminHandleMarketRequest, adminProfileActivity,
  adminProjects, adminRetryEmail, adminSendTestEmail, adminServices, adminSetProviderProfile, adminTickets, adminTracking, adminTrackingCustomers, getSettings,
  openOrderChat, openProjectChat, runHealthCheck, saveSettings, teamAssignShipper, teamCreateDelivery, teamFindPeople, teamOpenDirectChat,
  teamSaveProject, teamSaveService, teamSetPayout, teamUpdateTicket,
} from '../lib/platform.js';
import { ShowMore } from './ShowMore.jsx';

function useLoad(fn, deps = []) {
  const [data, setData] = useState(null);
  const [error, setError] = useState('');
  const load = useCallback(async () => {
    try { setData(await fn()); setError(''); } catch (e) { setError(e.message); }
  }, deps); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { load(); }, [load]);
  return { data, error, reload: load, setData };
}

function Heading({ id, title, text, children }) {
  return (
    <div className="flex flex-wrap items-end justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
      <div className="flex flex-col gap-gutter-xs max-w-3xl">
        <h2 id={id} className="font-title text-title-lg text-light-on-surface">{title}</h2>
        {text && <p className="font-body text-body-sm text-light-on-surface-variant">{text}</p>}
      </div>
      {children}
    </div>
  );
}

// Pick a person by search. role: customer | provider | partner | team | any
export function PersonPicker({ id, label, role, value, onChange, allowNone, noneLabel = 'Jaipur Technology' }) {
  const [q, setQ] = useState('');
  const [list, setList] = useState([]);
  useEffect(() => {
    let alive = true;
    const t = setTimeout(() => { teamFindPeople(role, q).then((l) => alive && setList(l)).catch(() => {}); }, 200);
    return () => { alive = false; clearTimeout(t); };
  }, [q, role]);
  const current = list.find((p) => p.id === value);
  return (
    <Field label={label} htmlFor={id}>
      <div className="flex flex-col gap-gutter-xs">
        <input aria-label={`Search ${label}`} value={q} onChange={(e) => setQ(e.target.value)} placeholder="Type to search" className="jt-input" />
        <select id={id} value={value || ''} onChange={(e) => onChange(e.target.value || null)} className="jt-input">
          {allowNone ? <option value="">{noneLabel}</option> : <option value="">Pick one…</option>}
          {value && !current && <option value={value}>Current choice</option>}
          {list.map((p) => <option key={p.id} value={p.id}>{p.name} · {p.company || p.email}{p.provider?.supportScopes?.length ? ` (duties: ${p.provider.supportScopes.join(', ')})` : ''}</option>)}
        </select>
      </div>
    </Field>
  );
}

// ───────── Attention + tracking (Rules R4.5) ─────────

export function AttentionStrip({ onGo }) {
  const { data } = useLoad(adminAttention);
  if (!data) return null;
  const items = [
    ['ordersToForward', 'Orders to check and forward', 'orders', 'shopping_cart'],
    ['loansToRoute', 'Loans to route to a bank', 'requests', 'account_balance'],
    ['enquiriesNew', 'New enquiries', 'requests', 'inbox'],
    ['briefsReady', 'Briefs ready for a proposal', 'requests', 'description'],
    ['proposalsDeclined', 'Proposals declined', 'requests', 'thumb_down'],
    ['meetingRequests', 'Meeting requests to schedule', 'meetings', 'event'],
    ['meetingsToday', 'Meetings today', 'meetings', 'videocam'],
    ['providerApplications', 'Provider applications', 'requests', 'how_to_reg'],
    ['ticketsOverdue', 'Tickets past their reply time', 'support', 'alarm'],
    ['ticketsOpen', 'Open tickets', 'support', 'confirmation_number'],
    ['chatsAwaiting', 'Chats waiting for a reply', 'chat', 'forum'],
    ['servicesDown', 'Services down or degraded', 'services', 'monitor_heart'],
    ['deliveriesFailed', 'Failed deliveries', 'deliveries', 'local_shipping'],
    ['projectsInReview', 'Projects waiting for the customer', 'projects', 'rate_review'],
    ['emailsFailed', 'Emails that failed', 'email', 'mail'],
    ['problemsNew', 'New problems from businesses', 'problems', 'report'],
    ['problemsDeclined', 'Offers the client declined', 'problems', 'thumb_down'],
    ['quotesIn', 'Quote requests with quotes in', 'sourcing', 'request_quote'],
    ['dealsToStart', 'Deals signed, ready to start', 'deals', 'handshake'],
    ['dealsInQuality', 'Deals in quality check', 'deals', 'fact_check'],
    ['engineerRequests', 'Engineer visits to book', 'engineers', 'engineering'],
    ['resaleOrdersNew', 'Partner resale orders', 'catalog', 'storefront'],
  ].filter(([k]) => data[k] > 0);
  return (
    <section aria-label="Needs attention" className="jt-card p-gutter-lg flex flex-col gap-gutter-sm animate-fade-up">
      <h2 className="font-title text-title-md text-light-on-surface">Needs attention</h2>
      {items.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">Nothing is waiting on the team right now.</p>}
      <div className="flex flex-wrap gap-gutter-sm">
        {items.map(([k, label, tab, icon]) => (
          <button key={k} type="button" onClick={() => onGo(tab)} className="inline-flex items-center gap-gutter-xs px-gutter-md py-1.5 rounded-full bg-light-surface-container-low hover:bg-light-surface-container font-label text-label-md text-light-on-surface">
            <Icon name={icon} className="text-[18px] text-light-primary" /><span className="font-mono tabular-nums">{data[k]}</span> {label}
          </button>
        ))}
      </div>
    </section>
  );
}

function Counts({ title, data }) {
  const entries = Object.entries(data || {});
  return (
    <div className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-xs">
      <h3 className="font-label text-label-lg text-light-on-surface">{title}</h3>
      {entries.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">None yet.</p>}
      <ul className="flex flex-wrap gap-gutter-xs">
        {entries.map(([k, v]) => <li key={k} className="inline-flex items-center gap-1"><StatusBadge status={k} /><span className="font-mono text-label-sm tabular-nums">{v}</span></li>)}
      </ul>
    </div>
  );
}

// The busiest customers load only when this view opens, so the Tracking tab stays fast at 1 lakh customers.
function CustomersTracking({ onPick }) {
  const { data, error } = useLoad(adminTrackingCustomers);
  return (
    <div className="flex flex-col gap-gutter-sm">
      <p className="font-body text-body-sm text-light-on-surface-variant">The 200 busiest customers of the last 90 days. To find anyone else, use Find above or the Users tab.</p>
      <FormError error={error} />
      {!data && !error && <p className="font-body text-body-sm text-light-on-surface-variant">Loading customers…</p>}
      {data && data.length === 0 && <Empty>No customer activity in the last 90 days.</Empty>}
      {data && data.length > 0 && (
        <ShowMore items={data} label="customers">{(visible) => (
          <div className="overflow-x-auto">
            <table className="w-full text-left min-w-[860px]">
              <thead><tr className="border-b border-light-outline-variant font-label text-label-sm text-light-on-surface-variant">
                {['CUSTOMER', 'ENQUIRIES', 'LOANS', 'ORDERS', 'PROJECTS', 'SERVICES', 'OPEN TICKETS', 'LAST ACTIVE', ''].map((h) => <th key={h} className="py-gutter-sm pr-gutter-md">{h}</th>)}
              </tr></thead>
              <tbody className="divide-y divide-light-outline-variant">
                {visible.map((c) => (
                  <tr key={c.id}>
                    <td className="py-gutter-sm pr-gutter-md"><p className="font-label text-label-md text-light-on-surface">{c.name}</p><p className="font-body text-body-sm text-light-on-surface-variant">{c.company}</p></td>
                    {[c.enquiries, c.loans, c.orders, c.projects, c.services, c.ticketsOpen].map((v, i) => <td key={i} className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{v}</td>)}
                    <td className="py-gutter-sm pr-gutter-md font-mono text-label-sm text-light-on-surface-variant">{timeAgo(c.lastSeenAt)}</td>
                    <td className="py-gutter-sm text-right"><button type="button" onClick={() => onPick(c.id)} className="jt-btn-soft">Details</button></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}</ShowMore>
      )}
    </div>
  );
}

export function TrackingPanel({ onChat }) {
  const { data, error } = useLoad(adminTracking);
  const [view, setView] = useState('providers');
  const [person, setPerson] = useState(null);
  const p = data?.people || {};
  return (
    <section aria-labelledby="tracking-heading" className="jt-section-card">
      <Heading id="tracking-heading" title="Tracking: Every Profile and Where Its Work Stands"
        text="As Jaipur Technology, see each provider, bank and customer: how many orders, projects, applications, deliveries, services and tickets they have, and what stage each is at.">
        <Segmented value={view} onChange={setView} options={[['providers', 'Providers'], ['banks', 'Banks & NBFCs'], ['customers', 'Customers'], ['pipeline', 'Pipeline']]} />
      </Heading>
      <FormError error={error} />
      {data && (
        <div className="grid grid-cols-2 md:grid-cols-5 gap-gutter-md">
          <StatTile icon="person" label="Type 2 · Customers" value={p.customer || 0} />
          <StatTile icon="engineering" label="Type 1 · Providers" value={p.provider || 0} tone="text-light-secondary" />
          <StatTile icon="account_balance" label="Type 1 · Bank officers" value={p.partner || 0} tone="text-light-tertiary" />
          <StatTile icon="badge" label="Type 3 · Team" value={(p.staff || 0) + (p.superadmin || 0)} />
          <StatTile icon="bolt" label="Active in 15 min" value={data.activeNow} tone="text-success" />
        </div>
      )}
      {data && view === 'providers' && (
        <ShowMore items={data.providers} label="providers">{(visible) => (
          <div className="overflow-x-auto">
            <table className="w-full text-left min-w-[980px]">
              <thead><tr className="border-b border-light-outline-variant font-label text-label-sm text-light-on-surface-variant">
                {['PROVIDER', 'TYPE & DUTIES', 'LISTINGS', 'ORDERS (NEW / OPEN / DONE)', 'PROJECTS', 'DELIVERIES', 'SERVICES', 'TICKETS', 'PAYOUTS DUE', ''].map((h) => <th key={h} className="py-gutter-sm pr-gutter-md">{h}</th>)}
              </tr></thead>
              <tbody className="divide-y divide-light-outline-variant">
                {data.providers.length === 0 && <tr><td colSpan={10} className="py-gutter-md text-light-on-surface-variant">No providers yet.</td></tr>}
                {visible.map((r) => (
                  <tr key={r.id} className="align-top">
                    <td className="py-gutter-sm pr-gutter-md"><p className="font-label text-label-md text-light-on-surface">{r.orgName || r.company}</p><p className="font-body text-body-sm text-light-on-surface-variant">{r.name}</p></td>
                    <td className="py-gutter-sm pr-gutter-md font-body text-body-sm text-light-on-surface-variant">{r.providerKind}<br />{r.capabilities.join(', ')}{r.supportScopes.length ? <><br /><span className="text-light-tertiary">Duties: {r.supportScopes.join(', ')}</span></> : null}</td>
                    <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{r.listingsLive}</td>
                    <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{r.ordersNew} / {r.ordersAccepted} / {r.ordersFulfilled}{r.ordersWaitingForTeam ? <span className="block font-label text-label-sm text-warning">{r.ordersWaitingForTeam} with us</span> : null}</td>
                    <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{r.projectsActive} active · {r.projectsDone} done</td>
                    <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{r.deliveriesOpen} open</td>
                    <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{r.services}{r.servicesDown ? <span className="text-light-error"> · {r.servicesDown} issue</span> : ''}</td>
                    <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{r.ticketsOpen}</td>
                    <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{r.payoutsPending}</td>
                    <td className="py-gutter-sm text-right whitespace-nowrap"><button type="button" onClick={() => setPerson(r.id)} className="jt-btn-soft">Details</button></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}</ShowMore>
      )}
      {data && view === 'banks' && (
        <div className="overflow-x-auto">
          <table className="w-full text-left min-w-[860px]">
            <thead><tr className="border-b border-light-outline-variant font-label text-label-sm text-light-on-surface-variant">
              {['BANK / NBFC', 'OFFICERS', 'LIVE OFFERS', 'WITH US', 'AWAITING BANK', 'TERM SHEETS', 'APPROVED', 'DECLINED', 'AVG DECISION'].map((h) => <th key={h} className="py-gutter-sm pr-gutter-md">{h}</th>)}
            </tr></thead>
            <tbody className="divide-y divide-light-outline-variant">
              {data.banks.map((b) => (
                <tr key={b.id}>
                  <td className="py-gutter-sm pr-gutter-md"><p className="font-label text-label-md text-light-on-surface">{b.name}</p><p className="font-body text-body-sm text-light-on-surface-variant">{INSTITUTION_LABEL[b.kind] || 'Bank'}{b.active ? '' : ' · inactive'}</p></td>
                  {[b.officers, b.offersLive, b.waitingForTeam, b.awaitingBank, b.termSheets, b.approved, b.declined].map((v, i) => <td key={i} className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{v}</td>)}
                  <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{b.avgDecisionHours != null ? `${b.avgDecisionHours} h` : '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {data && view === 'customers' && <CustomersTracking onPick={setPerson} />}
      {data && view === 'pipeline' && (
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-gutter-md">
          <Counts title="Pillar enquiries" data={data.pipeline.enquiries} />
          <Counts title="Loan applications" data={data.pipeline.loans} />
          <Counts title="Partner Solutions orders" data={data.pipeline.orders} />
          <Counts title="Projects" data={data.pipeline.projects} />
          <Counts title="Deliveries" data={data.pipeline.deliveries} />
          <Counts title="Service health" data={data.pipeline.services} />
          <Counts title={`Support tickets${data.pipeline.ticketsOverdue ? ` · ${data.pipeline.ticketsOverdue} overdue` : ''}`} data={data.pipeline.tickets} />
          <Counts title="Provider applications" data={data.pipeline.providerApplications} />
          <Counts title="Emails" data={data.pipeline.emails} />
        </div>
      )}
      <PersonDrawer id={person} onClose={() => setPerson(null)} onChat={onChat} />
    </section>
  );
}

function PersonDrawer({ id, onClose, onChat }) {
  const { user } = useAuth();
  const toast = useToast();
  const [d, setD] = useState(null);
  const [duty, setDuty] = useState(null);
  useEffect(() => { setD(null); if (id) adminProfileActivity(id).then(setD).catch((e) => toast(e.message, 'error')); }, [id, toast]);
  useEffect(() => { if (d?.provider) setDuty(d.provider); }, [d]);
  const toggle = (k, v) => setDuty((x) => ({ ...x, [k]: x[k].includes(v) ? x[k].filter((y) => y !== v) : [...x[k], v] }));
  async function saveDuty() {
    try { await adminSetProviderProfile(id, duty); toast('Provider profile saved.'); setD(await adminProfileActivity(id)); } catch (e) { toast(e.message, 'error'); }
  }
  const rows = d ? [
    ['Enquiries', d.enquiries.map((e) => [e.ref, e.item, e.status])],
    ['Loan applications', d.loans.map((l) => [l.ref, `${l.offerTitle} · ${l.amountText}`, l.status])],
    ['Orders', d.orders.map((o) => [o.ref, `${o.title} · ${o.provider}`, o.status])],
    ['Projects', d.projects.map((p) => [p.ref, p.title, p.status])],
    ['Deliveries', d.deliveries.map((x) => [x.ref, x.items, x.status])],
    ['Services', d.services.map((s) => [s.ref, s.name, s.health])],
    ['Support tickets', d.tickets.map((t) => [t.ref, t.subject, t.status])],
    ['Provider applications', d.applications.map((a) => [a.kind, a.orgName, a.status])],
  ] : [];
  return (
    <Drawer open={!!id} title={d?.person?.name || 'Profile'} onClose={onClose}>
      {!d && <p className="font-body text-body-sm text-light-on-surface-variant">Loading…</p>}
      {d && (
        <>
          <p className="font-body text-body-md text-light-on-surface-variant">{d.person.company} · {d.person.email} · {d.person.role}{d.person.bank ? ` · ${d.person.bank}` : ''} · joined {timeAgo(d.person.createdAt)}</p>
          {d.person.role !== 'staff' && d.person.role !== 'superadmin' && (
            <button type="button" onClick={() => onChat(d.person)} className="jt-btn-secondary self-start"><Icon name="chat" />Message as Jaipur Technology</button>
          )}
          {duty && (
            <div className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-sm">
              <h3 className="font-label text-label-lg text-light-on-surface">Provider profile</h3>
              <Field label="Type" htmlFor="pp-kind">
                <select id="pp-kind" value={duty.providerKind} disabled={user.role !== 'superadmin'} onChange={(e) => setDuty({ ...duty, providerKind: e.target.value })} className="jt-input">
                  <option value="organization">System house or company</option><option value="freelancer">Engineer or freelancer</option>
                </select>
              </Field>
              <p className="font-label text-label-md">Offers</p>
              <div className="flex flex-wrap gap-gutter-sm">
                {CAPABILITIES.map(([v, l]) => <label key={v} className="inline-flex items-center gap-1 font-body text-body-sm"><input type="checkbox" disabled={user.role !== 'superadmin'} checked={duty.capabilities.includes(v)} onChange={() => toggle('capabilities', v)} />{l}</label>)}
              </div>
              <p className="font-label text-label-md">Support duties for Jaipur Technology (Rules R1.6)</p>
              <div className="flex flex-wrap gap-gutter-sm">
                {SUPPORT_SCOPES.map(([v, l]) => <label key={v} className="inline-flex items-center gap-1 font-body text-body-sm"><input type="checkbox" disabled={user.role !== 'superadmin'} checked={duty.supportScopes.includes(v)} onChange={() => toggle('supportScopes', v)} />{l}</label>)}
              </div>
              {user.role === 'superadmin' && <button type="button" onClick={saveDuty} className="jt-btn-primary self-start">Save Provider Profile</button>}
            </div>
          )}
          {rows.filter(([, r]) => r.length).map(([title, r]) => (
            <div key={title} className="flex flex-col gap-gutter-xs">
              <h3 className="font-label text-label-lg text-light-on-surface">{title} ({r.length})</h3>
              <ShowMore items={r}>{(visible) => (
                <ul className="flex flex-col divide-y divide-light-outline-variant">
                  {visible.map(([ref, text, status], i) => (
                    <li key={i} className="py-1.5 flex items-center justify-between gap-gutter-sm">
                      <span className="font-body text-body-sm text-light-on-surface truncate"><span className="font-mono text-light-on-surface-variant">{ref}</span> {text}</span>
                      <StatusBadge status={status} />
                    </li>
                  ))}
                </ul>
              )}</ShowMore>
            </div>
          ))}
        </>
      )}
    </Drawer>
  );
}

// ───────── Orders through Jaipur Technology (Rules R2.1, R2.2) ─────────

export function OrdersPanel({ onOpenThread, onChat }) {
  const toast = useToast();
  const { data: orders, error, reload } = useLoad(adminMarketRequests);
  const [listings, setListings] = useState([]);
  const [tab, setTab] = useState('queue');
  const [act, setAct] = useState(null); // { order, action }
  const [note, setNote] = useState('');
  useEffect(() => { adminListings().then(setListings).catch(() => {}); }, []);
  const shown = (orders || []).filter((o) => tab === 'all' || (tab === 'queue' ? o.status === 'placed' && !o.forwardedAt : tab === 'open' ? ['forwarded', 'accepted', 'placed'].includes(o.status) : o.payoutStatus === 'pending'));
  async function submit(e) {
    e.preventDefault();
    try {
      await adminHandleMarketRequest(act.order.id, act.action, note);
      toast(act.action === 'forward' ? `${act.order.ref} sent to ${act.order.provider}.` : `${act.order.ref} declined.`);
      setAct(null); setNote(''); reload();
    } catch (err) { toast(err.message, 'error'); }
  }
  async function hide(l, hidden) {
    try { await adminSetListingHidden(l.id, hidden); toast(hidden ? `"${l.title}" hidden.` : `"${l.title}" visible again.`); setListings(await adminListings()); } catch (err) { toast(err.message, 'error'); }
  }
  async function chat(o) { try { onOpenThread(await openOrderChat(o.id)); } catch (err) { toast(err.message, 'error'); } }
  async function payout(o, status) { try { await teamSetPayout('order', o.id, null, status); toast(`Payout for ${o.ref} marked ${status.replace('_', ' ')}.`); reload(); } catch (err) { toast(err.message, 'error'); } }
  const queue = (orders || []).filter((o) => o.status === 'placed' && !o.forwardedAt).length;
  return (
    <section aria-labelledby="orders-ops-heading" className="jt-section-card">
      <Heading id="orders-ops-heading" title="Partner Solutions Orders Through Jaipur Technology"
        text="Every order and enquiry comes to Jaipur Technology first. Check it, then forward it to the provider or decline it. Customers pay Jaipur Technology, and you record when each provider is paid.">
        <Segmented value={tab} onChange={setTab} options={[['queue', `To forward (${queue})`], ['open', 'Open'], ['payouts', 'Payouts due'], ['all', 'All'], ['listings', `Listings (${listings.length})`]]} />
      </Heading>
      <FormError error={error} />
      {tab !== 'listings' && (
        <ShowMore items={shown} label="orders">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {orders && shown.length === 0 && <li className="py-gutter-md font-body text-body-md text-light-on-surface-variant">Nothing here.</li>}
            {visible.map((o) => (
              <li key={o.id} className="py-gutter-md flex flex-col lg:flex-row lg:items-center justify-between gap-gutter-md">
                <div className="flex flex-col gap-gutter-xs min-w-0">
                  <span className="flex flex-wrap items-center gap-gutter-xs">
                    <span className="font-mono text-label-sm text-light-on-surface-variant">{o.ref}</span>
                    <span className="font-label text-label-sm text-light-tertiary">{o.kind === 'order' ? 'Purchase order' : 'Enquiry'}</span>
                    <StatusBadge status={o.status} />
                    {o.kind === 'order' && o.payoutStatus !== 'not_due' && <span className="font-label text-label-sm text-light-on-surface-variant">Payout: {o.payoutStatus}</span>}
                  </span>
                  <p className="font-title text-title-md text-light-on-surface">{o.title} <span className="font-body text-body-sm text-light-on-surface-variant">· {o.provider} · {o.price}</span></p>
                  <p className="font-body text-body-sm text-light-on-surface-variant">{o.buyer?.name} · {o.company} · {o.contactEmail} · {timeAgo(o.createdAt)}</p>
                  {o.notes && <p className="font-body text-body-sm text-light-on-surface">“{o.notes}”</p>}
                  {o.shipTo && <p className="font-body text-body-sm text-light-on-surface-variant">Ship to: {o.shipTo}</p>}
                </div>
                <div className="flex flex-wrap items-center gap-gutter-xs shrink-0">
                  <button type="button" onClick={() => chat(o)} className="jt-btn-soft"><Icon name="chat" />Chat</button>
                  {o.buyer && <button type="button" onClick={() => onChat(o.buyer)} className="jt-btn-soft">Message Buyer</button>}
                  {o.status === 'placed' && !o.forwardedAt && <button type="button" onClick={() => setAct({ order: o, action: 'forward' })} className="jt-btn-primary">Forward to Provider</button>}
                  {['placed', 'forwarded', 'accepted'].includes(o.status) && <button type="button" onClick={() => setAct({ order: o, action: 'decline' })} className="jt-btn-secondary">Decline</button>}
                  {o.kind === 'order' && o.payoutStatus === 'pending' && <button type="button" onClick={() => payout(o, 'paid')} className="jt-btn-secondary">Mark Provider Paid</button>}
                </div>
              </li>
            ))}
          </ul>
        )}</ShowMore>
      )}
      {tab === 'listings' && (
        <ShowMore items={listings} label="listings">{(visible) => (
          <ul className="divide-y divide-light-outline-variant">
            {visible.map((l) => (
              <li key={l.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                <div className="min-w-0">
                  <p className="font-title text-title-md text-light-on-surface">{l.title}</p>
                  <p className="font-body text-body-sm text-light-on-surface-variant">{l.provider} · {SELLER[l.kind]?.label} · {l.price}{l.active ? '' : ' · paused by owner'}</p>
                </div>
                <button type="button" onClick={() => hide(l, !l.hiddenByAdmin)} className={l.hiddenByAdmin ? 'jt-btn-soft' : 'jt-btn-secondary text-light-error'}>{l.hiddenByAdmin ? 'Show Again' : 'Hide'}</button>
              </li>
            ))}
          </ul>
        )}</ShowMore>
      )}
      <Modal open={!!act} title={act ? `${act.action === 'forward' ? 'Forward' : 'Decline'} ${act.order.ref}` : ''} onClose={() => setAct(null)}>
        {act && (
          <form onSubmit={submit} className="flex flex-col gap-gutter-md">
            <p className="font-body text-body-md text-light-on-surface-variant">
              {act.action === 'forward' ? `${act.order.provider} will see this ${act.order.kind} with the buyer's name and company, but not their email or phone.` : 'The customer sees your reason.'}
            </p>
            <Field label={act.action === 'forward' ? 'Note (optional)' : 'Reason'} htmlFor="ord-note">
              <textarea id="ord-note" rows={3} maxLength={2000} required={act.action === 'decline'} value={note} onChange={(e) => setNote(e.target.value)} className="jt-input" />
            </Field>
            <div className="flex justify-end gap-gutter-sm">
              <button type="button" onClick={() => setAct(null)} className="jt-btn-secondary">Cancel</button>
              <button type="submit" className="jt-btn-primary">{act.action === 'forward' ? 'Forward' : 'Decline'}</button>
            </div>
          </form>
        )}
      </Modal>
    </section>
  );
}

// ───────── Projects ─────────

const EMPTY_PROJECT = { id: null, customerId: null, pillar: 'grow', title: '', summary: '', status: 'planning', valueText: '', startOn: '', dueOn: '', goalMetric: '', goalTarget: '', goalCurrent: '', milestones: '', members: [] };

export function ProjectsPanel({ onOpenThread, prefill }) {
  const toast = useToast();
  const { data, error, reload } = useLoad(adminProjects);
  const [filter, setFilter] = useState('active');
  const [form, setForm] = useState(null);
  useEffect(() => { if (prefill) setForm({ ...EMPTY_PROJECT, ...prefill }); }, [prefill]);
  const shown = (data || []).filter((p) => filter === 'all' || (filter === 'active' ? !['completed', 'cancelled'].includes(p.status) : p.status === filter));
  async function chat(p) { try { onOpenThread(await openProjectChat(p.id)); } catch (e) { toast(e.message, 'error'); } }
  return (
    <section aria-labelledby="projects-ops-heading" className="jt-section-card">
      <Heading id="projects-ops-heading" title="Projects and Goals" text="Grow builds, Visibility goals and Run set-ups. Jaipur Technology owns each project; providers work on it as members.">
        <div className="flex flex-wrap gap-gutter-sm items-center">
          <Segmented value={filter} onChange={setFilter} options={[['active', 'Active'], ['review', 'In review'], ['completed', 'Completed'], ['all', 'All']]} />
          <button type="button" onClick={() => setForm({ ...EMPTY_PROJECT })} className="jt-btn-primary"><Icon name="add" />New Project</button>
        </div>
      </Heading>
      <FormError error={error} />
      {data && shown.length === 0 && <Empty>No projects in this view.</Empty>}
      <ShowMore items={shown} label="projects">{(visible) => (
        <div className="grid grid-cols-1 xl:grid-cols-2 gap-gutter-md">
          {visible.map((p) => (
            <ProjectCard key={p.id} project={p} view="team" onChanged={reload} onChat={chat}
              onEdit={(x) => setForm({ ...EMPTY_PROJECT, ...x, customerId: x.customer?.id, goalMetric: x.goal?.metric || '', goalTarget: x.goal?.target ?? '', goalCurrent: x.goal?.current ?? '', startOn: x.startOn || '', dueOn: x.dueOn || '', milestones: '', members: x.members.map((m) => ({ userId: m.id, roleLabel: m.roleLabel, name: m.name, company: m.company })) })} />
          ))}
        </div>
      )}</ShowMore>
      <ProjectForm form={form} setForm={setForm} onSaved={() => { setForm(null); reload(); }} />
    </section>
  );
}

function ProjectForm({ form, setForm, onSaved }) {
  const toast = useToast();
  const [error, setError] = useState('');
  const [member, setMember] = useState(null);
  const [role, setRole] = useState('');
  if (!form) return null;
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });
  async function submit(e) {
    e.preventDefault(); setError('');
    const body = {
      ...(form.id ? { id: form.id } : { customerId: form.customerId }), pillar: form.pillar, title: form.title, summary: form.summary, status: form.status,
      valueText: form.valueText, startOn: form.startOn, dueOn: form.dueOn, goalMetric: form.goalMetric, goalTarget: form.goalTarget, goalCurrent: form.goalCurrent,
      sourceRef: form.sourceRef || '', members: form.members.map((m) => ({ userId: m.userId, roleLabel: m.roleLabel })),
      ...(form.id ? {} : { milestones: form.milestones.split('\n').map((t) => ({ title: t.trim() })).filter((m) => m.title) }),
    };
    try { const p = await teamSaveProject(body); toast(form.id ? `${p.ref} saved.` : `${p.ref} created and the customer was told.`); onSaved(); } catch (err) { setError(err.message); }
  }
  return (
    <Modal open title={form.id ? `Edit ${form.ref}` : 'New Project'} onClose={() => setForm(null)}>
      <form onSubmit={submit} className="flex flex-col gap-gutter-md">
        {!form.id && <PersonPicker id="pf-customer" label="Customer" role="customer" value={form.customerId} onChange={(v) => setForm({ ...form, customerId: v })} />}
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
          <Field label="Pillar" htmlFor="pf-pillar">
            <select id="pf-pillar" value={form.pillar} onChange={set('pillar')} className="jt-input"><option value="grow">Grow</option><option value="visibility">Visibility (goal)</option><option value="run">Run</option><option value="finance">Finance</option></select>
          </Field>
          <Field label="Status" htmlFor="pf-status">
            <select id="pf-status" value={form.status} onChange={set('status')} className="jt-input">
              {['planning', 'in_progress', 'on_hold', 'review', 'completed', 'cancelled'].map((s) => <option key={s} value={s}>{s.replace('_', ' ')}</option>)}
            </select>
          </Field>
        </div>
        <Field label="Project name" htmlFor="pf-title"><input id="pf-title" required minLength={3} maxLength={160} value={form.title} onChange={set('title')} className="jt-input" /></Field>
        <Field label="Summary" htmlFor="pf-summary"><textarea id="pf-summary" rows={2} maxLength={2000} value={form.summary} onChange={set('summary')} className="jt-input" /></Field>
        <div className="grid grid-cols-1 sm:grid-cols-3 gap-gutter-md">
          <Field label="Value" htmlFor="pf-value"><input id="pf-value" maxLength={60} value={form.valueText} onChange={set('valueText')} className="jt-input" placeholder="₹6.5 Lakh" /></Field>
          <Field label="Start" htmlFor="pf-start"><input id="pf-start" type="date" value={form.startOn} onChange={set('startOn')} className="jt-input" /></Field>
          <Field label="Due" htmlFor="pf-due"><input id="pf-due" type="date" value={form.dueOn} onChange={set('dueOn')} className="jt-input" /></Field>
        </div>
        {form.pillar === 'visibility' && (
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-gutter-md">
            <Field label="Goal" htmlFor="pf-goal"><input id="pf-goal" maxLength={80} value={form.goalMetric} onChange={set('goalMetric')} className="jt-input" placeholder="Qualified leads per month" /></Field>
            <Field label="Target" htmlFor="pf-target"><input id="pf-target" type="number" value={form.goalTarget} onChange={set('goalTarget')} className="jt-input" /></Field>
            <Field label="Now" htmlFor="pf-current"><input id="pf-current" type="number" value={form.goalCurrent} onChange={set('goalCurrent')} className="jt-input" /></Field>
          </div>
        )}
        {!form.id && <Field label="Milestones (one per line)" htmlFor="pf-ms"><textarea id="pf-ms" rows={3} value={form.milestones} onChange={set('milestones')} className="jt-input" placeholder={'Requirements signed off\nBuild\nGo-live'} /></Field>}
        <div className="flex flex-col gap-gutter-xs">
          <span className="jt-label">Providers on this project</span>
          {form.members.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">None yet. Jaipur Technology delivers it alone.</p>}
          {form.members.map((m) => (
            <span key={m.userId} className="flex items-center justify-between gap-gutter-sm rounded bg-light-surface-container-low px-gutter-sm py-1 font-body text-body-sm">
              {m.name || 'Provider'} · {m.company}{m.roleLabel ? ` · ${m.roleLabel}` : ''}
              <button type="button" aria-label={`Remove ${m.name}`} onClick={() => setForm({ ...form, members: form.members.filter((x) => x.userId !== m.userId) })} className="text-light-error"><Icon name="close" className="text-[16px]" /></button>
            </span>
          ))}
          <div className="grid grid-cols-1 sm:grid-cols-[1fr_auto] gap-gutter-sm items-end">
            <PersonPicker id="pf-member" label="Add provider" role="provider" value={member?.id} onChange={(v) => setMember(v ? { id: v } : null)} />
            <div className="flex gap-gutter-xs">
              <input aria-label="Their role" value={role} onChange={(e) => setRole(e.target.value)} placeholder="Role" className="jt-input w-32" />
              <button type="button" disabled={!member} onClick={async () => {
                const found = (await teamFindPeople('provider', '')).find((x) => x.id === member.id);
                setForm({ ...form, members: [...form.members.filter((x) => x.userId !== member.id), { userId: member.id, roleLabel: role, name: found?.name, company: found?.company }] });
                setMember(null); setRole('');
              }} className="jt-btn-secondary">Add</button>
            </div>
          </div>
        </div>
        <FormError error={error} />
        <div className="flex justify-end gap-gutter-sm">
          <button type="button" onClick={() => setForm(null)} className="jt-btn-secondary">Cancel</button>
          <button type="submit" className="jt-btn-primary">{form.id ? 'Save Project' : 'Create Project'}</button>
        </div>
      </form>
    </Modal>
  );
}

// ───────── Deliveries ─────────

export function DeliveriesPanel() {
  const toast = useToast();
  const { data, error, reload } = useLoad(adminDeliveries);
  const [filter, setFilter] = useState('open');
  const [form, setForm] = useState(null);
  const [orders, setOrders] = useState([]);
  const [projects, setProjects] = useState([]);
  const [reassign, setReassign] = useState(null);
  useEffect(() => {
    if (!form) return;
    adminMarketRequests().then((o) => setOrders(o.filter((x) => x.kind === 'order' && ['accepted', 'fulfilled'].includes(x.status)))).catch(() => {});
    adminProjects().then(setProjects).catch(() => {});
  }, [form]);
  const shown = (data || []).filter((d) => filter === 'all' || (filter === 'open' ? !['delivered', 'returned'].includes(d.status) : d.status === filter));
  async function submit(e) {
    e.preventDefault();
    try {
      const [kind, id] = form.source.split(':');
      await teamCreateDelivery({ [kind === 'order' ? 'orderId' : 'projectId']: id, items: form.items, shipTo: form.shipTo, shipperId: form.shipperId, courier: form.courier, trackingNo: form.trackingNo, expectedOn: form.expectedOn });
      toast('Delivery set up and the customer was told.'); setForm(null); reload();
    } catch (err) { toast(err.message, 'error'); }
  }
  return (
    <section aria-labelledby="deliveries-ops-heading" className="jt-section-card">
      <Heading id="deliveries-ops-heading" title="Hardware Deliveries" text="Track every shipment from preparing to delivered. Hand shipping to the order's provider, a project member, or a provider with delivery duties.">
        <div className="flex flex-wrap gap-gutter-sm items-center">
          <Segmented value={filter} onChange={setFilter} options={[['open', 'Open'], ['failed', 'Failed'], ['delivered', 'Delivered'], ['all', 'All']]} />
          <button type="button" onClick={() => setForm({ source: '', items: '', shipTo: '', shipperId: null, courier: '', trackingNo: '', expectedOn: '' })} className="jt-btn-primary"><Icon name="add" />New Delivery</button>
        </div>
      </Heading>
      <FormError error={error} />
      {data && shown.length === 0 && <Empty>No deliveries in this view.</Empty>}
      <ShowMore items={shown} label="deliveries">{(visible) => (
        <div className="grid grid-cols-1 xl:grid-cols-2 gap-gutter-md">
          {visible.map((d) => <DeliveryCard key={d.id} delivery={d} view="team" onChanged={reload} extra={<button type="button" onClick={() => setReassign(d)} className="jt-btn-soft">Shipper</button>} />)}
        </div>
      )}</ShowMore>
      <Modal open={!!form} title="New Delivery" onClose={() => setForm(null)}>
        {form && (
          <form onSubmit={submit} className="flex flex-col gap-gutter-md">
            <Field label="For" htmlFor="dlf-source">
              <select id="dlf-source" required value={form.source} onChange={(e) => {
                const [k, id] = e.target.value.split(':');
                const o = k === 'order' ? orders.find((x) => x.id === id) : null;
                setForm({ ...form, source: e.target.value, items: form.items || (o ? o.title : ''), shipTo: form.shipTo || o?.shipTo || '' });
              }} className="jt-input">
                <option value="">Pick an order or project…</option>
                {orders.map((o) => <option key={o.id} value={`order:${o.id}`}>{o.ref} · {o.title} · {o.company}</option>)}
                {projects.map((p) => <option key={p.id} value={`project:${p.id}`}>{p.ref} · {p.title} · {p.customer?.company}</option>)}
              </select>
            </Field>
            <Field label="What is being delivered" htmlFor="dlf-items"><input id="dlf-items" required minLength={2} maxLength={600} value={form.items} onChange={(e) => setForm({ ...form, items: e.target.value })} className="jt-input" /></Field>
            <Field label="Delivery address" htmlFor="dlf-ship"><textarea id="dlf-ship" rows={2} maxLength={400} value={form.shipTo} onChange={(e) => setForm({ ...form, shipTo: e.target.value })} className="jt-input" /></Field>
            <PersonPicker id="dlf-shipper" label="Shipped by" role="provider" value={form.shipperId} allowNone onChange={(v) => setForm({ ...form, shipperId: v })} />
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-gutter-md">
              <Field label="Courier" htmlFor="dlf-courier"><input id="dlf-courier" value={form.courier} onChange={(e) => setForm({ ...form, courier: e.target.value })} className="jt-input" /></Field>
              <Field label="Tracking no." htmlFor="dlf-track"><input id="dlf-track" value={form.trackingNo} onChange={(e) => setForm({ ...form, trackingNo: e.target.value })} className="jt-input" /></Field>
              <Field label="Expected" htmlFor="dlf-exp"><input id="dlf-exp" type="date" value={form.expectedOn} onChange={(e) => setForm({ ...form, expectedOn: e.target.value })} className="jt-input" /></Field>
            </div>
            <div className="flex justify-end gap-gutter-sm">
              <button type="button" onClick={() => setForm(null)} className="jt-btn-secondary">Cancel</button>
              <button type="submit" className="jt-btn-primary">Create Delivery</button>
            </div>
          </form>
        )}
      </Modal>
      <Modal open={!!reassign} title={reassign ? `Who ships ${reassign.ref}?` : ''} onClose={() => setReassign(null)}>
        {reassign && (
          <div className="flex flex-col gap-gutter-md">
            <PersonPicker id="dl-reassign" label="Shipped by" role="provider" value={reassign.shipperId} allowNone onChange={async (v) => {
              try { await teamAssignShipper(reassign.id, v); toast('Shipper updated.'); setReassign(null); reload(); } catch (e) { toast(e.message, 'error'); }
            }} />
          </div>
        )}
      </Modal>
    </section>
  );
}

// ───────── Services and health (Rules R4.4) ─────────

export function ServicesPanel() {
  const toast = useToast();
  const { data, error, reload } = useLoad(adminServices);
  const [form, setForm] = useState(null);
  const [checking, setChecking] = useState(false);
  async function submit(e) {
    e.preventDefault();
    try { await teamSaveService(form); toast(form.id ? 'Service saved.' : 'Service added.'); setForm(null); reload(); } catch (err) { toast(err.message, 'error'); }
  }
  async function checkNow() {
    setChecking(true);
    try {
      const { data: s } = await supabase.auth.getSession();
      const r = await runHealthCheck(s?.session?.access_token);
      toast(`Checked ${r.checked} services, ${r.down} not answering.`); reload();
    } catch (err) { toast(err.message, 'error'); } finally { setChecking(false); }
  }
  const issues = (data || []).filter((s) => s.status === 'active' && ['down', 'degraded'].includes(s.health)).length;
  return (
    <section aria-labelledby="services-ops-heading" className="jt-section-card">
      <Heading id="services-ops-heading" title="Services and Their Health"
        text="Services customers use in Run. The provider running a service, or the team, reports its health. Services with an https address are also checked by the uptime monitor.">
        <div className="flex flex-wrap gap-gutter-sm">
          <button type="button" disabled={checking} onClick={checkNow} className="jt-btn-secondary"><Icon name="monitor_heart" />{checking ? 'Checking…' : 'Check Now'}</button>
          <button type="button" onClick={() => setForm({ customerId: null, providerId: null, name: '', plan: '', status: 'active', monitorUrl: '', notes: '' })} className="jt-btn-primary"><Icon name="add" />Add Service</button>
        </div>
      </Heading>
      <FormError error={error} />
      {issues > 0 && <p className="font-label text-label-md text-light-error">{issues} service{issues > 1 ? 's' : ''} need attention.</p>}
      {data && data.length === 0 && <Empty>No services yet.</Empty>}
      <ShowMore items={(data || [])} label="services">{(visible) => (
        <div className="grid grid-cols-1 xl:grid-cols-2 gap-gutter-md">
          {visible.map((s) => (
            <ServiceCard key={s.id} service={s} view="team" onChanged={reload}
              extra={<button type="button" onClick={() => setForm({ id: s.id, providerId: s.providerId, name: s.name, plan: s.plan, status: s.status, monitorUrl: s.monitorUrl, notes: s.notes })} className="jt-btn-soft">Edit</button>} />
          ))}
        </div>
      )}</ShowMore>
      <Modal open={!!form} title={form?.id ? 'Edit Service' : 'Add Service'} onClose={() => setForm(null)}>
        {form && (
          <form onSubmit={submit} className="flex flex-col gap-gutter-md">
            {!form.id && <PersonPicker id="svf-customer" label="Customer" role="customer" value={form.customerId} onChange={(v) => setForm({ ...form, customerId: v })} />}
            <Field label="Service" htmlFor="svf-name"><input id="svf-name" required minLength={2} maxLength={160} value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} className="jt-input" /></Field>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
              <Field label="Plan" htmlFor="svf-plan"><input id="svf-plan" maxLength={120} value={form.plan} onChange={(e) => setForm({ ...form, plan: e.target.value })} className="jt-input" /></Field>
              <Field label="Status" htmlFor="svf-status">
                <select id="svf-status" value={form.status} onChange={(e) => setForm({ ...form, status: e.target.value })} className="jt-input"><option value="active">Active</option><option value="paused">Paused</option><option value="ended">Ended</option></select>
              </Field>
            </div>
            <PersonPicker id="svf-provider" label="Run by" role="provider" value={form.providerId} allowNone onChange={(v) => setForm({ ...form, providerId: v })} />
            <Field label="Uptime check address (optional)" htmlFor="svf-url" hint="https only, on a public host name, for example https://portal.customer.in/health">
              <input id="svf-url" type="url" maxLength={300} value={form.monitorUrl} onChange={(e) => setForm({ ...form, monitorUrl: e.target.value })} className="jt-input" />
            </Field>
            <div className="flex justify-end gap-gutter-sm">
              <button type="button" onClick={() => setForm(null)} className="jt-btn-secondary">Cancel</button>
              <button type="submit" className="jt-btn-primary">Save</button>
            </div>
          </form>
        )}
      </Modal>
    </section>
  );
}

// ───────── Support (Rules R5) ─────────

export function SupportPanel({ onOpenThread }) {
  const toast = useToast();
  const [filter, setFilter] = useState('open');
  const { data, error, reload } = useLoad(() => adminTickets(filter), [filter]);
  const [edit, setEdit] = useState(null);
  async function save(e) {
    e.preventDefault();
    try {
      await teamUpdateTicket(edit.ticket.id, { status: edit.status, priority: edit.priority, assign: edit.assign, unassign: edit.unassign, note: edit.note });
      toast(`${edit.ticket.ref} updated.`); setEdit(null); reload();
    } catch (err) { toast(err.message, 'error'); }
  }
  return (
    <section aria-labelledby="support-ops-heading" className="jt-section-card">
      <Heading id="support-ops-heading" title="Support Desk" text="Every customer, provider and bank gets support from Jaipur Technology. Reply targets: urgent 2 h, high 8 h, normal 24 h, low 72 h. Assign a ticket to a team member or a provider with matching support duties.">
        <Segmented value={filter} onChange={setFilter} options={[['open', 'Open'], ['waiting_on_user', 'Waiting on user'], ['resolved', 'Resolved'], ['closed', 'Closed'], ['all', 'All']]} />
      </Heading>
      <FormError error={error} />
      {data && data.length === 0 && <Empty>No tickets in this view.</Empty>}
      <ShowMore items={(data || [])} label="tickets">{(visible) => (
        <div className="flex flex-col gap-gutter-sm">
          {visible.map((t) => (
            <TicketCard key={t.id} ticket={t} view="team" onChanged={reload} onOpenChat={onOpenThread}
              teamControls={<button type="button" onClick={() => setEdit({ ticket: t, status: t.status, priority: t.priority, assign: t.assignedTo, unassign: false, note: '' })} className="jt-btn-primary">Manage</button>} />
          ))}
        </div>
      )}</ShowMore>
      <Modal open={!!edit} title={edit ? `Manage ${edit.ticket.ref}` : ''} onClose={() => setEdit(null)}>
        {edit && (
          <form onSubmit={save} className="flex flex-col gap-gutter-md">
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
              <Field label="Status" htmlFor="tm-status">
                <select id="tm-status" value={edit.status} onChange={(e) => setEdit({ ...edit, status: e.target.value })} className="jt-input">
                  {['open', 'in_progress', 'waiting_on_user', 'resolved', 'closed'].map((s) => <option key={s} value={s}>{s.replace(/_/g, ' ')}</option>)}
                </select>
              </Field>
              <Field label="Priority" htmlFor="tm-priority">
                <select id="tm-priority" value={edit.priority} onChange={(e) => setEdit({ ...edit, priority: e.target.value })} className="jt-input">{PRIORITIES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select>
              </Field>
            </div>
            <PersonPicker id="tm-team" label="Team member" role="team" value={edit.assign} allowNone noneLabel="Unassigned" onChange={(v) => setEdit({ ...edit, assign: v, unassign: !v })} />
            <PersonPicker id="tm-provider" label="Or a provider with support duties" role="provider" value={edit.assign} allowNone noneLabel="No provider" onChange={(v) => v && setEdit({ ...edit, assign: v, unassign: false })} />
            <Field label="Note (kept in the ticket history)" htmlFor="tm-note"><input id="tm-note" maxLength={300} value={edit.note} onChange={(e) => setEdit({ ...edit, note: e.target.value })} className="jt-input" /></Field>
            <Timeline history={edit.ticket.history} />
            <div className="flex justify-end gap-gutter-sm">
              <button type="button" onClick={() => setEdit(null)} className="jt-btn-secondary">Cancel</button>
              <button type="submit" className="jt-btn-primary">Save</button>
            </div>
          </form>
        )}
      </Modal>
    </section>
  );
}

// ───────── Email (Rules R7) ─────────

export function EmailPanel() {
  const { user } = useAuth();
  const toast = useToast();
  const [status, setStatus] = useState('all');
  const { data, error, reload } = useLoad(() => adminEmailLog(status, 150), [status]);
  const [open, setOpen] = useState(null);
  const [to, setTo] = useState('');
  const c = data?.counts || {};
  async function retry(e) { try { await adminRetryEmail(e.id); toast('Queued again.'); reload(); } catch (err) { toast(err.message, 'error'); } }
  async function test(ev) { ev.preventDefault(); try { await adminSendTestEmail(to); toast('Test email queued.'); setTo(''); reload(); } catch (err) { toast(err.message, 'error'); } }
  return (
    <section aria-labelledby="email-ops-heading" className="jt-section-card">
      <Heading id="email-ops-heading" title="Email Outbox" text="Every email is queued here first, then sent through your email provider. Failed sends retry up to 5 times. Emails to demo or example addresses are skipped.">
        <Segmented value={status} onChange={setStatus} options={[['all', 'All'], ['queued', `Queued (${c.queued || 0})`], ['sent', `Sent (${c.sent || 0})`], ['failed', `Failed (${c.failed || 0})`], ['skipped', `Skipped (${c.skipped || 0})`]]} />
      </Heading>
      <FormError error={error} />
      {(c.queued || 0) > 0 && !(c.sent || 0) && (
        <p className="rounded bg-warning/10 text-warning font-body text-body-sm p-gutter-md">Emails are waiting in the queue. Sending starts once RESEND_API_KEY and EMAIL_FROM are set in Vercel (see README, Email).</p>
      )}
      {user.role === 'superadmin' && (
        <form onSubmit={test} className="flex flex-wrap gap-gutter-sm items-end">
          <Field label="Send a test email to" htmlFor="em-test"><input id="em-test" type="email" required value={to} onChange={(e) => setTo(e.target.value)} className="jt-input w-72" /></Field>
          <button type="submit" className="jt-btn-secondary">Queue Test Email</button>
        </form>
      )}
      <ShowMore items={(data?.emails || [])} label="emails">{(visible) => (
        <div className="overflow-x-auto">
          <table className="w-full text-left min-w-[760px]">
            <thead><tr className="border-b border-light-outline-variant font-label text-label-sm text-light-on-surface-variant">
              {['TO', 'SUBJECT', 'STATUS', 'QUEUED', ''].map((h) => <th key={h} className="py-gutter-sm pr-gutter-md">{h}</th>)}
            </tr></thead>
            <tbody className="divide-y divide-light-outline-variant">
              {visible.map((e) => (
                <tr key={e.id} className="align-top">
                  <td className="py-gutter-sm pr-gutter-md font-body text-body-sm">{e.toEmail}</td>
                  <td className="py-gutter-sm pr-gutter-md font-body text-body-sm"><button type="button" onClick={() => setOpen(e)} className="text-left hover:text-light-primary">{e.subject}</button>{e.lastError ? <p className="text-light-error">{e.lastError}</p> : null}</td>
                  <td className="py-gutter-sm pr-gutter-md"><StatusBadge status={e.status} /></td>
                  <td className="py-gutter-sm pr-gutter-md font-mono text-label-sm text-light-on-surface-variant whitespace-nowrap">{formatDateTime(e.createdAt)}</td>
                  <td className="py-gutter-sm text-right">{['failed', 'skipped'].includes(e.status) && <button type="button" onClick={() => retry(e)} className="jt-btn-soft">Send Again</button>}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}</ShowMore>
      <Modal open={!!open} title={open?.subject || ''} onClose={() => setOpen(null)}>
        {open && <pre className="whitespace-pre-wrap font-body text-body-sm text-light-on-surface">{open.body}</pre>}
      </Modal>
    </section>
  );
}

// ───────── Company settings (Superadmin) ─────────

export function SettingsPanel() {
  const { user } = useAuth();
  const toast = useToast();
  const { data, error, setData } = useLoad(getSettings);
  const [form, setForm] = useState(null);
  useEffect(() => { if (data) setForm(data); }, [data]);
  const readOnly = user.role !== 'superadmin';
  if (!form) return <FormError error={error} />;
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });
  async function submit(e) {
    e.preventDefault();
    try { setData(await saveSettings(form)); toast('Settings saved.'); } catch (err) { toast(err.message, 'error'); }
  }
  return (
    <section aria-labelledby="settings-heading" className="jt-section-card">
      <Heading id="settings-heading" title="Company Settings" text="Customers pay Jaipur Technology with these details once a provider accepts their order (Rules R2.2). The support inbox gets the team's email alerts." />
      <form onSubmit={submit} className="grid grid-cols-1 md:grid-cols-2 gap-gutter-md">
        <fieldset disabled={readOnly} className="contents">
          <Field label="Company name" htmlFor="st-name"><input id="st-name" value={form.companyName} onChange={set('companyName')} className="jt-input" /></Field>
          <Field label="Site address" htmlFor="st-site" hint="Used for links in emails, for example https://your-app.vercel.app"><input id="st-site" value={form.siteUrl} onChange={set('siteUrl')} className="jt-input" /></Field>
          <Field label="Support inbox email" htmlFor="st-support"><input id="st-support" type="email" value={form.supportEmail} onChange={set('supportEmail')} className="jt-input" /></Field>
          <Field label="Payee name" htmlFor="st-ben"><input id="st-ben" value={form.payBeneficiary} onChange={set('payBeneficiary')} className="jt-input" /></Field>
          <Field label="UPI ID" htmlFor="st-upi"><input id="st-upi" value={form.payUpi} onChange={set('payUpi')} className="jt-input" placeholder="name@bank" /></Field>
          <Field label="Bank account number" htmlFor="st-acc"><input id="st-acc" value={form.payAccount} onChange={set('payAccount')} className="jt-input" inputMode="numeric" /></Field>
          <Field label="IFSC" htmlFor="st-ifsc"><input id="st-ifsc" value={form.payIfsc} onChange={set('payIfsc')} className="jt-input" /></Field>
          <Field label="GSTIN" htmlFor="st-gst"><input id="st-gst" value={form.payGstin} onChange={set('payGstin')} className="jt-input" /></Field>
          <div className="md:col-span-2"><Field label="Payment note for customers" htmlFor="st-note"><input id="st-note" maxLength={400} value={form.payNote} onChange={set('payNote')} className="jt-input" placeholder="Please quote the order number as the payment reference." /></Field></div>
          {!readOnly && <div className="md:col-span-2 flex justify-end"><button type="submit" className="jt-btn-primary">Save Settings</button></div>}
        </fieldset>
      </form>
      {readOnly && <p className="font-body text-body-sm text-light-on-surface-variant">Only the Superadmin can change these.</p>}
    </section>
  );
}

export async function teamChatWith(person, setChat, toast) {
  if (!person?.id) return;
  try { setChat({ threadId: await teamOpenDirectChat(person.id) }); } catch (e) { toast(e.message, 'error'); }
}

export const OPS_TABS = (role) => [
  ['problems', 'Problems'], ['sourcing', 'Sourcing'], ['deals', 'Deals'], ['engineers', 'Engineers'], ['catalog', 'Partner Catalog'], ['members', 'Members & Joining'], ['businesses', 'Businesses'], ['offerings', 'Offerings'], ['forge', 'Tallyforge'],
  ['requests', 'Requests'], ['tracking', 'Tracking'], ['orders', 'Orders'], ['projects', 'Projects'], ['meetings', 'Meetings'], ['deliveries', 'Deliveries'],
  ['services', 'Services'], ['support', 'Support'], ['email', 'Email'], ['settings', 'Settings'],
  ...(role === 'superadmin' ? [['users', 'Users']] : []),
];

export function useTabParam(defaultTab) {
  const [tab, setTabState] = useState(() => new URLSearchParams(window.location.search).get('tab') || defaultTab);
  const setTab = (t) => {
    setTabState(t);
    const u = new URL(window.location.href);
    u.searchParams.set('tab', t);
    window.history.replaceState(null, '', u);
  };
  return [tab, setTab];
}

// Find any piece of work, however old (the lists show the 300 that need attention first)
export function FindWork({ onGo }) {
  const [q, setQ] = useState('');
  const [res, setRes] = useState(null);
  const [err, setErr] = useState('');
  const TAB = { enquiry: 'requests', loan: 'requests', order: 'orders', project: 'projects', ticket: 'support', delivery: 'deliveries', service: 'services', meeting: 'meetings', problem: 'problems', rfq: 'sourcing', deal: 'deals', engineer: 'engineers', resale: 'catalog' };
  async function find(e) {
    e.preventDefault(); setErr('');
    try { setRes(await adminFindWork(q)); } catch (x) { setErr(x.message); setRes(null); }
  }
  return (
    <section aria-label="Find work" className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
      <form onSubmit={find} className="flex flex-wrap items-center gap-gutter-sm">
        <label htmlFor="find-work" className="font-title text-title-md text-light-on-surface">Find</label>
        <input id="find-work" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Reference (PRB-901, JTD-702, ORD-1001), company or title" className="jt-input flex-1 min-w-[220px]" />
        <button type="submit" className="jt-btn-secondary"><Icon name="search" />Search</button>
      </form>
      {err && <p className="font-body text-body-sm text-light-error">{err}</p>}
      {res && res.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">Nothing found.</p>}
      {res && res.length > 0 && (
        <ShowMore items={res} label="results">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {visible.map((r) => (
              <li key={`${r.kind}-${r.id}`} className="py-gutter-xs flex flex-wrap items-center justify-between gap-gutter-sm">
                <span className="font-body text-body-sm"><span className="font-mono text-label-sm text-light-on-surface-variant">{r.ref}</span> {r.title}{r.who ? ` · ${r.who}` : ''}</span>
                <span className="flex items-center gap-gutter-xs">
                  <StatusBadge status={r.status} />
                  {r.kind === 'meeting'
                    ? <a href={`/meetings/${r.id}`} className="jt-btn-soft">Open</a>
                    : <button type="button" onClick={() => onGo(TAB[r.kind])} className="jt-btn-soft">Go to {TAB[r.kind]}</button>}
                </span>
              </li>
            ))}
          </ul>
        )}</ShowMore>
      )}
    </section>
  );
}
