// Inventory, Connect (v0.19, Rules R35): let other platforms send items, stock, bills and purchases here over HTTP
import { useCallback, useEffect, useState } from 'react';
import Icon from './Icon.jsx';
import { Modal } from './Drawer.jsx';
import { Field, FormError } from './Field.jsx';
import Segmented from './Segmented.jsx';
import { ShowMore } from './ShowMore.jsx';
import { useToast } from './Toast.jsx';
import { Empty } from './Work.jsx';
import { formatDateTime } from '../lib/format.js';
import { API_ABOUT, API_KINDS, apiAdd, apiBase, apiExample, apiGuide, apiList, apiNewKey, apiStop, apiTest, curlFor, powershellFor } from '../lib/inventoryApi.js';

const KIND = { items: 'Items', stock: 'Stock', sales: 'Bill', purchases: 'Purchase' };

export default function InventoryConnect({ onOpenDoc }) {
  const toast = useToast(); const [data, setData] = useState(null); const [error, setError] = useState(''); const [open, setOpen] = useState(null); const [kind, setKind] = useState('sales');
  const load = useCallback(() => apiList().then((d) => { setData(d); setError(''); }).catch((e) => setError(e.message)), []);
  useEffect(() => { load(); }, [load]);
  const copy = (text, said) => (navigator.clipboard ? navigator.clipboard.writeText(text) : Promise.reject()).then(() => toast(said)).catch(() => toast('Could not copy. Select the text and copy it.', 'error'));
  const act = async (fn, ask) => { if (ask && !window.confirm(ask)) return; try { await fn(); await load(); } catch (e) { toast(e.message, 'error'); } };
  const newKey = (p) => act(async () => setOpen({ made: await apiNewKey(p.id) }), p.active ? `Make a new key for ${p.name}? The old key stops working now.` : null);
  const stop = (p) => act(async () => { await apiStop(p.id); toast(`${p.name} can't send any more.`); }, `Stop ${p.name}? It can't send anything until you make a new key. What it already sent stays.`);
  return (
    <>
      <section className="jt-section-card !gap-gutter-md">
        <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
          <h2 className="font-title text-title-lg">Connected platforms</h2>
          <button type="button" onClick={() => setOpen({})} className="jt-btn-primary"><Icon name="add_link" />Add a Platform</button>
        </div>
        <FormError error={error} />
        {!data && !error && <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>}
        {data && !data.platforms.length && <Empty>Your website, shop app or other software can send its items, stock, bills and purchases here by itself. Add it to get its key.</Empty>}
        {data?.platforms.length > 0 && (
          <ul className="flex flex-col divide-y divide-light-outline-variant">{data.platforms.map((p) => (
            <li key={p.id} data-platform={p.name} className="py-gutter-md flex flex-wrap items-center justify-between gap-gutter-sm">
              <span className="min-w-0 flex-1 basis-48"><span className="font-label text-label-lg break-words">{p.name}</span><span className="block font-body text-body-sm text-light-on-surface-variant">{!p.active ? 'Stopped' : p.lastUsedAt ? `Last heard from ${formatDateTime(p.lastUsedAt)}` : 'Nothing received yet'} · key ends in {p.hint}</span></span>
              <span className="flex gap-gutter-xs"><button type="button" aria-label={`New key for ${p.name}`} onClick={() => newKey(p)} className="jt-btn-soft">New Key</button>{p.active && <button type="button" aria-label={`Stop ${p.name}`} onClick={() => stop(p)} className="jt-btn-soft">Stop</button>}</span>
            </li>))}</ul>)}
      </section>

      <section className="jt-section-card !gap-gutter-md">
        <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
          <h2 className="font-title text-title-lg">How a platform sends</h2>
          <button type="button" onClick={() => copy(apiGuide(apiBase()), 'Guide copied. Paste it to your developer.')} className="jt-btn-secondary"><Icon name="content_copy" />Copy the Full Guide</button>
        </div>
        <div className="self-start"><Segmented value={kind} onChange={setKind} options={API_KINDS} /></div>
        <p className="font-body text-body-md text-light-on-surface-variant">{API_ABOUT[kind]}</p>
        <pre tabIndex={0} aria-label={`Example for ${KIND[kind]}`} className="overflow-x-auto rounded bg-light-surface-container-low p-gutter-md font-mono text-body-sm leading-relaxed">{`POST ${apiBase()}/${kind}\nAuthorization: Bearer YOUR_KEY\nContent-Type: application/json\n\n${JSON.stringify(apiExample(kind), null, 2)}`}</pre>
        <div className="flex flex-wrap gap-gutter-sm">
          <button type="button" onClick={() => copy(powershellFor(kind, apiBase()), 'Copied. Paste it in PowerShell and put in your key.')} className="jt-btn-soft">Copy for Windows</button>
          <button type="button" onClick={() => copy(curlFor(kind, apiBase()), 'Copied. Paste it in a terminal and put in your key.')} className="jt-btn-soft">Copy for Mac or Linux</button>
        </div>
      </section>

      <section className="jt-section-card !gap-gutter-sm">
        <div className="flex items-center justify-between gap-gutter-sm"><h2 className="font-title text-title-lg">Received</h2><button type="button" onClick={load} className="jt-btn-soft"><Icon name="refresh" />Refresh</button></div>
        {data && !data.log.length && <p className="font-body text-body-md text-light-on-surface-variant">Nothing yet. What arrives shows here, with the reason when something is refused.</p>}
        <ShowMore items={data?.log || []} label="messages" step={10}>{(rows) => (
          <ul className="flex flex-col divide-y divide-light-outline-variant">{rows.map((l) => (
            <li key={l.id} className="py-gutter-sm flex items-start justify-between gap-gutter-md">
              <span className="min-w-0"><span className="font-label text-label-lg break-words">{KIND[l.kind]}{l.reference ? ` ${l.reference}` : ''}</span><span className={`block font-body text-body-sm break-words ${l.ok ? 'text-light-on-surface-variant' : 'text-light-error'}`}>{l.ok ? '' : 'Refused: '}{l.message}</span><span className="block font-body text-body-sm text-light-on-surface-variant">{l.platform}, {formatDateTime(l.at)}</span></span>
              {l.docId && <button type="button" aria-label={`Open ${l.reference}`} onClick={() => onOpenDoc(l.docId)} className="jt-btn-soft shrink-0">Open</button>}
            </li>))}</ul>)}</ShowMore>
      </section>
      {open && <KeyPopup made={open.made} copy={copy} onMade={load} onClose={() => setOpen(null)} />}
    </>
  );
}

// Name the platform, then see its key once
function KeyPopup({ made: first, copy, onMade, onClose }) {
  const [made, setMade] = useState(first || null); const [name, setName] = useState(''); const [busy, setBusy] = useState(false); const [error, setError] = useState(''); const [works, setWorks] = useState('');
  const run = async (fn) => { setBusy(true); setError(''); try { await fn(); } catch (e) { setError(e.message); } finally { setBusy(false); } };
  const add = (e) => { e.preventDefault(); if (!busy) run(async () => { setMade(await apiAdd(name)); onMade(); }); };
  const test = () => run(async () => { setWorks(''); const r = await apiTest(made.key); setWorks(`It works, and sends to ${r.business}.`); onMade(); });
  if (!made) {
    return (
      <Modal open title="Add a platform" onClose={onClose} footer={<><button type="button" onClick={onClose} className="jt-btn-secondary">Cancel</button><button type="submit" form="api-form" disabled={busy} className="jt-btn-primary">{busy ? 'Making…' : 'Make a Key'}</button></>}>
        <form id="api-form" onSubmit={add} className="flex flex-col gap-gutter-md"><Field label="Name" htmlFor="api-name" hint="Where the data comes from, like My website. It shows on the bills it sends."><input id="api-name" required maxLength={60} value={name} onChange={(e) => setName(e.target.value)} className="jt-input" /></Field><FormError error={error} /></form>
      </Modal>);
  }
  return (
    <Modal open title={`Key for ${made.name}`} onClose={onClose} footer={<><button type="button" disabled={busy} onClick={test} className="jt-btn-secondary">{busy ? 'Trying…' : 'Try It'}</button><button type="button" onClick={onClose} className="jt-btn-primary">Done</button></>}>
      <div className="flex flex-col gap-gutter-md">
        <p className="font-body text-body-md">Copy it now. It isn't shown again.</p>
        <code data-key className="block break-all rounded bg-light-surface-container-low p-gutter-md font-mono text-body-sm select-all">{made.key}</code>
        <button type="button" onClick={() => copy(made.key, 'Key copied.')} className="jt-btn-secondary self-start"><Icon name="content_copy" />Copy Key</button>
        <p className="font-body text-body-sm text-light-on-surface-variant">Whoever has this key can add to your inventory. Give it only to the person who connects {made.name}.</p>
        {works && <p role="status" className="font-label text-label-lg text-success">{works}</p>}
        <FormError error={error} />
      </div>
    </Modal>
  );
}
