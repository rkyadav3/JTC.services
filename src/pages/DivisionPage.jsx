import { useState } from 'react';
import Icon from '../components/Icon.jsx';
import { SectionOfferings } from '../components/Division.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { OfferingEnquiryForm, PillarHero, StageDemo, TONE, useCatalog, useHashScroll } from '../components/Division.jsx';
import { DIVISIONS } from '../data/divisions.js';
import { PillarMarketplace } from '../components/Market.jsx';
import { E, PageContentProvider } from '../lib/pageContent.jsx';
import EditPen from '../components/EditPen.jsx';

const MARKET_TITLE = {
  grow: 'Grow Products, Software & Services',
  run: 'Run Products, Hardware & Services',
  visibility: 'Visibility Products, Software & Services',
};

const ENQUIRY_HEAD = {
  grow: ['GROW DIVISION ENQUIRY', 'Request Engineering Brief'],
  run: ['RUN DIVISION ENQUIRY', 'Product Enquiry'],
  visibility: ['VISIBILITY DIVISION ENQUIRY', 'Request Visibility Audit'],
};

// Grow, Run and Visibility main pages
export default function DivisionPage({ pillar }) {
  return <PageContentProvider key={pillar} pageKey={pillar}><DivisionInner pillar={pillar} /><EditPen /></PageContentProvider>;
}

function DivisionInner({ pillar }) {
  const d = DIVISIONS[pillar];
  const t = TONE[pillar];
  const { items } = useCatalog(pillar);
  const [selected, setSelected] = useState('');
  useHashScroll(!!items);
  const current = selected || items?.[0]?.title || '';

  return (
    <PageShell section={d.section} action={
      <a href="#enquiry" className={`jt-btn-primary hidden sm:inline-flex ${t.btn}`}><Icon name="description" /><span>{d.action}</span></a>
    }>
      <PillarHero pillar={pillar} count={items?.length} />
      <SectionOfferings pillar={pillar} items={items} />
      <StageDemo pillar={pillar} />
      <section id="enquiry" className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-md scroll-mt-24 animate-fade-up">
        <div className="flex flex-col gap-gutter-xs border-b border-light-outline-variant pb-gutter-sm">
          <span className={`font-mono text-label-sm ${t.text}`}><E k="enquiry.eyebrow" label="Enquiry: small heading" d={ENQUIRY_HEAD[pillar][0]} /></span>
          <h2 className="font-title text-title-lg text-light-on-surface"><E k="enquiry.title" label="Enquiry: heading" d={ENQUIRY_HEAD[pillar][1]} /></h2>
        </div>
        {items === null ? <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>
          : <OfferingEnquiryForm pillar={pillar} items={items} selected={current} setSelected={setSelected} />}
      </section>
      <PillarMarketplace pillar={pillar} title={MARKET_TITLE[pillar]} tone={t.text} />
    </PageShell>
  );
}
