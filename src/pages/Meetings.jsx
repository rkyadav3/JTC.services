// /meetings: every meeting you're in. Jaipur Technology schedules them; others can ask (Rules R10).
import { PageShell } from '../components/PortalHeader.jsx';
import { MeetingsBoard } from '../components/Meetings.jsx';

export default function Meetings() {
  return (
    <PageShell section="Meetings">
      <section className="flex flex-col gap-gutter-xs animate-fade-up">
        <span className="font-mono text-label-sm text-light-primary">MEETING ROOM · ON THE PLATFORM</span>
        <h1 className="font-headline text-headline-lg text-light-on-surface">Meetings</h1>
        <p className="font-body text-body-md text-light-on-surface-variant max-w-3xl">
          Video meetings with Jaipur Technology and the people working on your requests, held here on the platform. Join from this page up to 15 minutes before the start.
        </p>
      </section>
      <MeetingsBoard />
    </PageShell>
  );
}
