// /support: open and follow support tickets with Jaipur Technology (Rules R5).
import { useCallback, useEffect, useState } from 'react';
import { PageShell } from '../components/PortalHeader.jsx';
import { FormError } from '../components/Field.jsx';
import { ChatThread } from '../components/Chat.jsx';
import { Empty, NewTicketForm, TicketCard } from '../components/Work.jsx';
import { useAuth } from '../lib/auth.jsx';
import { assignedTickets, myTickets } from '../lib/platform.js';
import { ShowMore } from '../components/ShowMore.jsx';

export default function Support() {
  const { user } = useAuth();
  const [mine, setMine] = useState(null);
  const [assigned, setAssigned] = useState([]);
  const [thread, setThread] = useState(null);
  const [error, setError] = useState('');
  const load = useCallback(async () => {
    try {
      setMine(await myTickets());
      if (user.role === 'provider') setAssigned(await assignedTickets());
      setError('');
    } catch (e) { setError(e.message); }
  }, [user.role]);
  useEffect(() => { load(); }, [load]);
  return (
    <PageShell section="Support">
      <section className="flex flex-col gap-gutter-xs animate-fade-up">
        <span className="font-mono text-label-sm text-light-primary">JAIPUR TECHNOLOGY SUPPORT</span>
        <h1 className="font-headline text-headline-lg text-light-on-surface">Support</h1>
        <p className="font-body text-body-md text-light-on-surface-variant max-w-3xl">
          Jaipur Technology looks after everything on the platform. Open a ticket about an order, project, delivery, service, loan or your account, and we reply here.
          We aim to reply within 2 hours for urgent tickets, 8 for high, 24 for normal and 72 for low.
        </p>
      </section>
      <FormError error={error} />
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-gutter-lg items-start">
        <div className="flex flex-col gap-gutter-lg">
          <section className="jt-section-card" aria-labelledby="new-ticket-heading">
            <h2 id="new-ticket-heading" className="font-title text-title-lg text-light-on-surface">Open a ticket</h2>
            <NewTicketForm onCreated={(t) => { load(); if (t.threadId) setThread(t.threadId); }} />
          </section>
          {user.role === 'provider' && (
            <section className="jt-section-card">
              <h2 className="font-title text-title-lg text-light-on-surface">Assigned to you by Jaipur Technology</h2>
              {assigned.length === 0 && <Empty>No tickets assigned to you.</Empty>}
              <ShowMore items={assigned} label="tickets">{(visible) => visible.map((t) => <TicketCard key={t.id} ticket={t} view="assignee" onChanged={load} onOpenChat={setThread} />)}</ShowMore>
            </section>
          )}
          <section className="jt-section-card">
            <h2 className="font-title text-title-lg text-light-on-surface">My tickets</h2>
            {mine && mine.length === 0 && <Empty>No tickets yet.</Empty>}
            <ShowMore items={mine || []} label="tickets">{(visible) => visible.map((t) => <TicketCard key={t.id} ticket={t} view="opener" onChanged={load} onOpenChat={setThread} />)}</ShowMore>
          </section>
        </div>
        <div className="jt-card p-gutter-lg flex flex-col min-h-[420px] lg:sticky lg:top-24">
          {thread ? <ChatThread key={thread} threadId={thread} /> : <p className="font-body text-body-md text-light-on-surface-variant">Open a ticket to see its conversation.</p>}
        </div>
      </div>
    </PageShell>
  );
}
