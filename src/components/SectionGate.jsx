import { Link } from 'react-router-dom';
import Icon from './Icon.jsx';
import { PageShell } from './PortalHeader.jsx';
import { useAuth } from '../lib/auth.jsx';
import { canOpen } from '../lib/offerings.js';

const NAME = { grow: 'Grow', run: 'Run', visibility: 'Visibility', finance: 'Finance' };

// Grow, Run, Visibility and Finance show only to the types of business the Superadmin picked (Rules R17.4).
// The database holds the same rule, so this screen only explains it.
export default function SectionGate({ pillar, children }) {
  const { user } = useAuth();
  if (canOpen(user, pillar)) return children;
  return (
    <PageShell section={NAME[pillar]}>
      <section className="jt-section-card items-start">
        <Icon name="lock" className="text-[32px] text-light-primary" />
        <h1 className="font-headline text-headline-md text-light-on-surface">{NAME[pillar]} is not part of your account</h1>
        <p className="font-body text-body-md text-light-on-surface-variant max-w-xl">Jaipur Technology opens each section to the businesses it suits. If you need something from {NAME[pillar]}, message us and we will help.</p>
        <div className="flex flex-wrap gap-gutter-sm">
          <Link to="/dashboard" className="jt-btn-primary">Go to My Dashboard</Link>
          <Link to="/support" className="jt-btn-secondary">Message Jaipur Technology</Link>
        </div>
      </section>
    </PageShell>
  );
}
