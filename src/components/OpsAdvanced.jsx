// Operations Center → Offerings → Advanced (v0.9, Rules R21): invite-only offerings and bundles.
// The Superadmin adds offerings, bundles several into one, switches them on or off, and invites single
// profiles, each with an optional price and note just for them. Staff can look. Nothing is emailed.
import { useCallback, useEffect, useState } from 'react';
import Icon from './Icon.jsx';
import { Modal } from './Drawer.jsx';
import { Field, FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { timeAgo } from '../lib/format.js';
import {
  adminDeleteAdvanced, adminInviteAdvanced, adminRevokeAdvanced, adminSaveAdvanced, adminSetAdvancedRequest, advancedInvites, advancedOfferings,
  advancedRequests, BILLING, BILLING_PER, GST_RATES, providerLabel, rupees,
} from '../lib/offerings.js';

const BLANK = { kind: 'single', title: '', body: '', icon: 'workspace_premium', providerName: '', price: '', billing: 'one_time', gstPct: 18, includesGst: false, active: true, items: [] };
const priceText = (price, billing, gstPct, incl) => (price === null || price === undefined || price === '' ? 'Price on request'
  : `${rupees(price)}${BILLING_PER[billing] ? ` ${BILLING_PER[billing]}` : ''}${Number(gstPct) === 0 ? ', no GST' : incl ? ` incl. ${gstPct}% GST` : ` + ${gstPct}% GST`}`);

function Switch({ on, onClick, label, disabled }) {
  return (
    <button type="button" role="switch" aria-checked={on} aria-label={label} disabled={disabled} onClick={onClick}
      className={`relative inline-flex h-6 w-11 shrink-0 items-center rounded-full transition-colors duration-state-change disabled:opacity-50 ${on ? 'bg-success' : 'bg-light-outline-variant'}`}>
      <span className={`inline-block h-5 w-5 rounded-full bg-white shadow transition-transform duration-state-change ${on ? 'translate-x-[22px]' : 'translate-x-0.5'}`} />
    </button>
  );
}

export default function AdvancedPanel({ tabs }) {
  const toast = useToast();
  const { user } = useAuth();
  const isSuper = user?.role === 'superadmin';
  const [list, setList] = useState(undefined);
  const [invites, setInvites] = useState([]);
  const [requests, setRequests] = useState([]);
  const [form, setForm] = useState(null);
  const [inviting, setInviting] = useState(null);
  const [err, setErr] = useState('');

  const load = useCallback(async () => {
    try {
      const [l, i, r] = await Promise.all([advancedOfferings(), advancedInvites(), advancedRequests()]);
      setList(l); setInvites(i || []); setRequests(r || []);
    } catch (e) { setErr(e.message); setList([]); }
  }, []);
  useEffect(() => { load(); }, [load]);

  const singles = (list || []).filter((o) => o.kind === 'single');
  const byId = Object.fromEntries((list || []).map((o) => [o.id, o]));

  async function save(e) {
    e.preventDefault(); setErr('');
    try {
      await adminSaveAdvanced({ ...form, price: form.price === '' || form.price === null ? '' : String(form.price) });
      toast(form.id ? 'Saved.' : form.kind === 'bundle' ? 'Bundle added.' : 'Advanced offering added.'); setForm(null); load();
    } catch (e2) { setErr(e2.message); }
  }
  async function toggle(o) {
    try { await adminSaveAdvanced({ id: o.id, active: !o.active }); toast(o.active ? `${o.title} switched off.` : `${o.title} switched on.`); load(); } catch (e) { toast(e.message, 'error'); }
  }
  async function remove(o) {
    const inB = list.filter((b) => b.kind === 'bundle' && b.items.includes(o.id)).map((b) => b.title);
    if (!window.confirm(`Delete ${o.title}?${inB.length ? ` It leaves ${inB.join(', ')}.` : ''} Invites to it end. Requests already made are kept.`)) return;
    try { await adminDeleteAdvanced(o.id); toast('Deleted.'); setForm(null); load(); } catch (e) { toast(e.message, 'error'); }
  }

  return (
    <section className="jt-section-card">
      <div className="flex flex-wrap items-end justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
        <div className="flex flex-col gap-gutter-xs max-w-3xl">
          <h2 className="font-title text-title-lg text-light-on-surface">Advanced offerings (invite only)</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">
            Only the profiles you invite see these, in an Advanced section of their own. Everyone else, of any kind, sees nothing of them. Sell each one alone, or bundle several into one.
            {!isSuper && ' Only the Superadmin can change them.'}
          </p>
        </div>
        {tabs}
      </div>
      <FormError error={err} />
      {list === undefined && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
      {list === null && <p className="font-body text-body-md text-light-on-surface-variant">Advanced offerings open after the v0.9 database update is run.</p>}

      {list && (
        <>
          {isSuper && (
            <div className="flex flex-wrap gap-gutter-sm justify-end">
              <button type="button" onClick={() => setForm({ ...BLANK })} className="jt-btn-secondary"><Icon name="add" />Add Advanced Offering</button>
              <button type="button" onClick={() => setForm({ ...BLANK, kind: 'bundle', icon: 'inventory_2' })} className="jt-btn-primary"><Icon name="inventory_2" />Make a Bundle</button>
            </div>
          )}
          <ul className="flex flex-col divide-y divide-light-outline-variant">
            {list.map((o) => {
              const inv = invites.filter((i) => i.offeringId === o.id);
              return (
                <li key={o.id} className={`py-gutter-sm flex flex-col sm:flex-row sm:items-center justify-between gap-gutter-sm ${o.active ? '' : 'opacity-60'}`}>
                  <div className="flex items-start gap-gutter-sm min-w-0">
                    <Icon name={o.icon} className="text-[22px] text-light-primary mt-0.5 shrink-0" />
                    <div className="min-w-0">
                      <p className="font-label text-label-lg text-light-on-surface">{o.title}{o.kind === 'bundle' && <span className="ml-gutter-xs px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low font-label text-label-sm">Bundle</span>}
                        <span className="ml-gutter-xs font-body text-body-sm text-light-primary">by {providerLabel(o.providerName)}</span></p>
                      {o.kind === 'bundle' && <p className="font-body text-body-sm text-light-on-surface-variant">Includes {o.items.map((id) => byId[id]?.title).filter(Boolean).join(', ') || 'nothing yet'}</p>}
                      <p className="font-body text-body-sm text-light-on-surface-variant tabular-nums">{priceText(o.price, o.billing, o.gstPct, o.includesGst)} · {inv.length} invited</p>
                    </div>
                  </div>
                  <div className="flex items-center gap-gutter-sm shrink-0 self-end sm:self-auto">
                    <span className={`font-label text-label-sm ${o.active ? 'text-success' : 'text-light-on-surface-variant'}`}>{o.active ? 'On' : 'Off'}</span>
                    <Switch on={o.active} onClick={() => toggle(o)} label={`${o.title} on or off`} disabled={!isSuper} />
                    <button type="button" onClick={() => setInviting(o)} aria-label={`Invites for ${o.title}`} className="jt-btn-soft"><Icon name="person_add" />Invites</button>
                    {isSuper && <button type="button" onClick={() => setForm({ ...o, price: o.price ?? '' })} aria-label={`Edit ${o.title}`} className="jt-btn-soft">Edit</button>}
                  </div>
                </li>
              );
            })}
          </ul>

          <div className="flex flex-col gap-gutter-sm border-t border-light-outline-variant pt-gutter-md">
            <h3 className="font-title text-title-md">Requests from invited members</h3>
            {requests.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">No requests yet.</p>}
            {requests.map((r) => (
              <div key={r.id} className="flex flex-wrap items-start justify-between gap-gutter-sm">
                <div className="flex flex-col">
                  <span className="font-body text-body-md">{r.offering_title} · {r.profile?.company || r.profile?.full_name} · {timeAgo(r.created_at)}</span>
                  {r.note && <span className="font-body text-body-sm text-light-on-surface-variant">“{r.note}”</span>}
                </div>
                <select aria-label={`Status of ${r.offering_title} request`} value={r.status} onChange={async (e) => { try { await adminSetAdvancedRequest(r.id, e.target.value); load(); } catch (e2) { toast(e2.message, 'error'); } }} className="jt-input w-auto">
                  {[['new', 'New'], ['in_progress', 'In progress'], ['done', 'Done'], ['declined', 'Declined']].map(([v, l]) => <option key={v} value={v}>{l}</option>)}
                </select>
              </div>
            ))}
          </div>
        </>
      )}

      <Modal open={!!form} title={form?.id ? `Edit ${form.title}` : form?.kind === 'bundle' ? 'New bundle' : 'New Advanced offering'} onClose={() => { setForm(null); setErr(''); }}>
        {form && (
          <form onSubmit={save} className="flex flex-col gap-gutter-md">
            <Field label="Name" htmlFor="ad-title"><input id="ad-title" required minLength={3} maxLength={80} value={form.title} onChange={(e) => setForm({ ...form, title: e.target.value })} className="jt-input" /></Field>
            <Field label="What it gives the business" htmlFor="ad-body"><textarea id="ad-body" rows={3} maxLength={600} value={form.body} onChange={(e) => setForm({ ...form, body: e.target.value })} className="jt-input" /></Field>
            {form.kind === 'bundle' && (
              <fieldset className="flex flex-col gap-gutter-xs">
                <legend className="jt-label mb-gutter-xs">Offerings in this bundle (two or more)</legend>
                {singles.map((s) => (
                  <label key={s.id} className="inline-flex items-center gap-gutter-xs font-body text-body-md">
                    <input type="checkbox" className="rounded" checked={form.items.includes(s.id)} onChange={(e) => setForm({ ...form, items: e.target.checked ? [...form.items, s.id] : form.items.filter((x) => x !== s.id) })} />
                    {s.title}{!s.active && ' (switched off)'}
                  </label>
                ))}
                <p className="font-body text-body-sm text-light-on-surface-variant">A switched-off offering drops out of the bundle for members. If every offering in it is off, the bundle is hidden.</p>
              </fieldset>
            )}
            <Field label="Offered by" htmlFor="ad-provider" hint="Leave empty for Jaipur Technology, or the vendor's name.">
              <input id="ad-provider" maxLength={120} value={form.providerName} onChange={(e) => setForm({ ...form, providerName: e.target.value })} className="jt-input" placeholder="Jaipur Technology" />
            </Field>
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-gutter-md">
              <Field label="Price (₹, optional)" htmlFor="ad-price"><input id="ad-price" inputMode="decimal" value={form.price} onChange={(e) => setForm({ ...form, price: e.target.value })} className="jt-input" placeholder="On request" /></Field>
              <Field label="Billing" htmlFor="ad-billing"><select id="ad-billing" value={form.billing} onChange={(e) => setForm({ ...form, billing: e.target.value })} className="jt-input">{BILLING.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
              <Field label="GST rate" htmlFor="ad-gst"><select id="ad-gst" value={form.gstPct} onChange={(e) => setForm({ ...form, gstPct: Number(e.target.value) })} className="jt-input">{GST_RATES.map((g) => <option key={g} value={g}>{g}%</option>)}</select></Field>
            </div>
            <label className="inline-flex items-center gap-gutter-xs font-body text-body-md"><input type="checkbox" className="rounded" checked={form.includesGst} onChange={(e) => setForm({ ...form, includesGst: e.target.checked })} />The price already includes GST</label>
            <p className="font-body text-body-sm text-light-on-surface-variant">Each invited profile can also get its own price and note, set in Invites.</p>
            <FormError error={err} />
            <div className="flex flex-wrap justify-end gap-gutter-sm">
              {form.id && <button type="button" onClick={() => remove(form)} className="jt-btn-secondary text-light-error mr-auto"><Icon name="delete" />Delete</button>}
              <button type="button" onClick={() => { setForm(null); setErr(''); }} className="jt-btn-secondary">Cancel</button>
              <button type="submit" className="jt-btn-primary">{form.id ? 'Save' : form.kind === 'bundle' ? 'Add Bundle' : 'Add Offering'}</button>
            </div>
          </form>
        )}
      </Modal>

      <Modal open={!!inviting} title={inviting ? `Invites: ${inviting.title}` : ''} onClose={() => setInviting(null)}>
        {inviting && <Invites offering={inviting} invites={invites.filter((i) => i.offeringId === inviting.id)} isSuper={isSuper} onChange={load} />}
      </Modal>
    </section>
  );
}

function Invites({ offering, invites, isSuper, onChange }) {
  const toast = useToast();
  const [f, setF] = useState({ email: '', note: '', price: '', billing: offering.billing, gstPct: offering.gstPct, includesGst: offering.includesGst });
  const [err, setErr] = useState('');
  async function invite(e) {
    e.preventDefault(); setErr('');
    try { await adminInviteAdvanced({ ...f, offeringId: offering.id }); toast('Invited. It now shows in their Advanced section. No email was sent.'); setF({ ...f, email: '', note: '', price: '' }); onChange(); }
    catch (e2) { setErr(e2.message); }
  }
  async function revoke(i) {
    if (!window.confirm(`Take ${offering.title} back from ${i.company || i.name}? It disappears from their account.`)) return;
    try { await adminRevokeAdvanced(i.id); toast('Invite taken back.'); onChange(); } catch (e) { toast(e.message, 'error'); }
  }
  return (
    <div className="flex flex-col gap-gutter-md">
      {invites.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">Nobody is invited yet.</p>}
      <ul className="flex flex-col divide-y divide-light-outline-variant">
        {invites.map((i) => (
          <li key={i.id} className="py-gutter-sm flex flex-wrap items-start justify-between gap-gutter-sm">
            <div className="flex flex-col">
              <span className="font-body text-body-md">{i.company || i.name} · {i.email}</span>
              <span className="font-body text-body-sm text-light-on-surface-variant tabular-nums">{i.price !== null ? `Their price: ${priceText(i.price, i.billing || offering.billing, i.gstPct ?? offering.gstPct, i.includesGst ?? offering.includesGst)}` : 'Standard price'}{i.note ? ` · “${i.note}”` : ''}</span>
            </div>
            {isSuper && <button type="button" onClick={() => revoke(i)} className="jt-btn-secondary text-light-error">Take back</button>}
          </li>
        ))}
      </ul>
      {isSuper && (
        <form onSubmit={invite} className="flex flex-col gap-gutter-md rounded-lg bg-light-surface-container-low p-gutter-md">
          <p className="font-title text-title-md">Invite a profile</p>
          <Field label="Their account email" htmlFor="ai-email"><input id="ai-email" type="email" required value={f.email} onChange={(e) => setF({ ...f, email: e.target.value })} className="jt-input" /></Field>
          <Field label="Note just for them (optional)" htmlFor="ai-note"><input id="ai-note" maxLength={300} value={f.note} onChange={(e) => setF({ ...f, note: e.target.value })} className="jt-input" placeholder="A special offer for your new plant" /></Field>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-gutter-md">
            <Field label="Their price (₹, optional)" htmlFor="ai-price"><input id="ai-price" inputMode="decimal" value={f.price} onChange={(e) => setF({ ...f, price: e.target.value })} className="jt-input" placeholder="Standard" /></Field>
            <Field label="Billing" htmlFor="ai-billing"><select id="ai-billing" value={f.billing} onChange={(e) => setF({ ...f, billing: e.target.value })} className="jt-input">{BILLING.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
            <Field label="GST rate" htmlFor="ai-gst"><select id="ai-gst" value={f.gstPct} onChange={(e) => setF({ ...f, gstPct: Number(e.target.value) })} className="jt-input">{GST_RATES.map((g) => <option key={g} value={g}>{g}%</option>)}</select></Field>
          </div>
          <label className="inline-flex items-center gap-gutter-xs font-body text-body-md"><input type="checkbox" className="rounded" checked={f.includesGst} onChange={(e) => setF({ ...f, includesGst: e.target.checked })} />Their price already includes GST</label>
          <FormError error={err} />
          <button type="submit" className="jt-btn-primary self-end"><Icon name="person_add" />Invite</button>
        </form>
      )}
    </div>
  );
}
