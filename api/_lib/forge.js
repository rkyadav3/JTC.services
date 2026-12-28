// Talking to Tallyforge from the server (Rules R29), per /mnt/project-files/tallyforge/jtc-connect-contract.md v1:
// OAuth 2 authorization code with PKCE and a pushed request. Only this file knows the contract.
// Settings (Vercel, Project, Settings, Environment Variables; server only, never a VITE_ name):
//   TALLYFORGE_URL            Tallyforge's address, no slash at the end
//   TALLYFORGE_CLIENT_ID      jtc
//   TALLYFORGE_CLIENT_SECRET  the shared secret, the same one typed into Tallyforge
//   TALLYFORGE_REDIRECT_URI   the return address, exactly as saved on Tallyforge: https://<portal>/services/connected
// Members' tokens are stored only sealed (AES-256-GCM) with a key derived from the client secret, so changing the
// secret simply asks members to connect again.
import crypto from 'node:crypto';

export const forgeBase = () => String(process.env.TALLYFORGE_URL || '').replace(/\/+$/, '');
export const redirectUri = () => String(process.env.TALLYFORGE_REDIRECT_URI || '');
export const forgeReady = () => /^https?:\/\//.test(forgeBase()) && !!process.env.TALLYFORGE_CLIENT_ID
  && String(process.env.TALLYFORGE_CLIENT_SECRET || '').length >= 16 && /^https?:\/\//.test(redirectUri());

const sealKey = () => Buffer.from(crypto.hkdfSync('sha256', String(process.env.TALLYFORGE_CLIENT_SECRET), 'jtc-portal', 'tallyforge-token-seal-v1', 32));
const b64 = (b) => Buffer.from(b).toString('base64url');
export function seal(text) {
  const iv = crypto.randomBytes(12);
  const c = crypto.createCipheriv('aes-256-gcm', sealKey(), iv);
  return `${b64(iv)}.${b64(Buffer.concat([c.update(String(text), 'utf8'), c.final(), c.getAuthTag()]))}`;
}
export function unseal(sealed) {
  const [iv, body] = String(sealed || '').split('.');
  const buf = Buffer.from(body || '', 'base64url');
  const d = crypto.createDecipheriv('aes-256-gcm', sealKey(), Buffer.from(iv || '', 'base64url'));
  d.setAuthTag(buf.subarray(buf.length - 16));
  return Buffer.concat([d.update(buf.subarray(0, buf.length - 16)), d.final()]).toString('utf8');
}
export const randomText = (n = 48) => crypto.randomBytes(n).toString('base64url');
export const sha256hex = (s) => crypto.createHash('sha256').update(String(s)).digest('hex');
const challenge = (verifier) => crypto.createHash('sha256').update(verifier).digest('base64url');

async function call(path, { method = 'GET', bearer, basic, body } = {}) {
  const ctl = new AbortController(); const timer = setTimeout(() => ctl.abort(), 15000);
  const auth = basic ? `Basic ${Buffer.from(`${process.env.TALLYFORGE_CLIENT_ID}:${process.env.TALLYFORGE_CLIENT_SECRET}`).toString('base64')}` : bearer ? `Bearer ${bearer}` : undefined;
  try {
    const r = await fetch(`${forgeBase()}${path}`, {
      method, signal: ctl.signal,
      headers: { Accept: 'application/json', ...(auth ? { Authorization: auth } : {}), ...(body ? { 'Content-Type': 'application/json' } : {}) },
      body: body ? JSON.stringify(body) : undefined,
    });
    let data = null; try { data = await r.json(); } catch { /* not json */ }
    return { ok: r.ok, status: r.status, code: data?.error || null, data };
  } catch { return { ok: false, status: 0, code: 'unreachable', data: null }; } finally { clearTimeout(timer); }
}

// 1. Ask for a connection for this member; returns the one-time approval address
export async function requestConnection({ state, verifier, member }) {
  const r = await call('/api/connect/request', { method: 'POST', basic: true, body: {
    response_type: 'code', redirect_uri: redirectUri(), state, code_challenge: challenge(verifier), code_challenge_method: 'S256', scope: 'reports.read',
    member: { id: member.id, name: member.name, ...(member.company ? { company: member.company } : {}), ...(member.email ? { email: member.email } : {}) },
  } });
  if (r.status === 201 || (r.ok && r.data?.connect_url)) return { ok: true, url: r.data.connect_url };
  return { ok: false, status: r.status, code: r.code };
}
// 3. Swap the one-time code (and a refresh token later) for tokens
function tokens(r) {
  if (!r.ok || !r.data?.access_token) return { ok: false, status: r.status, code: r.code };
  const d = r.data;
  return { ok: true, access: d.access_token, refresh: d.refresh_token, expiresAt: new Date(Date.now() + Math.max(60, (Number(d.expires_in) || 3600) - 60) * 1000).toISOString(),
    connectionId: String(d.connection?.id || ''), accountLabel: String(d.connection?.company?.name || '').slice(0, 120), memberId: d.connection?.member_id };
}
export const exchangeCode = async (code, verifier) => tokens(await call('/api/connect/token', { method: 'POST', basic: true, body: { grant_type: 'authorization_code', code, redirect_uri: redirectUri(), code_verifier: verifier } }));
export const refreshTokens = async (refresh) => tokens(await call('/api/connect/token', { method: 'POST', basic: true, body: { grant_type: 'refresh_token', refresh_token: refresh } }));
// 4. What JTC reads
export const overview = (access) => call('/api/connect/overview', { bearer: access });
export const report = (access, id, period) => call(`/api/connect/report/${encodeURIComponent(id)}?period=${period}`, { bearer: access });
// 5. Ending it from JTC
export const revoke = (refresh) => call('/api/connect/revoke', { method: 'POST', basic: true, body: { refresh_token: refresh } });
