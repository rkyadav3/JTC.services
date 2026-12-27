// Header and footer of the public pages: the main page and Contact Us (v0.12, Rules R24.6).
// The tabs are the same on every public page and scroll sideways on a phone.
import { Link, NavLink } from 'react-router-dom';
import Icon from './Icon.jsx';
import { UserMenu } from './PortalHeader.jsx';
import { homeFor, useAuth } from '../lib/auth.jsx';

// Learner and Industrial Startups are hidden for now (v0.12); their pages still open at /learners and /startups.
export const PUBLIC_TABS = [
  ['/#benefits', 'What members get'],
  ['/#growth', 'How members grow'],
  ['/#members', 'Who we work with'],
  ['/contact', 'Contact Us / Enquiry'],
];

function Tab({ to, label }) {
  const cls = 'whitespace-nowrap hover:text-light-primary transition-colors duration-state-change';
  if (to.startsWith('/#')) return <a href={to} className={cls}>{label}</a>;
  return <NavLink to={to} className={({ isActive }) => `${cls} ${isActive ? 'text-light-primary' : ''}`}>{label}</NavLink>;
}

export function PublicHeader() {
  const { user } = useAuth();
  return (
    <header className="sticky top-0 z-30 bg-light-surface/90 backdrop-blur border-b border-light-outline-variant">
      <div className="max-w-7xl mx-auto px-gutter-md md:px-page-margin h-[68px] flex items-center justify-between gap-gutter-md">
        <Link to="/" className="flex items-center gap-gutter-sm min-w-0">
          <img src="/logo.png" alt="" className="w-9 h-9 rounded-sm object-cover" />
          <span className="font-title text-title-md truncate">Jaipur Technology</span>
        </Link>
        <nav aria-label="Main" className="hidden lg:flex items-center gap-gutter-lg font-label text-label-md text-light-on-surface-variant">
          {PUBLIC_TABS.map(([to, l]) => <Tab key={to} to={to} label={l} />)}
        </nav>
        <div className="flex items-center gap-gutter-sm shrink-0">
          {user ? <><Link to={homeFor(user)} className="jt-btn-primary hidden sm:inline-flex">Open the Portal</Link><UserMenu /></>
            : <><Link to="/login" className="jt-btn-secondary">Sign In</Link><Link to="/signup" className="jt-btn-primary hidden sm:inline-flex">Register</Link></>}
        </div>
      </div>
      <nav aria-label="Main (small screens)" className="lg:hidden border-t border-light-outline-variant overflow-x-auto">
        <div className="flex gap-gutter-lg px-gutter-md py-gutter-xs font-label text-label-md text-light-on-surface-variant">
          {PUBLIC_TABS.map(([to, l]) => <Tab key={to} to={to} label={l} />)}
        </div>
      </nav>
    </header>
  );
}

export function PublicFooter() {
  return (
    <footer className="border-t border-light-outline-variant">
      <div className="max-w-7xl mx-auto px-gutter-md md:px-page-margin py-gutter-xl flex flex-wrap items-center justify-between gap-gutter-sm font-body text-body-sm text-light-on-surface-variant">
        <span>© {new Date().getFullYear()} Jaipur Technology, Jaipur, Rajasthan</span>
        <span className="flex flex-wrap gap-gutter-md">
          <Link to="/contact" className="hover:text-light-primary">Contact Us</Link>
          <Link to="/signup" className="hover:text-light-primary">Register</Link>
          <Link to="/partner/login" className="hover:text-light-primary">Bank partner sign-in</Link>
          <Link to="/login" className="hover:text-light-primary">Sign in</Link>
        </span>
      </div>
    </footer>
  );
}

export function PublicShell({ children }) {
  return (
    <div className="min-h-screen flex flex-col bg-light-surface text-light-on-surface">
      <PublicHeader />
      <main className="flex-1">{children}</main>
      <PublicFooter />
    </div>
  );
}

// A small call to action used at the end of the public pages
export function JoinStrip({ title, text, to = '/signup', label = 'Register', icon = 'arrow_forward' }) {
  return (
    <section className="relative overflow-hidden bg-light-inverse-surface text-light-inverse-on-surface">
      <div className="relative max-w-7xl mx-auto px-gutter-md md:px-page-margin py-section md:py-24 flex flex-col md:flex-row md:items-center justify-between gap-gutter-lg">
        <div className="flex flex-col gap-gutter-sm max-w-2xl">
          <h2 className="font-headline text-headline-md md:text-headline-lg">{title}</h2>
          <p className="font-body text-body-lg opacity-80">{text}</p>
        </div>
        <div className="flex flex-wrap gap-gutter-sm shrink-0">
          <Link to={to} className="jt-btn-primary text-label-lg px-gutter-xl min-h-[48px]">{label}<Icon name={icon} /></Link>
          <Link to="/contact" className="jt-btn-secondary min-h-[48px]">Contact Us</Link>
        </div>
      </div>
    </section>
  );
}
