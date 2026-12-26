// /signup — Register (v0.11, Rules R23). Step 1: what kind of member you are (twelve kinds in five groups).
// Step 2 depends on how that kind joins, a Superadmin setting:
//   direct   → create the account now
//   approval → create the account now; it waits for the team before it is shown to others or given offerings
//   request  → send a request (no password); the sales team checks the work and onboards them.
//              Someone the team has already approved can open the account form from there.
// Every member fills in what they serve, their experience and a description, which make up their profile page.
import { useEffect, useMemo, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import AuthShell, { AuthHeading } from '../components/AuthShell.jsx';
import { Field, FormError } from '../components/Field.jsx';
import PasswordInput from '../components/PasswordInput.jsx';
import Icon from '../components/Icon.jsx';
import { supabase } from '../lib/supabase.js';
import { friendly } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';
import { MEMBER_GROUPS, OFFERED_TYPES, memberType, onboardingRules, submitContactRequest } from '../lib/members.js';

const HOW = {
  direct: ['Register now', 'text-success'],
  approval: ['Register, then our team approves', 'text-light-tertiary'],
  request: ['Send a request, our team onboards you', 'text-light-secondary'],
};

export default function Signup() {
  const [params] = useSearchParams();
  const [rules, setRules] = useState(undefined); // undefined while loading; null before the database update (all direct)
  const [type, setType] = useState(() => (OFFERED_TYPES.some((t) => t.code === params.get('type')) ? params.get('type') : ''));
  const [approved, setApproved] = useState(false); // a request-only kind the team already approved
  const [form, setForm] = useState({ name: '', company: '', email: '', phone: '', serves: '', experience: '', about: '', address: '', city: '', message: '', password: '' });
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(''); // 'confirm' | 'request'
  const { refresh } = useAuth();
  const navigate = useNavigate();
  useEffect(() => { onboardingRules().then(setRules).catch(() => setRules(null)); }, []);
  // Keep the inviting business's code until they are signed in; App links it once (Rules R11.3)
  useEffect(() => {
    const ref = (params.get('ref') || '').trim().toUpperCase();
    if (/^[A-Z0-9-]{4,24}$/.test(ref)) { try { localStorage.setItem('jt-ref', ref); } catch { /* private mode */ } }
  }, [params]);
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }));
  const modeOf = (code) => (rules ? rules[code] || 'approval' : 'direct');
  const mode = type ? modeOf(type) : null;
  const accountForm = mode === 'direct' || mode === 'approval' || (mode === 'request' && approved);
  const t = memberType(type);
  const groups = useMemo(() => MEMBER_GROUPS.map((g) => ({ ...g, types: OFFERED_TYPES.filter((x) => x.group === g.id) })), []);

  function check() {
    if (form.name.trim().length < 2) throw new Error('Enter your full name.');
    if (form.company.trim().length < 2) throw new Error('Enter your company or business name. Solo engineers can enter their own name.');
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(form.email.trim())) throw new Error('Enter a valid email address.');
    if (form.serves.trim().length < 5) throw new Error('Tell us what you serve: the work, products or services you provide or need.');
    if (form.experience !== '' && !(Number(form.experience) >= 0 && Number(form.experience) <= 80)) throw new Error('Enter years of experience as a number.');
    if (form.address.trim().length < 5) throw new Error('Enter your address.');
  }

  async function register(e) {
    e.preventDefault(); setError(''); setBusy(true);
    try {
      check();
      if (form.about.trim().length < 10) throw new Error('Describe your business or work in a sentence or two.');
      if (form.password.length < 8) throw new Error('Password must be at least 8 characters.');
      const { data, error: err } = await supabase.auth.signUp({
        email: form.email.trim().toLowerCase(),
        password: form.password,
        options: {
          data: {
            full_name: form.name.trim(), company: form.company.trim(), business_type: type,
            serves: form.serves.trim().slice(0, 600), experience_years: form.experience === '' ? '' : String(Math.round(Number(form.experience))),
            about: form.about.trim().slice(0, 1200), address: form.address.trim().slice(0, 300), city: form.city.trim().slice(0, 80),
          },
          emailRedirectTo: `${window.location.origin}/login`,
        },
      });
      if (err) throw err;
      // Supabase returns a user with no identities when the email is already registered
      if (data.user && data.user.identities?.length === 0) throw new Error('An account with this email already exists. Try logging in.');
      if (!data.session) { setDone('confirm'); return; } // email confirmation is switched on
      await refresh();
      navigate('/welcome', { replace: true });
    } catch (err) { setError(friendly(err)); } finally { setBusy(false); }
  }

  async function sendRequest(e) {
    e.preventDefault(); setError(''); setBusy(true);
    try {
      check();
      if (e.target.elements.website?.value) { setDone('request'); return; } // filled only by bots
      await submitContactRequest({ kind: 'join', businessType: type, name: form.name, company: form.company, email: form.email, phone: form.phone,
        serves: form.serves, experienceYears: form.experience, address: form.address, city: form.city, message: [form.about, form.message].filter((x) => x.trim()).join('\n\n') });
      setDone('request');
    } catch (err) { setError(friendly(err)); } finally { setBusy(false); }
  }

  const top = <Link to="/login" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Log In</Link>;
  if (done) {
    return (
      <AuthShell topLink={top}>
        <div role="status" className="flex flex-col gap-gutter-sm animate-fade-up">
          <Icon name={done === 'request' ? 'mark_email_read' : 'inbox'} className="text-[40px] text-light-primary" />
          <h1 className="font-headline text-headline-md text-light-on-surface">{done === 'request' ? 'Request sent' : 'Check your inbox'}</h1>
          <p className="font-body text-body-md text-light-on-surface-variant">
            {done === 'request'
              ? `Thank you. Our team will call or email you at ${form.email.trim()} to check your work and onboard you as ${t?.label}. Once approved, come back here and create your account with the same email.`
              : `We sent a confirmation link to ${form.email.trim()}. Open it, then log in.`}
          </p>
          <Link to={done === 'request' ? '/' : '/login'} className="jt-btn-primary self-start">{done === 'request' ? 'Back to Jaipur Technology' : 'Go to Log In'}</Link>
        </div>
      </AuthShell>
    );
  }

  return (
    <AuthShell wide topLink={top}>
      <AuthHeading title="Register">
        Jaipur Technology provides the technology infrastructure industry runs on. Tell us who you are: every member gets a profile of what they serve, their projects and their experience.
      </AuthHeading>

      {!type && (
        <div className="flex flex-col gap-gutter-lg">
          {rules === undefined && <p className="font-body text-body-sm text-light-on-surface-variant">Loading…</p>}
          {groups.map((g) => (
            <fieldset key={g.id} className="flex flex-col gap-gutter-xs">
              <legend className="flex items-center gap-gutter-xs font-title text-title-md text-light-on-surface mb-0.5"><Icon name={g.icon} className="text-[20px] text-light-primary" />{g.title}</legend>
              <div role="radiogroup" aria-label={g.title} className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-xs">
                {g.types.map((x) => {
                  const [how, tone] = HOW[modeOf(x.code)];
                  return (
                    <button key={x.code} type="button" role="radio" aria-checked="false" onClick={() => { setType(x.code); setApproved(false); setError(''); }}
                      className="text-left rounded-lg border-2 border-light-outline-variant hover:border-light-primary p-gutter-sm flex flex-col gap-0.5 transition-colors duration-state-change">
                      <span className="flex items-center gap-gutter-xs"><Icon name={x.icon} className="text-[18px] text-light-primary" /><span className="font-label text-label-md text-light-on-surface">{x.label}</span></span>
                      <span className="font-body text-body-sm text-light-on-surface-variant">{x.text}</span>
                      {rules !== undefined && <span className={`font-label text-label-sm ${tone}`}>{how}</span>}
                    </button>
                  );
                })}
              </div>
            </fieldset>
          ))}
        </div>
      )}

      {type && t && (
        <form onSubmit={accountForm ? register : sendRequest} className="flex flex-col gap-gutter-md" noValidate>
          <div className="rounded-lg bg-light-surface-container-low p-gutter-md flex items-start justify-between gap-gutter-sm">
            <span className="flex items-start gap-gutter-sm">
              <Icon name={t.icon} className="text-[24px] text-light-primary mt-0.5" />
              <span className="flex flex-col">
                <span className="font-label text-label-sm text-light-on-surface-variant">Registering as</span>
                <span className="font-title text-title-md text-light-on-surface">{t.label}</span>
              </span>
            </span>
            <button type="button" onClick={() => setType('')} className="font-label text-label-md text-light-primary hover:underline">Change</button>
          </div>
          {mode === 'approval' && <p className="font-body text-body-sm text-light-on-surface-variant flex gap-gutter-xs"><Icon name="info" className="text-[18px] text-light-tertiary" />Your account opens straight away so you can complete your profile. Our team checks your work and approves you before you are shown to members and see offerings.</p>}
          {mode === 'request' && !approved && <p className="font-body text-body-sm text-light-on-surface-variant flex gap-gutter-xs"><Icon name="info" className="text-[18px] text-light-secondary" />Our sales team checks every {t.label.toLowerCase()}'s work before onboarding. Send your details and we will get in touch.</p>}

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-md">
            <Field label="Full Name" htmlFor="signup-name"><input id="signup-name" required autoComplete="name" placeholder="Vikram Rathore" value={form.name} onChange={set('name')} className="jt-input" /></Field>
            <Field label={t.code === 'engineer' ? 'Business name (or your name)' : 'Company / Business Name'} htmlFor="signup-company"><input id="signup-company" required autoComplete="organization" placeholder="Aravalli Precision Works" value={form.company} onChange={set('company')} className="jt-input" /></Field>
            <Field label="Work Email" htmlFor="signup-email"><input id="signup-email" type="email" required autoComplete="email" placeholder="vikram@aravalliprecision.in" value={form.email} onChange={set('email')} className="jt-input" /></Field>
            {accountForm
              ? <Field label="Years of Experience" htmlFor="signup-exp"><input id="signup-exp" type="number" min="0" max="80" value={form.experience} onChange={set('experience')} className="jt-input" placeholder="8" /></Field>
              : <Field label="Phone" htmlFor="signup-phone"><input id="signup-phone" type="tel" autoComplete="tel" maxLength={30} value={form.phone} onChange={set('phone')} className="jt-input" placeholder="98290 00000" /></Field>}
            {!accountForm && <Field label="Years of Experience" htmlFor="signup-exp"><input id="signup-exp" type="number" min="0" max="80" value={form.experience} onChange={set('experience')} className="jt-input" placeholder="8" /></Field>}
            <Field label="City" htmlFor="signup-city"><input id="signup-city" maxLength={80} autoComplete="address-level2" placeholder="Jaipur" value={form.city} onChange={set('city')} className="jt-input" /></Field>
            <div className="sm:col-span-2"><Field label={t.group === 'clients' ? 'What you need' : 'What you serve'} htmlFor="signup-serves" hint={t.group === 'clients' ? 'The technology, automation or services your business is looking for.' : 'The work, products or services you provide, and the industries you serve.'}>
              <textarea id="signup-serves" required rows={2} maxLength={600} value={form.serves} onChange={set('serves')} className="jt-input" placeholder={t.group === 'clients' ? 'PLC upgrade for two press lines, energy monitoring' : 'PLC and SCADA commissioning for auto parts and cement plants'} /></Field></div>
            <div className="sm:col-span-2"><Field label="Description" htmlFor="signup-about"><textarea id="signup-about" required={accountForm} rows={3} maxLength={1200} placeholder="Who you are, your team, and the projects you have done." value={form.about} onChange={set('about')} className="jt-input" /></Field></div>
            <div className="sm:col-span-2"><Field label="Address" htmlFor="signup-address"><textarea id="signup-address" required rows={2} maxLength={300} autoComplete="street-address" placeholder="Plot 12, Sitapura Industrial Area, Jaipur 302022" value={form.address} onChange={set('address')} className="jt-input" /></Field></div>
            {!accountForm && <div className="sm:col-span-2"><Field label="Anything else (optional)" htmlFor="signup-message"><textarea id="signup-message" rows={2} maxLength={700} value={form.message} onChange={set('message')} className="jt-input" placeholder="Current projects, references, the best time to call" /></Field></div>}
            {!accountForm && <input name="website" tabIndex={-1} autoComplete="off" aria-hidden="true" className="hidden" />}
            {accountForm && <div className="sm:col-span-2"><Field label="Password" htmlFor="signup-password"><PasswordInput id="signup-password" value={form.password} onChange={(v) => setForm((f) => ({ ...f, password: typeof v === 'string' ? v : v.target.value }))} placeholder="Minimum 8 characters" autoComplete="new-password" minLength={8} /></Field></div>}
          </div>
          <FormError error={error} />
          <button type="submit" disabled={busy} className="jt-btn-primary w-full">
            <span>{busy ? 'Please wait…' : accountForm ? 'Create Account' : t.group === 'clients' ? 'Send Enquiry' : 'Send Request'}</span>
            <Icon name={accountForm ? 'person_add' : 'send'} />
          </button>
          {mode === 'request' && (
            <button type="button" onClick={() => { setApproved(!approved); setError(''); }} className="font-label text-label-md text-light-primary hover:underline self-center">
              {approved ? 'Not approved yet? Send a request instead' : 'Our team has approved you already? Create your account'}
            </button>
          )}
        </form>
      )}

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
