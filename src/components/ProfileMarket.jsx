import { useEffect, useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { Field, FormError } from './Field.jsx';
import { StatusBadge } from './Badges.jsx';
import { useToast } from './Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { formatDateTime } from '../lib/format.js';
import { KIND_LABEL, SELLER, TYPE_LABEL, getMyListings, getMyPayout, mySellerStatus, savePayout } from '../lib/market.js';
import { ShowMore } from './ShowMore.jsx';

export function MyListingsCard() {
  const { user } = useAuth();
  const [listings, setListings] = useState(null);
  const [status, setStatus] = useState(null);
  const [error, setError] = useState('');
  useEffect(() => {
    (async () => {
      try { setListings(await getMyListings(user.id)); setStatus(await mySellerStatus()); } catch (e) { setError(e.message); }
    })();
  }, [user.id]);
  const verified = status && ['vendor', 'pines', 'reseller'].some((k) => status[k]?.status === 'approved');
  return (
    <section className="jt-section-card">
      <div className="flex flex-wrap items-start justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-sm">
        <div>
          <h2 className="font-title text-title-lg text-light-on-surface">My Listed Projects &amp; Offerings</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant">Only projects, software, hardware, and services published by your own account appear here.</p>
        </div>
        <div className="flex flex-wrap items-center gap-gutter-sm">
          {verified && <span className="px-gutter-sm py-0.5 rounded-full bg-success/10 text-success font-label text-label-sm">Verified Provider</span>}
          <Link to="/vendor" className="jt-btn-soft">Vendor Console</Link>
          <Link to="/pines" className="jt-btn-soft">Pines Console</Link>
        </div>
      </div>
      <FormError error={error} />
      {status && (
        <div className="flex flex-wrap gap-gutter-md">
          {['vendor', 'pines', 'reseller'].filter((k) => status[k]).map((k) => (
            <div key={k} className="flex items-center gap-gutter-xs">
              <span className="font-label text-label-sm text-light-on-surface-variant">{SELLER[k].label}:</span>
              <StatusBadge status={status[k].status} />
            </div>
          ))}
        </div>
      )}
      {listings?.length === 0 && (
        <p className="font-body text-body-md text-light-on-surface-variant">
          You haven&apos;t listed anything yet. To sell software or hardware, request access from the Vendor Console; for services, the Pines Console; for SI or engineering projects, the <Link to="/marketplace#my-listings" className="text-light-primary hover:underline">Partner Solutions</Link>.
        </p>
      )}
      {listings?.length > 0 && (
        <ShowMore items={listings} label="listings">{(visible) => (
          <ul className="divide-y divide-light-outline-variant">
            {visible.map((l) => (
              <li key={l.id} className="py-gutter-sm flex flex-wrap items-center justify-between gap-gutter-sm">
                <div className="min-w-0">
                  <p className="font-title text-title-md text-light-on-surface">{l.title}</p>
                  <p className="font-body text-body-sm text-light-on-surface-variant">{KIND_LABEL[l.kind]} · {TYPE_LABEL[l.itemType]} · {l.price}</p>
                </div>
                <span className={`font-mono text-label-sm ${l.hiddenByAdmin ? 'text-light-error' : l.active ? 'text-success' : 'text-light-on-surface-variant'}`}>
                  {l.hiddenByAdmin ? 'Hidden by Admin' : l.active ? 'Live' : 'Paused'}
                </span>
              </li>
            ))}
          </ul>
        )}</ShowMore>
      )}
    </section>
  );
}

const EMPTY = { beneficiary: '', upiId: '', accountNumber: '', ifsc: '', gstin: '' };

export function PaymentDetailsCard() {
  const { user } = useAuth();
  const toast = useToast();
  const location = useLocation();
  const [saved, setSaved] = useState(undefined);
  const [form, setForm] = useState(EMPTY);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    (async () => {
      try { const d = await getMyPayout(user.id); setSaved(d); setForm(d ? { ...EMPTY, ...d } : EMPTY); } catch (e) { setError(e.message); }
    })();
  }, [user.id]);
  useEffect(() => {
    if (location.hash === '#payment-details') setTimeout(() => document.getElementById('payment-details')?.scrollIntoView({ behavior: 'smooth' }), 300);
  }, [location.hash]);
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }));
  async function save(e) {
    e.preventDefault();
    setBusy(true); setError('');
    try {
      const d = await savePayout(form);
      setSaved(d); setForm({ ...EMPTY, ...d });
      toast('Payout details saved.');
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  const configured = saved && (saved.upiId || saved.accountNumber);
  return (
    <form id="payment-details" onSubmit={save} className="jt-section-card scroll-mt-24">
      <div className="flex flex-wrap items-start justify-between gap-gutter-md border-b border-light-outline-variant pb-gutter-sm">
        <div>
          <h2 className="font-title text-title-lg text-light-on-surface">Payout Details</h2>
          <p className="font-body text-body-sm text-light-on-surface-variant max-w-2xl">
            Customers pay Jaipur Technology, and Jaipur Technology pays you to this account once an order is fulfilled or a project is accepted. Customers never see these details.
          </p>
        </div>
        <span className={`px-gutter-sm py-0.5 rounded-full font-label text-label-sm ${configured ? 'bg-success/10 text-success' : 'bg-warning/10 text-warning'}`}>{configured ? 'Configured' : 'Not Configured'}</span>
      </div>
      <div className="grid grid-cols-1 md:grid-cols-2 gap-gutter-md">
        <Field label="Company / Beneficiary Name" htmlFor="pay-beneficiary"><input id="pay-beneficiary" maxLength={160} value={form.beneficiary} onChange={set('beneficiary')} className="jt-input" placeholder="Jaipur Industrial Automation Pvt Ltd" autoComplete="organization" /></Field>
        <Field label="Company UPI ID" htmlFor="pay-upi"><input id="pay-upi" maxLength={80} value={form.upiId} onChange={set('upiId')} className="jt-input" placeholder="jaipurtech@hdfcbank" autoComplete="off" /></Field>
        <Field label="Bank Account Number" htmlFor="pay-account"><input id="pay-account" inputMode="numeric" maxLength={30} value={form.accountNumber} onChange={set('accountNumber')} className="jt-input font-mono" placeholder="50200048192011" autoComplete="off" /></Field>
        <div className="grid grid-cols-2 gap-gutter-sm">
          <Field label="IFSC Code" htmlFor="pay-ifsc"><input id="pay-ifsc" maxLength={20} value={form.ifsc} onChange={set('ifsc')} className="jt-input font-mono uppercase" placeholder="HDFC0001245" autoComplete="off" /></Field>
          <Field label="GSTIN" htmlFor="pay-gstin"><input id="pay-gstin" maxLength={20} value={form.gstin} onChange={set('gstin')} className="jt-input font-mono uppercase" placeholder="08AABCJ1234F1Z5" autoComplete="off" /></Field>
        </div>
      </div>
      <FormError error={error} />
      <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
        <p className="font-body text-body-sm text-light-on-surface-variant">{saved?.updatedAt ? `Last saved ${formatDateTime(saved.updatedAt)}.` : 'Only you and the Jaipur Technology team can see these.'}</p>
        <button type="submit" disabled={busy} className="jt-btn-primary">{busy ? 'Saving…' : 'Save Payout Details'}</button>
      </div>
    </form>
  );
}
