import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { CapitalEnquiry, CatalogLink, PillarHero, StageDemo, useCatalog, useHashScroll } from '../components/Division.jsx';

export default function Finance() {
  const { items } = useCatalog('finance');
  useHashScroll(!!items);
  return (
    <PageShell section="Finance" action={<a href="#enquiry" className="jt-btn-primary hidden sm:inline-flex"><Icon name="account_balance" /><span>Request Loan</span></a>}>
      <PillarHero pillar="finance" count={items?.length} />
      <StageDemo pillar="finance" />
      <CatalogLink pillar="finance" count={items?.length} />
      <CapitalEnquiry capitalItems={items || []} />
    </PageShell>
  );
}
