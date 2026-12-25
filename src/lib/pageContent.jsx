// Page text the Superadmin edits with the pen (v0.9, Rules R20): main page, home page and the four section pages.
// Each piece of text has a short key and its original wording in the code. Saved wording is plain text, shown
// as text (never HTML). Before the v0.9 database update runs, pages simply show their original wording.
import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { rpc } from './db.js';
import { supabase } from './supabase.js';

const Ctx = createContext(null);

export function PageContentProvider({ pageKey, children }) {
  const [saved, setSaved] = useState({});
  const [ready, setReady] = useState(false); // false until the page_content table exists
  const [draft, setDraft] = useState(null); // null = not editing
  const fields = useRef(new Map());
  const [, bump] = useState(0);

  const load = useCallback(async () => {
    const { data, error } = await supabase.from('page_content').select('content').eq('key', pageKey);
    if (error) { setReady(false); setSaved({}); return; }
    setReady(true); setSaved(data[0]?.content || {});
  }, [pageKey]);
  useEffect(() => { load(); }, [load]);

  const register = useCallback((k, d, label) => {
    const had = fields.current.get(k);
    if (!had || had.d !== d || had.label !== label) { fields.current.set(k, { d, label }); bump((n) => n + 1); }
  }, []);

  const value = useMemo(() => ({
    pageKey, ready, saved, draft, editing: draft !== null, fields: fields.current, register, reload: load,
    start: () => setDraft({ ...saved }),
    cancel: () => setDraft(null),
    setDraft,
    text: (k, d) => {
      const src = draft !== null ? draft : saved;
      return typeof src[k] === 'string' && src[k].trim() !== '' ? src[k] : d;
    },
  }), [pageKey, ready, saved, draft, register, load]);
  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}

export const usePageContent = () => useContext(Ctx);

// One editable piece of text. Outside a PageContentProvider it shows its original wording.
export function E({ k, d, label }) {
  const c = useContext(Ctx);
  useEffect(() => { c?.register(k, d, label || k); }, [c?.register, k, d, label]); // eslint-disable-line react-hooks/exhaustive-deps
  if (!c) return d;
  const t = c.text(k, d);
  return c.editing ? <span data-edit-key={k} className="outline-dashed outline-1 outline-offset-2 outline-light-primary/60 rounded-sm">{t}</span> : t;
}
// Same, as a plain string, for places that need text (button labels, titles)
export function useText() {
  const c = useContext(Ctx);
  return (k, d) => (c ? c.text(k, d) : d);
}

export const savePageContent = (key, content) => rpc('admin_save_page_content', { p_key: key, p_content: content });
export async function pageHistory(key) {
  const { data, error } = await supabase.from('page_content_history').select('*').eq('key', key).order('saved_at', { ascending: false }).limit(30);
  if (error) throw new Error(error.message);
  return data;
}
