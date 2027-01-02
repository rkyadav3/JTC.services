// /inventory/doc/:id — one bill, purchase or order: to read, print or save as PDF, take payments on, receive or cancel (R34)
import { useCallback, useEffect, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PortalHeaderBase } from '../components/PortalHeader.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { Modal } from '../components/Drawer.jsx';
import { useToast } from '../components/Toast.jsx';
import { DocForm, PaymentForm } from '../components/InventoryForms.jsx';
import { docState } from './Inventory.jsx';
import { formatDate } from '../lib/format.js';
import { inWords, invCancelDoc, invDoc, invList, invParties, invRemovePayment, invSettings, methodLabel, money, num, stateName } from '../lib/inventory.js';

export default function InventoryDoc() {
  const { id } = useParams(); const toast = useToast(); const navigate = useNavigate();
  const [d, setD] = useState(null); const [error, setError] = useState(''); const [open, setOpen] = useState(null); const [core, setCore] = useState(null);
  const load = useCallback(() => invDoc(id).then((x) => { setD(x); setError(''); }).catch((e) => { setD(null); setError(e.message); }), [id]);
  useEffect(() => { setD(null); load(); window.scrollTo(0, 0); }, [load]);
  const form = async (start) => { try { const [items, parties, settings] = await Promise.all([invList(), invParties(), invSettings()]); setCore({ items, parties, settings }); setOpen({ what: 'form', start }); } catch (e) { toast(e.message, 'error'); } };
  const sale = d?.kind === 'sale'; const [state, tone] = d ? docState(d) : [];
  return (
    <div className="min-h-screen flex flex-col">
      <div className="print:hidden"><PortalHeaderBase back={{ to: '/inventory', label: 'Back' }} section="Inventory" /></div>
      <main className="flex-1 max-w-4xl w-full mx-auto px-gutter-md md:px-page-margin py-gutter-xl flex flex-col gap-gutter-lg print:p-0 print:max-w-none">
        {!d && !error && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
        <FormError error={error} />
        {d && (
          <>
            <section className="print:hidden flex flex-wrap items-center justify-between gap-gutter-md">
              <span><h1 className="font-headline text-headline-md break-words">{d.ref}</h1><span className={`font-label text-label-lg ${tone}`}>{state}</span>{d.dueOn && Number(d.due) > 0 && <span className="font-body text-body-sm text-light-on-surface-variant"> · pay by {formatDate(d.dueOn)}</span>}</span>
              <span className="flex flex-wrap gap-gutter-sm">
                {d.status === 'ordered' && <><button type="button" onClick={() => form({ doc: d, status: 'ordered' })} className="jt-btn-secondary"><Icon name="edit" />Change</button><button type="button" onClick={() => form({ doc: d, status: 'received' })} className="jt-btn-primary"><Icon name="inventory" />Goods Arrived</button></>}
                {Number(d.due) > 0 && <button type="button" onClick={() => setOpen({ what: 'pay' })} className="jt-btn-primary"><Icon name="payments" />{sale ? 'Money Received' : 'Money Paid'}</button>}
                <button type="button" onClick={() => window.print()} className="jt-btn-secondary"><Icon name="print" />Print or Save as PDF</button>
              </span>
            </section>
            {d.status === 'cancelled' && <p role="note" className="rounded-lg bg-light-surface-container-low p-gutter-md font-body text-body-md print:hidden">Cancelled on {formatDate(d.cancelledAt)}{d.cancelReason ? `: ${d.cancelReason}` : ''}. {Number(d.paid) > 0 ? `${money(d.paid)} was recorded as ${sale ? 'received' : 'paid'}, so settle that yourself.` : ''}</p>}
            <Paper d={d} />
            {d.payments.length > 0 && (
              <section className="jt-section-card !gap-gutter-sm print:hidden"><h2 className="font-title text-title-lg">{sale ? 'Money received' : 'Money paid'}</h2>
                <ul className="flex flex-col divide-y divide-light-outline-variant">{d.payments.map((p) => (
                  <li key={p.id} className="py-gutter-sm flex items-center justify-between gap-gutter-md"><span className="font-body text-body-md">{formatDate(p.paidOn)} · {methodLabel(p.method)}{p.note ? ` · ${p.note}` : ''}</span>
                    <span className="flex items-center gap-gutter-xs"><b className="font-mono text-label-md">{money(p.amount)}</b>{d.status !== 'cancelled' && <button type="button" aria-label={`Remove the payment of ${money(p.amount)}`} onClick={async () => { if (!window.confirm(`Remove this payment of ${money(p.amount)}? Do this only if it was entered by mistake.`)) return; try { await invRemovePayment(p.id); toast('Payment removed.'); load(); } catch (e) { toast(e.message, 'error'); } }} className="p-2 text-light-on-surface-variant hover:text-light-error"><Icon name="delete" /></button>}</span></li>))}</ul>
              </section>)}
            <section className="print:hidden flex flex-wrap gap-gutter-sm">
              {sale && <button type="button" onClick={() => form({ copy: d })} className="jt-btn-secondary"><Icon name="content_copy" />New Bill Like This</button>}
              {d.status !== 'cancelled' && <button type="button" onClick={() => setOpen({ what: 'cancel' })} className="jt-btn-secondary !text-light-error"><Icon name="block" />Cancel {sale ? 'Bill' : d.status === 'ordered' ? 'Order' : 'Purchase'}</button>}
            </section>
          </>)}
      </main>
      {open?.what === 'pay' && <PaymentForm doc={d} onClose={() => setOpen(null)} onSaved={() => { setOpen(null); toast('Payment saved.'); load(); }} />}
      {open?.what === 'cancel' && <CancelForm d={d} onClose={() => setOpen(null)} onDone={() => { setOpen(null); toast(`${d.ref} is cancelled.`); load(); }} />}
      {open?.what === 'form' && core && <DocForm kind={d.kind} items={core.items} parties={core.parties.filter((p) => p.kind === (sale ? 'customer' : 'supplier'))} settings={core.settings} start={open.start} onClose={() => setOpen(null)}
        onPartyAdded={(p) => setCore((c) => ({ ...c, parties: [...c.parties, p] }))} onSaved={(x) => { setOpen(null); toast(`${x.ref} saved.`); if (x.id === id) load(); else navigate(`/inventory/doc/${x.id}`); }} />}
    </div>
  );
}

function CancelForm({ d, onClose, onDone }) {
  const [reason, setReason] = useState(''); const [error, setError] = useState(''); const [busy, setBusy] = useState(false); const sale = d.kind === 'sale';
  const submit = async (e) => { e.preventDefault(); setBusy(true); setError(''); try { await invCancelDoc(d.id, reason); onDone(); } catch (x) { setError(x.message); setBusy(false); } };
  return (
    <Modal open title={`Cancel ${d.ref}?`} onClose={onClose} footer={<><button type="button" onClick={onClose} className="jt-btn-secondary">Keep It</button><button type="submit" form="cancel-form" disabled={busy} className="jt-btn-primary">Cancel {sale ? 'Bill' : 'It'}</button></>}>
      <form id="cancel-form" onSubmit={submit} className="flex flex-col gap-gutter-md">
        <p className="font-body text-body-md">{d.status === 'ordered' ? 'The order is marked cancelled. Your stock does not change.' : sale ? 'The items go back into stock. The bill stays in your list, marked cancelled, and its number is not used again. This cannot be undone.' : 'The items are taken out of stock again. This cannot be undone.'}</p>
        <Field label="Why (optional)" htmlFor="cn-r"><input id="cn-r" maxLength={300} value={reason} onChange={(e) => setReason(e.target.value)} className="jt-input" /></Field>
        <FormError error={error} />
      </form>
    </Modal>
  );
}

// The printed page
function Paper({ d }) {
  const sale = d.kind === 'sale'; const s = d.seller || {}; const p = d.partyFull || {}; const taxed = Number(d.tax) > 0; const disc = d.lines.some((l) => Number(l.discountPct)); const hsn = d.lines.some((l) => l.hsn);
  const title = d.kind === 'purchase' ? (d.status === 'ordered' ? 'Purchase order' : 'Purchase') : s.gstin && taxed ? 'Tax invoice' : 'Bill';
  const rates = [...new Set(d.lines.filter((l) => Number(l.gstPct)).map((l) => Number(l.gstPct)))].sort((a, b) => a - b).map((r) => [r, d.lines.filter((l) => Number(l.gstPct) === r).reduce((t, l) => t + Number(l.tax), 0)]);
  const sub = 'font-body text-body-sm text-light-on-surface-variant';
  const Who = ({ label, x }) => <div className="flex flex-col gap-0.5 min-w-0"><span className="font-label text-label-sm text-light-on-surface-variant">{label}</span><b className="font-label text-label-lg break-words">{x.name}</b>{x.address && <span className={`${sub} whitespace-pre-line`}>{x.address}</span>}{x.phone && <span className={sub}>Phone {x.phone}</span>}{x.gstin && <span className={sub}>GSTIN {x.gstin}</span>}{x.state && <span className={sub}>State: {stateName(x.state)} ({x.state})</span>}</div>;
  const Sum = ({ a, b, strong }) => <div className={`flex justify-between gap-gutter-lg ${strong ? 'border-t border-light-outline-variant pt-gutter-sm mt-gutter-xs' : ''}`}><dt className={strong ? 'font-label text-label-lg' : sub}>{a}</dt><dd className={`font-mono tabular-nums ${strong ? 'text-title-md font-semibold' : 'text-label-md'}`}>{b}</dd></div>;
  return (
    <article aria-label={`${title} ${d.ref}`} className="jt-print-area relative overflow-hidden rounded-lg border border-light-outline-variant bg-light-surface-container-lowest p-gutter-lg sm:p-gutter-xl flex flex-col gap-gutter-lg">
      {d.status === 'cancelled' && <span aria-hidden className="pointer-events-none absolute inset-0 flex items-center justify-center font-headline text-[40px] sm:text-[64px] text-light-error opacity-15 -rotate-12">CANCELLED</span>}
      <header className="flex flex-wrap items-start justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
        <div className="flex flex-col gap-0.5 min-w-0 max-w-md"><b className="font-headline text-headline-md break-words">{s.billName}</b>{s.address && <span className={`${sub} whitespace-pre-line`}>{s.address}</span>}<span className={sub}>{[s.phone && `Phone ${s.phone}`, s.email].filter(Boolean).join(' · ')}</span>{s.gstin && <span className={sub}>GSTIN {s.gstin} · {stateName(s.state)} ({s.state})</span>}</div>
        <div className="flex flex-col gap-0.5 sm:items-end"><span className="font-title text-title-lg text-light-primary">{title}</span><span className="font-mono text-label-lg">{d.ref}</span><span className={sub}>Date: {formatDate(d.date)}</span>{d.supplierBillNo && <span className={sub}>Their bill: {d.supplierBillNo}</span>}{d.dueOn && <span className={sub}>Pay by: {formatDate(d.dueOn)}</span>}</div>
      </header>
      <div className="flex flex-wrap justify-between gap-gutter-md"><Who label={sale ? 'Billed to' : 'Supplier'} x={p} />{sale && taxed && <span className={sub}>Place of supply: {stateName(p.state || s.state) || 'Not set'}</span>}</div>
      <ul className="sm:hidden print:hidden flex flex-col divide-y divide-light-outline-variant border-y border-light-outline-variant">
        {d.lines.map((l, i) => <li key={i} className="py-gutter-sm flex justify-between gap-gutter-md"><span className="min-w-0"><span className="font-label text-label-lg break-words">{l.name}</span><span className={`block ${sub}`}>{num(l.qty)} {l.unit} × {money(l.rate)}{Number(l.discountPct) ? `, ${num(l.discountPct)}% off` : ''}{Number(l.gstPct) ? `, GST ${num(l.gstPct)}%` : ''}</span></span><b className="font-mono text-label-md tabular-nums">{money(Number(l.taxable) + Number(l.tax), true)}</b></li>)}
      </ul>
      <table className="hidden sm:table print:table w-full text-left">
        <thead><tr className="border-b border-light-outline-variant font-label text-label-sm text-light-on-surface-variant">{['#', 'Item', hsn && 'HSN', 'Qty', `Rate${taxed && d.taxInclusive ? ' (with GST)' : ''}`, disc && 'Less', taxed && 'Before GST', taxed && 'GST', 'Amount'].filter(Boolean).map((h, i) => <th key={h} className={`py-gutter-sm pr-gutter-sm last:pr-0 ${i > 1 && h !== 'HSN' ? 'text-right' : ''}`}>{h}</th>)}</tr></thead>
        <tbody className="divide-y divide-light-outline-variant font-body text-body-sm">{d.lines.map((l, i) => (
          <tr key={i} className="break-inside-avoid"><td className="py-gutter-sm pr-gutter-sm">{i + 1}</td><td className="py-gutter-sm pr-gutter-sm">{l.name}{l.sku && <span className="block text-light-on-surface-variant">{l.sku}</span>}</td>{hsn && <td className="py-gutter-sm pr-gutter-sm">{l.hsn}</td>}
            <td className="py-gutter-sm pr-gutter-sm text-right tabular-nums whitespace-nowrap">{num(l.qty)} {l.unit}</td><td className="py-gutter-sm pr-gutter-sm text-right tabular-nums">{money(l.rate, true)}</td>{disc && <td className="py-gutter-sm pr-gutter-sm text-right">{Number(l.discountPct) ? `${num(l.discountPct)}%` : ''}</td>}
            {taxed && <td className="py-gutter-sm pr-gutter-sm text-right tabular-nums">{money(l.taxable, true)}</td>}{taxed && <td className="py-gutter-sm pr-gutter-sm text-right tabular-nums whitespace-nowrap">{num(l.gstPct)}%</td>}<td className="py-gutter-sm text-right tabular-nums">{money(Number(l.taxable) + Number(l.tax), true)}</td></tr>))}</tbody>
      </table>
      <div className="flex flex-wrap justify-between gap-gutter-lg break-inside-avoid">
        <div className="flex flex-col gap-gutter-sm flex-1 min-w-[200px] max-w-sm"><span className="font-body text-body-sm"><span className="text-light-on-surface-variant">In words: </span>{inWords(d.total)}</span>{d.note && <span className="font-body text-body-sm"><span className="text-light-on-surface-variant">Note: </span>{d.note}</span>}</div>
        <dl className="flex flex-col gap-1 w-full sm:w-72">
          {taxed && <Sum a="Before GST" b={money(d.taxable, true)} />}
          {rates.map(([r, t]) => (d.interState ? <Sum key={r} a={`IGST ${num(r)}%`} b={money(t, true)} /> : <div key={r} className="flex flex-col gap-1"><Sum a={`CGST ${num(r / 2)}%`} b={money(t / 2, true)} /><Sum a={`SGST ${num(r / 2)}%`} b={money(t / 2, true)} /></div>))}
          {Number(d.roundOff) !== 0 && <Sum a="Rounded" b={money(d.roundOff, true)} />}
          <Sum a="Total" b={money(d.total)} strong />
          {d.status !== 'ordered' && Number(d.paid) > 0 && <Sum a={sale ? 'Received' : 'Paid'} b={money(d.paid)} />}
          {Number(d.due) > 0 && <Sum a="Left to pay" b={money(d.due)} />}
        </dl>
      </div>
      {sale && <footer className="flex flex-wrap items-end justify-between gap-gutter-lg pt-gutter-md border-t border-light-outline-variant break-inside-avoid"><span className={`${sub} whitespace-pre-line max-w-md`}>{s.terms}</span><span className="flex flex-col items-end gap-gutter-xl ml-auto"><span className={sub}>For {s.billName}</span><span className={sub}>Authorised signature</span></span></footer>}
    </article>
  );
}
