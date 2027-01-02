// /dashboard: each profile type gets its own dashboard (Rules R1).
// Type 2 customers: projects, orders, deliveries, services, applications, support.
// Type 1 providers: clients, orders, projects, deliveries, services, support, catalogue, payouts.
// Banks go to /partner and Jaipur Technology goes to /admin.
import { useCallback, useEffect, useState } from 'react';
import { Link, Navigate } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import Segmented from '../components/Segmented.jsx';
import { Modal } from '../components/Drawer.jsx';
import { FormError, Field } from '../components/Field.jsx';
import { PillarChip, StatusBadge } from '../components/Badges.jsx';
import { useToast } from '../components/Toast.jsx';
import { ChatDrawer } from '../components/Chat.jsx';
import { UpcomingMeetings } from '../components/Meetings.jsx';
import { myOfferings, myRequests } from '../lib/db.js';
import { DeliveryCard, Empty, NewTicketForm, ProjectCard, ServiceCard, StatTile, TicketCard } from '../components/Work.jsx';
import { useTabParam } from '../components/Ops.jsx';
import { PaymentDetailsCard } from '../components/ProfileMarket.jsx';
import { useAuth } from '../lib/auth.jsx';
import { canOpen } from '../lib/offerings.js';
import { lastSectionKey, SectionOfferings, useCatalog } from '../components/Division.jsx';
import { useForgeSummary } from '../components/ForgeService.jsx';
import { TOOL_PAGES, invOverview, money } from '../lib/inventory.js';
import { useOfferingDialogs } from '../components/OfferingDialogs.jsx';
import { useCart } from '../lib/cart.jsx';
import { requestTag, requestTitle, timeAgo } from '../lib/format.js';
import { SELLER, sellerUpdateRequest } from '../lib/market.js';
import {
  CAPABILITIES, SUPPORT_SCOPES, TYPE_OF_ROLE, customerOverview, isTeam, openLoanChat, openOrderChat, openProjectChat, openSupportChat,
  providerOverview, saveMyProviderAbout,
} from '../lib/platform.js';
import { ShowMore } from '../components/ShowMore.jsx';

// What a member sees first (v0.14, Rules R26.1): Grow, Run, Visibility and Finance in one row, and the chosen
// section's offering cards under it, each opening in a popup. Quote requests, deals and the supply consoles are not
// shown on the dashboard for now (SHOW_SUPPLY); their pages still work.
const SHOW_SUPPLY = false;
const SECTIONS = [['grow', 'trending_up', 'Grow'], ['run', 'precision_manufacturing', 'Run'], ['visibility', 'visibility', 'Visibility'], ['finance', 'account_balance', 'Finance']];
function SectionsBoard({ onDone, titled = false }) {
  const { user } = useAuth();
  const waiting = user?.access?.memberStatus && user.access.memberStatus !== 'approved';
  const open = SECTIONS.filter(([k]) => canOpen(user, k) && (user?.access ? (user.access.pillars || []).includes(k) : true));
  const [pick, setPick] = useState(() => { try { return localStorage.getItem(lastSectionKey(user)) || ''; } catch { return ''; } });
  const current = open.some(([k]) => k === pick) ? pick : open[0]?.[0];
  return (
    <>
    {user?.access?.profileComplete === false && (
      <Link to="/welcome" className="jt-card p-gutter-md flex items-center gap-gutter-sm border-2 border-light-primary">
        <Icon name="badge" className="text-[24px] text-light-primary" />
        <span className="flex-1 font-body text-body-md text-light-on-surface"><b>Fill in your company profile.</b> It takes a minute and decides which offerings you see.</span>
        <Icon name="arrow_forward" className="text-[20px] text-light-primary" />
      </Link>
    )}
    {!waiting && open.length > 0 && (
      <section aria-label="Explore categories" className="flex flex-col gap-gutter-md">
        {titled && <h2 className="font-title text-title-lg text-light-on-surface">Get more</h2>}
        <div role="tablist" aria-label="Sections" className="grid grid-cols-2 sm:flex sm:flex-wrap items-stretch gap-gutter-xs">
          {open.map(([k, icon, label]) => (
            <button key={k} type="button" role="tab" aria-selected={k === current} onClick={() => { setPick(k); try { localStorage.setItem(lastSectionKey(user), k); } catch { /* private mode */ } }}
              className={`inline-flex items-center justify-center gap-gutter-xs rounded-full px-gutter-lg py-gutter-sm font-label text-label-lg border transition-colors duration-state-change ${k === current ? 'bg-light-on-surface text-light-surface border-light-on-surface' : 'bg-light-surface-container-lowest border-light-outline-variant text-light-on-surface hover:border-light-primary'}`}>
              <Icon name={icon} className="text-[20px]" />{label}
            </button>
          ))}
          <Link to="/pricing" className="inline-flex items-center justify-center gap-gutter-xs rounded-full px-gutter-lg py-gutter-sm font-label text-label-lg border border-light-outline-variant bg-light-surface-container-lowest text-light-on-surface hover:border-light-primary sm:ml-auto">
            <Icon name="sell" className="text-[20px]" />Price List
          </Link>
        </div>
        {current && <SectionCards key={current} pillar={current} onDone={onDone} />}
      </section>
    )}
    </>
  );
}
function SectionCards({ pillar, onDone }) {
  const { items } = useCatalog(pillar);
  const { open, act, dialogs } = useOfferingDialogs(pillar, { onDone });
  return (
    <div role="tabpanel" className="flex flex-col gap-gutter-sm">
      <SectionOfferings pillar={pillar} items={items} onOpen={open} onAct={act} heading={false} />
      <Link to={`/${pillar}`} className="font-label text-label-md text-light-primary hover:underline self-start">Open the {SECTIONS.find(([k]) => k === pillar)[2]} page →</Link>
      {dialogs}
    </div>
  );
}

export default function Dashboard() {
  const { user } = useAuth();
  if (isTeam(user)) return <Navigate to="/admin" replace />;
  if (user.role === 'partner') return <Navigate to="/partner" replace />;
  if (!SHOW_MORE) return <SimpleDashboard />;
  return user.role === 'provider' ? <ProviderDashboard /> : <CustomerDashboard />;
}

// v0.14 (Rules R26.1): the dashboard shows only what the member has and the four sections to get more. Everything
// else on the old dashboards (tools, deals, consoles, orders, payouts, clients, profile, stats) is hidden for now,
// not removed: set SHOW_MORE to bring it back. Projects, orders and support stay reachable from the side menu.
const SHOW_MORE = false;
function SimpleDashboard() {
  const { user } = useAuth();
  const [have, setHave] = useState(null);
  const load = useCallback(() => myOfferings().then(setHave).catch(() => setHave([])), []);
  const { orders } = useCart();
  useEffect(() => { load(); }, [load, orders]); // reloads after a cart order too
  return (
    <PageShell section="My Dashboard">
      <Header eyebrow="MY DASHBOARD" title={`Welcome, ${user.name.split(' ')[0]}`}
        text={have?.length ? 'What you have from Jaipur Technology. Grow, Run, Visibility and Finance are in the menu.' : 'Pick a section to see what Jaipur Technology can do for your business.'} />
      {/* Only what they have, once they have something (R26.1); the sections are in the side menu */}
      {have === null ? <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>
        : have.length > 0 ? <WhatYouHave items={have} /> : <SectionsBoard onDone={load} />}
    </PageShell>
  );
}
const KIND_LABEL = { buy: 'Bought', rent: 'Rented' };
function WhatYouHave({ items }) {
  return (
    <section aria-labelledby="have-heading" className="flex flex-col gap-gutter-md">
      <h2 id="have-heading" className="font-title text-title-lg text-light-on-surface">What you have</h2>
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-gutter-md">
        {items.map((m) => <HaveCard key={m.id} m={m} />)}
      </div>
    </section>
  );
}

// One line on the Inventory and Billing cards: what is low, or what customers still owe (R34.1)
function useStockSummary(m) {
  const [o, setO] = useState(null);
  useEffect(() => { let on = true; if (TOOL_PAGES[m.key]) invOverview().then((x) => on && setO(x)).catch(() => {}); return () => { on = false; }; }, [m.key]);
  if (!o) return '';
  if (m.key === 'billing') return Number(o.receivable) > 0 ? `Customers owe you ${money(Math.round(o.receivable))}` : o.billsMonth ? `${o.billsMonth} bill${o.billsMonth === 1 ? '' : 's'} this month` : 'Make your first bill';
  return !o.items ? 'Add your first item' : o.low ? `${o.low} item${o.low === 1 ? '' : 's'} running low` : `${o.items} item${o.items === 1 ? '' : 's'}, nothing low`;
}

// One thing the member has; Tallyforge also says how its machines are doing (R29.5)
function HaveCard({ m }) {
  const forge = useForgeSummary(m);
  const stock = useStockSummary(m);
  return (
          <Link to={TOOL_PAGES[m.key] || `/my/${m.id}`} className="jt-card p-gutter-lg flex flex-col gap-gutter-sm border border-light-outline-variant hover:border-light-primary hover:-translate-y-0.5 transition-[transform,border-color] duration-state-change">
            <div className="flex items-center justify-between gap-gutter-sm">
              <Icon name={m.icon} className="text-[26px] text-light-primary" />
              <span className={`px-gutter-sm py-0.5 rounded-full font-label text-label-sm ${m.status === 'active' ? 'bg-light-secondary-container text-light-on-secondary-container' : 'bg-light-surface-container-low text-light-on-surface-variant'}`}>{m.status === 'active' ? 'Active' : 'Paused'}</span>
            </div>
            <h3 className="font-title text-title-md text-light-on-surface">{m.title}</h3>
            <p className="font-body text-body-sm text-light-on-surface-variant">{m.order?.starter ? 'Added' : KIND_LABEL[m.kind]} {new Date(m.since).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' })}{m.planName ? ` · ${m.planName}` : ''}{m.quantity > 1 ? ` · ${m.quantity}` : ''}</p>
            {forge && <p className="font-body text-body-sm text-light-on-surface flex items-center gap-gutter-xs"><Icon name="monitoring" className="text-[18px] text-accent" />{forge}</p>}
            {stock && <p className="font-body text-body-sm text-light-on-surface flex items-center gap-gutter-xs"><Icon name={m.key === 'billing' ? 'payments' : 'inventory_2'} className="text-[18px] text-accent" />{stock}</p>}
            <span className="mt-auto inline-flex items-center gap-1 font-label text-label-md text-light-primary">Open<Icon name="arrow_forward" className="text-[18px]" /></span>
          </Link>
  );
}

function useOverview(fn) {
  const [data, setData] = useState(null);
  const [error, setError] = useState('');
  const load = useCallback(async () => { try { setData(await fn()); setError(''); } catch (e) { setError(e.message); } }, [fn]);
  useEffect(() => { load(); }, [load]);
  return { data, error, reload: load };
}

function useChat() {
  const toast = useToast();
  const [chat, setChat] = useState(null);
  const open = async (fn) => { try { setChat({ threadId: await fn() }); } catch (e) { toast(e.message, 'error'); } };
  const drawer = <ChatDrawer state={chat} onClose={() => setChat(null)} onOpenThread={(id) => setChat(id ? { threadId: id } : { inbox: true })} />;
  return { open, setChat, drawer };
}

function Header({ eyebrow, title, text, children }) {
  return (
    <section className="flex flex-col md:flex-row md:items-end justify-between gap-gutter-lg animate-fade-up">
      <div className="flex flex-col gap-gutter-sm max-w-3xl">
        <span className="font-mono text-label-sm text-light-primary">{eyebrow}</span>
        <h1 className="font-headline text-headline-lg text-light-on-surface">{title}</h1>
        <p className="font-body text-body-md text-light-on-surface-variant text-pretty">{text}</p>
      </div>
      {children}
    </section>
  );
}

// ───────────────────────────── Type 2: Customer ─────────────────────────────

function CustomerDashboard() {
  const { user } = useAuth();
  const { data, error, reload } = useOverview(customerOverview);
  const [tab, setTab] = useTabParam('overview');
  const chat = useChat();
  const s = data?.stats || {};
  const [flow, setFlow] = useState([]);
  useEffect(() => { myRequests().then((l) => setFlow(l.filter((r) => ['proposal_sent', 'gathering_details'].includes(r.status)))).catch(() => {}); }, []);
  const needs = data ? [
    ...flow.map((r) => ({ key: r.id, icon: r.status === 'proposal_sent' ? 'request_quote' : 'quiz',
      text: r.status === 'proposal_sent' ? `Your proposal for ${r.item} (${r.ref}) is ready to accept or decline` : `Jaipur Technology has questions about ${r.item} (${r.ref})`, to: '/my-requests' })),
    ...data.projects.filter((p) => p.status === 'review').map((p) => ({ key: p.id, icon: 'rate_review', text: `${p.ref} ${p.title} is ready for you to check`, tab: 'projects' })),
    ...data.deliveries.filter((d) => d.status === 'delivered' && !d.receivedAt).map((d) => ({ key: d.id, icon: 'inventory', text: `Confirm you received ${d.ref} (${d.items})`, tab: 'orders' })),
    ...data.orders.filter((o) => o.kind === 'order' && o.status === 'accepted').map((o) => ({ key: o.id, icon: 'payments', text: `${o.ref} was accepted. Pay Jaipur Technology to proceed`, to: '/my-requests' })),
    ...data.tickets.filter((t) => t.status === 'waiting_on_user').map((t) => ({ key: t.id, icon: 'support_agent', text: `Support is waiting for your reply on ${t.ref}`, tab: 'support' })),
    ...data.services.filter((x) => x.status === 'active' && ['down', 'degraded'].includes(x.health)).map((x) => ({ key: x.id, icon: 'warning', text: `${x.name} is ${x.health}. Jaipur Technology is on it`, tab: 'services' })),
  ] : [];
  const visibility = (data?.projects || []).filter((p) => p.pillar === 'visibility');
  return (
    <PageShell section="My Dashboard" action={<button type="button" onClick={() => chat.setChat({ inbox: true })} aria-label="Messages" className="jt-btn-secondary"><Icon name="forum" /><span className="hidden sm:inline">Messages</span></button>}>
      <Header eyebrow={`${TYPE_OF_ROLE.customer.toUpperCase()} · MY DASHBOARD`} title={`Welcome, ${user.name.split(' ')[0]}`}
        text="Everything you can use from Jaipur Technology, and your projects, orders and support, in one place." />
      <FormError error={error} />
      <SectionsBoard />
      <nav aria-label="Dashboard sections" className="overflow-x-auto">
        <Segmented value={tab} onChange={setTab} options={[['overview', 'Overview'], ['projects', 'Projects & Goals'], ['orders', 'Orders & Deliveries'], ['services', 'Services'], ['applications', 'Applications'], ['support', 'Support']]} />
      </nav>
      {!data && !error && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}

      {data && tab === 'overview' && (
        <>
          <section aria-label="Summary" className="grid grid-cols-2 lg:grid-cols-4 gap-gutter-md">
            <StatTile icon="account_tree" label="Active projects" value={s.projectsActive} note={s.projectsReview ? `${s.projectsReview} ready for your review` : 'Grow and Visibility work'} onClick={() => setTab('projects')} />
            <StatTile icon="local_shipping" label="Orders & deliveries" value={s.ordersOpen} note={`${s.deliveriesMoving} deliveries on the way`} tone="text-light-tertiary" onClick={() => setTab('orders')} />
            <StatTile icon="monitor_heart" label="Services" value={s.servicesActive} note={s.servicesIssues ? `${s.servicesIssues} need attention` : 'All working'} tone={s.servicesIssues ? 'text-light-error' : 'text-success'} onClick={() => setTab('services')} />
            <StatTile icon="description" label="Applications" value={s.applicationsOpen} note="Enquiries and loans in progress" tone="text-light-secondary" onClick={() => setTab('applications')} />
          </section>
          <UpcomingMeetings />
          <section className="jt-section-card">
            <h2 className="font-title text-title-lg text-light-on-surface">What needs you</h2>
            {needs.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">Nothing needs you right now.</p>}
            <ShowMore items={needs}>{(visible) => (
              <ul className="flex flex-col gap-gutter-xs">
                {visible.map((n) => (
                  <li key={n.key}>
                    {n.to ? (
                      <Link to={n.to} className="flex items-center gap-gutter-sm rounded-md bg-light-surface-container-low px-gutter-md py-gutter-sm hover:bg-light-surface-container font-body text-body-md"><Icon name={n.icon} className="text-light-primary" />{n.text}</Link>
                    ) : (
                      <button type="button" onClick={() => setTab(n.tab)} className="w-full text-left flex items-center gap-gutter-sm rounded-md bg-light-surface-container-low px-gutter-md py-gutter-sm hover:bg-light-surface-container font-body text-body-md"><Icon name={n.icon} className="text-light-primary" />{n.text}</button>
                    )}
                  </li>
                ))}
              </ul>
            )}</ShowMore>
            <div className="flex flex-wrap gap-gutter-sm">
              <button type="button" onClick={() => chat.open(openSupportChat)} className="jt-btn-secondary"><Icon name="support_agent" />Message Jaipur Technology</button>
              <button type="button" onClick={() => setTab('support')} className="jt-btn-secondary"><Icon name="confirmation_number" />Open a Support Ticket</button>
            </div>
          </section>
          {visibility.length > 0 && (
            <section className="jt-section-card">
              <h2 className="font-title text-title-lg text-light-on-surface">Visibility goals</h2>
              <ShowMore items={visibility} label="goals">{(visible) => (
                <div className="grid grid-cols-1 md:grid-cols-2 gap-gutter-md">
                  {visible.map((p) => <ProjectCard key={p.id} project={p} view="customer" onChanged={reload} onChat={(x) => chat.open(() => openProjectChat(x.id))} />)}
                </div>
              )}</ShowMore>
            </section>
          )}
        </>
      )}

      {data && tab === 'projects' && (
        <section className="flex flex-col gap-gutter-md">
          {data.projects.length === 0 && <Empty>No projects yet. When Jaipur Technology starts work from one of your enquiries, it shows here with milestones and updates.</Empty>}
          <ShowMore items={data.projects} label="projects">{(visible) => visible.map((p) => <ProjectCard key={p.id} project={p} view="customer" onChanged={reload} onChat={(x) => chat.open(() => openProjectChat(x.id))} />)}</ShowMore>
        </section>
      )}

      {data && tab === 'orders' && (
        <>
          <section className="jt-section-card">
            <div className="flex flex-wrap items-end justify-between gap-gutter-sm">
              <h2 className="font-title text-title-lg text-light-on-surface">Partner Solutions orders and enquiries</h2>
              <Link to="/my-requests" className="font-label text-label-md text-light-primary hover:underline">Payment details and full history →</Link>
            </div>
            {data.orders.length === 0 && <Empty>No orders yet. Open Partner Solutions to order or ask about anything.</Empty>}
            <ShowMore items={data.orders} label="orders">{(visible) => (
              <ul className="flex flex-col divide-y divide-light-outline-variant">
                {visible.map((o) => (
                  <li key={o.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                    <div className="min-w-0">
                      <p className="font-title text-title-md text-light-on-surface">{o.title}</p>
                      <p className="font-body text-body-sm text-light-on-surface-variant">{o.ref} · {o.kind === 'order' ? 'Order' : 'Enquiry'} · {o.price} · {timeAgo(o.createdAt)}</p>
                    </div>
                    <span className="flex items-center gap-gutter-sm">
                      <StatusBadge status={o.status} />
                      <button type="button" onClick={() => chat.open(() => openOrderChat(o.id))} className="jt-btn-soft"><Icon name="chat" />Chat</button>
                    </span>
                  </li>
                ))}
              </ul>
            )}</ShowMore>
          </section>
          <section className="flex flex-col gap-gutter-md">
            <h2 className="font-title text-title-lg text-light-on-surface">Deliveries</h2>
            {data.deliveries.length === 0 && <Empty>No deliveries yet.</Empty>}
            <ShowMore items={data.deliveries} label="deliveries">{(visible) => (
              <div className="grid grid-cols-1 xl:grid-cols-2 gap-gutter-md">
                {visible.map((d) => <DeliveryCard key={d.id} delivery={d} view="customer" onChanged={reload} />)}
              </div>
            )}</ShowMore>
          </section>
        </>
      )}

      {data && tab === 'services' && (
        <section className="flex flex-col gap-gutter-md">
          {data.services.length === 0 && <Empty>No services yet. Services you use through Run appear here with their health.</Empty>}
          <ShowMore items={data.services} label="services">{(visible) => (
            <div className="grid grid-cols-1 xl:grid-cols-2 gap-gutter-md">
              {visible.map((x) => <ServiceCard key={x.id} service={x} view="customer" />)}
            </div>
          )}</ShowMore>
        </section>
      )}

      {data && tab === 'applications' && (
        <section className="jt-section-card">
          <div className="flex flex-wrap items-end justify-between gap-gutter-sm">
            <div>
              <h2 className="font-title text-title-lg text-light-on-surface">Enquiries and loan applications</h2>
              <p className="font-body text-body-sm text-light-on-surface-variant">Grow, Run, Visibility and Finance requests and where each one stands.</p>
            </div>
            <Link to="/my-requests" className="font-label text-label-md text-light-primary hover:underline">Open My Requests →</Link>
          </div>
          {data.requests.length === 0 && <Empty>No applications yet.</Empty>}
          <ShowMore items={data.requests} label="applications">{(visible) => (
            <ul className="flex flex-col divide-y divide-light-outline-variant">
              {visible.map((r) => (
                <li key={r.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                  <div className="min-w-0">
                    <p className="font-title text-title-md text-light-on-surface">{requestTitle(r)}</p>
                    <p className="font-body text-body-sm text-light-on-surface-variant">{r.ref} · {requestTag(r)} · {timeAgo(r.createdAt)}</p>
                  </div>
                  <span className="flex items-center gap-gutter-sm">
                    <PillarChip pillar={r.pillar} />
                    <StatusBadge status={r.status} />
                    {r.type === 'loan' && <button type="button" onClick={() => chat.open(() => openLoanChat(r.id))} className="jt-btn-soft"><Icon name="chat" />Chat</button>}
                  </span>
                </li>
              ))}
            </ul>
          )}</ShowMore>
        </section>
      )}

      {data && tab === 'support' && <SupportSection tickets={data.tickets} onChanged={reload} onOpenThread={(id) => chat.setChat({ threadId: id })} />}
      {chat.drawer}
    </PageShell>
  );
}

function SupportSection({ tickets, assigned, onChanged, onOpenThread }) {
  const [creating, setCreating] = useState(false);
  return (
    <>
      {assigned && (
        <section className="jt-section-card">
          <h2 className="font-title text-title-lg text-light-on-surface">Tickets Jaipur Technology assigned to you</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">You handle these for Jaipur Technology because of your support duties. Customers see your name and company, not your contact details.</p>
          {assigned.length === 0 && <Empty>No tickets assigned to you.</Empty>}
          <ShowMore items={assigned} label="tickets">{(visible) => (
            <div className="flex flex-col gap-gutter-sm">{visible.map((t) => <TicketCard key={t.id} ticket={t} view="assignee" onChanged={onChanged} onOpenChat={onOpenThread} />)}</div>
          )}</ShowMore>
        </section>
      )}
      <section className="jt-section-card">
        <div className="flex flex-wrap items-end justify-between gap-gutter-sm">
          <div>
            <h2 className="font-title text-title-lg text-light-on-surface">My support tickets</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">Jaipur Technology replies within 2 hours for urgent tickets, 8 for high, 24 for normal and 72 for low.</p>
          </div>
          <button type="button" onClick={() => setCreating((c) => !c)} className="jt-btn-primary"><Icon name="add" />New Ticket</button>
        </div>
        {creating && <NewTicketForm onCreated={(t) => { setCreating(false); onChanged(); if (t.threadId) onOpenThread(t.threadId); }} />}
        {tickets.length === 0 && !creating && <Empty>No tickets yet.</Empty>}
        <ShowMore items={tickets} label="tickets">{(visible) => (
          <div className="flex flex-col gap-gutter-sm">{visible.map((t) => <TicketCard key={t.id} ticket={t} view="opener" onChanged={onChanged} onOpenChat={onOpenThread} />)}</div>
        )}</ShowMore>
      </section>
    </>
  );
}

// ───────────────────────────── Type 1: Provider ─────────────────────────────

const DECISION = { accepted: 'Accept', fulfilled: 'Mark Fulfilled', declined: 'Decline' };

function ProviderDashboard() {
  const { user } = useAuth();
  const toast = useToast();
  const { data, error, reload } = useOverview(providerOverview);
  const [tab, setTab] = useTabParam('overview');
  const chat = useChat();
  const [decision, setDecision] = useState(null);
  const [note, setNote] = useState('');
  const [about, setAbout] = useState(null);
  useEffect(() => { if (data && about === null) setAbout(data.profile.about); }, [data, about]);
  const s = data?.stats || {};
  const prof = data?.profile;
  async function decide(e) {
    e.preventDefault();
    try { await sellerUpdateRequest(decision.order.id, decision.status, note); toast(`${decision.order.ref} ${decision.status}.`); setDecision(null); setNote(''); reload(); } catch (err) { toast(err.message, 'error'); }
  }
  const kinds = [...new Set((data?.listings || []).map((l) => l.kind))];
  return (
    <PageShell section="Provider Dashboard" action={<button type="button" onClick={() => chat.setChat({ inbox: true })} aria-label="Messages" className="jt-btn-secondary"><Icon name="forum" /><span className="hidden sm:inline">Messages</span></button>}>
      <Header eyebrow={`${TYPE_OF_ROLE.provider.toUpperCase()} · ${prof?.providerKind === 'freelancer' ? 'ENGINEER OR FREELANCER' : 'SYSTEM HOUSE OR COMPANY'}`} title={prof?.orgName || user.company || user.name}
        text="Everything you can use from Jaipur Technology, your projects and your support, in one place." />
      <FormError error={error} />
      <SectionsBoard />
      <nav aria-label="Dashboard sections" className="overflow-x-auto">
        <Segmented value={tab} onChange={setTab} options={[['overview', 'Overview'], ...(SHOW_SUPPLY ? [['orders', `Orders${s.ordersNew ? ` (${s.ordersNew})` : ''}`]] : []), ['projects', 'Projects'], ...(SHOW_SUPPLY ? [['deliveries', 'Deliveries']] : []), ['services', 'Services'], ['support', 'Support'], ...(SHOW_SUPPLY ? [['catalogue', 'Catalogue'], ['payouts', 'Payouts']] : [])]} />
      </nav>
      {!data && !error && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}

      {data && tab === 'overview' && (
        <>
          <section aria-label="Summary" className="grid grid-cols-2 lg:grid-cols-4 gap-gutter-md">
            {SHOW_SUPPLY && <StatTile icon="shopping_cart" label="New orders" value={s.ordersNew} note={`${s.ordersOpen} accepted, not yet fulfilled`} onClick={() => setTab('orders')} />}
            <StatTile icon="account_tree" label="Active projects" value={s.projectsActive} tone="text-light-secondary" onClick={() => setTab('projects')} />
            {SHOW_SUPPLY && <StatTile icon="local_shipping" label="Deliveries to update" value={s.deliveriesOpen} tone="text-light-tertiary" onClick={() => setTab('deliveries')} />}
            <StatTile icon="monitor_heart" label="Services" value={s.servicesTotal} note={s.servicesDown ? `${s.servicesDown} need attention` : 'All working'} tone={s.servicesDown ? 'text-light-error' : 'text-success'} onClick={() => setTab('services')} />
            <StatTile icon="confirmation_number" label="Tickets assigned" value={s.ticketsOpen} onClick={() => setTab('support')} />
            {SHOW_SUPPLY && <StatTile icon="payments" label="Payouts due from JT" value={s.payoutsPending} tone="text-success" onClick={() => setTab('payouts')} />}
          </section>
          <UpcomingMeetings />
          <section className="jt-section-card">
            <h2 className="font-title text-title-lg text-light-on-surface">My provider profile</h2>
            <p className="font-body text-body-md text-light-on-surface">
              {prof.providerKind === 'freelancer' ? 'Engineer or freelancer' : 'System house or company'} · Offers: {prof.capabilities.map((c) => CAPABILITIES.find(([v]) => v === c)?.[1] || c).join(', ') || 'not set'}
            </p>
            <p className="font-body text-body-sm text-light-on-surface-variant">
              {prof.supportScopes.length ? `Support duties for Jaipur Technology: ${prof.supportScopes.map((c) => SUPPORT_SCOPES.find(([v]) => v === c)?.[1] || c).join(', ')}.` : 'No support duties. Jaipur Technology can give you some, for example hardware support or deliveries.'}
            </p>
            <form className="flex flex-col gap-gutter-xs" onSubmit={async (e) => { e.preventDefault(); try { await saveMyProviderAbout(about); toast('Saved.'); reload(); } catch (err) { toast(err.message, 'error'); } }}>
              <Field label="About you (shown to Jaipur Technology)" htmlFor="pv-about"><textarea id="pv-about" rows={2} maxLength={600} value={about || ''} onChange={(e) => setAbout(e.target.value)} className="jt-input" /></Field>
              <button type="submit" className="jt-btn-secondary self-start">Save</button>
            </form>
          </section>
        </>
      )}

      {SHOW_SUPPLY && data && tab === 'orders' && (
        <section className="jt-section-card">
          <h2 className="font-title text-title-lg text-light-on-surface">Orders and enquiries from Jaipur Technology</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Jaipur Technology checks every request first and sends it here. Accept or decline it, then mark it fulfilled when done.</p>
          {data.orders.length === 0 && <Empty>No orders yet.</Empty>}
          <ShowMore items={data.orders} label="orders">{(visible) => (
            <ul className="flex flex-col divide-y divide-light-outline-variant">
              {visible.map((o) => (
                <li key={o.id} className="py-gutter-md flex flex-col md:flex-row md:items-center justify-between gap-gutter-md">
                  <div className="flex flex-col gap-gutter-xs min-w-0">
                    <span className="flex flex-wrap items-center gap-gutter-xs">
                      <span className="font-mono text-label-sm text-light-on-surface-variant">{o.ref}</span>
                      <span className="font-label text-label-sm text-light-tertiary">{o.kind === 'order' ? 'Purchase order' : 'Enquiry'}</span>
                      <StatusBadge status={o.status} />
                      {o.payoutStatus && o.payoutStatus !== 'not_due' && <span className="font-label text-label-sm text-light-on-surface-variant">Payout: {o.payoutStatus}</span>}
                    </span>
                    <p className="font-title text-title-md text-light-on-surface">{o.title}</p>
                    <p className="font-body text-body-sm text-light-on-surface-variant">For {o.buyer?.company || o.company} ({o.buyer?.name}) · {timeAgo(o.forwardedAt || o.createdAt)}{o.shipTo ? ` · Ship to ${o.shipTo}` : ''}</p>
                    {o.notes && <p className="font-body text-body-sm text-light-on-surface">“{o.notes}”</p>}
                  </div>
                  <div className="flex flex-wrap gap-gutter-xs shrink-0">
                    <button type="button" onClick={() => chat.open(() => openOrderChat(o.id))} className="jt-btn-soft"><Icon name="chat" />Chat</button>
                    {o.status === 'forwarded' && <button type="button" onClick={() => setDecision({ order: o, status: 'accepted' })} className="jt-btn-primary">Accept</button>}
                    {o.status === 'accepted' && <button type="button" onClick={() => setDecision({ order: o, status: 'fulfilled' })} className="jt-btn-primary">Mark Fulfilled</button>}
                    {['forwarded', 'accepted'].includes(o.status) && <button type="button" onClick={() => setDecision({ order: o, status: 'declined' })} className="jt-btn-secondary">Decline</button>}
                  </div>
                </li>
              ))}
            </ul>
          )}</ShowMore>
        </section>
      )}

      {data && tab === 'projects' && (
        <section className="flex flex-col gap-gutter-md">
          {data.projects.length === 0 && <Empty>No projects yet. Jaipur Technology adds you to projects that need your skills.</Empty>}
          <ShowMore items={data.projects} label="projects">{(visible) => visible.map((p) => <ProjectCard key={p.id} project={p} view="member" onChanged={reload} onChat={(x) => chat.open(() => openProjectChat(x.id))} />)}</ShowMore>
        </section>
      )}

      {SHOW_SUPPLY && data && tab === 'deliveries' && (
        <section className="flex flex-col gap-gutter-md">
          {data.deliveries.length === 0 && <Empty>No deliveries to ship.</Empty>}
          <ShowMore items={data.deliveries} label="deliveries">{(visible) => (
            <div className="grid grid-cols-1 xl:grid-cols-2 gap-gutter-md">{visible.map((d) => <DeliveryCard key={d.id} delivery={d} view="shipper" onChanged={reload} />)}</div>
          )}</ShowMore>
        </section>
      )}

      {data && tab === 'services' && (
        <section className="flex flex-col gap-gutter-md">
          {data.services.length === 0 && <Empty>No services assigned to you.</Empty>}
          <ShowMore items={data.services} label="services">{(visible) => (
            <div className="grid grid-cols-1 xl:grid-cols-2 gap-gutter-md">{visible.map((x) => <ServiceCard key={x.id} service={x} view="provider" onChanged={reload} />)}</div>
          )}</ShowMore>
        </section>
      )}

      {data && tab === 'support' && <SupportSection tickets={data.myTickets} assigned={data.assignedTickets} onChanged={reload} onOpenThread={(id) => chat.setChat({ threadId: id })} />}

      {SHOW_SUPPLY && data && tab === 'catalogue' && (
        <section className="jt-section-card">
          <h2 className="font-title text-title-lg text-light-on-surface">My products, services and hardware</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">{data.listings.length} listings, {data.listings.filter((l) => l.live).length} live in Partner Solutions. Manage them in each console.</p>
          <div className="grid grid-cols-1 md:grid-cols-3 gap-gutter-md">
            {['vendor', 'pines', 'reseller'].map((k) => (
              <Link key={k} to={SELLER[k].path} className="rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col gap-gutter-xs hover:bg-light-surface-container-low">
                <span className="font-mono text-label-sm text-light-primary">{SELLER[k].label.toUpperCase()}</span>
                <span className="font-title text-title-md text-light-on-surface">{SELLER[k].console}</span>
                <span className="font-body text-body-sm text-light-on-surface-variant">{data.listings.filter((l) => l.kind === k).length} listings{kinds.includes(k) ? '' : ' · apply or list here'}</span>
              </Link>
            ))}
          </div>
          <ShowMore items={data.listings} label="listings">{(visible) => (
            <ul className="flex flex-col divide-y divide-light-outline-variant">
              {visible.map((l) => (
                <li key={l.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                  <span className="font-body text-body-md text-light-on-surface">{l.title} <span className="text-light-on-surface-variant">· {l.price}</span></span>
                  <span className={`font-mono text-label-sm ${l.hiddenByAdmin ? 'text-light-error' : l.live ? 'text-success' : 'text-light-on-surface-variant'}`}>{l.hiddenByAdmin ? 'Hidden by Jaipur Technology' : l.live ? 'Live' : 'Paused'}</span>
                </li>
              ))}
            </ul>
          )}</ShowMore>
        </section>
      )}

      {SHOW_SUPPLY && data && tab === 'payouts' && (
        <>
          <PaymentDetailsCard />
          <section className="jt-section-card">
            <h2 className="font-title text-title-lg text-light-on-surface">Payouts from Jaipur Technology</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">A payout becomes due when you fulfil an order or a customer accepts a project. Jaipur Technology marks it paid.</p>
            <ul className="flex flex-col divide-y divide-light-outline-variant">
              <ShowMore items={data.orders.filter((o) => o.kind === 'order' && o.payoutStatus !== 'not_due')} label="payouts">{(visible) => visible.map((o) => (
                <li key={o.id} className="py-gutter-sm flex items-center justify-between gap-gutter-sm"><span className="font-body text-body-md">{o.ref} · {o.title}</span><StatusBadge status={o.payoutStatus} /></li>
              ))}</ShowMore>
              {data.projects.flatMap((p) => p.members.filter((m) => m.id === user.id && m.payoutStatus && m.payoutStatus !== 'not_due').map((m) => (
                <li key={p.id} className="py-gutter-sm flex items-center justify-between gap-gutter-sm"><span className="font-body text-body-md">{p.ref} · {p.title}</span><StatusBadge status={m.payoutStatus} /></li>
              )))}
            </ul>
            {s.payoutsPending === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">Nothing due right now.</p>}
          </section>
        </>
      )}

      <Modal open={!!decision} title={decision ? `${DECISION[decision.status]} ${decision.order.ref}` : ''} onClose={() => setDecision(null)}>
        {decision && (
          <form onSubmit={decide} className="flex flex-col gap-gutter-md">
            <p className="font-body text-body-md text-light-on-surface-variant">{decision.order.title} for {decision.order.buyer?.company}. The customer and Jaipur Technology see your note.</p>
            <Field label={decision.status === 'declined' ? 'Reason' : 'Note'} htmlFor="pv-note">
              <textarea id="pv-note" rows={3} maxLength={2000} required={decision.status === 'declined'} value={note} onChange={(e) => setNote(e.target.value)} className="jt-input" />
            </Field>
            <div className="flex justify-end gap-gutter-sm">
              <button type="button" onClick={() => setDecision(null)} className="jt-btn-secondary">Cancel</button>
              <button type="submit" className="jt-btn-primary">{DECISION[decision.status]}</button>
            </div>
          </form>
        )}
      </Modal>
      {chat.drawer}
    </PageShell>
  );
}

