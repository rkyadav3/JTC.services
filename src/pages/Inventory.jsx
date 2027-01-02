// /inventory — the member's own stock, bills, purchases, customers and suppliers (v0.18, Rules R34).
// Opens from Inventory or Billing under "What you have". Only the member's login can see it; the team cannot.
import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { useToast } from '../components/Toast.jsx';
import { ShowMore } from '../components/ShowMore.jsx';
import Segmented from '../components/Segmented.jsx';
import { Empty, StatTile } from '../components/Work.jsx';
import { useTabParam } from '../components/Ops.jsx';
import InventoryConnect from '../components/InventoryConnect.jsx';
import { DocForm, ImportItems, ItemForm, PartyForm, StateSelect, StockForm } from '../components/InventoryForms.jsx';
import { formatDate } from '../lib/format.js';
import {
  SHEET_HEAD, invArchiveItem, invDocs, invList, invOverview, invParties, invReport, invSaveParty, invSaveSettings, invSettings, money, num, saveSheet, stateName, today,
} from '../lib/inventory.js';

// A large figure, a little smaller on a phone so lakhs and crores fit their tile
const big = (v) => <span className="text-[20px] sm:text-[24px]">{money(Math.round(v))}</span>;
const TABS = [['home', 'Home'], ['items', 'Items'], ['bills', 'Bills'], ['purchases', 'Purchases'], ['people', 'People'], ['reports', 'Reports'], ['details', 'Bill details'], ['connect', 'Connect']];

export default function Inventory() {
  const toast = useToast(); const navigate = useNavigate();
  const [tab, setTab] = useTabParam('home');
  const [core, setCore] = useState(null); const [error, setError] = useState(''); const [tick, setTick] = useState(0); const [open, setOpen] = useState(null);
  const load = useCallback(() => Promise.all([invList(), invParties(), invSettings(), invOverview()])
    .then(([items, parties, settings, over]) => { setCore({ items, parties, settings, over }); setError(''); }).catch((e) => setError(e.message)), []);
  useEffect(() => { load(); }, [load, tick]);
  const refresh = () => setTick((t) => t + 1);
  const done = (text) => () => { setOpen(null); toast(text); refresh(); };
  const openDoc = (id) => navigate(`/inventory/doc/${id}`);
  const at = TABS.some(([k]) => k === tab) ? tab : 'home';
  const categories = useMemo(() => [...new Set((core?.items || []).map((i) => i.category).filter(Boolean))].sort(), [core]);
  const go = { bill: () => setOpen({ what: 'sale' }), purchase: (lines) => setOpen({ what: 'purchase', start: lines ? { lines, status: 'ordered' } : {} }), item: (item) => setOpen({ what: 'item', item }), stock: (item) => setOpen({ what: 'stock', item }),
    sheet: () => setOpen({ what: 'sheet' }), party: (party) => setOpen({ what: 'party', party }), doc: openDoc, tab: setTab };
  return (
    <PageShell section="Inventory">
      <section className="flex flex-col gap-gutter-md">
        <div className="flex flex-wrap items-center justify-between gap-gutter-md">
          <h1 className="font-headline text-headline-lg text-light-on-surface">Inventory</h1>
          <div className="flex gap-gutter-sm w-full sm:w-auto">
            <button type="button" disabled={!core} onClick={() => go.purchase()} className="jt-btn-secondary flex-1 sm:flex-none"><Icon name="local_shipping" />New Purchase</button>
            <button type="button" disabled={!core} onClick={go.bill} className="jt-btn-primary flex-1 sm:flex-none"><Icon name="receipt_long" />New Bill</button>
          </div>
        </div>
        <nav aria-label="Inventory sections" className="sm:self-start"><Segmented value={at} onChange={setTab} options={TABS} /></nav>
      </section>
      <FormError error={error} />
      {!core && !error && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
      {core && at === 'home' && <Home core={core} go={go} />}
      {core && at === 'items' && <Items core={core} go={go} refresh={refresh} />}
      {core && at === 'bills' && <Docs key="sale" kind="sale" go={go} tick={tick} />}
      {core && at === 'purchases' && <Docs key="purchase" kind="purchase" go={go} tick={tick} />}
      {core && at === 'people' && <People core={core} go={go} refresh={refresh} />}
      {core && at === 'reports' && <Reports />}
      {core && at === 'details' && <Details key={String(core.settings.saved)} settings={core.settings} onSaved={refresh} />}
      {core && at === 'connect' && <InventoryConnect onOpenDoc={openDoc} />}
      {open?.what === 'item' && <ItemForm item={open.item} categories={categories} onClose={() => setOpen(null)} onSaved={done('Item saved.')} />}
      {open?.what === 'stock' && <StockForm item={open.item} onClose={() => setOpen(null)} onSaved={done('Stock updated.')} onOpenDoc={openDoc} />}
      {open?.what === 'party' && <PartyForm party={open.party} onClose={() => setOpen(null)} onSaved={done('Saved.')} />}
      {open?.what === 'sheet' && <ImportItems onClose={() => setOpen(null)} onSaved={refresh} />}
      {['sale', 'purchase'].includes(open?.what) && (
        <DocForm kind={open.what} items={core.items} parties={core.parties.filter((p) => p.kind === (open.what === 'sale' ? 'customer' : 'supplier'))} settings={core.settings} start={open.start} onClose={() => setOpen(null)}
          onPartyAdded={(p) => setCore((c) => ({ ...c, parties: [...c.parties, p] }))} onNeedDetails={() => { setOpen(null); setTab('details'); }} onSaved={(d) => { setOpen(null); toast(`${d.ref} saved.`); openDoc(d.id); }} />)}
    </PageShell>
  );
}

// ───────── Home ─────────
function Home({ core, go }) {
  const o = core.over;
  if (!core.items.length) {
    return (
      <section className="jt-section-card items-start">
        <h2 className="font-title text-title-lg">Start with your items</h2>
        <p className="font-body text-body-md text-light-on-surface-variant max-w-xl">Add what you keep in stock. After that, a purchase adds to the count and a bill takes away from it.</p>
        <div className="flex flex-wrap gap-gutter-sm"><button type="button" onClick={() => go.item()} className="jt-btn-primary"><Icon name="add" />Add an Item</button><button type="button" onClick={go.sheet} className="jt-btn-secondary"><Icon name="upload_file" />Add From a Sheet</button></div>
      </section>);
  }
  const order = (list) => go.purchase(list.filter((i) => Number(i.suggest) > 0).map((i) => { const it = core.items.find((x) => x.id === i.id); return { itemId: i.id, qty: i.suggest, rate: it?.costRupees ?? '', gstPct: it?.gstPct ?? 0 }; }));
  const toOrder = o.lowItems.filter((i) => Number(i.suggest) > 0);
  return (
    <>
      <section aria-label="Summary" className="grid grid-cols-2 lg:grid-cols-4 gap-gutter-md">
        <StatTile icon="point_of_sale" label="Sold this month" value={big(o.salesMonth)} note={`${o.billsMonth} bill${o.billsMonth === 1 ? '' : 's'}`} onClick={() => go.tab('bills')} />
        <StatTile icon="call_received" label="Customers owe you" value={big(o.receivable)} tone="text-success" onClick={() => go.tab('bills')} />
        <StatTile icon="call_made" label="You owe suppliers" value={big(o.payable)} tone="text-light-tertiary" onClick={() => go.tab('purchases')} />
        <StatTile icon="inventory_2" label="Stock at cost" value={big(o.stockValue)} note={o.noCost ? `${o.noCost} item${o.noCost === 1 ? ' has' : 's have'} no cost` : `${o.items} item${o.items === 1 ? '' : 's'}`} tone="text-light-secondary" onClick={() => go.tab('items')} />
      </section>
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-gutter-lg items-start">
        <section className="jt-section-card !gap-gutter-md">
          <div className="flex flex-wrap items-center justify-between gap-gutter-sm"><h2 className="font-title text-title-lg">Running low{o.low ? ` (${o.low})` : ''}</h2>{toOrder.length > 1 && <button type="button" onClick={() => order(o.lowItems)} className="jt-btn-soft"><Icon name="shopping_cart" />Order All</button>}</div>
          {!o.lowItems.length && <p className="font-body text-body-md text-light-on-surface-variant">Nothing is low. Set "Warn me at" on an item to see it here in time.</p>}
          <ShowMore items={o.lowItems} label="items" step={6}>{(rows) => (
            <ul className="flex flex-col divide-y divide-light-outline-variant">{rows.map((i) => (
              <li key={i.id} className="py-gutter-sm flex items-center justify-between gap-gutter-sm">
                <span className="min-w-0"><span className="font-label text-label-lg break-words">{i.name}</span><span className="block font-body text-body-sm text-light-on-surface-variant"><b className={Number(i.qty) <= 0 ? 'text-light-error' : 'text-warning'}>{num(i.qty)} {i.unit} left</b>, warn at {num(i.reorderLevel)}{Number(i.onOrder) ? `, ${num(i.onOrder)} on the way` : ''}</span></span>
                {Number(i.suggest) > 0 && <button type="button" aria-label={`Order ${i.name}`} onClick={() => order([i])} className="jt-btn-soft shrink-0">Order {num(i.suggest)}</button>}
              </li>))}</ul>)}</ShowMore>
        </section>
        <section className="jt-section-card !gap-gutter-md">
          <h2 className="font-title text-title-lg">Latest bills and purchases</h2>
          {!o.recent.length ? <p className="font-body text-body-md text-light-on-surface-variant">None yet.</p> : <ul className="flex flex-col divide-y divide-light-outline-variant">{o.recent.map((d) => <DocRow key={d.id} d={d} go={go} showKind />)}</ul>}
        </section>
      </div>
    </>
  );
}

// ───────── Items ─────────
function Items({ core, go, refresh }) {
  const toast = useToast(); const [q, setQ] = useState(''); const [show, setShow] = useState('all'); const [hidden, setHidden] = useState(null);
  useEffect(() => { if (show === 'hidden') { setHidden(null); invList(true).then(setHidden).catch((e) => { setHidden([]); toast(e.message, 'error'); }); } }, [show, core, toast]);
  const k = q.trim().toLowerCase();
  const rows = (show === 'hidden' ? hidden || [] : core.items).filter((i) => (!k || `${i.name} ${i.sku} ${i.category} ${i.location}`.toLowerCase().includes(k)) && (show !== 'low' || i.low || Number(i.qty) <= 0));
  const setArchived = async (i, on) => { if (on && !window.confirm(`Hide ${i.name}? Its history stays, and you can bring it back from Hidden.`)) return; try { await invArchiveItem(i.id, on); toast(on ? `${i.name} is hidden.` : `${i.name} is back.`); refresh(); } catch (e) { toast(e.message, 'error'); } };
  const save = () => saveSheet(`stock-${today()}.csv`, [SHEET_HEAD.map((h) => (h === 'Opening stock' ? 'In stock' : h)), ...core.items.map((i) => [i.name, i.sku, i.category, i.unit, i.qty, i.reorderLevel, i.costRupees, i.priceRupees, i.gstPct, i.hsn, i.location])]);
  return (
    <section className="jt-section-card !gap-gutter-md">
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <div className="flex flex-wrap items-center gap-gutter-sm flex-1 min-w-[240px]">
          <input aria-label="Search items" type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search name, code or place" className="jt-input sm:!w-64" />
          <Segmented value={show} onChange={setShow} options={[['all', 'All'], ['low', 'Low'], ['hidden', 'Hidden']]} />
        </div>
        <div className="flex flex-wrap gap-gutter-sm w-full sm:w-auto"><button type="button" onClick={go.sheet} className="jt-btn-secondary"><Icon name="upload_file" /><span><span className="hidden sm:inline">From a </span>Sheet</span></button><button type="button" onClick={save} disabled={!core.items.length} aria-label="Save the list as a sheet" className="jt-btn-secondary"><Icon name="download" /><span className="hidden sm:inline">Save List</span></button><button type="button" onClick={() => go.item()} className="jt-btn-primary flex-1 sm:flex-none"><Icon name="add" />Add Item</button></div>
      </div>
      {show === 'hidden' && hidden === null ? <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p> : !rows.length && <Empty>{k ? 'No item matches.' : show === 'low' ? 'Nothing is low.' : show === 'hidden' ? 'No hidden items.' : 'No items yet.'}</Empty>}
      <ShowMore items={rows} resetKey={`${q}${show}`} label="items" step={20}>{(visible) => (
        <ul className="flex flex-col divide-y divide-light-outline-variant">
          {visible.map((i) => (
            <li key={i.id} data-item={i.name} className="py-gutter-md grid grid-cols-[1fr,auto] md:grid-cols-[minmax(0,2fr),1fr,1fr,1fr,auto] gap-x-gutter-md gap-y-gutter-sm items-center">
              <span className="min-w-0"><span className="font-label text-label-lg break-words">{i.name}</span><span className="block font-body text-body-sm text-light-on-surface-variant break-words">{[i.sku, i.category, i.location].filter(Boolean).join(' · ') || 'No code yet'}</span></span>
              <span className="text-right md:text-left"><b className={`font-mono text-label-lg tabular-nums ${Number(i.qty) <= 0 ? 'text-light-error' : i.low ? 'text-warning' : ''}`}>{num(i.qty)} {i.unit}</b>{(i.low || Number(i.qty) <= 0) && <span className="block font-body text-body-sm text-light-on-surface-variant">{Number(i.qty) <= 0 ? 'Out of stock' : 'Low'}</span>}</span>
              <span className="hidden md:block font-body text-body-sm"><span className="text-light-on-surface-variant">Price </span>{money(i.priceRupees)}{Number(i.gstPct) ? <span className="text-light-on-surface-variant"> · GST {num(i.gstPct)}%</span> : ''}</span>
              <span className="hidden md:block font-body text-body-sm"><span className="text-light-on-surface-variant">Cost </span>{money(i.costRupees)}</span>
              <span className="col-span-2 md:col-span-1 flex items-center justify-between md:justify-end gap-gutter-xs">
                <span className="md:hidden font-body text-body-sm text-light-on-surface-variant">{money(i.priceRupees)}{Number(i.gstPct) ? ` · GST ${num(i.gstPct)}%` : ''}</span>
                <span className="flex gap-gutter-xs">{show === 'hidden' ? <button type="button" onClick={() => setArchived(i, false)} className="jt-btn-soft">Bring Back</button> : <>
                  <button type="button" aria-label={`Stock of ${i.name}`} onClick={() => go.stock(i)} className="jt-btn-soft">Stock</button><button type="button" aria-label={`Edit ${i.name}`} onClick={() => go.item(i)} className="jt-btn-soft">Edit</button>
                  <button type="button" aria-label={`Hide ${i.name}`} title="Hide" onClick={() => setArchived(i, true)} className="jt-btn-soft !px-gutter-sm"><Icon name="visibility_off" /></button></>}</span>
              </span>
            </li>))}
        </ul>)}</ShowMore>
    </section>
  );
}

// ───────── Bills and purchases ─────────
export function docState(d) {
  if (d.status === 'cancelled') return ['Cancelled', 'text-light-on-surface-variant'];
  if (d.status === 'ordered') return ['On order', 'text-light-tertiary'];
  if (Number(d.due) <= 0) return ['Paid', 'text-success'];
  return [d.overdue ? `${money(d.due)} late` : `${money(d.due)} due`, d.overdue ? 'text-light-error' : 'text-warning'];
}
function DocRow({ d, go, showKind }) {
  const [state, tone] = docState(d);
  return (
    <li><button type="button" onClick={() => go.doc(d.id)} className="w-full py-gutter-md flex items-start justify-between gap-gutter-md text-left hover:bg-light-surface-container-low rounded">
      <span className="min-w-0"><span className="font-label text-label-lg break-words">{d.party}</span><span className="block font-body text-body-sm text-light-on-surface-variant break-words">{showKind ? (d.kind === 'sale' ? 'Bill ' : 'Purchase ') : ''}{d.ref} · {formatDate(d.date)}{d.supplierBillNo ? ` · their bill ${d.supplierBillNo}` : ''}</span></span>
      <span className="text-right shrink-0"><b className={`font-mono text-label-lg tabular-nums ${d.status === 'cancelled' ? 'line-through text-light-on-surface-variant' : ''}`}>{money(d.total)}</b><span className={`block font-label text-label-sm ${tone}`}>{state}</span></span>
    </button></li>
  );
}
function Docs({ kind, go, tick }) {
  const [q, setQ] = useState(''); const [show, setShow] = useState('all'); const [data, setData] = useState(null); const [error, setError] = useState('');
  useEffect(() => { let on = true; const t = setTimeout(() => invDocs({ kind, q, show }).then((r) => { if (on) { setData(r); setError(''); } }).catch((e) => on && setError(e.message)), q ? 250 : 0); return () => { on = false; clearTimeout(t); }; }, [kind, q, show, tick]);
  const sale = kind === 'sale';
  return (
    <section className="jt-section-card !gap-gutter-md">
      <div className="flex flex-wrap items-center gap-gutter-sm">
        <input aria-label={sale ? 'Search bills' : 'Search purchases'} type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder={sale ? 'Search customer or bill number' : 'Search supplier or number'} className="jt-input sm:!w-72" />
        <Segmented value={show} onChange={setShow} options={[['all', 'All'], ['due', 'To pay'], ...(sale ? [] : [['ordered', 'On order']]), ['cancelled', 'Cancelled']].map(([k, n]) => [k, sale && k === 'due' ? 'Unpaid' : n])} />
      </div>
      <FormError error={error} />
      {!data && !error && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
      {data && !data.rows.length && (q || show !== 'all' ? <Empty>Nothing matches.</Empty> : <Empty>{sale ? 'No bills yet. Press New Bill to make one; the stock comes down by itself.' : 'No purchases yet. Press New Purchase when goods arrive, or to note an order.'}</Empty>)}
      {data && <ShowMore items={data.rows} resetKey={`${q}${show}`} label={sale ? 'bills' : 'purchases'} step={20}>{(rows) => <ul className="flex flex-col divide-y divide-light-outline-variant">{rows.map((d) => <DocRow key={d.id} d={d} go={go} />)}</ul>}</ShowMore>}
      {data && data.total > data.rows.length && <p className="font-body text-body-sm text-light-on-surface-variant">These are the newest {data.rows.length} of {num(data.total)}. Search to find an older one.</p>}
    </section>
  );
}

// ───────── Customers and suppliers ─────────
function People({ core, go, refresh }) {
  const toast = useToast(); const [kind, setKind] = useState('customer'); const [q, setQ] = useState(''); const [hidden, setHidden] = useState(null);
  const k = q.trim().toLowerCase(); const word = kind === 'customer' ? 'customer' : 'supplier';
  const rows = (hidden || core.parties).filter((p) => p.kind === kind && (!k || `${p.name} ${p.phone} ${p.gstin}`.toLowerCase().includes(k)));
  const toggle = async () => { if (hidden) setHidden(null); else try { setHidden(await invParties(true)); } catch (e) { toast(e.message, 'error'); } };
  const setArchived = async (p, archived) => { if (archived && !window.confirm(`Hide ${p.name}? Their bills stay.`)) return; try { await invSaveParty({ ...p, archived }); toast(archived ? `${p.name} is hidden.` : `${p.name} is back.`); setHidden(null); refresh(); } catch (e) { toast(e.message, 'error'); } };
  return (
    <section className="jt-section-card !gap-gutter-md">
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <div className="flex flex-wrap items-center gap-gutter-sm flex-1 min-w-[240px]"><Segmented value={kind} onChange={setKind} options={[['customer', 'Customers'], ['supplier', 'Suppliers']]} /><input aria-label={`Search ${word}s`} type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search name, phone or GSTIN" className="jt-input sm:!w-64" /></div>
        <div className="flex gap-gutter-sm"><button type="button" aria-pressed={!!hidden} onClick={toggle} className="jt-btn-secondary">{hidden ? 'Show Active' : 'Show Hidden'}</button><button type="button" onClick={() => go.party({ kind })} className="jt-btn-primary"><Icon name="person_add" />Add {kind === 'customer' ? 'Customer' : 'Supplier'}</button></div>
      </div>
      {!rows.length && <Empty>{k ? 'No one matches.' : hidden ? `No hidden ${word}s.` : `No ${word}s yet.`}</Empty>}
      <ShowMore items={rows} resetKey={`${kind}${q}${!!hidden}`} label={`${word}s`} step={20}>{(visible) => (
        <ul className="flex flex-col divide-y divide-light-outline-variant">{visible.map((p) => (
          <li key={p.id} className="py-gutter-md flex flex-wrap items-center justify-between gap-gutter-sm">
            <span className="min-w-0 flex-1"><span className="font-label text-label-lg break-words">{p.name}</span><span className="block font-body text-body-sm text-light-on-surface-variant break-words">{[p.phone, p.gstin, stateName(p.state), p.docs ? `${p.docs} ${kind === 'customer' ? 'bill' : 'purchase'}${p.docs === 1 ? '' : 's'}` : ''].filter(Boolean).join(' · ') || 'No details yet'}</span></span>
            {Number(p.due) > 0 && <b className="font-mono text-label-md text-warning">{money(p.due)} due</b>}
            <span className="flex gap-gutter-xs">{hidden ? <button type="button" onClick={() => setArchived(p, false)} className="jt-btn-soft">Bring Back</button> : <><button type="button" aria-label={`Edit ${p.name}`} onClick={() => go.party(p)} className="jt-btn-soft">Edit</button><button type="button" aria-label={`Hide ${p.name}`} title="Hide" onClick={() => setArchived(p, true)} className="jt-btn-soft !px-gutter-sm"><Icon name="visibility_off" /></button></>}</span>
          </li>))}</ul>)}</ShowMore>
    </section>
  );
}

// ───────── Reports ─────────
function range(key) {
  const t = today(); const [y, m] = t.split('-').map(Number); const pad = (n) => String(n).padStart(2, '0');
  if (key === 'month') return [`${y}-${pad(m)}-01`, t];
  if (key === 'last') { const ly = m === 1 ? y - 1 : y; const lm = m === 1 ? 12 : m - 1; return [`${ly}-${pad(lm)}-01`, `${ly}-${pad(lm)}-${pad(new Date(ly, lm, 0).getDate())}`]; }
  return [`${m < 4 ? y - 1 : y}-04-01`, t];
}
function Reports() {
  const [pick, setPick] = useState('month'); const [own, setOwn] = useState(() => range('month')); const [r, setR] = useState(null); const [error, setError] = useState('');
  const [from, to] = pick === 'own' ? own : range(pick);
  useEffect(() => { let on = true; if (from && to) invReport(from, to).then((x) => { if (on) { setR(x); setError(''); } }).catch((e) => { if (on) { setR(null); setError(e.message); } }); return () => { on = false; }; }, [from, to]);
  const net = (k) => (r?.gst || []).filter((g) => g.kind === k).reduce((s, g) => s + Number(g.cgst) + Number(g.sgst) + Number(g.igst), 0);
  const save = () => saveSheet(`report-${from}-to-${to}.csv`, [['From', from, 'To', to], [], ['Sales with GST', r.sales], ['Sales before GST', r.salesBeforeTax], ['Profit', r.profit], ['Purchases with GST', r.purchases], [],
    ['GST', 'Rate %', 'Taxable', 'CGST', 'SGST', 'IGST'], ...r.gst.map((g) => [g.kind === 'sale' ? 'On sales' : 'On purchases', g.gstPct, g.taxable, g.cgst, g.sgst, g.igst]), [], ['Item', 'Sold', 'Unit', 'Sales before GST', 'Profit'], ...r.top.map((x) => [x.name, x.qty, x.unit, x.sales, x.profit]), [], ['Not sold', 'In stock', 'Unit', 'Value at cost'], ...r.notMoving.map((x) => [x.name, x.qty, x.unit, x.value])]);
  return (
    <>
      <section className="flex flex-wrap items-end justify-between gap-gutter-md">
        <div className="flex flex-wrap items-end gap-gutter-sm">
          <Segmented value={pick} onChange={(k) => { if (k === 'own') setOwn([from, to]); setPick(k); }} options={[['month', 'This month'], ['last', 'Last month'], ['year', 'This year (Apr to Mar)'], ['own', 'Choose dates']]} />
          {pick === 'own' && <span className="flex items-center gap-gutter-xs"><input aria-label="From" type="date" value={own[0]} max={own[1]} onChange={(e) => setOwn([e.target.value, own[1]])} className="jt-input !px-gutter-sm" /><input aria-label="To" type="date" value={own[1]} min={own[0]} onChange={(e) => setOwn([own[0], e.target.value])} className="jt-input !px-gutter-sm" /></span>}
        </div>
        <button type="button" disabled={!r} onClick={save} className="jt-btn-secondary"><Icon name="download" />Save as a Sheet</button>
      </section>
      <FormError error={error} />
      {r && (
        <>
          <section aria-label="Totals" className="grid grid-cols-2 lg:grid-cols-4 gap-gutter-md">
            <StatTile icon="point_of_sale" label="Sales" value={big(r.sales)} note={`${r.bills} bill${r.bills === 1 ? '' : 's'}, ${money(Math.round(r.received))} received`} />
            <StatTile icon="trending_up" label="Profit" value={big(r.profit)} tone={Number(r.profit) < 0 ? 'text-light-error' : 'text-success'} note={r.linesNoCost ? `Leaves out ${r.linesNoCost} sale${r.linesNoCost === 1 ? '' : 's'} with no cost` : 'Before GST and other expenses'} />
            <StatTile icon="local_shipping" label="Purchases" value={big(r.purchases)} note={`${r.purchaseCount} purchase${r.purchaseCount === 1 ? '' : 's'}`} tone="text-light-tertiary" />
            <StatTile icon="account_balance" label="GST on sales less purchases" value={big(net('sale') - net('purchase'))} note={`${money(Math.round(net('sale')))} less ${money(Math.round(net('purchase')))}`} tone="text-light-secondary" />
          </section>
          <div className="grid grid-cols-1 lg:grid-cols-2 gap-gutter-lg items-start">
            <List title="Best sellers" rows={r.top} none="No sales in these dates." line={(x) => [x.name, `${num(x.qty)} ${x.unit}${x.profit !== null ? `, profit ${money(x.profit)}` : ''}`, money(x.sales)]} />
            <List title="In stock but not sold" rows={r.notMoving} none="Everything in stock sold in these dates." line={(x) => [x.name, `${num(x.qty)} ${x.unit}`, money(x.value)]} />
            {r.gst.length > 0 && <List title="GST by rate" rows={r.gst} line={(g) => [`${g.kind === 'sale' ? 'Sales' : 'Purchases'} at ${num(g.gstPct)}%`, `On ${money(g.taxable)}: ${[Number(g.cgst) ? `CGST ${money(g.cgst)}, SGST ${money(g.sgst)}` : '', Number(g.igst) ? `IGST ${money(g.igst)}` : ''].filter(Boolean).join(', ')}`, money(Number(g.cgst) + Number(g.sgst) + Number(g.igst))]} />}
            {r.byMonth.length > 1 && <List title="Month by month" rows={r.byMonth} line={(m) => [new Date(`${m.month}-01`).toLocaleDateString('en-IN', { month: 'long', year: 'numeric' }), `Purchases ${money(m.purchases)}`, money(m.sales)]} />}
          </div>
        </>)}
    </>
  );
}
function List({ title, rows, none, line }) {
  return (
    <section className="jt-section-card !gap-gutter-sm"><h2 className="font-title text-title-lg">{title}</h2>
      {!rows.length && <p className="font-body text-body-md text-light-on-surface-variant">{none}</p>}
      <ShowMore items={rows} label="rows" step={8}>{(v) => <ul className="flex flex-col divide-y divide-light-outline-variant">{v.map((x, i) => { const [a, b, c] = line(x); return <li key={i} className="py-gutter-sm flex items-start justify-between gap-gutter-md"><span className="min-w-0"><span className="font-label text-label-lg break-words">{a}</span><span className="block font-body text-body-sm text-light-on-surface-variant">{b}</span></span><b className="font-mono text-label-md tabular-nums shrink-0">{c}</b></li>; })}</ul>}</ShowMore>
    </section>
  );
}

// ───────── What prints on bills ─────────
function Details({ settings, onSaved }) {
  const toast = useToast(); const [f, setF] = useState(settings); const [error, setError] = useState(''); const [busy, setBusy] = useState(false);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value });
  const submit = async (e) => { e.preventDefault(); setBusy(true); setError(''); try { setF(await invSaveSettings(f)); toast('Bill details saved.'); onSaved(); } catch (x) { setError(x.message); } finally { setBusy(false); } };
  const fixed = f.gstin.trim().length >= 2 && stateName(f.gstin.trim().slice(0, 2));
  return (
    <form onSubmit={submit} className="jt-section-card max-w-3xl !gap-gutter-md">
      <p className="font-body text-body-md text-light-on-surface-variant">This prints at the top of every new bill. Bills you already made stay as they were.</p>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
        <div className="sm:col-span-2"><Field label="Business name" htmlFor="st-name"><input id="st-name" required maxLength={160} value={f.billName} onChange={set('billName')} className="jt-input" /></Field></div>
        <div className="sm:col-span-2"><Field label="Address" htmlFor="st-ad"><textarea id="st-ad" rows={2} maxLength={300} value={f.address} onChange={set('address')} className="jt-input" /></Field></div>
        <Field label="GSTIN" htmlFor="st-gst" hint="Leave empty if you aren't registered. Your bills then carry no GST."><input id="st-gst" maxLength={15} value={f.gstin} onChange={(e) => setF({ ...f, gstin: e.target.value.toUpperCase() })} className="jt-input" /></Field>
        <Field label="State" htmlFor="st-st" hint={fixed ? 'Taken from your GSTIN' : null}><StateSelect id="st-st" value={fixed ? f.gstin.trim().slice(0, 2) : f.state} disabled={!!fixed} onChange={set('state')} /></Field>
        <Field label="Phone" htmlFor="st-ph"><input id="st-ph" type="tel" maxLength={40} value={f.phone} onChange={set('phone')} className="jt-input" /></Field>
        <Field label="Email" htmlFor="st-em"><input id="st-em" type="email" maxLength={200} value={f.email} onChange={set('email')} className="jt-input" /></Field>
        <Field label="Bill numbers start with" htmlFor="st-px" hint={`Like ${(f.prefix || 'INV').toUpperCase()}/26-27/0001. Numbers start again each April.`}><input id="st-px" maxLength={5} value={f.prefix} onChange={(e) => setF({ ...f, prefix: e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, '') })} className="jt-input" /></Field>
        <div className="flex items-center"><label className="inline-flex items-center gap-gutter-sm font-body text-body-md"><input type="checkbox" checked={f.taxInclusive} onChange={set('taxInclusive')} />My selling prices already include GST</label></div>
        <div className="sm:col-span-2"><Field label="Words at the bottom (optional)" htmlFor="st-tm"><textarea id="st-tm" rows={2} maxLength={600} value={f.terms} onChange={set('terms')} className="jt-input" placeholder="Bank details, return rules or a thank you" /></Field></div>
      </div>
      <FormError error={error} />
      <button type="submit" disabled={busy} className="jt-btn-primary self-start">{busy ? 'Saving…' : 'Save Details'}</button>
    </form>
  );
}
