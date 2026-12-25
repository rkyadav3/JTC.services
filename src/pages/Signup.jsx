import { useEffect, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import AuthShell, { AuthHeading } from '../components/AuthShell.jsx';
import { Field, FormError } from '../components/Field.jsx';
import PasswordInput from '../components/PasswordInput.jsx';
import Icon from '../components/Icon.jsx';
import { supabase } from '../lib/supabase.js';
import { friendly } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';

// What kind of member is registering (Rules R22.1). Each maps to a business type; the type decides
// which offerings and prices they see. Every new account starts as a client account (Type 2) until the
// Superadmin approves it as a seller, whatever is picked here.
export const REG_TYPES = [
  { id: 'company', type: 'company', icon: 'apartment', label: 'Company', text: 'A solution company that builds or delivers for others' },
  { id: 'si', type: 'system_house', icon: 'hub', label: 'System Integrator (SI)', text: 'A system house or SI that integrates automation' },
  { id: 'vendor', type: 'vendor', icon: 'inventory_2', label: 'Vendor', text: 'You make or supply products and parts' },
  { id: 'dealer', type: 'dealer', icon: 'local_shipping', label: 'Dealer or Distributor', text: 'You resell or distribute products' },
  { id: 'engineer', type: 'engineer', icon: 'engineering', label: 'Engineer', text: 'You work for clients on your own' },
  { id: 'client', type: 'manufacturer', icon: 'factory', label: 'Client (buyer)', text: 'A plant or business that needs solutions' },
];

export default function Signup() {
  const [form, setForm] = useState({ name: '', company: '', email: '', regType: '', about: '', address: '', city: '', password: '' });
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
      if (!form.regType) throw new Error('Choose what you are registering as.');
      if (form.company.trim().length < 2) throw new Error('Enter your company or plant name.');
      if (form.about.trim().length < 10) throw new Error('Describe your business in a sentence or two.');
      if (form.address.trim().length < 5) throw new Error('Enter your address.');
      if (form.password.length < 8) throw new Error('Password must be at least 8 characters.');
      const { data, error: err } = await supabase.auth.signUp({
        email: form.email.trim().toLowerCase(),
        password: form.password,
        options: {
          data: {
            full_name: form.name.trim(), company: form.company.trim(),
            business_type: REG_TYPES.find((t) => t.id === form.regType).type,
            about: form.about.trim().slice(0, 1200), address: form.address.trim().slice(0, 300), city: form.city.trim().slice(0, 80),
          },
          emailRedirectTo: `${window.location.origin}/login`,
        },
      });
      if (err) throw err;
      // Supabase returns a user with no identities when the email is already registered
      if (data.user && data.user.identities?.length === 0) throw new Error('An account with this email already exists. Try logging in.');
      if (!data.session) { setConfirmSent(true); return; } // email confirmation is switched on
      await refresh();
      navigate('/welcome', { replace: true });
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
        <fieldset className="flex flex-col gap-gutter-xs">
          <legend className="font-label text-label-md text-light-on-surface mb-gutter-xs">Registering as</legend>
          <div role="radiogroup" aria-label="Registering as" className="grid grid-cols-2 gap-gutter-xs">
            {REG_TYPES.map((t) => (
              <label key={t.id} className={`rounded-lg border-2 p-gutter-sm flex flex-col gap-0.5 cursor-pointer transition-colors duration-state-change ${form.regType === t.id ? 'border-light-primary bg-light-primary/5' : 'border-light-outline-variant hover:border-light-outline'}`}>
                <span className="flex items-center gap-gutter-xs">
                  <input type="radio" name="regType" value={t.id} checked={form.regType === t.id} onChange={() => set('regType')(t.id)} className="text-light-primary" />
                  <Icon name={t.icon} className="text-[18px] text-light-primary" />
                  <span className="font-label text-label-md text-light-on-surface">{t.label}</span>
                </span>
                <span className="font-body text-body-sm text-light-on-surface-variant">{t.text}</span>
              </label>
            ))}
          </div>
        </fieldset>
        <Field label="Full Name" htmlFor="signup-name" error={fields.name}>
          <input id="signup-name" required autoComplete="name" placeholder="Vikram Rathore" value={form.name} onChange={set('name')} className="jt-input" />
        </Field>
        <Field label="Company / Plant Name" htmlFor="signup-company" error={fields.company}>
          <input id="signup-company" required autoComplete="organization" placeholder="Aravalli Precision Works" value={form.company} onChange={set('company')} className="jt-input" />
        </Field>
        <Field label="Work Email" htmlFor="signup-email" error={fields.email}>
          <input id="signup-email" type="email" required autoComplete="email" placeholder="vikram@aravalliprecision.in" value={form.email} onChange={set('email')} className="jt-input" />
        </Field>
        <Field label="Description" htmlFor="signup-about">
          <textarea id="signup-about" required rows={3} maxLength={1200} placeholder="What your business does, the products or services you offer, and the work you take on." value={form.about} onChange={set('about')} className="jt-input" />
        </Field>
        <Field label="Address" htmlFor="signup-address">
          <textarea id="signup-address" required rows={2} maxLength={300} autoComplete="street-address" placeholder="Plot 12, Sitapura Industrial Area, Jaipur 302022" value={form.address} onChange={set('address')} className="jt-input" />
        </Field>
        <Field label="City" htmlFor="signup-city">
          <input id="signup-city" maxLength={80} autoComplete="address-level2" placeholder="Jaipur" value={form.city} onChange={set('city')} className="jt-input" />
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
