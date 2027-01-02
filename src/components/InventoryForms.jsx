// The inventory's popups (v0.18, Rules R34): item, stock count, customer or supplier, bill, purchase, payment, and items from a sheet
import { useEffect, useMemo, useRef, useState } from 'react';
import Icon from './Icon.jsx';
import { Field, FormError } from './Field.jsx';
import { Modal } from './Drawer.jsx';
import Segmented from './Segmented.jsx';
import { formatDateTime } from '../lib/format.js';
import {
  GST_RATES, METHODS, SHEET_HEAD, STATES, UNITS, docSum, invAddPayment, invImportItems, invMove, invMoves, invSaveDoc, invSaveItem, invSaveParty,
  lineSum, money, num, saveSheet, sheetToItems, stateName, today,
} from '../lib/inventory.js';

// Runs one save at a time and shows what went wrong inside the popup
function useSave(onDone) {
  const [busy, setBusy] = useState(false); const [error, setError] = useState('');
  const going = useRef(false);
  const run = async (fn) => {
    if (going.current) return; going.current = true; setBusy(true); setError('');
    try { const r = await fn(); onDone(r); } catch (e) { setError(e.message); } finally { going.current = false; setBusy(false); }
  };
  return { busy, error, run, setError };
}
const Buttons = ({ form, onClose, busy, label, children }) => (
  <>{children}<button type="button" onClick={onClose} className="jt-btn-secondary">Cancel</button><button type="submit" form={form} disabled={busy} className="jt-btn-primary">{busy ? 'Saving…' : label}</button></>
);

// ───────── Item ─────────
const EMPTY_ITEM = { sku: '', name: '', category: '', unit: 'pcs', qty: '', reorderLevel: '', costRupees: '', priceRupees: '', location: '', hsn: '', gstPct: '' };
export function ItemForm({ item, categories = [], onClose, onSaved }) {
  const [f, setF] = useState(() => ({ ...EMPTY_ITEM, ...Object.fromEntries(Object.entries(item || {}).filter(([, v]) => v !== null)) }));
  const { busy, error, run } = useSave(onSaved);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const submit = (e) => { e.preventDefault(); run(() => { const { id, sku, name, category, unit, qty, reorderLevel, costRupees, priceRupees, location, hsn, gstPct } = f;
    const p = { id, sku, name, category, unit, reorderLevel, costRupees, priceRupees, location, hsn, gstPct }; return invSaveItem(id ? p : { ...p, qty }); }); };
  const n = (k, label, hint) => <Field label={label} htmlFor={`it-${k}`} hint={hint}><input id={`it-${k}`} type="number" inputMode="decimal" step="any" min="0" value={f[k]} onChange={set(k)} className="jt-input" /></Field>;
  return (
    <Modal open title={f.id ? 'Edit item' : 'Add item'} onClose={onClose} footer={<Buttons form="item-form" onClose={onClose} busy={busy} label="Save Item" />}>
      <form id="item-form" onSubmit={submit} className="grid grid-cols-2 gap-gutter-md">
        <div className="col-span-2"><Field label="Name" htmlFor="it-name"><input id="it-name" required maxLength={160} value={f.name} onChange={set('name')} className="jt-input" /></Field></div>
        {n('priceRupees', 'Selling price (₹)')}
        {n('costRupees', 'Cost (₹)', f.id ? 'Follows your purchases' : null)}
        {!f.id && n('qty', 'Opening stock')}
        {n('reorderLevel', 'Warn me at')}
        <Field label="Unit" htmlFor="it-unit"><input id="it-unit" list="it-units" maxLength={20} value={f.unit} onChange={set('unit')} className="jt-input" /><datalist id="it-units">{UNITS.map((u) => <option key={u} value={u} />)}</datalist></Field>
        <Field label="GST %" htmlFor="it-gst"><GstSelect id="it-gst" value={f.gstPct} onChange={set('gstPct')} /></Field>
        <Field label="Code or barcode (SKU)" htmlFor="it-sku"><input id="it-sku" maxLength={60} value={f.sku} onChange={set('sku')} className="jt-input" /></Field>
        <Field label="HSN code" htmlFor="it-hsn"><input id="it-hsn" inputMode="numeric" maxLength={8} value={f.hsn} onChange={set('hsn')} className="jt-input" /></Field>
        <Field label="Category" htmlFor="it-cat"><input id="it-cat" list="it-cats" maxLength={80} value={f.category} onChange={set('category')} className="jt-input" /><datalist id="it-cats">{categories.map((c) => <option key={c} value={c} />)}</datalist></Field>
        <Field label="Where it's kept" htmlFor="it-loc"><input id="it-loc" maxLength={80} value={f.location} onChange={set('location')} className="jt-input" /></Field>
        {error && <div className="col-span-2"><FormError error={error} /></div>}
      </form>
    </Modal>
  );
}
function GstSelect({ id, value, onChange, label, compact }) {
  const v = value === '' || value == null ? 0 : Number(value); const rates = GST_RATES.includes(v) ? GST_RATES : [...GST_RATES, v].sort((a, b) => a - b);
  return <select id={id} aria-label={label} value={v} onChange={onChange} className={`jt-input ${compact ? '!px-gutter-sm' : ''}`}>{rates.map((r) => <option key={r} value={r}>{r}%</option>)}</select>;
}

// ───────── Stock in, out or counted, and the item's history ─────────
const SIGN = { in: '+', out: '−', adjust: '±' };
export function StockForm({ item, onClose, onSaved, onOpenDoc }) {
  const [m, setM] = useState({ kind: 'in', qty: '', note: '' }); const [moves, setMoves] = useState(null); const [more, setMore] = useState(false);
  const { busy, error, run } = useSave(onSaved);
  useEffect(() => { invMoves(item.id).then(setMoves).catch(() => setMoves([])); }, [item.id]);
  const q = Number(m.qty); const after = m.qty === '' ? null : m.kind === 'in' ? Number(item.qty) + q : m.kind === 'out' ? Number(item.qty) - q : q;
  return (
    <Modal open title={item.name} onClose={onClose} footer={<Buttons form="stock-form" onClose={onClose} busy={busy} label="Update Stock" />}>
      <form id="stock-form" onSubmit={(e) => { e.preventDefault(); run(() => invMove(item.id, m.kind, q, m.note)); }} className="flex flex-col gap-gutter-md">
        <p className="font-body text-body-md">In stock now: <b className="font-mono">{num(item.qty)} {item.unit}</b></p>
        <Segmented value={m.kind} onChange={(kind) => setM({ ...m, kind })} options={[['in', 'Add'], ['out', 'Take out'], ['adjust', 'Set count']]} />
        <Field label={m.kind === 'adjust' ? 'Counted quantity' : 'Quantity'} htmlFor="mv-q" hint={after !== null && after >= 0 ? `Stock becomes ${num(after)} ${item.unit}.` : after !== null ? `Only ${num(item.qty)} ${item.unit} in stock.` : null}>
          <input id="mv-q" type="number" inputMode="decimal" step="any" min="0" required value={m.qty} onChange={(e) => setM({ ...m, qty: e.target.value })} className="jt-input" /></Field>
        <Field label="Reason (optional)" htmlFor="mv-n"><input id="mv-n" maxLength={300} value={m.note} onChange={(e) => setM({ ...m, note: e.target.value })} className="jt-input" placeholder="Used on a job, damaged, returned" /></Field>
        <FormError error={error} />
      </form>
      <section aria-label="History" className="flex flex-col gap-gutter-xs border-t border-light-outline-variant pt-gutter-md">
        <h4 className="font-label text-label-lg">History</h4>
        {moves === null ? <p className="font-body text-body-sm text-light-on-surface-variant">Loading…</p> : moves.length === 0 ? <p className="font-body text-body-sm text-light-on-surface-variant">No changes yet.</p> : (
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {moves.slice(0, more ? 200 : 6).map((x) => (
              <li key={x.id} className="py-gutter-sm flex items-start justify-between gap-gutter-sm font-body text-body-sm">
                <span><b className={x.kind === 'out' || Number(x.qty) < 0 ? 'text-light-error' : 'text-success'}>{x.kind === 'adjust' && Number(x.qty) < 0 ? '−' : x.kind === 'adjust' ? '+' : SIGN[x.kind]}{num(Math.abs(x.qty))}</b>{' '}
                  {x.docId ? <button type="button" onClick={() => onOpenDoc(x.docId)} className="text-light-primary hover:underline">{x.note}</button> : x.note || (x.kind === 'adjust' ? 'Counted' : x.kind === 'in' ? 'Added' : 'Taken out')}
                  <span className="block text-light-on-surface-variant">{formatDateTime(x.at)}</span></span>
                <span className="font-mono text-light-on-surface-variant shrink-0">{num(x.balanceAfter)} left</span>
              </li>))}
          </ul>)}
        {moves?.length > 6 && <button type="button" onClick={() => setMore(!more)} className="jt-btn-soft self-start">{more ? 'Show less' : 'Show more'}</button>}
      </section>
    </Modal>
  );
}

// ───────── Customer or supplier ─────────
export function PartyForm({ party, onClose, onSaved }) {
  const [f, setF] = useState({ name: '', phone: '', email: '', gstin: '', state: '', address: '', ...party });
  const { busy, error, run } = useSave(onSaved); const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const fixed = f.gstin.trim().length >= 2 && stateName(f.gstin.trim().slice(0, 2)); const who = f.kind === 'supplier' ? 'supplier' : 'customer';
  return (
    <Modal open title={`${f.id ? 'Edit' : 'New'} ${who}`} onClose={onClose} footer={<Buttons form="party-form" onClose={onClose} busy={busy} label="Save" />}>
      <form id="party-form" onSubmit={(e) => { e.preventDefault(); e.stopPropagation(); run(() => invSaveParty(f)); }} className="grid grid-cols-2 gap-gutter-md">
        <div className="col-span-2"><Field label="Name" htmlFor="pt-name"><input id="pt-name" required maxLength={160} value={f.name} onChange={set('name')} className="jt-input" /></Field></div>
        <Field label="Phone" htmlFor="pt-ph"><input id="pt-ph" type="tel" maxLength={40} value={f.phone} onChange={set('phone')} className="jt-input" /></Field>
        <Field label="GSTIN (if any)" htmlFor="pt-gst"><input id="pt-gst" maxLength={15} autoCapitalize="characters" value={f.gstin} onChange={(e) => setF({ ...f, gstin: e.target.value.toUpperCase() })} className="jt-input" /></Field>
        <Field label="State" htmlFor="pt-st"><StateSelect id="pt-st" value={fixed ? f.gstin.trim().slice(0, 2) : f.state} disabled={!!fixed} onChange={set('state')} /></Field>
        <Field label="Email" htmlFor="pt-em"><input id="pt-em" type="email" maxLength={200} value={f.email} onChange={set('email')} className="jt-input" /></Field>
        <div className="col-span-2"><Field label="Address" htmlFor="pt-ad"><textarea id="pt-ad" rows={2} maxLength={300} value={f.address} onChange={set('address')} className="jt-input" /></Field></div>
        {error && <div className="col-span-2"><FormError error={error} /></div>}
      </form>
    </Modal>
  );
}
export function StateSelect({ id, value, onChange, disabled }) {
  return <select id={id} value={value} onChange={onChange} disabled={disabled} className="jt-input disabled:opacity-70"><option value="">Not set</option>{STATES.map(([k, n]) => <option key={k} value={k}>{n}</option>)}</select>;
}

// Type to find, tap to pick. Enter picks the top match, so a barcode scanner works too.
function Finder({ id, label, placeholder, rows, onPick, empty }) {
  const [q, setQ] = useState(''); const [open, setOpen] = useState(false); const box = useRef(null);
  const k = q.trim().toLowerCase();
  const found = useMemo(() => { const exact = rows.filter((r) => r.code && r.code.toLowerCase() === k); return (exact.length ? exact : rows.filter((r) => !k || r.find.includes(k))).slice(0, 30); }, [rows, k]);
  const pick = (r) => { onPick(r); setQ(''); setOpen(false); };
  return (
    <div ref={box} className="relative" onBlur={(e) => { if (!box.current.contains(e.relatedTarget)) setOpen(false); }}>
      <label htmlFor={id} className="jt-label block pb-1">{label}</label>
      <input id={id} value={q} autoComplete="off" role="combobox" aria-expanded={open} aria-controls={`${id}-list`} placeholder={placeholder} className="jt-input" onFocus={() => setOpen(true)}
        onChange={(e) => { setQ(e.target.value); setOpen(true); }} onKeyDown={(e) => { if (e.key === 'Enter') { e.preventDefault(); if (k && found[0]) pick(found[0]); } else if (e.key === 'Escape' && open) { e.stopPropagation(); setOpen(false); } }} />
      {open && (
        <ul id={`${id}-list`} role="listbox" className="mt-1 max-h-56 overflow-y-auto rounded border border-light-outline-variant bg-light-surface-container-lowest divide-y divide-light-outline-variant">
          {found.map((r) => (
            <li key={r.key} role="option" aria-selected="false"><button type="button" onMouseDown={(e) => e.preventDefault()} onClick={() => pick(r)} className="w-full min-h-[44px] px-gutter-md py-gutter-sm flex items-center justify-between gap-gutter-sm text-left hover:bg-light-surface-container-low">
              <span className="font-body text-body-md min-w-0 break-words">{r.title}{r.code && <span className="block font-mono text-label-sm text-light-on-surface-variant">{r.code}</span>}</span><span className="font-mono text-label-sm text-light-on-surface-variant shrink-0">{r.note}</span></button></li>))}
          {!found.length && <li className="px-gutter-md py-gutter-sm font-body text-body-sm text-light-on-surface-variant">{empty}</li>}
        </ul>)}
    </div>
  );
}

// ───────── Bill or purchase ─────────
// start: {doc} to change or receive an order, {copy} for a new bill like an old one, {lines} to start with items, or nothing
export function DocForm({ kind, items, parties, settings, start = {}, onClose, onSaved, onPartyAdded, onNeedDetails }) {
  const sale = kind === 'sale'; const from = start.doc || start.copy;
  const byId = useMemo(() => new Map(items.map((i) => [i.id, i])), [items]);
  const str = (v) => (v === null || v === undefined ? '' : String(v));
  const [f, setF] = useState(() => ({
    status: start.status || 'received', partyId: from?.partyId && parties.some((p) => p.id === from.partyId) ? from.partyId : '', partyName: !from?.partyId && from?.party !== 'Cash customer' ? from?.party || '' : '',
    date: today(), dueOn: start.doc?.dueOn || '', supplierBillNo: start.doc?.supplierBillNo || '', taxInclusive: from ? from.taxInclusive : sale ? settings.taxInclusive : false, note: from?.note || '',
    paidHow: sale ? 'full' : 'none', paid: '', method: 'cash' }));
  const [lines, setLines] = useState(() => (from ? from.lines.filter((l) => byId.has(l.itemId)) : start.lines || []).map((l, i) => ({ key: i, itemId: l.itemId, qty: str(l.qty), rate: str(l.rate), discountPct: l.discountPct ? str(l.discountPct) : '', gstPct: str(l.gstPct) })));
  const [newParty, setNewParty] = useState(false); const [requestKey] = useState(() => crypto.randomUUID()); const next = useRef(1000); const touched = useRef(false);
  const { busy, error, run, setError } = useSave(onSaved);
  const set = (k) => (e) => { touched.current = true; setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value }); };
  const party = parties.find((p) => p.id === f.partyId); const inter = !!(settings.state && party?.state && settings.state !== party.state);
  const noGst = sale && !settings.gstin; const ordered = !sale && f.status === 'ordered';
  const priced = lines.map((l) => (noGst ? { ...l, gstPct: 0 } : l)); const sum = docSum(priced, f.taxInclusive, inter);
  const addItem = (i) => {
    touched.current = true; setError('');
    setLines((ls) => { const at = ls.find((l) => l.itemId === i.id); // picking or scanning it again adds one more
      if (at) return ls.map((l) => (l === at ? { ...l, qty: String(Number(l.qty || 0) + 1) } : l));
      next.current += 1; return [...ls, { key: next.current, itemId: i.id, qty: '1', rate: str(sale ? i.priceRupees : i.costRupees), discountPct: '', gstPct: str(i.gstPct) }]; });
  };
  const setLine = (key, k) => (e) => { touched.current = true; const v = e.target.value; setLines((ls) => ls.map((l) => (l.key === key ? { ...l, [k]: v } : l))); };
  const close = () => { if (!touched.current || !lines.length || window.confirm('Close without saving? What you entered will be lost.')) onClose(); };
  const submit = (e) => {
    e.preventDefault();
    if (!sale && !f.partyId) { setError('Choose the supplier.'); return; }
    if (!lines.length) { setError('Add at least one item.'); return; }
    const paid = ordered || f.paidHow === 'none' ? '' : f.paidHow === 'full' ? String(sum.total) : f.paid;
    run(() => invSaveDoc({ kind, status: sale ? 'final' : f.status, id: start.doc?.id || '', partyId: f.partyId, partyName: f.partyName, date: f.date, dueOn: ordered || f.paidHow === 'full' ? '' : f.dueOn, supplierBillNo: f.supplierBillNo,
      taxInclusive: f.taxInclusive, note: f.note, requestKey, paid, method: f.method, lines: priced.map(({ itemId, qty, rate, discountPct, gstPct }) => ({ itemId, qty, rate, discountPct, gstPct })) }));
  };
  const itemRows = useMemo(() => items.map((i) => ({ key: i.id, title: i.name, code: i.sku, note: `${num(i.qty)} ${i.unit}`, find: `${i.name} ${i.sku} ${i.category}`.toLowerCase(), item: i })), [items]);
  const partyRows = useMemo(() => parties.map((p) => ({ key: p.id, title: p.name, note: p.phone, find: `${p.name} ${p.phone} ${p.gstin}`.toLowerCase() })), [parties]);
  const title = sale ? 'New bill' : start.doc ? (start.status === 'received' ? `Goods arrived: ${start.doc.ref}` : `Change order ${start.doc.ref}`) : 'New purchase';
  return (
    <>
      <Modal open wide title={title} onClose={close} footer={(
        <div className="w-full flex items-center justify-between gap-gutter-md">
          <span className="flex flex-col"><span className="font-body text-body-sm text-light-on-surface-variant">{sum.tax ? `Includes GST ${money(sum.tax, true)}` : 'Total'}</span><b data-total className="font-headline text-headline-md tabular-nums">{money(sum.total)}</b></span>
          <button type="submit" form="doc-form" disabled={busy} className="jt-btn-primary">{busy ? 'Saving…' : sale ? 'Save Bill' : ordered ? 'Save Order' : 'Save Purchase'}</button>
        </div>)}>
        <form id="doc-form" onSubmit={submit} className="flex flex-col gap-gutter-lg">
          {!sale && !start.doc && <Segmented value={f.status} onChange={(status) => setF({ ...f, status })} options={[['received', 'Goods received'], ['ordered', 'Only ordered']]} />}
          {party ? (
            <div className="rounded-lg bg-light-surface-container-low p-gutter-md flex items-center justify-between gap-gutter-sm">
              <span className="min-w-0"><span className="jt-label block">{sale ? 'Customer' : 'Supplier'}</span><span className="font-body text-body-md break-words">{party.name}</span><span className="block font-body text-body-sm text-light-on-surface-variant">{[party.phone, party.gstin, stateName(party.state)].filter(Boolean).join(' · ')}</span></span>
              <button type="button" onClick={() => setF({ ...f, partyId: '' })} className="jt-btn-soft shrink-0">Change</button>
            </div>
          ) : (
            <div className="flex flex-col gap-gutter-sm">
              <Finder id="doc-party" label={sale ? 'Customer' : 'Supplier'} placeholder={sale ? 'Search your customers, or leave empty for cash' : 'Search your suppliers'} rows={partyRows} empty={sale ? 'No customer found.' : 'No supplier found.'} onPick={(r) => { touched.current = true; setF({ ...f, partyId: r.key }); }} />
              <div className="flex flex-wrap items-center gap-gutter-sm">
                <button type="button" onClick={() => setNewParty(true)} className="jt-btn-soft"><Icon name="person_add" />New {sale ? 'customer' : 'supplier'}</button>
                {sale && <input aria-label="Name on the bill (optional)" value={f.partyName} maxLength={160} onChange={set('partyName')} placeholder="Or just a name for this bill" className="jt-input flex-1 min-w-[180px]" />}
              </div>
            </div>)}
          <div className="flex flex-col gap-gutter-sm">
            <Finder id="doc-item" label="Add items" placeholder="Name, code or barcode" rows={itemRows} empty={items.length ? 'No item found.' : 'Add your items first, in the Items tab.'} onPick={(r) => addItem(r.item)} />
            {lines.length > 0 && (
              <ul aria-label="Items on this document" className="flex flex-col divide-y divide-light-outline-variant border-y border-light-outline-variant">
                {priced.map((l) => { const i = byId.get(l.itemId); const short = sale && Number(l.qty) > Number(i.qty); const s = lineSum(l, f.taxInclusive, inter);
                  return (
                    <li key={l.key} className="py-gutter-md flex flex-col gap-gutter-sm">
                      <span className="flex items-start justify-between gap-gutter-sm"><span className="font-label text-label-lg min-w-0 break-words">{i.name}</span>
                        <span className="flex items-center gap-gutter-xs shrink-0"><span className="font-mono text-label-md tabular-nums">{money(s.taxable + s.tax, true)}</span>
                          <button type="button" aria-label={`Remove ${i.name}`} onClick={() => { touched.current = true; setLines((ls) => ls.filter((x) => x.key !== l.key)); }} className="p-2 -mr-2 text-light-on-surface-variant hover:text-light-error"><Icon name="delete" className="text-[20px]" /></button></span></span>
                      <span className={`grid ${noGst ? 'grid-cols-3' : 'grid-cols-4'} gap-gutter-sm`}>
                        <Cell label={`Qty (${i.unit})`}><input aria-label={`Quantity of ${i.name}`} type="number" inputMode="decimal" step="any" min="0" required value={l.qty} onChange={setLine(l.key, 'qty')} className={`jt-input !px-gutter-sm ${short ? '!border-light-error' : ''}`} /></Cell>
                        <Cell label="Rate (₹)"><input aria-label={`Rate of ${i.name}`} type="number" inputMode="decimal" step="any" min="0" required value={l.rate} onChange={setLine(l.key, 'rate')} className="jt-input !px-gutter-sm" /></Cell>
                        <Cell label="Less %"><input aria-label={`Discount on ${i.name}`} type="number" inputMode="decimal" step="any" min="0" max="100" value={l.discountPct} placeholder="0" onChange={setLine(l.key, 'discountPct')} className="jt-input !px-gutter-sm" /></Cell>
                        {!noGst && <Cell label="GST"><GstSelect compact label={`GST on ${i.name}`} value={l.gstPct} onChange={setLine(l.key, 'gstPct')} /></Cell>}
                      </span>
                      {short && <span role="alert" className="font-body text-body-sm text-light-error">Only {num(i.qty)} {i.unit} in stock.</span>}
                    </li>); })}
              </ul>)}
            {!noGst && lines.length > 0 && <label className="inline-flex items-center gap-gutter-sm font-body text-body-sm min-h-[32px]"><input type="checkbox" checked={f.taxInclusive} onChange={set('taxInclusive')} />Rates already include GST</label>}
            {noGst && lines.length > 0 && <p className="font-body text-body-sm text-light-on-surface-variant">No GST on this bill, because your GSTIN isn't saved. {onNeedDetails && <button type="button" onClick={() => { if (window.confirm('Leave this bill and add your GSTIN?')) onNeedDetails(); }} className="text-light-primary underline">Add it in Bill details</button>}</p>}
          </div>
          <div className="grid grid-cols-2 gap-gutter-md">
            <Field label={sale ? 'Bill date' : ordered ? 'Order date' : 'Date received'} htmlFor="doc-date"><input id="doc-date" type="date" required max={today()} value={f.date} onChange={set('date')} className="jt-input !px-gutter-sm" /></Field>
            {!sale && !ordered && <Field label="Supplier's bill no." htmlFor="doc-sb"><input id="doc-sb" maxLength={60} value={f.supplierBillNo} onChange={set('supplierBillNo')} className="jt-input" /></Field>}
          </div>
          {!ordered && (
            <fieldset className="flex flex-col gap-gutter-sm">
              <legend className="jt-label pb-1">{sale ? 'Money received' : 'Money paid'}</legend>
              <Segmented value={f.paidHow} onChange={(paidHow) => setF({ ...f, paidHow })} options={[['full', 'In full'], ['part', 'In part'], ['none', 'Not yet']]} />
              <div className="grid grid-cols-2 gap-gutter-md">
                {f.paidHow === 'part' && <Field label="Amount (₹)" htmlFor="doc-paid"><input id="doc-paid" type="number" inputMode="decimal" step="any" min="0" max={sum.total} required value={f.paid} onChange={set('paid')} className="jt-input" /></Field>}
                {f.paidHow !== 'none' && <Field label="How" htmlFor="doc-how"><select id="doc-how" value={f.method} onChange={set('method')} className="jt-input">{METHODS.map(([k, n]) => <option key={k} value={k}>{n}</option>)}</select></Field>}
                {f.paidHow !== 'full' && <Field label="Due on (optional)" htmlFor="doc-due"><input id="doc-due" type="date" min={f.date} value={f.dueOn} onChange={set('dueOn')} className="jt-input !px-gutter-sm" /></Field>}
              </div>
            </fieldset>)}
          <Field label="Note (optional)" htmlFor="doc-note"><input id="doc-note" maxLength={600} value={f.note} onChange={set('note')} className="jt-input" /></Field>
          <FormError error={error} />
        </form>
      </Modal>
      {newParty && <PartyForm party={{ kind: sale ? 'customer' : 'supplier', name: sale ? f.partyName : '' }} onClose={() => setNewParty(false)} onSaved={(p) => { onPartyAdded(p); touched.current = true; setF((x) => ({ ...x, partyId: p.id })); setNewParty(false); }} />}
    </>
  );
}
function Cell({ label, children }) { return <span className="flex flex-col gap-1 min-w-0"><span aria-hidden className="font-body text-body-sm text-light-on-surface-variant truncate">{label}</span>{children}</span>; }

// ───────── Payment ─────────
export function PaymentForm({ doc, onClose, onSaved }) {
  const [f, setF] = useState({ amount: String(doc.due), method: 'cash', paidOn: today(), note: '' }); const { busy, error, run } = useSave(onSaved);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  return (
    <Modal open title={doc.kind === 'sale' ? `Money received on ${doc.ref}` : `Money paid on ${doc.ref}`} onClose={onClose} footer={<Buttons form="pay-form" onClose={onClose} busy={busy} label="Save Payment" />}>
      <form id="pay-form" onSubmit={(e) => { e.preventDefault(); run(() => invAddPayment({ docId: doc.id, ...f })); }} className="grid grid-cols-2 gap-gutter-md">
        <p className="col-span-2 font-body text-body-md">Left to pay: <b className="font-mono">{money(doc.due)}</b>. This only keeps a record; no money moves from here.</p>
        <Field label="Amount (₹)" htmlFor="pay-a"><input id="pay-a" type="number" inputMode="decimal" step="any" min="0.01" max={doc.due} required value={f.amount} onChange={set('amount')} className="jt-input" /></Field>
        <Field label="How" htmlFor="pay-m"><select id="pay-m" value={f.method} onChange={set('method')} className="jt-input">{METHODS.map(([k, n]) => <option key={k} value={k}>{n}</option>)}</select></Field>
        <Field label="Date" htmlFor="pay-d"><input id="pay-d" type="date" required max={today()} value={f.paidOn} onChange={set('paidOn')} className="jt-input !px-gutter-sm" /></Field>
        <Field label="Note (optional)" htmlFor="pay-n"><input id="pay-n" maxLength={200} value={f.note} onChange={set('note')} className="jt-input" /></Field>
        {error && <div className="col-span-2"><FormError error={error} /></div>}
      </form>
    </Modal>
  );
}

// ───────── Items from a sheet ─────────
export function ImportItems({ onClose, onSaved }) {
  const [text, setText] = useState(''); const [file, setFile] = useState(''); const [busy, setBusy] = useState(''); const [result, setResult] = useState(null); const [error, setError] = useState('');
  const read = useMemo(() => (text.trim() ? sheetToItems(text) : null), [text]);
  async function pick(e) {
    const x = e.target.files?.[0]; e.target.value = ''; setError(''); if (!x) return;
    if (/\.(xlsx?|ods|numbers)$/i.test(x.name)) { setError('Save the sheet as CSV first (File, then Save As or Download, then CSV), or copy the cells and paste them below.'); return; }
    if (x.size > 3e6) { setError('That file is too big. Split it into smaller sheets.'); return; }
    setFile(x.name); setText(await x.text());
  }
  async function add() {
    const out = { added: 0, updated: 0, errors: [] }; setError('');
    try {
      for (let i = 0; i < read.items.length; i += 500) { setBusy(`Adding ${Math.min(i + 500, read.items.length)} of ${read.items.length}…`); const r = await invImportItems(read.items.slice(i, i + 500)); out.added += r.added; out.updated += r.updated; out.errors.push(...r.errors.map((x) => ({ ...x, row: x.row + i + 1 }))); }
      setResult(out);
    } catch (e) { setError(`${e.message}${out.added + out.updated ? ` ${out.added + out.updated} items went in before this.` : ''}`); } finally { setBusy(''); onSaved(); }
  }
  return (
    <Modal open title="Add items from a sheet" onClose={onClose} footer={result ? <button type="button" onClick={onClose} className="jt-btn-primary">Done</button>
      : <><button type="button" onClick={onClose} className="jt-btn-secondary">Cancel</button><button type="button" disabled={!read?.items.length || !!read.error || !!busy} onClick={add} className="jt-btn-primary">{busy || (read?.items.length && !read.error ? `Add ${read.items.length} Item${read.items.length > 1 ? 's' : ''}` : 'Add Items')}</button></>}>
      {result ? (
        <div className="flex flex-col gap-gutter-md" role="status">
          <p className="font-body text-body-md"><b>{result.added}</b> added, <b>{result.updated}</b> updated{result.errors.length ? <>, and <b>{result.errors.length}</b> left out</> : ''}.</p>
          {result.errors.length > 0 && <ul className="flex flex-col gap-gutter-xs font-body text-body-sm">{result.errors.slice(0, 50).map((x) => <li key={x.row}><b>Row {x.row}{x.name ? `, ${x.name}` : ''}:</b> {x.error}</li>)}</ul>}
        </div>
      ) : (
        <div className="flex flex-col gap-gutter-md">
          <p className="font-body text-body-md text-light-on-surface-variant">The first row needs column names. Only Name is a must. If a code (SKU) is already in your list, that item's details are updated and its stock stays the same.</p>
          <div className="flex flex-wrap gap-gutter-sm">
            <label className="jt-btn-secondary cursor-pointer"><Icon name="upload_file" />{file || 'Choose a CSV file'}<input type="file" accept=".csv,.tsv,.txt,text/csv,.xlsx,.xls" onChange={pick} className="sr-only" /></label>
            <button type="button" onClick={() => saveSheet('items-sample.csv', [SHEET_HEAD, ['Temperature sensor', 'TS-100', 'Sensors', 'pcs', 25, 10, 450, 650, 18, '9025', 'Rack A1']])} className="jt-btn-soft"><Icon name="download" />Sample sheet</button>
          </div>
          <Field label="Or paste cells from Excel or Google Sheets" htmlFor="imp-text"><textarea id="imp-text" rows={5} value={text} onChange={(e) => { setFile(''); setText(e.target.value); }} className="jt-input font-mono !text-label-sm" /></Field>
          {read && !read.error && <p role="status" className="font-body text-body-sm text-success">{read.items.length} item{read.items.length > 1 ? 's' : ''} found{read.unknown.length ? `. These columns are not used: ${read.unknown.join(', ')}` : ''}.</p>}
          <FormError error={error || (read?.error ?? '')} />
        </div>)}
    </Modal>
  );
}
