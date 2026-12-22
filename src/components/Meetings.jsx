// v0.5 meetings (Rules R10): Jaipur Technology schedules, everyone else can ask.
// The room itself is src/pages/MeetingRoom.jsx.
import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from './Icon.jsx';
import { Field, FormError } from './Field.jsx';
import { Modal } from './Drawer.jsx';
import { StatusBadge } from './Badges.jsx';
import { useToast } from './Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { isTeam, listMeetings, requestMeeting, respondMeeting, teamFindPeople, teamScheduleMeeting } from '../lib/platform.js';
import { ShowMore } from './ShowMore.jsx';

export const IST = { timeZone: 'Asia/Kolkata' };
export function meetingWhen(m) {
  if (!m.startsAt) return 'Time not set yet';
  const d = new Date(m.startsAt);
  return `${d.toLocaleDateString('en-IN', { ...IST, weekday: 'short', day: 'numeric', month: 'short' })}, ${d.toLocaleTimeString('en-IN', { ...IST, hour: 'numeric', minute: '2-digit' })} IST · ${m.durationMin} min`;
}
// <input type="datetime-local"> value in IST → ISO string
export function istLocalToIso(v) {
  if (!v) return '';
  return new Date(`${v}:00+05:30`).toISOString();
}
export function isoToIstLocal(iso) {
  if (!iso) return '';
  const d = new Date(new Date(iso).getTime() + 5.5 * 3600e3);
  return d.toISOString().slice(0, 16);
}

export function MeetingMini({ m }) {
  return (
    <Link to={`/meetings/${m.id}`} className="rounded border border-light-outline-variant px-gutter-md py-gutter-sm flex flex-wrap items-center justify-between gap-x-gutter-sm gap-y-1 hover:bg-light-surface-container-low min-w-0">
      <span className="flex items-center gap-gutter-xs min-w-0">
        <Icon name="videocam" className="text-[18px] text-light-primary shrink-0" />
        <span className="font-body text-body-sm text-light-on-surface truncate">{m.title}</span>
      </span>
      <span className="flex flex-wrap items-center gap-gutter-xs min-w-0">
        <span className="font-mono text-label-sm text-light-on-surface-variant break-words">{meetingWhen(m)}</span>
        <StatusBadge status={m.status} />
      </span>
    </Link>
  );
}

export function MeetingCard({ m, onChanged, onSchedule }) {
  const { user } = useAuth();
  const toast = useToast();
  const team = isTeam(user);
  async function respond(r) {
    try { onChanged?.(await respondMeeting(m.id, r)); toast(r === 'accepted' ? 'See you there.' : 'Jaipur Technology will know you can\'t make it.'); } catch (e) { toast(e.message, 'error'); }
  }
  const others = m.participants.filter((p) => p.id !== user?.id);
  return (
    <article aria-label={m.title} className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <span className="font-mono text-label-sm text-light-on-surface-variant">{m.ref}{m.link ? ` · ${m.link.ref}` : ''}</span>
        <StatusBadge status={m.over && m.status !== 'ended' ? 'ended' : m.status} />
      </div>
      <h3 className="font-title text-title-md text-light-on-surface">{m.title}</h3>
      <p className="font-body text-body-sm text-light-on-surface flex items-center gap-gutter-xs"><Icon name="schedule" className="text-[16px] text-light-on-surface-variant" />
        {m.status === 'requested' ? `Requested by ${m.requestedBy?.name}${m.preferredTimes ? ` · prefers ${m.preferredTimes}` : ''}` : meetingWhen(m)}</p>
      {others.length > 0 && (
        <p className="font-body text-body-sm text-light-on-surface-variant">With {others.map((p) => `${p.name}${p.side === 'team' ? ' (Jaipur Technology)' : p.company ? ` (${p.company})` : ''}${p.response === 'declined' ? ', can\'t come' : ''}`).join(', ')}</p>
      )}
      {m.agenda && <p className="font-body text-body-sm text-light-on-surface whitespace-pre-line line-clamp-3">{m.agenda}</p>}
      <div className="flex flex-wrap gap-gutter-xs pt-gutter-xs">
        {['scheduled', 'live'].includes(m.status) && !m.over && <Link to={`/meetings/${m.id}`} className={m.canJoin ? 'jt-btn-primary' : 'jt-btn-secondary'}><Icon name="videocam" />{m.canJoin ? 'Join Meeting' : 'Open'}</Link>}
        {(m.status === 'ended' || m.status === 'cancelled' || m.over) && <Link to={`/meetings/${m.id}`} className="jt-btn-soft">{m.notes ? 'Read Notes' : 'Details'}</Link>}
        {m.status === 'scheduled' && m.myResponse === 'invited' && <>
          <button type="button" onClick={() => respond('accepted')} className="jt-btn-soft"><Icon name="check" />Accept</button>
          <button type="button" onClick={() => respond('declined')} className="jt-btn-soft">Can't Make It</button>
        </>}
        {team && m.status === 'requested' && <button type="button" onClick={() => onSchedule?.(m)} className="jt-btn-primary"><Icon name="event" />Schedule</button>}
        {team && m.status === 'scheduled' && <button type="button" onClick={() => onSchedule?.(m)} className="jt-btn-soft">Move or Edit</button>}
      </div>
    </article>
  );
}

// Team: pick people to invite
function PeoplePicker({ people, setPeople }) {
  const [q, setQ] = useState('');
  const [list, setList] = useState([]);
  useEffect(() => {
    let alive = true;
    const t = setTimeout(() => { if (q.trim().length >= 2) teamFindPeople('any', q).then((l) => alive && setList(l)).catch(() => {}); else setList([]); }, 200);
    return () => { alive = false; clearTimeout(t); };
  }, [q]);
  return (
    <fieldset className="flex flex-col gap-gutter-xs">
      <legend className="font-label text-label-md text-light-on-surface">Invite</legend>
      <div className="flex flex-wrap gap-gutter-xs">
        {people.map((p) => (
          <span key={p.id} className="inline-flex items-center gap-1 rounded-full bg-light-surface-container-low px-gutter-sm py-1 font-label text-label-md">
            {p.name}{p.company ? ` · ${p.company}` : ''}
            <button type="button" aria-label={`Remove ${p.name}`} onClick={() => setPeople(people.filter((x) => x.id !== p.id))}><Icon name="close" className="text-[16px]" /></button>
          </span>
        ))}
        {people.length === 0 && <span className="font-body text-body-sm text-light-on-surface-variant">Nobody yet.</span>}
      </div>
      <input aria-label="Search people to invite" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search customers, providers, bank officers or team" className="jt-input" />
      {list.length > 0 && (
        <ul className="rounded border border-light-outline-variant max-h-40 overflow-y-auto">
          {list.filter((p) => !people.some((x) => x.id === p.id)).slice(0, 8).map((p) => (
            <li key={p.id}><button type="button" onClick={() => { setPeople([...people, p]); setQ(''); }} className="w-full text-left px-gutter-md py-gutter-xs hover:bg-light-surface-container-low font-body text-body-sm">
              {p.name} · {p.company || p.email} <span className="text-light-on-surface-variant">({p.role})</span></button></li>
          ))}
        </ul>
      )}
    </fieldset>
  );
}

export function ScheduleMeetingForm({ meeting, prefill, onDone, onCancel }) {
  const toast = useToast();
  const { user } = useAuth();
  const [f, setF] = useState(() => ({
    title: meeting?.title || prefill?.title || '', agenda: meeting?.agenda || prefill?.agenda || '',
    when: isoToIstLocal(meeting?.startsAt) || '', durationMin: meeting?.durationMin || 30,
  }));
  const [people, setPeople] = useState(() => (meeting ? meeting.participants.filter((p) => p.id !== user?.id) : prefill?.people || []));
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const set = (k) => (e) => setF((x) => ({ ...x, [k]: e.target.value }));
  async function save(e) {
    e.preventDefault(); setErr('');
    if (!f.when) { setErr('Pick the date and time.'); return; }
    setBusy(true);
    try {
      const b = { title: f.title, agenda: f.agenda, startsAt: istLocalToIso(f.when), durationMin: Number(f.durationMin), participantIds: people.map((p) => p.id) };
      if (meeting) b.id = meeting.id;
      else for (const k of ['enquiryId', 'projectId', 'ticketId', 'orderId', 'loanId']) if (prefill?.[k]) b[k] = prefill[k];
      const out = await teamScheduleMeeting(b);
      toast(meeting && meeting.status !== 'requested' ? `${out.ref} updated. Everyone invited gets an email.` : `${out.ref} scheduled. Invites are on their way.`);
      onDone?.(out);
    } catch (x) { setErr(x.message); } finally { setBusy(false); }
  }
  return (
    <form onSubmit={save} className="flex flex-col gap-gutter-sm">
      <FormError error={err} />
      <Field label="Title" htmlFor="mt-title"><input id="mt-title" maxLength={160} value={f.title} onChange={set('title')} className="jt-input" required /></Field>
      <div className="grid grid-cols-1 sm:grid-cols-[2fr,1fr] gap-gutter-sm">
        <Field label="Date and time (IST)" htmlFor="mt-when"><input id="mt-when" type="datetime-local" value={f.when} onChange={set('when')} className="jt-input" required /></Field>
        <Field label="Length" htmlFor="mt-len">
          <select id="mt-len" value={f.durationMin} onChange={set('durationMin')} className="jt-input">
            {[15, 30, 45, 60, 90, 120].map((n) => <option key={n} value={n}>{n} minutes</option>)}
          </select>
        </Field>
      </div>
      <Field label="Agenda" htmlFor="mt-agenda"><textarea id="mt-agenda" rows={3} maxLength={2000} value={f.agenda} onChange={set('agenda')} className="jt-input" /></Field>
      <PeoplePicker people={people} setPeople={setPeople} />
      <p className="font-body text-body-sm text-light-on-surface-variant">You host it for Jaipur Technology. Everyone invited gets an email, and can join from Meetings 15 minutes before the start.</p>
      <div className="flex gap-gutter-xs">
        <button type="submit" disabled={busy} className="jt-btn-primary"><Icon name="event" />{busy ? 'Saving…' : meeting && meeting.status !== 'requested' ? 'Save Changes' : 'Schedule Meeting'}</button>
        {onCancel && <button type="button" onClick={onCancel} className="jt-btn-soft">Cancel</button>}
      </div>
    </form>
  );
}

export function ScheduleMeetingButton({ prefill, onDone, label = 'Schedule Meeting' }) {
  const [open, setOpen] = useState(false);
  return (
    <>
      <button type="button" onClick={() => setOpen(true)} className="jt-btn-soft"><Icon name="event" />{label}</button>
      <Modal open={open} title="Schedule a Meeting" onClose={() => setOpen(false)}>
        {open && <ScheduleMeetingForm prefill={prefill} onDone={(m) => { setOpen(false); onDone?.(m); }} onCancel={() => setOpen(false)} />}
      </Modal>
    </>
  );
}

export function RequestMeetingForm({ prefill, onDone, onCancel }) {
  const toast = useToast();
  const [f, setF] = useState({ title: prefill?.title || '', agenda: '', preferredTimes: '' });
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const set = (k) => (e) => setF((x) => ({ ...x, [k]: e.target.value }));
  async function send(e) {
    e.preventDefault(); setErr(''); setBusy(true);
    try {
      const b = { ...f };
      for (const k of ['enquiryId', 'projectId', 'ticketId', 'orderId', 'loanId']) if (prefill?.[k]) b[k] = prefill[k];
      const out = await requestMeeting(b);
      toast(`${out.ref} requested. Jaipur Technology will pick a time and email you.`);
      onDone?.(out);
    } catch (x) { setErr(x.message); } finally { setBusy(false); }
  }
  return (
    <form onSubmit={send} className="flex flex-col gap-gutter-sm">
      <FormError error={err} />
      <Field label="What is it about?" htmlFor="rq-title"><input id="rq-title" maxLength={160} value={f.title} onChange={set('title')} className="jt-input" required /></Field>
      <Field label="When suits you?" htmlFor="rq-times"><input id="rq-times" maxLength={300} value={f.preferredTimes} onChange={set('preferredTimes')} placeholder="Tue or Wed after 3 PM" className="jt-input" /></Field>
      <Field label="Anything to prepare? (optional)" htmlFor="rq-agenda"><textarea id="rq-agenda" rows={3} maxLength={2000} value={f.agenda} onChange={set('agenda')} className="jt-input" /></Field>
      <p className="font-body text-body-sm text-light-on-surface-variant">Jaipur Technology schedules the meeting, brings in anyone else needed, and emails you the time. The call happens here on the platform.</p>
      <div className="flex gap-gutter-xs">
        <button type="submit" disabled={busy} className="jt-btn-primary"><Icon name="send" />{busy ? 'Sending…' : 'Request Meeting'}</button>
        {onCancel && <button type="button" onClick={onCancel} className="jt-btn-soft">Cancel</button>}
      </div>
    </form>
  );
}

export function RequestMeetingButton({ prefill, onDone, label = 'Request a Meeting' }) {
  const [open, setOpen] = useState(false);
  return (
    <>
      <button type="button" onClick={() => setOpen(true)} className="jt-btn-soft"><Icon name="event" />{label}</button>
      <Modal open={open} title="Request a Meeting" onClose={() => setOpen(false)}>
        {open && <RequestMeetingForm prefill={prefill} onDone={(m) => { setOpen(false); onDone?.(m); }} onCancel={() => setOpen(false)} />}
      </Modal>
    </>
  );
}

// Lists for the Meetings page and the Operations Center tab
export function MeetingsBoard({ embedded = false }) {
  const { user } = useAuth();
  const team = isTeam(user);
  const [scope, setScope] = useState('upcoming');
  const [list, setList] = useState(null);
  const [err, setErr] = useState('');
  const [editing, setEditing] = useState(null);
  const [requesting, setRequesting] = useState(false);
  const load = () => listMeetings(scope).then(setList).catch((e) => setErr(e.message));
  useEffect(() => { setList(null); load(); }, [scope]); // eslint-disable-line react-hooks/exhaustive-deps
  const scopes = [['upcoming', 'Upcoming'], ['requested', team ? 'Requests to Schedule' : 'My Requests'], ['past', 'Past']];
  return (
    <section aria-labelledby="meetings-h" className="jt-section-card">
      <div className="flex flex-wrap items-center justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
        <div className="flex flex-col gap-gutter-xs">
          <h2 id="meetings-h" className={`font-title ${embedded ? 'text-title-lg' : 'text-title-lg'} text-light-on-surface`}>Meetings</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Video meetings on the platform, run by Jaipur Technology. Times are in IST.</p>
        </div>
        <div className="flex flex-wrap gap-gutter-xs">
          <div role="tablist" aria-label="Which meetings" className="inline-flex rounded-md bg-light-surface-container-low p-1">
            {scopes.map(([k, l]) => (
              <button key={k} role="tab" type="button" aria-selected={scope === k} onClick={() => setScope(k)}
                className={`px-gutter-md py-1 rounded font-label text-label-md ${scope === k ? 'bg-light-surface-container-lowest text-light-on-surface shadow-sm' : 'text-light-on-surface-variant'}`}>{l}</button>
            ))}
          </div>
          {team ? <button type="button" onClick={() => setEditing({})} className="jt-btn-primary"><Icon name="add" />Schedule Meeting</button>
            : <button type="button" onClick={() => setRequesting(true)} className="jt-btn-primary"><Icon name="add" />Request a Meeting</button>}
        </div>
      </div>
      {err && <p className="text-light-error font-body text-body-md">{err}</p>}
      {list === null && !err && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
      {list && list.length === 0 && (
        <p className="font-body text-body-md text-light-on-surface-variant rounded-lg border border-dashed border-light-outline-variant p-gutter-lg text-center">
          {scope === 'upcoming' ? 'No meetings coming up.' : scope === 'requested' ? 'No meeting requests waiting.' : 'No past meetings yet.'}
        </p>
      )}
      <ShowMore items={list || []} label="meetings">{(visible) => (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-gutter-lg">
          {visible.map((m) => <MeetingCard key={m.id} m={m} onChanged={load} onSchedule={(x) => setEditing(x)} />)}
        </div>
      )}</ShowMore>
      <Modal open={!!editing} title={editing?.id ? (editing.status === 'requested' ? `Schedule ${editing.ref}` : `Edit ${editing.ref}`) : 'Schedule a Meeting'} onClose={() => setEditing(null)}>
        {editing && <ScheduleMeetingForm meeting={editing.id ? editing : null} onDone={() => { setEditing(null); setScope('upcoming'); load(); }} onCancel={() => setEditing(null)} />}
      </Modal>
      <Modal open={requesting} title="Request a Meeting" onClose={() => setRequesting(false)}>
        {requesting && <RequestMeetingForm onDone={() => { setRequesting(false); setScope('requested'); load(); }} onCancel={() => setRequesting(false)} />}
      </Modal>
    </section>
  );
}

// Small "coming up" list for dashboards
export function UpcomingMeetings() {
  const [list, setList] = useState(null);
  useEffect(() => { listMeetings('upcoming').then(setList).catch(() => setList([])); }, []);
  if (!list || list.length === 0) return null;
  return (
    <section aria-labelledby="upcoming-meetings-h" className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
      <div className="flex items-center justify-between gap-gutter-sm">
        <h2 id="upcoming-meetings-h" className="font-title text-title-md text-light-on-surface">Upcoming meetings</h2>
        <Link to="/meetings" className="font-label text-label-md text-light-primary hover:underline">All meetings</Link>
      </div>
      {list.slice(0, 3).map((m) => <MeetingMini key={m.id} m={m} />)}
    </section>
  );
}
