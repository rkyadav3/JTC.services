// Vercel serverless function: /api/services/forge?action=...   (Rules R29; jtc-connect-contract.md v1)
// The member's own Tallyforge connection. Every action first asks the database, as the signed-in member, through
// service_connection_step(): only the owner of an active purchase gets anywhere, and the connection is always picked
// from the signed-in member, never from an id the browser sends. Tokens are stored only sealed and never leave here.
//   GET  status                                   -> {open}
//   POST start       {memberOfferingId}           -> {url} of the approval page on Tallyforge
//   POST finish      {state, code} | {state, error} (from /services/connected) -> {memberOfferingId, status}
//   POST disconnect  {memberOfferingId}
//   GET  overview    ?offering=                    -> {overview} the dashboard card and the list of machines
//   GET  report      ?offering=&machine=&period=   -> {report}
import { createClient } from '@supabase/supabase-js';
import { exchangeCode, forgeReady, overview, randomText, refreshTokens, report, requestConnection, revoke, seal, sha256hex, unseal } from '../_lib/forge.js';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const PERIODS = new Set(['1h', '24h', '7d', '30d']);
const SOON = 'Connecting to Tallyforge opens soon. Your purchase is saved, and you can connect here once it opens.';
const send = (res, status, body) => { res.setHeader('Cache-Control', 'private, no-store'); return res.status(status).json(body); };
const fail = (res, status, state, error) => send(res, status, { state, error });

// Members see the report in the portal: no ids from the other side
function cleanReport(rep) {
  const r = JSON.parse(JSON.stringify(rep || {}));
  if (r.schema) { delete r.schema.schema_id; delete r.schema.links; }
  for (const x of r.needs_attention?.items || []) delete x.alert_id;
  for (const x of r.alerts?.latest || []) delete x.alert_id;
  delete r.links;
  return r;
}
function cleanOverview(o) {
  const ok = (u) => (typeof u === 'string' && /^https:\/\//.test(u) ? u : null);
  return {
    generatedAt: o.generated_at || null, company: o.company?.name || null, timezone: o.company?.timezone || 'Asia/Kolkata',
    health: o.health || null, counts: o.counts || null,
    machines: (o.machines || []).slice(0, 300).map((x) => ({ id: String(x.schema_id), name: String(x.name || 'Machine'), kind: x.kind === 'process' ? 'process' : 'machine', plant: x.plant || null, status: x.status || null, lastReadingAt: x.last_reading_at || null, activeAlerts: Number(x.active_alerts) || 0, url: ok(x.tallyforge_url) })),
    latestAlerts: (o.latest_alerts || []).filter((a) => a && typeof a === 'object').slice(0, 5).map((a) => ({ machine: a.machine, severity: a.severity, title: a.title, value: a.value, state: a.state, raisedAt: a.raised_at, url: ok(a.tallyforge_url) })),
    links: { open: ok(o.links?.open), addMachine: ok(o.links?.add_machine), connection: ok(o.links?.connection) },
  };
}

export default async function handler(req, res) {
  const q = req.query || Object.fromEntries(new URL(req.url, 'http://x').searchParams);
  const action = String(q.action || '');
  const body = typeof req.body === 'object' && req.body ? req.body : {};
  if (req.method === 'GET' && action === 'status') return send(res, 200, { open: forgeReady() });

  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL;
  const anon = process.env.SUPABASE_ANON_KEY || process.env.VITE_SUPABASE_ANON_KEY;
  if (!url || !anon) return fail(res, 500, 'error', 'The server is missing its settings.');
  const jwt = String(req.headers.authorization || '').replace(/^Bearer\s+/i, '');
  if (!jwt) return fail(res, 401, 'signed_out', 'Please log in first.');
  const asUser = createClient(url, anon, { auth: { persistSession: false, autoRefreshToken: false }, global: { headers: { Authorization: `Bearer ${jwt}` } } });
  const step = async (p) => {
    const { data, error } = await asUser.rpc('service_connection_step', { p });
    if (!error) return { data };
    if (error.code === 'P0001') return { stop: [410, 'ended', error.message] };
    if (error.code === 'P0003') return { stop: [409, 'not_connected', 'Connect your Tallyforge account first.'] };
    if (error.code === 'P0002') return { stop: [403, 'not_yours', error.message] };
    if (error.code === '22023') return { stop: [400, 'bad_request', error.message] };
    if (error.code === 'PGRST202') return { stop: [503, 'not_open', SOON] };
    return { stop: [401, 'signed_out', 'Your session has ended. Log in again.'] };
  };

  if (req.method === 'POST' && action === 'start') {
    const id = String(body.memberOfferingId || '');
    if (!UUID.test(id)) return fail(res, 400, 'bad_request', 'That purchase was not found.');
    if (!forgeReady()) return fail(res, 503, 'not_open', SOON);
    const { data: u } = await asUser.auth.getUser(jwt);
    if (!u?.user) return fail(res, 401, 'signed_out', 'Your session has ended. Log in again.');
    const { data: prof } = await asUser.from('profiles').select('id, full_name, company, email').eq('id', u.user.id).single();
    const state = randomText(32); const verifier = randomText(48);
    const r = await step({ step: 'start', memberOfferingId: id, stateHash: sha256hex(state), sealedVerifier: seal(verifier) });
    if (r.stop) return fail(res, ...r.stop);
    const x = await requestConnection({ state, verifier, member: { id: u.user.id, name: prof?.full_name || u.user.email, company: prof?.company, email: prof?.email || u.user.email } });
    if (!x.ok) {
      console.error('tallyforge request', x.status, x.code);
      if (x.code === 'connect_off' || x.status === 503) return fail(res, 503, 'not_open', SOON);
      return fail(res, 502, 'unreachable', 'Tallyforge can’t be reached right now. Try again in a few minutes.');
    }
    return send(res, 200, { url: x.url });
  }

  if (req.method === 'POST' && action === 'finish') {
    const state = String(body.state || '');
    if (state.length < 16 || state.length > 512) return fail(res, 400, 'bad_request', 'That approval was not found. Start again from your dashboard.');
    const stateHash = sha256hex(state);
    if (body.error || !body.code) {
      const r = await step({ step: 'cancel', stateHash });
      if (r.stop) return fail(res, ...r.stop);
      return send(res, 200, { memberOfferingId: r.data.memberOfferingId, status: 'cancelled' });
    }
    if (!forgeReady()) return fail(res, 503, 'not_open', SOON);
    // The state must be one this portal made for the member signed in here, unused and under 30 minutes old
    const found = await step({ step: 'finish', stateHash });
    if (found.stop) return fail(res, ...found.stop);
    let verifier; try { verifier = unseal(found.data.sealedVerifier); } catch { return fail(res, 400, 'bad_request', 'Start again from your dashboard.'); }
    const t = await exchangeCode(String(body.code).slice(0, 2000), verifier);
    if (!t.ok) {
      console.error('tallyforge token', t.status, t.code);
      await step({ step: 'cancel', stateHash });
      return fail(res, 502, 'unreachable', 'Tallyforge didn’t confirm the approval. Press Connect to Forge to try again.');
    }
    if (t.memberId && String(t.memberId) !== String(found.data.memberId)) {
      await step({ step: 'cancel', stateHash }); await revoke(t.refresh);
      return fail(res, 403, 'not_yours', 'That approval was for another account, so nothing was connected.');
    }
    const saved = await step({ step: 'save', stateHash, sealedRefresh: seal(t.refresh), sealedToken: seal(t.access), tokenExpiresAt: t.expiresAt, connectionId: t.connectionId, accountLabel: t.accountLabel });
    if (saved.stop) return fail(res, ...saved.stop);
    return send(res, 200, { memberOfferingId: saved.data.memberOfferingId, status: 'connected' });
  }

  const offering = String(body.memberOfferingId || q.offering || '');
  if (!UUID.test(offering)) return fail(res, 400, 'bad_request', 'That purchase was not found.');

  if (req.method === 'POST' && action === 'disconnect') {
    const u = await step({ step: 'use', memberOfferingId: offering });
    if (u.data?.sealedRefresh && forgeReady()) { try { await revoke(unseal(u.data.sealedRefresh)); } catch { /* ended here either way */ } }
    const r = await step({ step: 'end', memberOfferingId: offering });
    if (r.stop) return fail(res, ...r.stop);
    return send(res, 200, { status: 'ended' });
  }

  if (req.method === 'GET' && (action === 'overview' || action === 'report')) {
    const u = await step({ step: 'use', memberOfferingId: offering });
    if (u.stop) return fail(res, ...u.stop);
    if (!forgeReady()) return fail(res, 503, 'not_open', SOON);
    const ended = async () => { await step({ step: 'end', memberOfferingId: offering }); return fail(res, 409, 'connection_ended', 'Your Tallyforge connection has ended. Connect again to see your reports.'); };
    let access = null; let refresh;
    try { refresh = unseal(u.data.sealedRefresh); if (u.data.sealedToken && Date.parse(u.data.tokenExpiresAt) > Date.now()) access = unseal(u.data.sealedToken); } catch { return ended(); }
    const fresh = async () => {
      const t = await refreshTokens(refresh);
      if (!t.ok) return t;
      await step({ step: 'cache', memberOfferingId: offering, sealedToken: seal(t.access), tokenExpiresAt: t.expiresAt });
      access = t.access; return t;
    };
    if (!access) { const t = await fresh(); if (!t.ok) return t.code === 'invalid_grant' || t.status === 400 ? ended() : t.code === 'connect_off' ? fail(res, 503, 'not_open', SOON) : fail(res, 502, 'unreachable', 'Tallyforge can’t be reached right now. Try again in a few minutes.'); }
    let period = '24h'; let machine = '';
    if (action === 'report') {
      machine = String(q.machine || ''); period = String(q.period || '24h');
      if (!/^[A-Za-z0-9_-]{1,64}$/.test(machine)) return fail(res, 400, 'bad_request', 'That machine was not found.');
      if (!PERIODS.has(period)) return fail(res, 400, 'bad_request', 'Pick 1 hour, 24 hours, 7 days or 30 days.');
    }
    const read = () => (action === 'overview' ? overview(access) : report(access, machine, period));
    let r = await read();
    if (r.status === 401 && r.code === 'invalid_token') {
      const t = await fresh();
      if (t.ok) r = await read();
      else if (t.code === 'invalid_grant' || t.status === 400) return ended(); // the refresh token no longer works: the connection ended on Tallyforge
    }
    if (r.ok && action === 'overview') return send(res, 200, { overview: cleanOverview(r.data) });
    if (r.ok && r.data?.health) return send(res, 200, { report: cleanReport(r.data) });
    console.error('tallyforge read', action, r.status, r.code);
    if (r.code === 'connection_ended' || (r.status === 401 && r.code !== 'invalid_token')) return ended();
    if (r.code === 'connect_off') return fail(res, 503, 'not_open', SOON);
    if (r.status === 404) return fail(res, 404, 'not_found', 'That machine isn’t in your Tallyforge account.');
    if (r.status === 429) return fail(res, 503, 'busy', 'Too many people are looking right now. Try again in a minute.');
    return fail(res, 502, 'unreachable', 'Tallyforge can’t be reached right now. Try again in a few minutes.');
  }
  return fail(res, 404, 'bad_request', 'Not found.');
}
