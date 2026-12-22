// Platform chat (Rules R2.4, R6): every thread runs through Jaipur Technology.
// New messages arrive live through Supabase Realtime when it is on, and the app
// also checks every 5 seconds, so chat works either way.
import { useCallback, useEffect, useRef, useState } from 'react';
import Icon from './Icon.jsx';
import Drawer from './Drawer.jsx';
import { FormError } from './Field.jsx';
import { useAuth } from '../lib/auth.jsx';
import { supabase } from '../lib/supabase.js';
import { timeAgo } from '../lib/format.js';
import {
  chatHistory, isTeam, markChatRead, myChats, openSupportChat, sendChat, teamAddToThread, teamFindPeople,
} from '../lib/platform.js';
import { ShowMore } from './ShowMore.jsx';

const KIND = {
  direct: { icon: 'support_agent', label: 'Jaipur Technology' },
  listing: { icon: 'storefront', label: 'Listing question' },
  order: { icon: 'shopping_cart', label: 'Order' },
  project: { icon: 'account_tree', label: 'Project' },
  loan: { icon: 'account_balance', label: 'Loan' },
  ticket: { icon: 'confirmation_number', label: 'Support ticket' },
  enquiry: { icon: 'request_quote', label: 'Enquiry' },
};
const SIDE = { customer: 'Customer', provider: 'Provider', bank: 'Bank', team: 'Jaipur Technology' };

function others(thread, me) {
  return (thread?.participants || []).filter((p) => p.id !== me?.id);
}

export function useThread(threadId) {
  const [thread, setThread] = useState(null);
  const [error, setError] = useState('');
  const lastId = useRef(null);
  const load = useCallback(async (full = false) => {
    if (!threadId) return;
    try {
      const after = full ? null : lastId.current;
      const t = await chatHistory(threadId, after);
      setThread((prev) => {
        const msgs = after && prev ? [...prev.messages, ...t.messages.filter((m) => !prev.messages.some((x) => x.id === m.id))] : t.messages;
        if (msgs.length) lastId.current = msgs[msgs.length - 1].id;
        return { ...t, messages: msgs };
      });
      setError('');
      if (t.messages.length || full) markChatRead(threadId).catch(() => {});
    } catch (e) { setError(e.message); }
  }, [threadId]);

  useEffect(() => {
    lastId.current = null;
    setThread(null);
    if (!threadId) return undefined;
    load(true);
    // Check every 5 seconds until live updates connect, then every 30 seconds as a
    // safety net. Hidden tabs don't check at all (LOADTEST.md: fewer requests at scale).
    let live = false; let ticks = 0;
    const timer = setInterval(() => {
      ticks += 1;
      if (document.hidden || (live && ticks % 6 !== 0)) return;
      load(false);
    }, 5000);
    let channel = null;
    try {
      channel = supabase?.channel(`chat-${threadId}`)
        .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'chat_messages', filter: `thread_id=eq.${threadId}` }, () => load(false))
        .subscribe((status) => { live = status === 'SUBSCRIBED'; });
    } catch { channel = null; }
    return () => { clearInterval(timer); if (channel) supabase.removeChannel(channel); };
  }, [threadId, load]);

  const append = (m) => setThread((t) => {
    if (!t || t.messages.some((x) => x.id === m.id)) return t;
    lastId.current = m.id;
    return { ...t, messages: [...t.messages, m] };
  });
  return { thread, error, setError, reload: () => load(true), append };
}

export function ChatThread({ threadId, onBack, compact = false }) {
  const { user } = useAuth();
  const { thread, error, setError, append, reload } = useThread(threadId);
  const [text, setText] = useState('');
  const [busy, setBusy] = useState(false);
  const [adding, setAdding] = useState(false);
  const box = useRef(null);
  useEffect(() => { if (box.current) box.current.scrollTop = box.current.scrollHeight; }, [thread?.messages?.length]);

  async function send(e) {
    e.preventDefault();
    if (!text.trim()) return;
    setBusy(true);
    try {
      append(await sendChat(threadId, text));
      setText('');
    } catch (err) { setError(err.message); } finally { setBusy(false); }
  }
  const people = others(thread, user);
  const showMaskNote = !isTeam(user) && people.some((p) => p.side !== 'team');
  return (
    <div className="flex flex-col gap-gutter-md min-h-0 flex-1">
      <div className="flex flex-col gap-gutter-xs">
        {onBack && (
          <button type="button" onClick={onBack} className="self-start inline-flex items-center gap-1 font-label text-label-sm text-light-on-surface-variant hover:text-light-primary">
            <Icon name="arrow_back" className="text-[16px]" />All chats
          </button>
        )}
        {thread && (
          <>
            <span className="font-mono text-label-sm text-light-tertiary">{(KIND[thread.kind]?.label || 'Chat').toUpperCase()}</span>
            <h3 className="font-title text-title-md text-light-on-surface">{thread.title}</h3>
            <div className="flex flex-wrap gap-gutter-xs" aria-label="People in this chat">
              {people.map((p) => (
                <span key={p.id} className="px-gutter-sm py-0.5 rounded-full bg-light-surface-container-low font-label text-label-sm text-light-on-surface">
                  {p.name}{p.company && p.side !== 'team' ? ` · ${p.company}` : ''} <span className="text-light-on-surface-variant">({SIDE[p.side] || p.side})</span>
                </span>
              ))}
              {!people.some((p) => p.side === 'team') && (
                <span className="px-gutter-sm py-0.5 rounded-full bg-light-tertiary-container font-label text-label-sm text-light-on-tertiary-container">Jaipur Technology team</span>
              )}
              {isTeam(user) && ['listing', 'direct'].includes(thread.kind) && (
                <button type="button" onClick={() => setAdding((a) => !a)} className="px-gutter-sm py-0.5 rounded-full border border-light-outline-variant font-label text-label-sm text-light-primary">
                  + Add provider or bank
                </button>
              )}
            </div>
            {adding && <AddPerson threadId={threadId} onDone={() => { setAdding(false); reload(); }} />}
            <p className="font-body text-body-sm text-light-on-surface-variant">
              {showMaskNote ? 'Jaipur Technology can read this chat. Email addresses and phone numbers are hidden between parties.' : 'Only you and the Jaipur Technology team see this chat.'}
            </p>
          </>
        )}
      </div>
      <FormError error={error} />
      <div ref={box} className={`flex-1 flex flex-col gap-gutter-sm overflow-y-auto ${compact ? 'max-h-[50vh]' : 'min-h-[240px] max-h-[60vh]'}`} aria-live="polite">
        {!thread && !error && <p className="font-body text-body-sm text-light-on-surface-variant">Loading…</p>}
        {thread?.messages?.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">No messages yet.</p>}
        {thread?.messages?.map((m) => {
          if (m.system) {
            return <p key={m.id} className="self-center text-center max-w-[90%] font-body text-body-sm text-light-on-surface-variant bg-light-surface-container-low rounded-full px-gutter-md py-1">{m.body}</p>;
          }
          const mine = m.senderId === user?.id;
          return (
            <div key={m.id} className={`max-w-[85%] rounded-lg px-gutter-md py-gutter-sm ${mine ? 'self-end bg-light-primary text-light-on-primary' : 'self-start bg-light-surface-container-low text-light-on-surface'}`}>
              <p className={`font-label text-label-sm ${mine ? 'text-light-on-primary-container' : 'text-light-on-surface-variant'}`}>{mine ? 'You' : m.senderName} · {timeAgo(m.createdAt)}</p>
              <p className="font-body text-body-md whitespace-pre-wrap break-words">{m.body}</p>
              {m.masked && <p className={`font-label text-label-sm mt-0.5 ${mine ? 'text-light-on-primary-container' : 'text-light-on-surface-variant'}`}>Contact details were hidden. Talk here instead.</p>}
            </div>
          );
        })}
      </div>
      {thread && (thread.canSend ? (
        <form onSubmit={send} className="flex gap-gutter-sm border-t border-light-outline-variant pt-gutter-md">
          <textarea id="chat-input" aria-label="Message" rows={1} value={text} onChange={(e) => setText(e.target.value)} maxLength={4000}
            onKeyDown={(e) => { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); send(e); } }}
            placeholder="Message on the platform…" className="jt-input flex-1 resize-none" />
          <button type="submit" disabled={busy || !text.trim()} className="jt-btn-primary">Send</button>
        </form>
      ) : <p className="font-body text-body-sm text-light-on-surface-variant border-t border-light-outline-variant pt-gutter-md">This ticket is closed. Reopen it from Support to write again.</p>)}
    </div>
  );
}

function AddPerson({ threadId, onDone }) {
  const [q, setQ] = useState('');
  const [list, setList] = useState([]);
  const [error, setError] = useState('');
  useEffect(() => {
    let alive = true;
    const t = setTimeout(async () => {
      try {
        const [prov, bank] = await Promise.all([teamFindPeople('provider', q), teamFindPeople('partner', q)]);
        if (alive) setList([...prov, ...bank].slice(0, 8));
      } catch (e) { if (alive) setError(e.message); }
    }, 250);
    return () => { alive = false; clearTimeout(t); };
  }, [q]);
  return (
    <div className="rounded-md border border-light-outline-variant p-gutter-sm flex flex-col gap-gutter-xs">
      <input aria-label="Find a provider or bank officer" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search providers and bank officers" className="jt-input" />
      <FormError error={error} />
      {list.map((p) => (
        <button key={p.id} type="button" className="text-left font-label text-label-md hover:text-light-primary"
          onClick={async () => { try { await teamAddToThread(threadId, p.id); onDone(); } catch (e) { setError(e.message); } }}>
          {p.name} · {p.company} <span className="text-light-on-surface-variant">({p.role === 'partner' ? p.bank : 'Provider'})</span>
        </button>
      ))}
    </div>
  );
}

export function useChatList(enabled = true) {
  const [threads, setThreads] = useState(null);
  const [error, setError] = useState('');
  const load = useCallback(async () => {
    try { setThreads(await myChats()); setError(''); } catch (e) { setError(e.message); }
  }, []);
  useEffect(() => {
    if (!enabled) return undefined;
    load();
    const t = setInterval(() => { if (!document.hidden) load(); }, 10000);
    return () => clearInterval(t);
  }, [enabled, load]);
  return { threads, error, reload: load };
}

export function ChatList({ threads, error, selected, onOpen, onSupport, filter = 'all' }) {
  const { user } = useAuth();
  const team = isTeam(user);
  const shown = (threads || []).filter((t) => filter === 'all' || (filter === 'unread' ? (team ? t.awaitingTeam : t.unread > 0) : t.kind === filter));
  return (
    <div className="flex flex-col gap-gutter-sm">
      {!team && onSupport && (
        <button type="button" onClick={onSupport} className="jt-btn-secondary self-start"><Icon name="support_agent" /><span>Message Jaipur Technology</span></button>
      )}
      <FormError error={error} />
      {threads === null && !error && <p className="font-body text-body-sm text-light-on-surface-variant">Loading…</p>}
      {threads && shown.length === 0 && <p className="font-body text-body-sm text-light-on-surface-variant">No chats here yet.</p>}
      <ShowMore items={shown} label="chats">{(visible) => visible.map((t) => {
        const people = others(t, user).filter((p) => p.side !== 'team');
        const flag = team ? t.awaitingTeam : t.unread > 0;
        return (
          <button key={t.id} type="button" onClick={() => onOpen(t.id)} aria-current={selected === t.id}
            className={`text-left rounded-lg border p-gutter-md transition-colors duration-state-change ${selected === t.id ? 'border-light-primary bg-light-surface-container-low' : 'border-light-outline-variant hover:bg-light-surface-container-low'}`}>
            <div className="flex items-center justify-between gap-gutter-sm">
              <span className="inline-flex items-center gap-gutter-xs min-w-0">
                <Icon name={KIND[t.kind]?.icon || 'chat'} className="text-[18px] text-light-on-surface-variant" />
                <span className="font-title text-title-md text-light-on-surface truncate">{t.title}</span>
              </span>
              <span className="flex items-center gap-gutter-xs shrink-0">
                {flag && <span className="px-gutter-sm py-0.5 rounded-full bg-light-primary text-light-on-primary font-label text-label-sm">{team ? 'Reply' : t.unread}</span>}
                <span className="font-mono text-label-sm text-light-on-surface-variant">{timeAgo(t.lastMessageAt)}</span>
              </span>
            </div>
            {people.length > 0 && <p className="font-label text-label-sm text-light-tertiary truncate">{people.map((p) => p.company || p.name).join(' · ')}</p>}
            {t.lastMessage && <p className="font-body text-body-sm text-light-on-surface-variant truncate">{t.lastMessage.senderName}: {t.lastMessage.body}</p>}
          </button>
        );
      })}</ShowMore>
    </div>
  );
}

// Side drawer: the inbox, or one thread. state: null | { inbox: true } | { threadId }
export function ChatDrawer({ state, onClose, onOpenThread }) {
  const threadId = state?.threadId;
  const { threads, error, reload } = useChatList(!!state && !threadId);
  const [err, setErr] = useState('');
  async function support() {
    try { onOpenThread(await openSupportChat()); } catch (e) { setErr(e.message); }
  }
  useEffect(() => { if (state && !threadId) reload(); }, [state, threadId, reload]);
  return (
    <Drawer open={!!state} title={threadId ? 'Chat' : 'Messages'} onClose={onClose}>
      <span className="font-mono text-label-sm text-light-tertiary">PLATFORM CHAT · THROUGH JAIPUR TECHNOLOGY</span>
      <FormError error={err} />
      {threadId
        ? <ChatThread threadId={threadId} compact onBack={state?.inboxBack === false ? null : () => onOpenThread(null)} />
        : <ChatList threads={threads} error={error} onOpen={onOpenThread} onSupport={support} />}
    </Drawer>
  );
}
