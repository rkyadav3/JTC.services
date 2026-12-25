// /offerings-list — every offering as a card, with who provides it (v0.10, Rules R22.4; was a one-line list in v0.9).
// A business sees only the offerings and the prices set for its own kind of business. The price on a card comes from
// the plans the database lets this account read ("own kind or team"), so no member ever sees another kind's price.
// The team picks a kind of business and sees that kind's cards, without prices (those are on the Price List).
import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import Segmented from '../components/Segmented.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { FormError } from '../components/Field.jsx';
import { audienceName } from '../components/OfferingPrices.jsx';
import { TONE } from '../components/Division.jsx';
import { getCatalog } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';
import { isTeam } from '../lib/platform.js';
import { allPlans, AUDIENCES, AUDIENCE_SHORT, BILLING_PER, canOpen, PILLARS, providerLabel, rupees } from '../lib/offerings.js';

const SECTION = Object.fromEntries(PILLARS);
const ALSO = [
  ['/marketplace', 'storefront', 'Marketplace', 'Buy from vendors and The Pines'],
  ['/welcome?edit=1', 'apartment', 'Company profile', 'Your organization details'],
  ['/tools', 'construction', 'Free business tools', 'Calculators and templates'],
  ['/support', 'support_agent', 'Support', 'Jaipur Technology and The Pines Services'],
];

export function OfferingCard({ it, plan, i = 0 }) {
  const t = TONE[it.pillar] || TONE.grow;
  const per = plan && BILLING_PER[plan.billing];
  return (
    <Link to={`/${it.pillar}/offerings/${it.key}`} style={{ animationDelay: `${Math.min(i, 8) * 30}ms` }}
      className={`jt-card rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col justify-between gap-gutter-md transition-[transform,border-color] duration-state-change hover:-translate-y-0.5 animate-fade-up ${t.hoverBorder}`}>
      <div className="flex flex-col gap-gutter-xs">
        <div className="flex items-center justify-between gap-gutter-sm">
          <span className={`w-10 h-10 rounded-lg bg-light-surface-container-low flex items-center justify-center ${t.text}`}><Icon name={it.icon} className="text-[22px]" /></span>
          <span className={`font-mono text-label-sm uppercase ${t.text}`}>{SECTION[it.pillar]}</span>
        </div>
        <h3 className="font-title text-title-md text-light-on-surface">{it.title}</h3>
        <p className="font-label text-label-sm text-light-on-surface-variant">by {providerLabel(it.providerName)}</p>
        {it.body && <p className="font-body text-body-sm text-light-on-surface-variant text-pretty line-clamp-3">{it.body}</p>}
      </div>
      <div className="flex items-end justify-between gap-gutter-sm">
        {plan ? (
          <span className="font-title text-title-md text-light-on-surface tabular-nums">
            <span className="font-body text-body-sm text-light-on-surface-variant">from </span>{rupees(plan.price)}{per && <span className="font-body text-body-sm text-light-on-surface-variant"> {per}</span>}
          </span>
        ) : <span />}
        <span className={`inline-flex items-center gap-1 font-label text-label-md ${t.text}`}>View<Icon name="arrow_forward" className="text-[18px]" /></span>
      </div>
    </Link>
  );
}

export default function OfferingsList() {
  const { user } = useAuth();
  const team = isTeam(user);
  const [items, setItems] = useState(null);
  const [plans, setPlans] = useState([]);
  const [kind, setKind] = useState('client');
  const [section, setSection] = useState('all');
  const [q, setQ] = useState('');
  const [error, setError] = useState('');
  useEffect(() => {
    const open = PILLARS.map(([v]) => v).filter((v) => team || canOpen(user, v));
    Promise.all(open.map((v) => getCatalog(v).then((rows) => rows.map((r) => ({ ...r, pillar: r.pillar || v })))))
      .then((lists) => setItems(lists.flat()))
      .catch((e) => { setError(e.message); setItems([]); });
    // Members only: the lowest active price set for their own kind (the database returns no other kind's plans)
    if (!team) allPlans().then((p) => setPlans(p || [])).catch(() => setPlans([]));
  }, [team, user]);
  const audience = user?.access?.audience || 'client';
  const cheapest = useMemo(() => {
    const m = {};
    plans.filter((p) => p.active !== false && p.audience === audience).forEach((p) => { if (!m[p.itemId] || p.price < m[p.itemId].price) m[p.itemId] = p; });
    return m;
  }, [plans, audience]);
  const shown = useMemo(() => {
    const s = q.trim().toLowerCase();
    return (items || []).filter((it) => (!team || (it.audiences || []).includes(kind))
      && (section === 'all' || it.pillar === section)
      && (!s || `${it.title} ${it.body} ${providerLabel(it.providerName)}`.toLowerCase().includes(s)));
  }, [items, team, kind, section, q]);
  const sections = useMemo(() => PILLARS.filter(([v]) => (items || []).some((it) => it.pillar === v)), [items]);

  return (
    <PageShell section="All Offerings">
      <header className="flex flex-col gap-gutter-xs max-w-3xl">
        <span className="font-mono text-label-sm text-light-primary">ALL OFFERINGS</span>
        <h1 className="font-display text-headline-lg text-light-on-surface">{team ? 'Offerings for each kind of business' : `Offerings for ${audienceName(audience).toLowerCase()}`}</h1>
        <p className="font-body text-body-md text-light-on-surface-variant">
          {team ? 'Pick a kind of business to see the cards its members see. Prices for each kind are on the Price List.'
            : 'Every offering for your business, with who provides it: Jaipur Technology or a named vendor. Tap a card for its full page and plans.'}
        </p>
      </header>
      <div className="flex flex-wrap items-center gap-gutter-sm">
        {team && <Segmented value={kind} onChange={setKind} options={AUDIENCES.map(([v]) => [v, AUDIENCE_SHORT[v]])} />}
        {sections.length > 1 && <Segmented value={section} onChange={setSection} options={[['all', 'All sections'], ...sections]} />}
        <label htmlFor="ol-q" className="sr-only">Search offerings</label>
        <input id="ol-q" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search offerings or providers" className="jt-input w-72" />
      </div>
      <FormError error={error} />
      {items === null && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
      {items && (shown.length === 0
        ? <p className="font-body text-body-md text-light-on-surface-variant">{q ? 'No offerings match your search.' : team ? 'No offerings for this kind of business yet.' : 'No offerings for your business yet.'}</p>
        : (
          <section aria-label="Offerings" className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-gutter-md items-stretch">
            {shown.map((it, i) => <OfferingCard key={`${it.pillar}-${it.key}`} it={it} plan={team ? null : cheapest[it.id]} i={i} />)}
          </section>
        ))}
      {items && !team && (
        <section aria-label="Also in your account" className="grid grid-cols-2 lg:grid-cols-4 gap-gutter-md">
          {ALSO.map(([to, icon, label, text]) => (
            <Link key={to} to={to} className="jt-card p-gutter-md flex items-start gap-gutter-sm hover:-translate-y-0.5 transition-transform duration-state-change">
              <Icon name={icon} className="text-[22px] text-light-primary shrink-0" />
              <span className="flex flex-col"><span className="font-label text-label-md text-light-on-surface">{label}</span><span className="font-body text-body-sm text-light-on-surface-variant">{text}</span></span>
            </Link>
          ))}
        </section>
      )}
    </PageShell>
  );
}
