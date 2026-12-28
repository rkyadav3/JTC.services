// Tallyforge inside the portal (v0.15, Rules R29): what a member sees on the page of the Tallyforge they bought.
// Not connected: Connect to Forge, which opens Tallyforge to sign in or make an account and approve.
// Connected: their machines and processes from Tallyforge, and each one's live report. Setup stays on Tallyforge.
// Every state is said plainly: opening soon, waiting for approval, approval cancelled, connection ended,
// no machines yet, Tallyforge not reachable, purchase ended. Sample data is only ever shown marked as sample.
import { useCallback, useEffect, useState } from 'react';
import Icon from './Icon.jsx';
import { FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import MachineReport from './MachineReport.jsx';
import { myServiceConnection } from '../lib/db.js';
import { forgeDisconnect, forgeOverview, forgeReport, forgeStart, forgeStatus } from '../lib/forge.js';
import { Sev, timeAgo } from './MachineReport.jsx';
import sample from '../data/sampleReport.json';

const PERIODS = [['1h', '1 hour'], ['24h', '24 hours'], ['7d', '7 days'], ['30d', '30 days']];
const HEALTH_DOT = { good: 'bg-success', attention: 'bg-warning', critical: 'bg-light-error', no_data: 'bg-warning', waiting: 'bg-light-outline', unrated: 'bg-light-outline' };
const HEALTH_BOX = { good: ['check_circle', 'border-success/40 bg-success/5', 'text-success'], attention: ['warning', 'border-warning/50 bg-warning/5', 'text-warning'], critical: ['error', 'border-light-error/50 bg-light-error-container/40', 'text-light-error'], no_data: ['wifi_off', 'border-warning/50 bg-warning/5', 'text-warning'] };
const HEALTH_WORD = { good: 'Healthy', attention: 'Needs a look', critical: 'Needs action now', no_data: 'Stopped sending', waiting: 'No readings yet', unrated: 'No limits set' };

export function SampleReport({ open = false }) {
  return (
    <details open={open} className="rounded-lg border border-dashed border-light-outline p-gutter-md">
      <summary className="cursor-pointer font-label text-label-lg text-light-on-surface">See an example report</summary>
      <p role="note" className="mt-gutter-sm mb-gutter-md rounded-md bg-light-surface-container-low p-gutter-sm font-body text-body-sm text-light-on-surface flex gap-gutter-xs">
        <Icon name="science" className="text-[20px] text-light-tertiary shrink-0" /><span><b>Sample data.</b> A made-up machine, to show how a report looks. It is not your plant.</span>
      </p>
      <MachineReport report={sample} />
    </details>
  );
}

function StateCard({ icon, tone = 'text-light-on-surface-variant', title, text, children }) {
  return (
    <section role="status" className="jt-section-card items-start">
      <Icon name={icon} className={`text-[34px] ${tone}`} />
      <h2 className="font-title text-title-lg text-light-on-surface">{title}</h2>
      {text && <p className="font-body text-body-md text-light-on-surface-variant max-w-2xl text-pretty">{text}</p>}
      {children}
    </section>
  );
}

function Steps() {
  return (
    <ol className="flex flex-col gap-gutter-sm">
      {['Press Connect to Forge. Tallyforge opens in this window.', 'Sign in to Tallyforge, or make your company’s account there.', 'Approve Jaipur Technology. You come back here.', 'Add your machines and processes on Tallyforge. Their reports show here.'].map((s, i) => (
        <li key={s} className="flex gap-gutter-sm font-body text-body-md text-light-on-surface"><span className="w-6 h-6 rounded-full bg-accent text-white font-label text-label-sm flex items-center justify-center shrink-0">{i + 1}</span><span className="pt-0.5">{s}</span></li>
      ))}
    </ol>
  );
}

export default function ForgeService({ m }) {
  const toast = useToast();
  const [conn, setConn] = useState(undefined);
  const [status, setStatus] = useState(null); // { open, appUrl }
  const [busy, setBusy] = useState(false); const [error, setError] = useState('');
  const loadConn = useCallback(() => myServiceConnection(m.id).then(setConn).catch((e) => { setError(e.message); setConn(null); }), [m.id]);
  useEffect(() => { loadConn(); forgeStatus().then(setStatus).catch(() => setStatus({ open: false })); }, [loadConn]);

  async function connect() {
    setError(''); setBusy(true);
    try { const r = await forgeStart(m.id); window.location.assign(r.url); }
    catch (e) { setBusy(false); if (e.state === 'not_open') setStatus({ open: false }); else setError(e.message); }
  }
  async function disconnect() {
    if (!window.confirm('Disconnect your Tallyforge account? Its reports stop showing here. Your machines and readings stay on Tallyforge.')) return;
    setBusy(true);
    try { await forgeDisconnect(m.id); toast('Tallyforge is disconnected.'); await loadConn(); } catch (e) { setError(e.message); } finally { setBusy(false); }
  }

  if (m.status !== 'active') return <StateCard icon="block" title="This service has ended on your account" text="Its reports no longer show here. Your machines and readings stay on Tallyforge." />;
  if (conn === undefined || status === null) return <p className="font-body text-body-md text-light-on-surface-variant">Loading…</p>;
  if (conn === null) return <FormError error={error} />;

  if (conn.status !== 'connected') {
    const msg = {
      not_connected: ['link', 'text-accent', 'Connect your Tallyforge account', 'Your machines are set up on Tallyforge. Connect your account once, and their health, readings and alerts show here.'],
      pending: ['hourglass_top', 'text-warning', 'Waiting for your approval on Tallyforge', 'You started connecting but didn’t finish. Connect again to open the approval page.'],
      cancelled: ['link_off', 'text-warning', 'You cancelled the approval', 'Nothing was connected. You can connect whenever you are ready.'],
      ended: ['link_off', 'text-light-on-surface-variant', 'Your Tallyforge connection has ended', 'Reports stop showing here until you connect again. Your machines and readings stay on Tallyforge.'],
    }[conn.status] || ['link', 'text-accent', 'Connect your Tallyforge account', ''];
    return (
      <>
        <StateCard icon={msg[0]} tone={msg[1]} title={msg[2]} text={msg[3]}>
          <Steps />
          {status.open ? (
            <button type="button" disabled={busy} onClick={connect} className="jt-btn-primary bg-accent hover:bg-accent/90"><Icon name="link" />{busy ? 'Opening Tallyforge…' : conn.status === 'not_connected' ? 'Connect to Forge' : 'Connect Again'}</button>
          ) : (
            <p className="rounded-md bg-light-surface-container-low p-gutter-md font-body text-body-md text-light-on-surface flex gap-gutter-sm"><Icon name="schedule" className="text-[22px] text-light-tertiary shrink-0" /><span><b>Connecting opens soon.</b> Your purchase is saved, and the Connect to Forge button appears here once it opens.</span></p>
          )}
          <FormError error={error} />
        </StateCard>
        <SampleReport />
      </>
    );
  }
  return <Connected m={m} conn={conn} onDisconnect={disconnect} busy={busy} error={error} onEnded={loadConn} />;
}

function Connected({ m, conn, onDisconnect, busy, error, onEnded }) {
  const [ov, setOv] = useState(undefined); const [oErr, setOErr] = useState(null);
  const [pick, setPick] = useState(''); const [period, setPeriod] = useState('24h');
  const [report, setReport] = useState(undefined); const [rErr, setRErr] = useState(null);
  const onErr = useCallback((e) => { if (e.state === 'connection_ended') onEnded(); }, [onEnded]);
  const loadOverview = useCallback((quiet) => {
    if (!quiet) { setOErr(null); setOv(undefined); }
    return forgeOverview(m.id).then((r) => { setOErr(null); setOv(r.overview); setPick((p) => p || r.overview.machines[0]?.id || ''); }).catch((e) => { onErr(e); if (!quiet) { setOErr(e); setOv(null); } });
  }, [m.id, onErr]);
  // The common dashboard keeps itself current: every minute while the page is open
  useEffect(() => { loadOverview(false); const t = setInterval(() => document.visibilityState === 'visible' && loadOverview(true), 60000); return () => clearInterval(t); }, [loadOverview]);
  const loadReport = useCallback(() => {
    if (!pick) return undefined;
    let alive = true; setRErr(null); setReport(undefined);
    forgeReport(m.id, pick, period).then((r) => alive && setReport(r.report)).catch((e) => { onErr(e); if (alive) { setRErr(e); setReport(null); } });
    return () => { alive = false; };
  }, [m.id, pick, period, onErr]);
  useEffect(() => loadReport(), [loadReport]);

  const link = (href, icon, label, primary) => href && <a href={href} target="_blank" rel="noopener noreferrer" className={primary ? 'jt-btn-primary' : 'jt-btn-secondary'}><Icon name={icon} />{label}</a>;
  const head = (
    <div className="flex flex-wrap items-center justify-between gap-gutter-sm">
      <p className="font-body text-body-sm text-light-on-surface-variant flex items-center gap-gutter-xs"><Icon name="link" className="text-[18px] text-success" />Connected{conn.accountLabel ? ` to ${conn.accountLabel}` : ''} on Tallyforge. Machines, limits and alerts are set up there.</p>
      <div className="flex flex-wrap gap-gutter-xs">{link(ov?.links?.open, 'open_in_new', 'Open Tallyforge')}<button type="button" disabled={busy} onClick={onDisconnect} className="jt-btn-secondary text-light-error"><Icon name="link_off" />Disconnect</button></div>
      <FormError error={error} />
    </div>
  );
  if (oErr) return <>{head}<StateCard icon={oErr.state === 'not_open' ? 'schedule' : 'cloud_off'} tone="text-warning" title={oErr.state === 'not_open' ? 'Tallyforge isn’t open yet' : 'Tallyforge can’t be reached right now'} text={oErr.message}><button type="button" onClick={() => loadOverview(false)} className="jt-btn-secondary"><Icon name="refresh" />Try Again</button></StateCard></>;
  if (ov === undefined) return <>{head}<p className="font-body text-body-md text-light-on-surface-variant">Loading your machines…</p></>;
  if (!ov.machines.length) return <>{head}<StateCard icon="precision_manufacturing" title="No machines yet" text="Your Tallyforge account is connected, but it has no machines or processes yet. Add them on Tallyforge, and their reports show here.">{link(ov.links?.addMachine || ov.links?.open, 'add', 'Add a Machine on Tallyforge', true)}</StateCard></>;
  const [hIcon, hBox, hTone] = HEALTH_BOX[ov.health?.status] || ['info', 'border-light-outline-variant bg-light-surface-container-low', 'text-light-on-surface-variant'];
  const c = ov.counts || {};
  return (
    <>
      {head}
      <section role="status" aria-label="All your machines" className={`rounded-lg border p-gutter-lg flex flex-wrap items-start gap-gutter-md ${hBox}`}>
        <Icon name={hIcon} className={`text-[30px] shrink-0 ${hTone}`} />
        <div className="flex flex-col gap-1 flex-1 min-w-[200px]">
          <h2 className="font-title text-title-lg text-light-on-surface">{ov.health?.title || 'Your machines'}</h2>
          {ov.health?.text && <p className="font-body text-body-md text-light-on-surface">{ov.health.text}</p>}
          <p className="font-body text-body-sm text-light-on-surface-variant">{[c.machines != null && `${c.machines} machine${c.machines === 1 ? '' : 's'}`, c.processes ? `${c.processes} process${c.processes === 1 ? '' : 'es'}` : null, c.active_alerts != null && `${c.active_alerts} active alert${c.active_alerts === 1 ? '' : 's'}`, ov.generatedAt && `updated ${timeAgo(ov.generatedAt)}`].filter(Boolean).join(' · ')}</p>
        </div>
      </section>
      {ov.latestAlerts.length > 0 && (
        <section aria-label="Latest alerts" className="jt-card rounded-lg border border-light-outline-variant p-gutter-lg flex flex-col gap-gutter-sm">
          <h2 className="font-title text-title-md text-light-on-surface">Latest alerts</h2>
          <ul className="flex flex-col gap-gutter-sm">{ov.latestAlerts.map((a, i) => (
            <li key={i} className="flex flex-wrap items-start gap-gutter-sm"><Sev s={a.severity} /><div className="flex flex-col flex-1 min-w-[180px]"><b className="font-label text-label-lg">{a.title}</b><span className="font-body text-body-sm text-light-on-surface-variant">{[a.machine, a.value, a.raisedAt && timeAgo(a.raisedAt), a.state === 'active' ? 'still active' : a.state === 'cleared' ? 'back to normal' : a.state].filter(Boolean).join(' · ')}</span></div>{a.url && <a href={a.url} target="_blank" rel="noopener noreferrer" className="font-label text-label-md text-light-primary hover:underline">Open on Tallyforge</a>}</li>
          ))}</ul>
        </section>
      )}
      <section aria-label="Your machines" className="flex flex-col gap-gutter-sm">
        <div className="flex flex-wrap items-end justify-between gap-gutter-sm">
          <h2 className="font-title text-title-lg text-light-on-surface">Your machines</h2>
          <div role="group" aria-label="Period" className="inline-flex rounded-full border border-light-outline-variant bg-light-surface-container-lowest p-0.5">
            {PERIODS.map(([k, l]) => <button key={k} type="button" aria-pressed={period === k} onClick={() => setPeriod(k)} className={`px-gutter-md py-1.5 rounded-full font-label text-label-md ${period === k ? 'bg-light-on-surface text-light-surface' : 'text-light-on-surface'}`}>{l}</button>)}
          </div>
        </div>
        <div role="tablist" aria-label="Machines" className="flex gap-gutter-xs overflow-x-auto pb-1 -mx-1 px-1">
          {ov.machines.map((x) => (
            <button key={x.id} type="button" role="tab" aria-selected={pick === x.id} onClick={() => setPick(x.id)}
              className={`shrink-0 inline-flex items-center gap-gutter-xs rounded-lg border px-gutter-md py-gutter-sm font-label text-label-md ${pick === x.id ? 'border-accent bg-accent/10 text-light-on-surface' : 'border-light-outline-variant bg-light-surface-container-lowest text-light-on-surface'}`}>
              <span className={`w-2.5 h-2.5 rounded-full ${HEALTH_DOT[x.status] || 'bg-light-outline'}`} aria-hidden="true" />{x.name}
              {x.status && <span className="sr-only">: {HEALTH_WORD[x.status] || x.status}</span>}
            </button>
          ))}
        </div>
      </section>
      {rErr ? <StateCard icon="cloud_off" tone="text-warning" title={rErr.state === 'not_found' ? 'This machine isn’t in your account' : 'The report can’t be loaded right now'} text={rErr.message}><button type="button" onClick={loadReport} className="jt-btn-secondary"><Icon name="refresh" />Try Again</button></StateCard>
        : report === undefined ? <p className="font-body text-body-md text-light-on-surface-variant">Loading the report…</p>
          : <section aria-label={`Report: ${report.schema?.name || 'machine'}`} className="flex flex-col gap-gutter-sm">
              <div className="flex flex-wrap items-end justify-between gap-gutter-sm">
                <div className="flex flex-col"><h2 className="font-headline text-headline-md text-light-on-surface">{report.schema?.name}</h2><p className="font-body text-body-sm text-light-on-surface-variant">Report for the {report.period.label.toLowerCase()}{report.schema?.plant ? `, ${report.schema.plant}` : ''}</p></div>
                {link(ov.machines.find((x) => x.id === pick)?.url, 'tune', 'Change Limits on Tallyforge')}
              </div>
              <MachineReport report={report} />
            </section>}
    </>
  );
}

// A short line for My Dashboard: how the member's Tallyforge machines are doing (R29.5)
export function useForgeSummary(m) {
  const [s, setS] = useState(null);
  useEffect(() => {
    if (!m?.reports || m.status !== 'active' || m.connection?.status !== 'connected') return;
    forgeOverview(m.id).then((r) => {
      const o = r.overview; const n = o.machines.length;
      setS(!n ? 'Connected · no machines yet' : `${n} machine${n > 1 ? 's' : ''} · ${o.health?.title || ''}`.replace(/ · $/, ''));
    }).catch((e) => setS(e.state === 'connection_ended' ? 'Connection ended · connect again' : 'Connected · readings not reachable right now'));
  }, [m?.id, m?.reports, m?.status, m?.connection?.status]); // eslint-disable-line react-hooks/exhaustive-deps
  if (!m?.reports || m.status !== 'active') return null;
  const st = m.connection?.status;
  if (st !== 'connected') return st === 'cancelled' ? 'Approval cancelled · connect again' : st === 'ended' ? 'Connection ended · connect again' : 'Not connected yet · connect to see reports';
  return s || 'Connected · loading…';
}
