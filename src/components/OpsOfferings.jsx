// Operations Center → Offerings (v0.7, Rules R17): the Superadmin adds offerings to Grow, Run, Visibility and Finance,
// switches them on and off, and picks which types of business see each offering and each section.
// Banks, NBFCs and insurers are kept here too. Staff can look; only the Superadmin changes anything.
import { useCallback, useEffect, useMemo, useState } from 'react';
import Icon from './Icon.jsx';
import Segmented from './Segmented.jsx';
import { Modal } from './Drawer.jsx';
import { Field, FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import { ShowMore } from './ShowMore.jsx';
import { useAuth } from '../lib/auth.jsx';
import { adminBanks, adminSetOfferingMode } from '../lib/db.js';
import AudiencePicker from './AudiencePicker.jsx';
import { PricesManager } from './OfferingPrices.jsx';
import AdvancedPanel from './OpsAdvanced.jsx';
import { MAX_PICTURES, MAX_PICTURE_MB, MAX_VIDEO_MB, mediaUrl, newMediaFolder, removeMedia, uploadMedia } from '../lib/media.js';
import {
  adminCatalog, adminDeleteCatalogItem, adminSetOfferingStarter, adminSetOfferingProvider, providerLabel, adminSaveBank, adminSaveCatalogItem, adminSavePillarAccess, adminSetCatalogActive, AUDIENCES, AUDIENCE_SHORT, INSTITUTION_KINDS,
  INSTITUTION_LABEL, pillarAccess, PILLARS, SECTION_GROUPS, BUY_MODES, BUY_MODE_LABEL,
} from '../lib/offerings.js';

function Switch({ on, onClick, label, disabled }) {
  return (
    <button type="button" role="switch" aria-checked={on} aria-label={label} disabled={disabled} onClick={onClick}
      className={`relative inline-flex h-6 w-11 shrink-0 items-center rounded-full transition-colors duration-state-change disabled:opacity-50 ${on ? 'bg-success' : 'bg-light-outline-variant'}`}>
      <span className={`inline-block h-5 w-5 rounded-full bg-white shadow transition-transform duration-state-change ${on ? 'translate-x-[22px]' : 'translate-x-0.5'}`} />
    </button>
  );
}

const EMPTY = { pillar: 'run', title: '', body: '', group: '', tag: '', icon: 'apps', audiences: ['client'], active: true, intro: '', steps: '', benefits: '', providerName: '', buyMode: 'enquiry', video: '', starter: false, images: [], videoFile: '' };
// The form keeps the offering's pictures and video file, plus files uploaded or removed since it opened (R32)
const toForm = (it, pillar) => ({ ...it, pillar, video: it.details?.video || '', intro: it.details?.intro || '', steps: (it.details?.steps || []).join('\n'), benefits: (it.details?.benefits || []).join('\n'),
  images: it.details?.images || [], videoFile: it.details?.videoFile || '', folder: String(it.id), uploaded: [], removed: [] });
const lines = (t) => t.split('\n').map((x) => x.trim()).filter(Boolean);

const TABS = [...PILLARS, ['advanced', 'Advanced']];
export function OfferingsPanel() {
  const [pillar, setPillar] = useState('run');
  return pillar === 'advanced' ? <AdvancedPanel tabs={<Segmented value={pillar} onChange={setPillar} options={TABS} />} />
    : <PillarOfferings pillar={pillar} setPillar={setPillar} />;
}

function PillarOfferings({ pillar, setPillar }) {
  const toast = useToast();
  const { user } = useAuth();
  const isSuper = user?.role === 'superadmin';
  const [items, setItems] = useState(null);
  const [access, setAccess] = useState(null);
  const [who, setWho] = useState('all');
  const [showOff, setShowOff] = useState(true);
  const [q, setQ] = useState('');
  const [form, setForm] = useState(null);
  const [pricing, setPricing] = useState(null);
  const [err, setErr] = useState('');
  const groups = SECTION_GROUPS[pillar];
  const groupLabel = Object.fromEntries(groups);

  const load = useCallback(async () => {
    try { const [list, acc] = await Promise.all([adminCatalog(pillar), pillarAccess()]); setItems(list); setAccess(acc); setErr(''); }
    catch (e) { setErr(e.message.includes('pillar_access') || e.message.includes('audiences') ? 'Run the new Supabase schema file first: this screen needs it.' : e.message); setItems([]); }
  }, [pillar]);
  useEffect(() => { setItems(null); load(); }, [load]);

  const shown = useMemo(() => (items || []).filter((i) => (who === 'all' || i.audiences.includes(who)) && (showOff || i.active)
    && (!q.trim() || `${i.title} ${i.body}`.toLowerCase().includes(q.trim().toLowerCase()))), [items, who, showOff, q]);

  async function saveAccess(next) {
    if (next.length === 0) { toast('Leave at least one type, or no business can open this section.', 'error'); return; }
    setAccess((a) => ({ ...a, [pillar]: next }));
    try { await adminSavePillarAccess(pillar, next); toast('Saved. The section shows only to the types you picked.'); }
    catch (e) { toast(e.message, 'error'); load(); }
  }
  async function toggle(it) {
    setItems((l) => l.map((x) => (x.id === it.id ? { ...x, active: !it.active } : x)));
    try { await adminSetCatalogActive(it.id, !it.active); toast(it.active ? `${it.title} is switched off.` : `${it.title} is switched on.`); }
    catch (e) { toast(e.message, 'error'); load(); }
  }
  // Closing without saving deletes the files uploaded in this form, since the offering never got them
  function cancelForm() { if (form?.uploaded?.length) removeMedia(form.uploaded); setForm(null); }
  async function remove() {
    if (!window.confirm(`Delete ${form.title}? Businesses stop seeing it. Enquiries already sent about it are kept. To hide it for a while, switch it off instead.`)) return;
    try { const r = await adminDeleteCatalogItem(form.id); toast(r.enquiriesKept ? `Deleted. ${r.enquiriesKept} enquiries about it are kept.` : 'Deleted.'); setForm(null); load(); }
    catch (e) { toast(e.message, 'error'); }
  }
  async function save(e) {
    e.preventDefault();
    try {
      const { intro, steps, benefits, providerName, buyMode, video, starter, images, videoFile, folder, uploaded, removed, ...rest } = form;
      const saved = await adminSaveCatalogItem({ ...rest, details: { intro, steps: lines(steps), benefits: lines(benefits), ...(video?.trim() ? { video: video.trim() } : {}), images, ...(videoFile ? { videoFile } : {}) } });
      removeMedia(removed); // files taken off the offering are deleted once it is saved without them
      const beforeStarter = !!items?.find((x) => x.id === form.id)?.starter;
      if (!!starter !== beforeStarter) {
        await adminSetOfferingStarter(form.id || saved?.id, !!starter).catch((e3) => toast(/function|schema|PGRST202/i.test(e3.message) ? 'Saved. Starter apps work after the v0.17 database update.' : e3.message, 'error'));
      }
      const before = items?.find((x) => x.id === form.id)?.providerName || '';
      if ((providerName || '').trim() !== before) {
        // Needs the v0.9 database update; before it runs, the offering saves and stays "by Jaipur Technology"
        await adminSetOfferingProvider(form.id || saved?.id, providerName).catch((e3) => toast(/function|schema/i.test(e3.message) ? 'Saved. The provider name works after the v0.9 database update.' : e3.message, 'error'));
      }
      const beforeMode = items?.find((x) => x.id === form.id)?.buyMode || 'enquiry';
      if ((buyMode || 'enquiry') !== beforeMode) {
        // Needs the v0.14 database update; before it runs, every offering stays an enquiry
        await adminSetOfferingMode(form.id || saved?.id, buyMode).catch((e3) => toast(/function|schema|PGRST202/i.test(e3.message) ? 'Saved. Buy and Rent work after the v0.14 database update.' : e3.message, 'error'));
      }
      toast(form.id ? 'Offering saved.' : `Offering added to ${PILLARS.find(([v]) => v === form.pillar)[1]}.`);
      setForm(null);
      if (form.pillar !== pillar) setPillar(form.pillar); else load();
    } catch (e2) { toast(e2.message, 'error'); }
  }

  return (
    <section className="jt-section-card">
      <div className="flex flex-wrap items-end justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
        <div className="flex flex-col gap-gutter-xs max-w-3xl">
          <h2 className="font-title text-title-lg text-light-on-surface">Offerings</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">
            Add the services each section offers, switch them on or off, and pick who sees them: clients, engineers and freelancers, system houses and SIs, companies, or vendors.
            {!isSuper && ' Only the Superadmin can change them.'}
          </p>
        </div>
        <Segmented value={pillar} onChange={setPillar} options={TABS} />
      </div>
      <FormError error={err} />

      {access && (
        <div className="rounded-lg bg-light-surface-container-low p-gutter-md flex flex-col gap-gutter-sm">
          <p className="font-title text-title-md text-light-on-surface">Who can open the {PILLARS.find(([v]) => v === pillar)[1]} section</p>
          <AudiencePicker id={`sec-${pillar}`} value={access[pillar] || []} onChange={saveAccess} disabled={!isSuper} />
          <p className="font-body text-body-sm text-light-on-surface-variant">The Jaipur Technology team always sees every section. Bank and insurer officers see Finance only.</p>
        </div>
      )}

      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <div className="flex flex-wrap items-center gap-gutter-sm">
          <select aria-label="Show offerings for" value={who} onChange={(e) => setWho(e.target.value)} className="jt-input w-auto">
            <option value="all">Shown to anyone</option>
            {AUDIENCES.map(([v, l]) => <option key={v} value={v}>Shown to {l.toLowerCase()}</option>)}
          </select>
          <input aria-label="Search offerings" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search" className="jt-input w-44" />
          <label className="inline-flex items-center gap-gutter-xs font-body text-body-sm"><input type="checkbox" className="rounded" checked={showOff} onChange={(e) => setShowOff(e.target.checked)} />Show switched-off</label>
        </div>
        {isSuper && <button type="button" onClick={() => setForm({ ...EMPTY, pillar, group: groups[0][0], folder: newMediaFolder(), uploaded: [], removed: [] })} className="jt-btn-primary"><Icon name="add" />Add Offering</button>}
      </div>

      {items === null && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
      {items && shown.length === 0 && <p className="font-body text-body-md text-light-on-surface-variant">No offerings match.</p>}
      <ShowMore items={shown} step={20} resetKey={`${pillar}-${who}-${showOff}-${q}`} label="offerings">{(visible) => (
        <ul className="flex flex-col divide-y divide-light-outline-variant">
          {visible.map((it) => (
            <li key={it.id} className={`py-gutter-sm flex flex-col sm:flex-row sm:items-center justify-between gap-gutter-sm ${it.active ? '' : 'opacity-60'}`}>
              <div className="flex items-start gap-gutter-sm min-w-0">
                <Icon name={it.icon} className="text-[22px] text-light-primary mt-0.5 shrink-0" />
                <div className="min-w-0">
                  <p className="font-label text-label-lg text-light-on-surface">{it.title}<span className="ml-gutter-xs font-body text-body-sm text-light-primary">by {providerLabel(it.providerName)}</span><span className="ml-gutter-xs font-body text-body-sm text-light-on-surface-variant">{groupLabel[it.group] || it.group}</span><span className="ml-gutter-xs px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low border border-light-outline-variant font-label text-label-sm text-light-on-surface">{BUY_MODE_LABEL[it.buyMode] || 'Enquiry'}</span>{it.starter && <span className="ml-gutter-xs px-gutter-sm py-0.5 rounded-full bg-success/10 text-success font-label text-label-sm">Starter app</span>}</p>
                  {it.body && <p className="font-body text-body-sm text-light-on-surface-variant line-clamp-2">{it.body}</p>}
                  <div className="flex flex-wrap gap-1 mt-1">
                    {it.audiences.map((a) => <span key={a} className="px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low font-label text-label-sm text-light-on-surface">{AUDIENCE_SHORT[a]}</span>)}
                  </div>
                </div>
              </div>
              <div className="flex items-center gap-gutter-sm shrink-0 self-end sm:self-auto">
                <span className={`font-label text-label-sm ${it.active ? 'text-success' : 'text-light-on-surface-variant'}`}>{it.active ? 'On' : 'Off'}</span>
                <Switch on={it.active} onClick={() => toggle(it)} label={`${it.title} on or off`} disabled={!isSuper} />
                <button type="button" onClick={() => setPricing(it)} aria-label={`Prices for ${it.title}`} className="jt-btn-soft"><Icon name="sell" />Prices</button>
                {isSuper && <button type="button" onClick={() => setForm(toForm(it, pillar))} className="jt-btn-soft">Edit</button>}
              </div>
            </li>
          ))}
        </ul>
      )}</ShowMore>

      {pillar === 'finance' && <InstitutionsPanel isSuper={isSuper} />}

      <Modal open={!!pricing} title={pricing ? `Prices: ${pricing.title}` : ''} onClose={() => setPricing(null)}>
        {pricing && <PricesManager item={pricing} />}
      </Modal>

      <Modal open={!!form} title={form?.id ? `Edit ${form.title}` : 'New offering'} onClose={cancelForm}>
        {form && (
          <form onSubmit={save} className="flex flex-col gap-gutter-md">
            <Field label="Section" htmlFor="of-pillar" hint={form.id ? 'An offering stays in its section. To move it, add it in the other section and delete this one.' : 'Where businesses find it: Grow, Run, Visibility or Finance.'}>
              <select id="of-pillar" value={form.pillar} disabled={!!form.id} onChange={(e) => setForm({ ...form, pillar: e.target.value, group: SECTION_GROUPS[e.target.value][0][0] })} className="jt-input">
                {PILLARS.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
              </select>
            </Field>
            <Field label="Name" htmlFor="of-title"><input id="of-title" required minLength={3} maxLength={80} value={form.title} onChange={(e) => setForm({ ...form, title: e.target.value })} className="jt-input" placeholder="Company Website" /></Field>
            <Field label="What it gives the business" htmlFor="of-body"><textarea id="of-body" rows={3} maxLength={400} value={form.body} onChange={(e) => setForm({ ...form, body: e.target.value })} className="jt-input" /></Field>
            <div className="grid grid-cols-2 gap-gutter-md">
              <Field label="Group" htmlFor="of-group"><select id="of-group" value={form.group} onChange={(e) => setForm({ ...form, group: e.target.value })} className="jt-input">{SECTION_GROUPS[form.pillar].map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
              <Field label="Label (optional)" htmlFor="of-tag"><input id="of-tag" maxLength={24} value={form.tag} onChange={(e) => setForm({ ...form, tag: e.target.value })} className="jt-input" placeholder="WEBSITE" /></Field>
            </div>
            <Field label="Offered by" htmlFor="of-provider" hint="Leave empty if Jaipur Technology provides it. Otherwise the vendor's name. Only the Jaipur Technology team sees it; members are not shown who supplies an offering.">
              <input id="of-provider" maxLength={120} value={form.providerName || ''} onChange={(e) => setForm({ ...form, providerName: e.target.value })} className="jt-input" placeholder="Jaipur Technology" />
            </Field>
            <Field label="What members can do" htmlFor="of-mode" hint={BUY_MODES.find(([v]) => v === (form.buyMode || 'enquiry'))?.[2]}>
              <select id="of-mode" value={form.buyMode || 'enquiry'} onChange={(e) => setForm({ ...form, buyMode: e.target.value })} className="jt-input">
                {BUY_MODES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
              </select>
            </Field>
            <Field label="Icon" htmlFor="of-icon" hint="A Material Symbols name, for example language, storefront or engineering.">
              <div className="flex items-center gap-gutter-sm">
                <input id="of-icon" value={form.icon} onChange={(e) => setForm({ ...form, icon: e.target.value.toLowerCase().replace(/[^a-z0-9_]/g, '') })} className="jt-input" />
                <Icon name={form.icon || 'apps'} className="text-[28px] text-light-primary shrink-0" />
              </div>
            </Field>
            <AudiencePicker id="of-aud" value={form.audiences} onChange={(a) => setForm({ ...form, audiences: a })} />
            <div className="flex flex-col gap-gutter-md rounded-lg bg-light-surface-container-low p-gutter-md">
              <p className="font-title text-title-md text-light-on-surface">What View details shows</p>
              <Field label="How it helps the business" htmlFor="of-intro"><textarea id="of-intro" rows={4} maxLength={2000} value={form.intro} onChange={(e) => setForm({ ...form, intro: e.target.value })} className="jt-input" /></Field>
              <Field label="How it runs (one step a line, up to 8)" htmlFor="of-steps"><textarea id="of-steps" rows={4} value={form.steps} onChange={(e) => setForm({ ...form, steps: e.target.value })} className="jt-input" placeholder={'Tell us what you need\nWe build it\nYou go live'} /></Field>
              <Field label="Demo video link (optional)" htmlFor="of-video" hint="A YouTube or Vimeo link, or a link to an MP4 file. It plays inside View details. Leave empty to show no video.">
                <input id="of-video" type="url" maxLength={400} value={form.video || ''} onChange={(e) => setForm({ ...form, video: e.target.value })} className="jt-input" placeholder="https://www.youtube.com/watch?v=…" />
              </Field>
              <MediaFields form={form} setForm={setForm} />
              <Field label="What they get (one a line, up to 8)" htmlFor="of-benefits"><textarea id="of-benefits" rows={3} value={form.benefits} onChange={(e) => setForm({ ...form, benefits: e.target.value })} className="jt-input" /></Field>
            </div>
            <label className="inline-flex items-start gap-gutter-xs font-body text-body-md"><input type="checkbox" className="rounded mt-1" checked={!!form.starter} onChange={(e) => setForm({ ...form, starter: e.target.checked })} /><span>Starter app<span className="block font-body text-body-sm text-light-on-surface-variant">Every new member of the kinds picked above gets it free as soon as their account is approved, so their dashboard isn’t empty. Members who joined before are not changed.</span></span></label>
            <label className="inline-flex items-center gap-gutter-xs font-body text-body-md"><input type="checkbox" className="rounded" checked={form.active} onChange={(e) => setForm({ ...form, active: e.target.checked })} />Switched on</label>
            <div className="flex flex-wrap justify-end gap-gutter-sm">
              {form.id && <button type="button" onClick={remove} className="jt-btn-secondary text-light-error mr-auto"><Icon name="delete" />Delete</button>}
              <button type="button" onClick={cancelForm} className="jt-btn-secondary">Cancel</button>
              <button type="submit" disabled={form.busy} className="jt-btn-primary">{form.busy ? 'Uploading…' : form.id ? 'Save' : 'Add Offering'}</button>
            </div>
          </form>
        )}
      </Modal>
    </section>
  );
}

// Pictures (up to 8) and one short working video, uploaded with the offering (R32)
function MediaFields({ form, setForm }) {
  const toast = useToast();
  const busy = (on) => setForm((f) => ({ ...f, busy: on }));
  async function add(files, kind) {
    const list = Array.from(files || []);
    if (!list.length) return;
    busy(true);
    try {
      let count = form.images.length;
      for (const file of kind === 'video' ? list.slice(0, 1) : list) {
        if (kind !== 'video' && count >= MAX_PICTURES) { toast(`${MAX_PICTURES} pictures at most.`, 'error'); break; }
        count += 1;
        const path = await uploadMedia(form.folder, file, kind);
        setForm((f) => (kind === 'video'
          ? { ...f, videoFile: path, removed: f.videoFile ? [...f.removed, f.videoFile] : f.removed, uploaded: [...f.uploaded, path] }
          : { ...f, images: [...f.images, path].slice(0, MAX_PICTURES), uploaded: [...f.uploaded, path] }));
      }
    } catch (e) { toast(e.message, 'error'); } finally { busy(false); }
  }
  const drop = (path) => setForm((f) => ({ ...f, images: f.images.filter((x) => x !== path), videoFile: f.videoFile === path ? '' : f.videoFile, removed: [...f.removed, path] }));
  const move = (i, d) => setForm((f) => { const a = [...f.images]; const j = i + d; if (j < 0 || j >= a.length) return f; [a[i], a[j]] = [a[j], a[i]]; return { ...f, images: a }; });
  return (
    <div className="flex flex-col gap-gutter-md">
      <div className="flex flex-col gap-gutter-xs">
        <p className="font-label text-label-lg text-light-on-surface">Pictures of the application</p>
        <p className="font-body text-body-sm text-light-on-surface-variant">Up to {MAX_PICTURES}, JPG, PNG or WebP, {MAX_PICTURE_MB} MB each. The first one shows first in View details.</p>
        {form.images.length > 0 && (
          <ul className="grid grid-cols-2 sm:grid-cols-4 gap-gutter-sm">
            {form.images.map((p, i) => (
              <li key={p} className="relative rounded-md overflow-hidden border border-light-outline-variant bg-light-surface-container-lowest">
                <img src={mediaUrl(p)} alt={`Picture ${i + 1}`} className="w-full aspect-video object-cover" />
                <span className="absolute top-1 right-1 flex gap-1">
                  {i > 0 && <button type="button" onClick={() => move(i, -1)} aria-label={`Move picture ${i + 1} earlier`} className="w-7 h-7 rounded-full bg-white/90 flex items-center justify-center"><Icon name="arrow_back" className="text-[16px]" /></button>}
                  <button type="button" onClick={() => drop(p)} aria-label={`Remove picture ${i + 1}`} className="w-7 h-7 rounded-full bg-white/90 text-light-error flex items-center justify-center"><Icon name="close" className="text-[16px]" /></button>
                </span>
              </li>
            ))}
          </ul>
        )}
        {form.images.length < MAX_PICTURES && (
          <label className="jt-btn-secondary self-start cursor-pointer"><Icon name="add_photo_alternate" />{form.busy ? 'Uploading…' : 'Add Pictures'}
            <input type="file" accept="image/jpeg,image/png,image/webp" multiple className="sr-only" disabled={form.busy} onChange={(e) => { add(e.target.files, 'image'); e.target.value = ''; }} aria-label="Add pictures" />
          </label>
        )}
      </div>
      <div className="flex flex-col gap-gutter-xs">
        <p className="font-label text-label-lg text-light-on-surface">Short working video</p>
        <p className="font-body text-body-sm text-light-on-surface-variant">One MP4 or WebM file, up to {MAX_VIDEO_MB} MB. It plays inside View details, before the video link if both are set.</p>
        {form.videoFile && (
          <div className="flex flex-col gap-gutter-xs">
            <video src={mediaUrl(form.videoFile)} controls preload="metadata" className="w-full max-w-md rounded-md bg-black aspect-video"><track kind="captions" /></video>
            <button type="button" onClick={() => drop(form.videoFile)} className="jt-btn-secondary text-light-error self-start"><Icon name="delete" />Remove Video</button>
          </div>
        )}
        <label className="jt-btn-secondary self-start cursor-pointer"><Icon name="video_call" />{form.busy ? 'Uploading…' : form.videoFile ? 'Replace Video' : 'Upload Video'}
          <input type="file" accept="video/mp4,video/webm" className="sr-only" disabled={form.busy} onChange={(e) => { add(e.target.files, 'video'); e.target.value = ''; }} aria-label="Upload a working video" />
        </label>
      </div>
    </div>
  );
}

// Banks, NBFCs and insurers, each with its kind. Their offers are listed on the Requests tab and by their own officers.
function InstitutionsPanel({ isSuper }) {
  const toast = useToast();
  const [list, setList] = useState(null);
  const [form, setForm] = useState(null);
  const load = useCallback(() => adminBanks().then(setList).catch((e) => toast(e.message, 'error')), [toast]);
  useEffect(() => { load(); }, [load]);
  async function save(b, body, msg) { try { await adminSaveBank({ id: b?.id, ...body }); toast(msg); load(); return true; } catch (e) { toast(e.message, 'error'); return false; } }
  return (
    <div className="rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-gutter-sm">
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <div>
          <p className="font-title text-title-md text-light-on-surface">Banks, NBFCs and insurers</p>
          <p className="font-body text-body-sm text-light-on-surface-variant">Every kind of bank and insurer can list offers by category. Add the institution here, then add its officer under Users.</p>
        </div>
        {isSuper && <button type="button" onClick={() => setForm({ name: '', shortName: '', kind: 'private_bank' })} className="jt-btn-secondary"><Icon name="add" />Add Institution</button>}
      </div>
      <ShowMore items={list || []} label="institutions">{(visible) => (
        <ul className="flex flex-col divide-y divide-light-outline-variant">
          {visible.map((b) => (
            <li key={b.id} className={`py-gutter-xs flex flex-wrap items-center justify-between gap-gutter-sm ${b.active ? '' : 'opacity-60'}`}>
              <span className="font-label text-label-md text-light-on-surface">{b.name} <span className="font-body text-body-sm text-light-on-surface-variant">({b.shortName})</span></span>
              <span className="flex items-center gap-gutter-sm">
                <select aria-label={`Kind of ${b.name}`} disabled={!isSuper} value={b.kind} onChange={(e) => save(b, { kind: e.target.value }, 'Saved.')} className="jt-input w-52">
                  {INSTITUTION_KINDS.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
                </select>
                <Switch on={b.active} disabled={!isSuper} label={`${b.name} active`} onClick={() => save(b, { active: !b.active }, b.active ? `${b.shortName} is hidden.` : `${b.shortName} is live again.`)} />
              </span>
            </li>
          ))}
        </ul>
      )}</ShowMore>
      <Modal open={!!form} title="Add a bank, NBFC or insurer" onClose={() => setForm(null)}>
        {form && (
          <form onSubmit={(e) => { e.preventDefault(); save(null, form, `${form.shortName} added as ${INSTITUTION_LABEL[form.kind]}.`).then((ok) => ok && setForm(null)); }} className="flex flex-col gap-gutter-md">
            <Field label="Full name" htmlFor="in-name"><input id="in-name" required minLength={3} maxLength={120} value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} className="jt-input" placeholder="Bank of Baroda MSME Desk" /></Field>
            <Field label="Short name" htmlFor="in-short"><input id="in-short" required minLength={2} maxLength={40} value={form.shortName} onChange={(e) => setForm({ ...form, shortName: e.target.value })} className="jt-input" placeholder="BOB" /></Field>
            <Field label="Kind" htmlFor="in-kind"><select id="in-kind" value={form.kind} onChange={(e) => setForm({ ...form, kind: e.target.value })} className="jt-input">{INSTITUTION_KINDS.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
            <div className="flex justify-end gap-gutter-sm"><button type="button" onClick={() => setForm(null)} className="jt-btn-secondary">Cancel</button><button type="submit" className="jt-btn-primary">Add</button></div>
          </form>
        )}
      </Modal>
    </div>
  );
}
