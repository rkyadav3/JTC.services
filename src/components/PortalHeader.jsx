import { useEffect, useRef, useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import Icon from './Icon.jsx';
import { homeFor, useAuth } from '../lib/auth.jsx';
import { chatUnreadTotal } from '../lib/platform.js';
import { menuFor } from '../lib/menu.js';
import { CartButton } from '../lib/cart.jsx';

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
  const location = useLocation();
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
  const links = menuFor(user, unread);
  const here = (to) => to.split('?')[0] === location.pathname;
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
          {links.map((l, i) => l.head ? (
            <p key={`h-${l.head}`} className={`px-gutter-md pt-gutter-sm pb-0.5 font-mono text-[11px] uppercase tracking-wide text-light-outline ${i ? 'border-t border-light-outline-variant mt-gutter-xs' : ''}`}>{l.head}</p>
          ) : l.group ? (
            <MenuGroup key={`g-${l.group}`} group={l} here={here} onPick={() => setOpen(false)} />
          ) : (
            <MenuLink key={l.to} l={l} current={here(l.to)} onPick={() => setOpen(false)} />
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

// One menu entry; the page you are on is marked
function MenuLink({ l, current, onPick, inGroup = false }) {
  return (
    <Link to={l.to} role="menuitem" onClick={onPick} aria-current={current ? 'page' : undefined}
      className={`flex items-center gap-gutter-sm ${inGroup ? 'pl-gutter-xl' : 'px-gutter-md'} pr-gutter-md py-gutter-sm min-h-[44px] font-label text-label-md hover:bg-light-surface-container-low ${current ? 'bg-light-primary-container/15 text-light-primary' : 'text-light-on-surface'}`}>
      <Icon name={l.icon} className={`text-[18px] ${current ? 'text-light-primary' : 'text-light-on-surface-variant'}`} />{l.label}
      {current && <span className="sr-only"> (you are here)</span>}
    </Link>
  );
}

// A group of entries, such as Services (R28.2). It opens with a tap and starts open when you are on one of its pages.
function MenuGroup({ group, here, onPick }) {
  const inside = group.items.some((x) => here(x.to));
  const [open, setOpen] = useState(inside);
  return (
    <div role="group" aria-label={group.group}>
      <button type="button" role="menuitem" aria-expanded={open} onClick={() => setOpen((o) => !o)}
        className={`w-full flex items-center gap-gutter-sm px-gutter-md py-gutter-sm min-h-[44px] font-label text-label-md hover:bg-light-surface-container-low ${inside ? 'text-light-primary' : 'text-light-on-surface'}`}>
        <Icon name={group.icon} className={`text-[18px] ${inside ? 'text-light-primary' : 'text-light-on-surface-variant'}`} />
        <span className="flex-1 text-left">{group.group}</span>
        <Icon name={open ? 'expand_less' : 'expand_more'} className="text-[18px] text-light-on-surface-variant" />
      </button>
      {open && group.items.map((x) => <MenuLink key={x.to} l={x} current={here(x.to)} onPick={onPick} inGroup />)}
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
          <CartButton />
          <UserMenu />
        </div>
      </div>
    </header>
  );
}

export default function PortalHeader({ section, action }) {
  return <PortalHeaderBase section={section} action={action} />;
}

// A member the team has not approved yet (or turned down) sees why on every page (Rules R23.3)
export function ApprovalBanner() {
  const { user } = useAuth();
  const st = user?.access?.memberStatus;
  if (!st || st === 'approved' || !['customer', 'provider'].includes(user.role)) return null;
  return (
    <div role="status" className="rounded-lg border border-light-tertiary/40 bg-light-tertiary-container/30 p-gutter-md flex flex-wrap items-start justify-between gap-gutter-sm">
      <span className="flex items-start gap-gutter-sm">
        <Icon name={st === 'pending' ? 'hourglass_top' : 'block'} className="text-[22px] text-light-tertiary mt-0.5" />
        <span className="flex flex-col">
          <span className="font-title text-title-md text-light-on-surface">{st === 'pending' ? 'Waiting for approval by the Jaipur Technology team' : 'Not approved by the Jaipur Technology team'}</span>
          <span className="font-body text-body-sm text-light-on-surface-variant">
            {st === 'pending' ? 'Our team checks your work before you are shown to members and see offerings. Meanwhile, complete your profile and add your projects.'
              : (user.access.statusNote || 'Contact us if you think this is a mistake.')}
          </span>
        </span>
      </span>
      <Link to={st === 'pending' ? '/business' : '/contact'} className="jt-btn-secondary">{st === 'pending' ? 'Complete My Profile' : 'Contact Us'}</Link>
    </div>
  );
}

export function PageShell({ section, action, children }) {
  return (
    <div className="min-h-screen flex flex-col">
      <PortalHeader section={section} action={action} />
      <main className="flex-1 max-w-7xl w-full mx-auto px-gutter-md md:px-page-margin py-gutter-xl md:py-section flex flex-col gap-gutter-xl">
        <ApprovalBanner />
        {children}
      </main>
    </div>
  );
}
