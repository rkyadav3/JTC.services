import { useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PortalHeaderBase } from '../components/PortalHeader.jsx';
import Segmented from '../components/Segmented.jsx';
import { Modal } from '../components/Drawer.jsx';
import { CapitalEnquiry, OfferingEnquiryForm, PillarHero, TONE, useCatalog } from '../components/Division.jsx';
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
              <p className="font-body text-body-sm text-light-on-surface-variant">{d.offeringsIntro}</p>
            </div>
            <Segmented value={filter} onChange={setFilter} options={[['all', `All (${items?.length ?? 0})`], ...d.groups]} />
          </div>
          {error && <p className="text-light-error font-body text-body-md">{error}</p>}
          {items === null && <p className="font-body text-body-md text-light-on-surface-variant">Loading offerings…</p>}
          <ShowMore items={shown} resetKey={filter} label="offerings">{(visible) => (
            <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-gutter-md items-stretch">
              {visible.map((it, i) => (
                <article key={it.key} style={{ animationDelay: `${Math.min(i, 8) * 40}ms` }}
                  className={`rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col justify-between gap-gutter-md transition-[transform,border-color] duration-state-change hover:-translate-y-0.5 animate-fade-up ${t.hoverBorder}`}>
                  <div className="flex flex-col gap-gutter-xs">
                    <div className="flex items-center justify-between gap-gutter-sm">
                      <Icon name={it.icon} className={`text-[22px] ${t.text}`} />
                      <span className={`font-mono text-label-sm ${t.text}`}>{it.tag}</span>
                    </div>
                    <h3 className="font-title text-title-md text-light-on-surface">{it.title}</h3>
                    <p className="font-body text-body-sm text-light-on-surface-variant text-pretty">{it.body}</p>
                  </div>
                  <button type="button" onClick={() => (isFinance ? setPreselect(`item:${it.title}`) : setModalItem(it.title))}
                    className={`w-full px-gutter-md py-gutter-sm rounded bg-light-surface-container-low font-label text-label-md transition-colors duration-state-change active:scale-[0.98] ${t.text} ${t.hoverBg}`}>
                    {isFinance ? 'Select Offering' : 'Enquire'}
                  </button>
                </article>
              ))}
            </div>
          )}</ShowMore>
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
