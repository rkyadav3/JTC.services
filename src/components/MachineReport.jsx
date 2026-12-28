// One machine's report (R29), drawn from exactly what the reports API returns, in the portal's own look:
// overall health, the key numbers, what needs attention, each measurement with its graph and limits, and alerts.
// Every number has an "i" button that explains it in plain words, from the report's own hint text.
import { useEffect, useId, useLayoutEffect, useRef, useState } from 'react';
import Icon from './Icon.jsx';
import { Columns, TimeLine } from './ReportCharts.jsx';

export function Hint({ about, children }) {
  const [open, setOpen] = useState(false);
  const [at, setAt] = useState(null);
  const id = useId(); const btn = useRef(null); const box = useRef(null);
  useLayoutEffect(() => {
    if (!open || !btn.current || !box.current) return;
    const b = btn.current.getBoundingClientRect(); const w = box.current.offsetWidth; const h = box.current.offsetHeight;
    const left = Math.min(Math.max(12, b.left + b.width / 2 - w / 2), window.innerWidth - w - 12);
    setAt({ left, top: b.bottom + h + 12 > window.innerHeight && b.top - h - 8 > 0 ? b.top - h - 8 : b.bottom + 8 });
  }, [open]);
  useEffect(() => {
    if (!open) return undefined;
    const away = (e) => { if (!btn.current?.contains(e.target) && !box.current?.contains(e.target)) setOpen(false); };
    const esc = (e) => { if (e.key === 'Escape') { setOpen(false); btn.current?.focus(); } };
    const gone = () => setOpen(false);
    document.addEventListener('pointerdown', away); document.addEventListener('keydown', esc);
    window.addEventListener('scroll', gone, { passive: true, capture: true }); window.addEventListener('resize', gone);
    return () => { document.removeEventListener('pointerdown', away); document.removeEventListener('keydown', esc); window.removeEventListener('scroll', gone, { capture: true }); window.removeEventListener('resize', gone); };
  }, [open]);
  if (!children) return null;
  return (
    <span className="inline-flex align-middle">
      <button type="button" ref={btn} aria-label={`What does "${about}" mean?`} aria-expanded={open} aria-controls={id} onClick={() => { setAt(null); setOpen((o) => !o); }} onBlur={() => setOpen(false)}
        className="ml-1 w-7 h-7 inline-flex items-center justify-center rounded-full text-light-on-surface-variant hover:bg-light-surface-container focus-visible:outline focus-visible:outline-2 focus-visible:outline-light-primary">
        <Icon name="info" className="text-[17px]" />
      </button>
      <span role="status" id={id}>
        {open && <span ref={box} style={at || { visibility: 'hidden', left: 0, top: 0 }}
          className="fixed z-50 w-[min(320px,calc(100vw-24px))] rounded-md bg-light-inverse-surface text-light-inverse-on-surface p-gutter-md font-body text-body-sm shadow-xl flex flex-col gap-1 normal-case font-normal tracking-normal"><b className="font-label text-label-md">{about}</b>{children}</span>}
      </span>
    </span>
  );
}

const HEALTH = {
  good: ['check_circle', 'border-success/40 bg-success/5', 'text-success'],
  critical: ['error', 'border-light-error/50 bg-light-error-container/40', 'text-light-error'],
  attention: ['warning', 'border-warning/50 bg-warning/5', 'text-warning'],
  no_data: ['wifi_off', 'border-warning/50 bg-warning/5', 'text-warning'],
  waiting: ['schedule', 'border-light-outline-variant bg-light-surface-container-low', 'text-light-on-surface-variant'],
  unrated: ['info', 'border-light-outline-variant bg-light-surface-container-low', 'text-light-on-surface-variant'],
};
const STATUS = { good: ['check_circle', 'text-success'], close: ['warning', 'text-warning'], attention: ['warning', 'text-warning'], critical: ['error', 'text-light-error'], unrated: ['info', 'text-light-on-surface-variant'], no_data: ['info', 'text-light-on-surface-variant'] };
const SEV = { critical: 'bg-light-error text-white', high: 'bg-light-primary-container text-white', warning: 'bg-warning text-white', info: 'bg-light-tertiary text-white' };
const ALERT_STATE = { active: ['still active', 'text-light-error'], open: ['open', 'text-warning'], acknowledged: ['seen', 'text-warning'], in_progress: ['being worked on', 'text-light-tertiary'], cleared: ['back to normal', 'text-success'], resolved: ['resolved', 'text-success'] };
export const Sev = ({ s }) => <span className={`inline-block rounded-full px-2 py-0.5 font-label text-[11px] uppercase tracking-wide ${SEV[s] || 'bg-light-outline text-white'}`}>{s}</span>;

export function timeAgo(iso) {
  if (!iso) return 'never';
  const s = Math.max(0, (Date.now() - new Date(iso).getTime()) / 1000);
  if (s < 10) return 'just now';
  if (s < 60) return `${Math.floor(s)} s ago`;
  if (s < 3600) return `${Math.floor(s / 60)} min ago`;
  if (s < 86400) return `${Math.floor(s / 3600)} h ago`;
  return `${Math.floor(s / 86400)} d ago`;
}

function clock(tz, period) {
  const f = (o) => { const d = new Intl.DateTimeFormat('en-IN', { timeZone: tz, ...o }); return (at) => d.format(new Date(at)); };
  const full = f({ day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' }); const time = f({ hour: 'numeric', minute: '2-digit' });
  const day = f({ weekday: 'short', day: 'numeric' }); const date = f({ day: 'numeric', month: 'short' });
  const parts = new Intl.DateTimeFormat('en-US', { timeZone: tz, hourCycle: 'h23', hour: 'numeric', minute: 'numeric', day: 'numeric' });
  const cut = (at) => { const p = Object.fromEntries(parts.formatToParts(new Date(at)).map((x) => [x.type, +x.value])); return { h: p.hour, m: p.minute }; };
  const ticks = (ats) => { let days = 0; return ats.map((at, i) => {
    const { h, m } = cut(at);
    if (period === '1h') return m % 15 === 0 && { i, text: time(at) };
    if (period === '24h') return m === 0 && h % 6 === 0 && { i, text: time(at) };
    if (h !== 0) return false;
    if (period === '7d') return { i, text: day(at) };
    return days++ % 7 === 0 && { i, text: date(at) };
  }).filter(Boolean); };
  return { full, time, date, ticks };
}

function Card({ title, hint, children, aside }) {
  return (
    <section className="jt-card rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col gap-gutter-md">
      {title && <header className="flex flex-wrap items-center justify-between gap-gutter-sm"><h3 className="font-title text-title-md text-light-on-surface flex items-center">{title}{hint && <Hint about={title}>{hint}</Hint>}</h3>{aside}</header>}
      {children}
    </section>
  );
}

function Measure({ m, c, process, period }) {
  const noun = process ? 'record' : 'reading';
  const timeOf = period.minutes_per_point >= 1440 ? c.date : c.full;
  const [icon, tone] = STATUS[m.status] || STATUS.unrated;
  const unit = m.unit ? (m.unit === '%' ? '%' : ` ${m.unit}`) : '';
  const some = m.points.some((p) => p.readings);
  const rows = m.points.filter((p) => p.readings).reverse();
  return (
    <div className="grid grid-cols-1 lg:grid-cols-[240px,1fr] gap-gutter-md py-gutter-md border-t border-light-outline-variant first:border-t-0 first:pt-0">
      <div className="flex flex-col gap-1">
        <h4 className="font-label text-label-lg text-light-on-surface flex items-center">{m.label}<Hint about={m.label}>{m.hint} In the graph, the line is the average and the soft band runs from the lowest to the highest value.</Hint></h4>
        <p className="font-headline text-headline-md text-light-on-surface tabular-nums">{m.latest ? m.latest.text : '–'}</p>
        <p className={`font-body text-body-sm flex items-start gap-1 ${tone}`}><Icon name={icon} className="text-[18px] shrink-0" />{m.status_text}</p>
        {some && <dl className="grid grid-cols-3 gap-gutter-xs pt-1 font-body text-body-sm">
          {[['Average', m.average_text ?? `${m.average}${unit}`], ['Lowest', m.lowest_text ?? `${m.lowest}${unit}`], ['Highest', m.highest_text ?? `${m.highest}${unit}`]].map(([k, v]) => <div key={k}><dt className="text-light-on-surface-variant text-[12px]">{k}</dt><dd className="font-mono tabular-nums">{v}</dd></div>)}
        </dl>}
        {m.change_text && <p className="font-body text-body-sm text-light-on-surface-variant">{m.change_text}.</p>}
      </div>
      <div className="min-w-0">
        {some ? <>
          <TimeLine points={m.points} limits={m.limits} unit={m.unit} label={`${m.label}, ${period.label.toLowerCase()}`} timeTicks={c.ticks(m.points.map((p) => p.at))} timeOf={timeOf} noun={noun} joined={process} />
          <details className="mt-1">
            <summary className="cursor-pointer font-label text-label-md text-light-primary">See the numbers</summary>
            <div className="overflow-x-auto max-h-64 mt-gutter-xs"><table className="w-full font-body text-body-sm"><thead className="text-left text-light-on-surface-variant"><tr><th className="py-1 pr-2">When</th><th className="pr-2">Average</th><th className="pr-2">Lowest</th><th className="pr-2">Highest</th><th>{noun[0].toUpperCase() + noun.slice(1)}s</th></tr></thead>
              <tbody>{rows.map((p) => <tr key={p.at} className="border-t border-light-outline-variant/60"><td className="py-1 pr-2 whitespace-nowrap">{timeOf(p.at)}</td>{[p.average, p.lowest, p.highest].map((v, i) => <td key={i} className="pr-2 font-mono tabular-nums">{v}{unit}</td>)}<td className="font-mono tabular-nums">{p.readings}</td></tr>)}</tbody></table></div>
          </details>
        </> : <div className="h-[120px] rounded-md bg-light-surface-container-low flex items-center justify-center font-body text-body-sm text-light-on-surface-variant">{m.latest ? `No ${noun}s in this period.` : `The graph starts with the first ${noun}.`}</div>}
      </div>
    </div>
  );
}

export default function MachineReport({ report: r }) {
  const c = clock(r.timezone || 'Asia/Kolkata', r.period.key);
  const [icon, box, tone] = HEALTH[r.health.status] || HEALTH.unrated;
  const process = r.schema?.kind === 'process';
  const t = r.totals || {}; const a = r.alerts || { total: 0, by_severity: {}, over_time: [], latest: [] };
  const waiting = r.health.status === 'waiting';
  const todo = r.needs_attention || { total: 0, items: [] }; const only = todo.total === 1 ? todo.items[0] : null;
  const last = t.last_reading_at ? timeAgo(t.last_reading_at) : 'None yet';
  const daily = r.period.key === '7d' || r.period.key === '30d';
  const facts = [
    [process ? 'Records' : 'Readings', (t.readings || 0).toLocaleString('en-IN'), t.readings_hint],
    ['Within limits', t.within_limits_percent == null ? '–' : `${t.within_limits_percent}%`, t.within_limits_hint],
    ['Alerts', (t.alerts || 0).toLocaleString('en-IN'), t.alerts_hint],
    [`Last ${process ? 'record' : 'reading'}`, last[0].toUpperCase() + last.slice(1), t.last_reading_hint],
    ...(r.states || []).map((s) => [s.label, s.text, s.hint]),
  ];
  return (
    <div className="flex flex-col gap-gutter-md">
      <section role="status" className={`rounded-lg border p-gutter-lg flex items-start gap-gutter-md ${box}`}>
        <Icon name={icon} className={`text-[30px] shrink-0 ${tone}`} />
        <div className="flex flex-col gap-1">
          <h3 className="font-title text-title-lg text-light-on-surface flex items-center">{r.health.title}<Hint about="Overall health">{r.health.hint}</Hint></h3>
          <p className="font-body text-body-md text-light-on-surface">{r.health.text}{only?.since && only.field ? ` Since ${c.full(only.since)}.` : ''}</p>
        </div>
      </section>

      <div className="grid grid-cols-2 lg:grid-cols-4 gap-gutter-sm">
        {facts.map(([k, v, h]) => (
          <div key={k} className="jt-card rounded-lg border border-light-outline-variant p-gutter-md flex flex-col gap-1">
            <span className="font-label text-label-sm text-light-on-surface-variant flex items-center">{k}<Hint about={k}>{h}</Hint></span>
            <b className="font-title text-title-lg text-light-on-surface tabular-nums">{v}</b>
          </div>
        ))}
      </div>

      {!only && todo.items.length > 0 && (
        <Card title="Needs attention" hint={todo.hint}>
          <ul className="flex flex-col gap-gutter-sm">{todo.items.map((x, i) => (
            <li key={i} className="flex items-start gap-gutter-sm"><Sev s={x.severity} /><div className="flex flex-col"><b className="font-label text-label-lg">{x.title}</b><span className="font-body text-body-sm text-light-on-surface-variant">{x.text}{x.since ? ` Since ${c.full(x.since)}.` : ''}</span></div></li>
          ))}</ul>
          {todo.total > todo.items.length && <p className="font-body text-body-sm text-light-on-surface-variant">And {todo.total - todo.items.length} more.</p>}
        </Card>
      )}

      {r.measures?.length > 0 && (
        <Card title="Measurements">
          {r.measures.map((m) => <Measure key={m.field} m={m} c={c} process={process} period={r.period} />)}
          {r.measures_left_out > 0 && <p className="font-body text-body-sm text-light-on-surface-variant">{r.measures_left_out} more measurements are kept with the machine’s setup.</p>}
        </Card>
      )}

      {!waiting && (
        <Card title="Alerts over time" hint={a.hint} aside={<div className="flex flex-wrap gap-1">{Object.entries(a.by_severity || {}).filter(([, n]) => n > 0).map(([s, n]) => <span key={s} className="flex items-center gap-1"><Sev s={s} /><span className="font-mono text-label-sm">{n}</span></span>)}</div>}>
          {a.total === 0 ? <p className="font-body text-body-sm text-light-on-surface-variant">No alerts in this period.</p> : (
            <Columns slices={a.over_time} label={`Alerts, ${r.period.label.toLowerCase()}: ${a.total}`} one="alert" many="alerts" timeTicks={c.ticks(a.over_time.map((s) => s.from))}
              rangeOf={(s) => (daily ? c.date(s.from) : `${c.time(s.from)} to ${c.time(s.to)}`)} />
          )}
          {a.latest?.length > 0 && (
            <div className="overflow-x-auto"><table className="w-full font-body text-body-sm"><thead className="text-left text-light-on-surface-variant"><tr><th className="py-1 pr-2">Alert</th><th className="pr-2">Value</th><th className="pr-2">When</th><th>Now</th></tr></thead>
              <tbody>{a.latest.map((x, i) => { const [text, color] = ALERT_STATE[x.state] || [x.state, '']; return (
                <tr key={i} className="border-t border-light-outline-variant/60 align-top"><td className="py-1.5 pr-2"><b>{x.title}</b> <Sev s={x.severity} />{x.step && <div className="text-light-on-surface-variant">{x.step}</div>}</td><td className="pr-2 font-mono tabular-nums">{x.value}</td><td className="pr-2 whitespace-nowrap">{c.full(x.raised_at)}</td><td className={color}>{text}</td></tr>); })}</tbody></table></div>
          )}
        </Card>
      )}
      <p className="font-body text-body-sm text-light-on-surface-variant">Times are in {String(r.timezone || 'Asia/Kolkata').replace('Calcutta', 'Kolkata').replace(/_/g, ' ')} time.</p>
    </div>
  );
}
