import { useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PortalHeaderBase } from '../components/PortalHeader.jsx';
import Segmented from '../components/Segmented.jsx';
import { Modal } from '../components/Drawer.jsx';
import { CapitalEnquiry, OfferingCards, OfferingEnquiryForm, PillarHero, TONE, useCatalog } from '../components/Division.jsx';
import { DIVISIONS } from '../data/divisions.js';
import { ShowMore } from '../components/ShowMore.jsx';

const MODAL_HEAD = {
  grow: ['GROW DIVISION ENQUIRY', 'Request Engineering Brief'],
  run: ['RUN DIVISION ENQUIRY', 'Product Enquiry'],
  visibility: ['VISIBILITY DIVISION ENQUIRY', 'Request Visibility Audit'],
};

// /grow/offerings, /run/offerings, /visibility/offerings, /finance/offerings
export default function Offerings({ pillar }) {
  const d = DIVISIONS[pillar];
  const t = TONE[pillar];
  const { items, error } = useCatalog(pillar);
  const [filter, setFilter] = useState('all');
  const [modalItem, setModalItem] = useState(null);
  const [preselect, setPreselect] = useState(null);
  const shown = useMemo(() => (items || []).filter((i) => filter === 'all' || i.group === filter), [items, filter]);
  const isFinance = pillar === 'finance';

  return (
    <div className="min-h-screen flex flex-col">
      <PortalHeaderBase back={{ to: `/${pillar}`, label: `Back to ${d.section}` }} section={`${d.section} Offerings`}
        action={isFinance
          ? <a href="#enquiry" className="jt-btn-primary hidden sm:inline-flex"><Icon name="account_balance" /><span>Request Loan</span></a>
          : <button type="button" onClick={() => items?.[0] && setModalItem(items[0].title)} className={`jt-btn-primary hidden sm:inline-flex ${t.btn}`}><Icon name="description" /><span>Request Brief</span></button>} />
      <main className="flex-1 max-w-7xl w-full mx-auto px-gutter-md md:px-page-margin py-gutter-xl md:py-section flex flex-col gap-gutter-xl">
        <PillarHero pillar={pillar} count={items?.length} />
        <section className="jt-section-card">
          <div className="flex flex-wrap items-center justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
            <div className="flex flex-col gap-gutter-xs">
              <span className={`font-mono text-label-sm ${t.text}`}>{d.eyebrow}</span>
              <h2 className="font-headline text-headline-md text-light-on-surface">Core Offerings</h2>
              <p className="font-body text-body-sm text-light-on-surface-variant">Open any offering to see how it works for your business, then enquire from its page.</p>
            </div>
            <Segmented value={filter} onChange={setFilter} options={[['all', `All (${items?.length ?? 0})`], ...d.groups]} />
          </div>
          {error && <p className="text-light-error font-body text-body-md">{error}</p>}
          {items === null && <p className="font-body text-body-md text-light-on-surface-variant">Loading offerings…</p>}
          <ShowMore items={shown} resetKey={filter} label="offerings">{(visible) => <OfferingCards pillar={pillar} items={visible} />}</ShowMore>
        </section>

        {isFinance && <CapitalEnquiry capitalItems={items || []} preselect={preselect} onPreselectUsed={() => setPreselect(null)} />}

        {!isFinance && (
          <div className="flex justify-center">
            <Link to={`/${pillar}`} className="jt-btn-secondary"><Icon name="arrow_back" /><span>Back to {d.section}</span></Link>
          </div>
        )}
      </main>

      {!isFinance && (
        <Modal open={!!modalItem} onClose={() => setModalItem(null)} title={MODAL_HEAD[pillar][1]}>
          <span className={`font-mono text-label-sm -mt-gutter-xs ${t.text}`}>{MODAL_HEAD[pillar][0]}</span>
          {modalItem && <OfferingEnquiryForm pillar={pillar} items={items || []} selected={modalItem} setSelected={setModalItem} />}
        </Modal>
      )}
    </div>
  );
}
