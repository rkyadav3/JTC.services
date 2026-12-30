// Plans and prices of an offering (v0.9, Rules R19). A business sees only its own kind's prices;
// the team can look at each kind's; only the Superadmin changes them.
import { useCallback, useEffect, useState } from 'react';
import Icon from './Icon.jsx';
import Segmented from './Segmented.jsx';
import { Field, FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import AudiencePicker from './AudiencePicker.jsx';
import { useAuth } from '../lib/auth.jsx';
import { isTeam } from '../lib/platform.js';
import {
  adminDeletePlan, adminSavePlan, adminSetPlanUsage, ALL_AUDIENCES, AUDIENCES, AUDIENCE_SHORT, BILLING, BILLING_PER, GST_RATES, offeringPlans, providerLabel, rupees,
} from '../lib/offerings.js';

export const audienceName = (a) => (AUDIENCES.find(([v]) => v === a) || [a, a])[1];

// How the price reads, with GST spelled out either way
export function PriceLines({ plan, big = true }) {
  const per = BILLING_PER[plan.billing];
  return (
    <div className="flex flex-col gap-0.5">
      <p className={big ? 'font-headline text-headline-md text-light-on-surface tabular-nums' : 'font-title text-title-md text-light-on-surface tabular-nums'}>
        {rupees(plan.price)}{per && <span className="font-body text-body-md text-light-on-surface-variant"> {per}</span>}
      </p>
      <p className="font-body text-body-sm text-light-on-surface-variant tabular-nums">
        {plan.gstPct === 0 ? 'No GST on this plan'
          : plan.includesGst ? `Includes ${plan.gstPct}% GST (${rupees(plan.gst)}). Before GST: ${rupees(plan.base)}`
            : `Plus ${plan.gstPct}% GST (${rupees(plan.gst)}). Total with GST: ${rupees(plan.total)}`}
      </p>
      {plan.setupFee > 0 && <p className="font-body text-body-sm text-light-on-surface-variant tabular-nums">One-time setup: {rupees(plan.setupFee)}{plan.gstPct > 0 ? (plan.includesGst ? ' including GST' : ' plus GST') : ''}</p>}
      {plan.minMonths && <p className="font-body text-body-sm text-light-on-surface-variant">Minimum term: {plan.minMonths} month{plan.minMonths > 1 ? 's' : ''}</p>}
      <UsageLines plan={plan} />
    </div>
  );
}

// Price by users and data (R33.1): what each extra user and each extra GB costs, beyond what the plan includes
export function usageText(plan) {
  const per = BILLING_PER[plan.billing] ? ` ${BILLING_PER[plan.billing]}` : '';
  const gst = plan.gstPct === 0 ? '' : plan.includesGst ? ', GST included' : ', plus GST';
  const out = [];
  if (plan.perUser != null) out.push(`${rupees(plan.perUser)}${per} for each user${plan.includedUsers ? ` after the first ${plan.includedUsers}` : ''}${gst}`);
  if (plan.perGb != null) out.push(`${rupees(plan.perGb)}${per} for each GB of data${plan.includedGb ? ` after the first ${plan.includedGb} GB` : ''}${gst}`);
  return out;
}
function UsageLines({ plan }) {
  const t = usageText(plan);
  if (!t.length) return null;
  return <ul className="flex flex-col">{t.map((x) => <li key={x} className="font-body text-body-sm text-light-on-surface tabular-nums flex items-start gap-gutter-xs"><Icon name="add" className="text-[16px] text-light-primary mt-0.5 shrink-0" />{x}</li>)}</ul>;
}

export function PlanCards({ plans, empty }) {
  if (!plans.length) return <p className="font-body text-body-md text-light-on-surface-variant">{empty}</p>;
  return (
    <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-gutter-md">
      {plans.map((p) => (
        <article key={p.id} className="rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col gap-gutter-sm">
          <div className="flex flex-col">
            <h3 className="font-title text-title-md text-light-on-surface">{p.planName}</h3>
            <span className="font-label text-label-md text-light-primary">by {providerLabel(p.providerName)}</span>
          </div>
          <PriceLines plan={p} />
          {p.features.length > 0 && (
            <ul className="flex flex-col gap-1">
              {p.features.map((f) => <li key={f} className="flex items-start gap-gutter-xs font-body text-body-sm"><Icon name="check" className="text-[18px] text-success shrink-0" />{f}</li>)}
            </ul>
          )}
          {p.note && <p className="font-body text-body-sm text-light-on-surface-variant">{p.note}</p>}
        </article>
      ))}
    </div>
  );
}

// "Plans & Prices" on an offering's own page
export function OfferingPrices({ item }) {
  const { user } = useAuth();
  const team = isTeam(user);
  const [plans, setPlans] = useState(undefined);
  const [who, setWho] = useState(team ? 'client' : user?.access?.audience || 'client');
  useEffect(() => { offeringPlans(item.id).then(setPlans).catch(() => setPlans([])); }, [item.id]);
  if (plans === undefined || plans === null) return null; // loading, or the price list is not set up yet
  const mine = team ? plans.filter((p) => p.audience === who) : plans.filter((p) => p.active);
  return (
    <section id="prices" className="jt-section-card scroll-mt-24">
      <div className="flex flex-wrap items-end justify-between gap-gutter-md">
        <div className="flex flex-col gap-gutter-xs">
          <h2 className="font-headline text-headline-md text-light-on-surface">Plans & Prices</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">
            {team ? 'You see each kind of business’s price. Each business sees only its own.' : `Prices for ${audienceName(user?.access?.audience || 'client').toLowerCase()}.`}
          </p>
        </div>
        {team && <Segmented value={who} onChange={setWho} options={AUDIENCES.map(([v]) => [v, AUDIENCE_SHORT[v]])} />}
      </div>
      <PlanCards plans={mine} empty={team ? `No price set for ${audienceName(who).toLowerCase()} yet.` : 'Price not set yet. Send an enquiry below and Jaipur Technology will quote you.'} />
    </section>
  );
}

const BLANK = { providerName: '', planName: 'Standard', price: '', billing: 'monthly', gstPct: 18, includesGst: false, setupFee: '', minMonths: '', features: '', note: '', active: true, audiences: ALL_AUDIENCES, perUser: '', includedUsers: '', perGb: '', includedGb: '' };

// Superadmin: every kind's plans for one offering, with add, edit and delete
export function PricesManager({ item }) {
  const toast = useToast();
  const { user } = useAuth();
  const isSuper = user?.role === 'superadmin';
  const [plans, setPlans] = useState(undefined);
  const [form, setForm] = useState(null);
  const [err, setErr] = useState('');
  const load = useCallback(() => offeringPlans(item.id).then(setPlans).catch((e) => { setErr(e.message); setPlans([]); }), [item.id]);
  useEffect(() => { load(); }, [load]);

  async function save(e) {
    e.preventDefault(); setErr('');
    try {
      const { perUser, includedUsers, perGb, includedGb, ...plan } = form;
      const saved = await adminSavePlan({ ...plan, itemId: item.id, minMonths: form.minMonths === '' ? null : form.minMonths });
      // The user and data rates go on every copy the save made (one for each kind of business); empty switches them off
      const usage = { perUser: String(perUser ?? '').trim(), includedUsers: String(includedUsers ?? '').trim(), perGb: String(perGb ?? '').trim(), includedGb: String(includedGb ?? '').trim() };
      const had = form.id && (plans.find((x) => x.id === form.id)?.perUser != null || plans.find((x) => x.id === form.id)?.perGb != null);
      if (usage.perUser || usage.perGb || had) {
        for (const r of saved || []) await adminSetPlanUsage({ id: r.id, ...usage }).catch((e3) => { throw new Error(/function|schema|PGRST202/i.test(e3.message) ? 'The price is saved. Prices by users and data work after Jaipur Technology’s next database update.' : e3.message); });
      }
      toast(form.id ? 'Price saved.' : 'Price added.'); setForm(null); load();
    } catch (e2) { setErr(e2.message); }
  }
  async function remove(p) {
    if (!window.confirm(`Delete the ${p.planName} price for ${audienceName(p.audience).toLowerCase()}?`)) return;
    try { await adminDeletePlan(p.id); toast('Price deleted.'); load(); } catch (e) { toast(e.message, 'error'); }
  }

  if (plans === undefined) return <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>;
  if (plans === null) return <p className="font-body text-body-md text-light-on-surface-variant">The price list opens after the v0.9 database update is run.</p>;
  const set = (k) => (e) => setForm({ ...form, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value });

  return (
    <div className="flex flex-col gap-gutter-md">
      {!form && (
        <>
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {AUDIENCES.map(([a, label]) => {
              const mine = plans.filter((p) => p.audience === a);
              return (
                <li key={a} className="py-gutter-sm flex flex-col gap-gutter-xs">
                  <p className="font-label text-label-lg text-light-on-surface">{label}{!item.audiences?.includes(a) && <span className="ml-gutter-xs font-body text-body-sm text-light-on-surface-variant">(this offering is not shown to them)</span>}</p>
                  {mine.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">Price not set yet</p>}
                  {mine.map((p) => (
                    <div key={p.id} className={`flex flex-wrap items-start justify-between gap-gutter-sm ${p.active ? '' : 'opacity-60'}`}>
                      <div className="flex flex-col"><span className="font-body text-body-md">{p.planName} · by {providerLabel(p.providerName)}{!p.active && ' (switched off)'}</span><PriceLines plan={p} big={false} /></div>
                      {isSuper && (
                        <div className="flex gap-gutter-sm">
                          <button type="button" onClick={() => setForm({ ...p, price: String(p.price), setupFee: p.setupFee ? String(p.setupFee) : '', minMonths: p.minMonths ?? '', features: p.features.join('\n'), perUser: p.perUser ?? '', includedUsers: p.includedUsers ?? '', perGb: p.perGb ?? '', includedGb: p.includedGb ?? '' })} className="jt-btn-soft">Edit</button>
                          <button type="button" onClick={() => remove(p)} aria-label={`Delete ${p.planName} for ${label}`} className="jt-btn-secondary text-light-error"><Icon name="delete" /></button>
                        </div>
                      )}
                    </div>
                  ))}
                </li>
              );
            })}
          </ul>
          {isSuper && <button type="button" onClick={() => setForm({ ...BLANK, providerName: item.providerName || '' })} className="jt-btn-primary self-start"><Icon name="add" />Add a Price</button>}
          {!isSuper && <p className="font-body text-body-sm text-light-on-surface-variant">Only the Superadmin can change prices.</p>}
        </>
      )}
      {form && (
        <form onSubmit={save} className="flex flex-col gap-gutter-md">
          {form.id
            ? <p className="font-body text-body-md">For <b>{audienceName(form.audience)}</b></p>
            : <AudiencePicker id="pl-aud" legend="For which kinds of business" value={form.audiences} onChange={(v) => setForm({ ...form, audiences: v })}
                hint="Each kind gets its own copy of this price, so you can change one later without the others." />}
          <Field label="Offered by" htmlFor="pl-provider" hint="Leave empty for Jaipur Technology, or the vendor's name. The same offering can have a Jaipur Technology price and a vendor's price.">
            <input id="pl-provider" maxLength={120} value={form.providerName} onChange={set('providerName')} className="jt-input" placeholder="Jaipur Technology" />
          </Field>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
            <Field label="Plan name" htmlFor="pl-name"><input id="pl-name" required maxLength={60} value={form.planName} onChange={set('planName')} className="jt-input" placeholder="Standard" /></Field>
            <Field label="Price (₹)" htmlFor="pl-price"><input id="pl-price" required inputMode="decimal" value={form.price} onChange={set('price')} className="jt-input" placeholder="4999" /></Field>
            <Field label="Billing" htmlFor="pl-billing"><select id="pl-billing" value={form.billing} onChange={set('billing')} className="jt-input">{BILLING.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
            <Field label="GST rate" htmlFor="pl-gst"><select id="pl-gst" value={form.gstPct} onChange={(e) => setForm({ ...form, gstPct: Number(e.target.value) })} className="jt-input">{GST_RATES.map((g) => <option key={g} value={g}>{g}%</option>)}</select></Field>
          </div>
          <label className="inline-flex items-center gap-gutter-xs font-body text-body-md"><input id="pl-incl" type="checkbox" className="rounded" checked={form.includesGst} onChange={set('includesGst')} />The price already includes GST</label>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
            <Field label="One-time setup fee (₹, optional)" htmlFor="pl-setup"><input id="pl-setup" inputMode="decimal" value={form.setupFee} onChange={set('setupFee')} className="jt-input" placeholder="0" /></Field>
            <Field label="Minimum term in months (optional)" htmlFor="pl-min"><input id="pl-min" type="number" min={1} max={120} value={form.minMonths} onChange={set('minMonths')} className="jt-input" /></Field>
          </div>
          <fieldset className="rounded-lg bg-light-surface-container-low p-gutter-md flex flex-col gap-gutter-sm">
            <legend className="font-title text-title-md text-light-on-surface px-1">Price by users and data (optional)</legend>
            <p className="font-body text-body-sm text-light-on-surface-variant">For software priced by how many people use it and how much data it holds. Each rate is added to the price above for every billing period, with GST as above. Leave a rate empty if the plan isn’t priced that way.</p>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
              <Field label="Price per extra user (₹)" htmlFor="pl-peruser"><input id="pl-peruser" inputMode="decimal" value={form.perUser} onChange={set('perUser')} className="jt-input" placeholder="Not used" /></Field>
              <Field label="Users included in the price" htmlFor="pl-incusers"><input id="pl-incusers" type="number" min={0} max={100000} value={form.includedUsers} onChange={set('includedUsers')} className="jt-input" placeholder="0" /></Field>
              <Field label="Price per extra GB of data (₹)" htmlFor="pl-pergb"><input id="pl-pergb" inputMode="decimal" value={form.perGb} onChange={set('perGb')} className="jt-input" placeholder="Not used" /></Field>
              <Field label="Data included in the price (GB)" htmlFor="pl-incgb"><input id="pl-incgb" type="number" min={0} max={1000000} value={form.includedGb} onChange={set('includedGb')} className="jt-input" placeholder="0" /></Field>
            </div>
          </fieldset>
          <Field label="What the plan includes (one a line)" htmlFor="pl-features"><textarea id="pl-features" rows={3} maxLength={1000} value={form.features} onChange={set('features')} className="jt-input" /></Field>
          <Field label="Note (optional)" htmlFor="pl-note"><input id="pl-note" maxLength={300} value={form.note} onChange={set('note')} className="jt-input" placeholder="Introductory price till March" /></Field>
          <label className="inline-flex items-center gap-gutter-xs font-body text-body-md"><input type="checkbox" className="rounded" checked={form.active} onChange={set('active')} />Shown to businesses</label>
          <FormError error={err} />
          <div className="flex justify-end gap-gutter-sm">
            <button type="button" onClick={() => { setForm(null); setErr(''); }} className="jt-btn-secondary">Back</button>
            <button type="submit" className="jt-btn-primary">{form.id ? 'Save Price' : 'Add Price'}</button>
          </div>
        </form>
      )}
      {!form && <FormError error={err} />}
    </div>
  );
}
