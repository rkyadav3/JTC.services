import { useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import AuthShell, { AuthHeading } from '../components/AuthShell.jsx';
import { Field, FormError } from '../components/Field.jsx';
import PasswordInput from '../components/PasswordInput.jsx';
import Icon from '../components/Icon.jsx';
import { supabase } from '../lib/supabase.js';
import { friendly } from '../lib/db.js';
import { homeFor, useAuth } from '../lib/auth.jsx';

export default function Login() {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const { refresh, notice, setNotice } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();

  async function submit(e) {
    e.preventDefault();
    setError('');
    setBusy(true);
    try {
      setNotice('');
      const { error: err } = await supabase.auth.signInWithPassword({ email: email.trim().toLowerCase(), password });
      if (err) throw err;
      const user = await refresh();
      if (!user) throw new Error(notice || 'This account is deactivated. Contact the Jaipur Technology Superadmin.');
      if (user.role === 'partner') {
        await supabase.auth.signOut();
        throw new Error('Partner bank officers sign in through Partner Login.');
      }
      navigate(location.state?.from || homeFor(user), { replace: true });
    } catch (err) {
      setError(friendly(err));
    } finally {
      setBusy(false);
    }
  }

  return (
    <AuthShell topLink={<Link to="/signup" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Create Account</Link>}>
      <AuthHeading title="Welcome Back">
        Log in to access your plant operations, submit Run product enquiries, or manage Bank financing requests.
      </AuthHeading>
      <form onSubmit={submit} className="flex flex-col gap-gutter-md" noValidate={false}>
        <Field label="Work Email" htmlFor="login-email">
          <input id="login-email" type="email" required autoComplete="email" placeholder="arjun.sharma@jaipurtech.in" value={email} onChange={(e) => setEmail(e.target.value)} className="jt-input" />
        </Field>
        <Field label="Password" htmlFor="login-password"
          aside={<Link to="/forgot-password" className="font-label text-label-sm text-light-primary hover:text-light-primary-container">Forgot Password?</Link>}>
          <PasswordInput id="login-password" value={password} onChange={setPassword} placeholder="Enter your password" />
        </Field>
        <FormError error={error || notice} />
        <button type="submit" disabled={busy} className="jt-btn-primary w-full">
          <span>{busy ? 'Logging In…' : 'Log In'}</span>
          <Icon name="login" />
        </button>
      </form>
      <div className="border-t border-light-outline-variant pt-gutter-md flex flex-col gap-gutter-sm">
        <div className="flex items-center justify-between gap-gutter-sm">
          <span className="font-body text-body-sm text-light-on-surface-variant">New to Jaipur Technology?</span>
          <Link to="/signup" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Create Account</Link>
        </div>
        <div className="rounded bg-light-surface-container-low px-gutter-md py-gutter-sm flex items-center justify-between gap-gutter-sm">
          <div className="flex items-center gap-gutter-xs">
            <Icon name="account_balance" className="text-[18px] text-light-tertiary" />
            <span className="font-body text-body-sm text-light-on-surface-variant">Partner Bank or Financier?</span>
          </div>
          <Link to="/partner/login" className="inline-flex items-center gap-1 font-label text-label-md text-light-tertiary hover:text-light-tertiary-container shrink-0">
            <span>Partner Login</span>
            <Icon name="arrow_forward" className="text-[16px]" />
          </Link>
        </div>
      </div>
    </AuthShell>
  );
}
