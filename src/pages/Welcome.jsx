// /welcome — the company profile a business fills in at first login (Rules R17.6).
// The kind of business it picks decides which offerings it sees in Grow, Run, Visibility and Finance.
// Existing accounts land here once too; "Do this later" lets them carry on, and the profile can be changed any time.
import { useEffect, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { useToast } from '../components/Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { myBusiness, saveMyBusiness } from '../lib/b2b.js';
import { supabase } from '../lib/supabase.js';
import { DEFAULT_ONBOARDING, MEMBER_GROUPS, MEMBER_TYPES, groupOf, memberLabel, onboardingRules } from '../lib/members.js';

// The five groups of member and the kinds in each (Rules R23). Older kinds stay in the nearest group.
export const KINDS = MEMBER_GROUPS.map((g) => ({ id: g.id, icon: g.icon, title: g.title, types: MEMBER_TYPES.filter((t) => t.group === g.id).map((t) => [t.code, t.label]) }));
export const kindOfType = (t) => groupOf(t);
export const typeLabel = (t) => memberLabel(t);

export default function Welcome() {
  const toast = useToast();
  const navigate = useNavigate();
  const [params] = useSearchParams();
  const editing = params.get('edit') === '1';
  const { user, refresh } = useAuth();
  const [f, setF] = useState(null);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [rules, setRules] = useState(null);
  useEffect(() => { onboardingRules().then(setRules).catch(() => {}); }, []);

  useEffect(() => {
    // What they gave at registration fills any gaps (before the v0.10 database update it is only kept on the login)
    Promise.all([myBusiness(), supabase.auth.getUser().then((r) => r.data?.user?.user_metadata || {}).catch(() => ({}))])
      .then(([b, meta]) => setF({ name: b.name || user?.company || '',
        businessType: (!b.profileComplete && MEMBER_TYPES.some((t) => t.code === meta.business_type) ? meta.business_type : b.businessType) || 'manufacturer',
        serves: b.serves ?? meta.serves ?? '', roleTitle: b.roleTitle || meta.role_title || '', experienceYears: b.experienceYears ?? meta.experience_years ?? '', memberStatus: b.memberStatus || 'approved', originalType: b.businessType,
        city: b.city || meta.city || '', industry: b.industry || '', teamSize: b.teamSize ?? '', about: b.about || meta.about || '',
        address: b.address || meta.address || '', foundedYear: b.foundedYear ?? '' }))
      .catch((e) => setError(e.message.includes('my_business') ? 'The company profile needs the latest Supabase schema. Ask the Superadmin to run it.' : e.message));
  }, [user?.company]);

  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const kind = f ? kindOfType(f.businessType) : 'clients';
  const needsApproval = !!f && f.businessType !== f.originalType && user?.role === 'customer' && f.memberStatus !== 'declined'
    && ((rules || DEFAULT_ONBOARDING)[f.businessType] || 'approval') !== 'direct' && !!rules;
  const done = () => navigate(editing ? '/profile' : '/dashboard', { replace: true });

  async function save(e) {
    e.preventDefault(); setError(''); setBusy(true);
    try {
      await saveMyBusiness(f);
      await refresh();
      toast(editing ? 'Company profile saved. Your offerings are updated.' : 'Thanks. Your offerings are ready.');
      done();
    } catch (err) { setError(f.businessType === 'dealer' && !/Enter|name/i.test(err.message) ? 'Dealer or distributor opens after Jaipur Technology’s next update. Pick Vendor or supplier for now and change it later.' : err.message); } finally { setBusy(false); }
  }

  return (
    <PageShell section="Company Profile">
      <section className="flex flex-col gap-gutter-xs animate-fade-up max-w-3xl">
        <span className="font-mono text-label-sm text-light-primary">{editing ? 'COMPANY PROFILE' : 'WELCOME TO THE JAIPUR TECHNOLOGY GROUP'}</span>
        <h1 className="font-headline text-headline-lg text-light-on-surface">{editing ? 'Your company profile' : 'Tell us about your business'}</h1>
        <p className="font-body text-body-md text-light-on-surface-variant">
          This decides which offerings you see in Grow, Run, Visibility and Finance, and it is the profile other members see. You can change it any time from Profile & Settings.
        </p>
      </section>
      <FormError error={error} />
      {f && (
        <form onSubmit={save} className="flex flex-col gap-gutter-lg">
          <fieldset className="flex flex-col gap-gutter-sm">
            <legend className="font-title text-title-md text-light-on-surface mb-gutter-sm">What kind of member are you?</legend>
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-gutter-sm">
              {KINDS.map((k) => (
                <label key={k.id} className={`jt-card p-gutter-md flex flex-col gap-gutter-xs cursor-pointer border-2 transition-colors duration-state-change ${kind === k.id ? 'border-light-primary' : 'border-transparent hover:border-light-outline-variant'}`}>
                  <span className="flex items-center justify-between">
                    <Icon name={k.icon} className="text-[28px] text-light-primary" />
                    <input type="radio" name="kind" className="text-light-primary" checked={kind === k.id} onChange={() => setF({ ...f, businessType: k.types[0][0] })} />
                  </span>
                  <span className="font-title text-title-md text-light-on-surface">{k.title}</span>
                </label>
              ))}
            </div>
          </fieldset>
          {needsApproval && <p role="status" className="rounded bg-light-tertiary-container/40 p-gutter-md font-body text-body-sm text-light-on-surface flex gap-gutter-xs"><Icon name="info" className="text-[18px] text-light-tertiary" />{memberLabel(f.businessType)} members are approved by the Jaipur Technology team. After you save, your account waits for their approval before you are shown to members and see offerings.</p>}
          <section className="jt-section-card">
            <div className="grid grid-cols-1 md:grid-cols-2 gap-gutter-md">
              <Field label="Kind of member" htmlFor="wc-type">
                <select id="wc-type" value={f.businessType} onChange={set('businessType')} className="jt-input">
                  {KINDS.find((k) => k.id === kind).types.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
                </select>
              </Field>
              <Field label="Your role" htmlFor="wc-role"><input id="wc-role" maxLength={120} value={f.roleTitle} onChange={set('roleTitle')} className="jt-input" placeholder="PLC Programmer" /></Field>
              <Field label="Business name" htmlFor="wc-name"><input id="wc-name" required minLength={2} maxLength={160} value={f.name} onChange={set('name')} className="jt-input" /></Field>
              <Field label="City" htmlFor="wc-city"><input id="wc-city" maxLength={80} value={f.city} onChange={set('city')} className="jt-input" placeholder="Jaipur" /></Field>
              <Field label="Industry" htmlFor="wc-ind"><input id="wc-ind" maxLength={80} value={f.industry} onChange={set('industry')} className="jt-input" placeholder="Automotive parts" /></Field>
              <div className="md:col-span-2"><Field label={kind === 'clients' ? 'What you need' : 'What you serve'} htmlFor="wc-serves"><textarea id="wc-serves" rows={2} maxLength={600} value={f.serves} onChange={set('serves')} className="jt-input" placeholder={kind === 'clients' ? 'PLC upgrade for two press lines' : 'PLC and SCADA commissioning for auto parts plants'} /></Field></div>
              <Field label="Years of experience" htmlFor="wc-exp"><input id="wc-exp" type="number" min="0" max="80" value={f.experienceYears} onChange={set('experienceYears')} className="jt-input" /></Field>
              <Field label="Team size" htmlFor="wc-team"><input id="wc-team" type="number" min="0" max="1000000" value={f.teamSize} onChange={set('teamSize')} className="jt-input" /></Field>
              <div className="md:col-span-2"><Field label="Address" htmlFor="wc-address"><textarea id="wc-address" rows={2} maxLength={300} value={f.address} onChange={set('address')} className="jt-input" placeholder="Plot 12, Sitapura Industrial Area, Jaipur 302022" /></Field>
                <p className="font-body text-body-sm text-light-on-surface-variant mt-gutter-xs">Only you and the Jaipur Technology team see the full address. Other members see your city.</p></div>
              <div className="md:col-span-2"><Field label="Description: what your business does" htmlFor="wc-about"><textarea id="wc-about" rows={3} maxLength={1200} value={f.about} onChange={set('about')} className="jt-input" /></Field></div>
            </div>
          </section>
          <div className="flex flex-wrap justify-end gap-gutter-sm">
            <button type="button" onClick={done} className="jt-btn-secondary">{editing ? 'Cancel' : 'Do this later'}</button>
            <button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Saving…' : editing ? 'Save Profile' : 'Save and see my offerings'}</button>
          </div>
        </form>
      )}
    </PageShell>
  );
}
