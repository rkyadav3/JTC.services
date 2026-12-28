// Graphs for a machine report (R29): a line over time and columns over time, drawn at their size on screen,
// readable with a mouse, a finger or the arrow keys. Run is teal, so the line is teal; limits are dashed red.
import { useEffect, useRef, useState } from 'react';

function useWidth() {
  const ref = useRef(null);
  const [w, setW] = useState(0);
  useEffect(() => {
    const el = ref.current;
    if (!el) return undefined;
    const read = () => setW(Math.round(el.clientWidth));
    read();
    if (typeof ResizeObserver === 'undefined') return undefined;
    const ro = new ResizeObserver(read); ro.observe(el);
    return () => ro.disconnect();
  }, []);
  return [ref, w];
}

export function niceTicks(lo, hi, about = 4) {
  if (!(hi > lo)) { const pad = Math.abs(lo) * 0.1 || 1; lo -= pad; hi += pad; }
  const raw = (hi - lo) / about; const mag = 10 ** Math.floor(Math.log10(raw));
  const step = [1, 2, 2.5, 5, 10].map((m) => m * mag).find((s) => s >= raw * 0.999);
  const out = [];
  for (let v = Math.ceil(lo / step - 1e-9) * step; v <= hi + step * 1e-6; v += step) out.push(+v.toFixed(10));
  return out;
}

const PAD = { top: 12, right: 12, bottom: 26, left: 46 };
export const num = (v) => (Math.abs(v) >= 10000 ? new Intl.NumberFormat('en-IN', { notation: 'compact', maximumFractionDigits: 1 }).format(v) : Number(v).toLocaleString('en-IN', { maximumFractionDigits: 3 }));

function Plot({ n, height, xAt, label, tip, children }) {
  const [ref, w] = useWidth();
  const [i, setI] = useState(null);
  const inner = Math.max(0, w - PAD.left - PAD.right);
  const x = (k) => PAD.left + xAt(k, inner);
  const nearest = (e) => {
    const px = e.clientX - ref.current.getBoundingClientRect().left;
    let best = 0;
    for (let k = 1; k < n; k++) if (Math.abs(x(k) - px) < Math.abs(x(best) - px)) best = k;
    setI(best);
  };
  const keys = (e) => {
    const to = { ArrowLeft: (i ?? n) - 1, ArrowRight: (i ?? -1) + 1, Home: 0, End: n - 1 }[e.key];
    if (to !== undefined) { e.preventDefault(); setI(Math.max(0, Math.min(n - 1, to))); } else if (e.key === 'Escape') setI(null);
  };
  const cur = i != null && i < n ? i : null;
  const left = cur == null ? 0 : x(cur);
  return (
    <div className="relative w-full" ref={ref} style={{ height }}>
      {w > 0 && (
        <svg width={w} height={height} role="img" aria-label={`${label}. Use the left and right arrow keys to read the values.`} tabIndex={0} className="rc outline-none focus-visible:ring-2 focus-visible:ring-light-primary rounded"
          onPointerMove={nearest} onPointerDown={nearest} onPointerLeave={(e) => e.pointerType === 'mouse' && setI(null)} onKeyDown={keys} onBlur={() => setI(null)}>
          {children({ w, inner, x, cur })}
        </svg>
      )}
      <div role="status" aria-live="polite">
        {cur != null && (
          <div className="absolute top-1 z-[1] pointer-events-none rounded-md bg-light-inverse-surface text-light-inverse-on-surface px-gutter-sm py-1.5 font-body text-body-sm flex flex-col shadow-lg whitespace-nowrap"
            style={left > w / 2 ? { right: w - left + 10 } : { left: left + 10 }}>{tip(cur)}</div>
        )}
      </div>
    </div>
  );
}

function Axis({ ticks, y, w }) {
  return ticks.map((t) => <g key={t}><line className="rc-grid" x1={PAD.left} x2={w - PAD.right} y1={y(t)} y2={y(t)} /><text className="rc-tick" x={PAD.left - 8} y={y(t) + 4} textAnchor="end">{num(t)}</text></g>);
}
function TimeTicks({ ticks, x, height, w }) {
  let last = -Infinity;
  return ticks.map(({ i, text }) => {
    const half = text.length * 3.6; const at = Math.min(Math.max(x(i), PAD.left + half - 8), w - half - 2);
    if (at - half < last + 10) return null;
    last = at + half;
    return <text key={i} className="rc-tick" x={at} y={height - 7} textAnchor="middle">{text}</text>;
  });
}

// One measurement over time: the average as a line, lowest to highest as a soft band, limits as dashed lines
export function TimeLine({ points, limits, unit, timeTicks, timeOf, label, noun = 'reading', joined, height = 210 }) {
  const seen = points.filter((p) => p.readings);
  const lines = (limits || []).filter((l) => l.op !== '==' && l.op !== '!=');
  const all = [...seen.flatMap((p) => [p.lowest, p.highest]), ...lines.map((l) => l.value)];
  let lo = Math.min(...all); let hi = Math.max(...all);
  const room = (hi - lo) * 0.16 || Math.abs(hi) * 0.1 || 1;
  lo = Math.max(lo >= 0 ? 0 : -Infinity, lo - room); hi += room;
  if (unit === '%' && Math.max(...all) <= 100) hi = Math.min(hi, 100);
  const ticks = niceTicks(lo, hi);
  const h = height - PAD.top - PAD.bottom;
  const y = (v) => PAD.top + (1 - (v - lo) / (hi - lo)) * h;
  const u = unit ? (unit === '%' ? '%' : ` ${unit}`) : '';
  const runs = [];
  points.forEach((p, i) => { if (!p.readings) return; const r = runs.at(-1); if (r && (joined || r.at(-1) === i - 1)) r.push(i); else runs.push([i]); });
  const lastI = runs.at(-1)?.at(-1);
  return (
    <Plot n={points.length} height={height} label={label} xAt={(i, inner) => (points.length > 1 ? (i / (points.length - 1)) * inner : inner / 2)}
      tip={(i) => { const p = points[i]; return <><b>{p.readings ? `${num(p.average)}${u}` : `No ${noun}s`}</b><span>{timeOf(p.at)}</span>{p.readings > 1 && p.lowest !== p.highest && <span>{num(p.lowest)} to {num(p.highest)}{u}</span>}{p.readings > 0 && <span>{p.readings.toLocaleString('en-IN')} {noun}{p.readings === 1 ? '' : 's'}</span>}</>; }}>
      {({ w, x, cur }) => (
        <>
          {lines.filter((l) => !l.only).map((l, i) => { const at = y(l.value); const up = l.op.startsWith('>'); return <rect key={i} className="rc-past" x={PAD.left} width={w - PAD.left - PAD.right} y={up ? PAD.top : at} height={Math.max(0, up ? at - PAD.top : PAD.top + h - at)} />; })}
          <Axis ticks={ticks} y={y} w={w} />
          <TimeTicks ticks={timeTicks} x={x} height={height} w={w} />
          {lines.map((l, i) => { const at = y(l.value); const up = l.op.startsWith('>'); return <g key={i}><line className="rc-limit" x1={PAD.left} x2={w - PAD.right} y1={at} y2={at} /><text className="rc-limit-t" x={PAD.left + 6} y={up ? at - 5 : at + 14}>Limit {num(l.value)}{u}{l.only ? ` ${l.only}` : ''}</text></g>; })}
          {runs.map((r) => r.length > 1 && <path key={`b${r[0]}`} className="rc-band" d={`M${r.map((i) => `${x(i)},${y(points[i].highest)}`).join('L')}L${[...r].reverse().map((i) => `${x(i)},${y(points[i].lowest)}`).join('L')}Z`} />)}
          {runs.map((r) => (r.length > 1 ? <polyline key={r[0]} className="rc-line" points={r.map((i) => `${x(i)},${y(points[i].average)}`).join(' ')} /> : <circle key={r[0]} className="rc-dot" cx={x(r[0])} cy={y(points[r[0]].average)} r="4" />))}
          {cur != null && <line className="rc-cross" x1={x(cur)} x2={x(cur)} y1={PAD.top} y2={PAD.top + h} />}
          {lastI !== undefined && cur == null && <circle className="rc-dot" cx={x(lastI)} cy={y(points[lastI].average)} r="5" />}
          {cur != null && points[cur].readings > 0 && <circle className="rc-dot" cx={x(cur)} cy={y(points[cur].average)} r="5" />}
        </>
      )}
    </Plot>
  );
}

// How many per slice of time, as columns
export function Columns({ slices, timeTicks, rangeOf, label, one, many, height = 170 }) {
  const top = Math.max(1, ...slices.map((s) => s.count));
  const ticks = niceTicks(0, top, 3).filter(Number.isInteger);
  if (ticks.length > 1 && ticks.at(-1) < top) ticks.push(ticks.at(-1) + ticks[1]);
  const h = height - PAD.top - PAD.bottom; const hi = Math.max(top, ticks.at(-1) || 1);
  const y = (v) => PAD.top + (1 - v / hi) * h;
  return (
    <Plot n={slices.length} height={height} label={label} xAt={(i, inner) => ((i + 0.5) / slices.length) * inner}
      tip={(i) => <><b>{slices[i].count} {slices[i].count === 1 ? one : many}</b><span>{rangeOf(slices[i])}</span></>}>
      {({ w, inner, x, cur }) => {
        const bw = Math.min(24, Math.max(3, inner / slices.length - 4));
        return (
          <>
            <Axis ticks={ticks} y={y} w={w} />
            <TimeTicks ticks={timeTicks} x={x} height={height} w={w} />
            {slices.map((s, i) => { if (!s.count) return null; const t = y(s.count); const b = y(0); const l = x(i) - bw / 2; const r = Math.min(4, bw / 2, b - t); return <path key={i} className={`rc-col${cur === i ? ' on' : ''}`} d={`M${l},${b}V${t + r}Q${l},${t} ${l + r},${t}H${l + bw - r}Q${l + bw},${t} ${l + bw},${t + r}V${b}Z`} />; })}
          </>
        );
      }}
    </Plot>
  );
}
