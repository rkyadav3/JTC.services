import { STATUS, formatDateTime } from '../lib/format.js';
import { ShowMore } from './ShowMore.jsx';

export default function Timeline({ history = [] }) {
  if (!history.length) return null;
  return (
    <ShowMore items={history} label="steps">{(visible) => (
      <ol className="flex flex-col gap-gutter-sm border-l-2 border-light-outline-variant pl-gutter-md">
        {visible.map((h, i) => (
          <li key={i} className="relative">
            <span className="absolute -left-[23px] top-1.5 w-2.5 h-2.5 rounded-full bg-light-primary ring-4 ring-light-surface-container-lowest" />
            <p className="font-label text-label-md text-light-on-surface">{STATUS[h.status]?.label || h.status}</p>
            <p className="font-mono text-label-sm text-light-on-surface-variant tabular-nums">{formatDateTime(h.at)} · {h.byName}</p>
            {h.note && <p className="font-body text-body-sm text-light-on-surface-variant mt-0.5">{h.note}</p>}
          </li>
        ))}
      </ol>
    )}</ShowMore>
  );
}
