// Order summary (v0.14.2, Rules R27): the breakdown in the confirm window, and the summary of a confirmed order that the
// member opens again, prints or saves as PDF. The team sees the same one. Buying is free for now, so ₹0 is charged.
// It is an order summary, not a tax invoice, and it never names who supplies the offering.
import Icon from './Icon.jsx';
import { BILLING_PER, rupees } from '../lib/offerings.js';
import { formatDate } from '../lib/format.js';

const PER = { monthly: 'month', quarterly: 'quarter', half_yearly: 'half-year', yearly: 'year' };
function Row({ label, value, strong, tone }) {
  return (
    <div className={`flex items-baseline justify-between gap-gutter-md py-1.5 ${strong ? 'border-t border-light-outline-variant pt-gutter-sm mt-1' : ''}`}>
      <dt className={`font-body ${strong ? 'text-body-md font-semibold text-light-on-surface' : 'text-body-sm text-light-on-surface-variant'}`}>{label}</dt>
      <dd className={`font-mono tabular-nums text-right ${strong ? 'text-title-md text-light-on-surface' : tone || 'text-body-sm text-light-on-surface'}`}>{value}</dd>
    </div>
  );
}

// What it costs, line by line, and what is charged today
export function PriceBreakdown({ b, kind, quantity, months }) {
  if (!b) return null;
  if (!b.priceSet) {
    return (
      <dl className="flex flex-col">
        <Row label="Price" value="Not set yet" />
        <Row label="You pay today" value="₹0" strong />
        <p className="font-body text-body-sm text-light-on-surface-variant pt-gutter-xs">Jaipur Technology has not set a price for this yet. It is free for now, so nothing is charged.</p>
      </dl>
    );
  }
  const per = PER[b.billing];
  const unit = `${rupees(b.unitBase)}${per ? ` per ${per}` : ''}`;
  const times = [quantity > 1 ? `× ${quantity}` : '', kind === 'rent' && per && b.periods > 1 ? `× ${b.periods} ${per}s` : ''].filter(Boolean).join(' ');
  return (
    <dl className="flex flex-col">
      <Row label={`Price${b.planName ? ` (${b.planName})` : ''}: ${unit}${times ? ` ${times}` : ''}`} value={rupees(b.price)} />
      {b.perUser != null && <Row label={`Users: ${b.users}${b.includedUsers ? `, ${b.includedUsers} included` : ''}${b.extraUsers ? `; ${b.extraUsers} more at ${rupees(b.perUser)}${per ? ` per ${per}` : ''}` : ''}`} value={b.extraUsers ? `+ ${rupees(b.extraUsers * b.perUser)}${per ? `/${per}` : ''}` : 'Included'} />}
      {b.perGb != null && <Row label={`Data: ${b.dataGb} GB${b.includedGb ? `, ${b.includedGb} GB included` : ''}${b.extraGb ? `; ${b.extraGb} GB more at ${rupees(b.perGb)}${per ? ` per ${per}` : ''}` : ''}`} value={b.extraGb ? `+ ${rupees(b.extraGb * b.perGb)}${per ? `/${per}` : ''}` : 'Included'} />}
      {(b.perUser != null || b.perGb != null) && <p className="font-body text-body-sm text-light-on-surface-variant">The price above already counts the extra users and data{b.includesGst ? '' : ', before GST'}.</p>}
      {Number(b.setupFee) > 0 && <Row label="One-time setup" value={rupees(b.setupFee)} />}
      <Row label={`GST at ${Number(b.gstPct)}%`} value={rupees(b.gst)} />
      <Row label={kind === 'buy' && per ? `Total for the first ${per}` : kind === 'rent' && months ? `Total for ${months} month${months > 1 ? 's' : ''}` : 'Total'} value={rupees(b.total)} />
      <Row label="Free for now" value={`− ${rupees(b.total)}`} tone="text-body-sm text-success" />
      <Row label="You pay today" value="₹0" strong />
      {kind === 'buy' && per && <p className="font-body text-body-sm text-light-on-surface-variant pt-gutter-xs">The listed price is {rupees(b.unitBase)} {BILLING_PER[b.billing] || ''} plus GST. Nothing is charged while it is free.</p>}
    </dl>
  );
}

// The summary of a confirmed order
export function OrderSummary({ order, title = 'Order summary', printable = false }) {
  if (!order) return null;
  const kindLabel = order.kind === 'rent' ? 'Rent' : 'Purchase';
  return (
    <section aria-label={title} className="jt-print-area rounded-lg border border-light-outline-variant bg-light-surface-container-lowest p-gutter-lg flex flex-col gap-gutter-md">
      <div className="flex flex-wrap items-start justify-between gap-gutter-md">
        <div className="flex flex-col gap-1">
          <h2 className="font-title text-title-lg text-light-on-surface">{title}</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Jaipur Technology · {kindLabel}</p>
        </div>
        <dl className="grid grid-cols-[auto,auto] gap-x-gutter-md gap-y-1 font-body text-body-sm">
          {order.starter ? <><dt className="text-light-on-surface-variant">Added as</dt><dd className="text-light-on-surface">Starter app</dd></>
            : <><dt className="text-light-on-surface-variant">Order number</dt><dd className="font-mono tabular-nums text-light-on-surface">{order.orderNo}</dd></>}
          <dt className="text-light-on-surface-variant">Date</dt><dd className="text-light-on-surface">{formatDate(order.date)}</dd>
          {order.cart?.ref && <><dt className="text-light-on-surface-variant">Cart order</dt><dd className="font-mono tabular-nums text-light-on-surface">{order.cart.ref} ({order.cart.position} of {order.cart.count})</dd></>}
        </dl>
      </div>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
        <div className="flex flex-col gap-1">
          <span className="font-label text-label-sm text-light-on-surface-variant">{order.starter ? 'For' : 'Bought by'}</span>
          <span className="font-body text-body-md text-light-on-surface">{order.buyer?.name}</span>
          {order.buyer?.company && <span className="font-body text-body-sm text-light-on-surface-variant">{order.buyer.company}</span>}
          {order.buyer?.email && <span className="font-body text-body-sm text-light-on-surface-variant break-all">{order.buyer.email}</span>}
        </div>
        <div className="flex flex-col gap-1">
          <span className="font-label text-label-sm text-light-on-surface-variant">Item</span>
          <span className="font-body text-body-md text-light-on-surface">{order.item}</span>
          <span className="font-body text-body-sm text-light-on-surface-variant">
            {[order.planName && `Plan: ${order.planName}`, `Quantity: ${order.quantity || 1}`, order.months && `Rental period: ${order.months} month${order.months > 1 ? 's' : ''}`, order.users && `Users: ${order.users}`, order.dataGb != null && order.perGb != null && `Data: ${order.dataGb} GB`].filter(Boolean).join(' · ')}
          </span>
        </div>
      </div>
      {order.includes?.length > 0 && (
        <div className="flex flex-col gap-1">
          <span className="font-label text-label-sm text-light-on-surface-variant">Included</span>
          <ul className="grid grid-cols-1 sm:grid-cols-2 gap-x-gutter-md gap-y-1">{order.includes.map((x) => <li key={x} className="flex items-start gap-gutter-xs font-body text-body-sm"><Icon name="check" className="text-[18px] text-success shrink-0" />{x}</li>)}</ul>
        </div>
      )}
      <PriceBreakdown b={order} kind={order.kind} quantity={order.quantity} months={order.months} />
      {order.starter && <p className="font-body text-body-sm text-light-on-surface-variant">Jaipur Technology added this to your account when it was approved, so your dashboard starts with something useful.</p>}
      <p className="font-body text-body-sm text-light-on-surface-variant">This is an order summary, not a tax invoice. Nothing was charged.</p>
      {printable && <button type="button" onClick={() => window.print()} className="jt-btn-secondary self-start print:hidden"><Icon name="print" />Print or Save as PDF</button>}
    </section>
  );
}

// The combined summary of a cart order (v0.16, R30.4): every item with its own order number, and the totals
export function CartOrderSummary({ o }) {
  if (!o) return null;
  const t = o.totals || {};
  return (
    <section aria-label="Cart order summary" className="jt-print-area rounded-lg border border-light-outline-variant bg-light-surface-container-lowest p-gutter-lg flex flex-col gap-gutter-md">
      <div className="flex flex-wrap items-start justify-between gap-gutter-md">
        <div className="flex flex-col gap-1">
          <h2 className="font-title text-title-lg text-light-on-surface">Cart order summary</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Jaipur Technology · {o.items.length} item{o.items.length > 1 ? 's' : ''}</p>
        </div>
        <dl className="grid grid-cols-[auto,auto] gap-x-gutter-md gap-y-1 font-body text-body-sm">
          <dt className="text-light-on-surface-variant">Cart order</dt><dd className="font-mono tabular-nums text-light-on-surface">{o.ref}</dd>
          <dt className="text-light-on-surface-variant">Date</dt><dd className="text-light-on-surface">{formatDate(o.date)}</dd>
        </dl>
      </div>
      <div className="flex flex-col gap-1">
        <span className="font-label text-label-sm text-light-on-surface-variant">Bought by</span>
        <span className="font-body text-body-md text-light-on-surface">{o.buyer?.name}</span>
        {o.buyer?.company && <span className="font-body text-body-sm text-light-on-surface-variant">{o.buyer.company}</span>}
        {o.buyer?.email && <span className="font-body text-body-sm text-light-on-surface-variant break-all">{o.buyer.email}</span>}
      </div>
      <div className="overflow-x-auto">
        <table className="w-full font-body text-body-sm">
          <thead><tr className="text-left text-light-on-surface-variant border-b border-light-outline-variant"><th className="py-1.5 pr-gutter-sm font-normal">Item</th><th className="py-1.5 pr-gutter-sm font-normal">Order</th><th className="py-1.5 text-right font-normal">Total</th></tr></thead>
          <tbody>{o.items.map((i) => (
            <tr key={i.orderNo} className="border-b border-light-outline-variant align-top">
              <td className="py-gutter-xs pr-gutter-sm"><span className="block text-light-on-surface">{i.item}</span><span className="block text-light-on-surface-variant">{[i.kind === 'rent' ? 'Rent' : 'Buy', i.planName && `Plan: ${i.planName}`, `Qty ${i.quantity || 1}`, i.months && `${i.months} month${i.months > 1 ? 's' : ''}`, i.perUser != null && `${i.users} users`, i.perGb != null && `${i.dataGb} GB`].filter(Boolean).join(' · ')}</span></td>
              <td className="py-gutter-xs pr-gutter-sm font-mono tabular-nums whitespace-nowrap">{i.orderNo}</td>
              <td className="py-gutter-xs text-right font-mono tabular-nums whitespace-nowrap">{i.priceSet ? rupees(i.total) : 'Not set'}</td>
            </tr>
          ))}</tbody>
        </table>
      </div>
      <dl className="flex flex-col">
        {t.priced > 0 && <><Row label="Price" value={rupees(t.price)} /><Row label="GST" value={rupees(t.gst)} /><Row label="Total" value={rupees(t.total)} /><Row label="Free for now" value={`− ${rupees(t.total)}`} tone="text-body-sm text-success" /></>}
        <Row label="You pay today" value="₹0" strong />
      </dl>
      <p className="font-body text-body-sm text-light-on-surface-variant">This is an order summary, not a tax invoice. Nothing was charged. Each item also has its own order summary.</p>
      <button type="button" onClick={() => window.print()} className="jt-btn-secondary self-start print:hidden"><Icon name="print" />Print or Save as PDF</button>
    </section>
  );
}
