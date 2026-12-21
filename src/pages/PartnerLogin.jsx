import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import AuthShell, { AuthHeading } from '../components/AuthShell.jsx';
import { Field, FormError } from '../components/Field.jsx';
import PasswordInput from '../components/PasswordInput.jsx';
import Icon from '../components/Icon.jsx';
import { supabase } from '../lib/supabase.js';
import { friendly, getBanks } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';

export default function PartnerLogin() {
  const [banks, setBanks] = useState([]);
  const [bankId, setBankId] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const { refresh, setNotice } = useAuth();
  const navigate = useNavigate();

  useEffect(() => {
    getBanks().then((list) => { setBanks(list); if (list[0]) setBankId(list[0].id); }).catch((e) => setError(e.message));
  }, []);

  async function submit(e) {
    e.preventDefault();
    setError(''); setBusy(true);
    try {
      setNotice('');
      const { error: err } = await supabase.auth.signInWithPassword({ email: email.trim().toLowerCase(), password });
      if (err) throw err;
      const user = await refresh();
      if (!user) throw new Error('This account is deactivated. Contact the Jaipur Technology Superadmin.');
      if (user.role !== 'partner') {
        await supabase.auth.signOut();
        throw new Error('This is not a partner bank account. Use the User Login page.');
      }
      if (bankId && user.bank?.id && user.bank.id !== bankId) {
        await supabase.auth.signOut();
        throw new Error(`This officer is registered with ${user.bank.name || 'another bank'}. Pick that institution.`);
      }
      navigate('/partner', { replace: true });
    } catch (err) {
      setError(friendly(err));
    } finally {
      setBusy(false);
    }
  }

  return (
    <AuthShell topLink={<Link to="/login" className="font-label text-label-md text-light-tertiary hover:text-light-tertiary-container">User Login</Link>}>
      <AuthHeading title="Partner Login" eyebrow={
        <div className="flex items-center gap-gutter-sm mb-gutter-xs">
          <span className="inline-flex items-center gap-1.5 px-gutter-sm py-1 rounded-full bg-light-tertiary-container text-light-on-tertiary-container font-mono text-label-sm">
            <Icon name="account_balance" className="text-[14px]" />FINANCIER &amp; BANK DESK
          </span>
        </div>}>
        Sign in to your Partner Bank desk to list loan offers and respond to Superadmin-routed corporate enquiries.
      </AuthHeading>
      <form onSubmit={submit} className="flex flex-col gap-gutter-md">
        <Field label="Partner Institution" htmlFor="partner-bank-select">
          <select id="partner-bank-select" value={bankId} onChange={(e) => setBankId(e.target.value)} className="jt-input focus:border-light-tertiary focus:ring-light-tertiary">
            {banks.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
          </select>
        </Field>
        <Field label="Bank Officer Email" htmlFor="partner-email">
          <input id="partner-email" type="email" required autoComplete="email" placeholder="credit.desk@hdfcbank-partner.in" value={email} onChange={(e) => setEmail(e.target.value)} className="jt-input" />
        </Field>
        <Field label="Password" htmlFor="partner-password"
          aside={<Link to="/forgot-password" className="font-label text-label-sm text-light-tertiary hover:text-light-tertiary-container">Forgot Password?</Link>}>
          <PasswordInput id="partner-password" value={password} onChange={setPassword} placeholder="Enter partner desk password" />
        </Field>
        <FormError error={error} />
        <button type="submit" disabled={busy} className="jt-btn-primary w-full bg-light-tertiary hover:bg-light-tertiary-container">
          <span>{busy ? 'Verifying…' : 'Sign In to Partner Portal'}</span>
          <Icon name="shield_person" />
        </button>
      </form>
      <div className="border-t border-light-outline-variant pt-gutter-md flex items-center justify-between gap-gutter-sm">
        <span className="font-body text-body-sm text-light-on-surface-variant">Standard enterprise user?</span>
        <Link to="/login" className="font-label text-label-md text-light-primary hover:text-light-primary-container">Switch to User Login</Link>
      </div>
      <p className="font-body text-body-sm text-light-on-surface-variant">Partner desk accounts are created by the Jaipur Technology Superadmin.</p>
    </AuthShell>
  );
}
