// /signup — Register (v0.13, Rules R25). Everyone registers themselves, in a form of three or four pages:
//   1 Role: type it (search) or pick one of the options; the role decides the kind of member and the pages after it
//   2 Basic details: name, business, email, phone, city, password
//   3 About the business: questions that fit the role (skills, services, products, what they arrange, what they do)
//   4 Past work: job, company, machines (engineers, agencies, repair partners, providers, integrators; optional for
//     companies, OEMs and large providers; none for agents and finance bodies, or a company whose email shows a known brand)
// Each page is checked before the next one opens. How each kind joins (direct or checked by the team) is still the
// Superadmin's setting (R23.3); the account always opens.
import { useEffect, useMemo, useRef, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import AuthShell, { AuthHeading } from '../components/AuthShell.jsx';
import { Field, FormError } from '../components/Field.jsx';
import PasswordInput from '../components/PasswordInput.jsx';
import Icon from '../components/Icon.jsx';
import RoleSearch from '../components/RoleSearch.jsx';
import { supabase } from '../lib/supabase.js';
import { friendly, rpc } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';
import { knownCompany, onboardingRules, ROLE_CATS, ROLES, SELF_CATS } from '../lib/members.js';

// Before the v0.11 database update the newer kinds do not exist yet; register them as the nearest older kind
const OLD_KIND = { repair: 'vendor', insurance_agent: 'vendor', finance_agent: 'vendor', org_finance: 'company', org_insurance: 'company', org_solution: 'company', oem: 'company' };
const blankWork = () => ({ title: '', clientName: '', machines: '', year: '' });

// Page 3 for each kind: its title, what "serves" is called, and how experience is asked
const ABOUT = {
  engineer: { title: 'Your skills and experience', serves: ['Your skills', 'For example PLC, SCADA, drives, panels, and the industries you have worked in.'], exp: 'Years of experience', name: 'Business name (or your name)' },
  agency: { title: 'Your agency', serves: ['Services your team provides', 'The engineering work you deliver and the industries you serve.'], exp: 'Years in business', name: 'Agency name', team: true },
  repair: { title: 'Your repair services', serves: ['What you repair', 'Machines, drives, cards or brands you repair, and the area you cover.'], exp: 'Years of experience', name: 'Business name' },
  vendor: { title: 'Your products and solutions', serves: ['Products and solutions you provide', 'What you supply or build, the brands you carry, and for which industries.'], exp: 'Years in business', name: 'Company name' },
  agent: { title: 'What you arrange', serves: ['What you arrange for businesses', 'Policies, loans or leases, the companies you work with, and for which kind of business.'], exp: 'Years of experience', name: 'Business name (or your name)' },
  client: { title: 'Your company', serves: ['What your company does', 'Your products, your plant, and what technology or services you need.'], exp: null, name: 'Company name' },
  integrator: { title: 'Your integration business', serves: ['What you integrate', 'The systems, brands and industries you work with.'], exp: 'Years in business', name: 'Company name', team: true },
  finorg: { title: 'Your organization', serves: ['What you offer businesses', 'For example machinery loans, working capital, leasing or insurance cover, and for whom.'], exp: 'Years in business', name: 'Organization name' },
  oem: { title: 'Your company and products', serves: ['Your products', 'The equipment or solutions you make, and the industries that use them.'], exp: 'Years in business', name: 'Company name', team: true },
};
const WORK_TEXT = {
  engineer: ['Your past work', 'The jobs you have done, for which company, and on which machines or systems. This is how we match you to the right work later.'],
  agency: ['Projects your team has done', 'For which company, on which machines or systems.'],
  repair: ['What you have repaired', 'Which machines, drives or equipment, for which company. We call the partner who already knows the machine.'],
  vendor: ['Solutions you have provided', 'What you supplied or built, for which company, and for which machines.'],
  client: ['What your company has done', 'Projects or products that show what your company does.'],
  integrator: ['Projects you have delivered', 'The system, for which company, and the machines or platforms it runs on.'],
  oem: ['Where your equipment runs', 'Installations or projects, for which company, and which of your products.'],
};

export default function Signup() {
  const [params] = useSearchParams();
  const [rules, setRules] = useState(undefined); // null before the v0.11 database update
  const [role, setRole] = useState(() => {
    const t = params.get('type'); const r = ROLES.find((x) => x.type === t);
    return r ? { label: r.label, cat: r.cat, type: r.type } : null;
  });
  const [page, setPage] = useState(0);
  const [form, setForm] = useState({ name: '', company: '', email: '', phone: '', serves: '', experience: '', teamSize: '', about: '', address: '', city: '', password: '' });
  const [work, setWork] = useState([blankWork()]);
  const [brand, setBrand] = useState(null);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(false);
  const { refresh } = useAuth();
  const navigate = useNavigate();
  const head = useRef(null);
  useEffect(() => { onboardingRules().then(setRules).catch(() => setRules(null)); }, []);
  useEffect(() => {
    const ref = (params.get('ref') || '').trim().toUpperCase();
    if (/^[A-Z0-9-]{4,24}$/.test(ref)) { try { localStorage.setItem('jt-ref', ref); } catch { /* private mode */ } }
  }, [params]);
  // A known company's email is recognised as it is typed (companies and clients only)
  useEffect(() => {
    if (role?.cat !== 'client') { setBrand(null); return undefined; }
    const t = setTimeout(() => knownCompany(form.email).then(setBrand), 400);
    return () => clearTimeout(t);
  }, [form.email, role?.cat]);
  useEffect(() => { if (page > 0) head.current?.focus(); }, [page]);
  const set = (k) => (e) => { setError(''); setForm((f) => ({ ...f, [k]: e.target.value })); };
  const setW = (i, k) => (e) => setWork((ws) => ws.map((w, j) => (j === i ? { ...w, [k]: e.target.value } : w)));

  const cat = role?.cat;
  const about = ABOUT[cat] || ABOUT.client;
  const workRule = !role ? 'none' : cat === 'client' && brand ? 'none' : ROLE_CATS[cat].work;
  const pages = useMemo(() => ['role', 'basic', 'about', ...(!role || workRule !== 'none' ? ['work'] : [])], [role, workRule]);
  const step = pages[Math.min(page, pages.length - 1)];
  const last = page >= pages.length - 1;
  const filledWork = work.filter((w) => w.title.trim().length >= 3);
  const TITLES = { role: 'Your role', basic: 'Basic details', about: role ? about.title : 'About your work', work: WORK_TEXT[cat]?.[0] || 'Past work' };

  function check(p) {
    if (p === 'role' && !role) throw new Error('Type your role and pick it from the list, or choose one of the options.');
    if (p === 'basic') {
      if (form.name.trim().length < 2) throw new Error('Enter your full name.');
      if (form.company.trim().length < 2) throw new Error(cat === 'engineer' || cat === 'agent' ? 'Enter your business name, or your own name.' : `Enter your ${cat === 'finorg' ? 'organization' : 'company'} name.`);
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(form.email.trim())) throw new Error('Enter a valid email address.');
      if (form.phone.trim() && !/^[0-9+\s()-]{7,30}$/.test(form.phone.trim())) throw new Error('Enter a valid phone number.');
      if (form.password.length < 8) throw new Error('Password must be at least 8 characters.');
    }
    if (p === 'about') {
      if (!(cat === 'client' && brand) && form.serves.trim().length < 5) throw new Error(`Fill in "${about.serves[0]}".`);
      if (form.experience !== '' && !(Number(form.experience) >= 0 && Number(form.experience) <= 80)) throw new Error('Enter the years as a number.');
      if (form.teamSize !== '' && !(Number(form.teamSize) >= 1 && Number(form.teamSize) <= 100000)) throw new Error('Enter the team size as a number.');
      if (form.address.trim().length < 5) throw new Error('Enter your address.');
    }
    if (p === 'work' && workRule === 'required' && !filledWork.length) throw new Error('Add at least one piece of past work: the job, the company and the machines.');
  }

  function next(e) {
    e.preventDefault(); setError('');
    try { check(step); } catch (err) { setError(err.message); return; }
    if (last) { register(); return; }
    setPage((p) => p + 1); window.scrollTo?.({ top: 0 });
  }
  function back() { setError(''); setPage((p) => Math.max(0, p - 1)); }

  async function register() {
    setBusy(true);
    try {
      for (const p of pages) check(p);
      const workOut = workRule === 'none' ? [] : filledWork.slice(0, 10).map((w) => ({ title: w.title.trim().slice(0, 120), clientName: w.clientName.trim().slice(0, 120), machines: w.machines.trim().slice(0, 300), year: w.year }));
      const { data, error: err } = await supabase.auth.signUp({
        email: form.email.trim().toLowerCase(),
        password: form.password,
        options: {
          data: {
            full_name: form.name.trim(), company: form.company.trim(), business_type: rules === null ? OLD_KIND[role.type] || role.type : role.type, role_title: role.label.slice(0, 120), phone: form.phone.trim().slice(0, 30),
            serves: form.serves.trim().slice(0, 600), experience_years: form.experience === '' ? '' : String(Math.round(Number(form.experience))),
            about: form.about.trim().slice(0, 1200), address: form.address.trim().slice(0, 300), city: form.city.trim().slice(0, 80), work: workOut,
          },
          emailRedirectTo: `${window.location.origin}/login`,
        },
      });
      if (err) throw err;
      if (data.user && data.user.identities?.length === 0) throw new Error('An account with this email already exists. Try logging in.');
      if (!data.session) { setDone(true); return; }
      await refresh();
      // Past work before the v0.12 database update, and team size, are saved after the account opens
      try {
        const mine = await rpc('my_business');
        if (workOut.length && !(mine.work || []).length) for (const w of workOut) await rpc('save_my_work', { p: { ...w, year: w.year === '' ? null : w.year } });
        if (form.teamSize !== '') {
          await rpc('save_my_business', { p: { name: mine.name || form.company.trim(), businessType: mine.businessType, industry: mine.industry || '', city: mine.city || form.city.trim(),
            about: mine.about || form.about.trim(), foundedYear: mine.foundedYear ?? '', teamSize: String(Math.round(Number(form.teamSize))) } });
        }
      } catch { /* the profile page lets them add it */ }
      navigate('/welcome', { replace: true });
    } catch (err) { setError(friendly(err)); } finally { setBusy(false); }
  }

  const top = <Link to="/login" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Log In</Link>;
  if (done) {
    return (
      <AuthShell topLink={top}>
        <div role="status" className="flex flex-col gap-gutter-sm animate-fade-up">
          <Icon name="inbox" className="text-[40px] text-light-primary" />
          <h1 className="font-headline text-headline-md text-light-on-surface">Check your inbox</h1>
          <p className="font-body text-body-md text-light-on-surface-variant">We sent a confirmation link to {form.email.trim()}. Open it, then log in.</p>
          <Link to="/login" className="jt-btn-primary self-start">Go to Log In</Link>
        </div>
      </AuthShell>
    );
  }

  const pickCat = (c) => { setRole({ label: ROLE_CATS[c].label, cat: c, type: ROLE_CATS[c].type }); setError(''); };

  return (
    <AuthShell wide topLink={top}>
      <AuthHeading title="Register">
        Join Jaipur Technology. Tell us your role and the work you have done, so we can bring you the right work and the right people.
      </AuthHeading>

      <nav aria-label="Registration steps" className="flex flex-col gap-gutter-xs">
        <p className="font-label text-label-md text-light-on-surface-variant">Step {page + 1} of {pages.length}</p>
        <ol className="grid gap-1" style={{ gridTemplateColumns: `repeat(${pages.length}, minmax(0, 1fr))` }}>
          {pages.map((p, i) => (
            <li key={p} aria-current={i === page ? 'step' : undefined} className="flex flex-col gap-1">
              <span className={`h-1.5 rounded-full ${i <= page ? 'bg-light-primary' : 'bg-light-surface-container-high'}`} />
              <span className={`hidden sm:block font-label text-label-sm truncate ${i === page ? 'text-light-on-surface' : 'text-light-on-surface-variant'}`}>{TITLES[p]}</span>
            </li>
          ))}
        </ol>
      </nav>

      <form onSubmit={next} className="flex flex-col gap-gutter-md" noValidate>
        <h2 ref={head} tabIndex={-1} className="font-title text-title-lg text-light-on-surface outline-none">{TITLES[step]}</h2>

        {step === 'role' && (
          <>
            <RoleSearch value={role} onChange={(r) => { setRole(r); setError(''); }} autoFocus={!role} />
            <fieldset className="flex flex-col gap-gutter-xs">
              <legend className="font-label text-label-md text-light-on-surface-variant mb-gutter-xs">Or choose what fits you best</legend>
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-gutter-xs">
                {SELF_CATS.map((c) => {
                  const on = cat === c;
                  return (
                    <button key={c} type="button" aria-pressed={on} onClick={() => pickCat(c)}
                      className={`text-left rounded-lg border px-gutter-sm py-gutter-xs flex gap-gutter-xs items-start transition-colors ${on ? 'border-light-primary bg-light-surface-container-low' : 'border-light-outline-variant bg-light-surface-container-lowest hover:border-light-primary'}`}>
                      <Icon name={ROLE_CATS[c].icon} className="text-[20px] text-light-primary shrink-0 mt-0.5" />
                      <span className="flex flex-col">
                        <span className="font-label text-label-md text-light-on-surface">{ROLE_CATS[c].label}</span>
                        <span className="font-body text-body-sm text-light-on-surface-variant">{ROLE_CATS[c].hint}</span>
                      </span>
                    </button>
                  );
                })}
              </div>
            </fieldset>
          </>
        )}

        {step === 'basic' && (
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
            <Field label="Full Name" htmlFor="signup-name"><input id="signup-name" required autoComplete="name" placeholder="Vikram Rathore" value={form.name} onChange={set('name')} className="jt-input" /></Field>
            <Field label={about.name} htmlFor="signup-company"><input id="signup-company" required autoComplete="organization" value={form.company} onChange={set('company')} className="jt-input" /></Field>
            <Field label="Work Email" htmlFor="signup-email" hint={brand ? `Recognised: ${brand}. You don't need to list past work.` : undefined}>
              <input id="signup-email" type="email" required autoComplete="email" value={form.email} onChange={set('email')} className="jt-input" />
            </Field>
            <Field label="Phone" htmlFor="signup-phone"><input id="signup-phone" type="tel" autoComplete="tel" maxLength={30} value={form.phone} onChange={set('phone')} className="jt-input" placeholder="98290 00000" /></Field>
            <Field label="City" htmlFor="signup-city"><input id="signup-city" maxLength={80} autoComplete="address-level2" placeholder="Jaipur" value={form.city} onChange={set('city')} className="jt-input" /></Field>
            <Field label="Password" htmlFor="signup-password"><PasswordInput id="signup-password" value={form.password} onChange={(v) => setForm((f) => ({ ...f, password: typeof v === 'string' ? v : v.target.value }))} placeholder="Minimum 8 characters" autoComplete="new-password" minLength={8} /></Field>
          </div>
        )}

        {step === 'about' && (
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
            <div className="sm:col-span-2">
              <Field label={`${about.serves[0]}${cat === 'client' && brand ? ' (optional)' : ''}`} htmlFor="signup-serves" hint={about.serves[1]}>
                <textarea id="signup-serves" rows={3} maxLength={600} value={form.serves} onChange={set('serves')} className="jt-input" />
              </Field>
            </div>
            {about.exp && <Field label={about.exp} htmlFor="signup-exp"><input id="signup-exp" type="number" min="0" max="80" value={form.experience} onChange={set('experience')} className="jt-input" placeholder="8" /></Field>}
            {about.team && <Field label="Team size (optional)" htmlFor="signup-team"><input id="signup-team" type="number" min="1" value={form.teamSize} onChange={set('teamSize')} className="jt-input" placeholder="12" /></Field>}
            <div className="sm:col-span-2"><Field label="Address" htmlFor="signup-address"><textarea id="signup-address" required rows={2} maxLength={300} autoComplete="street-address" placeholder="Plot 12, Sitapura Industrial Area, Jaipur 302022" value={form.address} onChange={set('address')} className="jt-input" /></Field></div>
            <div className="sm:col-span-2"><Field label="Description (optional)" htmlFor="signup-about"><textarea id="signup-about" rows={3} maxLength={1200} placeholder="Who you are, your team, anything else we should know." value={form.about} onChange={set('about')} className="jt-input" /></Field></div>
          </div>
        )}

        {step === 'work' && (
          <fieldset className="flex flex-col gap-gutter-sm">
            <legend className="sr-only">{WORK_TEXT[cat][0]}</legend>
            <p className="font-body text-body-sm text-light-on-surface-variant">{WORK_TEXT[cat][1]}{workRule === 'optional' ? ' This page is optional.' : ''}</p>
            {work.map((w, i) => (
              <div key={i} className="rounded-lg border border-light-outline-variant p-gutter-md grid grid-cols-1 sm:grid-cols-6 gap-gutter-sm">
                <div className="sm:col-span-6"><Field label={`Work ${i + 1}: what you did`} htmlFor={`wk-title-${i}`}><input id={`wk-title-${i}`} maxLength={120} value={w.title} onChange={setW(i, 'title')} className="jt-input" placeholder={cat === 'repair' ? 'Repaired 40 drives on the cement mill line' : 'Commissioned the PLC system for a packing line'} /></Field></div>
                <div className="sm:col-span-2"><Field label="For which company" htmlFor={`wk-client-${i}`}><input id={`wk-client-${i}`} maxLength={120} value={w.clientName} onChange={setW(i, 'clientName')} className="jt-input" placeholder="UltraTech Cement, Kotputli" /></Field></div>
                <div className="sm:col-span-3"><Field label="Machines or systems" htmlFor={`wk-mach-${i}`}><input id={`wk-mach-${i}`} maxLength={300} value={w.machines} onChange={setW(i, 'machines')} className="jt-input" placeholder="Siemens S7-1500, ABB ACS880" /></Field></div>
                <Field label="Year" htmlFor={`wk-year-${i}`}><input id={`wk-year-${i}`} type="number" min="1950" max="2100" value={w.year} onChange={setW(i, 'year')} className="jt-input" /></Field>
                {work.length > 1 && <button type="button" onClick={() => setWork((ws) => ws.filter((_, j) => j !== i))} className="sm:col-span-6 justify-self-start font-label text-label-sm text-light-error hover:underline">Remove</button>}
              </div>
            ))}
            {work.length < 10 && <button type="button" onClick={() => setWork((ws) => [...ws, blankWork()])} className="jt-btn-secondary self-start"><Icon name="add" />Add Another</button>}
          </fieldset>
        )}

        <FormError error={error} />
        <div className="flex gap-gutter-sm">
          {page > 0 && <button type="button" onClick={back} disabled={busy} className="jt-btn-secondary"><Icon name="arrow_back" />Back</button>}
          <button type="submit" disabled={busy} className="jt-btn-primary flex-1">
            <span>{busy ? 'Please wait…' : last ? 'Create Account' : 'Next'}</span>
            <Icon name={last ? 'person_add' : 'arrow_forward'} />
          </button>
        </div>
      </form>

      <div className="border-t border-light-outline-variant pt-gutter-md flex flex-wrap items-center justify-between gap-gutter-sm">
        <span className="font-body text-body-sm text-light-on-surface-variant">Already have an account?</span>
        <span className="flex gap-gutter-md">
          <Link to="/contact" className="font-label text-label-md text-light-on-surface-variant hover:text-light-primary">Contact Us</Link>
          <Link to="/login" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Sign in to Portal</Link>
        </span>
      </div>
    </AuthShell>
  );
}
