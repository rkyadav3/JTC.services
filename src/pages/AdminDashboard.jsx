import { useCallback, useEffect, useMemo, useState } from 'react';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { PillarChip, StatusBadge } from '../components/Badges.jsx';
import { Field, FormError } from '../components/Field.jsx';
import Drawer, { Modal } from '../components/Drawer.jsx';
import Timeline from '../components/Timeline.jsx';
import Segmented from '../components/Segmented.jsx';
import MembersPanel from '../components/OpsMembers.jsx';
import { adminBanks, adminCreateUser, adminOffers, adminRequests, adminRouteLoan, adminSaveOffer, adminSetOfferActive, adminSetUser, adminSummary, adminUpdateEnquiry, adminUsers } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';
import { useToast } from '../components/Toast.jsx';
import { formatDateTime, requestTitle, timeAgo } from '../lib/format.js';
import { DIVISIONS } from '../data/divisions.js';
import { MarketplaceLinks, RoleApprovals } from '../components/AdminMarketplace.jsx';
import { ChatDrawer } from '../components/Chat.jsx';
import { EnquiryFlowPanel } from '../components/EnquiryFlow.jsx';
import { MeetingsBoard } from '../components/Meetings.jsx';
import {
  AttentionStrip, FindWork, DeliveriesPanel, EmailPanel, OPS_TABS, OrdersPanel, ProjectsPanel, ServicesPanel, SettingsPanel, SupportPanel,
  TrackingPanel, teamChatWith, useTabParam,
} from '../components/Ops.jsx';
import { ShowMore } from '../components/ShowMore.jsx';
import { OfferingsPanel } from '../components/OpsOfferings.jsx';
import { OrderSummary } from '../components/OrderSummary.jsx';
import { ForgePanel } from '../components/OpsForge.jsx';
import { AUDIENCES, AUDIENCE_SHORT, CATEGORY_LABEL, INSTITUTION_LABEL, OFFER_CATEGORIES } from '../lib/offerings.js';
import { BusinessesPanel, CatalogPanel, DealsPanel, EngineersPanel, ProblemsPanel, SourcingPanel } from '../components/OpsB2B.jsx';

const RUN_GROUP = Object.fromEntries(DIVISIONS.run.groups);
const formName = (r) => (r.type === 'loan' ? 'Bank Loan Enquiry Form' : r.pillar === 'finance' ? 'Capital Offering Enquiry' : FORM_NAME[r.pillar]);
const FORM_NAME = {
  grow: 'Grow Offering Enquiry',
  visibility: 'Visibility Offering Enquiry',
  run: 'Run Module Enquiry',
  finance: 'Bank Loan Enquiry Form',
};
const DIVISION_LEADS = ['Grow Lead Architect', 'Run Automation Lead', 'Visibility Lead', 'Finance Desk Lead'];

export default function AdminDashboard() {
  const toast = useToast();
  const { user } = useAuth();
  const isSuper = user?.role === 'superadmin';
  const [area, setArea] = useTabParam('requests');
  const [projectPrefill, setProjectPrefill] = useState(null);
  const [summary, setSummary] = useState(null);
  const [requests, setRequests] = useState([]);
  const [offers, setOffers] = useState([]);
  const [banks, setBanks] = useState([]);
  const [pillarFilter, setPillarFilter] = useState('all');
  const [productFilter, setProductFilter] = useState('all');
  const [inspect, setInspect] = useState(null);
  const [chat, setChat] = useState(null);
  const chatWith = (u) => teamChatWith(u, setChat, toast);
  const openThread = (id) => setChat({ threadId: id });
  const [workspace, setWorkspace] = useState(null);
  const isFlow = (r) => r.type === 'enquiry' && r.pillar !== 'finance';
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    try {
      const [s, r, o, b] = await Promise.all([adminSummary(), adminRequests(), adminOffers(), adminBanks()]);
      setSummary(s); setRequests(r); setOffers(o); setBanks(b);
    } catch (e) { setError(e.message); }
  }, []);
  useEffect(() => { load(); }, [load]);

  const tableRows = useMemo(() => requests.filter((r) => pillarFilter === 'all' || r.pillar === pillarFilter), [requests, pillarFilter]);
  const products = requests.filter((r) => r.pillar === 'run' && (productFilter === 'all' || r.itemGroup === productFilter));
  const financeQueue = requests.filter((r) => r.type === 'loan' && r.status === 'submitted');

  async function updateEnquiry(item, body, msg) {
    try {
      const enquiry = await adminUpdateEnquiry(item.id, body);
      toast(msg);
      setRequests((rs) => rs.map((r) => (r.id === enquiry.id ? enquiry : r)));
      if (inspect?.id === enquiry.id) setInspect(enquiry);
      adminSummary().then(setSummary).catch(() => {});
    } catch (e) { toast(e.message, 'error'); }
  }

  async function routeLoan(item, note = '') {
    try {
      const loan = await adminRouteLoan(item.id, note);
      toast(`#${loan.ref} routed to ${loan.bank.name}.`);
      setRequests((rs) => rs.map((r) => (r.id === loan.id ? loan : r)));
      if (inspect?.id === loan.id) setInspect(loan);
    } catch (e) { toast(e.message, 'error'); }
  }

  if (error) return <PageShell section="Operations Center"><p className="text-light-error">{error}</p></PageShell>;

  const KPI = summary ? [
    { label: 'ACTIVE SITE USERS', value: summary.users, note: `${summary.activeNow} active in the last 15 min`, tone: 'text-light-on-surface', noteTone: 'text-light-secondary' },
    { label: 'SERVICE FORM REQUESTS', value: summary.serviceRequests, note: 'Grow, Visibility & Finance', tone: 'text-light-primary' },
    { label: 'RUN MODULE ENQUIRIES', value: summary.productEnquiries, note: 'From the 20-module Run catalog', tone: 'text-light-on-surface' },
    { label: 'FINANCIER / BANK OFFERS', value: summary.offers, note: `${summary.pendingLoans} loan enquiries to route`, tone: 'text-light-tertiary' },
  ] : [];

  return (
    <PageShell section="Operations Center" action={
      <>
        <button type="button" onClick={() => setChat({ inbox: true })} aria-label="Chat" className="jt-btn-secondary"><Icon name="chat" /><span className="hidden sm:inline">Chat</span></button>
        {isSuper && area === 'requests' && <a href="#offers" className="jt-btn-primary hidden sm:inline-flex"><Icon name="add_card" /><span>List Bank Offer</span></a>}
      </>
    }>
      <section className="flex flex-col gap-gutter-xs animate-fade-up">
        <span className="font-mono text-label-sm text-light-primary">{isSuper ? 'SUPERADMIN COMMAND CENTER' : 'JAIPUR TECHNOLOGY TEAM'} · TYPE 3</span>
        <h1 className="font-headline text-headline-lg text-light-on-surface">Operations Center</h1>
        <p className="font-body text-body-md text-light-on-surface-variant max-w-3xl text-pretty">
          Everything on the platform goes through Jaipur Technology: requests, orders, projects, deliveries, services, support and email. Track every customer, provider and bank from here.
        </p>
      </section>

      <AttentionStrip onGo={(t) => (t === 'chat' ? setChat({ inbox: true }) : setArea(t))} />
      <FindWork onGo={setArea} />

      <nav aria-label="Operations areas" className="sticky top-[68px] z-10 bg-light-background/95 backdrop-blur py-gutter-xs -mx-gutter-xs px-gutter-xs overflow-x-auto">
        <Segmented value={area} onChange={setArea} options={OPS_TABS(user?.role)} />
      </nav>

      {area === 'problems' && <ProblemsPanel onGo={setArea} />}
      {area === 'sourcing' && <SourcingPanel onGo={setArea} />}
      {area === 'deals' && <DealsPanel />}
      {area === 'engineers' && <EngineersPanel />}
      {area === 'catalog' && <CatalogPanel />}
      {area === 'members' && <MembersPanel />}
      {area === 'businesses' && <BusinessesPanel />}
      {area === 'offerings' && <OfferingsPanel />}
      {area === 'forge' && <ForgePanel />}
      {area === 'tracking' && <TrackingPanel onChat={chatWith} />}
      {area === 'orders' && <OrdersPanel onOpenThread={openThread} onChat={chatWith} />}
      {area === 'projects' && <ProjectsPanel onOpenThread={openThread} prefill={projectPrefill} />}
      {area === 'meetings' && <MeetingsBoard embedded />}
      {area === 'deliveries' && <DeliveriesPanel />}
      {area === 'services' && <ServicesPanel />}
      {area === 'support' && <SupportPanel onOpenThread={openThread} />}
      {area === 'email' && <EmailPanel />}
      {area === 'settings' && <SettingsPanel />}
      {area === 'users' && isSuper && <UsersPanel banks={banks} onChange={() => adminSummary().then(setSummary).catch(() => {})} />}

      {area === 'requests' && <>
      <section aria-label="Summary" className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-gutter-lg">
        {(summary ? KPI : [1, 2, 3, 4]).map((k, i) => (
          <article key={k.label || i} style={{ animationDelay: `${i * 60}ms` }} className="jt-card p-gutter-lg flex flex-col gap-gutter-xs animate-fade-up transition-transform duration-state-change hover:-translate-y-0.5 min-h-[112px]">
            {k.label && <>
              <span className="font-label text-label-sm text-light-on-surface-variant">{k.label}</span>
              <span className={`font-headline text-headline-lg tabular-nums ${k.tone}`}>{k.value}</span>
              <span className={`font-body text-body-sm ${k.noteTone || 'text-light-on-surface-variant'}`}>{k.note}</span>
            </>}
          </article>
        ))}
      </section>

      <MarketplaceLinks />

      {/* Users & submissions */}
      <section className="jt-section-card">
        <div className="flex flex-wrap items-center justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
          <div className="flex flex-col gap-gutter-xs">
            <h2 className="font-title text-title-lg text-light-on-surface">Site Users &amp; Form Submissions</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">See who is active on the portal, which form they filled, and which pillar services they selected.</p>
          </div>
          <Segmented value={pillarFilter} onChange={setPillarFilter} options={[['all', 'All'], ['grow', 'Grow'], ['run', 'Run'], ['visibility', 'Visibility'], ['finance', 'Finance']]} />
        </div>
        <ShowMore items={tableRows} label="requests">{(visible) => (
          <div className="overflow-x-auto">
            <table className="w-full text-left border-collapse min-w-[860px]">
              <thead>
                <tr className="border-b border-light-outline-variant text-light-on-surface-variant">
                  {['USER & COMPANY', 'PILLAR', 'FORM FILLED', 'SERVICE INTEREST', 'STATUS', 'LAST ACTIVE', 'ACTION'].map((h, i) => <th key={h} className={`py-gutter-sm pr-gutter-md font-label text-label-sm ${i === 6 ? 'text-right pr-0' : ''}`}>{h}</th>)}
                </tr>
              </thead>
              <tbody className="divide-y divide-light-outline-variant">
                {tableRows.length === 0 && <tr><td colSpan={7} className="py-gutter-lg text-center font-body text-body-md text-light-on-surface-variant">No submissions yet.</td></tr>}
                {visible.map((r) => (
                  <tr key={r.id} className="hover:bg-light-surface-container-low transition-colors duration-state-change">
                    <td className="py-gutter-md pr-gutter-md">
                      <div className="flex flex-col">
                        <span className="font-body text-body-md text-light-on-surface font-semibold">{r.user?.name}</span>
                        <span className="font-body text-body-sm text-light-on-surface-variant">{r.company || r.user?.company}</span>
                      </div>
                    </td>
                    <td className="py-gutter-md pr-gutter-md"><PillarChip pillar={r.pillar} /></td>
                    <td className="py-gutter-md pr-gutter-md font-body text-body-sm text-light-on-surface">{formName(r)} <span className="font-mono text-label-sm text-light-on-surface-variant">#{r.ref}</span></td>
                    <td className="py-gutter-md pr-gutter-md font-body text-body-sm text-light-on-surface-variant">{requestTitle(r)}</td>
                    <td className="py-gutter-md pr-gutter-md"><StatusBadge status={r.status} /></td>
                    <td className="py-gutter-md pr-gutter-md font-mono text-label-sm text-light-on-surface-variant tabular-nums whitespace-nowrap">{timeAgo(r.user?.lastSeenAt)}</td>
                    <td className="py-gutter-md text-right">{isFlow(r)
                      ? <button type="button" onClick={() => setWorkspace(r)} className="jt-btn-soft">Open</button>
                      : <button type="button" onClick={() => setInspect(r)} className="jt-btn-soft">Inspect</button>}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}</ShowMore>
      </section>

      {/* Run product enquiries */}
      <section className="jt-section-card">
        <div className="flex flex-wrap items-center justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
          <div className="flex flex-col gap-gutter-xs">
            <h2 className="font-title text-title-lg text-light-on-surface">Run Module Enquiries</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">Enquiries sent by logged-in users from the Run catalog appear here for a Superadmin quote.</p>
          </div>
          <Segmented value={productFilter} onChange={setProductFilter} options={[['all', 'All'], ...DIVISIONS.run.groups]} />
        </div>
        {products.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">No product enquiries in this view.</p>}
        <ShowMore items={products} label="enquiries">{(visible) => (
          <div className="grid grid-cols-1 md:grid-cols-2 gap-gutter-lg">
            {visible.map((p) => (
              <article key={p.id} className="rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col gap-gutter-sm">
                <div className="flex items-center justify-between gap-gutter-sm">
                  <span className="px-gutter-sm py-0.5 rounded-full font-label text-label-sm bg-light-secondary-container text-light-on-secondary-container">{RUN_GROUP[p.itemGroup] || 'Run Module'}</span>
                  <span className="font-mono text-label-sm text-light-on-surface-variant tabular-nums">#{p.ref}</span>
                </div>
                <h3 className="font-title text-title-md text-light-on-surface">{p.item}</h3>
                <p className="font-body text-body-sm text-light-on-surface-variant">By {p.user?.name} ({p.company}) · {p.notes}</p>
                <div className="flex flex-wrap items-center justify-between gap-gutter-sm pt-gutter-xs">
                  <StatusBadge status={p.status} />
                  <div className="flex gap-gutter-xs">
                    <button type="button" onClick={() => setWorkspace(p)} className={['submitted', 'in_review', 'gathering_details', 'proposal_declined'].includes(p.status)
                      ? 'px-gutter-md py-1.5 rounded bg-light-primary text-light-on-primary font-label text-label-sm hover:bg-light-primary-container transition-colors active:scale-[0.98]' : 'jt-btn-soft'}>
                      {['submitted', 'in_review', 'gathering_details', 'proposal_declined'].includes(p.status) ? 'Scope & Propose' : 'Open'}</button>
                  </div>
                </div>
              </article>
            ))}
          </div>
        )}</ShowMore>
      </section>

      {/* Offers + finance routing */}
      <section id="offers" className="grid grid-cols-1 lg:grid-cols-2 gap-gutter-xl scroll-mt-24">
        {isSuper ? <OffersPanel offers={offers} banks={banks} onChange={load} /> : (
          <div className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-sm">
            <h2 className="font-title text-title-lg text-light-on-surface">Bank &amp; NBFC Offers</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">{offers.filter((o) => o.active).length} live offers. Only the Superadmin adds or changes offers.</p>
          </div>
        )}
        <div className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-md">
          <div className="border-b border-light-outline-variant pb-gutter-sm">
            <h2 className="font-title text-title-lg text-light-on-surface">Finance Enquiries → Bank Routing</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">Enquiries arrive here and route directly to the partner Bank via Superadmin.</p>
          </div>
          {financeQueue.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">Nothing waiting to be routed.</p>}
          <ShowMore items={financeQueue} label="applications">{(visible) => (
            <div className="flex flex-col gap-gutter-sm">
              {visible.map((l) => (
                <div key={l.id} className="rounded border border-light-outline-variant p-gutter-md flex flex-col sm:flex-row sm:items-center justify-between gap-gutter-sm">
                  <div>
                    <p className="font-body text-body-md text-light-on-surface font-semibold">{l.company} · <span className="font-mono tabular-nums">{l.amountText}</span></p>
                    <p className="font-body text-body-sm text-light-on-surface-variant">Target: {l.offerTitle} ({l.bank?.shortName}) · #{l.ref}</p>
                  </div>
                  <div className="flex gap-gutter-xs shrink-0">
                    <button type="button" onClick={() => setInspect(l)} className="jt-btn-soft">Inspect</button>
                    <button type="button" onClick={() => routeLoan(l)} className="px-gutter-md py-1.5 rounded bg-light-primary text-light-on-primary font-label text-label-sm hover:bg-light-primary-container transition-colors active:scale-[0.98]">Route to Bank</button>
                  </div>
                </div>
              ))}
            </div>
          )}</ShowMore>
        </div>
      </section>

      <RoleApprovals onChat={chatWith} />
      </>}

      <Drawer open={!!workspace} wide onClose={() => setWorkspace(null)} title={workspace ? `#${workspace.ref} · ${workspace.company || workspace.user?.name || ''}` : ''}>
        {workspace && <>
          <p className="font-body text-body-sm text-light-on-surface-variant">{formName(workspace)} · {requestTitle(workspace)} · from {workspace.user?.name} ({workspace.contactEmail || workspace.user?.email})</p>
          {workspace.notes && <p className="font-body text-body-md text-light-on-surface whitespace-pre-line rounded bg-light-surface-container-low p-gutter-md">{workspace.notes}</p>}
          <EnquiryFlowPanel enquiryId={workspace.id} who="team" onChanged={() => load()} onOpenThread={openThread} />
          <div className="flex flex-wrap gap-gutter-xs border-t border-light-outline-variant pt-gutter-md">
            <button type="button" onClick={() => { const r = workspace; setWorkspace(null); setInspect(r); }} className="jt-btn-soft">Assign, Close or Start Project Directly</button>
          </div>
          <h4 className="font-label text-label-lg text-light-on-surface pt-gutter-sm">Timeline</h4>
          <Timeline history={workspace.history} />
        </>}
      </Drawer>
      <ChatDrawer state={chat} onClose={() => setChat(null)} onOpenThread={(id) => setChat(id ? { threadId: id } : { inbox: true })} />
      <InspectDrawer item={inspect} onClose={() => setInspect(null)} onUpdate={updateEnquiry} onRoute={routeLoan}
        onStartProject={(r) => { setInspect(null); setProjectPrefill({ customerId: r.user?.id, pillar: r.pillar === 'run' ? 'run' : r.pillar === 'visibility' ? 'visibility' : 'grow', title: r.item, summary: r.notes, sourceRef: r.ref }); setArea('projects'); }} />
    </PageShell>
  );
}

function InspectDrawer({ item, onClose, onUpdate, onRoute, onStartProject }) {
  const [assignee, setAssignee] = useState('');
  const [note, setNote] = useState('');
  useEffect(() => { setAssignee(item?.assignedTo || ''); setNote(''); }, [item?.id]); // eslint-disable-line react-hooks/exhaustive-deps
  if (!item) return null;
  const isLoan = item.type === 'loan';
  const closed = ['withdrawn', 'closed', 'approved', 'declined'].includes(item.status);

  return (
    <Drawer open onClose={onClose} title={item.user?.name || 'Request'}
      footer={!closed && (
        isLoan ? (item.status === 'submitted' && (
          <button type="button" onClick={() => onRoute(item, note)} className="jt-btn-primary w-full">Route to {item.bank?.shortName || 'Bank'}</button>
        )) : item._quote ? (
          <button type="button" disabled={!note.trim()} onClick={() => onUpdate(item, { status: 'quote_sent', note }, `Quote sent for #${item.ref}.`)} className="jt-btn-primary w-full">Send Quote</button>
        ) : (
          <button type="button" disabled={!assignee.trim()} onClick={() => onUpdate(item, { assignedTo: assignee, note }, `Assigned to ${assignee}.`)} className="jt-btn-primary w-full">Assign to Division Lead</button>
        )
      )}>
      <p className="font-label text-label-md text-light-primary">{item.company || item.user?.company}</p>
      <p className="font-mono text-label-sm text-light-on-surface-variant">{(formName(item) || '').toUpperCase()} · #{item.ref}</p>
      <div className="flex flex-wrap items-center gap-gutter-sm"><PillarChip pillar={item.pillar} /><StatusBadge status={item.status} /></div>
      {item.order && <OrderSummary order={item.order} title="Order the member confirmed" />}
      <dl className="grid grid-cols-[auto,1fr] gap-x-gutter-md gap-y-gutter-xs font-body text-body-sm">
        <dt className="text-light-on-surface-variant">Contact</dt><dd className="break-all">{item.contactEmail || item.user?.email}</dd>
        <dt className="text-light-on-surface-variant">Interest</dt><dd>{requestTitle(item)}</dd>
        {isLoan && <><dt className="text-light-on-surface-variant">Bank</dt><dd>{item.bank?.name}</dd></>}
        {item.assignedTo && <><dt className="text-light-on-surface-variant">Assigned</dt><dd>{item.assignedTo}</dd></>}
        <dt className="text-light-on-surface-variant">Submitted</dt><dd>{formatDateTime(item.createdAt)}</dd>
      </dl>
      {(item.notes || item.purpose) && <p className="font-body text-body-md text-light-on-surface whitespace-pre-line rounded bg-light-surface-container-low p-gutter-md">{item.notes || item.purpose}</p>}
      {item.bankNote && <p className="font-body text-body-sm text-light-on-surface-variant"><span className="font-label">Bank note:</span> {item.bankNote}</p>}

      {!closed && !isLoan && !item._quote && (
        <>
          <Field label="Division lead" htmlFor="assignee">
            <input id="assignee" list="leads" value={assignee} onChange={(e) => setAssignee(e.target.value)} placeholder="Pick or type a name" className="jt-input" />
            <datalist id="leads">{DIVISION_LEADS.map((l) => <option key={l} value={l} />)}</datalist>
          </Field>
          <div className="flex flex-wrap gap-gutter-xs">
            {item.status !== 'closed' && <button type="button" onClick={() => onUpdate(item, { status: 'closed', note: note || 'Closed by Superadmin' }, `#${item.ref} closed.`)} className="jt-btn-soft">Mark Closed</button>}
            {item.pillar !== 'finance' && <button type="button" onClick={() => onStartProject(item)} className="jt-btn-soft"><Icon name="account_tree" />Start Project</button>}
          </div>
        </>
      )}
      {!closed && (isLoan ? item.status === 'submitted' : true) && (
        <Field label={item._quote ? 'Quote details for the customer' : 'Note (optional, shown on the timeline)'} htmlFor="admin-note">
          <textarea id="admin-note" rows={3} value={note} onChange={(e) => setNote(e.target.value)} className="jt-input" maxLength={1000}
            placeholder={item._quote ? 'e.g. ₹4.2 L for 3 plant licenses, 12-month support' : ''} />
        </Field>
      )}
      <h4 className="font-label text-label-lg text-light-on-surface pt-gutter-sm">Timeline</h4>
      <Timeline history={item.history} />
    </Drawer>
  );
}

function OffersPanel({ offers, banks, onChange }) {
  const toast = useToast();
  const [open, setOpen] = useState(false);
  const [form, setForm] = useState({ bankId: '', title: '', rate: '', cap: '', category: 'business_loan', audiences: AUDIENCES.map(([v]) => v) });
  const [err, setErr] = useState('');
  useEffect(() => { if (!form.bankId && banks[0]) setForm((f) => ({ ...f, bankId: banks[0].id })); }, [banks]); // eslint-disable-line react-hooks/exhaustive-deps

  async function submit(e) {
    e.preventDefault(); setErr('');
    try {
      await adminSaveOffer(form);
      toast('Offer published.');
      setForm((f) => ({ ...f, title: '', rate: '', cap: '' })); setOpen(false);
      onChange();
    } catch (e2) { setErr(e2.message); }
  }
  async function toggle(o) {
    try { await adminSetOfferActive(o.id, !o.active); toast(o.active ? 'Offer hidden from customers.' : 'Offer is live again.'); onChange(); }
    catch (e) { toast(e.message, 'error'); }
  }

  return (
    <div className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-md">
      <div className="flex items-start justify-between gap-gutter-sm border-b border-light-outline-variant pb-gutter-sm">
        <div>
          <h2 className="font-title text-title-lg text-light-on-surface">Bank, NBFC & Insurance Offers</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Each offer has a category and shows only to the types of business you tick.</p>
        </div>
        <button type="button" onClick={() => setOpen((o) => !o)} className="jt-btn-soft shrink-0">{open ? 'Cancel' : '+ Add Offer'}</button>
      </div>
      {open && (
        <form onSubmit={submit} className="rounded bg-light-surface-container-low p-gutter-md flex flex-col gap-gutter-sm animate-fade-up">
          <select aria-label="Bank, NBFC or insurer" value={form.bankId} onChange={(e) => setForm({ ...form, bankId: e.target.value })} className="jt-input">{banks.map((b) => <option key={b.id} value={b.id}>{b.name} · {INSTITUTION_LABEL[b.kind] || 'Bank'}</option>)}</select>
          <input aria-label="Offer name" required value={form.title} onChange={(e) => setForm({ ...form, title: e.target.value })} placeholder="Offer name" className="jt-input" />
          <select aria-label="Category" value={form.category} onChange={(e) => setForm({ ...form, category: e.target.value })} className="jt-input">
            <optgroup label="Loans and credit">{OFFER_CATEGORIES.filter((c) => c[2] === 'loan').map(([v, l]) => <option key={v} value={v}>{l}</option>)}</optgroup>
            <optgroup label="Insurance">{OFFER_CATEGORIES.filter((c) => c[2] === 'insurance').map(([v, l]) => <option key={v} value={v}>{l}</option>)}</optgroup>
          </select>
          <div className="flex flex-wrap gap-gutter-sm" role="group" aria-label="Who sees it">
            {AUDIENCES.map(([v, l]) => (
              <label key={v} className="inline-flex items-center gap-gutter-xs font-body text-body-sm">
                <input type="checkbox" className="rounded" checked={form.audiences.includes(v)} onChange={(e) => setForm({ ...form, audiences: e.target.checked ? [...form.audiences, v] : form.audiences.filter((x) => x !== v) })} />{l}
              </label>
            ))}
          </div>
          <div className="grid grid-cols-2 gap-gutter-sm">
            <input aria-label="Rate" required value={form.rate} onChange={(e) => setForm({ ...form, rate: e.target.value })} placeholder="Rate (e.g. 8.7% p.a.)" className="jt-input" />
            <input aria-label="Cap" value={form.cap} onChange={(e) => setForm({ ...form, cap: e.target.value })} placeholder="Cap (e.g. ₹2 Cr)" className="jt-input" />
          </div>
          <FormError error={err} />
          <div className="flex justify-end gap-gutter-sm">
            <button type="button" onClick={() => setOpen(false)} className="jt-btn-secondary">Cancel</button>
            <button type="submit" className="jt-btn-primary">Publish Offer</button>
          </div>
        </form>
      )}
      <ShowMore items={offers} label="offers">{(visible) => (
        <ul className="divide-y divide-light-outline-variant">
          {visible.map((o) => (
            <li key={o.id} className={`py-gutter-sm flex items-center justify-between gap-gutter-sm ${o.active ? '' : 'opacity-60'}`}>
              <div className="min-w-0">
                <p className="font-body text-body-md text-light-on-surface font-semibold truncate">{o.title}</p>
                <p className="font-body text-body-sm text-light-on-surface-variant truncate">{CATEGORY_LABEL[o.category] || 'Loan'} · {o.bank.name || o.cap} · {o.audiences.map((a) => AUDIENCE_SHORT[a]).join(', ')}</p>
              </div>
              <div className="flex items-center gap-gutter-sm shrink-0">
                <span className="font-mono text-label-sm text-light-secondary tabular-nums">{o.rate}</span>
                <button type="button" onClick={() => toggle(o)} className="font-label text-label-sm text-light-on-surface-variant hover:text-light-primary underline">{o.active ? 'Hide' : 'Show'}</button>
              </div>
            </li>
          ))}
        </ul>
      )}</ShowMore>
    </div>
  );
}

const ROLE_LABEL = { customer: 'Customer (Type 2)', provider: 'Provider (Type 1)', partner: 'Bank / NBFC officer (Type 1)', staff: 'Jaipur Technology team (Type 3)', superadmin: 'Superadmin (Type 3)' };

function UsersPanel({ banks, onChange }) {
  const { user: me } = useAuth();
  const toast = useToast();
  const [users, setUsers] = useState([]);
  const [q, setQ] = useState('');
  const [role, setRole] = useState('all');
  const [adding, setAdding] = useState(false);
  const [form, setForm] = useState({ name: '', email: '', role: 'partner', bankId: '', company: '', password: '' });
  const [err, setErr] = useState('');

  const load = useCallback(() => {
    adminUsers({ q, role }).then(setUsers).catch((e) => toast(e.message, 'error'));
  }, [q, role, toast]);
  useEffect(() => { const t = setTimeout(load, 250); return () => clearTimeout(t); }, [load]);
  useEffect(() => { if (!form.bankId && banks[0]) setForm((f) => ({ ...f, bankId: banks[0].id })); }, [banks]); // eslint-disable-line react-hooks/exhaustive-deps

  async function update(u, body, msg) {
    try { await adminSetUser(u.id, body); toast(msg); load(); onChange(); }
    catch (e) { toast(e.message, 'error'); }
  }
  async function create(e) {
    e.preventDefault(); setErr('');
    try {
      await adminCreateUser(form);
      toast(`${form.name} added.`);
      setAdding(false); setForm((f) => ({ ...f, name: '', email: '', company: '', password: '' }));
      load(); onChange();
    } catch (e2) { setErr(e2.message); }
  }

  return (
    <section className="jt-section-card">
      <div className="flex flex-wrap items-center justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
        <div className="flex flex-col gap-gutter-xs">
          <h2 className="font-title text-title-lg text-light-on-surface">User Accounts</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Add bank officers, providers and team members, change roles, and deactivate or reactivate accounts. Only the Superadmin can do this (Rules R1.3).</p>
        </div>
        <div className="flex flex-wrap items-center gap-gutter-sm">
          <input aria-label="Search users" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search name, email, company" className="jt-input w-56" />
          <select aria-label="Role filter" value={role} onChange={(e) => setRole(e.target.value)} className="jt-input w-40">
            <option value="all">All roles</option><option value="customer">Customers</option><option value="provider">Providers</option><option value="partner">Bank officers</option><option value="staff">Team</option><option value="superadmin">Superadmins</option>
          </select>
          <button type="button" onClick={() => setAdding(true)} className="jt-btn-primary"><Icon name="person_add" /><span>Add User</span></button>
        </div>
      </div>
      <ShowMore items={users} label="users">{(visible) => (
        <div className="overflow-x-auto">
          <table className="w-full text-left border-collapse min-w-[820px]">
            <thead>
              <tr className="border-b border-light-outline-variant text-light-on-surface-variant">
                {['NAME & EMAIL', 'COMPANY / BANK', 'ROLE', 'LAST ACTIVE', 'STATUS', 'ACTION'].map((h, i) => <th key={h} className={`py-gutter-sm pr-gutter-md font-label text-label-sm ${i === 5 ? 'text-right pr-0' : ''}`}>{h}</th>)}
              </tr>
            </thead>
            <tbody className="divide-y divide-light-outline-variant">
              {visible.map((u) => (
                <tr key={u.id} className="hover:bg-light-surface-container-low transition-colors duration-state-change">
                  <td className="py-gutter-md pr-gutter-md">
                    <div className="flex flex-col"><span className="font-body text-body-md text-light-on-surface font-semibold">{u.name}{u.id === me.id ? ' (you)' : ''}</span><span className="font-body text-body-sm text-light-on-surface-variant">{u.email}</span></div>
                  </td>
                  <td className="py-gutter-md pr-gutter-md font-body text-body-sm text-light-on-surface">{u.role === 'partner' ? u.bank?.name : u.company}</td>
                  <td className="py-gutter-md pr-gutter-md">
                    <select aria-label={`Role for ${u.name}`} value={u.role} disabled={u.id === me.id}
                      onChange={(e) => {
                        const next = e.target.value;
                        if (next === 'partner') return toast('To make someone a bank officer, add them with Add User and pick their bank.', 'error');
                        if (window.confirm(`Change ${u.name} to ${ROLE_LABEL[next]}?`)) update(u, { role: next }, `${u.name} is now ${ROLE_LABEL[next]}.`);
                      }}
                      className="rounded border border-light-outline-variant bg-light-surface-container-lowest py-1 pl-2 pr-8 font-label text-label-sm">
                      {Object.entries(ROLE_LABEL).map(([v, l]) => <option key={v} value={v}>{l}</option>)}
                    </select>
                  </td>
                  <td className="py-gutter-md pr-gutter-md font-mono text-label-sm text-light-on-surface-variant whitespace-nowrap">{timeAgo(u.lastSeenAt)}</td>
                  <td className="py-gutter-md pr-gutter-md">
                    <span className={`font-label text-label-sm ${u.active ? 'text-light-secondary' : 'text-light-error'}`}>{u.active ? 'Active' : 'Deactivated'}</span>
                  </td>
                  <td className="py-gutter-md text-right">
                    {u.id !== me.id && (
                      <button type="button" onClick={() => update(u, { active: !u.active }, u.active ? `${u.name} deactivated.` : `${u.name} reactivated.`)} className="jt-btn-soft">{u.active ? 'Deactivate' : 'Reactivate'}</button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}</ShowMore>

      <Modal open={adding} title="Add User" onClose={() => setAdding(false)}>
        <form onSubmit={create} className="flex flex-col gap-gutter-md">
          <Field label="Role" htmlFor="nu-role">
            <select id="nu-role" value={form.role} onChange={(e) => setForm({ ...form, role: e.target.value })} className="jt-input">
              <option value="partner">Bank / NBFC officer</option><option value="customer">Customer</option><option value="provider">Provider</option><option value="staff">Jaipur Technology team member</option><option value="superadmin">Superadmin</option>
            </select>
          </Field>
          {form.role === 'partner' ? (
            <Field label="Bank" htmlFor="nu-bank">
              <select id="nu-bank" value={form.bankId} onChange={(e) => setForm({ ...form, bankId: e.target.value })} className="jt-input">{banks.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}</select>
            </Field>
          ) : (
            <Field label="Company" htmlFor="nu-company"><input id="nu-company" value={form.company} onChange={(e) => setForm({ ...form, company: e.target.value })} className="jt-input" /></Field>
          )}
          <Field label="Full Name" htmlFor="nu-name"><input id="nu-name" required value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} className="jt-input" /></Field>
          <Field label="Email" htmlFor="nu-email"><input id="nu-email" type="email" required value={form.email} onChange={(e) => setForm({ ...form, email: e.target.value })} className="jt-input" /></Field>
          <Field label="Temporary Password" htmlFor="nu-pw" hint="Share it with them privately. They can change it from Profile.">
            <input id="nu-pw" required minLength={8} value={form.password} onChange={(e) => setForm({ ...form, password: e.target.value })} className="jt-input" autoComplete="new-password" />
          </Field>
          <FormError error={err} />
          <button type="submit" className="jt-btn-primary">Create Account</button>
        </form>
      </Modal>
    </section>
  );
}
