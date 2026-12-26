// Operations Center → Members & Joining (v0.11, Rules R23.3–R23.4).
// The team approves members who registered and wait, answers joining requests, enquiries, learners and startups,
// and the Superadmin sets how each kind of member joins.
import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from './Icon.jsx';
import Segmented from './Segmented.jsx';
import { FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import { ShowMore } from './ShowMore.jsx';
import { Empty } from './Work.jsx';
import { useAuth } from '../lib/auth.jsx';
import { formatDateTime, timeAgo } from '../lib/format.js';
import { adminMemberQueue, adminSetContactRequest, adminSetMemberOnboarding, adminSetMemberStatus, DEFAULT_ONBOARDING, MEMBER_GROUPS, MEMBER_TYPES, memberLabel, ONBOARDING } from '../lib/members.js';

const KIND = { join: ['Joining request', 'how_to_reg'], enquiry: ['Enquiry', 'mail'], learner: ['Learner', 'school'], startup: ['Industrial startup', 'rocket_launch'] };
const STATUS = { new: 'New', contacted: 'Contacted', approved: 'Approved', declined: 'Declined', done: 'Done' };
const notReady = (e) => /admin_member_queue|PGRST202|schema cache/i.test(e?.message || '');

function Facts({ rows }) {
  return (
    <dl className="grid grid-cols-1 sm:grid-cols-2 gap-x-gutter-lg gap-y-1 font-body text-body-sm">
      {rows.filter(([, v]) => v !== null && v !== undefined && v !== '').map(([k, v]) => (
        <div key={k} className="flex gap-gutter-xs min-w-0"><dt className="text-light-on-surface-variant shrink-0">{k}:</dt><dd className="text-light-on-surface break-words min-w-0">{v}</dd></div>
      ))}
    </dl>
  );
}

export default function MembersPanel() {
  const toast = useToast();
  const { user } = useAuth();
  const [data, setData] = useState(null);
  const [error, setError] = useState('');
  const [filter, setFilter] = useState('open');
  const load = useCallback(() => adminMemberQueue().then(setData).catch((e) => setError(notReady(e) ? 'Members & Joining opens after the v0.11 database update.' : e.message)), []);
  useEffect(() => { load(); }, [load]);

  async function setMember(m, status) {
    let note = '';
    if (status === 'declined') { note = window.prompt(`Why is ${m.name} not approved? They will see this note.`, ''); if (note === null) return; }
    try { await adminSetMemberStatus(m.userId, status, note); toast(status === 'approved' ? `${m.name} is approved.` : status === 'declined' ? `${m.name} is not approved.` : 'Saved.'); load(); } catch (e) { toast(e.message, 'error'); }
  }
  async function setRequest(r, status) {
    try { await adminSetContactRequest(r.id, status); toast(status === 'approved' ? `${r.name} is approved. They can now create their account with ${r.email}.` : 'Saved.'); load(); } catch (e) { toast(e.message, 'error'); }
  }
  async function setRule(type, mode) {
    try { const s = await adminSetMemberOnboarding(type, mode); setData((d) => ({ ...d, settings: s })); toast(`${memberLabel(type)}: ${ONBOARDING.find(([v]) => v === mode)[1].toLowerCase()}.`); } catch (e) { toast(e.message, 'error'); }
  }

  if (error) return <FormError error={error} />;
  if (!data) return <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>;
  const waiting = data.members.filter((m) => m.status === 'pending');
  const declined = data.members.filter((m) => m.status === 'declined');
  const reqs = data.requests.filter((r) => (filter === 'open' ? ['new', 'contacted'].includes(r.status) : filter === 'all' ? true : r.kind === filter));
  const open = data.requests.filter((r) => ['new', 'contacted'].includes(r.status)).length;

  return (
    <div className="flex flex-col gap-gutter-xl">
      <section aria-label="Waiting for approval" className="jt-section-card flex flex-col gap-gutter-md">
        <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
          <h2 className="font-title text-title-lg">Waiting for approval <span className="font-body text-body-sm text-light-on-surface-variant">({waiting.length})</span></h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">They can sign in and fill in their profile. Approve to show them to members and give them offerings.</p>
        </div>
        {waiting.length === 0 ? <Empty>Nobody is waiting.</Empty> : (
          <ShowMore items={waiting} label="members">{(visible) => (
            <ul className="flex flex-col gap-gutter-sm">
              {visible.map((m) => (
                <li key={m.userId} className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-sm">
                  <div className="flex flex-wrap items-start justify-between gap-gutter-sm">
                    <span className="flex flex-col">
                      <span className="font-title text-title-md text-light-on-surface">{m.name}</span>
                      <span className="font-label text-label-sm text-light-primary">{memberLabel(m.businessType)} · registered {timeAgo(m.joinedAt)}</span>
                    </span>
                    <span className="flex flex-wrap gap-gutter-xs">
                      <Link to={`/business/${m.slug}`} className="jt-btn-secondary">View Profile</Link>
                      <button type="button" onClick={() => setMember(m, 'declined')} className="jt-btn-secondary">Decline</button>
                      <button type="button" onClick={() => setMember(m, 'approved')} className="jt-btn-primary">Approve</button>
                    </span>
                  </div>
                  <Facts rows={[['Person', m.person], ['Email', m.email], ['Phone', m.phone], ['City', m.city], ['Serves', m.serves], ['Experience', m.experienceYears != null ? `${m.experienceYears} years` : ''], ['Projects added', String(m.projects)], ['Address', m.address]]} />
                  {m.about && <p className="font-body text-body-sm text-light-on-surface-variant text-pretty">{m.about}</p>}
                </li>
              ))}
            </ul>
          )}</ShowMore>
        )}
        {declined.length > 0 && (
          <details className="font-body text-body-sm">
            <summary className="cursor-pointer text-light-on-surface-variant">Not approved ({declined.length})</summary>
            <ul className="mt-gutter-xs flex flex-col divide-y divide-light-outline-variant">
              {declined.map((m) => (
                <li key={m.userId} className="py-1.5 flex flex-wrap items-center justify-between gap-gutter-sm">
                  <span><b>{m.name}</b> · {memberLabel(m.businessType)} · {m.email}{m.statusNote ? ` · “${m.statusNote}”` : ''}</span>
                  <button type="button" onClick={() => setMember(m, 'approved')} className="font-label text-label-sm text-light-primary hover:underline">Approve after all</button>
                </li>
              ))}
            </ul>
          </details>
        )}
      </section>

      <section aria-label="Requests and enquiries" className="jt-section-card flex flex-col gap-gutter-md">
        <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
          <h2 className="font-title text-title-lg">Requests and enquiries <span className="font-body text-body-sm text-light-on-surface-variant">({open} open)</span></h2>
          <Segmented value={filter} onChange={setFilter} options={[['open', 'Open'], ['join', 'Joining'], ['enquiry', 'Enquiries'], ['learner', 'Learners'], ['startup', 'Startups'], ['all', 'All']]} />
        </div>
        {reqs.length === 0 ? <Empty>Nothing here.</Empty> : (
          <ShowMore items={reqs} resetKey={filter} label="requests">{(visible) => (
            <ul className="flex flex-col gap-gutter-sm">
              {visible.map((r) => (
                <li key={r.id} className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-sm">
                  <div className="flex flex-wrap items-start justify-between gap-gutter-sm">
                    <span className="flex flex-col">
                      <span className="inline-flex items-center gap-gutter-xs font-label text-label-sm text-light-primary"><Icon name={KIND[r.kind][1]} className="text-[16px]" />{KIND[r.kind][0]}{r.business_type ? ` · ${memberLabel(r.business_type)}` : ''} · {STATUS[r.status]}</span>
                      <span className="font-title text-title-md text-light-on-surface">{r.name}{r.company ? ` · ${r.company}` : ''}</span>
                      <span className="font-body text-body-sm text-light-on-surface-variant">{formatDateTime(r.created_at)}{r.handled_by_name ? ` · last handled by ${r.handled_by_name}` : ''}</span>
                    </span>
                    <span className="flex flex-wrap gap-gutter-xs">
                      {r.status === 'new' && <button type="button" onClick={() => setRequest(r, 'contacted')} className="jt-btn-secondary">Mark Contacted</button>}
                      {r.kind === 'join' && !['approved', 'declined'].includes(r.status) && <>
                        <button type="button" onClick={() => setRequest(r, 'declined')} className="jt-btn-secondary">Decline</button>
                        <button type="button" onClick={() => setRequest(r, 'approved')} className="jt-btn-primary">Approve to Join</button>
                      </>}
                      {r.kind !== 'join' && r.status !== 'done' && <button type="button" onClick={() => setRequest(r, 'done')} className="jt-btn-primary">Done</button>}
                      {['done', 'declined'].includes(r.status) && <button type="button" onClick={() => setRequest(r, 'new')} className="font-label text-label-sm text-light-primary hover:underline">Open again</button>}
                    </span>
                  </div>
                  <Facts rows={[['Email', <a key="e" href={`mailto:${r.email}`} className="text-light-primary hover:underline">{r.email}</a>], ['Phone', r.phone], ['City', r.city], ['Serves', r.serves],
                    ['Experience', r.experience_years != null ? `${r.experience_years} years` : ''], ['Address', r.address]]} />
                  {r.message && <p className="font-body text-body-sm text-light-on-surface whitespace-pre-line text-pretty">{r.message}</p>}
                  {r.kind === 'join' && r.status === 'approved' && <p className="font-body text-body-sm text-success">Approved: they can create their account on the Register page with {r.email}; it opens approved.</p>}
                </li>
              ))}
            </ul>
          )}</ShowMore>
        )}
      </section>

      <section aria-label="How each kind joins" className="jt-section-card flex flex-col gap-gutter-md">
        <div className="flex flex-col gap-gutter-xs">
          <h2 className="font-title text-title-lg">How each kind of member joins</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">{ONBOARDING.map(([, l, d]) => `${l}: ${d}`).join(' ')}</p>
        </div>
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-gutter-md">
          {MEMBER_GROUPS.map((g) => (
            <div key={g.id} className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-xs">
              <h3 className="font-title text-title-md flex items-center gap-gutter-xs"><Icon name={g.icon} className="text-[18px] text-light-primary" />{g.title}</h3>
              {MEMBER_TYPES.filter((t) => t.group === g.id).map((t) => {
                const v = data.settings[t.code] || DEFAULT_ONBOARDING[t.code];
                return (
                  <label key={t.code} className="flex items-center justify-between gap-gutter-sm font-body text-body-sm">
                    <span>{t.n ? `${t.n}. ` : ''}{t.label}</span>
                    {user?.role === 'superadmin'
                      ? <select aria-label={`How ${t.label} joins`} value={v} onChange={(e) => setRule(t.code, e.target.value)} className="jt-input w-56 py-1">{ONBOARDING.map(([o, l]) => <option key={o} value={o}>{l}</option>)}</select>
                      : <span className="font-label text-label-sm text-light-on-surface-variant">{ONBOARDING.find(([o]) => o === v)?.[1]}</span>}
                  </label>
                );
              })}
            </div>
          ))}
        </div>
      </section>
    </div>
  );
}
