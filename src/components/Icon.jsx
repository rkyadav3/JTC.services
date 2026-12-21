export default function Icon({ name, className = 'text-[18px]', fill = false }) {
  return (
    <span className={`material-symbols-outlined ${className}`} aria-hidden="true" style={fill ? { fontVariationSettings: "'FILL' 1" } : undefined}>
      {name}
    </span>
  );
}
