// The Meeting Room (Rules R10.3): details, the video call, and notes afterwards.
// Video runs on Daily (daily.co) inside this page; the pass to join comes from
// api/meetings/join.js after the database checks the person may join.
import { useEffect, useRef, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { StatusBadge } from '../components/Badges.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { Modal } from '../components/Drawer.jsx';
import { useToast } from '../components/Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { supabase } from '../lib/supabase.js';
import { getMeetingPass, isTeam, meetingDetail, respondMeeting, teamCancelMeeting, teamEndMeeting } from '../lib/platform.js';
import { IST, ScheduleMeetingForm, meetingWhen } from '../components/Meetings.jsx';
import { ShowMore } from '../components/ShowMore.jsx';

const LINK_PATH = { enquiry: '/my-requests', project: '/dashboard?tab=projects', ticket: '/support', order: '/my-requests', loan: '/my-requests' };

export default function MeetingRoom() {
  const { id } = useParams();
  const { user } = useAuth();
  const toast = useToast();
  const team = isTeam(user);
  const [m, setM] = useState(null);
  const [err, setErr] = useState('');
  const [joining, setJoining] = useState(false);
  const [inCall, setInCall] = useState(false);
  const [callErr, setCallErr] = useState('');
  const [notes, setNotes] = useState('');
  const [editing, setEditing] = useState(false);
  const [cancelling, setCancelling] = useState(false);
  const [reason, setReason] = useState('');
  const frameBox = useRef(null);
  const callRef = useRef(null);

  const load = () => meetingDetail(id).then((x) => { setM(x); setNotes(x.notes || ''); }).catch((e) => setErr(e.message));
  useEffect(() => { load(); const t = setInterval(load, 30000); return () => clearInterval(t); }, [id]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => () => { callRef.current?.destroy?.(); }, []);

  async function join() {
    setJoining(true); setCallErr('');
    try {
      const { data: s } = await supabase.auth.getSession();
      const pass = await getMeetingPass(id, s?.session?.access_token);
      const { default: DailyIframe } = await import('@daily-co/daily-js');
      callRef.current?.destroy?.();
      const call = DailyIframe.createFrame(frameBox.current, {
        showLeaveButton: true, showFullscreenButton: true,
        iframeStyle: { width: '100%', height: '100%', border: '0', borderRadius: '12px' },
      });
      callRef.current = call;
      call.on('left-meeting', () => { setInCall(false); call.destroy(); callRef.current = null; load(); });
      call.on('error', (e) => { setCallErr(e?.errorMsg || 'The call stopped. Join again.'); setInCall(false); });
      setInCall(true);
      await call.join({ url: pass.url, token: pass.token });
      load();
    } catch (e) {
      setCallErr(e.message); setInCall(false);
    } finally { setJoining(false); }
  }

  async function act(fn, msg) {
    try { setM(await fn()); toast(msg); } catch (e) { toast(e.message, 'error'); }
  }

  if (err) return <PageShell section="Meetings"><p className="text-light-error font-body text-body-md">{err}</p><Link to="/meetings" className="jt-btn-soft self-start">All Meetings</Link></PageShell>;
  if (!m) return <PageShell section="Meetings"><p className="font-body text-body-md text-light-on-surface-variant">Loading…</p></PageShell>;
  const startsIn = m.startsAt ? new Date(m.joinOpensAt).getTime() - Date.now() : null;
  const finished = m.status === 'ended' || m.status === 'cancelled' || m.over;

  return (
    <PageShell section="Meeting Room" action={<Link to="/meetings" className="jt-btn-secondary"><Icon name="event" /><span>All Meetings</span></Link>}>
      <section className="flex flex-col gap-gutter-xs animate-fade-up">
        <span className="font-mono text-label-sm text-light-primary">{m.ref}{m.link ? ` · ${m.link.ref}` : ''} · MEETING ROOM</span>
        <h1 className="font-headline text-headline-lg text-light-on-surface">{m.title}</h1>
        <p className="font-body text-body-md text-light-on-surface-variant flex flex-wrap items-center gap-gutter-sm">
          <StatusBadge status={m.over && m.status !== 'ended' ? 'ended' : m.status} />
          <span>{m.status === 'requested' ? `Waiting for Jaipur Technology to pick a time${m.preferredTimes ? ` (you suggested ${m.preferredTimes})` : ''}` : meetingWhen(m)}</span>
        </p>
      </section>

      <div className="grid grid-cols-1 lg:grid-cols-[2fr,1fr] gap-gutter-xl">
        <section aria-label="Video call" className="jt-card p-gutter-md flex flex-col gap-gutter-sm">
          <div ref={frameBox} className={`${inCall ? 'h-[70vh] min-h-[420px]' : 'h-0'} w-full`} />
          {!inCall && (
            <div className="flex flex-col items-center justify-center text-center gap-gutter-sm py-gutter-xl min-h-[300px] rounded-lg bg-light-surface-container-low">
              <Icon name={finished ? 'event_available' : 'videocam'} className="text-[40px] text-light-primary" />
              {m.status === 'cancelled' && <p className="font-title text-title-md text-light-on-surface">This meeting was cancelled{m.cancelReason ? `: ${m.cancelReason}` : '.'}</p>}
              {!finished && m.status !== 'requested' && (m.canJoin ? (
                <>
                  <p className="font-title text-title-md text-light-on-surface">The room is open</p>
                  <p className="font-body text-body-sm text-light-on-surface-variant max-w-sm">Your browser will ask to use your camera and microphone. Only the people invited, and Jaipur Technology, can enter.</p>
                  <button type="button" onClick={join} disabled={joining} className="jt-btn-primary"><Icon name="videocam" />{joining ? 'Opening…' : 'Join Meeting'}</button>
                </>
              ) : (
                <>
                  <p className="font-title text-title-md text-light-on-surface">The room opens 15 minutes before the start</p>
                  {startsIn > 0 && <p className="font-body text-body-sm text-light-on-surface-variant">That's {new Date(m.joinOpensAt).toLocaleString('en-IN', { ...IST, weekday: 'short', day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' })} IST. This page checks again every 30 seconds.</p>}
                  {m.myResponse === 'declined' && <p className="font-body text-body-sm text-light-on-surface-variant">You said you can't make it. Accept it below to join.</p>}
                </>
              ))}
              {m.status === 'requested' && <p className="font-body text-body-sm text-light-on-surface-variant max-w-sm">You'll get an email when Jaipur Technology schedules it.</p>}
              {finished && m.status !== 'cancelled' && <p className="font-title text-title-md text-light-on-surface">This meeting is over</p>}
              {callErr && <p role="alert" className="font-body text-body-sm text-light-error max-w-md">{callErr}</p>}
            </div>
          )}
        </section>

        <aside className="flex flex-col gap-gutter-lg">
          <section className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
            <h2 className="font-title text-title-md text-light-on-surface">Who's invited</h2>
            <ShowMore items={m.participants} label="people">{(visible) => (
              <ul className="flex flex-col gap-gutter-xs">
                {visible.map((p) => (
                  <li key={p.id} className="flex items-center justify-between gap-gutter-sm font-body text-body-sm">
                    <span>{p.name}<span className="text-light-on-surface-variant">{p.side === 'team' ? ' · Jaipur Technology' : p.company ? ` · ${p.company}` : ''}</span></span>
                    <span className="font-label text-label-sm text-light-on-surface-variant">{p.joined ? 'Joined' : p.response === 'declined' ? "Can't come" : p.response === 'accepted' ? 'Coming' : 'Invited'}</span>
                  </li>
                ))}
              </ul>
            )}</ShowMore>
            {m.myResponse && m.myResponse !== 'accepted' && ['scheduled', 'live'].includes(m.status) && !m.over && (
              <button type="button" onClick={() => act(() => respondMeeting(m.id, 'accepted'), 'You are coming.')} className="jt-btn-soft self-start"><Icon name="check" />I'll Be There</button>
            )}
            {m.myResponse === 'accepted' && m.status === 'scheduled' && !team && (
              <button type="button" onClick={() => act(() => respondMeeting(m.id, 'declined'), 'Jaipur Technology will know you can\'t make it.')} className="jt-btn-soft self-start">I Can't Make It</button>
            )}
          </section>
          {m.agenda && (
            <section className="jt-card p-gutter-lg flex flex-col gap-gutter-xs">
              <h2 className="font-title text-title-md text-light-on-surface">Agenda</h2>
              <p className="font-body text-body-sm text-light-on-surface whitespace-pre-line">{m.agenda}</p>
            </section>
          )}
          {m.link && (
            <Link to={team ? '/admin?tab=requests' : LINK_PATH[m.link.kind]} className="jt-card p-gutter-lg flex flex-col gap-1 hover:bg-light-surface-container-low">
              <span className="font-label text-label-md text-light-on-surface-variant">About</span>
              <span className="font-body text-body-md text-light-on-surface">{m.link.ref} · {m.link.title}</span>
            </Link>
          )}
          {(m.notes || (team && m.status !== 'cancelled' && m.status !== 'requested')) && (
            <section className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
              <h2 className="font-title text-title-md text-light-on-surface">Notes</h2>
              {!team && <p className="font-body text-body-sm text-light-on-surface whitespace-pre-line">{m.notes}</p>}
              {team && (
                <form onSubmit={(e) => { e.preventDefault(); act(() => teamEndMeeting(m.id, notes), m.status === 'ended' ? 'Notes updated and shared.' : 'Meeting closed. Notes sent to everyone who came.'); }} className="flex flex-col gap-gutter-xs">
                  <Field label="What was agreed (shared with everyone invited)" htmlFor="mt-notes">
                    <textarea id="mt-notes" rows={5} maxLength={4000} value={notes} onChange={(e) => setNotes(e.target.value)} className="jt-input" />
                  </Field>
                  <button type="submit" className="jt-btn-primary self-start">{m.status === 'ended' ? 'Update Notes' : 'End Meeting & Share Notes'}</button>
                </form>
              )}
            </section>
          )}
          {team && ['scheduled', 'requested'].includes(m.status) && (
            <div className="flex flex-wrap gap-gutter-xs">
              <button type="button" onClick={() => setEditing(true)} className="jt-btn-soft">{m.status === 'requested' ? 'Schedule It' : 'Move or Edit'}</button>
              <button type="button" onClick={() => setCancelling(true)} className="jt-btn-soft text-light-error">Cancel Meeting</button>
            </div>
          )}
        </aside>
      </div>

      <Modal open={editing} title={m.status === 'requested' ? `Schedule ${m.ref}` : `Edit ${m.ref}`} onClose={() => setEditing(false)}>
        {editing && <ScheduleMeetingForm meeting={m} onDone={(x) => { setEditing(false); setM(x); }} onCancel={() => setEditing(false)} />}
      </Modal>
      <Modal open={cancelling} title={`Cancel ${m.ref}`} onClose={() => setCancelling(false)}>
        <form onSubmit={(e) => { e.preventDefault(); setCancelling(false); act(() => teamCancelMeeting(m.id, reason), 'Meeting cancelled. Everyone invited gets an email.'); }} className="flex flex-col gap-gutter-sm">
          <FormError error={null} />
          <Field label="Reason (sent to everyone invited)" htmlFor="mt-reason"><textarea id="mt-reason" rows={2} maxLength={500} value={reason} onChange={(e) => setReason(e.target.value)} className="jt-input" required minLength={3} /></Field>
          <button type="submit" className="jt-btn-primary self-start">Cancel Meeting</button>
        </form>
      </Modal>
    </PageShell>
  );
}
