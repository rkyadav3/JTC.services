// v0.5 enquiry flow (Rules R9): gathering details → brief → proposal → accept.
// The same panel serves the customer (My Requests) and the Jaipur Technology team.
import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from './Icon.jsx';
import { Field, FormError } from './Field.jsx';
import { Modal } from './Drawer.jsx';
import { StatusBadge } from './Badges.jsx';
import { useToast } from './Toast.jsx';
import {
  DISCOVERY_QUESTIONS, FLOW_STEPS, decideProposal, enquiryDetail, flowStep, openEnquiryChat, saveEnquiryBrief,
  teamSendProposal, teamStartDiscovery, teamWithdrawProposal,
} from '../lib/platform.js';
import { formatDate, formatDateTime } from '../lib/format.js';
import { MeetingMini, RequestMeetingButton, ScheduleMeetingButton } from './Meetings.jsx';
import { ShowMore } from './ShowMore.jsx';

export function FlowStepper({ status }) {
  const at = flowStep(status);
  const declined = status === 'proposal_declined';
  return (
    <ol aria-label="Enquiry progress" className="grid grid-cols-4 gap-gutter-xs">
      {FLOW_STEPS.map(([key, label], i) => {
        const done = i < at || (i === at && status === 'accepted');
        const current = i === at && status !== 'accepted';
        return (
          <li key={key} aria-current={current ? 'step' : undefined} className="flex flex-col gap-1">
            <span className={`h-1.5 rounded-full ${done ? 'bg-light-primary' : current ? 'bg-light-primary/50' : 'bg-light-surface-container-high'}`} />
            <span className={`font-label text-[11px] leading-tight ${current || done ? 'text-light-on-surface' : 'text-light-on-surface-variant'}`}>
              {current && declined && i === 1 ? 'Revising' : label}
            </span>
          </li>
        );
      })}
    </ol>
  );
}

const EMPTY_BRIEF = { goal: '', scope: '', budgetText: '', timelineText: '', links: [] };

function BriefCard({ detail, canEdit, onSaved, who }) {
  const toast = useToast();
  const [edit, setEdit] = useState(false);
  const [f, setF] = useState(EMPTY_BRIEF);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const b = detail.brief;
  useEffect(() => { setF(b ? { ...EMPTY_BRIEF, ...b, links: b.links || [] } : EMPTY_BRIEF); }, [detail]); // eslint-disable-line react-hooks/exhaustive-deps
  const set = (k) => (e) => setF((x) => ({ ...x, [k]: e.target.value }));
  async function save(e) {
    e.preventDefault(); setErr(''); setBusy(true);
    try {
      const out = await saveEnquiryBrief(detail.id, { ...f, links: f.links.filter((l) => l.url.trim()) });
      toast('Brief saved.'); setEdit(false); onSaved(out);
    } catch (x) { setErr(x.message); } finally { setBusy(false); }
  }
  return (
    <section aria-labelledby="brief-h" className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-sm">
      <div className="flex items-center justify-between gap-gutter-sm">
        <h4 id="brief-h" className="font-label text-label-lg text-light-on-surface flex items-center gap-gutter-xs">
          <Icon name="description" className="text-[18px] text-light-primary" />Requirements brief
          {b?.complete && <span className="font-label text-label-sm text-light-tertiary">· complete</span>}
        </h4>
        {canEdit && !edit && <button type="button" onClick={() => setEdit(true)} className="jt-btn-soft">{b ? 'Edit Brief' : 'Fill in Brief'}</button>}
      </div>
      {!edit && !b && (
        <p className="font-body text-body-sm text-light-on-surface-variant">
          {who === 'customer' ? 'Tell Jaipur Technology your goal, scope, budget and timeline, and add links to any files. A complete brief gets you a proposal sooner.'
            : 'No brief yet. Ask the customer in the chat, or fill it in from your call.'}
        </p>
      )}
      {!edit && b && (
        <dl className="grid grid-cols-[auto,1fr] gap-x-gutter-md gap-y-gutter-xs font-body text-body-sm">
          <dt className="text-light-on-surface-variant">Goal</dt><dd className="whitespace-pre-line">{b.goal || '—'}</dd>
          <dt className="text-light-on-surface-variant">Scope</dt><dd className="whitespace-pre-line">{b.scope || '—'}</dd>
          <dt className="text-light-on-surface-variant">Budget</dt><dd>{b.budgetText || '—'}</dd>
          <dt className="text-light-on-surface-variant">Timeline</dt><dd>{b.timelineText || '—'}</dd>
          <dt className="text-light-on-surface-variant">Files</dt>
          <dd className="flex flex-col gap-1">
            {(b.links || []).length === 0 && '—'}
            {(b.links || []).map((l) => (
              <a key={l.url} href={l.url} target="_blank" rel="noopener noreferrer nofollow" className="text-light-primary hover:underline break-all inline-flex items-center gap-1">
                <Icon name="attach_file" className="text-[16px]" />{l.label}
              </a>
            ))}
          </dd>
          <dt className="text-light-on-surface-variant">Updated</dt><dd>{b.updatedByName} · {formatDateTime(b.updatedAt)}</dd>
        </dl>
      )}
      {edit && (
        <form onSubmit={save} className="flex flex-col gap-gutter-sm">
          <FormError error={err} />
          <Field label="Goal: what result do you want?" htmlFor="br-goal"><textarea id="br-goal" rows={2} maxLength={1000} value={f.goal} onChange={set('goal')} className="jt-input" /></Field>
          <Field label="Scope: what should be built or done?" htmlFor="br-scope"><textarea id="br-scope" rows={4} maxLength={4000} value={f.scope} onChange={set('scope')} className="jt-input" /></Field>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-sm">
            <Field label="Budget range" htmlFor="br-budget"><input id="br-budget" maxLength={80} value={f.budgetText} onChange={set('budgetText')} placeholder="₹5-8 Lakh" className="jt-input" /></Field>
            <Field label="Timeline" htmlFor="br-time"><input id="br-time" maxLength={120} value={f.timelineText} onChange={set('timelineText')} placeholder="Live by April" className="jt-input" /></Field>
          </div>
          <fieldset className="flex flex-col gap-gutter-xs">
            <legend className="font-label text-label-md text-light-on-surface">Attachments (links to Google Drive, Dropbox or OneDrive)</legend>
            {f.links.map((l, i) => (
              <div key={i} className="grid grid-cols-[1fr,2fr,auto] gap-gutter-xs">
                <input aria-label={`Attachment ${i + 1} name`} value={l.label} maxLength={80} placeholder="Name" className="jt-input"
                  onChange={(e) => setF((x) => ({ ...x, links: x.links.map((y, j) => (j === i ? { ...y, label: e.target.value } : y)) }))} />
                <input aria-label={`Attachment ${i + 1} link`} value={l.url} maxLength={500} placeholder="https://…" className="jt-input" inputMode="url"
                  onChange={(e) => setF((x) => ({ ...x, links: x.links.map((y, j) => (j === i ? { ...y, url: e.target.value } : y)) }))} />
                <button type="button" aria-label={`Remove attachment ${i + 1}`} onClick={() => setF((x) => ({ ...x, links: x.links.filter((_, j) => j !== i) }))} className="jt-btn-soft"><Icon name="close" /></button>
              </div>
            ))}
            {f.links.length < 10 && <button type="button" onClick={() => setF((x) => ({ ...x, links: [...x.links, { label: '', url: '' }] }))} className="jt-btn-soft self-start"><Icon name="add" />Add Link</button>}
            <p className="font-body text-body-sm text-light-on-surface-variant">Share the file so Jaipur Technology can open it. Don't paste passwords or bank details.</p>
          </fieldset>
          <div className="flex gap-gutter-xs">
            <button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Saving…' : 'Save Brief'}</button>
            <button type="button" onClick={() => setEdit(false)} className="jt-btn-soft">Cancel</button>
          </div>
        </form>
      )}
    </section>
  );
}

function ProposalCard({ p, who, onChanged }) {
  const toast = useToast();
  const [decline, setDecline] = useState(false);
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const live = p.status === 'sent';
  async function act(fn, msg) {
    setBusy(true); setErr('');
    try { const out = await fn(); toast(msg); setDecline(false); onChanged(out); } catch (x) { setErr(x.message); toast(x.message, 'error'); } finally { setBusy(false); }
  }
  return (
    <article aria-label={`Proposal version ${p.version}`} className={`rounded-lg border p-gutter-md flex flex-col gap-gutter-sm ${live ? 'border-light-primary/50 bg-light-surface-container-lowest' : 'border-light-outline-variant opacity-90'}`}>
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <h4 className="font-label text-label-lg text-light-on-surface">Proposal v{p.version}</h4>
        <StatusBadge status={p.expired ? 'expired' : p.status} />
      </div>
      <div className="flex flex-wrap gap-x-gutter-lg gap-y-1 font-body text-body-sm">
        <span><span className="text-light-on-surface-variant">Price </span><span className="font-mono tabular-nums font-semibold">{p.priceText}</span></span>
        {p.timelineText && <span><span className="text-light-on-surface-variant">Timeline </span>{p.timelineText}</span>}
        {p.validUntil && <span><span className="text-light-on-surface-variant">Valid until </span>{formatDate(p.validUntil)}</span>}
      </div>
      <p className="font-body text-body-sm text-light-on-surface whitespace-pre-line">{p.scope}</p>
      <ShowMore items={p.milestones} label="milestones">{(visible) => (
        <ol className="flex flex-col gap-1 font-body text-body-sm list-decimal pl-gutter-lg">
          {visible.map((m, i) => (
            <li key={i}><span className="text-light-on-surface">{m.title}</span>
              <span className="text-light-on-surface-variant">{m.dueOn ? ` · by ${formatDate(m.dueOn)}` : ''}{m.amountText ? ` · ${m.amountText}` : ''}</span></li>
          ))}
        </ol>
      )}</ShowMore>
      {p.terms && <p className="font-body text-body-sm text-light-on-surface-variant whitespace-pre-line"><span className="font-label">Terms: </span>{p.terms}</p>}
      {p.declineReason && <p className="font-body text-body-sm text-light-on-surface-variant"><span className="font-label">Declined because: </span>{p.declineReason}</p>}
      {p.project && <Link to={who === 'customer' ? '/dashboard?tab=projects' : '/admin?tab=projects'} className="text-light-primary font-label text-label-md hover:underline self-start">Project {p.project.ref} started →</Link>}
      <p className="font-mono text-label-sm text-light-on-surface-variant">Sent by {p.createdByName} · {formatDateTime(p.createdAt)}</p>
      <FormError error={err} />
      {live && who === 'customer' && !decline && (
        <div className="flex flex-wrap gap-gutter-xs">
          <button type="button" disabled={busy || p.expired} onClick={() => {
            if (window.confirm(`Accept proposal v${p.version} for ${p.priceText}? Jaipur Technology will start the project with these ${p.milestones.length} milestones.`)) {
              act(() => decideProposal(p.id, 'accept'), 'Proposal accepted. Your project has started.');
            }
          }} className="jt-btn-primary"><Icon name="check" />Accept Proposal</button>
          <button type="button" disabled={busy} onClick={() => setDecline(true)} className="jt-btn-soft">Decline</button>
        </div>
      )}
      {live && who === 'customer' && p.expired && <p className="font-body text-body-sm text-light-error">This proposal has expired. Ask Jaipur Technology for a new one in the chat.</p>}
      {decline && (
        <form onSubmit={(e) => { e.preventDefault(); act(() => decideProposal(p.id, 'decline', reason), 'Proposal declined. Jaipur Technology will be in touch.'); }} className="flex flex-col gap-gutter-xs">
          <Field label="Why? (helps Jaipur Technology send a better one)" htmlFor={`dr-${p.id}`}>
            <textarea id={`dr-${p.id}`} rows={2} maxLength={1000} value={reason} onChange={(e) => setReason(e.target.value)} className="jt-input" required minLength={3} />
          </Field>
          <div className="flex gap-gutter-xs">
            <button type="submit" disabled={busy} className="jt-btn-secondary">Send Decline</button>
            <button type="button" onClick={() => setDecline(false)} className="jt-btn-soft">Back</button>
          </div>
        </form>
      )}
      {live && who === 'team' && (
        <button type="button" disabled={busy} onClick={() => window.confirm('Take this proposal back? The customer can no longer accept it.') && act(() => teamWithdrawProposal(p.id), 'Proposal taken back.')} className="jt-btn-soft self-start">Take Back</button>
      )}
    </article>
  );
}

const blankMilestone = () => ({ title: '', dueOn: '', amountText: '' });
function ProposalForm({ detail, onSent, onCancel }) {
  const toast = useToast();
  const last = detail.proposals.find((p) => p.status !== 'withdrawn');
  const [f, setF] = useState(() => ({
    scope: last?.scope || detail.brief?.scope || '', priceText: last?.priceText || '', timelineText: last?.timelineText || detail.brief?.timelineText || '',
    validUntil: '', terms: last?.terms || '', milestones: last?.milestones?.length ? last.milestones.map((m) => ({ ...blankMilestone(), ...m, dueOn: m.dueOn || '' })) : [blankMilestone(), blankMilestone()],
  }));
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const set = (k) => (e) => setF((x) => ({ ...x, [k]: e.target.value }));
  const setM = (i, k) => (e) => setF((x) => ({ ...x, milestones: x.milestones.map((m, j) => (j === i ? { ...m, [k]: e.target.value } : m)) }));
  async function send(e) {
    e.preventDefault(); setErr(''); setBusy(true);
    try { const out = await teamSendProposal(detail.id, f); toast(`Proposal sent to ${detail.user?.name || 'the customer'}.`); onSent(out); } catch (x) { setErr(x.message); } finally { setBusy(false); }
  }
  return (
    <form onSubmit={send} aria-label="New proposal" className="rounded-lg border border-light-primary/40 p-gutter-md flex flex-col gap-gutter-sm">
      <h4 className="font-label text-label-lg text-light-on-surface">{last ? 'Revised proposal' : 'New proposal'}</h4>
      <FormError error={err} />
      <Field label="Scope of work" htmlFor="pp-scope"><textarea id="pp-scope" rows={4} maxLength={6000} value={f.scope} onChange={set('scope')} className="jt-input" required /></Field>
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-gutter-sm">
        <Field label="Price" htmlFor="pp-price"><input id="pp-price" maxLength={60} value={f.priceText} onChange={set('priceText')} placeholder="₹4.5 Lakh + GST" className="jt-input" required /></Field>
        <Field label="Timeline" htmlFor="pp-time"><input id="pp-time" maxLength={120} value={f.timelineText} onChange={set('timelineText')} placeholder="8 weeks" className="jt-input" /></Field>
        <Field label="Valid until" htmlFor="pp-valid"><input id="pp-valid" type="date" value={f.validUntil} onChange={set('validUntil')} className="jt-input" /></Field>
      </div>
      <fieldset className="flex flex-col gap-gutter-xs">
        <legend className="font-label text-label-md text-light-on-surface">Milestones (become the project's milestones when accepted)</legend>
        {f.milestones.map((m, i) => (
          <div key={i} className="grid grid-cols-1 sm:grid-cols-[2fr,1fr,1fr,auto] gap-gutter-xs">
            <input aria-label={`Milestone ${i + 1}`} value={m.title} maxLength={160} onChange={setM(i, 'title')} placeholder={`Milestone ${i + 1}`} className="jt-input" />
            <input aria-label={`Milestone ${i + 1} due date`} type="date" value={m.dueOn} onChange={setM(i, 'dueOn')} className="jt-input" />
            <input aria-label={`Milestone ${i + 1} amount`} value={m.amountText} maxLength={40} onChange={setM(i, 'amountText')} placeholder="Amount (optional)" className="jt-input" />
            <button type="button" aria-label={`Remove milestone ${i + 1}`} onClick={() => setF((x) => ({ ...x, milestones: x.milestones.filter((_, j) => j !== i) }))} className="jt-btn-soft"><Icon name="close" /></button>
          </div>
        ))}
        {f.milestones.length < 20 && <button type="button" onClick={() => setF((x) => ({ ...x, milestones: [...x.milestones, blankMilestone()] }))} className="jt-btn-soft self-start"><Icon name="add" />Add Milestone</button>}
      </fieldset>
      <Field label="Terms (payment, support, what's not included)" htmlFor="pp-terms"><textarea id="pp-terms" rows={2} maxLength={2000} value={f.terms} onChange={set('terms')} className="jt-input" /></Field>
      <div className="flex gap-gutter-xs">
        <button type="submit" disabled={busy} className="jt-btn-primary"><Icon name="send" />{busy ? 'Sending…' : 'Send Proposal'}</button>
        <button type="button" onClick={onCancel} className="jt-btn-soft">Cancel</button>
      </div>
    </form>
  );
}

// The full panel. who: 'customer' | 'team'
export function EnquiryFlowPanel({ enquiryId, who, onChanged, onOpenThread }) {
  const toast = useToast();
  const [d, setD] = useState(null);
  const [err, setErr] = useState('');
  const [proposing, setProposing] = useState(false);
  const [ask, setAsk] = useState(false);
  const [questions, setQuestions] = useState(DISCOVERY_QUESTIONS);
  const load = useCallback(() => enquiryDetail(enquiryId).then(setD).catch((e) => setErr(e.message)), [enquiryId]);
  useEffect(() => { setD(null); setProposing(false); load(); }, [load]);
  const changed = (out) => { setD(out); setProposing(false); onChanged?.(out); };
  if (err) return <p className="text-light-error font-body text-body-md">{err}</p>;
  if (!d) return <p className="font-body text-body-sm text-light-on-surface-variant">Loading…</p>;
  const locked = ['accepted', 'closed', 'withdrawn'].includes(d.status);
  const canBrief = !locked;
  const live = d.proposals.find((p) => p.status === 'sent');
  async function chat() {
    try { onOpenThread(d.threadId || await openEnquiryChat(d.id)); } catch (x) { toast(x.message, 'error'); }
  }
  async function startDiscovery(e) {
    e.preventDefault();
    try { const out = await teamStartDiscovery(d.id, questions); toast('Questions sent in the enquiry chat.'); setAsk(false); changed(out); } catch (x) { toast(x.message, 'error'); }
  }
  return (
    <div className="flex flex-col gap-gutter-md">
      <FlowStepper status={d.status} />
      {who === 'customer' && d.status === 'gathering_details' && (
        <p className="rounded bg-light-secondary-container/50 p-gutter-md font-body text-body-sm text-light-on-surface">
          Jaipur Technology has questions for you in the chat. Answer them and fill in the brief, and they'll send you a proposal.
        </p>
      )}
      {who === 'customer' && live && (
        <p className="rounded bg-light-tertiary-container/40 p-gutter-md font-body text-body-sm text-light-on-surface">
          Your proposal is ready. Read it below, then accept it to start the project, or decline and say what to change.
        </p>
      )}
      <div className="flex flex-wrap gap-gutter-xs">
        <button type="button" onClick={chat} className="jt-btn-soft"><Icon name="chat" />{who === 'customer' ? 'Chat with Jaipur Technology' : 'Enquiry Chat'}</button>
        {who === 'team' && !locked && ['submitted', 'in_review', 'proposal_declined', 'quote_sent', 'gathering_details'].includes(d.status) && !ask && (
          <button type="button" onClick={() => setAsk(true)} className="jt-btn-soft"><Icon name="quiz" />{d.status === 'gathering_details' ? 'Ask More Questions' : 'Ask Scoping Questions'}</button>
        )}
        {who === 'team' && !locked && !proposing && <button type="button" onClick={() => setProposing(true)} className="jt-btn-primary"><Icon name="request_quote" />{d.proposals.some((p) => p.status !== 'withdrawn') ? 'Send Revised Proposal' : 'Send Proposal'}</button>}
        {who === 'team' && !locked && <ScheduleMeetingButton prefill={{ title: `${d.ref} call with ${d.company || d.user?.name}`, enquiryId: d.id, people: d.user ? [{ id: d.user.id, name: d.user.name, company: d.company }] : [] }} onDone={load} />}
        {who === 'customer' && !locked && <RequestMeetingButton prefill={{ title: `Call about ${d.item} (${d.ref})`, enquiryId: d.id }} onDone={load} />}
      </div>
      {ask && (
        <form onSubmit={startDiscovery} className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-xs">
          <Field label="Questions for the customer (sent in the enquiry chat)" htmlFor="disc-q">
            <textarea id="disc-q" rows={7} maxLength={4000} value={questions} onChange={(e) => setQuestions(e.target.value)} className="jt-input" />
          </Field>
          <div className="flex gap-gutter-xs">
            <button type="submit" className="jt-btn-primary">Send Questions</button>
            <button type="button" onClick={() => setAsk(false)} className="jt-btn-soft">Cancel</button>
          </div>
        </form>
      )}
      {d.meetings.length > 0 && (
        <div className="flex flex-col gap-gutter-xs">
          <h4 className="font-label text-label-lg text-light-on-surface">Meetings</h4>
          <ShowMore items={d.meetings} label="meetings">{(visible) => visible.map((m) => <MeetingMini key={m.id} m={m} />)}</ShowMore>
        </div>
      )}
      <BriefCard detail={d} canEdit={canBrief} onSaved={changed} who={who} />
      {proposing && <ProposalForm detail={d} onSent={changed} onCancel={() => setProposing(false)} />}
      <ShowMore items={d.proposals} label="proposals">{(visible) => visible.map((p) => <ProposalCard key={p.id} p={p} who={who} onChanged={changed} />)}</ShowMore>
      {who === 'customer' && d.proposals.length === 0 && !locked && (
        <p className="font-body text-body-sm text-light-on-surface-variant">No proposal yet. Jaipur Technology sends one once they understand what you need.</p>
      )}
    </div>
  );
}

export function EnquiryFlowModal({ enquiryId, who, onClose, onChanged, onOpenThread }) {
  return (
    <Modal open={!!enquiryId} title="Enquiry" onClose={onClose}>
      {enquiryId && <EnquiryFlowPanel enquiryId={enquiryId} who={who} onChanged={onChanged} onOpenThread={onOpenThread} />}
    </Modal>
  );
}
