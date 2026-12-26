import { Link } from 'react-router-dom';
import Icon from './Icon.jsx';

// Layout shared by Login, Create Account, Reset Password and Partner Login
export default function AuthShell({ topLink, children, wide = false }) {
  const w = wide ? 'max-w-2xl' : 'max-w-md';
  return (
    <div className="min-h-screen flex flex-col justify-between px-gutter-md py-gutter-xl">
      <div className={`${w} w-full mx-auto flex items-center justify-between animate-fade-in`}>
        <Link to="/" className="inline-flex items-center gap-gutter-sm text-light-on-surface hover:text-light-primary transition-colors duration-state-change">
          <img src="/logo.png" alt="Jaipur Technology logo" className="w-8 h-8 rounded-sm object-cover shrink-0" />
          <span className="font-title text-title-md">Jaipur Technology</span>
        </Link>
        {topLink}
      </div>
      <main className={`${w} w-full mx-auto my-gutter-xl bg-light-surface-container-lowest rounded-lg p-gutter-lg sm:p-gutter-xl soft-card-shadow animate-fade-up flex flex-col gap-gutter-lg`}>
        {children}
      </main>
      <div className={`${w} w-full mx-auto text-center animate-fade-in`}>
        <Link to="/" className="inline-flex items-center gap-gutter-xs font-label text-label-sm text-light-on-surface-variant hover:text-light-on-surface transition-colors duration-state-change">
          <Icon name="arrow_back" className="text-[16px]" />
          <span>Return to Jaipur Technology Portal</span>
        </Link>
      </div>
    </div>
  );
}

export function AuthHeading({ eyebrow, title, children }) {
  return (
    <div className="flex flex-col gap-gutter-xs">
      {eyebrow}
      <h1 className="font-headline text-headline-lg text-light-on-surface">{title}</h1>
      <p className="font-body text-body-md text-light-on-surface-variant text-pretty">{children}</p>
    </div>
  );
}
