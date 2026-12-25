// /grow|run|visibility|finance/offerings/:key — the full page of one offering (Rules R17.3).
// Its text comes from the Superadmin's Offerings screen. The database only returns it if this business may see it.
import { useMemo, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PortalHeaderBase } from '../components/PortalHeader.jsx';
import { CapitalEnquiry, OfferingCards, OfferingEnquiryForm, TONE, useCatalog } from '../components/Division.jsx';
export { OfferingCards };
import { DIVISIONS } from '../data/divisions.js';
import { SECTION_GROUPS, providerLabel } from '../lib/offerings.js';
import { OfferingPrices } from '../components/OfferingPrices.jsx';

// For offerings the Superadmin has not written a full page for yet
const DEFAULT_STEPS = [
  'Tell Jaipur Technology what you need, using the form on this page',
  'We study it and send you a clear proposal with scope, price and timeline',
  'Jaipur Technology or a checked partner in the group delivers it, with a quality check',
  'You get support and updates in your account',
];

export default function OfferingPage({ pillar }) {
  const { key } = useParams();
  const d = DIVISIONS[pillar];
  const t = TONE[pillar];
  const { items, error } = useCatalog(pillar);
  const item = items?.find((i) => i.key === key);
  const [selected, setSelected] = useState('');
  const group = Object.fromEntries(SECTION_GROUPS[pillar])[item?.group];
  const more = useMemo(() => (items || []).filter((i) => i.key !== key && i.group === item?.group).slice(0, 3), [items, key, item]);
  const det = item?.details || {};
  const steps = det.steps?.length ? det.steps : DEFAULT_STEPS;

  return (
    <div className="min-h-screen flex flex-col">
      <PortalHeaderBase back={{ to: `/${pillar}`, label: `Back to ${d.section}` }} section={item ? `${d.section} · ${item.title}` : d.section} />
      <main className="flex-1 max-w-6xl w-full mx-auto px-gutter-md md:px-page-margin py-gutter-xl md:py-section flex flex-col gap-gutter-xl">
        {error && <p className="text-light-error font-body text-body-md">{error}</p>}
        {items === null && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
        {items && !item && (
          <section className="jt-section-card items-start">
            <Icon name="search_off" className="text-[32px] text-light-on-surface-variant" />
            <h1 className="font-headline text-headline-md">This offering is not available for your business</h1>
            <p className="font-body text-body-md text-light-on-surface-variant">It may have been switched off, or it is meant for another kind of business.</p>
            <Link to={`/${pillar}`} className="jt-btn-primary">See {d.section} offerings</Link>
          </section>
        )}
        {item && (
          <>
            <section className={`${t.hero} rounded-lg p-gutter-lg md:p-section soft-card-shadow flex flex-col md:flex-row md:items-center justify-between gap-gutter-lg animate-fade-up`}>
              <div className="flex flex-col gap-gutter-sm max-w-3xl">
                <span className={`font-mono text-label-sm ${t.soft}`}>{d.section.toUpperCase()}{group ? ` · ${group.toUpperCase()}` : ''}{item.tag ? ` · ${item.tag}` : ''}</span>
                <h1 className="font-display text-display-lg-mobile md:text-display-lg">{item.title}</h1>
                <p className="font-title text-title-lg opacity-95 text-pretty">{item.body}</p>
                <p className="font-label text-label-lg"><Icon name={item.providerName ? 'storefront' : 'verified'} className="text-[18px] align-[-3px] mr-1" />Offered by {providerLabel(item.providerName)}</p>
                <div className="flex flex-wrap gap-gutter-sm pt-gutter-xs">
                  <a href="#enquire" className="jt-btn-secondary !bg-white !text-light-on-surface">Enquire Now</a>
                </div>
              </div>
              <span className="w-24 h-24 md:w-32 md:h-32 rounded-full bg-white/15 flex items-center justify-center shrink-0"><Icon name={item.icon} className="text-[56px] md:text-[72px]" /></span>
            </section>

            {det.intro && (
              <section className="jt-section-card">
                <h2 className="font-headline text-headline-md text-light-on-surface">How it helps your business</h2>
                <p className="font-body text-body-lg text-light-on-surface-variant whitespace-pre-line max-w-3xl">{det.intro}</p>
              </section>
            )}

            <section className="jt-section-card">
              <h2 className="font-headline text-headline-md text-light-on-surface">How it runs</h2>
              <ol className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-gutter-md">
                {steps.map((s, i) => (
                  <li key={i} className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-sm">
                    <span className={`w-9 h-9 rounded-full ${t.bg} text-white font-label text-label-lg flex items-center justify-center`}>{i + 1}</span>
                    <span className="font-body text-body-md text-light-on-surface">{s}</span>
                  </li>
                ))}
              </ol>
            </section>

            {det.benefits?.length > 0 && (
              <section className="jt-section-card">
                <h2 className="font-headline text-headline-md text-light-on-surface">What you get</h2>
                <ul className="grid grid-cols-1 md:grid-cols-2 gap-gutter-sm">
                  {det.benefits.map((b) => <li key={b} className="flex items-start gap-gutter-sm font-body text-body-md"><Icon name="check_circle" className="text-[22px] text-success shrink-0" />{b}</li>)}
                </ul>
              </section>
            )}

            <OfferingPrices item={item} />

            <section id="enquire" className="scroll-mt-24">
              {pillar === 'finance'
                ? <CapitalEnquiry capitalItems={[item]} showListings={false} />
                : (
                  <div className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-md">
                    <h2 className="font-title text-title-lg text-light-on-surface">Enquire about {item.title}</h2>
                    <OfferingEnquiryForm pillar={pillar} items={[item]} selected={selected || item.title} setSelected={setSelected} />
                  </div>
                )}
            </section>

            {more.length > 0 && (
              <section className="flex flex-col gap-gutter-md">
                <h2 className="font-title text-title-lg text-light-on-surface">More in {group || d.section}</h2>
                <OfferingCards pillar={pillar} items={more} />
              </section>
            )}
          </>
        )}
      </main>
    </div>
  );
}
