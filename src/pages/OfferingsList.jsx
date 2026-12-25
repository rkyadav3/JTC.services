// /offerings-list — a compact list of every offering, one line each with who provides it (v0.9, Rules R19.4).
// A business sees its own list. The team sees one column per kind of business, like Vikram Sir's feature sheet.
import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { FormError } from '../components/Field.jsx';
import { audienceName } from '../components/OfferingPrices.jsx';
import { getCatalog } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';
import { isTeam } from '../lib/platform.js';
import { AUDIENCES, canOpen, PILLARS, providerLabel } from '../lib/offerings.js';

const SECTION = Object.fromEntries(PILLARS);
const ALSO = [
  ['/marketplace', 'storefront', 'Buy from vendors and The Pines in the Marketplace'],
  ['/welcome?edit=1', 'apartment', 'Organization details (company profile)'],
  ['/tools', 'construction', 'Free business tools'],
  ['/support', 'support_agent', 'Support from Jaipur Technology and The Pines Services'],
  ['/profile', 'settings', 'Settings'],
];

function Line({ it }) {
  return (
    <li>
      <Link to={`/${it.pillar}/offerings/${it.key}`} className="flex items-start gap-gutter-sm py-1.5 rounded hover:bg-light-surface-container-low px-gutter-xs -mx-gutter-xs">
        <Icon name={it.icon} className="text-[20px] text-light-on-surface-variant mt-0.5 shrink-0" />
        <span className="flex flex-col min-w-0">
          <span className="font-body text-body-md text-light-on-surface">{it.title}</span>
          <span className="font-body text-body-sm text-light-on-surface-variant">by {providerLabel(it.providerName)} · {SECTION[it.pillar]}</span>
        </span>
      </Link>
    </li>
  );
}

export default function OfferingsList() {
  const { user } = useAuth();
  const team = isTeam(user);
  const [items, setItems] = useState(null);
  const [error, setError] = useState('');
  useEffect(() => {
    const open = PILLARS.map(([v]) => v).filter((v) => team || canOpen(user, v));
    Promise.all(open.map((v) => getCatalog(v).then((rows) => rows.map((r) => ({ ...r, pillar: r.pillar || v })))))
      .then((lists) => setItems(lists.flat()))
      .catch((e) => { setError(e.message); setItems([]); });
  }, [team, user]);
  const columns = useMemo(() => AUDIENCES.map(([v, l]) => [v, l, (items || []).filter((it) => (it.audiences || []).includes(v))]), [items]);

  return (
    <PageShell section="All Offerings">
      <header className="flex flex-col gap-gutter-xs max-w-3xl">
        <span className="font-mono text-label-sm text-light-primary">ALL OFFERINGS</span>
        <h1 className="font-display text-headline-lg text-light-on-surface">{team ? 'Offerings for each kind of business' : `Offerings for ${audienceName(user?.access?.audience || 'client').toLowerCase()}`}</h1>
        <p className="font-body text-body-md text-light-on-surface-variant">Every offering on one page, with who provides it: Jaipur Technology or a named vendor. Tap one to see its full page and price.</p>
      </header>
      <FormError error={error} />
      {items === null && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}

      {items && !team && (
        <div className="grid grid-cols-1 lg:grid-cols-3 gap-gutter-lg items-start">
          <section className="jt-card p-gutter-lg lg:col-span-2">
            {items.length === 0 ? <p className="font-body text-body-md text-light-on-surface-variant">No offerings for your business yet.</p>
              : <ul className="grid grid-cols-1 md:grid-cols-2 gap-x-gutter-lg">{items.map((it) => <Line key={`${it.pillar}-${it.key}`} it={it} />)}</ul>}
          </section>
          <section className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
            <h2 className="font-title text-title-md text-light-on-surface">Also in your account</h2>
            <ul>
              {ALSO.map(([to, icon, label]) => (
                <li key={to}><Link to={to} className="flex items-center gap-gutter-sm py-1.5 font-body text-body-md text-light-on-surface hover:text-light-primary"><Icon name={icon} className="text-[20px] text-light-on-surface-variant" />{label}</Link></li>
              ))}
            </ul>
          </section>
        </div>
      )}

      {items && team && (
        <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-gutter-lg items-start">
          {columns.map(([v, l, list]) => (
            <section key={v} aria-label={`Offerings for ${l}`} className="jt-card p-gutter-lg">
              <h2 className="font-title text-title-md text-light-on-surface mb-gutter-xs">{l} <span className="font-body text-body-sm text-light-on-surface-variant">({list.length})</span></h2>
              <ul>{list.map((it) => <Line key={`${it.pillar}-${it.key}`} it={it} />)}</ul>
            </section>
          ))}
        </div>
      )}
    </PageShell>
  );
}
