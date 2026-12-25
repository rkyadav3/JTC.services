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
import { BUSINESS_TYPES, businessDirectory, businessView, deleteGrowth, myBusiness, saveGrowth, saveMyBusiness } from '../lib/b2b.js';
import { formatDate, rupeesShort } from '../lib/format.js';
import { useAuth } from '../lib/auth.jsx';

const TYPE = Object.fromEntries(BUSINESS_TYPES);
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
            <span className="font-body text-body-sm text-light-on-surface-variant">{[TYPE[b.businessType], b.industry, b.city, b.foundedYear && `since ${b.foundedYear}`].filter(Boolean).join(' · ')}</span>
          </div>
        </div>
        <div className="flex flex-wrap gap-gutter-xs">
          <span className="px-gutter-sm py-0.5 rounded-full bg-light-primary/10 text-light-primary font-label text-label-sm">Jaipur Technology group · {TIER[b.tier]}</span>
          <span className="px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low font-label text-label-sm">{b.kind === 'provider' ? 'Type 1 · Partner' : 'Type 2 · Client'}</span>
          <span className="px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low font-label text-label-sm">Joined {formatDate(b.joinedOn)} · {b.monthsInGroup} months in the group</span>
          {b.verified && <span className="px-gutter-sm py-0.5 rounded-full bg-success/10 text-success font-label text-label-sm">Quality-verified</span>}
        </div>
        {b.about && <p className="font-body text-body-md text-light-on-surface text-pretty">{b.about}</p>}
      </section>
      <section aria-label="With Jaipur Technology" className="grid grid-cols-2 lg:grid-cols-4 gap-gutter-md">
        <StatTile icon="handshake" label="Deals completed" value={(m.dealsAsProvider || 0) + (m.dealsAsBuyer || 0)} note={b.kind === 'provider' ? `${m.dealsAsProvider || 0} as a supplier` : 'Through Jaipur Technology'} />
        <StatTile icon="verified" label="Quality checks passed" value={m.qualityChecksPassed || 0} tone="text-success" />
        <StatTile icon="task_alt" label="Problems solved" value={m.problemsSolved || 0} tone="text-light-secondary" />
        <StatTile icon="group_add" label="Businesses brought in" value={m.businessesReferred || 0} tone="text-light-tertiary" />
      </section>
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
  const load = useCallback(() => myBusiness().then((x) => { setB(x); setF({ name: x.name, businessType: x.businessType, industry: x.industry, city: x.city, about: x.about, foundedYear: x.foundedYear || '', teamSize: x.teamSize ?? '', listed: x.listed, showGrowth: x.showGrowth }); }).catch((e) => setError(e.message)), []);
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
            <Field label="Type" htmlFor="bz-t"><select id="bz-t" value={f.businessType} onChange={set('businessType')} className="jt-input">{BUSINESS_TYPES.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></Field>
            <Field label="Industry" htmlFor="bz-i"><input id="bz-i" maxLength={80} value={f.industry} onChange={set('industry')} className="jt-input" /></Field>
            <Field label="City" htmlFor="bz-c"><input id="bz-c" maxLength={80} value={f.city} onChange={set('city')} className="jt-input" /></Field>
            <Field label="Founded in" htmlFor="bz-y"><input id="bz-y" type="number" min="1900" max="2100" value={f.foundedYear} onChange={set('foundedYear')} className="jt-input" /></Field>
            <Field label="Team size" htmlFor="bz-s"><input id="bz-s" type="number" min="0" value={f.teamSize} onChange={set('teamSize')} className="jt-input" /></Field>
            <div className="md:col-span-2"><Field label="About" htmlFor="bz-a"><textarea id="bz-a" rows={3} maxLength={1200} value={f.about} onChange={set('about')} className="jt-input" /></Field></div>
            <label className="inline-flex items-center gap-gutter-xs font-body text-body-md"><input type="checkbox" checked={f.listed} onChange={set('listed')} />Show my business in the group directory</label>
            <label className="inline-flex items-center gap-gutter-xs font-body text-body-md"><input type="checkbox" checked={f.showGrowth} onChange={set('showGrowth')} />Show my growth (percentages only)</label>
            <button type="submit" className="jt-btn-primary md:col-span-2 justify-self-start">Save Profile</button>
          </form>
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
