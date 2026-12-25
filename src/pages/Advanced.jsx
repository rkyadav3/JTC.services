// /advanced — the invited member's Advanced section (v0.9, Rules R21): only the offerings and bundles the
// Superadmin picked for this profile, with their own price and note. Anyone else sees a plain "not found".
import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { useToast } from '../components/Toast.jsx';
import { SectionTabs } from '../components/Division.jsx';
import { useAuth } from '../lib/auth.jsx';
import { advancedInvites, advancedOfferings, advancedRequest, BILLING_PER, priceParts, providerLabel, rupees } from '../lib/offerings.js';

function Price({ price, billing, gstPct, includesGst }) {
  if (price === null || price === undefined) return <p className="font-body text-body-md text-light-on-surface-variant">Price on request</p>;
  const g = Number(gstPct); const pp = priceParts(price, g, includesGst);
  return (
    <div className="flex flex-col gap-0.5">
      <p className="font-headline text-headline-md tabular-nums">{rupees(price)}{BILLING_PER[billing] && <span className="font-body text-body-md text-light-on-surface-variant"> {BILLING_PER[billing]}</span>}</p>
      <p className="font-body text-body-sm text-light-on-surface-variant tabular-nums">
        {g === 0 ? 'No GST' : includesGst ? `Includes ${g}% GST (${rupees(pp.gst)}). Before GST: ${rupees(pp.base)}` : `Plus ${g}% GST (${rupees(pp.gst)}). Total with GST: ${rupees(pp.total)}`}
      </p>
    </div>
  );
}

export default function Advanced() {
  const { user } = useAuth();
  const toast = useToast();
  const [list, setList] = useState(undefined);
  const [invites, setInvites] = useState([]);
  const [asking, setAsking] = useState(null);
  const [note, setNote] = useState('');
  const [err, setErr] = useState('');
  useEffect(() => {
    Promise.all([advancedOfferings(), advancedInvites()]).then(([l, i]) => { setList(l || []); setInvites(i || []); }).catch(() => setList([]));
  }, []);

  if (list === undefined) return <PageShell section="Advanced"><p className="font-body text-body-md text-light-on-surface-variant">Loading…</p></PageShell>;
  if (!list.length) {
    return (
      <PageShell section="Page not found">
        <section className="jt-section-card items-start">
          <h1 className="font-headline text-headline-md">Page not found</h1>
          <Link to="/home" className="jt-btn-secondary">Go to your sections</Link>
        </section>
      </PageShell>
    );
  }
  const byId = Object.fromEntries(list.map((o) => [o.id, o]));
  const mineIds = new Set(invites.map((i) => i.offeringId));
  const offers = list.filter((o) => mineIds.has(o.id)); // what they were invited to; bundle parts are shown inside their bundle

  async function ask(e) {
    e.preventDefault(); setErr('');
    try { await advancedRequest(asking.id, note); toast('Sent to Jaipur Technology. We will contact you.'); setAsking(null); setNote(''); }
    catch (e2) { setErr(e2.message); }
  }

  return (
    <PageShell section="Advanced">
      <SectionTabs pillar="advanced" />
      <section className="rounded-lg p-gutter-lg md:p-gutter-xl soft-card-shadow bg-light-inverse-surface text-light-inverse-on-surface flex flex-col gap-gutter-xs">
        <span className="font-mono text-label-sm text-light-inverse-primary">ADVANCED · MADE FOR YOU</span>
        <h1 className="font-headline text-headline-lg">Advanced offerings for {user?.company || user?.name}</h1>
        <p className="font-body text-body-md opacity-90 max-w-2xl">Jaipur Technology picked these for your business. Only you can see them here, with your own price.</p>
      </section>
      <div className="grid grid-cols-1 md:grid-cols-2 gap-gutter-lg">
        {offers.map((o) => {
          const inv = invites.find((i) => i.offeringId === o.id);
          const own = inv && inv.price !== null;
          return (
            <article key={o.id} className="jt-card p-gutter-lg flex flex-col gap-gutter-md">
              <div className="flex items-start justify-between gap-gutter-sm">
                <div className="flex items-start gap-gutter-sm">
                  <Icon name={o.icon} className="text-[28px] text-light-primary" />
                  <div className="flex flex-col">
                    <h2 className="font-title text-title-lg">{o.title}</h2>
                    <span className="font-label text-label-md text-light-primary">by {providerLabel(o.providerName)}</span>
                  </div>
                </div>
                {o.kind === 'bundle' && <span className="px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low font-label text-label-sm">Bundle</span>}
              </div>
              {o.body && <p className="font-body text-body-md text-light-on-surface-variant">{o.body}</p>}
              {o.kind === 'bundle' && (
                <ul className="flex flex-col gap-1">
                  {o.items.map((id) => byId[id]).filter(Boolean).map((x) => <li key={x.id} className="flex items-center gap-gutter-xs font-body text-body-md"><Icon name={x.icon} className="text-[18px] text-light-on-surface-variant" />{x.title}</li>)}
                </ul>
              )}
              {inv?.note && <p className="rounded bg-light-surface-container-low p-gutter-sm font-body text-body-md">“{inv.note}”</p>}
              <Price price={own ? inv.price : o.price} billing={own ? (inv.billing || o.billing) : o.billing} gstPct={own ? (inv.gstPct ?? o.gstPct) : o.gstPct} includesGst={own ? (inv.includesGst ?? o.includesGst) : o.includesGst} />
              {own && <span className="font-label text-label-sm text-success">Your own price</span>}
              <button type="button" onClick={() => setAsking(o)} className="jt-btn-primary self-start"><Icon name="chat" />Ask About It</button>
              {asking?.id === o.id && (
                <form onSubmit={ask} className="flex flex-col gap-gutter-sm">
                  <Field label="What would you like to know or start?" htmlFor={`aq-${o.id}`}><textarea id={`aq-${o.id}`} rows={3} maxLength={1000} value={note} onChange={(e) => setNote(e.target.value)} className="jt-input" /></Field>
                  <FormError error={err} />
                  <div className="flex gap-gutter-sm justify-end">
                    <button type="button" onClick={() => setAsking(null)} className="jt-btn-secondary">Cancel</button>
                    <button type="submit" className="jt-btn-primary">Send</button>
                  </div>
                </form>
              )}
            </article>
          );
        })}
      </div>
    </PageShell>
  );
}
