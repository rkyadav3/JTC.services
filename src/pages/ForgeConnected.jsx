// /services/connected — where Tallyforge sends the member back after they approve or cancel (Rules R29.2).
// The one-time code goes straight to the portal's server, which finishes the connection; then the member's page opens.
import { useEffect, useRef, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { PageShell } from '../components/PortalHeader.jsx';
import { useToast } from '../components/Toast.jsx';
import { forgeFinish } from '../lib/forge.js';

export default function ForgeConnected() {
  const [params] = useSearchParams();
  const navigate = useNavigate();
  const toast = useToast();
  const [error, setError] = useState('');
  const once = useRef(false);
  useEffect(() => {
    if (once.current) return; once.current = true;
    const state = params.get('state'); const code = params.get('code'); const err = params.get('error');
    // Take the code out of the address bar and history at once
    window.history.replaceState(null, '', '/services/connected');
    forgeFinish({ state, code, error: err || undefined })
      .then((r) => { toast(r.status === 'connected' ? 'Tallyforge is connected.' : 'The approval was cancelled. Nothing was connected.'); navigate(`/my/${r.memberOfferingId}`, { replace: true }); })
      .catch((e) => setError(e.message));
  }, []); // eslint-disable-line react-hooks/exhaustive-deps
  return (
    <PageShell section="Tallyforge">
      {!error ? <p className="font-body text-body-md text-light-on-surface-variant">Finishing the connection…</p> : (
        <section className="jt-section-card items-start">
          <Icon name="link_off" className="text-[34px] text-warning" />
          <h1 className="font-headline text-headline-md text-light-on-surface">The connection wasn’t finished</h1>
          <p className="font-body text-body-md text-light-on-surface-variant">{error}</p>
          <Link to="/dashboard" className="jt-btn-primary">Go to My Dashboard</Link>
        </section>
      )}
    </PageShell>
  );
}
