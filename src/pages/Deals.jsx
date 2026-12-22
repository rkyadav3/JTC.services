// Deals between a business and Jaipur Technology: offer, MOU, work, quality check, hand-over (Rules R14)
import { useCallback, useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import { FormError } from '../components/Field.jsx';
import Segmented from '../components/Segmented.jsx';
import Timeline from '../components/Timeline.jsx';
import { useToast } from '../components/Toast.jsx';
import { ShowMore } from '../components/ShowMore.jsx';
import { Empty } from '../components/Work.jsx';
import { ChatDrawer } from '../components/Chat.jsx';
import { DealStepper, EngineerForm, MouPaper, PageIntro } from '../components/B2B.jsx';
import { confirmDeal, dealDetail, decideDeal, myDeals, recordSignedCopy } from '../lib/b2b.js';
import { openSupportChat } from '../lib/platform.js';
import { formatDateTime, rupees, timeAgo } from '../lib/format.js';

const DOC_KIND = { mou: 'MOU', deal_paper: 'Deal paper', purchase_order: 'Purchase order', invoice: 'Invoice', quality_report: 'Quality report', delivery_note: 'Delivery note', other: 'Document' };

export function DealsList() {
  const [list, setList] = useState(null);
  const [error, setError] = useState('');
  const [side, setSide] = useState('all');
  useEffect(() => { myDeals().then(setList).catch((e) => setError(e.message)); }, []);
  const shown = (list || []).filter((d) => side === 'all' || d.side === side);
  const hasBoth = list && list.some((d) => d.side === 'provider') && list.some((d) => d.side === 'buyer');
  return (
    <PageShell section="Deals">
      <PageIntro eyebrow="EVERY DEAL GOES THROUGH JAIPUR TECHNOLOGY" title="Your deals"
        text="Each deal is between you and Jaipur Technology, with its own MOU and papers. A Jaipur Technology engineer checks the work before it is handed over." />
      {hasBoth && <Segmented value={side} onChange={setSide} options={[['all', 'All'], ['buyer', 'Buying'], ['provider', 'Supplying']]} />}
      <FormError error={error} />
      {list && shown.length === 0 && <Empty>No deals yet. When Jaipur Technology offers you a solution or picks your quote, it shows here.</Empty>}
      <ShowMore items={shown} resetKey={side} label="deals">{(visible) => (
        <ul className="flex flex-col gap-gutter-md">
          {visible.map((d) => (
            <li key={`${d.side}-${d.id}`}>
              <Link to={`/deals/${d.id}`} className="jt-card p-gutter-lg flex flex-col gap-gutter-sm hover:-translate-y-0.5 transition-transform duration-state-change">
                <span className="flex flex-wrap items-center gap-gutter-xs">
                  <span className="font-mono text-label-sm text-light-on-surface-variant">{d.ref}</span>
                  <span className="font-label text-label-sm text-light-tertiary">{d.side === 'buyer' ? 'You are buying' : 'You are supplying'}</span>
                  <StatusBadge status={d.status} />
                </span>
                <span className="font-title text-title-md text-light-on-surface">{d.title}</span>
                <span className="font-body text-body-sm text-light-on-surface-variant">
                  {d.side === 'buyer' ? <>You pay Jaipur Technology <b className="font-mono">{rupees(d.priceRupees)}</b> · supplied by {d.supplier}</>
                    : <>Jaipur Technology pays you <b className="font-mono">{rupees(d.payoutRupees)}</b> · for {d.client}</>}
                  {' · '}{timeAgo(d.updatedAt)}
                </span>
                <DealStepper status={d.status} />
              </Link>
            </li>
          ))}
        </ul>
      )}</ShowMore>
    </PageShell>
  );
}

export function DealPage() {
  const { id } = useParams();
  const toast = useToast();
  const [d, setD] = useState(null);
  const [error, setError] = useState('');
  const [links, setLinks] = useState({});
  const [engineer, setEngineer] = useState(false);
  const [chat, setChat] = useState(null);
  const load = useCallback(() => dealDetail(id).then(setD).catch((e) => setError(e.message)), [id]);
  useEffect(() => { load(); }, [load]);
  if (error) return <PageShell section="Deal"><FormError error={error} /><Link to="/deals" className="jt-btn-secondary self-start">All deals</Link></PageShell>;
  if (!d) return <PageShell section="Deal"><p className="font-body text-body-md text-light-on-surface-variant">Loading…</p></PageShell>;
  const buyer = d.side === 'buyer';
  async function act(fn, msg) { try { await fn(); toast(msg); load(); } catch (e) { toast(e.message, 'error'); } }
  return (
    <PageShell section={`Deal ${d.ref}`} action={<button type="button" onClick={async () => { try { setChat({ threadId: await openSupportChat() }); } catch (e) { toast(e.message, 'error'); } }} className="jt-btn-secondary"><Icon name="forum" /><span className="hidden sm:inline">Message Jaipur Technology</span></button>}>
      <PageIntro eyebrow={`${d.ref} · ${buyer ? 'YOU ARE BUYING' : d.side === 'provider' ? 'YOU ARE SUPPLYING' : 'JAIPUR TECHNOLOGY'}`} title={d.title} text={d.summary} />
      <DealStepper status={d.status} />
      <section className="grid grid-cols-1 md:grid-cols-3 gap-gutter-md">
        <div className="jt-card p-gutter-lg flex flex-col gap-1">
          <span className="font-label text-label-sm text-light-on-surface-variant">{buyer ? 'You pay Jaipur Technology' : 'Jaipur Technology pays you'}</span>
          <span className="font-headline text-headline-md text-light-on-surface tabular-nums">{rupees(buyer ? d.priceRupees : d.payoutRupees)}</span>
          <span className="font-body text-body-sm text-light-on-surface-variant">
            {buyer ? (d.savingPct ? `About ${d.savingPct}% below the usual market price` : 'Plus GST')
              : `Your quote ${rupees(d.quoteRupees)} less ${d.commissionPct}% Jaipur Technology commission`}
          </span>
          {(buyer ? d.paidAt : d.paidAt) && <span className="font-label text-label-sm text-success">{buyer ? 'Payment received' : 'Paid'} {formatDateTime(d.paidAt)}</span>}
        </div>
        <div className="jt-card p-gutter-lg flex flex-col gap-1">
          <span className="font-label text-label-sm text-light-on-surface-variant">{buyer ? 'Supplied by' : 'For'}</span>
          <span className="font-title text-title-md text-light-on-surface">{buyer ? d.supplier : d.client}</span>
          <span className="font-body text-body-sm text-light-on-surface-variant">Arranged and checked by Jaipur Technology{d.timelineText ? ` · ${d.timelineText}` : ''}</span>
        </div>
        <div className="jt-card p-gutter-lg flex flex-col gap-1">
          <span className="font-label text-label-sm text-light-on-surface-variant">Quality checks</span>
          <span className="font-headline text-headline-md text-light-on-surface tabular-nums">{d.qc.passed} of {d.qc.total}</span>
          <span className="font-body text-body-sm text-light-on-surface-variant">{d.qcEngineer ? `By ${d.qcEngineer.name}, Jaipur Technology engineer` : 'A Jaipur Technology engineer checks before hand-over'}</span>
        </div>
      </section>

      {buyer && d.status === 'offered' && (
        <section className="jt-section-card flex flex-col gap-gutter-sm">
          <h2 className="font-title text-title-lg">Accept this offer?</h2>
          <p className="font-body text-body-md text-light-on-surface-variant">Accepting sends your MOU with Jaipur Technology. Nothing is charged until you sign it and Jaipur Technology invoices you.</p>
          <div className="flex flex-wrap gap-gutter-sm">
            <button type="button" onClick={() => act(() => decideDeal(d.id, 'accept'), 'Accepted. Your MOU is ready below.')} className="jt-btn-primary"><Icon name="handshake" />Accept</button>
            <button type="button" onClick={() => { const r = window.prompt('Why are you declining? Jaipur Technology will look for a better fit.'); if (r) act(() => decideDeal(d.id, 'decline', r), 'Declined.'); }} className="jt-btn-secondary">Decline</button>
          </div>
        </section>
      )}

      {d.documents.length > 0 && (
        <section className="jt-section-card flex flex-col gap-gutter-md">
          <h2 className="font-title text-title-lg">Papers</h2>
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {d.documents.map((x) => (
              <li key={x.id} className="py-gutter-sm flex flex-col gap-gutter-xs">
                <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
                  <span className="flex flex-wrap items-center gap-gutter-xs">
                    <span className="font-label text-label-sm text-light-tertiary">{DOC_KIND[x.kind]}</span>
                    <span className="font-body text-body-md text-light-on-surface">{x.title}</span>
                    {x.needsSignature && (x.signedAt ? <StatusBadge status="pass" /> : <StatusBadge status="papers_sent" />)}
                  </span>
                  <span className="flex flex-wrap gap-gutter-xs">
                    {x.kind === 'mou' && !x.url && <Link to={`/deals/${d.id}/paper`} className="jt-btn-soft"><Icon name="print" />Open MOU</Link>}
                    {x.url && <a href={x.url} target="_blank" rel="noreferrer noopener" className="jt-btn-soft"><Icon name="open_in_new" />Open</a>}
                    {x.signedUrl && <a href={x.signedUrl} target="_blank" rel="noreferrer noopener" className="jt-btn-soft"><Icon name="verified" />Signed copy</a>}
                  </span>
                </div>
                {x.needsSignature && !x.signedAt && d.side !== 'team' && (
                  <form className="flex flex-wrap gap-gutter-xs" onSubmit={(e) => { e.preventDefault(); act(() => recordSignedCopy(x.id, links[x.id] || ''), 'Signed copy added. Thank you.'); }}>
                    <label htmlFor={`sg-${x.id}`} className="sr-only">Link to your signed copy</label>
                    <input id={`sg-${x.id}`} type="url" required placeholder="https:// link to your signed and scanned copy" value={links[x.id] || ''} onChange={(e) => setLinks({ ...links, [x.id]: e.target.value })} className="jt-input flex-1 min-w-[220px]" />
                    <button type="submit" className="jt-btn-primary">Add Signed Copy</button>
                  </form>
                )}
                {x.signedAt && <span className="font-body text-body-sm text-light-on-surface-variant">Signed copy added {formatDateTime(x.signedAt)}</span>}
              </li>
            ))}
          </ul>
          <p className="font-body text-body-sm text-light-on-surface-variant">Print the MOU, sign it, scan it, and put it in Google Drive, Dropbox or OneDrive (or use your e-sign tool). Then paste the link here.</p>
        </section>
      )}

      {d.checks.length > 0 && (
        <section className="jt-section-card flex flex-col gap-gutter-sm">
          <h2 className="font-title text-title-lg">Quality checks by Jaipur Technology</h2>
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {d.checks.map((c) => (
              <li key={c.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                <span className="font-body text-body-md text-light-on-surface">{c.item}{c.note ? <span className="block font-body text-body-sm text-light-on-surface-variant">{c.note}</span> : null}</span>
                <span className="flex items-center gap-gutter-xs">{c.checkedBy && <span className="font-body text-body-sm text-light-on-surface-variant">{c.checkedBy}</span>}{c.result === 'pending' ? <span className="font-label text-label-sm text-light-on-surface-variant">Not checked yet</span> : <StatusBadge status={c.result} />}</span>
              </li>
            ))}
          </ul>
        </section>
      )}

      {buyer && d.status === 'delivered' && (
        <section className="jt-section-card flex flex-col gap-gutter-sm">
          <h2 className="font-title text-title-lg">Got everything?</h2>
          <p className="font-body text-body-md text-light-on-surface-variant">Confirm the hand-over to complete the deal. If something is wrong, message Jaipur Technology instead.</p>
          <button type="button" onClick={() => act(() => confirmDeal(d.id), 'Deal complete. Thank you.')} className="jt-btn-primary self-start"><Icon name="task_alt" />Confirm Hand-over</button>
        </section>
      )}

      {d.side !== 'team' && !['draft', 'cancelled', 'completed'].includes(d.status) && (
        <section className="jt-section-card flex flex-col gap-gutter-sm">
          <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
            <h2 className="font-title text-title-lg">Engineer visits</h2>
            {!engineer && <button type="button" onClick={() => setEngineer(true)} className="jt-btn-secondary"><Icon name="engineering" />Ask for an Engineer</button>}
          </div>
          {engineer && <EngineerForm dealId={d.id} onSaved={() => { setEngineer(false); load(); }} onCancel={() => setEngineer(false)} />}
          {d.engineerVisits.length === 0 && !engineer && <p className="font-body text-body-sm text-light-on-surface-variant">None yet.</p>}
          {d.engineerVisits.map((v) => (
            <p key={v.id} className="font-body text-body-sm text-light-on-surface"><span className="font-mono text-light-on-surface-variant">{v.ref}</span> {v.purpose} · {v.city} <StatusBadge status={v.status} />{v.visitAt ? ` · ${formatDateTime(v.visitAt)}` : ''}{v.engineer ? ` · ${v.engineer.name}` : ''}</p>
          ))}
        </section>
      )}

      <section className="jt-section-card flex flex-col gap-gutter-sm">
        <h2 className="font-title text-title-lg">History</h2>
        <Timeline history={d.history} />
        {d.cancelReason && <p className="font-body text-body-sm text-light-on-surface-variant">Cancelled: {d.cancelReason}</p>}
      </section>
      <Link to="/deals" className="jt-btn-secondary self-start"><Icon name="arrow_back" />All deals</Link>
      <ChatDrawer state={chat} onClose={() => setChat(null)} onOpenThread={(t) => setChat(t ? { threadId: t } : { inbox: true })} />
    </PageShell>
  );
}

export function DealPaper() {
  const { id } = useParams();
  const [d, setD] = useState(null);
  const [error, setError] = useState('');
  useEffect(() => { dealDetail(id).then(setD).catch((e) => setError(e.message)); }, [id]);
  if (error) return <PageShell section="MOU"><FormError error={error} /></PageShell>;
  if (!d) return null;
  if (d.side === 'team') return <PageShell section="MOU"><p className="font-body text-body-md">Each side opens its own MOU from its Deals page. The team sees the papers each side signed in the Operations Center.</p></PageShell>;
  return (
    <div className="min-h-screen bg-light-surface-container-low print:bg-white py-gutter-xl print:py-0 flex flex-col gap-gutter-md">
      <div className="max-w-[800px] w-full mx-auto flex flex-wrap justify-between gap-gutter-sm px-gutter-md print:hidden">
        <Link to={`/deals/${d.id}`} className="jt-btn-secondary"><Icon name="arrow_back" />Back to {d.ref}</Link>
        <button type="button" onClick={() => window.print()} className="jt-btn-primary"><Icon name="print" />Print or Save as PDF</button>
      </div>
      <MouPaper deal={d} />
    </div>
  );
}
