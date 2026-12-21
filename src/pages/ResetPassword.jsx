import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import AuthShell, { AuthHeading } from '../components/AuthShell.jsx';
import { Field, FormError } from '../components/Field.jsx';
import PasswordInput from '../components/PasswordInput.jsx';
import Icon from '../components/Icon.jsx';
import { supabase } from '../lib/supabase.js';
import { friendly } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';

// Supabase's recovery email links here. supabase-js reads the link and signs the
// user in for this one purpose; we then set the new password.
export default function ResetPassword() {
  const { user, loading, logout } = useAuth();
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [error, setError] = useState('');
  const [linkError, setLinkError] = useState('');
  const [done, setDone] = useState(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    const hash = new URLSearchParams(window.location.hash.slice(1));
    const query = new URLSearchParams(window.location.search);
    const desc = hash.get('error_description') || query.get('error_description');
    if (desc) setLinkError(`${desc.replace(/\+/g, ' ')}. Request a new link.`);
  }, []);

  async function submit(e) {
    e.preventDefault();
    setError('');
    if (password.length < 8) return setError('Password must be at least 8 characters.');
    if (password !== confirm) return setError('The two passwords do not match.');
    setBusy(true);
    try {
      const role = user?.role;
      const { error: err } = await supabase.auth.updateUser({ password });
      if (err) throw err;
      await supabase.auth.signOut({ scope: 'global' }); // end every session, this one included
      await logout();
      setDone({ role });
    } catch (err) {
      setError(friendly(err));
    } finally {
      setBusy(false);
    }
  }

  const loginPath = done?.role === 'partner' ? '/partner/login' : '/login';
  const ready = !loading && user && !linkError;

  return (
    <AuthShell topLink={<Link to="/login" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Log In</Link>}>
      <AuthHeading title="Choose a New Password">Set a new password for your Jaipur Technology account. All signed-in sessions will be signed out.</AuthHeading>
      {done ? (
        <div role="status" className="rounded bg-light-secondary-container text-light-on-secondary-container p-gutter-md flex items-center justify-between gap-gutter-sm animate-fade-up">
          <div className="flex items-center gap-gutter-sm">
            <Icon name="verified_user" className="text-[20px]" />
            <span className="font-body text-body-sm">Password updated.</span>
          </div>
          <Link to={loginPath} className="font-label text-label-sm underline">Log In</Link>
        </div>
      ) : loading ? (
        <p className="font-body text-body-md text-light-on-surface-variant">Checking your link…</p>
      ) : !ready ? (
        <FormError error={linkError || 'This page needs the link from your reset email, and that link may have expired. Request a new one.'} />
      ) : (
        <form onSubmit={submit} className="flex flex-col gap-gutter-md">
          <p className="font-body text-body-sm text-light-on-surface-variant">Account: {user.email}</p>
          <Field label="New Password" htmlFor="new-password">
            <PasswordInput id="new-password" value={password} onChange={setPassword} placeholder="Minimum 8 characters" autoComplete="new-password" minLength={8} />
          </Field>
          <Field label="Confirm New Password" htmlFor="confirm-password">
            <PasswordInput id="confirm-password" value={confirm} onChange={setConfirm} placeholder="Type it again" autoComplete="new-password" minLength={8} />
          </Field>
          <FormError error={error} />
          <button type="submit" disabled={busy} className="jt-btn-primary w-full">
            <span>{busy ? 'Saving…' : 'Update Password'}</span>
            <Icon name="lock_reset" />
          </button>
        </form>
      )}
      <div className="border-t border-light-outline-variant pt-gutter-md">
        <Link to="/forgot-password" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Request a new link</Link>
      </div>
    </AuthShell>
  );
}
