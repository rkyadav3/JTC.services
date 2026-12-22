// Type 1 resells Jaipur Technology's in-house products to their own clients (Rules R15).
// They pay Jaipur Technology the partner price and sell at their own price. Who they
// sell to stays in their private CRM; Jaipur Technology never asks.
import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { Modal } from '../components/Drawer.jsx';
import Segmented from '../components/Segmented.jsx';
import { useToast } from '../components/Toast.jsx';
import { ShowMore } from '../components/ShowMore.jsx';
import { Empty } from '../components/Work.jsx';
import { PageIntro } from '../components/B2B.jsx';
import { cancelResaleOrder, myResaleOrders, partnerCatalog, placeResaleOrder, PRICE_UNIT } from '../lib/b2b.js';
import { rupees, timeAgo } from '../lib/format.js';

export default function Resell() {
  const toast = useToast();
  const [items, setItems] = useState(null);
  const [orders, setOrders] = useState(null);
  const [error, setError] = useState('');
  const [tab, setTab] = useState('catalog');
  const [order, setOrder] = useState(null);
  const [qty, setQty] = useState(1);
  const [months, setMonths] = useState(12);
  const load = useCallback(() => Promise.all([partnerCatalog(), myResaleOrders()]).then(([c, o]) => { setItems(c); setOrders(o); }).catch((e) => setError(e.message)), []);
  useEffect(() => { load(); }, [load]);
  const monthly = order && ['per_month', 'per_user_month'].includes(order.priceUnit);
  const total = order ? order.partnerPriceRupees * qty * (monthly ? months : 1) : 0;
  async function place(e) {
    e.preventDefault();
    try { const r = await placeResaleOrder(order.id, Number(qty), monthly ? Number(months) : null); toast(`${r.ref} sent to Jaipur Technology.`); setOrder(null); setTab('orders'); load(); } catch (err) { toast(err.message, 'error'); }
  }
  async function cancel(o) {
    try { await cancelResaleOrder(o.id); toast(`${o.ref} cancelled.`); load(); } catch (e) { toast(e.message, 'error'); }
  }
  return (
    <PageShell section="Resell">
      <PageIntro eyebrow="FOR TYPE 1 PARTNERS ONLY" title="Sell Jaipur Technology's products"
        text="Bring these to your own clients at your own price. You pay Jaipur Technology the partner price shown here. Your clients stay yours: Jaipur Technology never asks who they are. Keep them in your CRM.">
        <Link to="/tools?tab=crm" className="jt-btn-secondary"><Icon name="contacts" />My CRM</Link>
      </PageIntro>
      <Segmented value={tab} onChange={setTab} options={[['catalog', 'Products'], ['orders', `My orders${orders?.length ? ` (${orders.length})` : ''}`]]} />
      <FormError error={error} />
      {tab === 'catalog' && items && (
        <ShowMore items={items} label="products">{(visible) => (
          <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-gutter-md">
            {visible.map((c) => (
              <article key={c.id} className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
                <span className="font-mono text-label-sm text-light-secondary">{c.kind.toUpperCase()} · {c.category}</span>
                <h2 className="font-title text-title-md text-light-on-surface">{c.title}</h2>
                <p className="font-body text-body-sm text-light-on-surface-variant">{c.summary}</p>
                {c.details && <p className="font-body text-body-sm text-light-on-surface-variant">{c.details}</p>}
                <dl className="grid grid-cols-2 gap-gutter-xs pt-gutter-xs border-t border-light-outline-variant">
                  <div><dt className="font-label text-label-sm text-light-on-surface-variant">You pay</dt><dd className="font-mono text-label-lg text-light-on-surface">{rupees(c.partnerPriceRupees)} <span className="font-body text-body-sm text-light-on-surface-variant">{PRICE_UNIT[c.priceUnit]}</span></dd></div>
                  {c.suggestedPriceRupees && <div><dt className="font-label text-label-sm text-light-on-surface-variant">Suggested price</dt><dd className="font-mono text-label-lg text-success">{rupees(c.suggestedPriceRupees)}</dd></div>}
                </dl>
                <button type="button" onClick={() => { setOrder(c); setQty(c.minQty); setMonths(12); }} className="jt-btn-primary self-start"><Icon name="add_shopping_cart" />Order</button>
              </article>
            ))}
          </div>
        )}</ShowMore>
      )}
      {tab === 'orders' && orders && (orders.length === 0 ? <Empty>No orders yet.</Empty> : (
        <ShowMore items={orders} label="orders">{(visible) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant jt-card px-gutter-lg">
            {visible.map((o) => (
              <li key={o.id} className="py-gutter-md flex flex-col gap-gutter-xs">
                <span className="flex flex-wrap items-center gap-gutter-xs"><span className="font-mono text-label-sm text-light-on-surface-variant">{o.ref}</span><StatusBadge status={o.status} />{o.paidAt && <StatusBadge status="paid" />}<span className="font-mono text-label-sm text-light-on-surface-variant">{timeAgo(o.createdAt)}</span></span>
                <span className="font-body text-body-md text-light-on-surface">{o.quantity} × {o.itemTitle}{o.months ? ` for ${o.months} months` : ''} · <b className="font-mono">{rupees(o.amountRupees)}</b></span>
                {o.fulfilmentNote && <span className="font-body text-body-sm text-light-on-surface-variant whitespace-pre-line">From Jaipur Technology: {o.fulfilmentNote}</span>}
                {o.status === 'placed' && <button type="button" onClick={() => cancel(o)} className="font-label text-label-sm text-light-error hover:underline self-start">Cancel</button>}
              </li>
            ))}
          </ul>
        )}</ShowMore>
      ))}
      <Modal open={!!order} title={order ? `Order ${order.title}` : ''} onClose={() => setOrder(null)}>
        {order && (
          <form onSubmit={place} className="flex flex-col gap-gutter-md">
            <div className="grid grid-cols-2 gap-gutter-md">
              <Field label={order.priceUnit === 'per_user_month' ? 'Users' : 'Quantity'} htmlFor="ro-qty"><input id="ro-qty" type="number" min={order.minQty} max="100000" value={qty} onChange={(e) => setQty(e.target.value)} className="jt-input" /></Field>
              {monthly && <Field label="Months" htmlFor="ro-m"><input id="ro-m" type="number" min="1" max="60" value={months} onChange={(e) => setMonths(e.target.value)} className="jt-input" /></Field>}
            </div>
            <p className="font-body text-body-md text-light-on-surface">You pay Jaipur Technology <b className="font-mono">{rupees(total)}</b> plus GST. Jaipur Technology confirms the order, sends payment details and delivers.</p>
            <div className="flex justify-end gap-gutter-sm">
              <button type="button" onClick={() => setOrder(null)} className="jt-btn-secondary">Cancel</button>
              <button type="submit" className="jt-btn-primary">Send Order</button>
            </div>
          </form>
        )}
      </Modal>
    </PageShell>
  );
}
