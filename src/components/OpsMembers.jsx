// Operations Center → Members & Joining (v0.11, Rules R23.3–R23.4).
// The team approves members who registered and wait, answers joining requests, enquiries, learners and startups,
// and the Superadmin sets how each kind of member joins.
import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from './Icon.jsx';
import Segmented from './Segmented.jsx';
import { useToast } from './Toast.jsx';
import { ShowMore } from './ShowMore.jsx';
import { Empty } from './Work.jsx';
import { useAuth } from '../lib/auth.jsx';
import { formatDateTime, timeAgo } from '../lib/format.js';
import { adminDeleteKnownDomain, adminMemberQueue, adminSaveKnownDomain, adminSearchExperience, adminSetContactRequest, adminSetMemberOnboarding, adminSetMemberStatus,
  DEFAULT_ONBOARDING, MEMBER_GROUPS, MEMBER_TYPES, memberLabel, onboardMember, ONBOARDING } from '../lib/members.js';
import RoleSearch from './RoleSearch.jsx';
import { Field, FormError } from './Field.jsx';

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

  if (error) return <div className="flex flex-col gap-gutter-xl"><OnboardForm onDone={() => {}} /><FormError error={error} /></div>;
  if (!data) return <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>;
  const waiting = data.members.filter((m) => m.status === 'pending');
  const declined = data.members.filter((m) => m.status === 'declined');
  const reqs = data.requests.filter((r) => (filter === 'open' ? ['new', 'contacted'].includes(r.status) : filter === 'all' ? true : r.kind === filter));
  const open = data.requests.filter((r) => ['new', 'contacted'].includes(r.status)).length;

  return (
    <div className="flex flex-col gap-gutter-xl">
      <OnboardForm onDone={load} />
      <ExperienceSearch />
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
                  <Facts rows={[['Role', m.role], ['Known company', m.knownBrand], ['Person', m.person], ['Email', m.email], ['Phone', m.phone], ['City', m.city], ['Serves', m.serves], ['Experience', m.experienceYears != null ? `${m.experienceYears} years` : ''], ['Projects added', String(m.projects)], ['Address', m.address]]} />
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

      {data.onboarded?.length > 0 && (
        <section aria-label="Onboarded by the team" className="jt-section-card flex flex-col gap-gutter-sm">
          <h2 className="font-title text-title-lg">Onboarded by the team</h2>
          <ul className="flex flex-col divide-y divide-light-outline-variant font-body text-body-sm">
            {data.onboarded.map((m) => (
              <li key={m.userId} className="py-1.5 flex flex-wrap items-center justify-between gap-gutter-sm">
                <span><b>{m.name}</b> · {m.role || memberLabel(m.businessType)} · {m.email} · by {m.onboardedBy} · {timeAgo(m.joinedAt)}</span>
                {m.slug && <Link to={`/business/${m.slug}`} className="font-label text-label-sm text-light-primary hover:underline">Profile</Link>}
              </li>
            ))}
          </ul>
        </section>
      )}

      {data.domains && <KnownDomains domains={data.domains} onChange={load} />}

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

// The team creates the account themselves: for system integrators, banks, OEMs, big companies, or anyone signed up in person
function OnboardForm({ onDone }) {
  const toast = useToast();
  const blank = { name: '', company: '', email: '', phone: '', city: '', address: '', serves: '', about: '', experienceYears: '', password: '' };
  const [open, setOpen] = useState(false);
  const [role, setRole] = useState(null);
  const [f, setF] = useState(blank);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [made, setMade] = useState(null);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const newPassword = () => { const a = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'; const v = new Uint32Array(12); crypto.getRandomValues(v); return Array.from(v, (x) => a[x % a.length]).join(''); };
  async function save(e) {
    e.preventDefault(); setError(''); setBusy(true);
    try {
      if (!role) throw new Error('Pick their role from the search.');
      const r = await onboardMember({ ...f, businessType: role.type, roleTitle: role.label });
      setMade({ ...r, password: f.password, name: f.name }); toast(`${f.company} is onboarded.`); setF(blank); setRole(null); onDone();
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  return (
    <section aria-label="Onboard a member" className="jt-section-card flex flex-col gap-gutter-md">
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <div className="flex flex-col">
          <h2 className="font-title text-title-lg">Onboard a member</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">For system integrators, banks, insurers, OEMs, big companies and anyone your sales team met in person. The account opens approved.</p>
        </div>
        {!open && <button type="button" onClick={() => { setOpen(true); setF({ ...blank, password: newPassword() }); setMade(null); }} className="jt-btn-primary"><Icon name="person_add" />Onboard a Member</button>}
      </div>
      {made && (
        <div role="status" className="rounded-lg bg-success/10 p-gutter-md font-body text-body-sm flex flex-col gap-1">
          <b>Account ready for {made.name}.</b>
          <span>Give them these details to sign in, and ask them to change the password under Profile &amp; Settings:</span>
          <span className="font-mono">Email: {made.email} · Temporary password: {made.password}</span>
          {made.slug && <Link to={`/business/${made.slug}`} className="text-light-primary hover:underline self-start">Open their profile</Link>}
        </div>
      )}
      {open && (
        <form onSubmit={save} className="grid grid-cols-1 md:grid-cols-2 gap-gutter-md" noValidate>
          <div className="md:col-span-2"><RoleSearch id="ob-role" label="Their role" value={role} onChange={setRole} /></div>
          <Field label="Person's name" htmlFor="ob-name"><input id="ob-name" maxLength={120} value={f.name} onChange={set('name')} className="jt-input" /></Field>
          <Field label="Company or organization" htmlFor="ob-company"><input id="ob-company" maxLength={160} value={f.company} onChange={set('company')} className="jt-input" /></Field>
          <Field label="Email (their sign-in)" htmlFor="ob-email"><input id="ob-email" type="email" maxLength={200} value={f.email} onChange={set('email')} className="jt-input" /></Field>
          <Field label="Phone" htmlFor="ob-phone"><input id="ob-phone" type="tel" maxLength={30} value={f.phone} onChange={set('phone')} className="jt-input" /></Field>
          <Field label="City" htmlFor="ob-city"><input id="ob-city" maxLength={80} value={f.city} onChange={set('city')} className="jt-input" /></Field>
          <Field label="Years of experience (optional)" htmlFor="ob-exp"><input id="ob-exp" type="number" min="0" max="80" value={f.experienceYears} onChange={set('experienceYears')} className="jt-input" /></Field>
          <div className="md:col-span-2"><Field label="What they serve or need" htmlFor="ob-serves"><textarea id="ob-serves" rows={2} maxLength={600} value={f.serves} onChange={set('serves')} className="jt-input" /></Field></div>
          <div className="md:col-span-2"><Field label="Notes for their profile (optional)" htmlFor="ob-about"><textarea id="ob-about" rows={2} maxLength={1200} value={f.about} onChange={set('about')} className="jt-input" /></Field></div>
          <div className="md:col-span-2"><Field label="Address (only they and the team see it)" htmlFor="ob-address"><textarea id="ob-address" rows={2} maxLength={300} value={f.address} onChange={set('address')} className="jt-input" /></Field></div>
          <Field label="Temporary password" htmlFor="ob-pass" hint="Made for you; you can change it."><input id="ob-pass" minLength={8} value={f.password} onChange={set('password')} className="jt-input font-mono" /></Field>
          <div className="md:col-span-2"><FormError error={error} /></div>
          <div className="md:col-span-2 flex gap-gutter-sm">
            <button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Creating…' : 'Create and Onboard'}</button>
            <button type="button" onClick={() => setOpen(false)} className="jt-btn-secondary">Cancel</button>
          </div>
        </form>
      )}
    </section>
  );
}

// Who has worked on this machine, for this company, on this kind of job?
function ExperienceSearch() {
  const [q, setQ] = useState('');
  const [rows, setRows] = useState(null);
  const [error, setError] = useState('');
  useEffect(() => {
    if (q.trim().length < 2) { setRows(null); return undefined; }
    const t = setTimeout(() => adminSearchExperience(q).then((r) => { setRows(r); setError(''); })
      .catch((e) => setError(/admin_search_experience|PGRST202|schema cache/i.test(e.message) ? 'Search by past work opens after the database update.' : e.message)), 300);
    return () => clearTimeout(t);
  }, [q]);
  return (
    <section aria-label="Find by past work" className="jt-section-card flex flex-col gap-gutter-md">
      <div className="flex flex-col">
        <h2 className="font-title text-title-lg">Find who has done this before</h2>
        <p className="font-body text-body-sm text-light-on-surface-variant">Search past work by machine, company or job, for example “ACS880”, “UltraTech kiln” or “PLC panel”. Every word must match.</p>
      </div>
      <label htmlFor="xp-q" className="sr-only">Search past work</label>
      <input id="xp-q" value={q} onChange={(e) => setQ(e.target.value)} className="jt-input max-w-xl" placeholder="Machine, company or job" />
      <FormError error={error} />
      {rows && rows.length === 0 && <Empty>Nobody has listed that yet.</Empty>}
      {rows && rows.length > 0 && (
        <ul className="flex flex-col gap-gutter-sm">
          {rows.map((r) => (
            <li key={r.userId} className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-1">
              <span className="flex flex-wrap items-center justify-between gap-gutter-sm">
                <span className="font-title text-title-md">{r.name} <span className="font-label text-label-sm text-light-primary">{r.role || memberLabel(r.businessType)}{r.status !== 'approved' ? ` · ${r.status === 'pending' ? 'waiting for approval' : 'not approved'}` : ''}</span></span>
                <Link to={`/business/${r.slug}`} className="font-label text-label-sm text-light-primary hover:underline">Profile</Link>
              </span>
              <span className="font-body text-body-sm text-light-on-surface-variant">{[r.city, r.email, r.phone].filter(Boolean).join(' · ')}</span>
              {r.work.map((w, i) => <span key={i} className="font-body text-body-sm">• {w.title}{w.clientName ? `, for ${w.clientName}` : ''}{w.machines ? ` (${w.machines})` : ''}{w.year ? `, ${w.year}` : ''}</span>)}
              {!r.work.length && r.serves && <span className="font-body text-body-sm text-light-on-surface-variant">Serves: {r.serves}</span>}
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}

// Superadmin: companies recognised by their email domain are not asked to prove past work
function KnownDomains({ domains, onChange }) {
  const toast = useToast();
  const [d, setD] = useState(''); const [b, setB] = useState(''); const [show, setShow] = useState(false);
  async function add(e) { e.preventDefault(); try { const r = await adminSaveKnownDomain(d, b); toast(`${r.brand} (${r.domain}) added.`); setD(''); setB(''); onChange(); } catch (err) { toast(err.message, 'error'); } }
  async function del(x) { if (!window.confirm(`Remove ${x.domain} from known companies?`)) return; try { await adminDeleteKnownDomain(x.domain); onChange(); } catch (err) { toast(err.message, 'error'); } }
  return (
    <section aria-label="Known companies" className="jt-section-card flex flex-col gap-gutter-sm">
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <div className="flex flex-col">
          <h2 className="font-title text-title-lg">Known companies <span className="font-body text-body-sm text-light-on-surface-variant">({domains.length})</span></h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">People registering with these email domains are not asked to list past work.</p>
        </div>
        <button type="button" onClick={() => setShow(!show)} className="jt-btn-secondary">{show ? 'Hide List' : 'Show List'}</button>
      </div>
      <form onSubmit={add} className="flex flex-wrap gap-gutter-sm items-end">
        <Field label="Email domain" htmlFor="kd-d"><input id="kd-d" value={d} onChange={(e) => setD(e.target.value)} className="jt-input w-56" placeholder="tatasteel.com" /></Field>
        <Field label="Company name" htmlFor="kd-b"><input id="kd-b" value={b} onChange={(e) => setB(e.target.value)} className="jt-input w-56" placeholder="Tata Steel" /></Field>
        <button type="submit" className="jt-btn-primary">Add</button>
      </form>
      {show && (
        <ul className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-x-gutter-lg font-body text-body-sm">
          {domains.map((x) => (
            <li key={x.domain} className="py-1 flex items-center justify-between gap-gutter-sm border-b border-light-outline-variant">
              <span><b>{x.brand}</b> · {x.domain}</span>
              <button type="button" onClick={() => del(x)} className="font-label text-label-sm text-light-error hover:underline">Remove</button>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
