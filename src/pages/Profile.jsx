import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { Field, FormError } from '../components/Field.jsx';
import PasswordInput from '../components/PasswordInput.jsx';
import { Modal } from '../components/Drawer.jsx';
import { supabase } from '../lib/supabase.js';
import { deactivateMe, friendly, updateMyProfile } from '../lib/db.js';
import { useAuth } from '../lib/auth.jsx';
import { useToast } from '../components/Toast.jsx';
import { formatDateTime, timeAgo } from '../lib/format.js';
import { MyListingsCard, PaymentDetailsCard } from '../components/ProfileMarket.jsx';

import { ROLE_LABEL } from '../lib/platform.js';
import { EmailPreferencesCard } from '../components/EmailPreferences.jsx';
import { Link } from 'react-router-dom';
import { typeLabel } from './Welcome.jsx';

// Hidden for now (R28.1): members always land on My Dashboard, so the landing choice does nothing
const SHOW_LANDING_CHOICE = false;
import { AUDIENCES } from '../lib/offerings.js';
const PREFS = [
  ['plcAlerts', 'PLC Alerts Automation Escalation', 'Send immediate SMS and email alerts for critical PLC-402 faults in the Run division.'],
  ['autoSave', 'Superadmin Drag-and-Drop Auto-Save', 'Automatically persist Card and Text Box edits across all four pillar pages.', 'superadmin'],
  ['financeUpdates', 'Bank Loan & Finance Status Updates', 'Receive notifications when partner banks update term loan or machinery credit applications.'],
  ['weeklyDigest', 'Weekly Visibility Analytics Digest', 'Monday morning summary of search impressions and customer discovery leads.'],
];

function Toggle({ checked, onChange, label }) {
  return (
    <button type="button" role="switch" aria-checked={checked} aria-label={label} onClick={() => onChange(!checked)}
      className={`relative inline-flex h-6 w-11 shrink-0 rounded-full transition-colors duration-state-change ${checked ? 'bg-light-secondary' : 'bg-light-outline-variant'}`}>
      <span className={`absolute top-0.5 left-0.5 h-5 w-5 rounded-full bg-white shadow transition-transform duration-state-change ${checked ? 'translate-x-5' : ''}`} />
    </button>
  );
}

export default function Profile() {
  const { user, refresh, logout } = useAuth();
  const toast = useToast();
  const navigate = useNavigate();
  const [form, setForm] = useState(null);
  const [error, setError] = useState('');
  const [fields, setFields] = useState({});
  const [busy, setBusy] = useState(false);
  const [pw, setPw] = useState({ open: false, current: '', next: '', error: '' });
  const [deact, setDeact] = useState({ open: false, password: '', error: '' });

  useEffect(() => {
    if (user) setForm({ name: user.name, jobTitle: user.jobTitle || '', email: user.email, phone: user.phone || '', company: user.company || '', defaultLanding: user.defaultLanding || 'overview', preferences: { ...user.preferences } });
  }, [user]);
  if (!form) return null;

  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }));
  const dirty = JSON.stringify(form) !== JSON.stringify({ name: user.name, jobTitle: user.jobTitle || '', email: user.email, phone: user.phone || '', company: user.company || '', defaultLanding: user.defaultLanding || 'overview', preferences: { ...user.preferences } });

  async function save(e) {
    e?.preventDefault();
    setError(''); setFields({}); setBusy(true);
    try {
      const body = { ...form };
      if (user.role === 'partner') delete body.company;
      const newEmail = body.email.trim().toLowerCase();
      delete body.email;
      await updateMyProfile(body);
      if (newEmail !== user.email) {
        // Supabase emails a confirmation link; the change applies once it is opened
        const { error: err } = await supabase.auth.updateUser({ email: newEmail }, { emailRedirectTo: `${window.location.origin}/profile` });
        if (err) throw err;
        toast(`Saved. Open the link sent to ${newEmail} to confirm the new email.`);
      } else {
        toast('Changes saved.');
      }
      await refresh();
    } catch (err) {
      setError(friendly(err)); setFields({});
    } finally {
      setBusy(false);
    }
  }

  async function changePassword(e) {
    e.preventDefault();
    try {
      if (pw.next.length < 8) throw new Error('New password must be at least 8 characters.');
      const { error: wrong } = await supabase.auth.signInWithPassword({ email: user.email, password: pw.current });
      if (wrong) throw new Error('Current password is incorrect.');
      const { error: err } = await supabase.auth.updateUser({ password: pw.next });
      if (err) throw err;
      await supabase.auth.signOut({ scope: 'others' });
      setPw({ open: false, current: '', next: '', error: '' });
      toast('Password changed. Other sessions were signed out.');
    } catch (err) { setPw((p) => ({ ...p, error: friendly(err) })); }
  }

  async function sendReset() {
    try {
      const { error: err } = await supabase.auth.resetPasswordForEmail(user.email, { redirectTo: `${window.location.origin}/reset-password` });
      if (err) throw err;
      toast(`Recovery link sent to ${user.email}.`);
    } catch (err) { toast(friendly(err), 'error'); }
  }

  async function deactivate(e) {
    e.preventDefault();
    try {
      const { error: wrong } = await supabase.auth.signInWithPassword({ email: user.email, password: deact.password });
      if (wrong) throw new Error('Password is incorrect.');
      await deactivateMe();
      await logout();
      navigate('/', { replace: true });
    } catch (err) { setDeact((d) => ({ ...d, error: friendly(err) })); }
  }

  const initials = user.name.split(' ').map((p) => p[0]).slice(0, 2).join('').toUpperCase();
  const pillarsVisible = user.role === 'superadmin' ? ['Grow', 'Run', 'Visibility', 'Finance'] : user.role === 'partner' ? ['Finance'] : ['Grow', 'Run', 'Visibility', 'Finance'];

  return (
    <PageShell section="Profile" action={
      <button type="button" onClick={save} disabled={!dirty || busy} aria-label="Save Changes" className="jt-btn-primary"><Icon name="save" /><span className="hidden sm:inline">Save Changes</span></button>
    }>
      <section className="flex flex-col gap-gutter-xs animate-fade-up">
        <h1 className="font-headline text-headline-lg text-light-on-surface">Profile &amp; Account Settings</h1>
        <p className="font-body text-body-md text-light-on-surface-variant max-w-2xl">Manage your Jaipur Technology identity, division permissions, PLC alert routing, and account security.</p>
      </section>

      <section className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col md:flex-row md:items-center justify-between gap-gutter-lg animate-fade-up">
        <div className="flex items-center gap-gutter-md">
          <div className="w-16 h-16 rounded-full bg-light-primary text-light-on-primary font-headline text-headline-md flex items-center justify-center shrink-0">{initials}</div>
          <div className="flex flex-col gap-1">
            <div className="flex flex-wrap items-center gap-gutter-sm">
              <h2 className="font-title text-title-lg text-light-on-surface">{user.name}</h2>
              <span className="px-gutter-sm py-0.5 rounded-full bg-light-primary-container text-light-on-primary font-label text-label-sm">{ROLE_LABEL[user.role]}</span>
            </div>
            <p className="font-body text-body-md text-light-on-surface-variant">{[user.jobTitle, user.role === 'partner' ? user.bank?.name : user.company].filter(Boolean).join(' · ')}</p>
            <p className="font-mono text-label-sm text-light-on-surface-variant">{user.email} · Last sign-in {user.lastLoginAt ? formatDateTime(user.lastLoginAt) : '—'}</p>
          </div>
        </div>
        <div className="flex flex-wrap gap-gutter-xs">
          {pillarsVisible.map((p) => <span key={p} className="px-gutter-sm py-1 rounded bg-light-surface-container-low font-label text-label-sm text-light-on-surface-variant">{p}</span>)}
        </div>
      </section>

      <form onSubmit={save} className="jt-section-card">
        <div className="border-b border-light-outline-variant pb-gutter-sm">
          <h2 className="font-title text-title-lg text-light-on-surface">Profile Information</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Details shown on Superadmin activity logs and internal division handoffs.</p>
        </div>
        <div className="grid grid-cols-1 md:grid-cols-2 gap-gutter-md">
          <Field label="Full Name" htmlFor="input-full-name" error={fields.name}><input id="input-full-name" required value={form.name} onChange={set('name')} className="jt-input" /></Field>
          <Field label="Role / Title" htmlFor="input-job-title" error={fields.jobTitle}><input id="input-job-title" value={form.jobTitle} onChange={set('jobTitle')} placeholder="Director of Operations" className="jt-input" /></Field>
          <Field label="Work Email" htmlFor="input-email" error={fields.email}><input id="input-email" type="email" required value={form.email} onChange={set('email')} className="jt-input" /></Field>
          <Field label="Direct Phone (PLC Escalation)" htmlFor="input-phone" error={fields.phone}><input id="input-phone" type="tel" value={form.phone} onChange={set('phone')} placeholder="+91 98290 44120" className="jt-input" /></Field>
          {user.role !== 'partner' && <Field label="Company / Plant" htmlFor="input-company" error={fields.company}><input id="input-company" value={form.company} onChange={set('company')} className="jt-input" /></Field>}
          {SHOW_LANDING_CHOICE && user.role === 'customer' && (
            <Field label="Default Landing Pillar" htmlFor="select-division" hint="Where you land after logging in.">
              <select id="select-division" value={form.defaultLanding} onChange={set('defaultLanding')} className="jt-input">
                <option value="overview">Four-Quadrant Overview (Grow, Run, Visibility, Finance)</option>
                <option value="grow">Grow — Engineering Intelligence</option>
                <option value="run">Run — Automation &amp; PLC Alerts</option>
                <option value="visibility">Visibility — Customer Reach</option>
                <option value="finance">Finance — Bank Loans &amp; Credit</option>
              </select>
            </Field>
          )}
        </div>
        <FormError error={error} />
        <div className="flex justify-end"><button type="submit" disabled={!dirty || busy} className="jt-btn-primary">{busy ? 'Saving…' : 'Save Changes'}</button></div>
      </form>

      {['provider', 'staff', 'superadmin'].includes(user.role) && <MyListingsCard />}
      {user.role === 'provider' && <PaymentDetailsCard />}

      {['customer', 'provider'].includes(user.role) && user.access && (
        <section className="jt-section-card">
          <div className="flex flex-wrap items-start justify-between gap-gutter-md">
            <div className="flex flex-col gap-gutter-xs">
              <h2 className="font-title text-title-lg text-light-on-surface">Company Profile</h2>
              <p className="font-body text-body-sm text-light-on-surface-variant">Your kind of business decides which offerings you see in Grow, Run, Visibility and Finance.</p>
              <p className="font-body text-body-md text-light-on-surface">
                {user.access.profileComplete ? (user.access.memberStatus && user.access.memberStatus !== 'approved' ? <>{typeLabel(user.access.businessType)} · {user.access.memberStatus === 'pending' ? 'waiting for approval by the Jaipur Technology team' : 'not approved by the Jaipur Technology team'}</> : <>{typeLabel(user.access.businessType)} · you see offerings for <b>{(AUDIENCES.find(([v]) => v === user.access.audience) || AUDIENCES[0])[1]}</b></>) : 'Not filled in yet.'}
              </p>
            </div>
            <Link to="/welcome?edit=1" className="jt-btn-primary">{user.access.profileComplete ? 'Check or Change' : 'Fill In Now'}</Link>
          </div>
        </section>
      )}

      <EmailPreferencesCard />

      <section className="jt-section-card">
        <div className="border-b border-light-outline-variant pb-gutter-sm">
          <h2 className="font-title text-title-lg text-light-on-surface">Operational &amp; Portal Preferences</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Saved to your account. Email choices are in Email Notifications above. SMS is not sent in this version.</p>
        </div>
        <ul className="divide-y divide-light-outline-variant">
          {PREFS.filter(([, , , role]) => !role || role === user.role).map(([key, title, desc]) => (
            <li key={key} className="py-gutter-md flex items-center justify-between gap-gutter-md">
              <div className="flex flex-col gap-0.5">
                <span className="font-label text-label-lg text-light-on-surface">{title}</span>
                <span className="font-body text-body-sm text-light-on-surface-variant">{desc}</span>
              </div>
              <Toggle label={title} checked={!!form.preferences[key]} onChange={(v) => setForm((f) => ({ ...f, preferences: { ...f.preferences, [key]: v } }))} />
            </li>
          ))}
        </ul>
        {dirty && <p className="font-body text-body-sm text-light-primary">You have unsaved changes. Press Save Changes.</p>}
      </section>

      <section className="jt-section-card">
        <div className="border-b border-light-outline-variant pb-gutter-sm">
          <h2 className="font-title text-title-lg text-light-on-surface">Security &amp; Access</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Protect publishing privileges and active sessions.</p>
        </div>
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-gutter-md">
          <div className="flex flex-col gap-0.5">
            <span className="font-label text-label-lg text-light-on-surface">Two-Factor Authentication (2FA)</span>
            <span className="font-body text-body-sm text-light-on-surface-variant">Not available in this version yet.</span>
          </div>
          <span className="px-gutter-sm py-1 rounded bg-light-surface-container-low font-mono text-label-sm text-light-on-surface-variant">COMING SOON</span>
        </div>
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-gutter-md border-t border-light-outline-variant pt-gutter-md">
          <div className="flex flex-col gap-0.5">
            <span className="font-label text-label-lg text-light-on-surface">Account Password</span>
            <span className="font-body text-body-sm text-light-on-surface-variant">Change it here, or get a reset link by email.</span>
          </div>
          <div className="flex flex-wrap gap-gutter-sm">
            <button type="button" onClick={() => setPw((p) => ({ ...p, open: true }))} className="jt-btn-secondary"><Icon name="password" /><span>Change Password</span></button>
            <button type="button" onClick={sendReset} className="jt-btn-secondary"><Icon name="lock_reset" /><span>Send Password Reset</span></button>
          </div>
        </div>
      </section>

      <section className="rounded-lg border border-light-error/40 bg-light-error-container/30 p-gutter-lg md:p-gutter-xl flex flex-col sm:flex-row sm:items-center justify-between gap-gutter-md">
        <div className="flex flex-col gap-gutter-xs">
          <h2 className="font-title text-title-lg text-light-on-error-container">Deactivate Account</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant max-w-xl">Suspends this account across Grow, Run, Visibility, and Finance. Your requests stay on record. A Superadmin can reactivate it.</p>
        </div>
        <button type="button" onClick={() => setDeact((d) => ({ ...d, open: true }))} className="jt-btn-secondary text-light-error border-light-error/40 shrink-0"><Icon name="person_off" /><span>Deactivate Account</span></button>
      </section>

      <Modal open={pw.open} title="Change Password" onClose={() => setPw({ open: false, current: '', next: '', error: '' })}>
        <form onSubmit={changePassword} className="flex flex-col gap-gutter-md">
          <Field label="Current Password" htmlFor="pw-current"><PasswordInput id="pw-current" value={pw.current} onChange={(v) => setPw((p) => ({ ...p, current: v }))} /></Field>
          <Field label="New Password" htmlFor="pw-new"><PasswordInput id="pw-new" value={pw.next} onChange={(v) => setPw((p) => ({ ...p, next: v }))} placeholder="Minimum 8 characters" autoComplete="new-password" minLength={8} /></Field>
          <FormError error={pw.error} />
          <button type="submit" className="jt-btn-primary">Update Password</button>
        </form>
      </Modal>

      <Modal open={deact.open} title="Deactivate Account" onClose={() => setDeact({ open: false, password: '', error: '' })}>
        <form onSubmit={deactivate} className="flex flex-col gap-gutter-md">
          <p className="font-body text-body-md text-light-on-surface">You will be signed out and won&apos;t be able to log in until a Superadmin reactivates the account.</p>
          <Field label="Confirm with your password" htmlFor="deact-pw"><PasswordInput id="deact-pw" value={deact.password} onChange={(v) => setDeact((d) => ({ ...d, password: v }))} /></Field>
          <FormError error={deact.error} />
          <button type="submit" className="jt-btn-primary bg-light-error hover:bg-light-on-error-container">Deactivate</button>
        </form>
      </Modal>
    </PageShell>
  );
}
