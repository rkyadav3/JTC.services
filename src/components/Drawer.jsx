import { useEffect } from 'react';
import Icon from './Icon.jsx';

export default function Drawer({ open, title, onClose, children, footer, wide = false }) {
  useEffect(() => {
    if (!open) return undefined;
    const onKey = (e) => e.key === 'Escape' && onClose();
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [open, onClose]);
  if (!open) return null;
  return (
    <div className="fixed inset-0 z-40 bg-light-scrim/40 flex justify-end animate-fade-in" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div role="dialog" aria-modal="true" aria-label={title}
        className={`w-full ${wide ? 'max-w-2xl' : 'max-w-md'} bg-light-surface-container-lowest h-full p-gutter-lg sm:p-gutter-xl soft-card-shadow flex flex-col gap-gutter-lg animate-slide-in-right overflow-y-auto`}>
        <div className="flex items-center justify-between border-b border-light-outline-variant pb-gutter-md">
          <h3 className="font-title text-title-lg text-light-on-surface">{title}</h3>
          <button type="button" onClick={onClose} aria-label="Close" className="p-1 text-light-on-surface-variant hover:text-light-on-surface">
            <Icon name="close" className="text-[20px]" />
          </button>
        </div>
        <div className="flex-1 flex flex-col gap-gutter-md">{children}</div>
        {footer}
      </div>
    </div>
  );
}

export function Modal({ open, title, onClose, children }) {
  useEffect(() => {
    if (!open) return undefined;
    const onKey = (e) => e.key === 'Escape' && onClose();
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [open, onClose]);
  if (!open) return null;
  return (
    <div className="fixed inset-0 z-40 bg-light-scrim/40 flex items-end sm:items-center justify-center p-gutter-md animate-fade-in" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div role="dialog" aria-modal="true" aria-label={title} className="w-full max-w-lg jt-card p-gutter-lg sm:p-gutter-xl flex flex-col gap-gutter-md animate-fade-up max-h-[90vh] overflow-y-auto">
        <div className="flex items-center justify-between border-b border-light-outline-variant pb-gutter-sm">
          <h3 className="font-title text-title-lg text-light-on-surface">{title}</h3>
          <button type="button" onClick={onClose} aria-label="Close" className="p-1 text-light-on-surface-variant hover:text-light-on-surface">
            <Icon name="close" className="text-[20px]" />
          </button>
        </div>
        {children}
      </div>
    </div>
  );
}
