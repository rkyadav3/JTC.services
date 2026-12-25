// /pricing — the price list (MRP) of offerings (v0.9, Rules R19).
// A business sees the plans and prices for its own kind of business, section by section.
// The team sees every kind side by side, which is the list of what each kind is given.
import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import Segmented from '../components/Segmented.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { FormError } from '../components/Field.jsx';
import { PriceLines, audienceName } from '../components/OfferingPrices.jsx';
import { getCatalog } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';
import { isTeam } from '../lib/platform.js';
import { allPlans, AUDIENCES, AUDIENCE_SHORT, BILLING_PER, canOpen, PILLARS, providerLabel, rupees } from '../lib/offerings.js';

const short = (p) => `${p.planName} (by ${providerLabel(p.providerName)}): ${rupees(p.price)}${BILLING_PER[p.billing] ? ` ${BILLING_PER[p.billing]}` : ''}${p.gstPct === 0 ? ', no GST' : p.includesGst ? ` incl. ${p.gstPct}% GST` : ` + ${p.gstPct}% GST`}`;

export default function PriceList() {
  const { user } = useAuth();
  const team = isTeam(user);
  const open = PILLARS.filter(([v]) => canOpen(user, v));
  const [pillar, setPillar] = useState(open[0]?.[0] || 'run');
  const [items, setItems] = useState(null);
  const [plans, setPlans] = useState(undefined);
  const [error, setError] = useState('');
  const [onlyPriced, setOnlyPriced] = useState(false);

  useEffect(() => { allPlans().then(setPlans).catch((e) => { setError(e.message); setPlans([]); }); }, []);
  useEffect(() => { setItems(null); getCatalog(pillar).then(setItems).catch((e) => { setError(e.message); setItems([]); }); }, [pillar]);

  const byItem = useMemo(() => {
    const m = {};
    for (const p of plans || []) (m[p.itemId] ||= []).push(p);
    return m;
  }, [plans]);
  const shown = (items || []).filter((it) => !onlyPriced || byItem[it.id]?.length);

  return (
    <PageShell section="Price List">
      <header className="flex flex-col gap-gutter-xs max-w-3xl">
        <span className="font-mono text-label-sm text-light-primary">PRICE LIST · MRP</span>
        <h1 className="font-display text-headline-lg md:text-display-sm text-light-on-surface">{team ? 'What each kind of business is given' : 'Your plans and prices'}</h1>
        <p className="font-body text-body-md text-light-on-surface-variant">
          {team ? 'Every offering with its plan, price, billing and GST for clients, engineers, SIs, companies and vendors. Each business sees only its own column. Prices are set in Operations Center → Offerings → Prices.'
            : `Prices for ${audienceName(user?.access?.audience || 'client').toLowerCase()}, shown with GST spelled out. Where no price is set yet, send an enquiry and Jaipur Technology will quote you.`}
        </p>
      </header>
      <FormError error={error} />
      {plans === null && <p className="jt-card p-gutter-lg font-body text-body-md text-light-on-surface-variant">The price list opens here soon, once Jaipur Technology finishes its next update.</p>}

      {plans !== null && (
        <section className="jt-section-card">
          <div className="flex flex-wrap items-center justify-between gap-gutter-md">
            <Segmented value={pillar} onChange={setPillar} options={team ? PILLARS : open} />
            <label className="inline-flex items-center gap-gutter-xs font-body text-body-sm"><input type="checkbox" className="rounded" checked={onlyPriced} onChange={(e) => setOnlyPriced(e.target.checked)} />Only offerings with a price</label>
          </div>
          {(items === null || plans === undefined) && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
          {items && plans && shown.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">No offerings to show here.</p>}

          {items && plans && shown.length > 0 && team && (
            <div className="overflow-x-auto -mx-gutter-md px-gutter-md">
              <table className="w-full min-w-[900px] text-left border-collapse">
                <thead>
                  <tr className="border-b border-light-outline-variant">
                    <th scope="col" className="py-gutter-sm pr-gutter-md font-label text-label-md text-light-on-surface-variant">Offering</th>
                    {AUDIENCES.map(([v]) => <th key={v} scope="col" className="py-gutter-sm pr-gutter-md font-label text-label-md text-light-on-surface-variant">{AUDIENCE_SHORT[v]}</th>)}
                  </tr>
                </thead>
                <tbody>
                  {shown.map((it) => (
                    <tr key={it.id} className="border-b border-light-outline-variant align-top">
                      <th scope="row" className="py-gutter-sm pr-gutter-md font-body text-body-md text-light-on-surface font-normal">
                        <Link to={`/${it.pillar}/offerings/${it.key}`} className="hover:text-light-primary">{it.title}</Link>
                      </th>
                      {AUDIENCES.map(([v]) => {
                        const ps = (byItem[it.id] || []).filter((p) => p.audience === v);
                        const hidden = !(it.audiences || []).includes(v);
                        return (
                          <td key={v} className="py-gutter-sm pr-gutter-md font-body text-body-sm text-light-on-surface-variant">
                            {hidden ? <span className="italic">Not shown to them</span>
                              : ps.length === 0 ? 'Price not set yet'
                                : ps.map((p) => <p key={p.id} className={`tabular-nums text-light-on-surface ${p.active ? '' : 'line-through opacity-60'}`}>{short(p)}</p>)}
                          </td>
                        );
                      })}
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}

          {items && plans && shown.length > 0 && !team && (
            <ul className="flex flex-col divide-y divide-light-outline-variant">
              {shown.map((it) => {
                const ps = byItem[it.id] || [];
                return (
                  <li key={it.id} className="py-gutter-md flex flex-col md:flex-row md:items-start justify-between gap-gutter-md">
                    <div className="flex items-start gap-gutter-sm min-w-0 md:w-1/3">
                      <Icon name={it.icon} className="text-[22px] text-light-primary mt-0.5 shrink-0" />
                      <div className="flex flex-col"><Link to={`/${it.pillar}/offerings/${it.key}`} className="font-title text-title-md text-light-on-surface hover:text-light-primary">{it.title}</Link><span className="font-body text-body-sm text-light-on-surface-variant">by {providerLabel(it.providerName)}</span></div>
                    </div>
                    <div className="flex-1 flex flex-col gap-gutter-sm">
                      {ps.length === 0
                        ? <p className="font-body text-body-md text-light-on-surface-variant">Price not set yet. <Link to={`/${it.pillar}/offerings/${it.key}#enquire`} className="text-light-primary underline">Ask for a quote</Link></p>
                        : ps.map((p) => <div key={p.id} className="flex flex-col"><span className="font-label text-label-lg text-light-on-surface">{p.planName} <span className="font-body text-body-sm text-light-primary">by {providerLabel(p.providerName)}</span></span><PriceLines plan={p} big={false} /></div>)}
                    </div>
                  </li>
                );
              })}
            </ul>
          )}
        </section>
      )}
    </PageShell>
  );
}
