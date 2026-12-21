export default function Segmented({ value, onChange, options }) {
  return (
    <div role="tablist" className="flex flex-wrap items-center gap-gutter-xs bg-light-surface-container-low p-1 rounded">
      {options.map(([v, label]) => (
        <button key={v} type="button" role="tab" aria-selected={value === v} onClick={() => onChange(v)}
          className={`px-gutter-md py-1.5 rounded-sm font-label text-label-sm transition-colors duration-state-change ${value === v ? 'bg-light-surface-container-lowest text-light-on-surface soft-card-shadow' : 'text-light-on-surface-variant hover:text-light-on-surface'}`}>
          {label}
        </button>
      ))}
    </div>
  );
}
