// / : the public main page (v0.12, Rules R24.6). It does not call Jaipur Technology a "technology infrastructure provider";
// visitors should feel it from what members get and how they grow. Tabs: What members get, How members grow,
// Who we work with, Contact Us / Enquiry (Learner and Industrial Startups are hidden, their pages still exist).
// Every piece of text can be changed by the Superadmin with the pen. Numbers come from the live database only.
import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { JoinStrip, PublicFooter, PublicHeader } from '../components/PublicShell.jsx';
import { homeFor, useAuth } from '../lib/auth.jsx';
import { ecosystemStats } from '../lib/b2b.js';
import { E, PageContentProvider } from '../lib/pageContent.jsx';
import EditPen from '../components/EditPen.jsx';

const reduced = () => typeof window !== 'undefined' && window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;

// Adds jt-in once the block scrolls into view, which starts its CSS animations
function useInView(threshold = 0.25) {
  const ref = useRef(null);
  const [inView, setInView] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el || inView) return undefined;
    if (!('IntersectionObserver' in window)) { setInView(true); return undefined; }
    const io = new IntersectionObserver(([e]) => { if (e.isIntersecting) { setInView(true); io.disconnect(); } }, { threshold });
    io.observe(el);
    return () => io.disconnect();
  }, [inView, threshold]);
  return [ref, inView];
}

function CountUp({ to, suffix = '', run }) {
  const [n, setN] = useState(0);
  useEffect(() => {
    if (!run) return undefined;
    if (reduced()) { setN(to); return undefined; }
    let raf; const start = performance.now(); const dur = 1400;
    const step = (t) => { const k = Math.min(1, (t - start) / dur); setN(Math.round(to * (1 - (1 - k) ** 3))); if (k < 1) raf = requestAnimationFrame(step); };
    raf = requestAnimationFrame(step);
    return () => cancelAnimationFrame(raf);
  }, [to, run]);
  return <>{n.toLocaleString('en-IN')}{suffix}</>;
}

function Section({ id, eyebrow, title, text, children, className = '' }) {
  const [ref, inView] = useInView(0.15);
  return (
    <section id={id} ref={ref} className={`${inView ? "jt-in " : ""}scroll-mt-[68px] py-section md:py-24 ${className}`}>
      <div className="max-w-7xl mx-auto px-gutter-md md:px-page-margin flex flex-col gap-gutter-xl">
        <div className="jt-reveal flex flex-col gap-gutter-sm max-w-3xl">
          {eyebrow && <span className="font-label text-label-sm tracking-[0.12em] text-light-primary">{eyebrow}</span>}
          <h2 className="font-headline text-headline-md md:text-headline-lg text-light-on-surface">{title}</h2>
          {text && <p className="font-body text-body-lg text-light-on-surface-variant">{text}</p>}
        </div>
        {typeof children === 'function' ? children(inView) : children}
      </div>
    </section>
  );
}

// ───────── Jaipur Technology at the centre, everyone it works with around it ─────────

const NODES = [
  ['Engineers', 'solo & agencies'], ['Integrators', 'SIs & system houses'], ['Hardware', 'makers & OEMs'],
  ['Service', 'repair partners'], ['Finance', 'banks & lenders'], ['Industry', 'plants & companies'],
];

function EcosystemGraphic() {
  const C = 260; const R = 185;
  const pts = NODES.map((_, i) => { const a = (-90 + i * 60) * (Math.PI / 180); return [C + R * Math.cos(a), C + R * Math.sin(a)]; });
  return (
    <svg viewBox="0 0 520 520" role="img" aria-labelledby="eco-t" className="w-full max-w-[520px] mx-auto">
      <title id="eco-t">Jaipur Technology at the centre, connected to engineers, integrators, hardware makers, service partners, finance and industry</title>
      <defs>
        <radialGradient id="eco-hub" cx="50%" cy="40%" r="60%"><stop offset="0%" stopColor="#B91C1C" /><stop offset="100%" stopColor="#93000B" /></radialGradient>
        <radialGradient id="eco-glow" cx="50%" cy="50%" r="50%"><stop offset="0%" stopColor="#93000B" stopOpacity="0.12" /><stop offset="100%" stopColor="#93000B" stopOpacity="0" /></radialGradient>
      </defs>
      <circle cx={C} cy={C} r="250" fill="url(#eco-glow)" />
      <circle cx={C} cy={C} r={R} fill="none" stroke="#E4BEB9" strokeDasharray="2 8" />
      <circle cx={C} cy={C} r={R - 70} fill="none" stroke="#FFE2DE" />
      <g className="jt-orbit">
        {pts.map(([x, y], i) => {
          const [nx, ny] = pts[(i + 1) % pts.length];
          return <line key={`r${i}`} x1={x} y1={y} x2={nx} y2={ny} stroke="#F1D3D0" strokeWidth="1.5" />;
        })}
        {pts.map(([x, y], i) => (
          <g key={i}>
            <line x1={C} y1={C} x2={x} y2={y} stroke="#F1D3D0" strokeWidth="2" />
            <line x1={C} y1={C} x2={x} y2={y} stroke={i % 2 ? '#006A61' : '#93000B'} strokeWidth="2.5" strokeLinecap="round" className="jt-flow" style={{ animationDelay: `${i * -0.27}s`, animationDirection: i % 2 ? 'reverse' : 'normal' }} />
          </g>
        ))}
        {pts.map(([x, y], i) => (
          <g key={`n${i}`} className="jt-orbit-rev">
            <circle cx={x} cy={y} r="44" fill="#FFFFFF" stroke="#E4BEB9" />
            <circle cx={x} cy={y} r="44" fill="none" stroke={i % 2 ? '#006A61' : '#93000B'} strokeOpacity="0.35" className="jt-ring" style={{ animationDelay: `${i * 0.45}s` }} />
            <text x={x} y={y - 2} textAnchor="middle" className="font-label" fontSize="12.5" fontWeight="600" fill="#271816">{NODES[i][0]}</text>
            <text x={x} y={y + 14} textAnchor="middle" className="font-body" fontSize="10" fill="#5B403D">{NODES[i][1]}</text>
          </g>
        ))}
      </g>
      <circle cx={C} cy={C} r="66" fill="#93000B" opacity="0.25" className="jt-ring" />
      <circle cx={C} cy={C} r="66" fill="#93000B" opacity="0.18" className="jt-ring" style={{ animationDelay: '1.4s' }} />
      <circle cx={C} cy={C} r="66" fill="url(#eco-hub)" />
      <text x={C} y={C - 4} textAnchor="middle" fontSize="26" fontWeight="800" fill="#FFFFFF" className="font-display">JTC</text>
      <text x={C} y={C + 18} textAnchor="middle" fontSize="10.5" fill="#FFCDC7" className="font-label">Jaipur Technology</text>
    </svg>
  );
}

// ───────── Live numbers (only the ones that are not zero) ─────────

function LiveNumbers() {
  const [s, setS] = useState(null);
  const [ref, inView] = useInView(0.3);
  useEffect(() => { ecosystemStats().then(setS).catch(() => setS(null)); }, []);
  const items = s ? [
    [s.businesses, '', 'members'], [s.partners, '', 'partners and banks'], [s.dealsDone, '', 'projects delivered'],
    [s.medianGrowthPct, '%', 'median growth of members who share their numbers'], [s.growingMembers, '', 'members growing since they joined'],
    [s.qualityChecks, '', 'quality checks passed'], [s.engineerVisits, '', 'engineer visits'],
    [s.problemsSolved, '', 'problems solved'],
  ].filter(([v]) => Number(v) > 0) : [];
  if (items.length < 2) return <div ref={ref} />;
  return (
    <div ref={ref} className={`${inView ? 'jt-in ' : ''}max-w-7xl mx-auto px-gutter-md md:px-page-margin`}>
      <dl className="jt-reveal grid grid-cols-2 md:grid-cols-4 gap-px rounded-lg overflow-hidden bg-light-outline-variant soft-card-shadow">
        {items.slice(0, 4).map(([v, suf, label]) => (
          <div key={label} className="bg-light-surface-container-lowest p-gutter-lg flex flex-col gap-1">
            <dd className="font-display text-headline-lg text-light-primary tabular-nums"><CountUp to={Number(v)} suffix={suf} run={inView} /></dd>
            <dt className="font-label text-label-md text-light-on-surface-variant">{label}</dt>
          </div>
        ))}
      </dl>
    </div>
  );
}

// ───────── How we deliver ─────────

const STEPS = [
  ['person_add', 'Join and make your profile', 'Your role, what you serve and the work you have done.'],
  ['construction', 'Get your business tools', 'ERP, CRM, inventory and more, free or at a minimal cost.'],
  ['work', 'Work comes to you', 'Projects matched to the machines and companies you know.'],
  ['verified', 'Delivered with a check', 'Papers signed and an engineer check on every job.'],
  ['payments', 'Paid on time', 'Through Jaipur Technology, with every record kept.'],
  ['trending_up', 'Grow with the group', 'Your growth shows on your profile.'],
];

function FlowSteps({ run }) {
  const [at, setAt] = useState(-1);
  useEffect(() => {
    if (!run) return undefined;
    if (reduced()) { setAt(STEPS.length - 1); return undefined; }
    let i = -1;
    const t = setInterval(() => { i = i >= STEPS.length + 1 ? 0 : i + 1; setAt(Math.min(i, STEPS.length - 1)); }, 1100);
    return () => clearInterval(t);
  }, [run]);
  return (
    <ol className="jt-reveal relative grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-6 gap-gutter-md">
      <div aria-hidden="true" className="hidden lg:block absolute left-[8%] right-[8%] top-7 h-1 rounded-full bg-light-surface-container overflow-hidden">
        <div className="h-full bg-light-primary transition-[width] duration-700 ease-out" style={{ width: `${Math.max(0, at) * 20}%` }} />
      </div>
      {STEPS.map(([icon, title, text], i) => {
        const on = i <= at;
        return (
          <li key={title} className="relative flex lg:flex-col items-start lg:items-center gap-gutter-md lg:text-center">
            <span className={`relative z-10 w-14 h-14 shrink-0 rounded-full flex items-center justify-center transition-all duration-500 ${on ? 'bg-light-primary text-light-on-primary scale-105 shadow-lg' : 'bg-light-surface-container-lowest text-light-on-surface-variant border border-light-outline-variant'}`}>
              <Icon name={icon} className="text-[24px]" />
            </span>
            <span className="flex flex-col gap-1">
              <span className={`font-title text-title-md transition-colors duration-500 ${on ? 'text-light-on-surface' : 'text-light-on-surface-variant'}`}>{title}</span>
              <span className="font-body text-body-sm text-light-on-surface-variant">{text}</span>
            </span>
          </li>
        );
      })}
    </ol>
  );
}

// ───────── Quality ─────────

const CHECKS = ['Matches the agreed specification', 'Inspected or tested by a qualified engineer', 'Papers signed on both sides', 'Hand-over confirmed by you'];

function QualityGraphic() {
  const r = 70; const len = 2 * Math.PI * r;
  return (
    <div className="jt-reveal jt-card p-gutter-lg grid sm:grid-cols-[auto_1fr] gap-gutter-lg items-center">
      <svg viewBox="0 0 180 180" className="w-40 h-40 mx-auto" role="img" aria-labelledby="qg-t">
        <title id="qg-t">Every item is checked before hand-over</title>
        <circle cx="90" cy="90" r={r} fill="none" stroke="#FFE9E6" strokeWidth="14" />
        <circle cx="90" cy="90" r={r} fill="none" stroke="#15803D" strokeWidth="14" strokeLinecap="round" transform="rotate(-90 90 90)" className="jt-gauge" style={{ '--len': len, '--to': 0 }} />
        <text x="90" y="88" textAnchor="middle" fontSize="30" fontWeight="800" fill="#15803D" className="font-display">100%</text>
        <text x="90" y="110" textAnchor="middle" fontSize="11" fill="#5B403D" className="font-label">checked</text>
      </svg>
      <ul className="flex flex-col gap-gutter-sm">
        {CHECKS.map((c, i) => (
          <li key={c} className="flex items-center gap-gutter-sm font-body text-body-md text-light-on-surface">
            <svg viewBox="0 0 24 24" className="w-6 h-6 shrink-0" aria-hidden="true">
              <circle cx="12" cy="12" r="11" fill="#15803D" className="jt-tick" style={{ animationDelay: `${600 + i * 350}ms` }} />
              <path d="M7 12.5l3.2 3.2L17 9" fill="none" stroke="#FFFFFF" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" className="jt-tick" style={{ animationDelay: `${700 + i * 350}ms` }} />
            </svg>
            {c}
          </li>
        ))}
      </ul>
    </div>
  );
}

// ───────── What members get ─────────

const BENEFITS = [
  ['tools', 'construction', 'Business software, free or at a minimal cost', 'ERP, CRM, inventory, HR, email automation and more: the everyday systems a business runs on, set up for you.'],
  ['work', 'work', 'Work that fits what you know', 'Projects and quote requests come to the members who have already worked on that machine or for that kind of company.'],
  ['engineers', 'engineering', 'Engineers when you need them', 'Qualified engineers to inspect, install, repair, commission and train.'],
  ['quality', 'fact_check', 'Papers and a check on every job', 'Every job is written down, signed and checked by an engineer before hand-over.'],
  ['finance', 'account_balance', 'Finance and insurance', 'Loans, leasing and insurance through partner banks, NBFCs and insurers.'],
  ['profile', 'badge', 'A profile that shows your work', 'Your role, your projects and your growth, seen by the members who matter to you.'],
];

function LandingPage() {
  const { user } = useAuth();
  const [heroRef, heroIn] = useInView(0.1);
  const join = user ? { to: homeFor(user), label: 'Open the Portal' } : { to: '/signup', label: 'Register' };
  return (
    <div className="min-h-screen bg-light-surface text-light-on-surface">
      <PublicHeader />
      <main>
        <section ref={heroRef} className={`${heroIn ? 'jt-in ' : ''}relative overflow-hidden`}>
          <div aria-hidden="true" className="absolute -top-40 -right-40 w-[560px] h-[560px] rounded-full bg-light-surface-container blur-3xl opacity-70" />
          <div className="relative max-w-7xl mx-auto px-gutter-md md:px-page-margin py-section md:py-24 grid lg:grid-cols-2 gap-gutter-xl items-center">
            <div className="jt-reveal flex flex-col gap-gutter-lg">
              <span className="self-start inline-flex items-center gap-gutter-xs rounded-full bg-light-surface-container-low px-gutter-md py-1 font-label text-label-sm text-light-primary">
                <span className="w-2 h-2 rounded-full bg-success animate-pulse" /><E k="hero.badge" label="Top badge" d="The Jaipur Technology group" />
              </span>
              <h1 className="font-display text-display-lg-mobile md:text-display-lg text-light-on-surface">
                <E k="hero.title" label="Main heading" d="Grow your business" /> <span className="text-light-primary"><E k="hero.title2" label="Main heading, coloured part" d="with partners who grow with you." /></span>
              </h1>
              <p className="font-body text-body-lg text-light-on-surface-variant max-w-xl">
                <E k="hero.text" label="Text under the heading" d="Engineers, service partners, suppliers and companies get their business tools, their projects and their support through Jaipur Technology, and grow together." />
              </p>
              <div className="flex flex-wrap gap-gutter-sm">
                <Link to={join.to} className="jt-btn-primary text-label-lg px-gutter-xl min-h-[48px]">{join.label}<Icon name="arrow_forward" /></Link>
                <Link to="/contact" className="jt-btn-secondary min-h-[48px]">Send an Enquiry</Link>
              </div>
              <ul className="flex flex-wrap gap-x-gutter-lg gap-y-gutter-xs font-label text-label-md text-light-on-surface-variant">
                {['Business tools at little or no cost', 'Work matched to your experience', 'Engineer-checked delivery'].map((t) => (
                  <li key={t} className="inline-flex items-center gap-1"><Icon name="check_circle" className="text-[18px] text-success" />{t}</li>
                ))}
              </ul>
            </div>
            <div className="jt-reveal" style={{ transitionDelay: '150ms' }}><EcosystemGraphic /></div>
          </div>
        </section>

        <LiveNumbers />

        <Section id="benefits" eyebrow={<E k="benefits.eyebrow" label="What members get: small heading" d="WHAT MEMBERS GET" />} title={<E k="benefits.title" label="What members get: heading" d="Everything a growing business needs, in one place" />}
          text={<E k="benefits.text" label="What members get: text" d="When you join, you get the systems to run your business and a steady way to win work, from the first day." />}>
          <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-gutter-md">
            {BENEFITS.map(([k, icon, title, text], i) => (
              <article key={k} className="jt-reveal jt-card p-gutter-lg flex flex-col gap-gutter-sm" style={{ transitionDelay: `${i * 60}ms` }}>
                <span className="w-11 h-11 rounded-lg bg-light-surface-container-low flex items-center justify-center"><Icon name={icon} className="text-[24px] text-light-primary" /></span>
                <h3 className="font-title text-title-lg"><E k={`benefits.${k}.title`} label={`${title}: heading`} d={title} /></h3>
                <p className="font-body text-body-md text-light-on-surface-variant"><E k={`benefits.${k}.text`} label={`${title}: text`} d={text} /></p>
              </article>
            ))}
          </div>
        </Section>

        <Section id="growth" className="bg-light-surface-container-lowest" eyebrow={<E k="growth.eyebrow" label="How members grow: small heading" d="HOW MEMBERS GROW" />} title={<E k="growth.title" label="How members grow: heading" d="Each member makes the others stronger" />}
          text={<E k="growth.text" label="How members grow: text" d="Members use the tools, take on the work that fits them and support each other at fair prices. Their growth is recorded month by month on their profile." />}>
          {(inView) => <FlowSteps run={inView} />}
        </Section>

        <Section id="quality" eyebrow={<E k="quality.eyebrow" label="Quality: small heading" d="QUALITY" />} title={<E k="quality.title" label="Quality: heading" d="Nothing reaches you without a check" />}
          text={<E k="quality.text" label="Quality: text" d="Jaipur Technology has its own qualified engineers and technical experts. They check the work before hand-over, and if your plant needs an engineer on site, we send one." />}>
          <div className="grid lg:grid-cols-2 gap-gutter-xl items-center">
            <QualityGraphic />
            <div className="jt-reveal grid sm:grid-cols-2 gap-gutter-md">
              {[['engineering', 'Engineers on call', 'Ask for a qualified engineer to inspect, install, test or advise, and keep the visit report.'],
                ['description', 'Papers for every job', 'Every job is written down and signed, so both sides know exactly what was agreed.'],
                ['shield', 'One partner answers', 'If something is wrong, you talk to Jaipur Technology, and we put it right.'],
                ['history', 'Everything on record', 'Papers, checks and hand-over stay in your account.']].map(([icon, t, d]) => (
                <div key={t} className="flex flex-col gap-gutter-xs">
                  <Icon name={icon} className="text-[28px] text-light-primary" />
                  <h3 className="font-title text-title-md">{t}</h3>
                  <p className="font-body text-body-sm text-light-on-surface-variant">{d}</p>
                </div>
              ))}
            </div>
          </div>
        </Section>

        <Section id="members" className="bg-light-surface-container-lowest" eyebrow={<E k="members.eyebrow" label="Who we work with: small heading" d="WHO WE WORK WITH" />} title={<E k="members.title" label="Who we work with: heading" d="Find your place in the group" />}
          text={<E k="members.text" label="Who we work with: text" d="Register with your role and the work you have done. Our team brings you the work that fits it." />}>
          <div className="grid md:grid-cols-2 xl:grid-cols-4 gap-gutter-md">
            {[['engineers', 'engineering', 'Engineers and agencies', 'Solo engineers, technicians and engineering service teams.', '/signup?type=engineer'],
              ['partners', 'build', 'Service and supply partners', 'Repair partners, hardware and solution providers, dealers, and insurance or finance agents.', '/signup?type=repair'],
              ['clients', 'factory', 'Companies and clients', 'Plants and businesses that need technology, equipment or engineers.', '/signup?type=manufacturer'],
              ['orgs', 'handshake', 'Organizations', 'System integrators, banks, NBFCs, insurers, OEMs and large companies: our team works with you directly.', '/contact']].map(([k, icon, t, d, to], i) => (
              <Link key={k} to={to} className="jt-reveal jt-card p-gutter-lg flex flex-col gap-gutter-sm hover:-translate-y-0.5 transition-transform duration-state-change" style={{ transitionDelay: `${i * 60}ms` }}>
                <Icon name={icon} className="text-[28px] text-light-primary" />
                <h3 className="font-title text-title-lg"><E k={`members.${k}.title`} label={`${t}: heading`} d={t} /></h3>
                <p className="font-body text-body-md text-light-on-surface-variant"><E k={`members.${k}.text`} label={`${t}: text`} d={d} /></p>
                <span className="mt-auto inline-flex items-center gap-1 font-label text-label-md text-light-primary">{to === '/contact' ? 'Contact Us' : 'Register'}<Icon name="arrow_forward" className="text-[18px]" /></span>
              </Link>
            ))}
          </div>
        </Section>

        <JoinStrip title={<E k="join.title" label="Join: heading" d="Grow with the Jaipur Technology group" />}
          text={<E k="join.text" label="Join: text" d="Register with your role and your work, or send us an enquiry. Our team gets back to you." />}
          to={join.to} label={join.label} />
      </main>
      <PublicFooter />
    </div>
  );
}

export default function Landing() {
  return <PageContentProvider pageKey="landing"><LandingPage /><EditPen /></PageContentProvider>;
}
