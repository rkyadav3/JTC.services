// Who sees it: the five kinds of business (Rules R17.1, R18.1). Used for offerings, sections, finance offers and listings.
import { AUDIENCES } from '../lib/offerings.js';

export default function AudiencePicker({ id, value, onChange, disabled, legend = 'Who sees it', hint }) {
  const all = value.length === AUDIENCES.length;
  return (
    <fieldset className="flex flex-col gap-gutter-xs" disabled={disabled}>
      <legend className="jt-label mb-gutter-xs">{legend}</legend>
      <div className="flex flex-wrap gap-gutter-sm">
        {AUDIENCES.map(([v, l]) => (
          <label key={v} htmlFor={`${id}-${v}`} className={`inline-flex items-center gap-gutter-xs rounded-full border px-gutter-md py-1.5 font-label text-label-md cursor-pointer ${value.includes(v) ? 'border-light-primary bg-light-surface-container-low text-light-primary' : 'border-light-outline-variant text-light-on-surface-variant'}`}>
            <input id={`${id}-${v}`} type="checkbox" className="rounded text-light-primary" checked={value.includes(v)}
              onChange={(e) => onChange(e.target.checked ? [...value, v] : value.filter((x) => x !== v))} />
            {l}
          </label>
        ))}
        {!disabled && (
          <button type="button" onClick={() => onChange(all ? [] : AUDIENCES.map(([v]) => v))} className="font-label text-label-md text-light-primary underline px-gutter-xs">
            {all ? 'Clear all' : 'Everyone'}
          </button>
        )}
      </div>
      {hint && <p className="font-body text-body-sm text-light-on-surface-variant">{hint}</p>}
    </fieldset>
  );
}
