// Grow, Run and Visibility pages (v0.14, Rules R26): a small heading, the offerings straight away, details in a popup,
// then more products and services. Members are not shown who supplies anything (R26.9).
import { useEffect } from 'react';
import { useSearchParams } from 'react-router-dom';
import { PageShell } from '../components/PortalHeader.jsx';
import { PillarHero, SectionOfferings, TONE, useCatalog } from '../components/Division.jsx';
import { useOfferingDialogs } from '../components/OfferingDialogs.jsx';
import { DIVISIONS } from '../data/divisions.js';
import { PillarMarketplace } from '../components/Market.jsx';
import { PageContentProvider } from '../lib/pageContent.jsx';
import EditPen from '../components/EditPen.jsx';

const MARKET_TITLE = {
  grow: 'Grow Products, Software & Services',
  run: 'Run Products, Hardware & Services',
  visibility: 'Visibility Products, Software & Services',
  finance: 'Finance Products & Services',
};

export default function DivisionPage({ pillar }) {
  return <PageContentProvider key={pillar} pageKey={pillar}><DivisionInner pillar={pillar} /><EditPen /></PageContentProvider>;
}

// An old link to an offering's own page opens it here (/grow?offering=key)
export function useOpenFromLink(items, open) {
  const [params, setParams] = useSearchParams();
  const key = params.get('offering');
  useEffect(() => {
    if (!key || !items) return;
    const it = items.find((i) => i.key === key);
    if (it) open(it);
    setParams((p) => { p.delete('offering'); return p; }, { replace: true });
  }, [key, items]); // eslint-disable-line react-hooks/exhaustive-deps
}

function DivisionInner({ pillar }) {
  const { items } = useCatalog(pillar);
  const { open, act, dialogs } = useOfferingDialogs(pillar);
  useOpenFromLink(items, open);
  return (
    <PageShell section={DIVISIONS[pillar].section}>
      <PillarHero pillar={pillar} />
      <SectionOfferings pillar={pillar} items={items} onOpen={open} onAct={act} />
      <PillarMarketplace pillar={pillar} title={MARKET_TITLE[pillar]} tone={TONE[pillar].text} />
      {dialogs}
    </PageShell>
  );
}
