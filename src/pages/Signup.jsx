// /signup — Register (v0.12, Rules R24). One form. The person types their role; the search finds it and the kind of
// member behind it, and the questions follow the kind:
//   engineers, agencies, repair partners, hardware or solution providers → what they serve and past work (job, company, machines)
//   insurance and finance agents → what they serve, no past work
//   companies and clients → what they do and have done, unless their email shows a known company
//   system integrators, banks, NBFCs, insurers, big solution providers, OEMs → the team onboards them: they leave details
// How each kind joins (direct, approval, request) is still the Superadmin's setting (R23.3).
import { useEffect, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import AuthShell, { AuthHeading } from '../components/AuthShell.jsx';
import { Field, FormError } from '../components/Field.jsx';
import PasswordInput from '../components/PasswordInput.jsx';
import Icon from '../components/Icon.jsx';
import RoleSearch from '../components/RoleSearch.jsx';
import { supabase } from '../lib/supabase.js';
import { friendly, rpc } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';
import { knownCompany, memberLabel, onboardingRules, ROLE_CATS, ROLES, submitContactRequest } from '../lib/members.js';

// Before the v0.11 database update the newer kinds do not exist yet; register them as the nearest older kind
const OLD_KIND = { repair: 'vendor', insurance_agent: 'vendor', finance_agent: 'vendor', org_finance: 'company', org_insurance: 'company', org_solution: 'company', oem: 'company' };
const blankWork = () => ({ title: '', clientName: '', machines: '', year: '' });
const WORK_TEXT = {
  engineer: ['Your past work', 'The jobs you have done, for which company, and on which machines or systems. This is how we match you to the right work later.'],
  agency: ['Projects your team has done', 'For which company, on which machines or systems.'],
  repair: ['What you have repaired', 'Which machines, drives or equipment, for which company. We call the partner who already knows the machine.'],
  vendor: ['Solutions you have provided', 'What you supplied or built, for which company, and for which machines.'],
  client: ['What your company has done', 'Optional: projects or products that show what your company does.'],
};

export default function Signup() {
  const [params] = useSearchParams();
  const [rules, setRules] = useState(undefined); // null before the v0.11 database update (everyone registers directly)
  const [role, setRole] = useState(() => {
    const t = params.get('type'); const r = ROLES.find((x) => x.type === t && x.cat !== 'onboarded');
    return r ? { label: r.label, cat: r.cat, type: r.type } : null;
  });
  const [approved, setApproved] = useState(false);
  const [form, setForm] = useState({ name: '', company: '', email: '', phone: '', serves: '', experience: '', about: '', address: '', city: '', message: '', password: '' });
  const [work, setWork] = useState([blankWork()]);
  const [brand, setBrand] = useState(null);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState('');
  const { refresh } = useAuth();
  const navigate = useNavigate();
  useEffect(() => { onboardingRules().then(setRules).catch(() => setRules(null)); }, []);
  useEffect(() => {
    const ref = (params.get('ref') || '').trim().toUpperCase();
    if (/^[A-Z0-9-]{4,24}$/.test(ref)) { try { localStorage.setItem('jt-ref', ref); } catch { /* private mode */ } }
  }, [params]);
  // A known company's email is recognised as it is typed
  useEffect(() => {
    if (role?.cat !== 'client') { setBrand(null); return undefined; }
    const t = setTimeout(() => knownCompany(form.email).then(setBrand), 400);
    return () => clearTimeout(t);
  }, [form.email, role?.cat]);
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }));
  const setW = (i, k) => (e) => setWork((ws) => ws.map((w, j) => (j === i ? { ...w, [k]: e.target.value } : w)));

  const cat = role?.cat;
  const mode = !role ? null : cat === 'onboarded' ? 'request' : rules ? rules[role.type] || 'approval' : 'direct';
  const accountForm = !!role && (mode === 'direct' || mode === 'approval' || (mode === 'request' && approved));
  const workRule = !role ? 'none' : cat === 'client' ? (brand ? 'none' : 'optional') : ROLE_CATS[cat].work;
  const filledWork = work.filter((w) => w.title.trim().length >= 3);

  function check() {
    if (form.name.trim().length < 2) throw new Error('Enter your full name.');
    if (form.company.trim().length < 2) throw new Error(cat === 'engineer' ? 'Enter your business name, or your own name.' : 'Enter your company name.');
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(form.email.trim())) throw new Error('Enter a valid email address.');
    if (form.experience !== '' && !(Number(form.experience) >= 0 && Number(form.experience) <= 80)) throw new Error('Enter years of experience as a number.');
  }

  async function register(e) {
    e.preventDefault(); setError(''); setBusy(true);
    try {
      check();
      if (cat !== 'client' && form.serves.trim().length < 5) throw new Error('Tell us what you serve: the work, products or services you provide.');
      if (cat === 'client' && !brand && form.serves.trim().length < 5) throw new Error('Tell us what your company does.');
      if (workRule === 'required' && !filledWork.length) throw new Error('Add at least one piece of past work: the job, the company and the machines.');
      if (form.address.trim().length < 5) throw new Error('Enter your address.');
      if (form.password.length < 8) throw new Error('Password must be at least 8 characters.');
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
      if (!data.session) { setDone('confirm'); return; }
      await refresh();
      // Before the v0.12 database update the past work is not saved with the account; save it now
      try {
        const mine = await rpc('my_business');
        if (workOut.length && !(mine.work || []).length) for (const w of workOut) await rpc('save_my_work', { p: { ...w, year: w.year === '' ? null : w.year } });
      } catch { /* the profile page lets them add it */ }
      navigate('/welcome', { replace: true });
    } catch (err) { setError(friendly(err)); } finally { setBusy(false); }
  }

  async function sendRequest(e) {
    e.preventDefault(); setError(''); setBusy(true);
    try {
      check();
      if (e.target.elements.website?.value) { setDone('request'); return; }
      await submitContactRequest({ kind: 'join', businessType: role.type, name: form.name, company: form.company, email: form.email, phone: form.phone,
        serves: form.serves, experienceYears: form.experience, address: form.address, city: form.city,
        message: [`Role: ${role.label}`, form.about, form.message].filter((x) => x.trim()).join('\n\n') });
      setDone('request');
    } catch (err) {
      setError(err.code === 'PGRST202' || /submit_contact_request|PGRST202|schema cache|could not find/i.test(err.message) ? 'Please write to us from the Contact Us page for now; this form opens after Jaipur Technology’s next update.' : friendly(err));
    } finally { setBusy(false); }
  }

  const top = <Link to="/login" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Log In</Link>;
  if (done) {
    return (
      <AuthShell topLink={top}>
        <div role="status" className="flex flex-col gap-gutter-sm animate-fade-up">
          <Icon name={done === 'request' ? 'mark_email_read' : 'inbox'} className="text-[40px] text-light-primary" />
          <h1 className="font-headline text-headline-md text-light-on-surface">{done === 'request' ? 'Thank you, we will be in touch' : 'Check your inbox'}</h1>
          <p className="font-body text-body-md text-light-on-surface-variant">
            {done === 'request'
              ? `Someone from Jaipur Technology will call or email you at ${form.email.trim()} and set up your account with you.`
              : `We sent a confirmation link to ${form.email.trim()}. Open it, then log in.`}
          </p>
          <Link to={done === 'request' ? '/' : '/login'} className="jt-btn-primary self-start">{done === 'request' ? 'Back to Jaipur Technology' : 'Go to Log In'}</Link>
        </div>
      </AuthShell>
    );
  }

  const servesLabel = cat === 'client' ? 'What your company does' : cat === 'agent' ? 'What you offer' : 'What you serve';
  const servesHint = cat === 'client' ? 'Your products, your plant, and what technology or services you need.' : cat === 'agent' ? 'The policies, loans or services you arrange, and for whom.' : 'The work, products or services you provide, and the industries you serve.';

  return (
    <AuthShell wide topLink={top}>
      <AuthHeading title="Register">
        Join Jaipur Technology. Tell us your role and the work you have done, so we can bring you the right work and the right people.
      </AuthHeading>

      <form onSubmit={accountForm ? register : sendRequest} className="flex flex-col gap-gutter-md" noValidate>
        <RoleSearch value={role} onChange={(r) => { setRole(r); setApproved(false); setError(''); }} autoFocus={!role} />

        {role && mode === 'request' && !approved && (
          <p className="rounded-lg bg-light-surface-container-low p-gutter-md font-body text-body-sm text-light-on-surface flex gap-gutter-xs">
            <Icon name="handshake" className="text-[20px] text-light-secondary shrink-0" />
            {cat === 'onboarded' ? `Jaipur Technology's team sets up ${memberLabel(role.type).toLowerCase()} accounts personally.` : 'Our team checks every member of this kind before onboarding.'} Leave your details and we will get in touch.
          </p>
        )}
        {role && mode === 'approval' && <p className="font-body text-body-sm text-light-on-surface-variant flex gap-gutter-xs"><Icon name="info" className="text-[18px] text-light-tertiary shrink-0" />Your account opens straight away so you can complete your profile. Our team checks your work before you are shown to members and see offerings.</p>}

        {role && (
          <>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
              <Field label="Full Name" htmlFor="signup-name"><input id="signup-name" required autoComplete="name" placeholder="Vikram Rathore" value={form.name} onChange={set('name')} className="jt-input" /></Field>
              <Field label={cat === 'engineer' ? 'Business name (or your name)' : cat === 'onboarded' ? 'Organization' : 'Company Name'} htmlFor="signup-company"><input id="signup-company" required autoComplete="organization" value={form.company} onChange={set('company')} className="jt-input" /></Field>
              <Field label="Work Email" htmlFor="signup-email" hint={brand ? `Recognised: ${brand}. You don't need to list past work.` : undefined}>
                <input id="signup-email" type="email" required autoComplete="email" value={form.email} onChange={set('email')} className="jt-input" />
              </Field>
              <Field label="Phone" htmlFor="signup-phone"><input id="signup-phone" type="tel" autoComplete="tel" maxLength={30} value={form.phone} onChange={set('phone')} className="jt-input" placeholder="98290 00000" /></Field>
              <Field label="City" htmlFor="signup-city"><input id="signup-city" maxLength={80} autoComplete="address-level2" placeholder="Jaipur" value={form.city} onChange={set('city')} className="jt-input" /></Field>
              {cat !== 'client' && cat !== 'onboarded' && <Field label="Years of Experience" htmlFor="signup-exp"><input id="signup-exp" type="number" min="0" max="80" value={form.experience} onChange={set('experience')} className="jt-input" placeholder="8" /></Field>}
              {cat !== 'onboarded' && !(cat === 'client' && brand) && (
                <div className="sm:col-span-2"><Field label={servesLabel} htmlFor="signup-serves" hint={servesHint}><textarea id="signup-serves" required rows={2} maxLength={600} value={form.serves} onChange={set('serves')} className="jt-input" /></Field></div>
              )}
            </div>

            {workRule !== 'none' && (
              <fieldset className="flex flex-col gap-gutter-sm">
                <legend className="font-title text-title-md text-light-on-surface">{WORK_TEXT[cat][0]}{workRule === 'optional' ? ' (optional)' : ''}</legend>
                <p className="font-body text-body-sm text-light-on-surface-variant -mt-gutter-xs">{WORK_TEXT[cat][1]}</p>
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

            <div className="grid grid-cols-1 gap-gutter-md">
              <Field label={cat === 'onboarded' ? 'About your organization (optional)' : 'Description'} htmlFor="signup-about"><textarea id="signup-about" rows={3} maxLength={1200} placeholder="Who you are, your team, anything else we should know." value={form.about} onChange={set('about')} className="jt-input" /></Field>
              {accountForm && <Field label="Address" htmlFor="signup-address"><textarea id="signup-address" required rows={2} maxLength={300} autoComplete="street-address" placeholder="Plot 12, Sitapura Industrial Area, Jaipur 302022" value={form.address} onChange={set('address')} className="jt-input" /></Field>}
              {!accountForm && <Field label="Best time to call (optional)" htmlFor="signup-message"><input id="signup-message" maxLength={200} value={form.message} onChange={set('message')} className="jt-input" placeholder="Weekdays after 11 am" /></Field>}
              {!accountForm && <input name="website" tabIndex={-1} autoComplete="off" aria-hidden="true" className="hidden" />}
              {accountForm && <Field label="Password" htmlFor="signup-password"><PasswordInput id="signup-password" value={form.password} onChange={(v) => setForm((f) => ({ ...f, password: typeof v === 'string' ? v : v.target.value }))} placeholder="Minimum 8 characters" autoComplete="new-password" minLength={8} /></Field>}
            </div>
            <FormError error={error} />
            <button type="submit" disabled={busy} className="jt-btn-primary w-full">
              <span>{busy ? 'Please wait…' : accountForm ? 'Create Account' : 'Send My Details'}</span>
              <Icon name={accountForm ? 'person_add' : 'send'} />
            </button>
            {mode === 'request' && (
              <button type="button" onClick={() => { setApproved(!approved); setError(''); }} className="font-label text-label-md text-light-primary hover:underline self-center">
                {approved ? 'Not set up yet? Leave your details instead' : 'Our team has already approved you? Create your account'}
              </button>
            )}
          </>
        )}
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
