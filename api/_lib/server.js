// Shared helpers for the server functions in api/. Files in api/_lib are not routes.
import { createClient } from '@supabase/supabase-js';

export function adminClient() {
  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) return null;
  return createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
}

// Rules R8.4: a server job runs for Vercel Cron (CRON_SECRET) or a signed-in, active user.
// p_roles limits which signed-in users may start it.
export async function allowJob(req, admin, roles) {
  const header = String(req.headers.authorization || '');
  const secret = process.env.CRON_SECRET;
  if (secret && header === `Bearer ${secret}`) return { ok: true, by: 'cron' };
  const token = header.replace(/^Bearer\s+/i, '');
  if (!token) return { ok: false, status: 401, error: 'Please log in first.' };
  const { data, error } = await admin.auth.getUser(token);
  if (error || !data?.user) return { ok: false, status: 401, error: 'Your session has ended. Log in again.' };
  const { data: me } = await admin.from('profiles').select('role, active').eq('id', data.user.id).single();
  if (!me || !me.active) return { ok: false, status: 403, error: 'This account cannot do this.' };
  if (roles && !roles.includes(me.role)) return { ok: false, status: 403, error: 'Only the Jaipur Technology team can do this.' };
  return { ok: true, by: me.role };
}
