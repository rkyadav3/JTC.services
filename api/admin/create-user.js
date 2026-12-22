// Vercel serverless function: POST /api/admin/create-user
// Lets a signed-in Superadmin create an account: customers, providers, bank or
// NBFC officers, Jaipur Technology team members (staff) or other Superadmins. It needs the service role key, so it runs on the
// server and never in the browser.
import { createClient } from '@supabase/supabase-js';

const ROLES = ['customer', 'provider', 'partner', 'staff', 'superadmin'];
const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.setHeader('Allow', 'POST');
    return res.status(405).json({ error: 'Use POST.' });
  }
  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL;
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !serviceKey) {
    return res.status(500).json({ error: 'The server is missing SUPABASE_SERVICE_ROLE_KEY. Add it in Vercel → Settings → Environment Variables.' });
  }
  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

  // Who is calling? Must be an active superadmin.
  const token = String(req.headers.authorization || '').replace(/^Bearer\s+/i, '');
  if (!token) return res.status(401).json({ error: 'Please log in first.' });
  const { data: who, error: whoErr } = await admin.auth.getUser(token);
  if (whoErr || !who?.user) return res.status(401).json({ error: 'Your session has ended. Log in again.' });
  const { data: me } = await admin.from('profiles').select('role, active').eq('id', who.user.id).single();
  if (!me || !me.active || me.role !== 'superadmin') return res.status(403).json({ error: 'Only a Superadmin can add users.' });

  // Validate input
  const body = req.body || {};
  const name = String(body.name || '').trim();
  const email = String(body.email || '').trim().toLowerCase();
  const role = String(body.role || '');
  const password = String(body.password || '');
  const company = String(body.company || '').trim().slice(0, 160);
  const bankId = body.bankId ? String(body.bankId) : null;
  if (name.length < 2) return res.status(400).json({ error: 'Enter a name.' });
  if (!EMAIL.test(email)) return res.status(400).json({ error: 'Enter a valid email.' });
  if (!ROLES.includes(role)) return res.status(400).json({ error: 'Pick a role.' });
  if (password.length < 8) return res.status(400).json({ error: 'Temporary password must be at least 8 characters.' });

  let bank = null;
  if (role === 'partner') {
    if (!bankId) return res.status(400).json({ error: 'Pick the bank this officer works for.' });
    const { data } = await admin.from('banks').select('id, name').eq('id', bankId).single();
    if (!data) return res.status(400).json({ error: 'Unknown bank.' });
    bank = data;
  }

  const { data: created, error: createErr } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: name, company: bank ? bank.name : company },
  });
  if (createErr) {
    const msg = /already/i.test(createErr.message) ? 'An account with this email already exists.' : createErr.message;
    return res.status(400).json({ error: msg });
  }

  // The database trigger made a customer profile; set the real role now.
  const { data: profile, error: updErr } = await admin
    .from('profiles')
    .update({ role, bank_id: bank ? bank.id : null, full_name: name, company: bank ? bank.name : company })
    .eq('id', created.user.id)
    .select('id, email, full_name, role, company, bank_id, active')
    .single();
  if (updErr) {
    await admin.auth.admin.deleteUser(created.user.id); // don't leave a half-made account
    return res.status(400).json({ error: updErr.message });
  }
  return res.status(201).json({ user: profile });
}
