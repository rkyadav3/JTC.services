import { useState } from 'react';
import { Link } from 'react-router-dom';
import AuthShell, { AuthHeading } from '../components/AuthShell.jsx';
import { Field, FormError } from '../components/Field.jsx';
import Icon from '../components/Icon.jsx';
import { supabase } from '../lib/supabase.js';
import { friendly } from '../lib/db.js';

export default function ForgotPassword() {
  const [email, setEmail] = useState('');
  const [sent, setSent] = useState(null);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  async function submit(e) {
    e.preventDefault();
    setError(''); setBusy(true);
    try {
      const address = email.trim().toLowerCase();
      const { error: err } = await supabase.auth.resetPasswordForEmail(address, { redirectTo: `${window.location.origin}/reset-password` });
      if (err) throw err;
      setSent({ message: `If an account exists for ${address}, a recovery link is on its way.` });
    } catch (err) {
      setError(friendly(err));
    } finally {
      setBusy(false);
    }
  }

  return (
    <AuthShell topLink={<Link to="/login" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Log In</Link>}>
      <AuthHeading title="Reset Password">
        Enter the work email associated with your Jaipur Technology account and we will send a recovery link.
      </AuthHeading>
      {!sent ? (
        <form onSubmit={submit} className="flex flex-col gap-gutter-md">
          <Field label="Work Email" htmlFor="reset-email">
            <input id="reset-email" type="email" required autoComplete="email" placeholder="arjun.sharma@jaipurtech.in" value={email} onChange={(e) => setEmail(e.target.value)} className="jt-input" />
          </Field>
          <FormError error={error} />
          <button type="submit" disabled={busy} className="jt-btn-primary w-full">
            <span>{busy ? 'Sending…' : 'Send Reset Link'}</span>
            <Icon name="send" />
          </button>
        </form>
      ) : (
        <div role="status" className="rounded bg-light-secondary-container text-light-on-secondary-container p-gutter-md flex flex-col gap-gutter-sm animate-fade-up">
          <div className="flex items-center gap-gutter-sm">
            <Icon name="mark_email_read" className="text-[20px]" />
            <span className="font-label text-label-lg">Recovery Link Sent</span>
          </div>
          <span className="font-body text-body-sm">{sent.message} The link works once and expires after a short time.</span>
          <Link to="/login" className="inline-flex items-center gap-1 font-label text-label-md underline">
            <Icon name="arrow_back" className="text-[16px]" />Back to Log In
          </Link>
        </div>
      )}
      <div className="border-t border-light-outline-variant pt-gutter-md flex items-center justify-between gap-gutter-sm">
        <span className="font-body text-body-sm text-light-on-surface-variant">No account yet?</span>
        <Link to="/signup" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Create Account</Link>
      </div>
    </AuthShell>
  );
}
