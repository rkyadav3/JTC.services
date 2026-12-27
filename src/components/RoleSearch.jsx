// A role box that searches as you type (v0.12, Rules R24.1). No list to scroll: type "eng" and every kind of engineer
// shows; pick one, or keep your own words and pick the closest kind. Used on Register and by the team when onboarding.
import { useEffect, useId, useMemo, useRef, useState } from 'react';
import Icon from './Icon.jsx';
import { ROLE_CATS, SELF_CATS, inferRole, searchRoles } from '../lib/members.js';

const CAT_ICON = Object.fromEntries(Object.entries(ROLE_CATS).map(([k, c]) => [k, c.icon]));

// free: what they type is their role as it stands (the kind behind it is worked out from the words); suggestions only help
export default function RoleSearch({ value, onChange, id = 'role', autoFocus = false, label = 'Your role', placeholder = 'Type your role, for example PLC engineer, VFD repair, plant owner', free = false, showKind = true }) {
  const [q, setQ] = useState(value?.label || '');
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);
  const [own, setOwn] = useState(false); // typing a role of their own: pick the closest kind
  const list = useMemo(() => searchRoles(q), [q]);
  const lid = useId();
  const box = useRef(null);
  useEffect(() => {
    if (free) { if (value && value.label !== q.trim()) setQ(value.label); return; }
    setQ(value?.label || '');
  }, [value?.label]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    const out = (e) => { if (box.current && !box.current.contains(e.target)) setOpen(false); };
    document.addEventListener('mousedown', out); return () => document.removeEventListener('mousedown', out);
  }, []);
  const pick = (r) => { onChange({ label: r.label, cat: r.cat, type: r.type }); setQ(r.label); setOpen(false); setOwn(false); };
  const typed = q.trim();
  const rows = [...list, ...(!free && typed.length >= 3 && !list.some((r) => r.label.toLowerCase() === typed.toLowerCase()) ? [{ own: true }] : [])];

  function key(e) {
    if (!open && ['ArrowDown', 'ArrowUp'].includes(e.key)) { setOpen(true); return; }
    if (e.key === 'ArrowDown') { e.preventDefault(); setActive((a) => Math.min(a + 1, rows.length - 1)); }
    if (e.key === 'ArrowUp') { e.preventDefault(); setActive((a) => Math.max(a - 1, 0)); }
    if (e.key === 'Enter' && open && rows[active]) { e.preventDefault(); const r = rows[active]; if (r.own) { setOwn(true); setOpen(false); } else pick(r); }
    if (e.key === 'Escape') setOpen(false);
  }

  return (
    <div ref={box} className="relative flex flex-col gap-gutter-xs">
      <label htmlFor={id} className="jt-label">{label}</label>
      <div className="relative">
        <Icon name="search" className="absolute left-3 top-1/2 -translate-y-1/2 text-[20px] text-light-on-surface-variant pointer-events-none" />
        <input id={id} role="combobox" aria-expanded={open && rows.length > 0} aria-controls={lid} aria-autocomplete="list" autoComplete="off" autoFocus={autoFocus}
          value={q} placeholder={placeholder}
          onChange={(e) => { setQ(e.target.value); setOpen(true); setActive(0); setOwn(false); if (free) onChange(inferRole(e.target.value)); else if (value) onChange(null); }}
          onFocus={() => setOpen(true)} onBlur={() => setOpen(false)} onKeyDown={key} className="jt-input pl-10" />
      </div>
      {open && rows.length > 0 && (
        <ul id={lid} role="listbox" aria-label="Matching roles" className="absolute z-20 top-full mt-1 w-full max-h-80 overflow-y-auto rounded-md bg-light-surface-container-lowest border border-light-outline-variant soft-card-shadow py-1">
          {rows.map((r, i) => (
            <li key={r.own ? '__own' : `${r.type}-${r.label}`} role="option" aria-selected={i === active} onMouseEnter={() => setActive(i)}
              onMouseDown={(e) => { e.preventDefault(); if (r.own) { setOwn(true); setOpen(false); } else pick(r); }}
              className={`px-gutter-md py-1.5 cursor-pointer flex items-center justify-between gap-gutter-sm ${i === active ? 'bg-light-surface-container-low' : ''}`}>
              {r.own ? <span className="font-body text-body-md text-light-primary">Use “{typed}” as my role</span> : (
                <>
                  <span className="flex items-center gap-gutter-xs font-body text-body-md text-light-on-surface"><Icon name={CAT_ICON[r.cat]} className="text-[18px] text-light-on-surface-variant" />{r.label}</span>
                  <span className="font-label text-label-sm text-light-on-surface-variant shrink-0">{ROLE_CATS[r.cat].label}</span>
                </>
              )}
            </li>
          ))}
        </ul>
      )}
      {own && !value && (
        <fieldset className="rounded-lg bg-light-surface-container-low p-gutter-md flex flex-col gap-gutter-xs">
          <legend className="font-label text-label-md text-light-on-surface">Which is closest to “{typed}”?</legend>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-gutter-xs">
            {SELF_CATS.map((c) => (
              <button key={c} type="button" onClick={() => { onChange({ label: typed.slice(0, 120), cat: c, type: ROLE_CATS[c].type, own: true }); setOwn(false); }}
                className="text-left rounded border border-light-outline-variant bg-light-surface-container-lowest hover:border-light-primary px-gutter-sm py-1.5 font-body text-body-sm flex items-center gap-gutter-xs">
                <Icon name={CAT_ICON[c]} className="text-[18px] text-light-primary" />{ROLE_CATS[c].label}
              </button>
            ))}
          </div>
        </fieldset>
      )}
      {value && showKind && <p className="font-body text-body-sm text-light-on-surface-variant flex items-center gap-gutter-xs"><Icon name={CAT_ICON[value.cat]} className="text-[16px] text-light-primary" />You join as: <b className="text-light-on-surface">{ROLE_CATS[value.cat].label}</b></p>}
    </div>
  );
}
