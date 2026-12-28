// Finance page (v0.14, Rules R26): the same layout as Grow, Run and Visibility, plus offers from banks, NBFCs and
// insurers, each asked about in a popup. No separate enquiry form.
import { PageShell } from '../components/PortalHeader.jsx';
import { BankOffers, PillarHero, SectionOfferings, useCatalog } from '../components/Division.jsx';
import { useLoanDialog, useOfferingDialogs } from '../components/OfferingDialogs.jsx';
import { PillarMarketplace } from '../components/Market.jsx';
import { PageContentProvider } from '../lib/pageContent.jsx';
import EditPen from '../components/EditPen.jsx';
import { useOpenFromLink } from './DivisionPage.jsx';

export default function Finance() {
  return <PageContentProvider pageKey="finance"><FinanceInner /><EditPen /></PageContentProvider>;
}

function FinanceInner() {
  const { items } = useCatalog('finance');
  const { open, act, dialogs } = useOfferingDialogs('finance');
  const loan = useLoanDialog();
  useOpenFromLink(items, open);
  return (
    <PageShell section="Finance">
      <PillarHero pillar="finance" />
      <SectionOfferings pillar="finance" items={items} onOpen={open} onAct={act} />
      <BankOffers onEnquire={loan.open} />
      <PillarMarketplace pillar="finance" title="Finance Products & Services" />
      {dialogs}{loan.dialogs}
    </PageShell>
  );
}
