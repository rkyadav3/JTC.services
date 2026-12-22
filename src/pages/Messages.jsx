// /messages: every platform chat this person is in (the team sees all of them).
import { useState } from 'react';
import { PageShell } from '../components/PortalHeader.jsx';
import Segmented from '../components/Segmented.jsx';
import { ChatList, ChatThread, useChatList } from '../components/Chat.jsx';
import { useToast } from '../components/Toast.jsx';
import { useAuth } from '../lib/auth.jsx';
import { isTeam, openSupportChat } from '../lib/platform.js';

export default function Messages() {
  const { user } = useAuth();
  const toast = useToast();
  const { threads, error, reload } = useChatList(true);
  const [selected, setSelected] = useState(() => new URLSearchParams(window.location.search).get('thread'));
  const [filter, setFilter] = useState('all');
  async function support() {
    try { setSelected(await openSupportChat()); reload(); } catch (e) { toast(e.message, 'error'); }
  }
  return (
    <PageShell section="Messages">
      <section className="flex flex-col gap-gutter-xs animate-fade-up">
        <span className="font-mono text-label-sm text-light-primary">PLATFORM CHAT · THROUGH JAIPUR TECHNOLOGY</span>
        <h1 className="font-headline text-headline-lg text-light-on-surface">Messages</h1>
        <p className="font-body text-body-md text-light-on-surface-variant max-w-3xl">
          {isTeam(user)
            ? 'Every conversation on the platform. Chats marked Reply are waiting for Jaipur Technology.'
            : 'Talk to Jaipur Technology and the people working on your orders, projects, loans and tickets. Everything stays on the platform.'}
        </p>
      </section>
      <div className="grid grid-cols-1 lg:grid-cols-[minmax(280px,380px)_1fr] gap-gutter-lg items-start">
        <div className="jt-card p-gutter-md flex flex-col gap-gutter-sm lg:max-h-[75vh] lg:overflow-y-auto">
          <Segmented value={filter} onChange={setFilter} options={[['all', 'All'], ['unread', isTeam(user) ? 'Needs reply' : 'Unread'], ['enquiry', 'Enquiries'], ['ticket', 'Tickets'], ['project', 'Projects'], ['order', 'Orders']]} />
          <ChatList threads={threads} error={error} selected={selected} filter={filter} onOpen={(id) => { setSelected(id); setTimeout(reload, 800); }} onSupport={support} />
        </div>
        <div className="jt-card p-gutter-lg flex flex-col min-h-[420px]">
          {selected ? <ChatThread key={selected} threadId={selected} /> : <p className="font-body text-body-md text-light-on-surface-variant">Pick a conversation.</p>}
        </div>
      </div>
    </PageShell>
  );
}
