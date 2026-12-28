// Popups (Modal) and side panels (Drawer) for the whole platform.
// Both render into <body> through a portal, so a parent with an animation or transform
// can never trap them: the dark overlay always covers the full screen, the popup stays centered,
// and only its body scrolls, so the title and the form's buttons always show.
import { useEffect, useRef } from 'react';
import { createPortal } from 'react-dom';
import Icon from './Icon.jsx';

let openCount = 0; // popups open at once (a popup can open over a side panel)

function useOverlay(open, onClose, panelRef) {
  const closeRef = useRef(onClose);
  closeRef.current = onClose;
  useEffect(() => {
    if (!open) return undefined;
    const before = document.activeElement;
    const onKey = (e) => { if (e.key === 'Escape') { e.stopPropagation(); closeRef.current?.(); } };
    document.addEventListener('keydown', onKey);
    openCount += 1;
    if (openCount === 1) {
      const gap = window.innerWidth - document.documentElement.clientWidth; // keep the page from shifting when its scrollbar hides
      document.body.style.overflow = 'hidden';
      if (gap > 0) document.body.style.paddingRight = `${gap}px`;
    }
    // Focus the popup itself unless something inside already has focus
    const t = setTimeout(() => { if (panelRef.current && !panelRef.current.contains(document.activeElement)) panelRef.current.focus({ preventScroll: true }); }, 0);
    return () => {
      clearTimeout(t);
      document.removeEventListener('keydown', onKey);
      openCount -= 1;
      if (openCount === 0) { document.body.style.overflow = ''; document.body.style.paddingRight = ''; }
      if (before && typeof before.focus === 'function' && document.contains(before)) before.focus({ preventScroll: true });
    };
  }, [open, panelRef]);
}

function Header({ title, onClose }) {
  return (
    <div className="shrink-0 flex items-start justify-between gap-gutter-md border-b border-light-outline-variant px-gutter-lg sm:px-gutter-xl py-gutter-md">
      <h3 className="font-title text-title-lg text-light-on-surface min-w-0 break-words">{title}</h3>
      <button type="button" onClick={onClose} aria-label="Close" className="shrink-0 -mr-1 p-1 rounded text-light-on-surface-variant hover:text-light-on-surface hover:bg-light-surface-container-low">
        <Icon name="close" className="text-[22px]" />
      </button>
    </div>
  );
}

export default function Drawer({ open, title, onClose, children, footer, wide = false }) {
  const panel = useRef(null);
  useOverlay(open, onClose, panel);
  if (!open) return null;
  return createPortal(
    <div className="jt-overlay fixed inset-0 z-[45] bg-light-scrim/40 flex justify-end animate-fade-in" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div ref={panel} tabIndex={-1} role="dialog" aria-modal="true" aria-label={typeof title === 'string' ? title : undefined}
        className={`w-full ${wide ? 'max-w-2xl' : 'max-w-md'} h-[100dvh] bg-light-surface-container-lowest soft-card-shadow flex flex-col animate-slide-in-right outline-none`}>
        <Header title={title} onClose={onClose} />
        <div className="jt-popup-body flex-1 min-h-0 overflow-y-auto overscroll-contain px-gutter-lg sm:px-gutter-xl py-gutter-lg flex flex-col gap-gutter-md">{children}</div>
        {footer && <div className="shrink-0 border-t border-light-outline-variant px-gutter-lg sm:px-gutter-xl py-gutter-md">{footer}</div>}
      </div>
    </div>,
    document.body,
  );
}

// footer: buttons kept below the scrolling body, never over it, so the last line of text is always readable (v0.14.1)
export function Modal({ open, title, onClose, children, wide = false, footer = null }) {
  const panel = useRef(null);
  useOverlay(open, onClose, panel);
  if (!open) return null;
  return createPortal(
    <div className="jt-overlay fixed inset-0 z-[46] bg-light-scrim/40 flex items-end sm:items-center justify-center sm:p-gutter-md animate-fade-in" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div ref={panel} tabIndex={-1} role="dialog" aria-modal="true" aria-label={typeof title === 'string' ? title : undefined}
        className={`w-full ${wide ? 'sm:max-w-2xl' : 'sm:max-w-lg'} max-h-[92dvh] sm:max-h-[calc(100dvh-48px)] bg-light-surface-container-lowest rounded-t-lg sm:rounded-lg soft-card-shadow flex flex-col animate-fade-up outline-none`}>
        <Header title={title} onClose={onClose} />
        <div className={`jt-popup-body jt-modal-body flex-1 min-h-0 overflow-y-auto overscroll-contain px-gutter-lg sm:px-gutter-xl pt-gutter-lg ${footer ? "pb-gutter-xl" : "pb-gutter-lg"} flex flex-col gap-gutter-md [&>*]:shrink-0`}>{children}</div>
        {footer && <div className="shrink-0 border-t border-light-outline-variant px-gutter-lg sm:px-gutter-xl py-gutter-md pb-[max(16px,env(safe-area-inset-bottom))] flex flex-wrap items-center justify-end gap-gutter-sm bg-light-surface-container-lowest rounded-b-lg">{footer}</div>}
      </div>
    </div>,
    document.body,
  );
}
