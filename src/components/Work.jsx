// Cards for tracked work, shared by the customer, provider and team dashboards.
// What each person may do is decided by the database (Rules.md); these cards
// only show the buttons that fit the viewer.
import { useState } from 'react';
import Icon from './Icon.jsx';
import { Modal } from './Drawer.jsx';
import { Field, FormError } from './Field.jsx';
import Timeline from './Timeline.jsx';
import { PillarChip, StatusBadge } from './Badges.jsx';
import { useToast } from './Toast.jsx';
import { formatDate, formatDateTime, timeAgo } from '../lib/format.js';
import {
  DELIVERY_STEPS, HEALTH, PRIORITIES, TICKET_CATEGORIES, assigneeUpdateTicket, confirmDeliveryReceived, customerProjectDecision,
  memberUpdateProject, openTicket, postProjectUpdate, saveMilestone, setMilestoneStatus, ticketOpenerAction, updateDelivery, updateServiceHealth,
} from '../lib/platform.js';
import { ShowMore } from './ShowMore.jsx';

export function StatTile({ icon, label, value, note, tone = 'text-light-primary', onClick }) {
  const Tag = onClick ? 'button' : 'div';
  return (
    <Tag type={onClick ? 'button' : undefined} onClick={onClick}
      className={`jt-card p-gutter-lg flex flex-col gap-gutter-xs text-left ${onClick ? 'hover:-translate-y-0.5 transition-transform duration-state-change' : ''}`}>
      <span className="flex items-center justify-between gap-gutter-sm">
        <span className="font-label text-label-md text-light-on-surface-variant">{label}</span>
        <Icon name={icon} className={`text-[20px] ${tone}`} />
      </span>
      <span className="font-headline text-headline-md text-light-on-surface tabular-nums">{value ?? '—'}</span>
      {note && <span className="font-body text-body-sm text-light-on-surface-variant">{note}</span>}
    </Tag>
  );
}

export function Empty({ children }) {
  return <p className="font-body text-body-md text-light-on-surface-variant rounded-lg border border-dashed border-light-outline-variant p-gutter-lg text-center">{children}</p>;
}

function useAct(onChanged) {
  const toast = useToast();
  const [busy, setBusy] = useState(false);
  const run = async (fn, msg) => {
    setBusy(true);
    try { const r = await fn(); if (msg) toast(msg); onChanged?.(r); return r; } catch (e) { toast(e.message, 'error'); return null; } finally { setBusy(false); }
  };
  return { busy, run };
}

function Progress({ value }) {
  return (
    <div className="flex items-center gap-gutter-sm">
      <div className="flex-1 h-2 rounded-full bg-light-surface-container-high overflow-hidden" role="progressbar" aria-valuenow={value} aria-valuemin={0} aria-valuemax={100} aria-label="Progress">
        <div className="h-full bg-light-primary rounded-full transition-all duration-state-change" style={{ width: `${value}%` }} />
      </div>
      <span className="font-mono text-label-sm tabular-nums text-light-on-surface">{value}%</span>
    </div>
  );
}

// view: 'customer' | 'member' | 'team'
export function ProjectCard({ project: p, view, onChanged, onChat, onEdit }) {
  const { busy, run } = useAct(onChanged);
  const [open, setOpen] = useState(false);
  const [update, setUpdate] = useState('');
  const [internal, setInternal] = useState(false);
  const [decision, setDecision] = useState(null);
  const [goal, setGoal] = useState('');
  const [newMs, setNewMs] = useState('');
  const canWork = view === 'member' || view === 'team';
  const live = !['completed', 'cancelled'].includes(p.status);
  const who = view === 'customer'
    ? (p.members.length ? `Delivered by Jaipur Technology with ${p.members.map((m) => m.company || m.name).join(', ')}` : 'Delivered by Jaipur Technology')
    : `For ${p.customer?.company || p.customer?.name}`;
  return (
    <article className="rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col gap-gutter-md bg-light-surface-container-lowest animate-fade-up">
      <div className="flex flex-wrap items-start justify-between gap-gutter-sm">
        <div className="flex flex-col gap-gutter-xs min-w-0">
          <span className="flex flex-wrap items-center gap-gutter-xs">
            <span className="font-mono text-label-sm text-light-on-surface-variant">{p.ref}</span>
            <PillarChip pillar={p.pillar} />
            <StatusBadge status={p.status} />
          </span>
          <h3 className="font-title text-title-md text-light-on-surface">{p.title}</h3>
          <p className="font-body text-body-sm text-light-on-surface-variant">{who}{p.dueOn ? ` · Due ${formatDate(p.dueOn)}` : ''}{p.valueText ? ` · ${p.valueText}` : ''}</p>
        </div>
        <div className="flex flex-wrap gap-gutter-xs">
          {onChat && <button type="button" onClick={() => onChat(p)} className="jt-btn-soft"><Icon name="chat" />Chat</button>}
          {onEdit && <button type="button" onClick={() => onEdit(p)} className="jt-btn-soft"><Icon name="edit" />Edit</button>}
          <button type="button" onClick={() => setOpen((o) => !o)} aria-expanded={open} className="jt-btn-soft">
            <Icon name={open ? 'expand_less' : 'expand_more'} />{open ? 'Less' : 'Details'}
          </button>
        </div>
      </div>
      <Progress value={p.progress} />
      {p.goal && (
        <p className="font-label text-label-md text-light-on-surface">
          <Icon name="flag" className="text-[16px] text-light-tertiary align-middle mr-1" />
          Goal: {p.goal.metric}: <span className="font-mono tabular-nums">{p.goal.current ?? 0}</span>
          {p.goal.target != null && <> of <span className="font-mono tabular-nums">{p.goal.target}</span></>}
        </p>
      )}
      {view === 'customer' && p.status === 'review' && (
        <div className="rounded-md bg-light-secondary-container/40 p-gutter-md flex flex-wrap items-center justify-between gap-gutter-sm">
          <span className="font-body text-body-md text-light-on-surface">The work is ready for you to check.</span>
          <span className="flex gap-gutter-xs">
            <button type="button" disabled={busy} onClick={() => setDecision('changes')} className="jt-btn-secondary">Ask for Changes</button>
            <button type="button" disabled={busy} onClick={() => setDecision('accept')} className="jt-btn-primary">Accept Work</button>
          </span>
        </div>
      )}
      {open && (
        <div className="flex flex-col gap-gutter-md border-t border-light-outline-variant pt-gutter-md">
          {p.summary && <p className="font-body text-body-md text-light-on-surface-variant">{p.summary}</p>}
          <div className="flex flex-col gap-gutter-xs">
            <h4 className="font-label text-label-lg text-light-on-surface">Milestones</h4>
            {p.milestones.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">No milestones yet.</p>}
            <ShowMore items={p.milestones} label="milestones">{(visible) => (
              <ol className="flex flex-col gap-gutter-xs">
                {visible.map((m) => (
                  <li key={m.id} className="flex flex-wrap items-center justify-between gap-gutter-sm rounded-md bg-light-surface-container-low px-gutter-md py-gutter-sm">
                    <span className="inline-flex items-center gap-gutter-xs min-w-0">
                      <Icon name={m.status === 'done' ? 'check_circle' : m.status === 'in_progress' ? 'pending' : 'radio_button_unchecked'}
                        className={`text-[18px] ${m.status === 'done' ? 'text-success' : 'text-light-on-surface-variant'}`} />
                      <span className="font-body text-body-md text-light-on-surface">{m.title}</span>
                      {m.dueOn && <span className="font-mono text-label-sm text-light-on-surface-variant">· {formatDate(m.dueOn)}</span>}
                    </span>
                    {canWork && live ? (
                      <select aria-label={`Status of ${m.title}`} value={m.status} disabled={busy}
                        onChange={(e) => run(() => setMilestoneStatus(m.id, e.target.value), 'Milestone updated.')} className="jt-input w-auto py-1">
                        <option value="pending">Not started</option><option value="in_progress">In progress</option><option value="done">Done</option>
                      </select>
                    ) : <StatusBadge status={m.status === 'done' ? 'completed' : m.status === 'in_progress' ? 'in_progress' : 'planning'} />}
                  </li>
                ))}
              </ol>
            )}</ShowMore>
            {canWork && live && (
              <form className="flex gap-gutter-xs" onSubmit={async (e) => { e.preventDefault(); if (await run(() => saveMilestone(p.id, null, newMs, null), 'Milestone added.')) setNewMs(''); }}>
                <input aria-label="New milestone" value={newMs} onChange={(e) => setNewMs(e.target.value)} maxLength={160} placeholder="Add a milestone" className="jt-input flex-1" />
                <button type="submit" disabled={busy || newMs.trim().length < 2} className="jt-btn-secondary">Add</button>
              </form>
            )}
          </div>
          {view === 'member' && live && (
            <div className="flex flex-wrap gap-gutter-xs">
              {['planning', 'on_hold'].includes(p.status) && <button type="button" disabled={busy} onClick={() => run(() => memberUpdateProject(p.id, { status: 'in_progress' }), 'Project started.')} className="jt-btn-secondary">Start Work</button>}
              {p.status === 'in_progress' && <button type="button" disabled={busy} onClick={() => run(() => memberUpdateProject(p.id, { status: 'on_hold', note: 'Paused' }), 'Put on hold.')} className="jt-btn-secondary">Put on Hold</button>}
              {p.status === 'in_progress' && <button type="button" disabled={busy} onClick={() => run(() => memberUpdateProject(p.id, { status: 'review', note: 'Ready for the customer to check' }), 'Sent for review.')} className="jt-btn-primary">Send for Review</button>}
              {p.goal && (
                <form className="flex gap-gutter-xs" onSubmit={async (e) => { e.preventDefault(); if (await run(() => memberUpdateProject(p.id, { goalCurrent: Number(goal) }), 'Goal updated.')) setGoal(''); }}>
                  <input aria-label={`New value for ${p.goal.metric}`} type="number" min="0" value={goal} onChange={(e) => setGoal(e.target.value)} placeholder={p.goal.metric} className="jt-input w-40" />
                  <button type="submit" disabled={busy || goal === ''} className="jt-btn-secondary">Update Goal</button>
                </form>
              )}
            </div>
          )}
          <div className="flex flex-col gap-gutter-xs">
            <h4 className="font-label text-label-lg text-light-on-surface">Updates</h4>
            <form className="flex flex-col gap-gutter-xs" onSubmit={async (e) => { e.preventDefault(); if (await run(() => postProjectUpdate(p.id, update, internal ? 'internal' : 'customer'), 'Update posted.')) setUpdate(''); }}>
              <textarea aria-label="Write an update" rows={2} maxLength={2000} value={update} onChange={(e) => setUpdate(e.target.value)} className="jt-input"
                placeholder={view === 'customer' ? 'Add a comment for the project team' : 'Post a progress update'} />
              <span className="flex items-center justify-between gap-gutter-sm">
                {canWork ? (
                  <label className="inline-flex items-center gap-gutter-xs font-label text-label-sm text-light-on-surface-variant">
                    <input type="checkbox" checked={internal} onChange={(e) => setInternal(e.target.checked)} /> Internal note (customer won't see it)
                  </label>
                ) : <span />}
                <button type="submit" disabled={busy || !update.trim()} className="jt-btn-secondary">Post</button>
              </span>
            </form>
            <ShowMore items={p.updates} label="updates">{(visible) => (
              <ul className="flex flex-col gap-gutter-xs">
                {visible.map((u) => (
                  <li key={u.id} className={`rounded-md px-gutter-md py-gutter-sm ${u.visibility === 'internal' ? 'bg-warning/10' : 'bg-light-surface-container-low'}`}>
                    <p className="font-label text-label-sm text-light-on-surface-variant">{u.authorName} · {timeAgo(u.createdAt)}{u.visibility === 'internal' ? ' · Internal' : ''}</p>
                    <p className="font-body text-body-md text-light-on-surface whitespace-pre-wrap">{u.body}</p>
                  </li>
                ))}
              </ul>
            )}</ShowMore>
          </div>
          {view !== 'customer' && p.members.length > 0 && (
            <p className="font-body text-body-sm text-light-on-surface-variant">
              Team: {p.members.map((m) => `${m.name} (${m.company}${m.roleLabel ? `, ${m.roleLabel}` : ''}${m.payoutStatus ? `, payout ${m.payoutStatus.replace('_', ' ')}` : ''})`).join('; ')}
            </p>
          )}
        </div>
      )}
      <DecisionModal decision={decision} project={p} onClose={() => setDecision(null)} onDone={(r) => { setDecision(null); onChanged?.(r); }} />
    </article>
  );
}

function DecisionModal({ decision, project, onClose, onDone }) {
  const [note, setNote] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const toast = useToast();
  if (!decision) return null;
  async function submit(e) {
    e.preventDefault(); setBusy(true); setError('');
    try {
      const r = await customerProjectDecision(project.id, decision, note);
      toast(decision === 'accept' ? `${project.ref} accepted. Thank you.` : 'We sent your change request to the team.');
      setNote(''); onDone(r);
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  return (
    <Modal open title={decision === 'accept' ? 'Accept the Work' : 'Ask for Changes'} onClose={onClose}>
      <form onSubmit={submit} className="flex flex-col gap-gutter-md">
        <p className="font-body text-body-md text-light-on-surface-variant">
          {decision === 'accept' ? `This marks ${project.ref} as completed.` : 'Tell the team what needs to change. The project goes back to in progress.'}
        </p>
        <Field label={decision === 'accept' ? 'Comment (optional)' : 'What needs to change'} htmlFor="decision-note">
          <textarea id="decision-note" rows={3} maxLength={1000} required={decision === 'changes'} value={note} onChange={(e) => setNote(e.target.value)} className="jt-input" />
        </Field>
        <FormError error={error} />
        <div className="flex justify-end gap-gutter-sm">
          <button type="button" onClick={onClose} className="jt-btn-secondary">Cancel</button>
          <button type="submit" disabled={busy} className="jt-btn-primary">{decision === 'accept' ? 'Accept Work' : 'Send Request'}</button>
        </div>
      </form>
    </Modal>
  );
}

// view: 'customer' | 'shipper' | 'team'
export function DeliveryCard({ delivery: d, view, onChanged, extra }) {
  const { busy, run } = useAct(onChanged);
  const [edit, setEdit] = useState(null);
  const step = DELIVERY_STEPS.indexOf(d.status);
  const canMove = (view === 'shipper' || view === 'team') && !['delivered', 'returned'].includes(d.status);
  return (
    <article className="rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col gap-gutter-md bg-light-surface-container-lowest animate-fade-up">
      <div className="flex flex-wrap items-start justify-between gap-gutter-sm">
        <div className="flex flex-col gap-gutter-xs min-w-0">
          <span className="flex flex-wrap items-center gap-gutter-xs">
            <span className="font-mono text-label-sm text-light-on-surface-variant">{d.ref}{d.orderRef ? ` · ${d.orderRef}` : ''}{d.projectRef ? ` · ${d.projectRef}` : ''}</span>
            <StatusBadge status={d.status} />
            {d.receivedAt && <span className="font-label text-label-sm text-success">Receipt confirmed</span>}
          </span>
          <h3 className="font-title text-title-md text-light-on-surface">{d.items}</h3>
          <p className="font-body text-body-sm text-light-on-surface-variant">
            {view === 'customer' ? `Shipped by ${d.shipper?.company || 'Jaipur Technology'} for Jaipur Technology` : `To ${d.customer?.company || d.customer?.name}`}
            {d.expectedOn ? ` · Expected ${formatDate(d.expectedOn)}` : ''}
          </p>
          {d.trackingNo && <p className="font-mono text-label-sm text-light-on-surface">{d.courier || 'Courier'} · {d.trackingNo}</p>}
          {d.shipTo && view !== 'customer' && <p className="font-body text-body-sm text-light-on-surface-variant">Ship to: {d.shipTo}</p>}
        </div>
        <div className="flex flex-wrap gap-gutter-xs">
          {extra}
          {canMove && <button type="button" onClick={() => setEdit({ status: DELIVERY_STEPS[Math.min(step + 1, 4)] || 'dispatched', courier: d.courier, trackingNo: d.trackingNo, expectedOn: d.expectedOn || '', note: '' })} className="jt-btn-secondary"><Icon name="local_shipping" />Update</button>}
          {view === 'customer' && d.status === 'delivered' && !d.receivedAt && (
            <button type="button" disabled={busy} onClick={() => run(() => confirmDeliveryReceived(d.id), 'Thank you for confirming.')} className="jt-btn-primary">Confirm Received</button>
          )}
        </div>
      </div>
      <ol className="grid grid-cols-5 gap-1" aria-label="Delivery progress">
        {DELIVERY_STEPS.map((s, i) => (
          <li key={s} className="flex flex-col gap-1">
            <span className={`h-1.5 rounded-full ${i <= step ? 'bg-light-primary' : 'bg-light-surface-container-high'}`} />
            <span className={`font-label text-[11px] leading-tight ${i <= step ? 'text-light-on-surface' : 'text-light-on-surface-variant'}`}>{s.replace(/_/g, ' ')}</span>
          </li>
        ))}
      </ol>
      {['failed', 'returned'].includes(d.status) && <p className="font-label text-label-md text-light-error">This delivery is {d.status}. Jaipur Technology will contact you.</p>}
      <details>
        <summary className="font-label text-label-sm text-light-on-surface-variant cursor-pointer">History</summary>
        <div className="pt-gutter-sm"><Timeline history={d.history} /></div>
      </details>
      {edit && (
        <Modal open title={`Update ${d.ref}`} onClose={() => setEdit(null)}>
          <form className="flex flex-col gap-gutter-md" onSubmit={async (e) => { e.preventDefault(); if (await run(() => updateDelivery(d.id, edit), 'Delivery updated.')) setEdit(null); }}>
            <Field label="Status" htmlFor="dl-status">
              <select id="dl-status" value={edit.status} onChange={(e) => setEdit({ ...edit, status: e.target.value })} className="jt-input">
                {[...DELIVERY_STEPS, 'failed', 'returned'].map((s) => <option key={s} value={s}>{s.replace(/_/g, ' ')}</option>)}
              </select>
            </Field>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
              <Field label="Courier" htmlFor="dl-courier"><input id="dl-courier" value={edit.courier || ''} onChange={(e) => setEdit({ ...edit, courier: e.target.value })} maxLength={80} className="jt-input" placeholder="Blue Dart" /></Field>
              <Field label="Tracking number" htmlFor="dl-track"><input id="dl-track" value={edit.trackingNo || ''} onChange={(e) => setEdit({ ...edit, trackingNo: e.target.value })} maxLength={80} className="jt-input" /></Field>
            </div>
            <Field label="Expected delivery" htmlFor="dl-exp"><input id="dl-exp" type="date" value={edit.expectedOn || ''} onChange={(e) => setEdit({ ...edit, expectedOn: e.target.value })} className="jt-input" /></Field>
            <Field label="Note for the customer" htmlFor="dl-note"><input id="dl-note" value={edit.note} onChange={(e) => setEdit({ ...edit, note: e.target.value })} maxLength={300} className="jt-input" /></Field>
            <div className="flex justify-end gap-gutter-sm">
              <button type="button" onClick={() => setEdit(null)} className="jt-btn-secondary">Cancel</button>
              <button type="submit" disabled={busy} className="jt-btn-primary">Save</button>
            </div>
          </form>
        </Modal>
      )}
    </article>
  );
}

const HEALTH_TONE = { success: 'text-success', warning: 'text-warning', error: 'text-light-error', info: 'text-light-tertiary', muted: 'text-light-on-surface-variant' };

// view: 'customer' | 'provider' | 'team'
export function ServiceCard({ service: s, view, onChanged, extra }) {
  const { busy, run } = useAct(onChanged);
  const [edit, setEdit] = useState(null);
  const h = HEALTH[s.health] || HEALTH.unknown;
  return (
    <article className="rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col gap-gutter-sm bg-light-surface-container-lowest animate-fade-up">
      <div className="flex flex-wrap items-start justify-between gap-gutter-sm">
        <div className="flex flex-col gap-gutter-xs min-w-0">
          <span className="font-mono text-label-sm text-light-on-surface-variant">{s.ref}{s.orderRef ? ` · ${s.orderRef}` : ''} · {s.plan || 'Service'}</span>
          <h3 className="font-title text-title-md text-light-on-surface">{s.name}</h3>
          <p className="font-body text-body-sm text-light-on-surface-variant">
            {view === 'customer' ? `Run by ${s.provider?.company || 'Jaipur Technology'}` : `For ${s.customer?.company || s.customer?.name}`}
            {s.status !== 'active' ? ` · ${s.status}` : ''}
          </p>
        </div>
        <span className={`inline-flex items-center gap-1 font-label text-label-lg ${HEALTH_TONE[h.tone]}`}><Icon name={h.icon} className="text-[20px]" />{h.label}</span>
      </div>
      <p className="font-body text-body-sm text-light-on-surface-variant">
        {s.uptime30d != null ? `Uptime last 30 days: ${s.uptime30d}%` : s.monitored ? 'Uptime check is on' : 'Health is reported by the team'}
        {s.lastCheckedAt ? ` · Checked ${timeAgo(s.lastCheckedAt)}` : ''} · Last change {timeAgo(s.lastChangeAt)}
      </p>
      {s.events[0]?.note && s.health !== 'operational' && <p className="font-body text-body-md text-light-on-surface">{s.events[0].note}</p>}
      <div className="flex flex-wrap items-center justify-between gap-gutter-xs">
        <details>
          <summary className="font-label text-label-sm text-light-on-surface-variant cursor-pointer">Health history</summary>
          <ShowMore items={s.events} label="events">{(visible) => (
            <ul className="pt-gutter-sm flex flex-col gap-gutter-xs">
              {visible.map((e, i) => (
                <li key={i} className="font-body text-body-sm text-light-on-surface-variant">
                  <span className="font-label text-light-on-surface">{HEALTH[e.health]?.label || e.health}</span> · {formatDateTime(e.at)} · {e.byName}{e.note ? ` · ${e.note}` : ''}
                </li>
              ))}
            </ul>
          )}</ShowMore>
        </details>
        <span className="flex gap-gutter-xs">
          {extra}
          {(view === 'provider' || view === 'team') && (
            <button type="button" onClick={() => setEdit({ health: s.health === 'unknown' ? 'operational' : s.health, note: '' })} className="jt-btn-secondary"><Icon name="monitor_heart" />Report Health</button>
          )}
        </span>
      </div>
      {edit && (
        <Modal open title={`Health of ${s.name}`} onClose={() => setEdit(null)}>
          <form className="flex flex-col gap-gutter-md" onSubmit={async (e) => { e.preventDefault(); if (await run(() => updateServiceHealth(s.id, edit.health, edit.note), 'Health updated.')) setEdit(null); }}>
            <Field label="Health" htmlFor="sv-health">
              <select id="sv-health" value={edit.health} onChange={(e) => setEdit({ ...edit, health: e.target.value })} className="jt-input">
                {['operational', 'degraded', 'down', 'maintenance'].map((x) => <option key={x} value={x}>{HEALTH[x].label}</option>)}
              </select>
            </Field>
            <Field label="Note for the customer" htmlFor="sv-note" hint="Needed for anything other than operational.">
              <textarea id="sv-note" rows={2} maxLength={600} value={edit.note} onChange={(e) => setEdit({ ...edit, note: e.target.value })} className="jt-input" />
            </Field>
            <div className="flex justify-end gap-gutter-sm">
              <button type="button" onClick={() => setEdit(null)} className="jt-btn-secondary">Cancel</button>
              <button type="submit" disabled={busy} className="jt-btn-primary">Save</button>
            </div>
          </form>
        </Modal>
      )}
    </article>
  );
}

// view: 'opener' | 'assignee' | 'team'
export function TicketCard({ ticket: t, view, onChanged, onOpenChat, teamControls }) {
  const { busy, run } = useAct(onChanged);
  return (
    <article className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-sm bg-light-surface-container-lowest animate-fade-up">
      <div className="flex flex-wrap items-start justify-between gap-gutter-sm">
        <div className="flex flex-col gap-gutter-xs min-w-0">
          <span className="flex flex-wrap items-center gap-gutter-xs">
            <span className="font-mono text-label-sm text-light-on-surface-variant">{t.ref}{t.relatedRef ? ` · ${t.relatedRef}` : ''}</span>
            <StatusBadge status={t.status} />
            <span className={`font-label text-label-sm ${t.priority === 'urgent' || t.priority === 'high' ? 'text-light-error' : 'text-light-on-surface-variant'}`}>{t.priority}</span>
            {t.overdue && <span className="px-gutter-sm py-0.5 rounded-full bg-light-error-container text-light-on-error-container font-label text-label-sm">Reply overdue</span>}
          </span>
          <h3 className="font-title text-title-md text-light-on-surface">{t.subject}</h3>
          <p className="font-body text-body-sm text-light-on-surface-variant">
            {view === 'team' ? `${t.opener?.name} · ${t.opener?.company} (${t.openerSide}) · ` : view === 'assignee' ? `${t.opener?.name} · ${t.opener?.company} · ` : ''}
            {t.category} · opened {timeAgo(t.createdAt)}
            {t.firstResponseAt ? ` · first reply ${timeAgo(t.firstResponseAt)}` : ` · reply due ${formatDateTime(t.firstResponseDue)}`}
            {t.assignee ? ` · handled by ${t.assignee.name}` : ''}
          </p>
        </div>
        <div className="flex flex-wrap gap-gutter-xs">
          {t.threadId && <button type="button" onClick={() => onOpenChat(t.threadId)} className="jt-btn-secondary"><Icon name="forum" />Open</button>}
          {view === 'opener' && t.status !== 'closed' && <button type="button" disabled={busy} onClick={() => run(() => ticketOpenerAction(t.id, 'close'), 'Ticket closed.')} className="jt-btn-soft">Close</button>}
          {view === 'opener' && t.canReopen && <button type="button" disabled={busy} onClick={() => run(() => ticketOpenerAction(t.id, 'reopen'), 'Ticket reopened.')} className="jt-btn-soft">Reopen</button>}
          {view === 'assignee' && !['resolved', 'closed'].includes(t.status) && (
            <select aria-label={`Status of ${t.ref}`} value="" disabled={busy} onChange={(e) => e.target.value && run(() => assigneeUpdateTicket(t.id, e.target.value), 'Ticket updated.')} className="jt-input w-auto py-1">
              <option value="">Set status…</option><option value="in_progress">In progress</option><option value="waiting_on_user">Waiting on customer</option><option value="resolved">Resolved</option>
            </select>
          )}
          {teamControls}
        </div>
      </div>
    </article>
  );
}

export function NewTicketForm({ onCreated, defaults = {} }) {
  const toast = useToast();
  const [f, setF] = useState({ category: defaults.category || 'other', priority: 'normal', subject: '', body: '', relatedRef: defaults.relatedRef || '' });
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const set = (k) => (e) => setF((x) => ({ ...x, [k]: e.target.value }));
  async function submit(e) {
    e.preventDefault(); setBusy(true); setError('');
    try {
      const t = await openTicket(f);
      toast(`Ticket ${t.ref} opened. We aim to reply by ${formatDateTime(t.firstResponseDue)}.`);
      setF({ category: 'other', priority: 'normal', subject: '', body: '', relatedRef: '' });
      onCreated?.(t);
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  return (
    <form onSubmit={submit} className="flex flex-col gap-gutter-md">
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-gutter-md">
        <Field label="About" htmlFor="tk-cat">
          <select id="tk-cat" value={f.category} onChange={set('category')} className="jt-input">{TICKET_CATEGORIES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select>
        </Field>
        <Field label="Priority" htmlFor="tk-pri">
          <select id="tk-pri" value={f.priority} onChange={set('priority')} className="jt-input">{PRIORITIES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select>
        </Field>
        <Field label="Reference (optional)" htmlFor="tk-ref"><input id="tk-ref" value={f.relatedRef} onChange={set('relatedRef')} maxLength={40} placeholder="ORD-1001" className="jt-input" /></Field>
      </div>
      <Field label="Subject" htmlFor="tk-subject"><input id="tk-subject" required minLength={4} maxLength={160} value={f.subject} onChange={set('subject')} className="jt-input" /></Field>
      <Field label="What happened?" htmlFor="tk-body"><textarea id="tk-body" required minLength={10} rows={4} maxLength={4000} value={f.body} onChange={set('body')} className="jt-input" /></Field>
      <FormError error={error} />
      <div className="flex justify-end"><button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Opening…' : 'Open Ticket'}</button></div>
    </form>
  );
}
