// / : the public story of the Jaipur Technology group (v0.6, Rules R11.4).
// Marketing only. It says what the group does for a business, never how the business model works inside,
// and it lists no services: the four sections and everything else open after sign-in.
import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { UserMenu } from '../components/PortalHeader.jsx';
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

// ───────── The ecosystem: Jaipur Technology at the centre, every member connected through it ─────────

const NODES = [
  ['Businesses', 'that need things'], ['Vendors', 'hardware & parts'], ['System houses', 'complete solutions'],
  ['Freelancers', 'skills on demand'], ['Engineers', 'quality checked'], ['Banks', 'credit & loans'],
];

function EcosystemGraphic() {
  const C = 260; const R = 185;
  const pts = NODES.map((_, i) => { const a = (-90 + i * 60) * (Math.PI / 180); return [C + R * Math.cos(a), C + R * Math.sin(a)]; });
  return (
    <svg viewBox="0 0 520 520" role="img" aria-labelledby="eco-t" className="w-full max-w-[520px] mx-auto">
      <title id="eco-t">Jaipur Technology at the centre of a group of businesses, vendors, system houses, freelancers, engineers and banks, all connected through it</title>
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
    [s.businesses, '', 'businesses in the group'], [s.partners, '', 'providers and banks'], [s.dealsDone, '', 'deals delivered'],
    [s.qualityChecks, '', 'quality checks passed'], [s.avgSavingPct, '%', 'average saving against the market'], [s.engineerVisits, '', 'engineer visits'],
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

// ───────── From a requirement to a result ─────────

const STEPS = [
  ['edit_note', 'You tell us', 'A requirement, or a problem your business faces.'],
  ['manage_search', 'We study it', 'Jaipur Technology works out exactly what is needed.'],
  ['groups', 'The group quotes', 'Many providers compete for your work.'],
  ['handshake', 'Best quote, on paper', 'Clear terms, signed papers, one accountable partner.'],
  ['verified', 'Engineer checks it', 'A qualified engineer checks before hand-over.'],
  ['task_alt', 'Delivered', 'With every record kept in your account.'],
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

// Illustration: more providers quoting brings the best price down
function QuotesChart() {
  const bars = [0.92, 0.84, 0.88, 0.76, 0.81, 0.71, 0.86];
  const best = bars.indexOf(Math.min(...bars));
  const H = 200; const W = 420; const bw = 34; const gap = 16; const x0 = 70;
  return (
    <figure className="jt-reveal jt-card p-gutter-lg flex flex-col gap-gutter-md">
      <svg viewBox={`0 0 ${W} ${H + 40}`} role="img" aria-labelledby="qc-t" className="w-full">
        <title id="qc-t">Illustration: seven providers quote below the usual market price, and the best quote is the lowest</title>
        <line x1="20" x2={W - 10} y1={H} y2={H} stroke="#E4BEB9" />
        <rect x="20" y={H - H * 0.98} width={bw} height={H * 0.98} rx="5" fill="#D9C2BF" className="jt-bar" />
        <text x={20 + bw / 2} y={H + 18} textAnchor="middle" fontSize="11" fill="#5B403D" className="font-label">Market</text>
        <line x1="20" x2={W - 10} y1={H - H * 0.98} y2={H - H * 0.98} stroke="#8F6F6C" strokeDasharray="4 5" />
        {bars.map((v, i) => (
          <g key={i}>
            <rect x={x0 + i * (bw + gap)} y={H - H * v} width={bw} height={H * v} rx="5" fill={i === best ? '#93000B' : '#F1D3D0'} className="jt-bar" style={{ animationDelay: `${200 + i * 110}ms` }} />
            {i === best && <text x={x0 + i * (bw + gap) + bw / 2} y={H - H * v - 10} textAnchor="middle" fontSize="11" fontWeight="700" fill="#93000B" className="font-label">Best</text>}
          </g>
        ))}
        <text x={x0 + (bars.length * (bw + gap)) / 2 - gap / 2} y={H + 18} textAnchor="middle" fontSize="11" fill="#5B403D" className="font-label">Quotes from the group</text>
      </svg>
      <figcaption className="font-body text-body-sm text-light-on-surface-variant">An illustration, not real prices: when many providers compete for the same work, the best quote lands well below the usual market price.</figcaption>
    </figure>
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

// ───────── The growth loop ─────────

const LOOP = ['Free tools to run the business', 'Trust in one accountable partner', 'More clients through the group', 'More providers join', 'Better quotes for everyone'];

function GrowthLoop() {
  const C = 160; const R = 112;
  return (
    <svg viewBox="0 0 320 320" role="img" aria-labelledby="gl-t" className="w-full max-w-[360px] mx-auto">
      <title id="gl-t">A loop: free tools build trust, trust brings clients, clients bring more providers, more providers bring better quotes, and better quotes help every business</title>
      <circle cx={C} cy={C} r={R} fill="none" stroke="#FFE2DE" strokeWidth="18" />
      <circle cx={C} cy={C} r={R} fill="none" stroke="#006A61" strokeWidth="4" strokeLinecap="round" className="jt-flow" style={{ animationDuration: '3s' }} />
      <circle cx={C} cy={C} r="48" fill="#FFF0EE" />
      <text x={C} y={C - 4} textAnchor="middle" fontSize="15" fontWeight="800" fill="#93000B" className="font-display">Grow</text>
      <text x={C} y={C + 14} textAnchor="middle" fontSize="15" fontWeight="800" fill="#93000B" className="font-display">together</text>
      {LOOP.map((l, i) => {
        const a = (-90 + i * 72) * (Math.PI / 180);
        const x = C + R * Math.cos(a); const y = C + R * Math.sin(a);
        return (
          <g key={l} className="jt-tick" style={{ animationDelay: `${300 + i * 250}ms` }}>
            <circle cx={x} cy={y} r="16" fill="#93000B" />
            <text x={x} y={y + 5} textAnchor="middle" fontSize="13" fontWeight="700" fill="#FFFFFF" className="font-label">{i + 1}</text>
          </g>
        );
      })}
    </svg>
  );
}

function GrowthCurve() {
  const path = 'M10 170 C 70 168, 90 150, 130 140 S 200 120, 240 92 S 320 40, 390 20';
  return (
    <figure className="jt-reveal jt-card p-gutter-lg flex flex-col gap-gutter-sm">
      <svg viewBox="0 0 400 190" role="img" aria-labelledby="gc-t" className="w-full">
        <title id="gc-t">Illustration: a member business growing steadily after joining the group</title>
        <defs><linearGradient id="gc-f" x1="0" x2="0" y1="0" y2="1"><stop offset="0%" stopColor="#93000B" stopOpacity="0.18" /><stop offset="100%" stopColor="#93000B" stopOpacity="0" /></linearGradient></defs>
        {[40, 80, 120, 160].map((y) => <line key={y} x1="10" x2="390" y1={y} y2={y} stroke="#FFE9E6" />)}
        <line x1="70" x2="70" y1="10" y2="180" stroke="#8F6F6C" strokeDasharray="3 5" />
        <text x="76" y="24" fontSize="9" fill="#5B403D" className="font-label">Joins the group</text>
        <path d={`${path} L 390 180 L 10 180 Z`} fill="url(#gc-f)" className="jt-reveal" />
        <path d={path} fill="none" stroke="#93000B" strokeWidth="3.5" strokeLinecap="round" className="jt-draw" style={{ '--len': 460 }} />
      </svg>
      <figcaption className="font-body text-body-sm text-light-on-surface-variant">An illustration. Each member's own profile shows its real growth since joining, when the member chooses to share it.</figcaption>
    </figure>
  );
}

// ───────── Page ─────────

export default function Landing() {
  return <PageContentProvider pageKey="landing"><LandingPage /><EditPen /></PageContentProvider>;
}

function LandingPage() {
  const { user } = useAuth();
  const [heroRef, heroIn] = useInView(0.1);
  const join = user ? { to: homeFor(user), label: 'Open the Portal' } : { to: '/signup', label: 'Join the Group' };
  return (
    <div className="min-h-screen bg-light-surface text-light-on-surface">
      <header className="sticky top-0 z-30 bg-light-surface/90 backdrop-blur border-b border-light-outline-variant">
        <div className="max-w-7xl mx-auto px-gutter-md md:px-page-margin h-[68px] flex items-center justify-between gap-gutter-md">
          <Link to="/" className="flex items-center gap-gutter-sm min-w-0">
            <img src="/logo.png" alt="" className="w-9 h-9 rounded-sm object-cover" />
            <span className="font-title text-title-md truncate">Jaipur Technology</span>
          </Link>
          <nav aria-label="Page" className="hidden md:flex items-center gap-gutter-lg font-label text-label-md text-light-on-surface-variant">
            <a href="#how" className="hover:text-light-primary">How it works</a>
            <a href="#quality" className="hover:text-light-primary">Quality</a>
            <a href="#growth" className="hover:text-light-primary">Growth</a>
          </nav>
          <div className="flex items-center gap-gutter-sm shrink-0">
            {user ? <><Link to={join.to} className="jt-btn-primary hidden sm:inline-flex">{join.label}</Link><UserMenu /></>
              : <><Link to="/login" className="jt-btn-secondary">Sign In</Link><Link to="/signup" className="jt-btn-primary hidden sm:inline-flex">Join the Group</Link></>}
          </div>
        </div>
      </header>

      <main>
        <section ref={heroRef} className={`${heroIn ? 'jt-in ' : ''}relative overflow-hidden`}>
          <div aria-hidden="true" className="absolute -top-40 -right-40 w-[560px] h-[560px] rounded-full bg-light-surface-container blur-3xl opacity-70" />
          <div className="relative max-w-7xl mx-auto px-gutter-md md:px-page-margin py-section md:py-24 grid lg:grid-cols-2 gap-gutter-xl items-center">
            <div className="jt-reveal flex flex-col gap-gutter-lg">
              <span className="self-start inline-flex items-center gap-gutter-xs rounded-full bg-light-surface-container-low px-gutter-md py-1 font-label text-label-sm text-light-primary">
                <span className="w-2 h-2 rounded-full bg-success animate-pulse" /><E k="hero.badge" label="Top badge" d="A business-to-business group from Jaipur" />
              </span>
              <h1 className="font-display text-display-lg-mobile md:text-display-lg text-light-on-surface">
                <E k="hero.title" label="Main heading" d="Businesses grow faster" /> <span className="text-light-primary"><E k="hero.title2" label="Main heading, coloured part" d="when they grow together." /></span>
              </h1>
              <p className="font-body text-body-lg text-light-on-surface-variant max-w-xl">
                <E k="hero.text" label="Text under the heading" d="Jaipur Technology brings businesses, vendors, system houses, freelancers, engineers and banks into one trusted group. Tell us what your business needs. We find it inside the group at the best price, put it on paper, and have our own engineers check it before it reaches you." />
              </p>
              <div className="flex flex-wrap gap-gutter-sm">
                <Link to={join.to} className="jt-btn-primary text-label-lg px-gutter-xl min-h-[48px]">{join.label}<Icon name="arrow_forward" /></Link>
                <a href="#how" className="jt-btn-secondary min-h-[48px]">See how it works</a>
              </div>
              <ul className="flex flex-wrap gap-x-gutter-lg gap-y-gutter-xs font-label text-label-md text-light-on-surface-variant">
                {['One accountable partner', 'Official papers for every deal', 'Engineer-checked quality'].map((t) => (
                  <li key={t} className="inline-flex items-center gap-1"><Icon name="check_circle" className="text-[18px] text-success" />{t}</li>
                ))}
              </ul>
            </div>
            <div className="jt-reveal" style={{ transitionDelay: '150ms' }}><EcosystemGraphic /></div>
          </div>
        </section>

        <LiveNumbers />

        <Section id="how" eyebrow={<E k="how.eyebrow" label="How it works: small heading" d="HOW IT WORKS" />} title={<E k="how.title" label="How it works: heading" d="Everything goes through one partner you can hold to account" />}
          text={<E k="how.text" label="How it works: text" d="You never chase ten suppliers or wonder who is responsible. Jaipur Technology takes your requirement, gets the group to compete for it, and stands behind the result." />}>
          {(inView) => (
            <>
              <FlowSteps run={inView} />
              <div className="grid lg:grid-cols-2 gap-gutter-xl items-center">
                <QuotesChart />
                <div className="jt-reveal flex flex-col gap-gutter-md">
                  <h3 className="font-headline text-headline-md"><E k="price.title" label="Price: heading" d="Why the price comes out lower" /></h3>
                  <p className="font-body text-body-lg text-light-on-surface-variant">
                    <E k="price.text1" label="Price: first paragraph" d="The group holds many vendors, system houses and freelancers. When your requirement reaches all of them through one partner, they compete for it, and the price comes down." />
                  </p>
                  <p className="font-body text-body-lg text-light-on-surface-variant">
                    <E k="price.text2" label="Price: second paragraph" d="Hardware or software, operational or not, a part, a system or a person with the right skill: whatever your business is stuck on, bring it to us." />
                  </p>
                </div>
              </div>
            </>
          )}
        </Section>

        <Section id="quality" eyebrow={<E k="quality.eyebrow" label="Quality: small heading" d="QUALITY" />} className="bg-light-surface-container-lowest" title={<E k="quality.title" label="Quality: heading" d="Nothing reaches you without a check" />}
          text={<E k="quality.text" label="Quality: text" d="Jaipur Technology has its own qualified engineers and technical experts. They check the work before hand-over, and if your business needs an engineer on site, we send one." />}>
          <div className="grid lg:grid-cols-2 gap-gutter-xl items-center">
            <QualityGraphic />
            <div className="jt-reveal grid sm:grid-cols-2 gap-gutter-md">
              {[['engineering', 'Engineers on call', 'Ask for a qualified engineer to inspect, install, test or advise, and keep the visit report.'],
                ['description', 'Papers for every deal', 'Every deal is written down and signed, so both sides know exactly what was agreed.'],
                ['shield', 'One partner answers', 'If something is wrong, you talk to Jaipur Technology, and we put it right.'],
                ['history', 'Everything on record', 'Offers, papers, checks and hand-over stay in your account.']].map(([icon, t, d]) => (
                <div key={t} className="flex flex-col gap-gutter-xs">
                  <Icon name={icon} className="text-[28px] text-light-primary" />
                  <h3 className="font-title text-title-md">{t}</h3>
                  <p className="font-body text-body-sm text-light-on-surface-variant">{d}</p>
                </div>
              ))}
            </div>
          </div>
        </Section>

        <Section id="growth" eyebrow={<E k="growth.eyebrow" label="Growth: small heading" d="GROWTH" />} title={<E k="growth.title" label="Growth: heading" d="A group where every member makes the others stronger" />}
          text={<E k="growth.text" label="Growth: text" d="Jaipur Technology helps startups and companies grow by giving them the support they need. In return we ask for three things: trust, loyalty and a long-term partnership." />}>
          <div className="grid lg:grid-cols-[minmax(0,360px)_1fr] gap-gutter-xl items-center">
            <div className="jt-reveal"><GrowthLoop /></div>
            <div className="flex flex-col gap-gutter-lg">
              <ol className="jt-reveal grid sm:grid-cols-2 gap-gutter-md">
                {LOOP.map((l, i) => (
                  <li key={l} className="flex items-start gap-gutter-sm">
                    <span className="w-7 h-7 shrink-0 rounded-full bg-light-primary text-light-on-primary font-label text-label-md flex items-center justify-center">{i + 1}</span>
                    <span className="font-body text-body-md text-light-on-surface pt-0.5">{l}</span>
                  </li>
                ))}
              </ol>
              <GrowthCurve />
            </div>
          </div>
        </Section>

        <Section eyebrow={<E k="who.eyebrow" label="Who it is for: small heading" d="WHO IT IS FOR" />} className="bg-light-surface-container-lowest" title={<E k="who.title" label="Who it is for: heading" d="Two kinds of member, one group" />}>
          <div className="grid md:grid-cols-2 gap-gutter-lg">
            {[['shopping_bag', 'If your business needs something', ['Bring any requirement or problem to one partner', 'Reasonable quotes, because many providers compete', 'Signed papers and an engineer check on every deal', 'Chat or meet the people doing the work']],
              ['storefront', 'If your business provides something', ['Everyday business tools, free or at a minimal fee', 'Clients that come through the group', 'The best quotes when you need to buy too', 'A profile that shows how you grew with us']]].map(([icon, title, points]) => (
              <div key={title} className="jt-reveal jt-card p-gutter-xl flex flex-col gap-gutter-md">
                <span className="w-12 h-12 rounded-full bg-light-surface-container-low flex items-center justify-center"><Icon name={icon} className="text-[26px] text-light-primary" /></span>
                <h3 className="font-headline text-headline-md">{title}</h3>
                <ul className="flex flex-col gap-gutter-sm">
                  {points.map((p) => <li key={p} className="flex items-start gap-gutter-sm font-body text-body-md"><Icon name="check" className="text-[20px] text-success mt-0.5" />{p}</li>)}
                </ul>
              </div>
            ))}
          </div>
        </Section>

        <section className="relative overflow-hidden bg-light-inverse-surface text-light-inverse-on-surface">
          <div aria-hidden="true" className="absolute inset-y-0 w-1/3 bg-gradient-to-r from-transparent via-white/5 to-transparent jt-sweep" />
          <div className="relative max-w-7xl mx-auto px-gutter-md md:px-page-margin py-section md:py-24 flex flex-col md:flex-row md:items-center justify-between gap-gutter-lg">
            <div className="flex flex-col gap-gutter-sm max-w-2xl">
              <h2 className="font-headline text-headline-md md:text-headline-lg"><E k="join.title" label="Join: heading" d="Grow your business with the Jaipur Technology group" /></h2>
              <p className="font-body text-body-lg opacity-80"><E k="join.text" label="Join: text" d="Create your business account. Once you sign in, Grow, Run, Visibility and Finance open up, along with everything the group offers." /></p>
            </div>
            <div className="flex flex-wrap gap-gutter-sm shrink-0">
              <Link to={join.to} className="jt-btn-primary text-label-lg px-gutter-xl min-h-[48px]">{join.label}</Link>
              {!user && <Link to="/login" className="jt-btn-secondary min-h-[48px]">Sign In</Link>}
            </div>
          </div>
        </section>
      </main>

      <footer className="max-w-7xl mx-auto px-gutter-md md:px-page-margin py-gutter-xl flex flex-wrap items-center justify-between gap-gutter-sm font-body text-body-sm text-light-on-surface-variant">
        <span>© {new Date().getFullYear()} Jaipur Technology, Jaipur, Rajasthan</span>
        <span className="flex gap-gutter-md"><Link to="/partner/login" className="hover:text-light-primary">Bank partner sign-in</Link><Link to="/login" className="hover:text-light-primary">Sign in</Link></span>
      </footer>
    </div>
  );
}
