// Operations, Tallyforge (Rules R29.6): who bought Tallyforge and whether they connected their account. Read only:
// members connect themselves on Tallyforge. No access, code or secret is ever shown here.
import { useEffect, useState } from 'react';
import Icon from './Icon.jsx';
import { FormError } from './Field.jsx';
import { adminServiceConnections } from '../lib/db.js';
import { formatDate } from '../lib/format.js';

const STATE = { connected: ['Connected', 'bg-success/15 text-success'], pending: ['Waiting for approval', 'bg-warning/15 text-warning'], cancelled: ['Approval cancelled', 'bg-warning/15 text-warning'], ended: ['Connection ended', 'bg-light-surface-container text-light-on-surface-variant'], not_connected: ['Not connected yet', 'bg-light-surface-container text-light-on-surface-variant'] };

export function ForgePanel() {
  const [rows, setRows] = useState(null); const [error, setError] = useState('');
  useEffect(() => { adminServiceConnections().then(setRows).catch((e) => { setError(e.message); setRows([]); }); }, []);
  const n = (k) => (rows || []).filter((r) => r.offeringStatus === 'active' && r.status === k).length;
  return (
    <section className="jt-section-card" aria-labelledby="forge-h">
      <div className="flex flex-col gap-gutter-xs">
        <h2 id="forge-h" className="font-title text-title-lg text-light-on-surface">Tallyforge connections</h2>
        <p className="font-body text-body-sm text-light-on-surface-variant">Members connect their own Tallyforge account after buying it in Run. This list only shows where each one stands.</p>
      </div>
      <FormError error={error} />
      {rows === null ? <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p> : rows.length === 0 ? <p className="font-body text-body-md text-light-on-surface-variant">Nobody has bought Tallyforge yet.</p> : (
        <>
          <p className="font-body text-body-md text-light-on-surface">{n('connected')} connected · {n('not_connected') + n('pending') + n('cancelled')} not connected yet · {n('ended')} ended</p>
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {rows.map((r) => { const [label, tone] = r.offeringStatus !== 'active' ? ['Purchase ended', 'bg-light-surface-container text-light-on-surface-variant'] : (STATE[r.status] || STATE.not_connected); return (
              <li key={r.memberOfferingId} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                <div className="flex flex-col min-w-0">
                  <span className="font-label text-label-lg text-light-on-surface">{r.member.company || r.member.name}</span>
                  <span className="font-body text-body-sm text-light-on-surface-variant break-all">{r.member.name} · {r.member.email} · bought {formatDate(r.since)}{r.ref ? ` · #${r.ref}` : ''}</span>
                  {r.status === 'connected' && <span className="font-body text-body-sm text-light-on-surface-variant flex items-center gap-1"><Icon name="link" className="text-[16px]" />{r.accountLabel ? `Tallyforge account: ${r.accountLabel}` : 'Tallyforge account connected'}{r.connectedAt ? ` · since ${formatDate(r.connectedAt)}` : ''}</span>}
                </div>
                <span className={`px-gutter-sm py-0.5 rounded-full font-label text-label-sm ${tone}`}>{label}</span>
              </li>
            ); })}
          </ul>
        </>
      )}
    </section>
  );
}
