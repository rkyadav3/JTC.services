// /my/:id — one thing the member has bought or rented (v0.14, Rules R26.5): its own small dashboard. Plant Monitoring is
// the worked example; until Jaipur Technology connects the member's machines it shows sample readings, marked as such.
// How to use it, its health and its reports come in a later update.
import { useEffect, useState } from 'react';
import { Link, Navigate, useParams } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PortalHeaderBase } from '../components/PortalHeader.jsx';
import { ChatDrawer } from '../components/Chat.jsx';
import { useToast } from '../components/Toast.jsx';
import { myCartOrder, myOffering } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';
import { CartOrderSummary, OrderSummary } from '../components/OrderSummary.jsx';
import ForgeService from '../components/ForgeService.jsx';
import { openSupportChat } from '../lib/platform.js';
import { TOOL_PAGES } from '../lib/inventory.js';
import { DIVISIONS } from '../data/divisions.js';

const SAMPLE = {
  machines: [
    ['Line 1', 'CNC turning centre', 'running', '6 h 20 min'],
    ['Line 1', 'Packing machine', 'running', '6 h 05 min'],
    ['Line 2', 'Injection moulding press', 'stopped', '25 min'],
    ['Line 2', 'Air compressor', 'running', '2 days'],
    ['Line 3', 'Paint booth exhaust', 'idle', '1 h 10 min'],
    ['Utilities', 'Main power panel', 'running', '12 days'],
  ],
  alerts: [
    ['error', 'Injection moulding press on Line 2 stopped', '25 min ago'],
    ['warning', 'Air compressor running hot (sample reading)', '1 h ago'],
  ],
  required: [
    'Share the list of machines and lines you want to watch',
    'Give Jaipur Technology access to the plant network for the gateway',
    'Pick who gets the alerts: names and phone numbers',
  ],
};
const STATE = { running: ['Running', 'text-success', 'play_circle'], stopped: ['Stopped', 'text-light-error', 'stop_circle'], idle: ['Idle', 'text-light-on-surface-variant', 'pause_circle'] };

export default function MyOffering() {
  const { id } = useParams();
  const toast = useToast();
  const [m, setM] = useState(undefined);
  const [error, setError] = useState('');
  const [chat, setChat] = useState(null);
  useEffect(() => { myOffering(id).then(setM).catch((e) => { setError(e.message); setM(null); }); }, [id]);
  const ask = async () => { try { setChat({ threadId: await openSupportChat() }); } catch (e) { toast(e.message, 'error'); } };
  const monitoring = m?.key === 'plant-monitoring';
  const det = m?.details || {};
  if (m && TOOL_PAGES[m.key]) return <Navigate to={TOOL_PAGES[m.key]} replace />; // Inventory and Billing open the working tool (R34.1)
  const count = (st) => SAMPLE.machines.filter((x) => x[2] === st).length;

  return (
    <div className="min-h-screen flex flex-col">
      <PortalHeaderBase back={{ to: '/dashboard', label: 'Back to My Dashboard' }} section={m ? m.title : 'My Dashboard'} />
      <main className="flex-1 max-w-6xl w-full mx-auto px-gutter-md md:px-page-margin py-gutter-xl flex flex-col gap-gutter-lg">
        {m === undefined && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
        {m === null && (
          <section className="jt-section-card items-start">
            <Icon name="search_off" className="text-[32px] text-light-on-surface-variant" />
            <h1 className="font-headline text-headline-md">{/not in your account/i.test(error) ? 'This is not in your account' : 'This page could not open'}</h1>
            <p className="font-body text-body-md text-light-on-surface-variant">{/not in your account/i.test(error) ? 'It may belong to another account.' : error}</p>
            <Link to="/dashboard" className="jt-btn-primary">Go to My Dashboard</Link>
          </section>
        )}
        {m && (
          <>
            <section className="flex flex-col sm:flex-row sm:items-center justify-between gap-gutter-md animate-fade-up">
              <div className="flex items-center gap-gutter-md">
                <span className="w-14 h-14 rounded-full bg-light-surface-container-low flex items-center justify-center shrink-0"><Icon name={m.icon} className="text-[30px] text-light-primary" /></span>
                <div className="flex flex-col gap-0.5">
                  <span className="font-mono text-label-sm text-light-on-surface-variant">{DIVISIONS[m.pillar]?.section.toUpperCase()} · {m.order?.starter ? 'ADDED' : m.kind === 'rent' ? 'RENTED' : 'BOUGHT'} {new Date(m.since).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' }).toUpperCase()}</span>
                  <h1 className="font-headline text-headline-md text-light-on-surface">{m.title}</h1>
                  <p className="font-body text-body-sm text-light-on-surface-variant">{m.planName ? `${m.planName} · ` : ''}{m.quantity > 1 ? `Quantity ${m.quantity} · ` : ''}{m.order?.starter ? 'Starter app, free' : 'Free for now'}{m.requestRef ? ` · #${m.requestRef}` : ''}</p>
                </div>
              </div>
              <div className="flex items-center gap-gutter-sm self-start sm:self-auto">
                <span className={`px-gutter-md py-1 rounded-full font-label text-label-md ${m.status === 'active' ? 'bg-light-secondary-container text-light-on-secondary-container' : 'bg-light-surface-container-low text-light-on-surface-variant'}`}>{m.status === 'active' ? 'Active' : 'Paused'}</span>
                <Link to={`/my/${m.id}/order`} className="jt-btn-secondary"><Icon name="receipt_long" />Order Summary</Link>
              </div>
            </section>

            {m.reports ? <ForgeService m={m} /> : monitoring ? (
              <>
                <p role="note" className="rounded-lg border border-light-tertiary bg-light-surface-container-low p-gutter-md font-body text-body-md text-light-on-surface flex gap-gutter-sm">
                  <Icon name="science" className="text-[22px] text-light-tertiary shrink-0" />
                  <span><b>Sample data.</b> These readings show how your screen will look. Once Jaipur Technology connects your machines, your own readings appear here.</span>
                </p>
                <section aria-label="Summary" className="grid grid-cols-2 lg:grid-cols-4 gap-gutter-md">
                  {[['precision_manufacturing', 'Machines watched', SAMPLE.machines.length, 'text-light-on-surface'], ['play_circle', 'Running', count('running'), 'text-success'],
                    ['stop_circle', 'Stopped', count('stopped'), 'text-light-error'], ['notifications_active', 'Alerts', SAMPLE.alerts.length, 'text-light-tertiary']].map(([icon, label, v, tone]) => (
                    <div key={label} className="jt-card p-gutter-lg flex flex-col gap-gutter-xs">
                      <Icon name={icon} className={`text-[22px] ${tone}`} />
                      <span className={`font-headline text-headline-md tabular-nums ${tone}`}>{v}</span>
                      <span className="font-label text-label-md text-light-on-surface-variant">{label}</span>
                    </div>
                  ))}
                </section>
                <div className="grid grid-cols-1 lg:grid-cols-3 gap-gutter-lg items-start">
                  <section className="jt-section-card lg:col-span-2">
                    <h2 className="font-title text-title-lg text-light-on-surface">What is running</h2>
                    <div className="overflow-x-auto">
                      <table className="w-full text-left min-w-[480px]">
                        <thead><tr className="border-b border-light-outline-variant font-label text-label-sm text-light-on-surface-variant">{['LINE', 'MACHINE', 'STATUS', 'FOR'].map((h) => <th key={h} className="py-gutter-xs pr-gutter-md">{h}</th>)}</tr></thead>
                        <tbody className="divide-y divide-light-outline-variant">
                          {SAMPLE.machines.map(([line, name, st, since]) => (
                            <tr key={name}>
                              <td className="py-gutter-sm pr-gutter-md font-body text-body-sm text-light-on-surface-variant">{line}</td>
                              <td className="py-gutter-sm pr-gutter-md font-body text-body-md text-light-on-surface">{name}</td>
                              <td className={`py-gutter-sm pr-gutter-md font-label text-label-md ${STATE[st][1]}`}><span className="inline-flex items-center gap-1"><Icon name={STATE[st][2]} className="text-[18px]" />{STATE[st][0]}</span></td>
                              <td className="py-gutter-sm pr-gutter-md font-mono text-label-md tabular-nums text-light-on-surface-variant">{since}</td>
                            </tr>
                          ))}
                        </tbody>
                      </table>
                    </div>
                  </section>
                  <section className="jt-section-card">
                    <h2 className="font-title text-title-lg text-light-on-surface">Alerts</h2>
                    <ul className="flex flex-col gap-gutter-sm">
                      {SAMPLE.alerts.map(([tone, text, when]) => (
                        <li key={text} className="flex gap-gutter-sm">
                          <Icon name={tone === 'error' ? 'error' : 'warning'} className={`text-[20px] shrink-0 ${tone === 'error' ? 'text-light-error' : 'text-light-tertiary'}`} />
                          <span className="flex flex-col"><span className="font-body text-body-md text-light-on-surface">{text}</span><span className="font-body text-body-sm text-light-on-surface-variant">{when}</span></span>
                        </li>
                      ))}
                    </ul>
                  </section>
                </div>
                <section className="jt-section-card">
                  <h2 className="font-title text-title-lg text-light-on-surface">What is required to connect your plant</h2>
                  <ol className="flex flex-col gap-gutter-xs">
                    {SAMPLE.required.map((r, i) => <li key={r} className="flex gap-gutter-sm font-body text-body-md"><span className="w-6 h-6 rounded-full bg-light-primary text-white font-label text-label-sm flex items-center justify-center shrink-0">{i + 1}</span>{r}</li>)}
                  </ol>
                  <button type="button" onClick={ask} className="jt-btn-primary self-start"><Icon name="support_agent" />Message Jaipur Technology</button>
                </section>
              </>
            ) : (
              <section className="jt-section-card">
                <h2 className="font-title text-title-lg text-light-on-surface">What you have</h2>
                {m.body && <p className="font-body text-body-lg text-light-on-surface">{m.body}</p>}
                {det.intro && <p className="font-body text-body-md text-light-on-surface-variant whitespace-pre-line">{det.intro}</p>}
                {det.benefits?.length > 0 && <ul className="flex flex-col gap-gutter-xs">{det.benefits.map((b) => <li key={b} className="flex items-start gap-gutter-sm font-body text-body-md"><Icon name="check_circle" className="text-[20px] text-success shrink-0" />{b}</li>)}</ul>}
                <p className="rounded-lg bg-light-surface-container-low p-gutter-md font-body text-body-md text-light-on-surface">Jaipur Technology sets it up with you. What is running and what is required will show on this page.</p>
                <button type="button" onClick={ask} className="jt-btn-primary self-start"><Icon name="support_agent" />Message Jaipur Technology</button>
              </section>
            )}
            {!m.reports && (
              <section className="jt-section-card">
                <h2 className="font-title text-title-lg text-light-on-surface">Health and reports</h2>
                <p className="font-body text-body-md text-light-on-surface-variant">Coming in a later update.</p>
              </section>
            )}
          </>
        )}
      </main>
      <ChatDrawer state={chat} onClose={() => setChat(null)} onOpenThread={(tid) => setChat(tid ? { threadId: tid } : { inbox: true })} />
    </div>
  );
}

// /my/:id/order — the order summary of something the member has, to read again, print or save as PDF (R27.4).
// Orders made before v0.14.2 kept no breakdown; theirs is rebuilt from the order itself, with no price.
export function MyOrder() {
  const { id } = useParams();
  const { user } = useAuth();
  const [m, setM] = useState(undefined);
  const [error, setError] = useState('');
  useEffect(() => { myOffering(id).then(setM).catch((e) => { setError(e.message); setM(null); }); }, [id]);
  const order = m && (m.order || {
    orderNo: m.requestRef, date: m.since, kind: m.kind, item: m.title, planName: m.planName, quantity: m.quantity, months: m.months,
    includes: m.details?.benefits || [], priceSet: false, chargedToday: 0,
    buyer: { name: user?.name, company: user?.company, email: user?.email },
  });
  return (
    <div className="min-h-screen flex flex-col">
      <div className="print:hidden"><PortalHeaderBase back={{ to: `/my/${id}`, label: 'Back' }} section="Order summary" /></div>
      <main className="flex-1 max-w-3xl w-full mx-auto px-gutter-md md:px-page-margin py-gutter-xl flex flex-col gap-gutter-lg print:p-0 print:max-w-none">
        {m === undefined && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
        {m === null && <p className="font-body text-body-md text-light-on-surface-variant">{/not in your account/i.test(error) ? 'This order is not in your account.' : error}</p>}
        {order && <OrderSummary order={order} printable />}
      </main>
    </div>
  );
}

// The combined summary of a cart order (R30.4)
export function MyCartOrder() {
  const { ref } = useParams();
  const [o, setO] = useState(undefined); const [error, setError] = useState('');
  useEffect(() => { myCartOrder(ref).then(setO).catch((e) => { setError(e.message); setO(null); }); }, [ref]);
  return (
    <div className="min-h-screen flex flex-col">
      <div className="print:hidden"><PortalHeaderBase back={{ to: '/dashboard', label: 'Back' }} section="Cart order" /></div>
      <main className="flex-1 max-w-3xl w-full mx-auto px-gutter-md md:px-page-margin py-gutter-xl flex flex-col gap-gutter-lg print:p-0 print:max-w-none">
        {o === undefined && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
        {o === null && <p className="font-body text-body-md text-light-on-surface-variant">{/not in your account/i.test(error) ? 'This order is not in your account.' : error}</p>}
        {o && <CartOrderSummary o={o} />}
        {o && <ul className="flex flex-wrap gap-gutter-sm print:hidden">{o.items.map((i) => <li key={i.orderNo}><Link to={`/my/${i.memberOfferingId}`} className="jt-btn-secondary">Open {i.item}</Link></li>)}</ul>}
      </main>
    </div>
  );
}
