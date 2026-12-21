export function Field({ label, htmlFor, error, children, aside, hint }) {
  return (
    <div className="flex flex-col gap-gutter-xs">
      <div className="flex items-center justify-between gap-gutter-sm">
        {label && <label htmlFor={htmlFor} className="jt-label">{label}</label>}
        {aside}
      </div>
      {children}
      {hint && !error && <p className="font-body text-body-sm text-light-on-surface-variant">{hint}</p>}
      {error && <p className="font-body text-body-sm text-light-error" role="alert">{error}</p>}
    </div>
  );
}

export function FormError({ error }) {
  if (!error) return null;
  return (
    <div role="alert" className="rounded bg-light-error-container text-light-on-error-container p-gutter-md flex items-start gap-gutter-sm animate-fade-up">
      <span className="material-symbols-outlined text-[20px] shrink-0" aria-hidden="true">error</span>
      <span className="font-body text-body-sm">{error}</span>
    </div>
  );
}
