// Public pages behind the main page's tabs (v0.11, Rules R23.5): Contact Us / Enquiry, Learner and Industrial Startups.
// Each sends its form to the Jaipur Technology team (Operations Center → Members & Joining → Requests).
// The wording is a first version; the Superadmin changes any of it with the pen.
import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import EditPen from '../components/EditPen.jsx';
import { Field, FormError } from '../components/Field.jsx';
import { JoinStrip, PublicShell } from '../components/PublicShell.jsx';
import { E, PageContentProvider } from '../lib/pageContent.jsx';
import { submitContactRequest } from '../lib/members.js';
import { publicSettings } from '../lib/platform.js';
import { friendly } from '../lib/db.js';

function Hero({ eyebrow, title, text, icon }) {
  return (
    <section className="relative overflow-hidden">
      <div aria-hidden="true" className="absolute -top-40 -right-40 w-[480px] h-[480px] rounded-full bg-light-surface-container blur-3xl opacity-70" />
      <div className="relative max-w-7xl mx-auto px-gutter-md md:px-page-margin pt-section pb-gutter-xl flex flex-col gap-gutter-md max-w-4xl animate-fade-up">
        <span className="self-start inline-flex items-center gap-gutter-xs rounded-full bg-light-surface-container-low px-gutter-md py-1 font-label text-label-sm text-light-primary"><Icon name={icon} className="text-[16px]" />{eyebrow}</span>
        <h1 className="font-display text-display-lg-mobile md:text-display-lg text-light-on-surface">{title}</h1>
        <p className="font-body text-body-lg text-light-on-surface-variant max-w-3xl">{text}</p>
      </div>
    </section>
  );
}

function Cards({ items, prefix }) {
  return (
    <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-gutter-md">
      {items.map(([k, icon, title, text], i) => (
        <article key={k} className="jt-card p-gutter-lg flex flex-col gap-gutter-sm animate-fade-up" style={{ animationDelay: `${i * 50}ms` }}>
          <span className="w-11 h-11 rounded-lg bg-light-surface-container-low flex items-center justify-center"><Icon name={icon} className="text-[24px] text-light-primary" /></span>
          <h3 className="font-title text-title-lg"><E k={`${prefix}.${k}.title`} label={`${title}: heading`} d={title} /></h3>
          <p className="font-body text-body-md text-light-on-surface-variant"><E k={`${prefix}.${k}.text`} label={`${title}: text`} d={text} /></p>
        </article>
      ))}
    </div>
  );
}

// One form for all three pages. kind: enquiry | learner | startup
function RequestForm({ kind, title, topics, messageLabel, placeholder, showCompany = true }) {
  const [f, setF] = useState({ name: '', email: '', phone: '', company: '', city: '', topic: topics?.[0] || '', message: '' });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [sent, setSent] = useState(false);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  async function send(e) {
    e.preventDefault(); setError(''); setBusy(true);
    try {
      if (e.target.elements.website.value) { setSent(true); return; } // filled only by bots
      const message = [topics ? `Topic: ${f.topic}` : '', f.message.trim()].filter(Boolean).join('\n');
      await submitContactRequest({ kind, name: f.name, email: f.email, phone: f.phone, company: f.company, city: f.city, message: f.message.trim().length >= 5 ? message : f.message });
      setSent(true);
    } catch (err) {
      setError(err.code === 'PGRST202' || /submit_contact_request|PGRST202|schema cache|could not find/i.test(err.message) ? 'This form opens after Jaipur Technology’s next update. Please write to us by email for now.' : friendly(err));
    } finally { setBusy(false); }
  }
  if (sent) {
    return (
      <div role="status" className="jt-card p-gutter-xl flex flex-col gap-gutter-sm">
        <Icon name="mark_email_read" className="text-[36px] text-success" />
        <h2 className="font-headline text-headline-md">Thank you, we have it</h2>
        <p className="font-body text-body-md text-light-on-surface-variant">Our team will reply to {f.email.trim()}{f.phone.trim() ? ' or call you' : ''} soon.</p>
      </div>
    );
  }
  return (
    <form onSubmit={send} className="jt-card p-gutter-xl flex flex-col gap-gutter-md" noValidate>
      <h2 className="font-headline text-headline-md">{title}</h2>
      <div className="grid sm:grid-cols-2 gap-gutter-md">
        <Field label="Your name" htmlFor={`${kind}-name`}><input id={`${kind}-name`} required autoComplete="name" maxLength={120} value={f.name} onChange={set('name')} className="jt-input" /></Field>
        <Field label="Email" htmlFor={`${kind}-email`}><input id={`${kind}-email`} type="email" required autoComplete="email" maxLength={200} value={f.email} onChange={set('email')} className="jt-input" /></Field>
        <Field label="Phone (optional)" htmlFor={`${kind}-phone`}><input id={`${kind}-phone`} type="tel" autoComplete="tel" maxLength={30} value={f.phone} onChange={set('phone')} className="jt-input" /></Field>
        <Field label="City" htmlFor={`${kind}-city`}><input id={`${kind}-city`} maxLength={80} value={f.city} onChange={set('city')} className="jt-input" placeholder="Jaipur" /></Field>
        {showCompany && <Field label={kind === 'learner' ? 'College or workplace (optional)' : 'Company (optional)'} htmlFor={`${kind}-company`}><input id={`${kind}-company`} maxLength={160} value={f.company} onChange={set('company')} className="jt-input" /></Field>}
        {topics && <Field label="About" htmlFor={`${kind}-topic`}><select id={`${kind}-topic`} value={f.topic} onChange={set('topic')} className="jt-input">{topics.map((t) => <option key={t}>{t}</option>)}</select></Field>}
        <div className="sm:col-span-2"><Field label={messageLabel} htmlFor={`${kind}-message`}><textarea id={`${kind}-message`} required rows={4} maxLength={1900} value={f.message} onChange={set('message')} className="jt-input" placeholder={placeholder} /></Field></div>
        <input name="website" tabIndex={-1} autoComplete="off" aria-hidden="true" className="hidden" />
      </div>
      <FormError error={error} />
      <button type="submit" disabled={busy} className="jt-btn-primary self-start">{busy ? 'Sending…' : 'Send'}<Icon name="send" /></button>
    </form>
  );
}

// ───────────── Contact Us / Enquiry ─────────────
function ContactPage() {
  const [s, setS] = useState(null);
  useEffect(() => { publicSettings().then(setS).catch(() => {}); }, []);
  return (
    <PublicShell>
      <Hero icon="mail" eyebrow={<E k="hero.badge" label="Top badge" d="CONTACT US / ENQUIRY" />} title={<E k="hero.title" label="Main heading" d="Tell us what you need" />}
        text={<E k="hero.text" label="Text under the heading" d="A project for your plant, a question about our technology, or a partnership: send it here and our team gets back to you, usually within one working day." />} />
      <div className="max-w-7xl mx-auto px-gutter-md md:px-page-margin pb-section grid lg:grid-cols-[1fr_360px] gap-gutter-xl items-start">
        <RequestForm kind="enquiry" title="Send an enquiry" messageLabel="Your message" placeholder="What do you need, for which plant or business, and by when?"
          topics={['A project or technology for my plant', 'Engineer visit or repair', 'Becoming a member or partner', 'Finance or insurance', 'Something else']} />
        <aside className="flex flex-col gap-gutter-md">
          <div className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
            <h2 className="font-title text-title-lg"><E k="side.title" label="Side box: heading" d="Reach us" /></h2>
            <p className="font-body text-body-md text-light-on-surface-variant flex items-start gap-gutter-xs"><Icon name="location_on" className="text-[20px] text-light-primary" /><E k="side.address" label="Side box: address" d="Jaipur, Rajasthan" /></p>
            {s?.supportEmail && <p className="font-body text-body-md flex items-center gap-gutter-xs"><Icon name="mail" className="text-[20px] text-light-primary" /><a href={`mailto:${s.supportEmail}`} className="text-light-primary hover:underline">{s.supportEmail}</a></p>}
            <p className="font-body text-body-md text-light-on-surface-variant flex items-start gap-gutter-xs"><Icon name="schedule" className="text-[20px] text-light-primary" /><E k="side.hours" label="Side box: working hours" d="Monday to Saturday, 10 am to 6 pm" /></p>
          </div>
          <div className="jt-card p-gutter-lg flex flex-col gap-gutter-sm">
            <h2 className="font-title text-title-md">Want to join as a member?</h2>
            <p className="font-body text-body-sm text-light-on-surface-variant">Engineers, agencies, partners, integrators and companies register on the Register page.</p>
            <Link to="/signup" className="jt-btn-secondary self-start">Register</Link>
          </div>
        </aside>
      </div>
    </PublicShell>
  );
}

// ───────────── Learner ─────────────
const TRACKS = [
  ['plc', 'memory', 'PLC and automation', 'Ladder logic, wiring, sensors and drives, on real controllers.'],
  ['scada', 'monitor', 'SCADA and HMI', 'Screens, alarms and data that operators use every shift.'],
  ['iiot', 'sensors', 'Industrial IoT and data', 'Getting machine data to dashboards, and what to do with it.'],
  ['ai', 'psychology', 'AI for industry', 'Vision inspection, predictive maintenance and where AI really helps.'],
  ['panels', 'electrical_services', 'Panels and electrical', 'Panel building, drives, safety and testing.'],
  ['site', 'engineering', 'Site work with our engineers', 'Join live projects and learn commissioning on the shop floor.'],
];
function LearnersPage() {
  return (
    <PublicShell>
      <Hero icon="school" eyebrow={<E k="hero.badge" label="Top badge" d="LEARNER" />} title={<E k="hero.title" label="Main heading" d="Learn the technology industry runs on" />}
        text={<E k="hero.text" label="Text under the heading" d="For engineering and diploma students, ITI trainees and working technicians. Learn from engineers who build and support real plants, practise on live projects, and grow into a Jaipur Technology engineer." />} />
      <div className="max-w-7xl mx-auto px-gutter-md md:px-page-margin pb-section flex flex-col gap-gutter-xl">
        <section className="flex flex-col gap-gutter-md">
          <h2 className="font-headline text-headline-md"><E k="tracks.title" label="Tracks: heading" d="Learning tracks" /></h2>
          <Cards items={TRACKS} prefix="tracks" />
        </section>
        <section className="grid md:grid-cols-3 gap-gutter-md">
          {[['steps.1', 'how_to_reg', 'Register your interest', 'Tell us your level and the track you want.'],
            ['steps.2', 'groups', 'Learn with our engineers', 'Batches, labs and visits to live sites.'],
            ['steps.3', 'workspace_premium', 'Join as a Solo Engineer', 'Strong learners get a profile and real work through Jaipur Technology.']].map(([k, icon, t, d], i) => (
            <div key={k} className="flex items-start gap-gutter-sm">
              <span className="w-9 h-9 shrink-0 rounded-full bg-light-primary text-light-on-primary font-label text-label-md flex items-center justify-center">{i + 1}</span>
              <span className="flex flex-col"><span className="font-title text-title-md flex items-center gap-gutter-xs"><Icon name={icon} className="text-[18px] text-light-primary" /><E k={`${k}.title`} label={`Step ${i + 1}: heading`} d={t} /></span><span className="font-body text-body-sm text-light-on-surface-variant"><E k={`${k}.text`} label={`Step ${i + 1}: text`} d={d} /></span></span>
            </div>
          ))}
        </section>
        <div className="max-w-3xl w-full">
          <RequestForm kind="learner" title="Register your interest" messageLabel="What would you like to learn?" placeholder="Track, your current level, and when you can start"
            topics={TRACKS.map((t) => t[2])} />
        </div>
      </div>
      <JoinStrip title="Already an engineer?" text="Register as a Solo Engineer and make your profile of what you serve, your projects and your experience." to="/signup?type=engineer" label="Register as an Engineer" />
    </PublicShell>
  );
}

// ───────────── Industrial Startups ─────────────
const STARTUP = [
  ['proto', 'precision_manufacturing', 'Hardware prototyping', 'From a working idea to a product you can put in a plant: electronics, enclosures and small batches.'],
  ['stack', 'dns', 'Technical stack and infrastructure', 'Servers, edge devices, cloud and AI infrastructure set up and run for you.'],
  ['pilot', 'factory', 'Pilot sites', 'Try your product in real plants that work with Jaipur Technology.'],
  ['review', 'fact_check', 'Engineering review', 'Our engineers check your design for safety, standards and the shop floor.'],
  ['finance', 'account_balance', 'Finance connections', 'Introductions to partner banks, lenders and insurers.'],
  ['reach', 'campaign', 'Reach industry', 'Your solution delivered and supported through Jaipur Technology to its members.'],
];
function StartupsPage() {
  return (
    <PublicShell>
      <Hero icon="rocket_launch" eyebrow={<E k="hero.badge" label="Top badge" d="INDUSTRIAL STARTUPS" />} title={<E k="hero.title" label="Main heading" d="Build your industrial startup on our infrastructure" />}
        text={<E k="hero.text" label="Text under the heading" d="For startups making hardware, automation, AI or software for industry. Use Jaipur Technology's engineers, infrastructure and plants, so you spend your time on the product." />} />
      <div className="max-w-7xl mx-auto px-gutter-md md:px-page-margin pb-section flex flex-col gap-gutter-xl">
        <section className="flex flex-col gap-gutter-md">
          <h2 className="font-headline text-headline-md"><E k="help.title" label="What we give: heading" d="What we give startups" /></h2>
          <Cards items={STARTUP} prefix="help" />
        </section>
        <div className="max-w-3xl w-full">
          <RequestForm kind="startup" title="Tell us about your startup" messageLabel="What are you building, and what do you need from us?" placeholder="Your product, its stage (idea, prototype, pilot, selling), team size and what would help most"
            topics={['Idea', 'Prototype', 'Pilot', 'Selling already']} />
        </div>
      </div>
      <JoinStrip title="Ready to work with us?" text="Send the form above, or register as an Industrial Hardware or Solution Provider." to="/signup?type=vendor" label="Register" />
    </PublicShell>
  );
}

export function Contact() { return <PageContentProvider pageKey="contact"><ContactPage /><EditPen /></PageContentProvider>; }
export function Learners() { return <PageContentProvider pageKey="learner"><LearnersPage /><EditPen /></PageContentProvider>; }
export function Startups() { return <PageContentProvider pageKey="startups"><StartupsPage /><EditPen /></PageContentProvider>; }
