import { useEffect, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import AuthShell, { AuthHeading } from '../components/AuthShell.jsx';
import { Field, FormError } from '../components/Field.jsx';
import PasswordInput from '../components/PasswordInput.jsx';
import Icon from '../components/Icon.jsx';
import { supabase } from '../lib/supabase.js';
import { friendly } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';

const PILLAR_OPTIONS = [
  ['grow', 'Grow — Engineering Intelligence'],
  ['run', 'Run — Automation & PLC Products'],
  ['visibility', 'Visibility — Market Discovery'],
  ['finance', 'Finance — Bank Loans & Credit'],
];

export default function Signup() {
  const [form, setForm] = useState({ name: '', company: '', email: '', pillarInterest: 'run', password: '' });
  const [error, setError] = useState('');
  const [fields, setFields] = useState({});
  const [busy, setBusy] = useState(false);
  const { refresh } = useAuth();
  const [confirmSent, setConfirmSent] = useState(false);
  const navigate = useNavigate();
  const [params] = useSearchParams();
  // Keep the inviting business's code until they are signed in; App links it once (Rules R11.3)
  useEffect(() => {
    const ref = (params.get('ref') || '').trim().toUpperCase();
    if (/^[A-Z0-9-]{4,24}$/.test(ref)) { try { localStorage.setItem('jt-ref', ref); } catch { /* private mode */ } }
  }, [params]);
  const set = (k) => (v) => setForm((f) => ({ ...f, [k]: typeof v === 'string' ? v : v.target.value }));

  async function submit(e) {
    e.preventDefault();
    setError(''); setFields({}); setBusy(true);
    try {
      if (form.name.trim().length < 2) throw new Error('Enter your full name.');
      if (form.company.trim().length < 2) throw new Error('Enter your company or plant name.');
      if (form.password.length < 8) throw new Error('Password must be at least 8 characters.');
      const { data, error: err } = await supabase.auth.signUp({
        email: form.email.trim().toLowerCase(),
        password: form.password,
        options: {
          data: { full_name: form.name.trim(), company: form.company.trim(), pillar_interest: form.pillarInterest },
          emailRedirectTo: `${window.location.origin}/login`,
        },
      });
      if (err) throw err;
      // Supabase returns a user with no identities when the email is already registered
      if (data.user && data.user.identities?.length === 0) throw new Error('An account with this email already exists. Try logging in.');
      if (!data.session) { setConfirmSent(true); return; } // email confirmation is switched on
      await refresh();
      navigate(`/${form.pillarInterest}`, { replace: true, state: { welcome: true } });
    } catch (err) {
      setError(friendly(err)); setFields({});
    } finally {
      setBusy(false);
    }
  }

  return (
    <AuthShell topLink={<Link to="/login" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Log In</Link>}>
      <AuthHeading title="Create Account">
        Register your business to join the Jaipur Technology group: tell us the problems you face, get competitive quotes through us, and track every deal in one place.
      </AuthHeading>
      {confirmSent ? (
        <div role="status" className="rounded bg-light-secondary-container text-light-on-secondary-container p-gutter-md flex flex-col gap-gutter-xs animate-fade-up">
          <span className="font-label text-label-lg">Check your inbox</span>
          <span className="font-body text-body-sm">We sent a confirmation link to {form.email}. Open it, then log in.</span>
          <Link to="/login" className="font-label text-label-md underline">Go to Log In</Link>
        </div>
      ) : (
      <form onSubmit={submit} className="flex flex-col gap-gutter-md">
        <Field label="Full Name" htmlFor="signup-name" error={fields.name}>
          <input id="signup-name" required autoComplete="name" placeholder="Vikram Rathore" value={form.name} onChange={set('name')} className="jt-input" />
        </Field>
        <Field label="Company / Plant Name" htmlFor="signup-company" error={fields.company}>
          <input id="signup-company" required autoComplete="organization" placeholder="Aravalli Precision Works" value={form.company} onChange={set('company')} className="jt-input" />
        </Field>
        <Field label="Work Email" htmlFor="signup-email" error={fields.email}>
          <input id="signup-email" type="email" required autoComplete="email" placeholder="vikram@aravalliprecision.in" value={form.email} onChange={set('email')} className="jt-input" />
        </Field>
        <Field label="Primary Service Interest" htmlFor="signup-pillar">
          <select id="signup-pillar" value={form.pillarInterest} onChange={set('pillarInterest')} className="jt-input">
            {PILLAR_OPTIONS.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
          </select>
        </Field>
        <Field label="Password" htmlFor="signup-password" error={fields.password}>
          <PasswordInput id="signup-password" value={form.password} onChange={set('password')} placeholder="Minimum 8 characters" autoComplete="new-password" minLength={8} />
        </Field>
        <FormError error={error} />
        <button type="submit" disabled={busy} className="jt-btn-primary w-full">
          <span>{busy ? 'Creating Account…' : 'Create Account'}</span>
          <Icon name="person_add" />
        </button>
      </form>
      )}
      <div className="border-t border-light-outline-variant pt-gutter-md flex items-center justify-between gap-gutter-sm">
        <span className="font-body text-body-sm text-light-on-surface-variant">Already have an account?</span>
        <Link to="/login" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Sign in to Portal</Link>
      </div>
    </AuthShell>
  );
}
