// Shared pieces for the v0.6 B2B screens: page intro, deal progress, growth chart,
// problem and engineer forms, and the printable MOU.
import { useState } from 'react';
import Icon from './Icon.jsx';
import { Field, FormError } from './Field.jsx';
import { StatusBadge } from './Badges.jsx';
import { useToast } from './Toast.jsx';
import { formatDate, rupees, rupeesShort } from '../lib/format.js';
import { DEAL_STEPS, ENGINEER_PURPOSES, PROBLEM_CATEGORIES, requestEngineer, submitProblem } from '../lib/b2b.js';

export function PageIntro({ eyebrow, title, text, children }) {
  return (
    <section className="flex flex-col md:flex-row md:items-end justify-between gap-gutter-lg animate-fade-up">
      <div className="flex flex-col gap-gutter-sm max-w-3xl">
        {eyebrow && <span className="font-mono text-label-sm text-light-primary">{eyebrow}</span>}
        <h1 className="font-headline text-headline-lg text-light-on-surface">{title}</h1>
        {text && <p className="font-body text-body-md text-light-on-surface-variant text-pretty">{text}</p>}
      </div>
      {children}
    </section>
  );
}

// Offer → MOU → work → quality → handed over → complete
export function DealStepper({ status }) {
  const order = DEAL_STEPS.map(([k]) => k);
  const at = status === 'completed' ? order.length : Math.max(0, order.indexOf(status));
  if (status === 'cancelled' || status === 'draft') return <StatusBadge status={status} />;
  return (
    <ol className="flex flex-wrap items-center gap-1" aria-label="Deal progress">
      {DEAL_STEPS.map(([k, label], i) => (
        <li key={k} className="flex items-center gap-1">
          <span className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full font-label text-label-sm ${i < at ? 'bg-success/10 text-success' : i === at ? 'bg-light-primary text-light-on-primary' : 'bg-light-surface-container-low text-light-on-surface-variant'}`}>
            {i < at && <Icon name="check" className="text-[14px]" />}{label}
          </span>
          {i < DEAL_STEPS.length - 1 && <span className="w-2 h-px bg-light-outline-variant" aria-hidden />}
        </li>
      ))}
    </ol>
  );
}

// A small line chart from [{x, y}] with no axes; values are drawn as given
export function LineChart({ points, height = 120, label, format = (v) => v, tone = 'text-light-primary' }) {
  const pts = (points || []).filter((p) => p.y !== null && p.y !== undefined);
  if (pts.length < 2) return <p className="font-body text-body-sm text-light-on-surface-variant">Add at least two months to see the line.</p>;
  const w = 320; const pad = 8;
  const ys = pts.map((p) => Number(p.y)); const min = Math.min(...ys); const max = Math.max(...ys);
  const sx = (i) => pad + (i * (w - 2 * pad)) / (pts.length - 1);
  const sy = (v) => height - pad - ((v - min) / (max - min || 1)) * (height - 2 * pad);
  const d = pts.map((p, i) => `${i ? 'L' : 'M'}${sx(i).toFixed(1)},${sy(Number(p.y)).toFixed(1)}`).join(' ');
  return (
    <figure className="flex flex-col gap-gutter-xs">
      <svg viewBox={`0 0 ${w} ${height}`} className={`w-full h-auto ${tone}`} role="img" aria-label={label}>
        <path d={`${d} L${sx(pts.length - 1)},${height - pad} L${sx(0)},${height - pad} Z`} fill="currentColor" opacity="0.08" />
        <path d={d} fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinejoin="round" strokeLinecap="round" />
        {pts.map((p, i) => <circle key={i} cx={sx(i)} cy={sy(Number(p.y))} r={i === pts.length - 1 ? 4 : 2.5} fill="currentColor" />)}
      </svg>
      <figcaption className="flex justify-between font-mono text-label-sm text-light-on-surface-variant">
        <span>{pts[0].x}: {format(pts[0].y)}</span><span>{pts[pts.length - 1].x}: {format(pts[pts.length - 1].y)}</span>
      </figcaption>
    </figure>
  );
}

export function GrowthBadges({ growth }) {
  if (!growth) return null;
  const items = [['revenuePct', 'Revenue'], ['teamPct', 'Team'], ['clientsPct', 'Clients']].filter(([k]) => growth[k] !== null && growth[k] !== undefined);
  if (!items.length) return null;
  return (
    <div className="flex flex-wrap gap-gutter-xs">
      {items.map(([k, label]) => (
        <span key={k} className={`inline-flex items-center gap-1 px-gutter-sm py-0.5 rounded-full font-label text-label-sm ${growth[k] >= 0 ? 'bg-success/10 text-success' : 'bg-light-error-container text-light-on-error-container'}`}>
          <Icon name={growth[k] >= 0 ? 'trending_up' : 'trending_down'} className="text-[14px]" />{label} {growth[k] > 0 ? '+' : ''}{growth[k]}%
        </span>
      ))}
    </div>
  );
}

export function ProblemForm({ onSaved, onCancel }) {
  const toast = useToast();
  const [f, setF] = useState({ title: '', details: '', category: 'hardware', nature: 'operational', urgency: 'normal', budgetText: '', neededBy: '' });
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  async function submit(e) {
    e.preventDefault(); setBusy(true); setError('');
    try { const p = await submitProblem(f); toast(`${p.ref} sent to Jaipur Technology.`); onSaved?.(p); } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  return (
    <form onSubmit={submit} className="jt-card p-gutter-lg flex flex-col gap-gutter-md">
      <p className="font-body text-body-sm text-light-on-surface-variant">Only Jaipur Technology reads this. We find the fix from the businesses in our group and come back with one offer.</p>
      <FormError error={error} />
      <Field label="What's the problem, in one line?" htmlFor="pb-title"><input id="pb-title" required minLength={5} maxLength={160} value={f.title} onChange={set('title')} className="jt-input" placeholder="Our CNC machine stops on the night shift" /></Field>
      <Field label="Tell us more" htmlFor="pb-details" hint="What happens, since when, and what it costs you."><textarea id="pb-details" required minLength={20} maxLength={4000} rows={5} value={f.details} onChange={set('details')} className="jt-input" /></Field>
      <div className="grid grid-cols-1 md:grid-cols-3 gap-gutter-md">
        <Field label="Kind of problem" htmlFor="pb-cat"><select id="pb-cat" value={f.category} onChange={set('category')} className="jt-input">{PROBLEM_CATEGORIES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
        <Field label="Does it stop or slow daily work?" htmlFor="pb-nature">
          <select id="pb-nature" value={f.nature} onChange={set('nature')} className="jt-input"><option value="operational">Yes, it affects operations</option><option value="non_operational">No, but we want it solved</option></select>
        </Field>
        <Field label="How urgent?" htmlFor="pb-urg"><select id="pb-urg" value={f.urgency} onChange={set('urgency')} className="jt-input"><option value="low">Low</option><option value="normal">Normal</option><option value="high">High</option><option value="critical">Critical</option></select></Field>
        <Field label="Budget (optional)" htmlFor="pb-budget"><input id="pb-budget" maxLength={80} value={f.budgetText} onChange={set('budgetText')} className="jt-input" placeholder="₹2 Lakh" /></Field>
        <Field label="Needed by (optional)" htmlFor="pb-by"><input id="pb-by" type="date" value={f.neededBy} onChange={set('neededBy')} className="jt-input" /></Field>
      </div>
      <div className="flex justify-end gap-gutter-sm">
        {onCancel && <button type="button" onClick={onCancel} className="jt-btn-secondary">Cancel</button>}
        <button type="submit" disabled={busy} className="jt-btn-primary"><Icon name="send" />{busy ? 'Sending…' : 'Send to Jaipur Technology'}</button>
      </div>
    </form>
  );
}

export function EngineerForm({ dealId, onSaved, onCancel }) {
  const toast = useToast();
  const [f, setF] = useState({ purpose: 'inspection', details: '', city: '', siteAddress: '', preferredOn: '', dealId: dealId || '' });
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  async function submit(e) {
    e.preventDefault(); setBusy(true); setError('');
    try { const r = await requestEngineer(f); toast(`${r.ref}: Jaipur Technology will book an engineer.`); onSaved?.(r); } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  return (
    <form onSubmit={submit} className="jt-card p-gutter-lg flex flex-col gap-gutter-md">
      <p className="font-body text-body-sm text-light-on-surface-variant">A qualified Jaipur Technology engineer visits, does the work or checks it, and writes a report you keep.</p>
      <FormError error={error} />
      <div className="grid grid-cols-1 md:grid-cols-3 gap-gutter-md">
        <Field label="What for?" htmlFor="en-purpose"><select id="en-purpose" value={f.purpose} onChange={set('purpose')} className="jt-input">{ENGINEER_PURPOSES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
        <Field label="City" htmlFor="en-city"><input id="en-city" required minLength={2} maxLength={80} value={f.city} onChange={set('city')} className="jt-input" placeholder="Jaipur" /></Field>
        <Field label="Preferred day (optional)" htmlFor="en-day"><input id="en-day" type="date" value={f.preferredOn} onChange={set('preferredOn')} className="jt-input" /></Field>
      </div>
      <Field label="What should the engineer do?" htmlFor="en-details"><textarea id="en-details" required minLength={10} maxLength={2000} rows={3} value={f.details} onChange={set('details')} className="jt-input" /></Field>
      <Field label="Site address (optional)" htmlFor="en-addr"><input id="en-addr" maxLength={400} value={f.siteAddress} onChange={set('siteAddress')} className="jt-input" /></Field>
      <div className="flex justify-end gap-gutter-sm">
        {onCancel && <button type="button" onClick={onCancel} className="jt-btn-secondary">Cancel</button>}
        <button type="submit" disabled={busy} className="jt-btn-primary"><Icon name="engineering" />{busy ? 'Sending…' : 'Request an Engineer'}</button>
      </div>
    </form>
  );
}

// The MOU between Jaipur Technology and one side. A template to print, sign and upload.
export function MouPaper({ deal }) {
  const buyer = deal.side === 'buyer';
  const company = deal.company?.name || 'Jaipur Technology';
  const party = deal.party?.business || deal.party?.company || deal.party?.name;
  const amount = buyer ? deal.priceRupees : deal.payoutRupees;
  const today = formatDate(new Date());
  const checks = deal.checks || [];
  return (
    <article className="mou-paper bg-white text-black max-w-[800px] mx-auto p-10 flex flex-col gap-4 font-body text-[14px] leading-relaxed print:p-0">
      <header className="flex flex-col gap-1 text-center">
        <h1 className="text-[22px] font-semibold">Memorandum of Understanding</h1>
        <p>{deal.ref} · {deal.title}</p>
      </header>
      <p>This Memorandum of Understanding is made on <b>{today}</b> between <b>{company}</b>{deal.company?.gstin ? ` (GSTIN ${deal.company.gstin})` : ''}, Jaipur ("Jaipur Technology"), and <b>{party}</b> ("the {buyer ? 'Client' : 'Supplier'}").</p>
      <h2 className="font-semibold text-[16px]">1. What this covers</h2>
      <p className="whitespace-pre-line">{deal.summary || deal.title}</p>
      <h2 className="font-semibold text-[16px]">2. Jaipur Technology in the middle</h2>
      <p>{buyer
        ? 'The Client places this work with Jaipur Technology. Jaipur Technology arranges it through a quality-checked business in its group and stays responsible to the Client for the result.'
        : 'Jaipur Technology places this work with the Supplier for one of its clients. The Supplier works to Jaipur Technology and reports to it on progress.'}</p>
      <h2 className="font-semibold text-[16px]">3. Price and payment</h2>
      <p>{buyer
        ? <>The Client pays Jaipur Technology <b>{rupees(amount)}</b> plus applicable taxes, as invoiced by Jaipur Technology.</>
        : <>Jaipur Technology pays the Supplier <b>{rupees(amount)}</b> plus applicable taxes: the Supplier's quote of {rupees(deal.quoteRupees)} less Jaipur Technology's {deal.commissionPct}% commission, after the work passes Jaipur Technology's quality checks and is handed over.</>}
        {deal.timelineText ? <> The work is planned to take <b>{deal.timelineText}</b>.</> : null}</p>
      <h2 className="font-semibold text-[16px]">4. Quality</h2>
      <p>A Jaipur Technology engineer checks the work before hand-over{checks.length ? ', including:' : '.'}</p>
      {checks.length > 0 && <ul className="list-disc pl-6">{checks.map((c) => <li key={c.id}>{c.item}</li>)}</ul>}
      <h2 className="font-semibold text-[16px]">5. Confidentiality</h2>
      <p>Both parties keep the terms of this deal, including prices, confidential, except where the law requires otherwise.</p>
      <h2 className="font-semibold text-[16px]">6. Disputes</h2>
      <p>The parties will first try to settle any dispute by talking. Courts in Jaipur, Rajasthan have jurisdiction.</p>
      <div className="grid grid-cols-2 gap-10 pt-10">
        {[company, party].map((n) => (
          <div key={n} className="flex flex-col gap-1">
            <div className="h-16 border-b border-black" />
            <p className="font-semibold">For {n}</p>
            <p>Name, designation, date and seal</p>
          </div>
        ))}
      </div>
      <p className="text-[12px] text-gray-600 pt-6 print:hidden">This is a template made from the deal's terms. Have your legal adviser check it before signing. After signing, scan it and add the link to the signed copy in the portal.</p>
    </article>
  );
}

export const money = { full: rupees, short: rupeesShort };
