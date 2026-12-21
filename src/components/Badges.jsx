import { STATUS, PILLAR_LABEL } from '../lib/format.js';

const TONES = {
  neutral: 'bg-light-surface-container-high text-light-on-surface',
  info: 'bg-light-tertiary-container text-light-on-tertiary-container',
  teal: 'bg-light-secondary-container text-light-on-secondary-container',
  success: 'bg-success/10 text-success',
  error: 'bg-light-error-container text-light-on-error-container',
  muted: 'bg-light-surface-container-low text-light-on-surface-variant',
  warning: 'bg-warning/10 text-warning',
};

export function StatusBadge({ status }) {
  const s = STATUS[status] || { label: status, tone: 'neutral' };
  return (
    <span className={`inline-flex items-center gap-1.5 px-gutter-sm py-0.5 rounded-full font-label text-label-sm whitespace-nowrap ${TONES[s.tone]}`}>
      <span className="inline-block w-1.5 h-1.5 rounded-full bg-current opacity-70" />
      {s.label}
    </span>
  );
}

const PILLAR_TONES = {
  grow: 'bg-light-error-container text-light-on-error-container',
  run: 'bg-light-secondary-container text-light-on-secondary-container',
  visibility: 'bg-light-tertiary-container text-light-on-tertiary-container',
  finance: 'bg-light-surface-container-high text-light-on-surface',
};

export function PillarChip({ pillar }) {
  return <span className={`px-gutter-sm py-0.5 rounded-full font-label text-label-sm whitespace-nowrap ${PILLAR_TONES[pillar] || ''}`}>{PILLAR_LABEL[pillar] || pillar}</span>;
}

export function DemoBadge({ children = 'Sample data' }) {
  return (
    <span title="Shown for layout only. Not live plant data."
      className="inline-flex items-center gap-1 px-gutter-sm py-0.5 rounded-full border border-dashed border-light-outline text-light-on-surface-variant font-mono text-label-sm">
      {children}
    </span>
  );
}
