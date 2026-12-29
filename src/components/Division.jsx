import { useEffect, useRef, useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import Icon from './Icon.jsx';
import { Field, FormError } from './Field.jsx';
import { useAuth } from '../lib/auth.jsx';
import { useToast } from './Toast.jsx';
import { getCatalog, getPublicOffers, submitEnquiry, submitLoan } from '../lib/db.js';
import { DIVISIONS } from '../data/divisions.js';
import { ShowMore } from './ShowMore.jsx';
import Segmented from './Segmented.jsx';
import { E } from '../lib/pageContent.jsx';
import { canBuy, mainAction } from './OfferingDialogs.jsx';
import { useCart } from '../lib/cart.jsx';
import { canOpen, CATEGORY_LABEL, INSTITUTION_GROUPS, INSTITUTION_LABEL, institutionGroup } from '../lib/offerings.js';

export const TONE = {
  grow: { hero: 'bg-light-primary text-light-on-primary', soft: 'text-light-on-primary-container', text: 'text-light-primary', bg: 'bg-light-primary', border: 'border-light-primary', hoverBorder: 'hover:border-light-primary', btn: 'bg-light-primary hover:bg-light-primary-container', hoverBg: 'hover:bg-light-primary hover:text-light-on-primary' },
  run: { hero: 'bg-light-secondary text-light-on-secondary', soft: 'text-light-secondary-container', text: 'text-light-secondary', bg: 'bg-light-secondary', border: 'border-light-secondary', hoverBorder: 'hover:border-light-secondary', btn: 'bg-light-secondary hover:bg-light-on-secondary-container', hoverBg: 'hover:bg-light-secondary hover:text-light-on-secondary' },
  visibility: { hero: 'bg-light-tertiary text-light-on-tertiary', soft: 'text-light-on-tertiary-container', text: 'text-light-tertiary', bg: 'bg-light-tertiary', border: 'border-light-tertiary', hoverBorder: 'hover:border-light-tertiary', btn: 'bg-light-tertiary hover:bg-light-tertiary-container', hoverBg: 'hover:bg-light-tertiary hover:text-light-on-tertiary' },
  finance: { hero: 'bg-light-inverse-surface text-light-inverse-on-surface', soft: 'text-light-inverse-primary', text: 'text-light-primary', bg: 'bg-light-primary', border: 'border-light-primary', hoverBorder: 'hover:border-light-primary', btn: 'bg-light-primary hover:bg-light-primary-container', hoverBg: 'hover:bg-light-primary hover:text-light-on-primary' },
};

// Switch between the sections the business can open; also remembers the last one, so the four-section
// home page is shown only until the business has picked a section once.
const SECTION_TABS = [['grow', 'Grow', 'trending_up'], ['run', 'Run', 'settings_suggest'], ['visibility', 'Visibility', 'visibility'], ['finance', 'Finance', 'account_balance']];
export const lastSectionKey = (user) => `jt.section.${user?.id || 'guest'}`;
export function SectionTabs({ pillar }) {
  const { user } = useAuth();
  useEffect(() => { if (pillar === 'advanced') return; try { localStorage.setItem(lastSectionKey(user), pillar); } catch { /* private mode */ } }, [user, pillar]);
  // Advanced shows only for a profile the Superadmin invited to at least one Advanced offering
  const open = [...SECTION_TABS.filter(([v]) => canOpen(user, v)), ...(user?.access?.advanced ? [['advanced', 'Advanced', 'workspace_premium']] : [])];
  if (open.length < 2) return null;
  return (
    <nav aria-label="Sections" className="flex flex-wrap gap-gutter-xs -mb-gutter-md">
      {open.map(([v, l, icon]) => (
        <Link key={v} to={`/${v}`} aria-current={v === pillar ? 'page' : undefined}
          className={`inline-flex items-center gap-gutter-xs rounded-full px-gutter-md py-1.5 font-label text-label-md border transition-colors duration-state-change ${v === pillar ? 'bg-light-on-surface text-light-surface border-light-on-surface' : 'border-light-outline-variant text-light-on-surface-variant hover:bg-light-surface-container-low'}`}>
          <Icon name={icon} className="text-[18px]" />{l}
        </Link>
      ))}
    </nav>
  );
}

// A small heading for the section (v0.14, R26.2): the offerings take the space under it
export function PillarHero({ pillar }) {
  const d = DIVISIONS[pillar];
  const t = TONE[pillar];
  return (
    <>
    <SectionTabs pillar={pillar} />
    <header className="flex items-center gap-gutter-sm animate-fade-up">
      <span className={`w-10 h-10 rounded-full ${t.bg} text-white flex items-center justify-center shrink-0`}><Icon name={d.icon} className="text-[22px]" /></span>
      <div className="flex flex-col min-w-0">
        <h1 className="font-title text-title-lg text-light-on-surface"><E k="hero.title" label="Page heading" d={d.title} /></h1>
        <p className="font-body text-body-sm text-light-on-surface-variant truncate"><E k="hero.tagline" label="Tagline" d={d.tagline} /></p>
      </div>
    </header>
    </>
  );
}

// The four-step interactive walkthrough on each division page
export function StageDemo({ pillar }) {
  const { demo } = DIVISIONS[pillar];
  const t = TONE[pillar];
  const [step, setStep] = useState(0);
  const [playing, setPlaying] = useState(false);
  const timer = useRef(null);
  useEffect(() => () => clearInterval(timer.current), []);

  function play() {
    clearInterval(timer.current);
    let i = 0;
    setStep(0); setPlaying(true);
    timer.current = setInterval(() => {
      i += 1;
      if (i >= demo.steps.length) { clearInterval(timer.current); setPlaying(false); return; }
      setStep(i);
    }, 1600);
  }
  const s = demo.steps[step];

  return (
    <section aria-labelledby={`${pillar}-demo-heading`} className="jt-section-card">
      <div className="flex flex-wrap items-center justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-md">
        <div className="flex flex-col gap-gutter-xs">
          <span className={`font-mono text-label-sm ${t.text}`}>{demo.eyebrow}</span>
          <h2 id={`${pillar}-demo-heading`} className="font-headline text-headline-md text-light-on-surface">{demo.title}</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">{demo.text}</p>
        </div>
        <button type="button" onClick={play} disabled={playing} className={`jt-btn-primary ${t.btn}`}>
          <Icon name={playing ? 'pause' : 'play_arrow'} /><span>{demo.play}</span>
        </button>
      </div>
      <div className="w-full h-1.5 rounded-full bg-light-surface-container-low overflow-hidden" role="progressbar" aria-valuemin={1} aria-valuemax={4} aria-valuenow={step + 1}>
        <div className={`h-full ${t.bg} transition-[width] duration-500 ease-out`} style={{ width: `${((step + 1) / demo.steps.length) * 100}%` }} />
      </div>
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-gutter-lg items-stretch">
        <div className="lg:col-span-5 flex flex-col gap-gutter-sm">
          {demo.steps.map((st, i) => (
            <button key={st.step || st.label} type="button" onClick={() => { clearInterval(timer.current); setPlaying(false); setStep(i); }} aria-pressed={i === step}
              className={`text-left rounded-lg border p-gutter-md transition-colors duration-state-change ${i === step ? `${t.border} bg-light-surface-container-low` : `border-light-outline-variant bg-light-surface-container-lowest ${t.hoverBorder}`}`}>
              <div className="flex items-center justify-between gap-gutter-sm">
                <span className={`font-mono text-label-sm ${i === step ? t.text : 'text-light-on-surface-variant'}`}>{st.step || st.label}</span>
                <Icon name={st.icon} className={`text-[18px] ${i === step ? t.text : 'text-light-on-surface-variant'}`} />
              </div>
              <p className="font-title text-title-md text-light-on-surface mt-1">{st.title}</p>
              <p className="font-body text-body-sm text-light-on-surface-variant">{st.desc}</p>
            </button>
          ))}
        </div>
        <div className="lg:col-span-7 rounded-lg bg-light-surface-container-low p-gutter-lg md:p-gutter-xl flex flex-col justify-between gap-gutter-lg border border-light-outline-variant">
          <div key={step} className="flex flex-col gap-gutter-md animate-fade-up">
            <div className="flex items-center justify-between gap-gutter-sm">
              <span className={`px-gutter-md py-1 rounded-full ${t.bg} text-white font-mono text-label-sm`}>{s.badge}</span>
              <span className={`font-mono text-label-sm tabular-nums ${t.text}`}>{demo.live}</span>
            </div>
            <h3 className="font-headline text-headline-md text-light-on-surface">{s.panelTitle}</h3>
            <p className="font-body text-body-md text-light-on-surface-variant text-pretty">{s.panelText}</p>
            <div className="bg-light-surface-container-lowest rounded-lg p-gutter-lg soft-card-shadow flex flex-col gap-gutter-sm border border-light-outline-variant">
              <div className="flex items-center justify-between gap-gutter-sm border-b border-light-outline-variant pb-gutter-xs">
                <span className={`font-mono text-label-sm ${t.text}`}>{s.label}</span>
                <span className="font-mono text-label-sm text-light-secondary">{s.status}</span>
              </div>
              <p className="font-mono text-body-sm text-light-on-surface">{s.payload}</p>
            </div>
          </div>
          <div className="grid grid-cols-3 gap-gutter-sm pt-gutter-sm border-t border-light-outline-variant">
            {demo.stats.map(([v, l]) => (
              <div key={l} className="flex flex-col">
                <span className={`font-headline text-title-lg tabular-nums ${t.text}`}>{v}</span>
                <span className="font-body text-body-sm text-light-on-surface-variant">{l}</span>
              </div>
            ))}
          </div>
        </div>
      </div>
      <p className="font-body text-body-sm text-light-on-surface-variant">Illustrative walkthrough. Figures are examples, not your data.</p>
    </section>
  );
}

// The offerings this business can open in a section; each opens in a popup (Rules R17.3, R26.3)
export function SectionOfferings({ pillar, items, onOpen, onAct, heading = true }) {
  const { user } = useAuth();
  const t = TONE[pillar];
  if (!items) return <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>;
  return (
    <section aria-label={`${DIVISIONS[pillar].section} offerings`} className="flex flex-col gap-gutter-md">
      {heading && (
        <div className="flex flex-col gap-gutter-xs">
          <span className={`font-mono text-label-sm ${t.text}`}><E k="offerings.eyebrow" label="Offerings: small heading" d="OFFERINGS FOR YOUR BUSINESS" /></span>
          <h2 className="font-title text-title-lg text-light-on-surface"><E k="offerings.title" label="Offerings: heading" d={`What ${DIVISIONS[pillar].section} can do for you`} /></h2>
        </div>
      )}
      {user?.access?.profileComplete === false && <Link to="/welcome" className="font-label text-label-md text-light-primary underline self-start">Fill in your company profile to see the offerings meant for you</Link>}
      {items.length === 0 ? <p className="font-body text-body-md text-light-on-surface-variant">Nothing is listed for your kind of business here yet. Message Jaipur Technology and tell us what you need.</p>
        : <OfferingCards pillar={pillar} items={items} onOpen={onOpen} onAct={onAct} />}
    </section>
  );
}


// Offerings are kept for the visit, per account, and all four sections load together (v0.14.1, R26.10), so moving
// between Grow, Run, Visibility and Finance shows them at once instead of waiting for each page to ask again.
const catalogCache = new Map(); // `${userId}:${pillar}` -> { items, promise while loading }
const ALL_PILLARS = ['grow', 'run', 'visibility', 'finance'];
function fetchCatalog(uid, pillar) {
  const k = `${uid}:${pillar}`; const c = catalogCache.get(k);
  if (c?.promise) return c.promise;
  const promise = getCatalog(pillar).then((items) => { catalogCache.set(k, { items }); return items; })
    .catch((e) => { catalogCache.delete(k); throw e; });
  catalogCache.set(k, { ...c, promise });
  return promise;
}
export function prefetchCatalogs(uid) { ALL_PILLARS.forEach((p) => { if (!catalogCache.get(`${uid}:${p}`)) fetchCatalog(uid, p).catch(() => {}); }); }
export function useCatalog(pillar) {
  const { user } = useAuth();
  const uid = user?.id || 'guest';
  const [items, setItems] = useState(() => catalogCache.get(`${uid}:${pillar}`)?.items || null);
  const [error, setError] = useState('');
  useEffect(() => {
    let alive = true;
    const c = catalogCache.get(`${uid}:${pillar}`);
    setItems(c?.items || null); setError('');
    // Show what is kept at once, then refresh it (a load already under way is shared)
    fetchCatalog(uid, pillar)
      .then((rows) => { if (alive) setItems(rows); })
      .catch((e) => { if (alive) { setError(e.message); setItems((cur) => cur || []); } });
    prefetchCatalogs(uid);
    return () => { alive = false; };
  }, [uid, pillar]);
  return { items, error };
}

export function useHashScroll(ready) {
  const { hash } = useLocation();
  useEffect(() => {
    if (!ready || !hash) return;
    const el = document.getElementById(hash.slice(1));
    if (el) setTimeout(() => el.scrollIntoView({ behavior: 'smooth', block: 'start' }), 80);
  }, [hash, ready]);
}

export function SignInPrompt({ what = 'send an enquiry' }) {
  const { user } = useAuth();
  const location = useLocation();
  if (user && !['customer', 'provider'].includes(user.role)) {
    return (
      <div className="rounded bg-light-surface-container-low p-gutter-md flex items-start gap-gutter-sm">
        <Icon name="info" className="text-[20px] text-light-tertiary shrink-0" />
        <p className="font-body text-body-sm text-light-on-surface-variant">
          You are signed in as a {user.role === 'partner' ? 'partner bank officer' : 'Superadmin'}. Business accounts {what}; you can review them from your {user.role === 'partner' ? 'Partner Portal' : 'dashboard'}.
        </p>
      </div>
    );
  }
  return (
    <div className="rounded bg-light-surface-container-low p-gutter-md flex flex-col gap-gutter-sm">
      <div className="flex items-start gap-gutter-sm">
        <Icon name="lock" className="text-[20px] text-light-primary shrink-0" />
        <p className="font-body text-body-sm text-light-on-surface-variant">Log in with your company account to {what}. It goes straight to the Jaipur Technology Superadmin and shows up in My Requests.</p>
      </div>
      <div className="flex flex-wrap gap-gutter-sm">
        <Link to="/login" state={{ from: location.pathname + location.hash }} className="jt-btn-primary">Switch / Log In</Link>
        <Link to="/signup" className="jt-btn-secondary">Create Account</Link>
      </div>
    </div>
  );
}

export function SubmittedNotice({ result, onAgain }) {
  return (
    <div role="status" className="rounded bg-light-secondary-container text-light-on-secondary-container p-gutter-md flex flex-col gap-gutter-sm animate-fade-up">
      <div className="flex items-center gap-gutter-sm">
        <Icon name="task_alt" className="text-[20px]" />
        <span className="font-label text-label-lg">Sent to Superadmin · <span className="font-mono tabular-nums">#{result.ref}</span></span>
      </div>
      <p className="font-body text-body-sm">Track its status any time in My Requests.</p>
      <div className="flex flex-wrap gap-gutter-sm">
        <Link to="/my-requests" className="font-label text-label-md underline">View Tracker</Link>
        {onAgain && <button type="button" onClick={onAgain} className="font-label text-label-md underline">Send another</button>}
      </div>
    </div>
  );
}

const FORM_TEXT = {
  grow: { label: 'Selected Practice', notesLabel: 'Plant / Architecture Scope', notesPh: 'Describe target lines, legacy SCADA/PLC setup, or expansion timeline...', submit: 'Submit Grow Enquiry', what: 'send a Grow enquiry' },
  visibility: { label: 'Selected Program', notesLabel: 'Target Markets & Channels', notesPh: 'Specify target industrial corridors, directories, or search terms...', submit: 'Submit Visibility Enquiry', what: 'send a Visibility enquiry' },
  run: { label: 'Selected Module', notesLabel: 'Quantity / Plant Requirement', notesPh: 'e.g. 4 units for Sitapura Line 2', submit: 'Send to Superadmin', what: 'enquire about Run modules' },
};

// Enquiry form for Grow, Run and Visibility offerings
export function OfferingEnquiryForm({ pillar, items, selected, setSelected, onDone }) {
  const { user } = useAuth();
  const toast = useToast();
  const f = FORM_TEXT[pillar];
  const [company, setCompany] = useState('');
  const [email, setEmail] = useState('');
  const [notes, setNotes] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [result, setResult] = useState(null);

  useEffect(() => {
    if (user) { setCompany((c) => c || user.company || ''); setEmail((e) => e || user.email || ''); }
  }, [user]);

  if (!user || !['customer', 'provider'].includes(user.role)) return <SignInPrompt what={f.what} />;
  if (result) return <SubmittedNotice result={result} onAgain={() => { setResult(null); setNotes(''); }} />;

  async function submit(e) {
    e.preventDefault();
    setError(''); setBusy(true);
    try {
      const enquiry = await submitEnquiry({ pillar, item: selected, company, contactEmail: email, notes });
      setResult(enquiry);
      toast(`Enquiry #${enquiry.ref} sent to Superadmin.`);
      onDone?.(enquiry);
    } catch (err) {
      setError(err.message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <form onSubmit={submit} className="flex flex-col gap-gutter-md">
      <Field label={f.label} htmlFor={`${pillar}-item`}>
        <select id={`${pillar}-item`} value={selected} onChange={(e) => setSelected(e.target.value)} className="jt-input">
          {items.map((it) => <option key={it.key} value={it.title}>{it.title}</option>)}
        </select>
      </Field>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
        <Field label="Company Name" htmlFor={`${pillar}-company`}>
          <input id={`${pillar}-company`} required value={company} onChange={(e) => setCompany(e.target.value)} placeholder="Jaipur Industrial Works" className="jt-input" />
        </Field>
        <Field label="Work Email" htmlFor={`${pillar}-email`}>
          <input id={`${pillar}-email`} type="email" required value={email} onChange={(e) => setEmail(e.target.value)} placeholder="arjun.sharma@jaipurtech.in" className="jt-input" />
        </Field>
      </div>
      <Field label={f.notesLabel} htmlFor={`${pillar}-notes`}>
        {pillar === 'run'
          ? <input id={`${pillar}-notes`} required value={notes} onChange={(e) => setNotes(e.target.value)} placeholder={f.notesPh} className="jt-input" maxLength={2000} />
          : <textarea id={`${pillar}-notes`} rows={4} value={notes} onChange={(e) => setNotes(e.target.value)} placeholder={f.notesPh} className="jt-input resize-y" maxLength={2000} />}
      </Field>
      <FormError error={error} />
      <button type="submit" disabled={busy} className={`jt-btn-primary w-full sm:w-auto sm:self-end ${TONE[pillar].btn}`}>
        <span>{busy ? 'Sending…' : f.submit}</span><Icon name="send" />
      </button>
    </form>
  );
}

const RATE_TONES = ['text-light-primary', 'text-light-secondary', 'text-light-tertiary'];

// Partner bank listings plus the "Capital & Bank Enquiry" form (Finance pages)
export function CapitalEnquiry({ capitalItems = [], preselect, onPreselectUsed, showListings = true }) {
  const { user } = useAuth();
  const toast = useToast();
  const [offers, setOffers] = useState(null);
  const [inst, setInst] = useState('all');
  const [choice, setChoice] = useState('');
  const [amount, setAmount] = useState('');
  const [company, setCompany] = useState('');
  const [purpose, setPurpose] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [result, setResult] = useState(null);

  useEffect(() => { getPublicOffers().then(setOffers).catch(() => setOffers([])); }, []);
  useEffect(() => { if (user?.company) setCompany((c) => c || user.company); }, [user]);
  useEffect(() => {
    if (!choice && offers?.length) setChoice(capitalItems[0] ? `item:${capitalItems[0].title}` : `offer:${offers[0].id}`);
  }, [offers, capitalItems, choice]);
  useEffect(() => {
    if (preselect) {
      setChoice(preselect);
      document.getElementById('enquiry')?.scrollIntoView({ behavior: 'smooth', block: 'start' });
      onPreselectUsed?.();
    }
  }, [preselect, onPreselectUsed]);

  async function submit(e) {
    e.preventDefault();
    setError(''); setBusy(true);
    try {
      let out;
      if (choice.startsWith('offer:')) {
        out = await submitLoan({ offerId: choice.slice(6), amountText: amount, company, purpose });
      } else {
        out = await submitEnquiry({ pillar: 'finance', item: choice.slice(5), company, notes: purpose, amountText: amount });
      }
      setResult(out);
      toast(`Enquiry #${out.ref} sent to Superadmin.`);
    } catch (err) {
      setError(err.message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="grid grid-cols-1 lg:grid-cols-3 gap-gutter-xl items-start">
      {showListings && (
        <section aria-labelledby="bank-offers-heading" className="lg:col-span-2 flex flex-col gap-gutter-md">
          <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
            <h2 id="bank-offers-heading" className="font-headline text-headline-md text-light-on-surface">Banks, NBFCs &amp; Insurers</h2>
            {offers?.length > 0 && <Segmented value={inst} onChange={setInst} options={INSTITUTION_GROUPS.filter(([v]) => v === 'all' || offers.some((o) => institutionGroup(o.bank.kind) === v))} />}
          </div>
          {offers === null && <div className="jt-card p-gutter-xl text-light-on-surface-variant">Loading offers…</div>}
          {offers?.length === 0 && <div className="jt-card p-gutter-xl text-light-on-surface-variant">No offers are listed for your business right now.</div>}
          <ShowMore items={(offers || []).filter((o) => inst === 'all' || institutionGroup(o.bank.kind) === inst)} resetKey={inst} label="offers">{(visible) => visible.map((o, i) => (
            <article key={o.id} style={{ animationDelay: `${i * 60}ms` }} className={`jt-card p-gutter-lg md:p-gutter-xl flex flex-col sm:flex-row sm:items-center justify-between gap-gutter-md animate-fade-up transition-transform duration-state-change hover:-translate-y-0.5 ${choice === `offer:${o.id}` ? 'ring-2 ring-light-primary/40' : ''}`}>
              <div className="flex flex-col gap-gutter-xs">
                <span className={`font-mono text-label-sm tabular-nums ${RATE_TONES[i % 3]}`}>{o.rate}{o.cap ? ` · ${o.cap}` : ''}</span>
                <h3 className="font-title text-title-lg text-light-on-surface">{o.title}</h3>
                {o.description && <p className="font-body text-body-md text-light-on-surface-variant text-pretty">{o.description}</p>}
                <p className="font-label text-label-sm text-light-on-surface-variant">{o.bank.name} · {INSTITUTION_LABEL[o.bank.kind] || 'Bank'} · {CATEGORY_LABEL[o.category] || 'Loan'}</p>
              </div>
              <button type="button" onClick={() => { setChoice(`offer:${o.id}`); document.getElementById('enquiry')?.scrollIntoView({ behavior: 'smooth', block: 'start' }); }}
                className="px-gutter-md py-gutter-sm rounded bg-light-surface-container-low text-light-primary font-label text-label-md hover:bg-light-primary hover:text-light-on-primary transition-colors duration-state-change active:scale-[0.98] shrink-0">Select Offer</button>
            </article>
          ))}</ShowMore>
        </section>
      )}
      <aside id="enquiry" className={`jt-card p-gutter-lg md:p-gutter-xl flex flex-col gap-gutter-md animate-fade-up scroll-mt-24 lg:sticky lg:top-[92px] ${showListings ? '' : 'lg:col-start-3'}`}>
        <div className="flex flex-col gap-gutter-xs border-b border-light-outline-variant pb-gutter-sm">
          <h2 className="font-title text-title-lg text-light-on-surface">Finance &amp; Insurance Enquiry</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Sent to Superadmin &amp; routed to the selected Bank.</p>
        </div>
        {!user || !['customer', 'provider'].includes(user.role) ? <SignInPrompt what="request capital or a bank loan" />
          : result ? <SubmittedNotice result={result} onAgain={() => { setResult(null); setAmount(''); setPurpose(''); }} />
          : (
            <form onSubmit={submit} className="flex flex-col gap-gutter-md">
              <Field label="Selected Offering / Bank" htmlFor="fin-offer">
                <select id="fin-offer" value={choice} onChange={(e) => setChoice(e.target.value)} className="jt-input" required>
                  {capitalItems.length > 0 && (
                    <optgroup label="Capital offerings">
                      {capitalItems.map((c) => <option key={c.key} value={`item:${c.title}`}>{c.title}</option>)}
                    </optgroup>
                  )}
                  {offers?.length > 0 && (
                    <optgroup label="Bank, NBFC and insurance offers">
                      {offers.map((o) => <option key={o.id} value={`offer:${o.id}`}>{o.title}</option>)}
                    </optgroup>
                  )}
                </select>
              </Field>
              <Field label="Required Amount" htmlFor="fin-amount" hint="For example ₹1.5 Cr, 85 Lakh or 2,50,00,000">
                <input id="fin-amount" required value={amount} onChange={(e) => setAmount(e.target.value)} placeholder="e.g. ₹1.5 Cr" className="jt-input" maxLength={40} />
              </Field>
              <Field label="Company Name" htmlFor="fin-company">
                <input id="fin-company" required value={company} onChange={(e) => setCompany(e.target.value)} placeholder="Aravalli Precision Works" className="jt-input" />
              </Field>
              <Field label="Purpose (optional)" htmlFor="fin-purpose">
                <textarea id="fin-purpose" rows={3} value={purpose} onChange={(e) => setPurpose(e.target.value)} placeholder="e.g. 2 CNC machines for Line 4" className="jt-input resize-y" maxLength={1000} />
              </Field>
              <FormError error={error} />
              <button type="submit" disabled={busy || !choice} className="jt-btn-primary w-full"><span>{busy ? 'Sending…' : 'Submit to Superadmin & Bank'}</span></button>
              <p className="font-body text-body-sm text-light-on-surface-variant">This is an enquiry, not a loan application. A bank shares its terms after the Superadmin routes it.</p>
            </form>
          )}
      </aside>
    </div>
  );
}

// Cards for the offerings (v0.14.1, R26.3): no labels; View details on the left and one full button on the right:
// Buy (or Rent) when members can buy it, otherwise Send an Enquiry
export function OfferingCards({ pillar, items, onOpen, onAct }) {
  const t = TONE[pillar];
  const cart = useCart();
  return (
    <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-gutter-md items-stretch">
      {items.map((it, i) => {
        const [, label, icon] = mainAction(it);
        return (
          <article key={it.key} style={{ animationDelay: `${Math.min(i, 8) * 40}ms` }}
            className={`jt-card rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col justify-between gap-gutter-md transition-[transform,border-color] duration-state-change hover:-translate-y-0.5 animate-fade-up ${t.hoverBorder}`}>
            <button type="button" onClick={() => onOpen?.(it)} className="text-left flex flex-col gap-gutter-xs" aria-label={`${it.title}: view details`}>
              <Icon name={it.icon} className={`text-[26px] ${t.text}`} />
              <h3 className="font-title text-title-md text-light-on-surface">{it.title}</h3>
              <p className="font-body text-body-sm text-light-on-surface-variant text-pretty line-clamp-3">{it.body}</p>
            </button>
            <div className="flex items-center justify-between gap-gutter-sm">
              <button type="button" onClick={() => onOpen?.(it)} className={`inline-flex items-center gap-1 font-label text-label-md ${t.text} hover:underline`}>View details</button>
              <span className="flex items-center gap-gutter-xs">
                {/* Add to cart (R30.1): only for items members can buy or rent, and not ones already on their account */}
                {cart.enabled && canBuy(it) && !cart.owned(it.id) && (cart.inCart(it.id)
                  ? <button type="button" onClick={cart.openCart} aria-label={`${it.title} is in your cart: open the cart`} title="In your cart" className={`w-10 h-10 rounded-full border-2 border-current bg-light-surface-container-low inline-flex items-center justify-center ${t.text}`}><Icon name="shopping_cart_checkout" className="text-[20px]" /></button>
                  : <button type="button" onClick={() => cart.add({ ...it, pillar })} aria-label={`Add ${it.title} to cart`} title="Add to cart" className="w-10 h-10 rounded-full border border-light-outline-variant inline-flex items-center justify-center text-light-on-surface hover:border-light-primary"><Icon name="add_shopping_cart" className="text-[20px]" /></button>)}
                <button type="button" onClick={() => (onAct ? onAct(it) : onOpen?.(it))} className={`jt-btn-primary ${t.btn} !px-gutter-md`}><Icon name={icon} className="text-[18px]" />{label}</button>
              </span>
            </div>
          </article>
        );
      })}
    </div>
  );
}

// Finance: offers from banks, NBFCs and insurers, each asked about in a popup
export function BankOffers({ onEnquire }) {
  const [offers, setOffers] = useState(null);
  const [inst, setInst] = useState('all');
  useEffect(() => { getPublicOffers().then(setOffers).catch(() => setOffers([])); }, []);
  if (!offers?.length) return null;
  return (
    <section aria-labelledby="bank-offers-heading" className="flex flex-col gap-gutter-md">
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <h2 id="bank-offers-heading" className="font-title text-title-lg text-light-on-surface">Banks, NBFCs and insurers</h2>
        <Segmented value={inst} onChange={setInst} options={INSTITUTION_GROUPS.filter(([v]) => v === 'all' || offers.some((o) => institutionGroup(o.bank.kind) === v))} />
      </div>
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-gutter-md">
        {offers.filter((o) => inst === 'all' || institutionGroup(o.bank.kind) === inst).map((o, i) => (
          <article key={o.id} className="jt-card p-gutter-lg flex flex-col justify-between gap-gutter-md">
            <div className="flex flex-col gap-gutter-xs">
              <span className={`font-mono text-label-sm tabular-nums ${RATE_TONES[i % 3]}`}>{o.rate}{o.cap ? ` · ${o.cap}` : ''}</span>
              <h3 className="font-title text-title-md text-light-on-surface">{o.title}</h3>
              <p className="font-label text-label-sm text-light-on-surface-variant">{o.bank.name} · {INSTITUTION_LABEL[o.bank.kind] || 'Bank'} · {CATEGORY_LABEL[o.category] || 'Loan'}</p>
              {o.description && <p className="font-body text-body-sm text-light-on-surface-variant line-clamp-3">{o.description}</p>}
            </div>
            <button type="button" onClick={() => onEnquire(o)} className="jt-btn-secondary self-start"><Icon name="send" />Enquire</button>
          </article>
        ))}
      </div>
    </section>
  );
}
