// Business profiles: each business's relationship with Jaipur Technology and how it has grown since joining (Rules R11)
import { useCallback, useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { Field, FormError } from '../components/Field.jsx';
import Segmented from '../components/Segmented.jsx';
import { useToast } from '../components/Toast.jsx';
import { ShowMore } from '../components/ShowMore.jsx';
import { Empty, StatTile } from '../components/Work.jsx';
import { GrowthBadges, LineChart, PageIntro } from '../components/B2B.jsx';
import { BUSINESS_TYPES, businessDirectory, businessView, deleteGrowth, deleteMyWork, myBusiness, saveGrowth, saveMyBusiness, saveMyWork } from '../lib/b2b.js';
import { formatDate, rupeesShort } from '../lib/format.js';
import { useAuth } from '../lib/auth.jsx';

const TYPE = Object.fromEntries(BUSINESS_TYPES);
const ITEM = { software: 'Software', hardware: 'Hardware', service: 'Service', product: 'Product' };
const TIER = { member: 'Member', growth: 'Growth partner', strategic: 'Strategic partner' };
const monthName = (m) => new Date(`${m}-01T00:00:00`).toLocaleDateString('en-IN', { month: 'short', year: '2-digit' });

function ProfileCard({ b }) {
  const s = b.growth?.series || [];
  const m = b.metrics || {};
  return (
    <div className="flex flex-col gap-gutter-lg">
      <section className="jt-card p-gutter-xl flex flex-col gap-gutter-md">
        <div className="flex flex-wrap items-center gap-gutter-sm">
          <span className="w-14 h-14 rounded-lg bg-light-primary text-light-on-primary font-headline text-headline-md flex items-center justify-center">{b.name.slice(0, 1).toUpperCase()}</span>
          <div className="flex flex-col">
            <h1 className="font-headline text-headline-md text-light-on-surface flex items-center gap-gutter-xs">{b.name}{b.verified && <Icon name="verified" className="text-light-primary" title="Quality-verified by Jaipur Technology" />}</h1>
            <span className="font-body text-body-sm text-light-on-surface-variant">{[b.roleTitle, TYPE[b.businessType], b.industry, b.city, b.foundedYear && `since ${b.foundedYear}`].filter(Boolean).join(' · ')}</span>
          </div>
        </div>
        <div className="flex flex-wrap gap-gutter-xs">
          <span className="px-gutter-sm py-0.5 rounded-full bg-light-primary/10 text-light-primary font-label text-label-sm">Jaipur Technology group · {TIER[b.tier]}</span>
          <span className="px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low font-label text-label-sm">{TYPE[b.businessType] || 'Member'}{b.kind === 'provider' ? ' · approved seller' : ''}</span>
          <span className="px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low font-label text-label-sm">Joined {formatDate(b.joinedOn)} · {b.monthsInGroup} months in the group</span>
          {b.verified && <span className="px-gutter-sm py-0.5 rounded-full bg-success/10 text-success font-label text-label-sm">Quality-verified</span>}
        </div>
        {b.memberStatus && b.memberStatus !== 'approved' && <p role="status" className="rounded bg-light-tertiary-container/40 px-gutter-md py-gutter-sm font-body text-body-sm text-light-on-surface">{b.memberStatus === 'pending' ? 'Waiting for approval by the Jaipur Technology team. Only you and the team can see this profile for now.' : `Not approved by the Jaipur Technology team${b.statusNote ? `: ${b.statusNote}` : '.'}`}</p>}
        {(b.serves || b.experienceYears != null) && (
          <dl className="grid grid-cols-1 sm:grid-cols-[1fr_auto] gap-gutter-md">
            {b.serves && <div><dt className="font-label text-label-sm text-light-on-surface-variant">{['manufacturer', 'trader', 'service_company', 'startup', 'other'].includes(b.businessType) ? 'What they need' : 'What they serve'}</dt><dd className="font-body text-body-md text-light-on-surface text-pretty">{b.serves}</dd></div>}
            {b.experienceYears != null && <div><dt className="font-label text-label-sm text-light-on-surface-variant">Experience</dt><dd className="font-title text-title-md text-light-on-surface">{b.experienceYears} year{b.experienceYears === 1 ? '' : 's'}</dd></div>}
          </dl>
        )}
        {b.about && <p className="font-body text-body-md text-light-on-surface text-pretty">{b.about}</p>}
      </section>
      <section aria-label="With Jaipur Technology" className="grid grid-cols-2 lg:grid-cols-4 gap-gutter-md">
        <StatTile icon="handshake" label="Deals completed" value={(m.dealsAsProvider || 0) + (m.dealsAsBuyer || 0)} note={b.kind === 'provider' ? `${m.dealsAsProvider || 0} as a supplier` : 'Through Jaipur Technology'} />
        <StatTile icon="verified" label="Quality checks passed" value={m.qualityChecksPassed || 0} tone="text-success" />
        <StatTile icon="task_alt" label="Problems solved" value={m.problemsSolved || 0} tone="text-light-secondary" />
        <StatTile icon="group_add" label="Businesses brought in" value={m.businessesReferred || 0} tone="text-light-tertiary" />
      </section>
      {b.address && <p className="font-body text-body-sm text-light-on-surface-variant flex items-start gap-gutter-xs"><Icon name="location_on" className="text-[18px]" />{b.address}<span className="text-light-outline">(only you and the Jaipur Technology team see the full address)</span></p>}
      {b.offerings && (
        <section aria-label="What they offer" className="jt-section-card flex flex-col gap-gutter-md">
          <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
            <h2 className="font-title text-title-lg">{b.mine ? 'What you offer' : 'What they offer'}</h2>
            {b.offerings.length > 0 && <Link to="/marketplace" className="font-label text-label-md text-light-primary hover:underline">See Partner Solutions</Link>}
          </div>
          {b.offerings.length === 0 ? <p className="font-body text-body-sm text-light-on-surface-variant">{b.mine ? 'Nothing listed yet. Your approved listings show here.' : 'No offerings listed for your kind of business yet.'}</p> : (
            <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-gutter-md">
              {b.offerings.map((o) => (
                <article key={o.id} className="rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col gap-gutter-xs">
                  <span className="font-mono text-label-sm text-light-primary uppercase">{[ITEM[o.itemType] || o.itemType, o.category].filter(Boolean).join(' · ')}</span>
                  <h3 className="font-title text-title-md text-light-on-surface">{o.title}</h3>
                  {o.summary && <p className="font-body text-body-sm text-light-on-surface-variant text-pretty line-clamp-3">{o.summary}</p>}
                  {o.price && <p className="font-label text-label-md text-light-on-surface mt-auto">{o.price}</p>}
                </article>
              ))}
            </div>
          )}
        </section>
      )}
      {b.work && (
        <section aria-label="Work done" className="jt-section-card flex flex-col gap-gutter-md">
          <h2 className="font-title text-title-lg">Projects and work done</h2>
          {b.work.length === 0 ? <p className="font-body text-body-sm text-light-on-surface-variant">{b.mine ? 'Add projects you have delivered below, so members can see your work.' : 'No projects added yet. Deals completed through Jaipur Technology are counted above.'}</p> : (
            <ol className="flex flex-col divide-y divide-light-outline-variant">
              {b.work.map((w) => (
                <li key={w.id} className="py-gutter-sm flex flex-col gap-0.5">
                  <span className="font-title text-title-md text-light-on-surface">{w.title}</span>
                  {(w.clientName || w.year || w.machines) && <span className="font-label text-label-sm text-light-on-surface-variant">{[w.clientName && `For ${w.clientName}`, w.machines && `Machines: ${w.machines}`, w.year].filter(Boolean).join(' · ')}</span>}
                  {w.description && <span className="font-body text-body-sm text-light-on-surface-variant text-pretty">{w.description}</span>}
                </li>
              ))}
            </ol>
          )}
        </section>
      )}
      {b.growth && (
        <section className="jt-section-card flex flex-col gap-gutter-md">
          <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
            <h2 className="font-title text-title-lg">Growth since joining</h2>
            <GrowthBadges growth={b.growth} />
          </div>
          {s.length < 2 ? <p className="font-body text-body-sm text-light-on-surface-variant">Not enough months recorded yet.</p> : (
            <div className="grid grid-cols-1 md:grid-cols-3 gap-gutter-lg">
              <div><h3 className="font-label text-label-md text-light-on-surface-variant">Revenue (first month = 100)</h3><LineChart label="Revenue index" points={s.map((x) => ({ x: monthName(x.month), y: x.revenueIndex }))} /></div>
              <div><h3 className="font-label text-label-md text-light-on-surface-variant">Team size</h3><LineChart label="Team size" tone="text-light-secondary" points={s.map((x) => ({ x: monthName(x.month), y: x.teamSize }))} /></div>
              <div><h3 className="font-label text-label-md text-light-on-surface-variant">Clients</h3><LineChart label="Clients" tone="text-light-tertiary" points={s.map((x) => ({ x: monthName(x.month), y: x.clients }))} /></div>
            </div>
          )}
        </section>
      )}
    </div>
  );
}

export function BusinessView() {
  const { slug } = useParams();
  const [b, setB] = useState(null);
  const [error, setError] = useState('');
  useEffect(() => { businessView(slug).then(setB).catch((e) => setError(e.message)); }, [slug]);
  return (
    <PageShell section="Business Profile">
      <FormError error={error} />
      {b && <ProfileCard b={b} />}
      {b?.mine && <Link to="/business" className="jt-btn-secondary self-start"><Icon name="edit" />Edit my profile</Link>}
      <Link to="/businesses" className="jt-btn-soft self-start"><Icon name="groups" />The Jaipur Technology group</Link>
    </PageShell>
  );
}

export function Directory() {
  const [q, setQ] = useState('');
  const [kind, setKind] = useState('all');
  const [list, setList] = useState(null);
  const [error, setError] = useState('');
  useEffect(() => { const t = setTimeout(() => businessDirectory(q, kind).then(setList).catch((e) => setError(e.message)), 250); return () => clearTimeout(t); }, [q, kind]);
  return (
    <PageShell section="The Group">
      <PageIntro eyebrow="THE JAIPUR TECHNOLOGY GROUP" title="Businesses growing together"
        text="Every business here works through Jaipur Technology. Profiles show how long each has been in the group and how it has grown, in percentages only." />
      <div className="flex flex-wrap items-center gap-gutter-sm">
        <label htmlFor="dir-q" className="sr-only">Search businesses</label>
        <input id="dir-q" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search name, industry or city" className="jt-input w-72" />
        <Segmented value={kind} onChange={setKind} options={[['all', 'All'], ['provider', 'Partners'], ['customer', 'Clients']]} />
      </div>
      <FormError error={error} />
      {list && list.length === 0 && <Empty>No businesses found.</Empty>}
      <ShowMore items={list || []} resetKey={`${q}${kind}`} label="businesses">{(visible) => (
        <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-gutter-md">
          {visible.map((b) => (
            <Link key={b.slug} to={`/business/${b.slug}`} className="jt-card p-gutter-lg flex flex-col gap-gutter-xs hover:-translate-y-0.5 transition-transform duration-state-change">
              <span className="flex items-center gap-gutter-xs font-title text-title-md text-light-on-surface">{b.name}{b.verified && <Icon name="verified" className="text-light-primary text-[18px]" />}</span>
              <span className="font-body text-body-sm text-light-on-surface-variant">{[TYPE[b.businessType], b.industry, b.city].filter(Boolean).join(' · ')}</span>
              <span className="font-label text-label-sm text-light-primary">{TIER[b.tier]} · since {formatDate(b.joinedOn)}</span>
              <GrowthBadges growth={b.growth} />
            </Link>
          ))}
        </div>
      )}</ShowMore>
    </PageShell>
  );
}

export function MyBusiness() {
  const toast = useToast();
  const { refresh } = useAuth();
  const [b, setB] = useState(null);
  const [f, setF] = useState(null);
  const [g, setG] = useState({ month: new Date().toISOString().slice(0, 7), revenueText: '', teamSize: '', clients: '', note: '' });
  const [error, setError] = useState('');
  const load = useCallback(() => myBusiness().then((x) => { setB(x); setF({ name: x.name, businessType: x.businessType, industry: x.industry, city: x.city, about: x.about, address: x.address || '', serves: x.serves ?? '', roleTitle: x.roleTitle || '', experienceYears: x.experienceYears ?? '', foundedYear: x.foundedYear || '', teamSize: x.teamSize ?? '', listed: x.listed, showGrowth: x.showGrowth }); }).catch((e) => setError(e.message)), []);
  useEffect(() => { load(); }, [load]);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value });
  async function save(e) { e.preventDefault(); try { await saveMyBusiness(f); await refresh(); toast('Profile saved. Your offerings follow your business type.'); load(); } catch (err) { toast(err.message, 'error'); } }
  async function addMonth(e) { e.preventDefault(); try { await saveGrowth(g); toast('Month saved.'); setG({ ...g, revenueText: '', note: '' }); load(); } catch (err) { toast(err.message, 'error'); } }
  const link = b ? `${window.location.origin}/signup?ref=${b.referralCode}` : '';
  return (
    <PageShell section="My Business">
      <PageIntro eyebrow="YOUR PLACE IN THE JAIPUR TECHNOLOGY GROUP" title="Business profile"
        text="This is how other businesses in the group see you. Your money figures stay private: members only see growth in percentages.">
        {b && <Link to={`/business/${b.slug}`} className="jt-btn-secondary"><Icon name="visibility" />See it as others do</Link>}
      </PageIntro>
      <FormError error={error} />
      {b && f && (
        <>
          <ProfileCard b={b} />
          <form onSubmit={save} className="jt-section-card grid grid-cols-1 md:grid-cols-2 gap-gutter-md">
            <h2 className="md:col-span-2 font-title text-title-lg">About your business</h2>
            <Field label="Business name" htmlFor="bz-n"><input id="bz-n" required minLength={2} maxLength={160} value={f.name} onChange={set('name')} className="jt-input" /></Field>
            <Field label="Your role" htmlFor="bz-r"><input id="bz-r" maxLength={120} value={f.roleTitle} onChange={set('roleTitle')} className="jt-input" /></Field>
            <Field label="Kind of member" htmlFor="bz-t"><select id="bz-t" value={f.businessType} onChange={set('businessType')} className="jt-input">{BUSINESS_TYPES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
            <Field label="Industry" htmlFor="bz-i"><input id="bz-i" maxLength={80} value={f.industry} onChange={set('industry')} className="jt-input" /></Field>
            <Field label="City" htmlFor="bz-c"><input id="bz-c" maxLength={80} value={f.city} onChange={set('city')} className="jt-input" /></Field>
            <Field label="Founded in" htmlFor="bz-y"><input id="bz-y" type="number" min="1900" max="2100" value={f.foundedYear} onChange={set('foundedYear')} className="jt-input" /></Field>
            <Field label="Team size" htmlFor="bz-s"><input id="bz-s" type="number" min="0" value={f.teamSize} onChange={set('teamSize')} className="jt-input" /></Field>
            <div className="md:col-span-2"><Field label="What you serve" htmlFor="bz-sv"><textarea id="bz-sv" rows={2} maxLength={600} value={f.serves} onChange={set('serves')} className="jt-input" /></Field></div>
            <Field label="Years of experience" htmlFor="bz-ex"><input id="bz-ex" type="number" min="0" max="80" value={f.experienceYears} onChange={set('experienceYears')} className="jt-input" /></Field>
            <div className="md:col-span-2"><Field label="Description" htmlFor="bz-a"><textarea id="bz-a" rows={3} maxLength={1200} value={f.about} onChange={set('about')} className="jt-input" /></Field></div>
            <div className="md:col-span-2"><Field label="Address (only you and the Jaipur Technology team see it)" htmlFor="bz-ad"><textarea id="bz-ad" rows={2} maxLength={300} value={f.address} onChange={set('address')} className="jt-input" /></Field></div>
            <label className="inline-flex items-center gap-gutter-xs font-body text-body-md"><input type="checkbox" checked={f.listed} onChange={set('listed')} />Show my business in the group directory</label>
            <label className="inline-flex items-center gap-gutter-xs font-body text-body-md"><input type="checkbox" checked={f.showGrowth} onChange={set('showGrowth')} />Show my growth (percentages only)</label>
            <button type="submit" className="jt-btn-primary md:col-span-2 justify-self-start">Save Profile</button>
          </form>
          <WorkEditor work={b.work} onChange={load} />
          <section className="jt-section-card flex flex-col gap-gutter-md">
            <h2 className="font-title text-title-lg">Record a month</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">Add your figures once a month. Revenue stays between you and Jaipur Technology; members see only the growth percentage.</p>
            <form onSubmit={addMonth} className="grid grid-cols-2 lg:grid-cols-5 gap-gutter-sm items-end">
              <Field label="Month" htmlFor="gr-m"><input id="gr-m" type="month" required value={g.month} onChange={(e) => setG({ ...g, month: e.target.value })} className="jt-input" /></Field>
              <Field label="Revenue (₹)" htmlFor="gr-r"><input id="gr-r" value={g.revenueText} onChange={(e) => setG({ ...g, revenueText: e.target.value })} className="jt-input" placeholder="18 Lakh" /></Field>
              <Field label="Team size" htmlFor="gr-t"><input id="gr-t" type="number" min="0" value={g.teamSize} onChange={(e) => setG({ ...g, teamSize: e.target.value })} className="jt-input" /></Field>
              <Field label="Clients" htmlFor="gr-c"><input id="gr-c" type="number" min="0" value={g.clients} onChange={(e) => setG({ ...g, clients: e.target.value })} className="jt-input" /></Field>
              <button type="submit" className="jt-btn-primary">Save Month</button>
            </form>
            <ShowMore items={[...(b.growth?.series || [])].reverse()} label="months">{(visible) => (
              <ul className="flex flex-col divide-y divide-light-outline-variant">
                {visible.map((x) => (
                  <li key={x.month} className="py-1.5 flex items-center justify-between gap-gutter-sm font-body text-body-sm">
                    <span><b>{monthName(x.month)}</b> · revenue {x.revenueRupees != null ? rupeesShort(x.revenueRupees) : '—'} · team {x.teamSize ?? '—'} · clients {x.clients ?? '—'}</span>
                    <button type="button" onClick={async () => { await deleteGrowth(x.month); load(); }} className="font-label text-label-sm text-light-error hover:underline">Remove</button>
                  </li>
                ))}
              </ul>
            )}</ShowMore>
          </section>
          <section className="jt-section-card flex flex-col gap-gutter-sm">
            <h2 className="font-title text-title-lg">Bring businesses to the group</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">Share your invite link. Businesses that join through it count on your profile.</p>
            <div className="flex flex-wrap gap-gutter-sm">
              <input readOnly aria-label="Your invite link" value={link} className="jt-input flex-1 min-w-[240px] font-mono" onFocus={(e) => e.target.select()} />
              <button type="button" onClick={() => navigator.clipboard?.writeText(link).then(() => toast('Link copied.'))} className="jt-btn-secondary"><Icon name="content_copy" />Copy</button>
            </div>
            {b.referrals.length > 0 && <p className="font-body text-body-sm">Joined through you: {b.referrals.map((r) => r.name).join(', ')}</p>}
            {b.referredBy && <p className="font-body text-body-sm text-light-on-surface-variant">You joined through {b.referredBy}.</p>}
          </section>
        </>
      )}
    </PageShell>
  );
}

// Work done: projects the member has delivered, shown on their profile page to every member who can see it
function WorkEditor({ work, onChange }) {
  const toast = useToast();
  const blank = { id: '', title: '', clientName: '', machines: '', year: '', description: '' };
  const [w, setW] = useState(blank);
  if (!work) return <section className="jt-section-card"><h2 className="font-title text-title-lg">Work done</h2><p className="font-body text-body-sm text-light-on-surface-variant mt-gutter-xs">Adding your projects opens after Jaipur Technology’s next database update.</p></section>;
  const setF = (k) => (e) => setW({ ...w, [k]: e.target.value });
  async function save(e) {
    e.preventDefault();
    try { await saveMyWork(w); toast(w.id ? 'Work updated.' : 'Work added to your profile.'); setW(blank); onChange(); } catch (err) { toast(err.message, 'error'); }
  }
  async function remove(x) {
    if (!window.confirm(`Remove “${x.title}” from your profile?`)) return;
    try { await deleteMyWork(x.id); toast('Removed.'); onChange(); } catch (err) { toast(err.message, 'error'); }
  }
  return (
    <section className="jt-section-card flex flex-col gap-gutter-md">
      <h2 className="font-title text-title-lg">Projects and work done</h2>
      <p className="font-body text-body-sm text-light-on-surface-variant">Projects you have delivered or are working on. Members who can see your profile see these.</p>
      <form onSubmit={save} className="grid grid-cols-1 md:grid-cols-4 gap-gutter-sm items-end">
        <div className="md:col-span-2"><Field label="Project" htmlFor="wk-t"><input id="wk-t" required minLength={3} maxLength={120} value={w.title} onChange={setF('title')} className="jt-input" placeholder="SCADA retrofit for a steel plant" /></Field></div>
        <Field label="For (client, optional)" htmlFor="wk-c"><input id="wk-c" maxLength={120} value={w.clientName} onChange={setF('clientName')} className="jt-input" /></Field>
        <div className="md:col-span-2"><Field label="Machines or systems" htmlFor="wk-m"><input id="wk-m" maxLength={300} value={w.machines} onChange={setF('machines')} className="jt-input" placeholder="Siemens S7-1500, ABB ACS880" /></Field></div>
        <Field label="Year" htmlFor="wk-y"><input id="wk-y" type="number" min="1950" max="2100" value={w.year} onChange={setF('year')} className="jt-input" /></Field>
        <div className="md:col-span-4"><Field label="What you did" htmlFor="wk-d"><textarea id="wk-d" rows={2} maxLength={600} value={w.description} onChange={setF('description')} className="jt-input" /></Field></div>
        <div className="md:col-span-4 flex gap-gutter-sm">
          <button type="submit" className="jt-btn-primary">{w.id ? 'Save Changes' : 'Add Work'}</button>
          {w.id && <button type="button" onClick={() => setW(blank)} className="jt-btn-secondary">Cancel</button>}
        </div>
      </form>
      {work.length > 0 && (
        <ul className="flex flex-col divide-y divide-light-outline-variant">
          {work.map((x) => (
            <li key={x.id} className="py-1.5 flex items-center justify-between gap-gutter-sm font-body text-body-sm">
              <span><b>{x.title}</b>{x.year ? ` · ${x.year}` : ''}{x.clientName ? ` · for ${x.clientName}` : ''}{x.machines ? ` · ${x.machines}` : ''}</span>
              <span className="flex gap-gutter-sm">
                <button type="button" onClick={() => setW({ id: x.id, title: x.title, clientName: x.clientName || '', machines: x.machines || '', year: x.year ?? '', description: x.description || '' })} className="font-label text-label-sm text-light-primary hover:underline">Edit</button>
                <button type="button" onClick={() => remove(x)} className="font-label text-label-sm text-light-error hover:underline">Remove</button>
              </span>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
