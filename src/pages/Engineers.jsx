// Ask Jaipur Technology for one of its qualified engineers (Rules R14.6)
import { useCallback, useEffect, useState } from 'react';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import { FormError } from '../components/Field.jsx';
import { useToast } from '../components/Toast.jsx';
import { ShowMore } from '../components/ShowMore.jsx';
import { Empty } from '../components/Work.jsx';
import { EngineerForm, PageIntro } from '../components/B2B.jsx';
import { cancelEngineerRequest, ENGINEER_PURPOSES, myEngineerRequests } from '../lib/b2b.js';
import { formatDate, formatDateTime } from '../lib/format.js';

const PURPOSE = Object.fromEntries(ENGINEER_PURPOSES);

export default function Engineers() {
  const toast = useToast();
  const [list, setList] = useState(null);
  const [error, setError] = useState('');
  const [adding, setAdding] = useState(false);
  const load = useCallback(() => myEngineerRequests().then(setList).catch((e) => setError(e.message)), []);
  useEffect(() => { load(); }, [load]);
  async function cancel(r) {
    if (!window.confirm(`Cancel ${r.ref}?`)) return;
    try { await cancelEngineerRequest(r.id); toast(`${r.ref} cancelled.`); load(); } catch (e) { toast(e.message, 'error'); }
  }
  return (
    <PageShell section="Engineers" action={!adding && <button type="button" onClick={() => setAdding(true)} className="jt-btn-primary"><Icon name="engineering" />Ask for an Engineer</button>}>
      <PageIntro eyebrow="QUALIFIED JAIPUR TECHNOLOGY ENGINEERS" title="An engineer when you need one"
        text="Inspection, installation, repair, maintenance or a quality check: Jaipur Technology sends one of its own qualified engineers, and you keep the visit report here." />
      {adding && <EngineerForm onSaved={() => { setAdding(false); load(); }} onCancel={() => setAdding(false)} />}
      <FormError error={error} />
      {list && list.length === 0 && !adding && <Empty>No visits yet.</Empty>}
      {list && (
        <ShowMore items={list} label="visits">{(visible) => (
          <ul className="flex flex-col gap-gutter-md">
            {visible.map((r) => (
              <li key={r.id} className="jt-card p-gutter-lg flex flex-col gap-gutter-xs">
                <div className="flex flex-wrap items-center gap-gutter-xs">
                  <span className="font-mono text-label-sm text-light-on-surface-variant">{r.ref}</span>
                  <span className="font-label text-label-sm text-light-tertiary">{PURPOSE[r.purpose]} · {r.city}</span>
                  <StatusBadge status={r.status} />
                  {r.dealRef && <span className="font-label text-label-sm text-light-on-surface-variant">for {r.dealRef}</span>}
                </div>
                <p className="font-body text-body-md text-light-on-surface">{r.details}</p>
                {r.status === 'requested' && <p className="font-body text-body-sm text-light-on-surface-variant">Jaipur Technology will book an engineer{r.preferredOn ? ` for around ${formatDate(r.preferredOn)}` : ''}.</p>}
                {r.visitAt && <p className="font-body text-body-sm text-light-on-surface"><Icon name="event" className="text-[16px] align-middle" /> {formatDateTime(r.visitAt)}{r.engineer ? ` · ${r.engineer.name}${r.engineer.title ? `, ${r.engineer.title}` : ''}` : ''}</p>}
                {r.feeText && <p className="font-body text-body-sm text-light-on-surface-variant">Visit fee: {r.feeText}</p>}
                {r.report && <div className="rounded-lg bg-light-surface-container-low p-gutter-md"><p className="font-label text-label-sm text-light-on-surface-variant">Engineer's report</p><p className="font-body text-body-md whitespace-pre-line">{r.report}</p></div>}
                {['requested', 'scheduled'].includes(r.status) && <button type="button" onClick={() => cancel(r)} className="font-label text-label-sm text-light-error hover:underline self-start">Cancel</button>}
              </li>
            ))}
          </ul>
        )}</ShowMore>
      )}
    </PageShell>
  );
}
