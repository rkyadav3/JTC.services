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
          <dt className="text-light-on-surface-variant">Order number</dt><dd className="font-mono tabular-nums text-light-on-surface">{order.orderNo}</dd>
          <dt className="text-light-on-surface-variant">Date</dt><dd className="text-light-on-surface">{formatDate(order.date)}</dd>
        </dl>
      </div>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
        <div className="flex flex-col gap-1">
          <span className="font-label text-label-sm text-light-on-surface-variant">Bought by</span>
          <span className="font-body text-body-md text-light-on-surface">{order.buyer?.name}</span>
          {order.buyer?.company && <span className="font-body text-body-sm text-light-on-surface-variant">{order.buyer.company}</span>}
          {order.buyer?.email && <span className="font-body text-body-sm text-light-on-surface-variant break-all">{order.buyer.email}</span>}
        </div>
        <div className="flex flex-col gap-1">
          <span className="font-label text-label-sm text-light-on-surface-variant">Item</span>
          <span className="font-body text-body-md text-light-on-surface">{order.item}</span>
          <span className="font-body text-body-sm text-light-on-surface-variant">
            {[order.planName && `Plan: ${order.planName}`, `Quantity: ${order.quantity || 1}`, order.months && `Rental period: ${order.months} month${order.months > 1 ? 's' : ''}`].filter(Boolean).join(' · ')}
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
      <p className="font-body text-body-sm text-light-on-surface-variant">This is an order summary, not a tax invoice. Nothing was charged.</p>
      {printable && <button type="button" onClick={() => window.print()} className="jt-btn-secondary self-start print:hidden"><Icon name="print" />Print or Save as PDF</button>}
    </section>
  );
}
