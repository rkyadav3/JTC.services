import Icon from '../components/Icon.jsx';
import { SectionOfferings } from '../components/Division.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { PillarMarketplace } from '../components/Market.jsx';
import { PageContentProvider } from '../lib/pageContent.jsx';
import EditPen from '../components/EditPen.jsx';
import { CapitalEnquiry, PillarHero, StageDemo, useCatalog, useHashScroll } from '../components/Division.jsx';

export default function Finance() {
  return <PageContentProvider pageKey="finance"><FinanceInner /><EditPen /></PageContentProvider>;
}

function FinanceInner() {
  const { items } = useCatalog('finance');
  useHashScroll(!!items);
  return (
    <PageShell section="Finance" action={<a href="#enquiry" className="jt-btn-primary hidden sm:inline-flex"><Icon name="account_balance" /><span>Request Loan</span></a>}>
      <PillarHero pillar="finance" count={items?.length} />
      <SectionOfferings pillar="finance" items={items} />
      <StageDemo pillar="finance" />
      <CapitalEnquiry capitalItems={items || []} />
      <PillarMarketplace pillar="finance" title="Finance Products & Services" />
    </PageShell>
  );
}
