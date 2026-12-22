// Vercel serverless function: GET or POST /api/health/check
// Checks the https address of every active service that has one and records
// the result; two failures in a row mark it down and email the customer
// (Rules R4.4). Runs from Vercel Cron, or when a team member presses "Check now".
import dns from 'node:dns/promises';
import net from 'node:net';
import { adminClient, allowJob } from '../_lib/server.js';

// Never call private or local addresses, even if a host name points there
function privateIp(ip) {
  if (net.isIPv4(ip)) {
    const [a, b] = ip.split('.').map(Number);
    return a === 10 || a === 127 || a === 0 || (a === 169 && b === 254) || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168) || (a === 100 && b >= 64 && b <= 127) || a >= 224;
  }
  const v = ip.toLowerCase();
  return v === '::1' || v === '::' || v.startsWith('fc') || v.startsWith('fd') || v.startsWith('fe80') || v.startsWith('::ffff:');
}

export async function checkUrl(raw) {
  const started = Date.now();
  let url;
  try { url = new URL(raw); } catch { return { ok: false, code: null, ms: 0, error: 'Not a valid address' }; }
  if (url.protocol !== 'https:' || net.isIP(url.hostname)) return { ok: false, code: null, ms: 0, error: 'Only https host names are checked' };
  try {
    const addrs = await dns.lookup(url.hostname, { all: true });
    if (!addrs.length || addrs.some((a) => privateIp(a.address))) return { ok: false, code: null, ms: 0, error: 'Address is private' };
  } catch {
    return { ok: false, code: null, ms: Date.now() - started, error: 'Host name not found' };
  }
  try {
    const r = await fetch(url, { method: 'GET', redirect: 'manual', signal: AbortSignal.timeout(8000), headers: { 'User-Agent': 'JaipurTechnology-UptimeCheck/1.0' } });
    return { ok: r.status >= 200 && r.status < 400, code: r.status, ms: Date.now() - started, error: r.status >= 400 ? `HTTP ${r.status}` : '' };
  } catch (x) {
    return { ok: false, code: null, ms: Date.now() - started, error: x?.name === 'TimeoutError' ? 'No answer in 8 seconds' : 'Could not connect' };
  }
}

export default async function handler(req, res) {
  if (!['GET', 'POST'].includes(req.method)) {
    res.setHeader('Allow', 'GET, POST');
    return res.status(405).json({ error: 'Use GET or POST.' });
  }
  const admin = adminClient();
  if (!admin) return res.status(500).json({ error: 'The server is missing SUPABASE_SERVICE_ROLE_KEY.' });
  const allowed = await allowJob(req, admin, ['staff', 'superadmin']);
  if (!allowed.ok) return res.status(allowed.status).json({ error: allowed.error });

  const { data: targets, error } = await admin.rpc('monitor_targets');
  if (error) return res.status(500).json({ error: error.message });
  const list = (targets || []).slice(0, 60);
  const results = [];
  for (let i = 0; i < list.length; i += 6) {
    const chunk = list.slice(i, i + 6);
    const out = await Promise.all(chunk.map(async (t) => ({ id: t.id, ...(await checkUrl(t.url)) })));
    for (const r of out) {
      await admin.rpc('record_monitor_result', { p_id: r.id, p_ok: r.ok, p_status_code: r.code, p_ms: r.ms, p_error: r.error });
      results.push({ id: r.id, ok: r.ok, code: r.code, ms: r.ms });
    }
  }
  return res.status(200).json({ checked: results.length, down: results.filter((r) => !r.ok).length, results });
}
