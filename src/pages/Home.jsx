import { useCallback, useEffect, useRef, useState } from 'react';
import { Link, Navigate, useNavigate, useSearchParams } from 'react-router-dom';
import Icon from '../components/Icon.jsx';
import { ApprovalBanner, UserMenu } from '../components/PortalHeader.jsx';
import { useToast } from '../components/Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { adminResetContent, adminSaveContent, getContent } from '../lib/db.js';
import { canOpen } from '../lib/offerings.js';
import { lastSectionKey } from '../components/Division.jsx';
import { PageContentProvider } from '../lib/pageContent.jsx';
import EditPen from '../components/EditPen.jsx';

const ORDER = ['grow', 'run', 'visibility', 'finance'];
const QUADRANT = {
  grow: { bg: 'bg-light-primary text-light-on-primary', soft: 'text-light-on-primary-container', accent: 'text-light-primary' },
  run: { bg: 'bg-light-secondary text-light-on-secondary', soft: 'text-light-secondary-container', accent: 'text-light-secondary' },
  visibility: { bg: 'bg-light-tertiary text-light-on-tertiary', soft: 'text-light-on-tertiary-container', accent: 'text-light-tertiary' },
  finance: { bg: 'bg-light-inverse-surface text-light-inverse-on-surface', soft: 'text-light-inverse-primary', accent: 'text-light-primary' },
};

const clone = (x) => JSON.parse(JSON.stringify(x));

export default function Home() {
  return <PageContentProvider pageKey="home"><HomePage /></PageContentProvider>;
}

function HomePage() {
  const { user } = useAuth();
  const toast = useToast();
  const navigate = useNavigate();
  const [params, setParams] = useSearchParams();
  // Each business sees only the sections open to its type (Rules R17)
  const OPEN = ORDER.filter((id) => canOpen(user, id));
  const active = OPEN.includes(params.get('pillar')) ? params.get('pillar') : null;
  const [pillars, setPillars] = useState(null);
  const [error, setError] = useState('');
  const [editing, setEditing] = useState(false);
  const [dirty, setDirty] = useState(false);
  const [saving, setSaving] = useState(false);
  const [dropActive, setDropActive] = useState(false);
  const drag = useRef(null);
  const isAdmin = user?.role === 'superadmin';
  const autoSave = isAdmin && user?.preferences?.autoSave !== false;

  useEffect(() => {
    getContent().then((p) => { if (p) setPillars(p); else setError('The landing page content is missing. Run the SQL in supabase/migrations.'); }).catch((e) => setError(e.message));
  }, []);

  // A section opens its full page straight away. While the Superadmin edits the layout, it opens here to edit.
  const openPillar = (id) => { if (id && !editing) navigate(`/${id}`); else setParams(id ? { pillar: id } : {}); };

  const save = useCallback(async (next, quiet = false) => {
    setSaving(true);
    try {
      await adminSaveContent(next);
      setDirty(false);
      if (!quiet) toast('Layout saved and published.');
    } catch (e) {
      toast(e.message, 'error');
    } finally {
      setSaving(false);
    }
  }, [toast]);

  // Auto-save edits (Profile > "Superadmin Drag-and-Drop Auto-Save")
  const autoTimer = useRef(null);
  useEffect(() => {
    if (!editing || !dirty || !autoSave) return undefined;
    clearTimeout(autoTimer.current);
    autoTimer.current = setTimeout(() => save(pillars, true), 800);
    return () => clearTimeout(autoTimer.current);
  }, [pillars, dirty, editing, autoSave, save]);

  function mutate(fn) {
    setPillars((prev) => { const next = clone(prev); fn(next); return next; });
    setDirty(true);
  }

  function toggleEditing() {
    if (editing) {
      if (dirty && !autoSave) save(pillars);
      setEditing(false);
      toast('Returned to Visitor View.');
    } else {
      setEditing(true);
      if (!active) openPillar('grow');
      toast('Superadmin mode on: drag Cards or Text Boxes and click text to edit.');
    }
  }

  function addModule(type) {
    if (!active) return;
    mutate((p) => {
      p[active].modules.push(type === 'card'
        ? { id: `${active}-${Date.now()}`, type: 'card', title: 'New Capability Card', subtitle: 'Click to edit subtitle', body: 'Describe this service, product or capability.', tag: 'NEW' }
        : { id: `${active}-${Date.now()}`, type: 'textbox', title: 'New Text Box', body: 'Click to write supporting copy for this pillar.' });
    });
    toast(type === 'card' ? 'Card added.' : 'Text box added.');
  }

  async function resetLayout() {
    if (!window.confirm('Reset all four pillar pages to the original layout? Your edits will be lost.')) return;
    try {
      const p = await adminResetContent();
      setPillars(p); setDirty(false);
      toast('Layout reset to defaults.');
    } catch (e) { toast(e.message, 'error'); }
  }

  function onDropCanvas(e) {
    e.preventDefault();
    setDropActive(false);
    if (drag.current?.source === 'palette') addModule(drag.current.type);
    drag.current = null;
  }

  function onDropModule(e, toIndex) {
    e.preventDefault(); e.stopPropagation();
    setDropActive(false);
    const d = drag.current;
    if (d?.source === 'reorder' && d.from !== toIndex) {
      mutate((p) => { const m = p[active].modules; const [moved] = m.splice(d.from, 1); m.splice(toIndex, 0, moved); });
      toast('Module reordered.');
    } else if (d?.source === 'palette') addModule(d.type);
    drag.current = null;
  }

  if (error) return <div className="min-h-screen flex items-center justify-center p-section"><p className="max-w-md text-center font-body text-body-md text-light-error">{error}</p></div>;

  const pillar = active && pillars ? pillars[active] : null;
  const divisionPath = `/${active}`;
  const offeringsPath = `/${active}/offerings`;

  // The four-section page shows until a business has picked a section once; after that it opens that
  // section, where tabs switch between sections. ?choose=1 still shows this page.
  let last = null;
  try { last = localStorage.getItem(lastSectionKey(user)); } catch { /* private mode */ }
  if (['customer', 'provider'].includes(user?.role) && last && OPEN.includes(last) && !params.get('choose') && !active) {
    return <Navigate to={`/${last}`} replace />;
  }

  return (
    <div className="min-h-screen flex flex-col">
      {/* Floating sign-in / account cluster */}
      <div className="fixed top-gutter-md right-gutter-md z-30 flex items-center gap-gutter-sm">
        {isAdmin && (
          <>
            {editing && <span className="hidden sm:inline-flex items-center gap-1 px-gutter-sm py-1 rounded-full bg-light-primary-container text-light-on-primary font-mono text-label-sm">EDITING{saving ? ' · SAVING' : dirty ? ' · UNSAVED' : ''}</span>}
            <button type="button" onClick={toggleEditing}
              className={`inline-flex items-center gap-1.5 px-gutter-md py-1.5 min-h-10 rounded-full font-label text-label-md soft-card-shadow transition-[background-color,transform] duration-state-change hover:-translate-y-0.5 ${editing ? 'bg-light-primary text-light-on-primary' : 'bg-light-surface-container-lowest/95 backdrop-blur-sm text-light-on-surface border border-light-outline-variant'}`}>
              <Icon name={editing ? 'visibility' : 'edit_square'} />
              <span>{editing ? 'Exit Superadmin' : 'Superadmin Mode'}</span>
            </button>
          </>
        )}
        <div className="bg-light-surface-container-lowest/95 backdrop-blur-sm rounded-full soft-card-shadow"><UserMenu /></div>
      </div>

      {/* Superadmin palette */}
      {editing && (
        <aside aria-label="Superadmin page builder" className="bg-light-surface-container-low border-b border-light-outline-variant relative z-20 animate-fade-in">
          <div className="max-w-7xl mx-auto px-gutter-md md:px-page-margin py-gutter-md pt-20 lg:pt-gutter-md lg:pr-[420px] flex flex-wrap items-center justify-between gap-gutter-md">
            <div className="flex flex-wrap items-center gap-gutter-md">
              <div className="flex items-center gap-gutter-sm pr-gutter-md border-r border-light-outline-variant">
                <Icon name="drag_indicator" className="text-light-primary text-[20px]" />
                <div>
                  <p className="font-label text-label-lg text-light-on-surface">Drag Components onto Active Page</p>
                  <p className="font-body text-body-sm text-light-on-surface-variant">Drop a Card or Text Box below, or click any text to edit inline.</p>
                </div>
              </div>
              {[['card', 'view_agenda', 'Card Module', 'text-light-primary', 'hover:border-light-primary'], ['textbox', 'text_fields', 'Text Box', 'text-light-secondary', 'hover:border-light-secondary']].map(([type, icon, label, tone, hover]) => (
                <div key={type} draggable role="button" tabIndex={0}
                  onDragStart={(e) => { drag.current = { source: 'palette', type }; e.dataTransfer.effectAllowed = 'copy'; e.dataTransfer.setData('text/plain', type); }}
                  onClick={() => addModule(type)} onKeyDown={(e) => (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), addModule(type))}
                  className={`inline-flex items-center gap-gutter-sm px-gutter-md py-gutter-sm rounded-DEFAULT bg-light-surface-container-lowest border border-light-outline-variant text-light-on-surface cursor-grab active:cursor-grabbing transition-colors duration-state-change soft-card-shadow ${hover}`}>
                  <Icon name={icon} className={`${tone} text-[18px]`} />
                  <span className="font-label text-label-md">{label}</span>
                  <span className="font-mono text-label-sm text-light-on-surface-variant">+ Drag</span>
                </div>
              ))}
            </div>
            <div className="flex items-center gap-gutter-sm">
              <button type="button" onClick={resetLayout} className="inline-flex items-center gap-1.5 px-gutter-md py-gutter-sm rounded-DEFAULT text-light-on-surface-variant hover:text-light-primary hover:bg-light-surface-container-lowest font-label text-label-md transition-colors duration-state-change">
                <Icon name="restart_alt" className="text-[16px]" /><span>Reset Layout</span>
              </button>
              {!autoSave && (
                <button type="button" disabled={!dirty || saving} onClick={() => save(pillars)} className="jt-btn-secondary">
                  <Icon name="save" className="text-[16px]" /><span>Save Layout</span>
                </button>
              )}
              <button type="button" onClick={toggleEditing} className="inline-flex items-center gap-1.5 px-gutter-md py-gutter-sm rounded-DEFAULT bg-light-primary text-light-on-primary font-label text-label-md hover:bg-light-primary-container transition-colors duration-state-change">
                <Icon name="check" className="text-[16px]" /><span>Done Editing</span>
              </button>
            </div>
          </div>
        </aside>
      )}

      <main className="flex-1 w-full flex flex-col">
        {!pillars ? (
          <div className="min-h-screen grid grid-cols-1 md:grid-cols-2 md:grid-rows-2">
            {ORDER.map((id) => <div key={id} className={`${QUADRANT[id].bg} opacity-90 min-h-[260px]`} />)}
          </div>
        ) : !pillar ? (
          <section className={`w-full min-h-screen grid grid-cols-1 ${OPEN.length > 1 ? 'md:grid-cols-2' : ''} ${OPEN.length > 2 ? 'md:grid-rows-2' : ''}`}>
            {OPEN.length === 0 && <div className="p-section flex flex-col gap-gutter-sm max-w-xl"><ApprovalBanner /><h2 className="font-headline text-headline-md">No sections are open to your account yet</h2><p className="font-body text-body-md text-light-on-surface-variant">Message Jaipur Technology and we will set up what your business needs.</p></div>}
            {OPEN.map((id, i) => {
              const p = pillars[id];
              const q = QUADRANT[id];
              const n = p.modules.length;
              return (
                <div key={id} role="button" tabIndex={0} onClick={() => openPillar(id)}
                  onKeyDown={(e) => (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), openPillar(id))}
                  style={{ animationDelay: `${i * 60}ms` }}
                  className={`${q.bg} p-gutter-xl md:p-section flex flex-col justify-between gap-gutter-lg cursor-pointer transition-opacity duration-state-change hover:opacity-95 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-[-4px] focus-visible:outline-white min-h-[260px] animate-fade-in`}>
                  <div className="flex items-center gap-gutter-sm">
                    {i === 0 && <img src="/logo.png" alt="Jaipur Technology logo" className="w-9 h-9 rounded-sm object-cover mr-gutter-xs" />}
                    <Icon name={p.icon} className="text-[32px]" />
                    <span className={`font-mono text-label-sm tabular-nums ${q.soft}`}>{n} {n === 1 ? 'item' : 'items'}</span>
                  </div>
                  <div className="flex flex-col gap-gutter-sm max-w-lg">
                    <h2 className="font-display text-display-lg-mobile md:text-display-lg">{p.name}</h2>
                    <p className="font-title text-title-lg text-pretty">{p.tagline}</p>
                    <p className={`font-body text-body-md text-pretty ${q.soft}`}>{p.blurb}</p>
                  </div>
                  <div className="flex items-center gap-gutter-sm">
                    <span className="font-label text-label-lg">Open {p.name}</span>
                    <Icon name="arrow_forward" className="text-[20px]" />
                  </div>
                </div>
              );
            })}
          </section>
        ) : (
          <section className={`max-w-7xl w-full mx-auto px-gutter-md md:px-page-margin ${editing ? 'pt-gutter-xl' : 'pt-24'} pb-gutter-xl md:pb-section flex flex-col gap-gutter-xl animate-fade-up`}>
            <div className="flex flex-col gap-gutter-md">
              <div className="flex flex-wrap items-center justify-between gap-gutter-md">
                <button type="button" onClick={() => openPillar(null)} className="jt-btn-secondary">
                  <Icon name="arrow_back" /><span>All Sections</span>
                </button>
                <nav aria-label="Pillars" className="flex flex-wrap items-center gap-gutter-xs bg-light-surface-container-low p-1 rounded">
                  {OPEN.map((id) => (
                    <button key={id} type="button" onClick={() => openPillar(id)}
                      className={`px-gutter-md py-1.5 rounded-sm font-label text-label-sm transition-colors duration-state-change ${id === active ? 'bg-light-surface-container-lowest text-light-primary soft-card-shadow' : 'text-light-on-surface-variant hover:text-light-on-surface'}`}>
                      {pillars[id].name}
                    </button>
                  ))}
                </nav>
              </div>
              <div className="jt-card p-gutter-lg md:p-gutter-xl flex flex-col md:flex-row md:items-center justify-between gap-gutter-lg">
                <div className="flex items-start gap-gutter-md">
                  <div className={`w-12 h-12 rounded-md bg-light-surface-container-low flex items-center justify-center shrink-0 ${QUADRANT[active].accent}`}>
                    <Icon name={pillar.icon} className="text-[28px]" />
                  </div>
                  <div className="flex flex-col gap-gutter-xs">
                    <h1 className="font-headline text-headline-lg text-light-on-surface">{pillar.name}</h1>
                    <Editable as="p" editing={editing} value={pillar.tagline} onChange={(v) => mutate((p) => { p[active].tagline = v; })} className={`font-title text-title-lg ${QUADRANT[active].accent}`} />
                    <Editable as="p" editing={editing} value={pillar.summary} onChange={(v) => mutate((p) => { p[active].summary = v; })} className="font-body text-body-md text-light-on-surface-variant max-w-prose" />
                  </div>
                </div>
                <div className="flex flex-wrap items-center gap-gutter-sm shrink-0">
                  <Link to={divisionPath} className="jt-btn-secondary">
                    <span>Open Full Division Page</span><Icon name="open_in_new" />
                  </Link>
                  <button type="button" onClick={() => navigate(offeringsPath)} className="jt-btn-primary text-label-lg">
                    <Editable as="span" editing={editing} value={pillar.cta} onChange={(v) => mutate((p) => { p[active].cta = v; })} />
                  </button>
                </div>
              </div>
            </div>

            <div onDragOver={(e) => { if (editing) { e.preventDefault(); setDropActive(true); } }} onDragLeave={() => setDropActive(false)} onDrop={onDropCanvas}
              className={`grid grid-cols-1 md:grid-cols-2 gap-gutter-lg min-h-[240px] rounded-lg transition-colors duration-state-change ${dropActive ? 'drop-zone-active' : ''}`}>
              {pillar.modules.map((mod, index) => (
                <ModuleBlock key={mod.id} mod={mod} index={index} editing={editing} accent={QUADRANT[active].accent}
                  onDragStart={(e) => { drag.current = { source: 'reorder', from: index }; e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', String(index)); }}
                  onDrop={(e) => onDropModule(e, index)}
                  onDelete={() => { mutate((p) => { p[active].modules.splice(index, 1); }); toast('Module removed.'); }}
                  onField={(field, v) => mutate((p) => { p[active].modules[index][field] = v; })}
                  onMove={(dir) => mutate((p) => { const m = p[active].modules; const j = index + dir; if (j < 0 || j >= m.length) return; [m[index], m[j]] = [m[j], m[index]]; })}
                />
              ))}
            </div>

            {editing && (
              <div onDragOver={(e) => { e.preventDefault(); setDropActive(true); }} onDragLeave={() => setDropActive(false)} onDrop={onDropCanvas}
                className="border-2 border-dashed border-light-outline-variant rounded-lg p-gutter-xl flex flex-col items-center justify-center gap-gutter-sm text-center bg-light-surface-container-low">
                <Icon name="add_circle" className="text-light-primary text-[28px]" />
                <p className="font-title text-title-md text-light-on-surface">Drop a Card or Text Box here</p>
                <p className="font-body text-body-sm text-light-on-surface-variant">Drag from the Superadmin bar above, or drag existing blocks to reorder them.</p>
              </div>
            )}
          </section>
        )}
      </main>
      {!editing && <EditPen onOpen={toggleEditing} />}
    </div>
  );
}

// Text that turns contentEditable in Superadmin mode and commits on blur
function Editable({ as: Tag = 'span', editing, value, onChange, className = '' }) {
  if (!editing) return <Tag className={className}>{value}</Tag>;
  return (
    <Tag contentEditable suppressContentEditableWarning className={`${className} cursor-text`}
      onClick={(e) => e.stopPropagation()}
      onKeyDown={(e) => { if (e.key === 'Enter' && Tag !== 'p') { e.preventDefault(); e.currentTarget.blur(); } e.stopPropagation(); }}
      onBlur={(e) => { const v = e.currentTarget.textContent.trim(); if (v !== value) onChange(v); }}>
      {value}
    </Tag>
  );
}

function ModuleBlock({ mod, index, editing, accent, onDragStart, onDrop, onDelete, onField, onMove }) {
  const isCard = mod.type === 'card';
  const base = isCard
    ? 'bg-light-surface-container-lowest rounded-lg p-gutter-lg flex flex-col justify-between gap-gutter-md soft-card-shadow relative group transition-transform duration-state-change hover:-translate-y-0.5'
    : 'md:col-span-2 bg-light-surface-container-low rounded-lg p-gutter-lg flex flex-col gap-gutter-sm border border-light-outline-variant relative group';
  const Tag = isCard ? 'article' : 'div';
  return (
    <Tag draggable={editing} onDragStart={editing ? onDragStart : undefined} onDragOver={editing ? (e) => e.preventDefault() : undefined} onDrop={editing ? onDrop : undefined}
      style={{ animationDelay: `${Math.min(index, 6) * 60}ms` }}
      className={`${base} animate-fade-up ${editing ? 'ring-1 ring-light-outline-variant hover:ring-light-primary' : ''}`}>
      {editing && (
        <div className="flex items-center justify-between gap-gutter-sm pb-gutter-sm mb-gutter-xs border-b border-light-outline-variant">
          <div className="flex items-center gap-1.5 text-light-on-surface-variant cursor-grab">
            <Icon name="drag_indicator" className="text-[16px]" />
            <span className="font-mono text-label-sm">{isCard ? 'CARD' : 'TEXT BOX'}</span>
          </div>
          <div className="flex items-center gap-1">
            <button type="button" onClick={() => onMove(-1)} aria-label="Move up" className="p-1 rounded-sm text-light-on-surface-variant hover:bg-light-surface-container"><Icon name="arrow_upward" className="text-[15px]" /></button>
            <button type="button" onClick={() => onMove(1)} aria-label="Move down" className="p-1 rounded-sm text-light-on-surface-variant hover:bg-light-surface-container"><Icon name="arrow_downward" className="text-[15px]" /></button>
            <button type="button" onClick={onDelete} aria-label="Remove module" className="inline-flex items-center gap-1 px-2 py-1 rounded-sm text-light-error hover:bg-light-error-container font-label text-label-sm transition-colors duration-state-change">
              <Icon name="delete" className="text-[15px]" /><span>Remove</span>
            </button>
          </div>
        </div>
      )}
      {isCard ? (
        <div className="flex flex-col gap-gutter-sm">
          <div>
            <Editable editing={editing} value={mod.tag || 'MODULE'} onChange={(v) => onField('tag', v)} className="font-mono text-label-sm text-light-secondary bg-light-secondary-container/40 px-gutter-sm py-0.5 rounded-sm" />
          </div>
          <Editable as="h3" editing={editing} value={mod.title} onChange={(v) => onField('title', v)} className="font-title text-title-lg text-light-on-surface" />
          <Editable as="p" editing={editing} value={mod.subtitle || ''} onChange={(v) => onField('subtitle', v)} className={`font-body text-body-sm font-semibold ${accent}`} />
          <Editable as="p" editing={editing} value={mod.body} onChange={(v) => onField('body', v)} className="font-body text-body-md text-light-on-surface-variant text-pretty" />
        </div>
      ) : (
        <>
          <Editable as="h3" editing={editing} value={mod.title} onChange={(v) => onField('title', v)} className="font-title text-title-md text-light-on-surface" />
          <Editable as="p" editing={editing} value={mod.body} onChange={(v) => onField('body', v)} className="font-body text-body-md text-light-on-surface-variant max-w-prose text-pretty" />
        </>
      )}
    </Tag>
  );
}
