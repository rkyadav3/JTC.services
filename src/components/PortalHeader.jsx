import { useEffect, useRef, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import Icon from './Icon.jsx';
import { homeFor, useAuth } from '../lib/auth.jsx';
import { chatUnreadTotal, isTeam } from '../lib/platform.js';

// Unread chats for the header badge (team: chats waiting for a reply)
function useUnread(user) {
  const [n, setN] = useState(0);
  useEffect(() => {
    if (!user) return undefined;
    let alive = true;
    const load = () => chatUnreadTotal().then((v) => alive && setN(v || 0)).catch(() => {});
    load();
    const t = setInterval(() => { if (!document.hidden) load(); }, 30000);
    return () => { alive = false; clearInterval(t); };
  }, [user]);
  return n;
}

export function UserMenu() {
  const { user, logout } = useAuth();
  const [open, setOpen] = useState(false);
  const ref = useRef(null);
  const navigate = useNavigate();
  const unread = useUnread(user);
  useEffect(() => {
    const onDoc = (e) => { if (ref.current && !ref.current.contains(e.target)) setOpen(false); };
    document.addEventListener('mousedown', onDoc);
    return () => document.removeEventListener('mousedown', onDoc);
  }, []);
  if (!user) {
    return (
      <Link to="/login" className="jt-btn-secondary rounded-full">
        <Icon name="login" />
        <span>Sign In</span>
      </Link>
    );
  }
  const initials = user.name.split(' ').map((p) => p[0]).slice(0, 2).join('').toUpperCase();
  const label = user.role === 'partner' ? `${user.bank?.shortName || 'Bank'} Desk` : user.role === 'superadmin' ? 'Admin Console' : user.role === 'staff' ? 'JT Team' : user.name;
  const msgs = { to: '/messages', icon: 'forum', label: unread ? `Messages (${unread})` : 'Messages' };
  const meet = { to: '/meetings', icon: 'videocam', label: 'Meetings' };
  const byRole = {
    customer: [
      { to: '/dashboard', icon: 'space_dashboard', label: 'My Dashboard' },
      { to: '/home', icon: 'apps', label: 'Grow, Run, Visibility, Finance' },
      { to: '/problems', icon: 'report', label: 'Problems & Solutions' },
      { to: '/deals', icon: 'handshake', label: 'Deals' },
      { to: '/engineers', icon: 'engineering', label: 'Request an Engineer' },
      { to: '/tools', icon: 'construction', label: 'Free Business Tools' },
      { to: '/offerings-list', icon: 'list', label: 'All Offerings' },
      { to: '/pricing', icon: 'sell', label: 'Price List' },
      { to: '/my-requests', icon: 'assignment', label: 'My Requests' },
      { to: '/business', icon: 'business', label: 'Business Profile' },
      { to: '/businesses', icon: 'hub', label: 'The JTC Group' },
      msgs, meet, { to: '/support', icon: 'support_agent', label: 'Support' },
      { to: '/marketplace', icon: 'storefront', label: 'Marketplace' },
      { to: '/vendor', icon: 'how_to_reg', label: 'Become a Provider' },
    ],
    provider: [
      { to: '/dashboard', icon: 'space_dashboard', label: 'Provider Dashboard' },
      { to: '/tools', icon: 'construction', label: 'Free Business Tools' },
      { to: '/offerings-list', icon: 'list', label: 'All Offerings' },
      { to: '/pricing', icon: 'sell', label: 'Price List' },
      { to: '/quotes', icon: 'request_quote', label: 'Quote Requests' },
      { to: '/deals', icon: 'handshake', label: 'Deals' },
      { to: '/resell', icon: 'sell', label: 'Resell JTC Products' },
      { to: '/home', icon: 'apps', label: 'Grow, Run, Visibility, Finance' },
      { to: '/problems', icon: 'report', label: 'Problems & Solutions' },
      { to: '/engineers', icon: 'engineering', label: 'Request an Engineer' },
      { to: '/my-requests', icon: 'shopping_bag', label: 'My Purchases & Requests' },
      { to: '/business', icon: 'business', label: 'Business Profile' },
      { to: '/businesses', icon: 'hub', label: 'The JTC Group' },
      msgs, meet, { to: '/support', icon: 'support_agent', label: 'Support' },
      { to: '/vendor', icon: 'inventory_2', label: 'Vendor Console' },
      { to: '/pines', icon: 'engineering', label: 'Pines Console' },
      { to: '/marketplace', icon: 'storefront', label: 'Marketplace' },
    ],
    partner: [
      { to: '/partner', icon: 'account_balance', label: 'Partner Portal' },
      msgs, meet, { to: '/support', icon: 'support_agent', label: 'Support' },
    ],
    team: [
      { to: '/admin', icon: 'admin_panel_settings', label: 'Operations Center' },
      { to: '/home', icon: 'apps', label: 'Portal Home' },
      { to: '/offerings-list', icon: 'list', label: 'All Offerings' },
      { to: '/pricing', icon: 'sell', label: 'Price List (MRP)' },
      msgs, meet, { to: '/marketplace', icon: 'storefront', label: 'Marketplace' },
      { to: '/pines', icon: 'engineering', label: 'Jaipur Technology Listings' },
      { to: '/businesses', icon: 'hub', label: 'The JTC Group' },
    ],
  };
  const adv = user.access?.advanced && ['customer', 'provider'].includes(user.role) ? [{ to: '/advanced', icon: 'workspace_premium', label: 'Advanced (for you)' }] : [];
  const links = [...adv, ...(byRole[isTeam(user) ? 'team' : user.role] || []), { to: '/profile', icon: 'manage_accounts', label: 'Profile & Settings' }];
  return (
    <div className="relative" ref={ref}>
      <button type="button" onClick={() => setOpen((o) => !o)} aria-expanded={open} aria-haspopup="menu"
        className="inline-flex items-center gap-gutter-sm pl-1 pr-gutter-sm py-1 min-h-[40px] rounded-full bg-light-surface-container-low hover:bg-light-surface-container transition-colors duration-state-change">
        <span className="relative w-8 h-8 rounded-full bg-light-primary text-light-on-primary font-label text-label-md flex items-center justify-center">
          {initials}
          {unread > 0 && <span aria-label={`${unread} unread`} className="absolute -top-1 -right-1 min-w-[18px] h-[18px] px-1 rounded-full bg-light-tertiary text-light-on-tertiary font-mono text-[10px] leading-[18px] text-center">{unread > 99 ? '99+' : unread}</span>}
        </span>
        <span className="hidden md:inline font-label text-label-md text-light-on-surface max-w-[160px] truncate">{label}</span>
        <Icon name="expand_more" className="text-[18px] text-light-on-surface-variant" />
      </button>
      {open && (
        <div role="menu" className="absolute right-0 mt-gutter-sm w-64 max-h-[calc(100vh-90px)] overflow-y-auto bg-light-surface-container-lowest rounded-md soft-card-shadow border border-light-outline-variant py-gutter-xs z-30 animate-fade-up">
          <div className="px-gutter-md py-gutter-sm border-b border-light-outline-variant">
            <p className="font-label text-label-lg text-light-on-surface truncate">{user.name}</p>
            <p className="font-body text-body-sm text-light-on-surface-variant truncate">{user.email}</p>
          </div>
          {links.map((l) => (
            <Link key={l.to} to={l.to} role="menuitem" onClick={() => setOpen(false)}
              className="flex items-center gap-gutter-sm px-gutter-md py-gutter-sm font-label text-label-md text-light-on-surface hover:bg-light-surface-container-low">
              <Icon name={l.icon} className="text-[18px] text-light-on-surface-variant" />{l.label}
            </Link>
          ))}
          <button type="button" role="menuitem" onClick={async () => { setOpen(false); navigate('/'); await logout(); }}
            className="w-full flex items-center gap-gutter-sm px-gutter-md py-gutter-sm font-label text-label-md text-light-primary hover:bg-light-surface-container-low">
            <Icon name="logout" className="text-[18px]" />Log Out
          </button>
        </div>
      )}
    </div>
  );
}

// Sticky header used on every inner page: back button, brand + section, then actions
// Back opens the page the person came from. Opened straight from a link, it goes to their own start page.
export function PortalHeaderBase({ back, section, action }) {
  const navigate = useNavigate();
  const { user } = useAuth();
  const goBack = () => {
    if ((window.history.state?.idx ?? 0) > 0) navigate(-1);
    else navigate(back?.to || homeFor(user), { replace: true });
  };
  return (
    <header className="bg-light-surface-container-lowest border-b border-light-outline-variant sticky top-0 z-20">
      <div className="max-w-7xl mx-auto px-gutter-md md:px-page-margin h-[68px] flex items-center justify-between gap-gutter-md">
        <div className="flex items-center gap-gutter-md min-w-0">
          <button type="button" onClick={goBack} aria-label="Back" className="jt-btn-secondary shrink-0 px-gutter-sm sm:px-gutter-md">
            <Icon name="arrow_back" />
            <span className="hidden sm:inline">Back</span>
          </button>
          <div className="hidden sm:flex items-center gap-gutter-sm min-w-0">
            <img src="/logo.png" alt="Jaipur Technology logo" className="w-7 h-7 rounded-sm object-cover shrink-0" />
            <span className="font-label text-label-md text-light-on-surface-variant truncate">Jaipur Technology{section ? ` · ${section}` : ''}</span>
          </div>
        </div>
        <div className="flex items-center gap-gutter-sm shrink-0">
          {action}
          <UserMenu />
        </div>
      </div>
    </header>
  );
}

export default function PortalHeader({ section, action }) {
  return <PortalHeaderBase section={section} action={action} />;
}

export function PageShell({ section, action, children }) {
  return (
    <div className="min-h-screen flex flex-col">
      <PortalHeader section={section} action={action} />
      <main className="flex-1 max-w-7xl w-full mx-auto px-gutter-md md:px-page-margin py-gutter-xl md:py-section flex flex-col gap-gutter-xl">
        {children}
      </main>
    </div>
  );
}
