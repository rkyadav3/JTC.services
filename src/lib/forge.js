// The member's Tallyforge connection and reports, through api/services/forge.js (Rules R29).
// The browser never sees the member's access or any secret: it sends only its own sign-in.
import { supabase } from './supabase.js';

async function call(action, { method = 'GET', params = {}, body } = {}) {
  const { data: s } = await supabase.auth.getSession();
  const qs = new URLSearchParams({ action, ...params }).toString();
  const r = await fetch(`/api/services/forge?${qs}`, {
    method, headers: { Authorization: `Bearer ${s?.session?.access_token || ''}`, ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  let data = {}; try { data = await r.json(); } catch { /* not json */ }
  if (!r.ok) { const e = new Error(data.error || 'Tallyforge can’t be reached right now.'); e.state = data.state || 'unreachable'; e.status = r.status; throw e; }
  return data;
}
export const forgeStatus = () => call('status');
export const forgeStart = (memberOfferingId) => call('start', { method: 'POST', body: { memberOfferingId } });
export const forgeFinish = (b) => call('finish', { method: 'POST', body: b });
export const forgeDisconnect = (memberOfferingId) => call('disconnect', { method: 'POST', body: { memberOfferingId } });
export const forgeOverview = (offering) => call('overview', { params: { offering } });
export const forgeReport = (offering, machine, period) => call('report', { params: { offering, machine, period } });
