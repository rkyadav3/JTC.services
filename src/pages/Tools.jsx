// Free business tools (Rules R16): inventory, employees (HRM) and to-do notes for every business; clients (CRM) for Type 1.
// Everything here is private to the business. The Jaipur Technology team sees only whether each tool is in use.
import { useCallback, useEffect, useMemo, useState } from 'react';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { Modal } from '../components/Drawer.jsx';
import Segmented from '../components/Segmented.jsx';
import { useToast } from '../components/Toast.jsx';
import { ShowMore } from '../components/ShowMore.jsx';
import { Empty, StatTile } from '../components/Work.jsx';
import { useTabParam } from '../components/Ops.jsx';
import { PageIntro } from '../components/B2B.jsx';
import {
  crmActivities, crmAddActivity, crmDeleteContact, crmList, crmSaveContact, crmSaveDeal, crmTaskDone, hrAttendanceMonth, hrDecideLeave, hrList,
  hrMarkAttendance, hrSaveEmployee, hrSaveLeave, invList, invMove, invMoves, invSaveItem, myResaleOrders, toolsInfo,
} from '../lib/b2b.js';
import { formatDate, formatDateTime, rupees } from '../lib/format.js';
import { useAuth } from '../lib/auth.jsx';
import { todoDelete, todoList, todoSave } from '../lib/offerings.js';

const today = () => new Date(Date.now() + 5.5 * 3600e3).toISOString().slice(0, 10);

export default function Tools() {
  const { user } = useAuth();
  const isProvider = user?.role === 'provider';
  const [tab, setTab] = useTabParam('overview');
  const [info, setInfo] = useState(null);
  const [error, setError] = useState('');
  const loadInfo = useCallback(() => toolsInfo().then(setInfo).catch((e) => setError(user?.role === 'customer' && !user?.access ? 'Free tools for your business open here soon, once Jaipur Technology finishes its next update.' : e.message)), [user]);
  useEffect(() => { loadInfo(); }, [loadInfo, tab]);
  return (
    <PageShell section="Business Tools">
      <PageIntro eyebrow="FREE FOR JAIPUR TECHNOLOGY MEMBERS · PRIVATE TO YOU" title="Run your business"
        text={`${isProvider ? 'Inventory, clients, your team and your notes' : 'Inventory, your team and your notes'} in one place. Only your login can see this data in the portal; the Jaipur Technology team sees only whether you use each tool.${info?.feeRupees ? ` Maintenance fee: ${rupees(info.feeRupees)} a month.` : ' Free while you are a member.'}`} />
      <nav aria-label="Tools" className="overflow-x-auto"><Segmented value={tab} onChange={setTab} options={[['overview', 'Overview'], ['inventory', 'Billing & Inventory'], ...(isProvider ? [['crm', 'Clients (CRM)']] : []), ['hrm', 'Employees'], ['notes', 'To-Do & Notes']]} /></nav>
      <FormError error={error} />
      {tab === 'overview' && info && (
        <section className="grid grid-cols-2 lg:grid-cols-3 gap-gutter-md">
          <StatTile icon="inventory_2" label="Items in stock" value={info.inventory.items} note={info.inventory.low ? `${info.inventory.low} at or below reorder level` : 'All above reorder level'} tone={info.inventory.low ? 'text-warning' : 'text-success'} onClick={() => setTab('inventory')} />
          <StatTile icon="currency_rupee" label="Stock value at cost" value={rupees(info.inventory.stockValue)} onClick={() => setTab('inventory')} />
          {isProvider && <StatTile icon="contacts" label="Contacts" value={info.crm.contacts} note={`${rupees(info.crm.openPipeline)} in open deals`} tone="text-light-secondary" onClick={() => setTab('crm')} />}
          {isProvider && <StatTile icon="task_alt" label="Tasks due" value={info.crm.tasksDue} tone={info.crm.tasksDue ? 'text-warning' : 'text-success'} onClick={() => setTab('crm')} />}
          <StatTile icon="groups" label="Team" value={info.hrm.employees} note={`${info.hrm.presentToday} present today`} tone="text-light-tertiary" onClick={() => setTab('hrm')} />
          <StatTile icon="beach_access" label="Leave to approve" value={info.hrm.leavesPending} onClick={() => setTab('hrm')} />
        </section>
      )}
      {tab === 'inventory' && <Inventory onChange={loadInfo} />}
      {tab === 'crm' && isProvider && <Crm onChange={loadInfo} />}
      {tab === 'hrm' && <Hrm onChange={loadInfo} />}
      {tab === 'notes' && <Notes />}
    </PageShell>
  );
}

// ───────── Inventory ─────────

const EMPTY_ITEM = { sku: '', name: '', category: '', unit: 'pcs', qty: '', reorderLevel: '', costRupees: '', priceRupees: '', location: '' };

function Inventory({ onChange }) {
  const toast = useToast();
  const [q, setQ] = useState('');
  const [items, setItems] = useState(null);
  const [moves, setMoves] = useState([]);
  const [form, setForm] = useState(null);
  const [move, setMove] = useState(null);
  const [lowOnly, setLowOnly] = useState(false);
  const load = useCallback(() => Promise.all([invList(q), invMoves()]).then(([i, m]) => { setItems(i); setMoves(m); }).catch((e) => toast(e.message, 'error')), [q, toast]);
  useEffect(() => { const t = setTimeout(load, 250); return () => clearTimeout(t); }, [load]);
  const shown = (items || []).filter((i) => !lowOnly || i.low);
  async function save(e) {
    e.preventDefault();
    try { await invSaveItem(form); toast('Saved.'); setForm(null); load(); onChange(); } catch (err) { toast(err.message, 'error'); }
  }
  async function doMove(e) {
    e.preventDefault();
    try { await invMove(move.item.id, move.kind, Number(move.qty), move.note); toast('Stock updated.'); setMove(null); load(); onChange(); } catch (err) { toast(err.message, 'error'); }
  }
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });
  return (
    <section className="jt-section-card flex flex-col gap-gutter-md">
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <div className="flex flex-wrap items-center gap-gutter-sm">
          <label htmlFor="inv-q" className="sr-only">Search items</label>
          <input id="inv-q" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search name, SKU or category" className="jt-input w-64" />
          <label className="inline-flex items-center gap-1 font-body text-body-sm"><input type="checkbox" checked={lowOnly} onChange={(e) => setLowOnly(e.target.checked)} />Low stock only</label>
        </div>
        <button type="button" onClick={() => setForm({ ...EMPTY_ITEM })} className="jt-btn-primary"><Icon name="add" />Add Item</button>
      </div>
      {items && shown.length === 0 && <Empty>No items here.</Empty>}
      <ShowMore items={shown} resetKey={`${q}${lowOnly}`} label="items">{(visible) => (
        <div className="overflow-x-auto">
          <table className="w-full text-left min-w-[760px]">
            <thead><tr className="border-b border-light-outline-variant font-label text-label-sm text-light-on-surface-variant">{['ITEM', 'SKU', 'IN STOCK', 'REORDER AT', 'COST', 'PRICE', 'WHERE', ''].map((h) => <th key={h} className="py-gutter-sm pr-gutter-md">{h}</th>)}</tr></thead>
            <tbody className="divide-y divide-light-outline-variant">
              {visible.map((i) => (
                <tr key={i.id}>
                  <td className="py-gutter-sm pr-gutter-md"><span className="font-label text-label-md">{i.name}</span><span className="block font-body text-body-sm text-light-on-surface-variant">{i.category}</span></td>
                  <td className="py-gutter-sm pr-gutter-md font-mono text-label-sm">{i.sku || '—'}</td>
                  <td className={`py-gutter-sm pr-gutter-md font-mono tabular-nums ${i.low ? 'text-warning font-semibold' : ''}`}>{Number(i.qty)} {i.unit}</td>
                  <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{Number(i.reorderLevel) || '—'}</td>
                  <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{i.costRupees != null ? rupees(i.costRupees) : '—'}</td>
                  <td className="py-gutter-sm pr-gutter-md font-mono tabular-nums">{i.priceRupees != null ? rupees(i.priceRupees) : '—'}</td>
                  <td className="py-gutter-sm pr-gutter-md font-body text-body-sm">{i.location}</td>
                  <td className="py-gutter-sm text-right whitespace-nowrap">
                    <button type="button" onClick={() => setMove({ item: i, kind: 'in', qty: '', note: '' })} className="jt-btn-soft">Stock</button>{' '}
                    <button type="button" onClick={() => setForm({ ...EMPTY_ITEM, ...i, qty: undefined })} className="jt-btn-soft">Edit</button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}</ShowMore>
      <details>
        <summary className="font-label text-label-md text-light-on-surface cursor-pointer">Recent stock movements</summary>
        <ShowMore items={moves} label="movements">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant pt-gutter-sm">
            {visible.map((m) => <li key={m.id} className="py-1.5 font-body text-body-sm flex flex-wrap justify-between gap-gutter-sm"><span><b className={m.kind === 'out' ? 'text-light-error' : 'text-success'}>{m.kind === 'out' ? '−' : m.kind === 'in' ? '+' : '±'}{Math.abs(Number(m.qty))}</b> {m.item}{m.note ? ` · ${m.note}` : ''}</span><span className="font-mono text-light-on-surface-variant">{Number(m.balanceAfter)} {m.unit} left · {formatDateTime(m.at)}</span></li>)}
          </ul>
        )}</ShowMore>
      </details>
      <Modal open={!!form} title={form?.id ? 'Edit item' : 'Add item'} onClose={() => setForm(null)}>
        {form && (
          <form onSubmit={save} className="grid grid-cols-2 gap-gutter-md">
            <div className="col-span-2"><Field label="Name" htmlFor="it-name"><input id="it-name" required maxLength={160} value={form.name} onChange={set('name')} className="jt-input" /></Field></div>
            <Field label="SKU" htmlFor="it-sku"><input id="it-sku" maxLength={60} value={form.sku} onChange={set('sku')} className="jt-input" /></Field>
            <Field label="Category" htmlFor="it-cat"><input id="it-cat" maxLength={80} value={form.category} onChange={set('category')} className="jt-input" /></Field>
            <Field label="Unit" htmlFor="it-unit"><input id="it-unit" maxLength={20} value={form.unit} onChange={set('unit')} className="jt-input" /></Field>
            {!form.id && <Field label="Opening stock" htmlFor="it-qty"><input id="it-qty" type="number" step="any" min="0" value={form.qty} onChange={set('qty')} className="jt-input" /></Field>}
            <Field label="Reorder at" htmlFor="it-re"><input id="it-re" type="number" step="any" min="0" value={form.reorderLevel} onChange={set('reorderLevel')} className="jt-input" /></Field>
            <Field label="Cost (₹)" htmlFor="it-cost"><input id="it-cost" type="number" step="any" min="0" value={form.costRupees ?? ''} onChange={set('costRupees')} className="jt-input" /></Field>
            <Field label="Selling price (₹)" htmlFor="it-price"><input id="it-price" type="number" step="any" min="0" value={form.priceRupees ?? ''} onChange={set('priceRupees')} className="jt-input" /></Field>
            <Field label="Where it's kept" htmlFor="it-loc"><input id="it-loc" maxLength={80} value={form.location} onChange={set('location')} className="jt-input" /></Field>
            <div className="col-span-2 flex justify-end gap-gutter-sm"><button type="button" onClick={() => setForm(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Save</button></div>
          </form>
        )}
      </Modal>
      <Modal open={!!move} title={move ? `Stock for ${move.item.name}` : ''} onClose={() => setMove(null)}>
        {move && (
          <form onSubmit={doMove} className="flex flex-col gap-gutter-md">
            <p className="font-body text-body-md">In stock now: <b className="font-mono">{Number(move.item.qty)} {move.item.unit}</b></p>
            <Segmented value={move.kind} onChange={(k) => setMove({ ...move, kind: k })} options={[['in', 'Received'], ['out', 'Used or sold'], ['adjust', 'Set count']]} />
            <Field label={move.kind === 'adjust' ? 'Counted quantity' : 'Quantity'} htmlFor="mv-q"><input id="mv-q" type="number" step="any" min="0" required value={move.qty} onChange={(e) => setMove({ ...move, qty: e.target.value })} className="jt-input" /></Field>
            <Field label="Note (optional)" htmlFor="mv-n"><input id="mv-n" maxLength={300} value={move.note} onChange={(e) => setMove({ ...move, note: e.target.value })} className="jt-input" placeholder="Bill or job number" /></Field>
            <div className="flex justify-end gap-gutter-sm"><button type="button" onClick={() => setMove(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Update Stock</button></div>
          </form>
        )}
      </Modal>
    </section>
  );
}

// ───────── CRM ─────────

const EMPTY_CONTACT = { name: '', company: '', email: '', phone: '', city: '', stage: 'lead', source: '', notes: '' };

function Crm({ onChange }) {
  const toast = useToast();
  const [q, setQ] = useState('');
  const [data, setData] = useState(null);
  const [view, setView] = useState('pipeline');
  const [form, setForm] = useState(null);
  const [deal, setDeal] = useState(null);
  const [open, setOpen] = useState(null);
  const [acts, setActs] = useState([]);
  const [note, setNote] = useState({ kind: 'note', body: '', dueOn: '' });
  const [resale, setResale] = useState([]);
  const load = useCallback(() => crmList(q).then(setData).catch((e) => toast(e.message, 'error')), [q, toast]);
  useEffect(() => { const t = setTimeout(load, 250); return () => clearTimeout(t); }, [load]);
  useEffect(() => { myResaleOrders().then(setResale).catch(() => {}); }, []);
  useEffect(() => { if (open) crmActivities(open.id).then(setActs).catch(() => {}); }, [open]);
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });
  const setD = (k) => (e) => setDeal({ ...deal, [k]: e.target.value });
  async function saveContact(e) { e.preventDefault(); try { await crmSaveContact(form); toast('Saved.'); setForm(null); load(); onChange(); } catch (err) { toast(err.message, 'error'); } }
  async function saveDeal(e) { e.preventDefault(); try { await crmSaveDeal(deal); toast('Saved.'); setDeal(null); load(); onChange(); } catch (err) { toast(err.message, 'error'); } }
  async function addNote(e) {
    e.preventDefault();
    try { await crmAddActivity({ contactId: open.id, ...note }); setNote({ kind: 'note', body: '', dueOn: '' }); setActs(await crmActivities(open.id)); load(); onChange(); } catch (err) { toast(err.message, 'error'); }
  }
  const stages = ['new', 'proposal', 'negotiation', 'won', 'lost'];
  const byStage = useMemo(() => Object.fromEntries(stages.map((s) => [s, (data?.deals || []).filter((d) => d.stage === s)])), [data]); // eslint-disable-line react-hooks/exhaustive-deps
  return (
    <section className="jt-section-card flex flex-col gap-gutter-md">
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <div className="flex flex-wrap items-center gap-gutter-sm">
          <Segmented value={view} onChange={setView} options={[['pipeline', 'Deals'], ['contacts', 'Contacts'], ['tasks', `Tasks${data?.tasks?.length ? ` (${data.tasks.length})` : ''}`]]} />
          <label htmlFor="crm-q" className="sr-only">Search contacts</label>
          <input id="crm-q" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search contacts" className="jt-input w-56" />
        </div>
        <div className="flex gap-gutter-sm">
          <button type="button" onClick={() => setForm({ ...EMPTY_CONTACT })} className="jt-btn-secondary"><Icon name="person_add" />Contact</button>
          <button type="button" disabled={!data?.contacts?.length} onClick={() => setDeal({ contactId: data.contacts[0].id, title: '', valueText: '', stage: 'new', expectedClose: '', resaleOrderId: '', notes: '' })} className="jt-btn-primary"><Icon name="add" />Deal</button>
        </div>
      </div>
      {data && view === 'pipeline' && (
        <div className="grid grid-cols-1 md:grid-cols-5 gap-gutter-sm">
          {stages.map((s) => (
            <div key={s} className="rounded-lg bg-light-surface-container-low p-gutter-sm flex flex-col gap-gutter-xs min-h-[120px]">
              <span className="flex items-center justify-between"><StatusBadge status={s} /><span className="font-mono text-label-sm text-light-on-surface-variant">{rupees(byStage[s].reduce((a, d) => a + Number(d.valueRupees || 0), 0))}</span></span>
              <ShowMore items={byStage[s]} label="deals">{(visible) => visible.map((d) => (
                <button key={d.id} type="button" onClick={() => setDeal({ ...d, valueText: d.valueRupees ?? '', resaleOrderId: d.resaleOrderId || '', expectedClose: d.expectedClose || '' })}
                  className="text-left rounded-md bg-light-surface-container-lowest p-gutter-sm border border-light-outline-variant hover:border-light-primary">
                  <span className="block font-label text-label-md text-light-on-surface">{d.title}</span>
                  <span className="block font-body text-body-sm text-light-on-surface-variant">{d.company || d.contact}{d.valueRupees ? ` · ${rupees(d.valueRupees)}` : ''}</span>
                  {d.resaleRef && <span className="block font-mono text-label-sm text-light-secondary">via {d.resaleRef}</span>}
                </button>
              ))}</ShowMore>
            </div>
          ))}
        </div>
      )}
      {data && view === 'contacts' && (data.contacts.length === 0 ? <Empty>No contacts yet.</Empty> : (
        <ShowMore items={data.contacts} resetKey={q} label="contacts">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {visible.map((c) => (
              <li key={c.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                <button type="button" onClick={() => setOpen(c)} className="text-left min-w-0">
                  <span className="block font-label text-label-md text-light-on-surface">{c.name}{c.company ? ` · ${c.company}` : ''}</span>
                  <span className="block font-body text-body-sm text-light-on-surface-variant">{[c.city, c.phone, c.email].filter(Boolean).join(' · ')}{c.openTasks ? ` · ${c.openTasks} open task${c.openTasks > 1 ? 's' : ''}` : ''}</span>
                </button>
                <span className="flex items-center gap-gutter-xs"><StatusBadge status={c.stage} /><button type="button" onClick={() => setForm({ ...c })} className="jt-btn-soft">Edit</button></span>
              </li>
            ))}
          </ul>
        )}</ShowMore>
      ))}
      {data && view === 'tasks' && (data.tasks.length === 0 ? <Empty>No open tasks.</Empty> : (
        <ShowMore items={data.tasks} label="tasks">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {visible.map((t) => (
              <li key={t.id} className="py-gutter-sm flex items-center justify-between gap-gutter-sm">
                <label className="inline-flex items-center gap-gutter-sm font-body text-body-md"><input type="checkbox" onChange={async () => { await crmTaskDone(t.id, true); load(); onChange(); }} />{t.body} <span className="text-light-on-surface-variant">· {t.contact}</span></label>
                <span className={`font-mono text-label-sm ${t.dueOn && t.dueOn <= today() ? 'text-warning' : 'text-light-on-surface-variant'}`}>{t.dueOn ? formatDate(t.dueOn) : ''}</span>
              </li>
            ))}
          </ul>
        )}</ShowMore>
      ))}
      <Modal open={!!form} title={form?.id ? 'Edit contact' : 'New contact'} onClose={() => setForm(null)}>
        {form && (
          <form onSubmit={saveContact} className="grid grid-cols-2 gap-gutter-md">
            <Field label="Name" htmlFor="ct-name"><input id="ct-name" required maxLength={120} value={form.name} onChange={set('name')} className="jt-input" /></Field>
            <Field label="Company" htmlFor="ct-co"><input id="ct-co" maxLength={160} value={form.company} onChange={set('company')} className="jt-input" /></Field>
            <Field label="Email" htmlFor="ct-email"><input id="ct-email" maxLength={200} value={form.email} onChange={set('email')} className="jt-input" /></Field>
            <Field label="Phone" htmlFor="ct-ph"><input id="ct-ph" maxLength={40} value={form.phone} onChange={set('phone')} className="jt-input" /></Field>
            <Field label="City" htmlFor="ct-city"><input id="ct-city" maxLength={80} value={form.city} onChange={set('city')} className="jt-input" /></Field>
            <Field label="Stage" htmlFor="ct-st"><select id="ct-st" value={form.stage} onChange={set('stage')} className="jt-input"><option value="lead">Lead</option><option value="prospect">Prospect</option><option value="client">Client</option><option value="inactive">Inactive</option></select></Field>
            <div className="col-span-2"><Field label="Notes" htmlFor="ct-n"><textarea id="ct-n" rows={2} maxLength={2000} value={form.notes} onChange={set('notes')} className="jt-input" /></Field></div>
            <div className="col-span-2 flex justify-between gap-gutter-sm">
              {form.id ? <button type="button" onClick={async () => { if (window.confirm(`Delete ${form.name} and their deals and notes?`)) { await crmDeleteContact(form.id); setForm(null); load(); onChange(); } }} className="font-label text-label-sm text-light-error hover:underline">Delete</button> : <span />}
              <span className="flex gap-gutter-sm"><button type="button" onClick={() => setForm(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Save</button></span>
            </div>
          </form>
        )}
      </Modal>
      <Modal open={!!deal} title={deal?.id ? 'Edit deal' : 'New deal'} onClose={() => setDeal(null)}>
        {deal && data && (
          <form onSubmit={saveDeal} className="grid grid-cols-2 gap-gutter-md">
            <div className="col-span-2"><Field label="Title" htmlFor="dl-t"><input id="dl-t" required maxLength={160} value={deal.title} onChange={setD('title')} className="jt-input" /></Field></div>
            <Field label="Contact" htmlFor="dl-c"><select id="dl-c" value={deal.contactId} onChange={setD('contactId')} className="jt-input">{data.contacts.map((c) => <option key={c.id} value={c.id}>{c.name}{c.company ? ` · ${c.company}` : ''}</option>)}</select></Field>
            <Field label="Value (₹)" htmlFor="dl-v"><input id="dl-v" value={deal.valueText} onChange={setD('valueText')} className="jt-input" placeholder="1.2 Lakh" /></Field>
            <Field label="Stage" htmlFor="dl-s"><select id="dl-s" value={deal.stage} onChange={setD('stage')} className="jt-input">{stages.map((s) => <option key={s} value={s}>{s[0].toUpperCase() + s.slice(1)}</option>)}</select></Field>
            <Field label="Expected close" htmlFor="dl-e"><input id="dl-e" type="date" value={deal.expectedClose} onChange={setD('expectedClose')} className="jt-input" /></Field>
            <div className="col-span-2"><Field label="Linked Jaipur Technology order (optional)" htmlFor="dl-r" hint="Link a product you bought from Jaipur Technology to resell. Jaipur Technology does not see this link.">
              <select id="dl-r" value={deal.resaleOrderId} onChange={setD('resaleOrderId')} className="jt-input"><option value="">None</option>{resale.map((o) => <option key={o.id} value={o.id}>{o.ref} · {o.quantity} × {o.itemTitle}</option>)}</select>
            </Field></div>
            <div className="col-span-2 flex justify-end gap-gutter-sm"><button type="button" onClick={() => setDeal(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Save</button></div>
          </form>
        )}
      </Modal>
      <Modal open={!!open} title={open ? `${open.name}${open.company ? ` · ${open.company}` : ''}` : ''} onClose={() => setOpen(null)}>
        {open && (
          <div className="flex flex-col gap-gutter-md">
            <form onSubmit={addNote} className="flex flex-col gap-gutter-sm">
              <Segmented value={note.kind} onChange={(k) => setNote({ ...note, kind: k })} options={[['note', 'Note'], ['call', 'Call'], ['meeting', 'Meeting'], ['email', 'Email'], ['task', 'Task']]} />
              <textarea aria-label="What happened" required maxLength={1000} rows={2} value={note.body} onChange={(e) => setNote({ ...note, body: e.target.value })} className="jt-input" />
              {note.kind === 'task' && <input aria-label="Due on" type="date" value={note.dueOn} onChange={(e) => setNote({ ...note, dueOn: e.target.value })} className="jt-input" />}
              <button type="submit" className="jt-btn-primary self-start">Add</button>
            </form>
            <ShowMore items={acts} label="notes">{(visible) => (
              <ul className="flex flex-col gap-gutter-xs">{visible.map((a) => <li key={a.id} className="font-body text-body-sm"><span className="font-label text-label-sm text-light-tertiary">{a.kind}</span> {a.body} <span className="text-light-on-surface-variant">· {formatDateTime(a.at)}{a.kind === 'task' ? (a.done ? ' · done' : ` · due ${a.dueOn ? formatDate(a.dueOn) : 'any time'}`) : ''}</span></li>)}</ul>
            )}</ShowMore>
          </div>
        )}
      </Modal>
    </section>
  );
}

// ───────── HRM ─────────

const EMPTY_EMP = { name: '', email: '', phone: '', designation: '', department: '', joinedOn: '', monthlySalaryRupees: '', leaveQuota: 18, status: 'active' };
const MARKS = [['present', 'P'], ['absent', 'A'], ['half_day', '½'], ['wfh', 'WFH'], ['leave', 'L'], ['holiday', 'H']];

function Hrm({ onChange }) {
  const toast = useToast();
  const [data, setData] = useState(null);
  const [day, setDay] = useState(today());
  const [att, setAtt] = useState({});
  const [form, setForm] = useState(null);
  const [leave, setLeave] = useState(null);
  const [view, setView] = useState('attendance');
  const load = useCallback(() => Promise.all([hrList(), hrAttendanceMonth(day.slice(0, 7))]).then(([d, a]) => { setData(d); setAtt(a); }).catch((e) => toast(e.message, 'error')), [day, toast]);
  useEffect(() => { load(); }, [load]);
  const active = (data?.employees || []).filter((e) => e.status === 'active');
  async function mark(empId, status) {
    try { await hrMarkAttendance(day, { [empId]: status }); setAtt((a) => ({ ...a, [empId]: { ...(a[empId] || {}), [day]: status } })); onChange(); } catch (e) { toast(e.message, 'error'); }
  }
  async function markAll() {
    try { await hrMarkAttendance(day, Object.fromEntries(active.filter((e) => !att[e.id]?.[day]).map((e) => [e.id, 'present']))); load(); onChange(); } catch (e) { toast(e.message, 'error'); }
  }
  async function save(e) { e.preventDefault(); try { await hrSaveEmployee(form); toast('Saved.'); setForm(null); load(); onChange(); } catch (err) { toast(err.message, 'error'); } }
  async function saveLeave(e) { e.preventDefault(); try { await hrSaveLeave(leave); toast('Leave added.'); setLeave(null); load(); onChange(); } catch (err) { toast(err.message, 'error'); } }
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value });
  return (
    <section className="jt-section-card flex flex-col gap-gutter-md">
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <Segmented value={view} onChange={setView} options={[['attendance', 'Attendance'], ['people', 'People'], ['leave', `Leave${data?.leaves?.filter((l) => l.status === 'pending').length ? ` (${data.leaves.filter((l) => l.status === 'pending').length})` : ''}`]]} />
        <div className="flex gap-gutter-sm">
          <button type="button" disabled={!active.length} onClick={() => setLeave({ employeeId: active[0].id, fromOn: today(), toOn: today(), kind: 'casual', reason: '', status: 'approved' })} className="jt-btn-secondary"><Icon name="beach_access" />Leave</button>
          <button type="button" onClick={() => setForm({ ...EMPTY_EMP })} className="jt-btn-primary"><Icon name="person_add" />Person</button>
        </div>
      </div>
      {data && <p className="font-body text-body-sm text-light-on-surface-variant">{data.payroll.people} people · monthly salaries {rupees(data.payroll.monthlyRupees)}</p>}
      {data && view === 'attendance' && (
        <>
          <div className="flex flex-wrap items-center gap-gutter-sm">
            <label htmlFor="hr-day" className="font-label text-label-md">Day</label>
            <input id="hr-day" type="date" value={day} onChange={(e) => setDay(e.target.value)} className="jt-input w-44" />
            <button type="button" onClick={markAll} className="jt-btn-soft">Mark the rest present</button>
          </div>
          {active.length === 0 ? <Empty>Add your team first.</Empty> : (
            <ShowMore items={active} resetKey={day} label="people">{(visible) => (
              <ul className="flex flex-col divide-y divide-light-outline-variant">
                {visible.map((e) => (
                  <li key={e.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                    <span className="font-body text-body-md">{e.name} <span className="text-light-on-surface-variant">· {e.designation}</span></span>
                    <span className="flex flex-wrap gap-1" role="group" aria-label={`Attendance for ${e.name}`}>
                      {MARKS.map(([v, l]) => (
                        <button key={v} type="button" aria-pressed={att[e.id]?.[day] === v} onClick={() => mark(e.id, v)}
                          className={`min-w-[40px] px-2 py-1 rounded-sm font-label text-label-sm border ${att[e.id]?.[day] === v ? 'bg-light-primary text-light-on-primary border-light-primary' : 'border-light-outline-variant hover:bg-light-surface-container-low'}`}>{l}</button>
                      ))}
                    </span>
                  </li>
                ))}
              </ul>
            )}</ShowMore>
          )}
        </>
      )}
      {data && view === 'people' && (data.employees.length === 0 ? <Empty>No one added yet.</Empty> : (
        <ShowMore items={data.employees} label="people">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {visible.map((e) => (
              <li key={e.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                <span className="min-w-0"><span className="block font-label text-label-md">{e.name}</span><span className="block font-body text-body-sm text-light-on-surface-variant">{[e.designation, e.department, e.joinedOn && `joined ${formatDate(e.joinedOn)}`].filter(Boolean).join(' · ')} · leave {e.leaveTaken} of {e.leaveQuota} days</span></span>
                <span className="flex items-center gap-gutter-xs">{e.status === 'left' && <StatusBadge status="left" />}<span className="font-mono text-label-sm">{e.monthlySalaryRupees ? rupees(e.monthlySalaryRupees) : ''}</span><button type="button" onClick={() => setForm({ ...EMPTY_EMP, ...e, joinedOn: e.joinedOn || '', monthlySalaryRupees: e.monthlySalaryRupees ?? '' })} className="jt-btn-soft">Edit</button></span>
              </li>
            ))}
          </ul>
        )}</ShowMore>
      ))}
      {data && view === 'leave' && (data.leaves.length === 0 ? <Empty>No leave yet.</Empty> : (
        <ShowMore items={data.leaves} label="leaves">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {visible.map((l) => (
              <li key={l.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                <span className="font-body text-body-md">{l.employee} · {l.kind} · {formatDate(l.fromOn)}{l.days > 1 ? ` to ${formatDate(l.toOn)}` : ''} ({l.days} day{l.days > 1 ? 's' : ''}){l.reason ? <span className="text-light-on-surface-variant"> · {l.reason}</span> : null}</span>
                <span className="flex items-center gap-gutter-xs"><StatusBadge status={l.status} />
                  {l.status === 'pending' && <><button type="button" onClick={async () => { await hrDecideLeave(l.id, 'approved'); load(); onChange(); }} className="jt-btn-soft">Approve</button><button type="button" onClick={async () => { await hrDecideLeave(l.id, 'rejected'); load(); onChange(); }} className="jt-btn-soft">Reject</button></>}
                </span>
              </li>
            ))}
          </ul>
        )}</ShowMore>
      ))}
      <Modal open={!!form} title={form?.id ? 'Edit person' : 'Add person'} onClose={() => setForm(null)}>
        {form && (
          <form onSubmit={save} className="grid grid-cols-2 gap-gutter-md">
            <Field label="Name" htmlFor="em-n"><input id="em-n" required maxLength={120} value={form.name} onChange={set('name')} className="jt-input" /></Field>
            <Field label="Designation" htmlFor="em-d"><input id="em-d" maxLength={80} value={form.designation} onChange={set('designation')} className="jt-input" /></Field>
            <Field label="Department" htmlFor="em-dep"><input id="em-dep" maxLength={80} value={form.department} onChange={set('department')} className="jt-input" /></Field>
            <Field label="Joined on" htmlFor="em-j"><input id="em-j" type="date" value={form.joinedOn} onChange={set('joinedOn')} className="jt-input" /></Field>
            <Field label="Phone" htmlFor="em-p"><input id="em-p" maxLength={40} value={form.phone} onChange={set('phone')} className="jt-input" /></Field>
            <Field label="Email" htmlFor="em-e"><input id="em-e" maxLength={200} value={form.email} onChange={set('email')} className="jt-input" /></Field>
            <Field label="Monthly salary (₹)" htmlFor="em-s"><input id="em-s" type="number" min="0" value={form.monthlySalaryRupees} onChange={set('monthlySalaryRupees')} className="jt-input" /></Field>
            <Field label="Paid leave a year" htmlFor="em-l"><input id="em-l" type="number" min="0" max="365" value={form.leaveQuota} onChange={set('leaveQuota')} className="jt-input" /></Field>
            <Field label="Status" htmlFor="em-st"><select id="em-st" value={form.status} onChange={set('status')} className="jt-input"><option value="active">Working</option><option value="left">Left</option></select></Field>
            <div className="col-span-2 flex justify-end gap-gutter-sm"><button type="button" onClick={() => setForm(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Save</button></div>
          </form>
        )}
      </Modal>
      <Modal open={!!leave} title="Add leave" onClose={() => setLeave(null)}>
        {leave && (
          <form onSubmit={saveLeave} className="grid grid-cols-2 gap-gutter-md">
            <div className="col-span-2"><Field label="Person" htmlFor="lv-e"><select id="lv-e" value={leave.employeeId} onChange={(e) => setLeave({ ...leave, employeeId: e.target.value })} className="jt-input">{active.map((e) => <option key={e.id} value={e.id}>{e.name}</option>)}</select></Field></div>
            <Field label="From" htmlFor="lv-f"><input id="lv-f" type="date" required value={leave.fromOn} onChange={(e) => setLeave({ ...leave, fromOn: e.target.value })} className="jt-input" /></Field>
            <Field label="To" htmlFor="lv-t"><input id="lv-t" type="date" required value={leave.toOn} onChange={(e) => setLeave({ ...leave, toOn: e.target.value })} className="jt-input" /></Field>
            <Field label="Kind" htmlFor="lv-k"><select id="lv-k" value={leave.kind} onChange={(e) => setLeave({ ...leave, kind: e.target.value })} className="jt-input"><option value="casual">Casual</option><option value="sick">Sick</option><option value="earned">Earned</option><option value="unpaid">Unpaid</option></select></Field>
            <Field label="Status" htmlFor="lv-s"><select id="lv-s" value={leave.status} onChange={(e) => setLeave({ ...leave, status: e.target.value })} className="jt-input"><option value="approved">Approved</option><option value="pending">To decide</option></select></Field>
            <div className="col-span-2"><Field label="Reason (optional)" htmlFor="lv-r"><input id="lv-r" maxLength={500} value={leave.reason} onChange={(e) => setLeave({ ...leave, reason: e.target.value })} className="jt-input" /></Field></div>
            <div className="col-span-2 flex justify-end gap-gutter-sm"><button type="button" onClick={() => setLeave(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Save</button></div>
          </form>
        )}
      </Modal>
    </section>
  );
}

// ───────── To-do and sticky notes ─────────

const NOTE_COLORS = { yellow: 'bg-[#FFF5C2]', green: 'bg-[#DFF3E4]', blue: 'bg-[#DDEBFA]', pink: 'bg-[#FCE1EA]', gray: 'bg-[#EFEAE9]' };

function Notes() {
  const toast = useToast();
  const [list, setList] = useState(null);
  const [f, setF] = useState({ body: '', kind: 'todo', color: 'yellow', dueOn: '' });
  const [show, setShow] = useState('open');
  const load = useCallback(() => todoList().then(setList).catch((e) => toast(e.message, 'error')), [toast]);
  useEffect(() => { load(); }, [load]);
  const shown = (list || []).filter((n) => show === 'all' || (show === 'open' ? !n.done : n.done));
  async function add(e) {
    e.preventDefault();
    try { await todoSave(f); setF({ ...f, body: '', dueOn: '' }); load(); } catch (err) { toast(err.message, 'error'); }
  }
  async function change(n, body) { try { await todoSave({ id: n.id, ...body }); load(); } catch (err) { toast(err.message, 'error'); } }
  async function remove(n) { try { await todoDelete(n.id); toast('Deleted.'); load(); } catch (err) { toast(err.message, 'error'); } }
  return (
    <section className="jt-section-card">
      <form onSubmit={add} className="flex flex-col gap-gutter-sm">
        <label htmlFor="note-body" className="font-title text-title-md text-light-on-surface">Add a to-do or a note</label>
        <textarea id="note-body" rows={2} maxLength={1000} required value={f.body} onChange={(e) => setF({ ...f, body: e.target.value })} className="jt-input" placeholder="Call the transporter about Friday's pickup" />
        <div className="flex flex-wrap items-center gap-gutter-sm">
          <Segmented value={f.kind} onChange={(kind) => setF({ ...f, kind })} options={[['todo', 'To-do'], ['note', 'Note']]} />
          {f.kind === 'todo' && <label className="inline-flex items-center gap-gutter-xs font-body text-body-sm">Due<input type="date" aria-label="Due on" value={f.dueOn} onChange={(e) => setF({ ...f, dueOn: e.target.value })} className="jt-input w-auto py-1" /></label>}
          <span className="inline-flex items-center gap-1" role="group" aria-label="Colour">
            {Object.keys(NOTE_COLORS).map((c) => (
              <button key={c} type="button" aria-label={c} aria-pressed={f.color === c} onClick={() => setF({ ...f, color: c })}
                className={`w-7 h-7 rounded-full border-2 ${NOTE_COLORS[c]} ${f.color === c ? 'border-light-primary' : 'border-transparent'}`} />
            ))}
          </span>
          <button type="submit" className="jt-btn-primary ml-auto"><Icon name="add" />Add</button>
        </div>
      </form>
      <div className="flex items-center justify-between gap-gutter-sm border-t border-light-outline-variant pt-gutter-md">
        <Segmented value={show} onChange={setShow} options={[['open', 'Open'], ['done', 'Done'], ['all', 'All']]} />
        <span className="font-body text-body-sm text-light-on-surface-variant">Only you can see these.</span>
      </div>
      {list && shown.length === 0 && <Empty>{show === 'done' ? 'Nothing done yet.' : 'Nothing here. Add your first to-do above.'}</Empty>}
      <ShowMore items={shown} step={24} resetKey={show} label="notes">{(visible) => (
        <ul className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-gutter-md">
          {visible.map((n) => (
            <li key={n.id} className={`${NOTE_COLORS[n.color]} rounded-lg p-gutter-md flex flex-col gap-gutter-sm shadow-sm ${n.done ? 'opacity-60' : ''}`}>
              <div className="flex items-start gap-gutter-sm">
                {n.kind === 'todo' && <input type="checkbox" aria-label="Done" checked={n.done} onChange={() => change(n, { done: !n.done })} className="mt-1 rounded" />}
                <p className={`flex-1 font-body text-body-md text-light-on-surface whitespace-pre-line break-words ${n.done ? 'line-through' : ''}`}>{n.body}</p>
              </div>
              <div className="flex items-center justify-between gap-gutter-xs">
                <span className={`font-label text-label-sm ${n.dueOn && !n.done && n.dueOn < today() ? 'text-light-error' : 'text-light-on-surface-variant'}`}>{n.dueOn ? `Due ${formatDate(n.dueOn)}` : n.kind === 'note' ? 'Note' : ''}</span>
                <span className="flex items-center gap-1">
                  <button type="button" aria-label={n.pinned ? 'Unpin' : 'Pin'} onClick={() => change(n, { pinned: !n.pinned })} className="p-1 rounded hover:bg-white/60"><Icon name="push_pin" fill={n.pinned} className="text-[18px]" /></button>
                  <button type="button" aria-label="Delete" onClick={() => remove(n)} className="p-1 rounded hover:bg-white/60"><Icon name="delete" className="text-[18px]" /></button>
                </span>
              </div>
            </li>
          ))}
        </ul>
      )}</ShowMore>
    </section>
  );
}
