// The Superadmin's pen at the bottom of the main, home and section pages (v0.9, Rules R20).
// It opens a side panel listing the page's text. Typing shows the change on the page at once (the preview);
// Cancel throws it away; Save keeps it and stores the earlier version; Earlier versions brings one back for
// another look before saving; Original wording clears every change.
import { useEffect, useState } from 'react';
import Icon from './Icon.jsx';
import { useToast } from './Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { pageHistory, savePageContent, usePageContent } from '../lib/pageContent.jsx';
import { formatDateTime } from '../lib/format.js';

export default function EditPen({ onOpen }) {
  const { user } = useAuth();
  const c = usePageContent();
  const toast = useToast();
  const [busy, setBusy] = useState(false);
  const [history, setHistory] = useState(null);
  const [showHistory, setShowHistory] = useState(false);
  useEffect(() => { if (!c?.editing) { setShowHistory(false); setHistory(null); } }, [c?.editing]);
  if (user?.role !== 'superadmin' || !c) return null;

  const open = () => {
    if (onOpen) { onOpen(); return; }
    if (!c.ready) { toast('Page editing opens after the v0.9 database update.', 'error'); return; }
    c.start();
  };
  const fields = [...c.fields.entries()];
  const changed = c.editing && JSON.stringify(clean(c.draft)) !== JSON.stringify(clean(c.saved));

  async function save() {
    setBusy(true);
    try { await savePageContent(c.pageKey, clean(c.draft)); await c.reload(); c.cancel(); toast('Page saved. The earlier version is kept.'); }
    catch (e) { toast(e.message, 'error'); } finally { setBusy(false); }
  }
  async function loadHistory() {
    setShowHistory((s) => !s);
    if (history === null) { try { setHistory(await pageHistory(c.pageKey)); } catch (e) { toast(e.message, 'error'); setHistory([]); } }
  }

  return (
    <>
      {!c.editing && (
        <button type="button" onClick={open} aria-label="Edit this page" title="Edit this page"
          className="fixed bottom-gutter-lg right-gutter-lg z-30 w-14 h-14 rounded-full bg-light-primary text-light-on-primary soft-card-shadow flex items-center justify-center hover:scale-105 transition-transform duration-state-change">
          <Icon name="edit" className="text-[26px]" />
        </button>
      )}
      {c.editing && (
        <aside aria-label="Edit page text" className="fixed top-0 right-0 bottom-0 z-40 w-full sm:w-[400px] bg-light-surface-container-lowest border-l border-light-outline-variant soft-card-shadow flex flex-col">
          <div className="p-gutter-md border-b border-light-outline-variant flex items-center justify-between gap-gutter-sm">
            <div className="flex flex-col">
              <h2 className="font-title text-title-md text-light-on-surface">Edit page text</h2>
              <p className="font-body text-body-sm text-light-on-surface-variant">Changes show on the page as you type. Nothing is saved until you press Save.</p>
            </div>
            <button type="button" onClick={c.cancel} aria-label="Close without saving" className="p-gutter-xs rounded hover:bg-light-surface-container-low"><Icon name="close" /></button>
          </div>
          <div className="flex-1 overflow-y-auto p-gutter-md flex flex-col gap-gutter-md">
            {showHistory && (
              <section className="rounded-lg bg-light-surface-container-low p-gutter-md flex flex-col gap-gutter-xs">
                <p className="font-label text-label-lg">Earlier versions</p>
                {history === null && <p className="font-body text-body-sm">Loading…</p>}
                {history?.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">No earlier versions yet.</p>}
                {history?.map((h) => (
                  <div key={h.id} className="flex items-center justify-between gap-gutter-sm">
                    <span className="font-body text-body-sm">{formatDateTime(h.saved_at)}{h.saved_by_name ? ` · ${h.saved_by_name}` : ''}</span>
                    <button type="button" onClick={() => { c.setDraft({ ...h.content }); toast('Earlier version shown. Press Save to keep it.'); }} className="jt-btn-soft">Show</button>
                  </div>
                ))}
              </section>
            )}
            {fields.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">This page has no editable text.</p>}
            {fields.map(([k, f]) => (
              <label key={k} className="flex flex-col gap-1">
                <span className="jt-label">{f.label}</span>
                <textarea rows={Math.min(6, Math.max(1, Math.ceil((c.draft[k] ?? f.d).length / 42)))} maxLength={3000}
                  value={c.draft[k] ?? f.d} onChange={(e) => c.setDraft({ ...c.draft, [k]: e.target.value === f.d ? undefined : e.target.value })}
                  className="jt-input" />
              </label>
            ))}
          </div>
          <div className="p-gutter-md border-t border-light-outline-variant flex flex-wrap gap-gutter-sm justify-end">
            <button type="button" onClick={loadHistory} className="jt-btn-soft mr-auto"><Icon name="history" />Earlier versions</button>
            <button type="button" onClick={() => c.setDraft({})} className="jt-btn-secondary">Original wording</button>
            <button type="button" onClick={c.cancel} className="jt-btn-secondary">Cancel</button>
            <button type="button" onClick={save} disabled={busy || !changed} className="jt-btn-primary">{busy ? 'Saving…' : 'Save'}</button>
          </div>
        </aside>
      )}
    </>
  );
}

// Drop empty and unchanged pieces so only real changes are stored
function clean(o) {
  return Object.fromEntries(Object.entries(o || {}).filter(([, v]) => typeof v === 'string' && v.trim() !== '').sort(([a], [b]) => a.localeCompare(b)));
}
