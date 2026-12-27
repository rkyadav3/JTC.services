// Vercel serverless function: POST /api/admin/onboard-member (v0.12, Rules R24.4)
// Lets the Jaipur Technology team (staff or Superadmin) create and onboard a member themselves: a system integrator,
// a bank, an OEM, a big company, or anyone the sales team signed up in person. The account opens approved, with the
// profile filled in, and the team hands the person their email and temporary password. Runs on the server only,
// because it needs the service role key.
import { createClient } from '@supabase/supabase-js';

const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
const TYPES = ['manufacturer', 'vendor', 'dealer', 'system_house', 'company', 'engineer', 'freelancer', 'service_company', 'trader', 'startup', 'other',
  'repair', 'insurance_agent', 'finance_agent', 'org_finance', 'org_insurance', 'org_solution', 'oem'];
const text = (v, n) => String(v ?? '').trim().slice(0, n);

export default async function handler(req, res) {
  if (req.method !== 'POST') { res.setHeader('Allow', 'POST'); return res.status(405).json({ error: 'Use POST.' }); }
  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL;
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !serviceKey) return res.status(500).json({ error: 'The server is missing SUPABASE_SERVICE_ROLE_KEY. Add it in Vercel → Settings → Environment Variables.' });
  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

  // Who is calling? Must be an active member of the Jaipur Technology team.
  const token = String(req.headers.authorization || '').replace(/^Bearer\s+/i, '');
  if (!token) return res.status(401).json({ error: 'Please log in first.' });
  const { data: who, error: whoErr } = await admin.auth.getUser(token);
  if (whoErr || !who?.user) return res.status(401).json({ error: 'Your session has ended. Log in again.' });
  const { data: me } = await admin.from('profiles').select('role, active, full_name').eq('id', who.user.id).single();
  if (!me || !me.active || !['staff', 'superadmin'].includes(me.role)) return res.status(403).json({ error: 'Only the Jaipur Technology team can onboard members.' });

  const b = req.body || {};
  const name = text(b.name, 120); const email = text(b.email, 200).toLowerCase(); const company = text(b.company, 160);
  const type = String(b.businessType || ''); const password = String(b.password || '');
  if (name.length < 2) return res.status(400).json({ error: 'Enter the person’s name.' });
  if (company.length < 2) return res.status(400).json({ error: 'Enter the company or organization.' });
  if (!EMAIL.test(email)) return res.status(400).json({ error: 'Enter a valid email.' });
  if (!TYPES.includes(type)) return res.status(400).json({ error: 'Pick a role from the search.' });
  if (password.length < 8) return res.status(400).json({ error: 'The temporary password must be at least 8 characters.' });
  const exp = b.experienceYears === '' || b.experienceYears == null ? '' : String(Math.round(Number(b.experienceYears)));
  if (exp !== '' && !(Number(exp) >= 0 && Number(exp) <= 80)) return res.status(400).json({ error: 'Enter years of experience as a number.' });

  const { data: created, error: createErr } = await admin.auth.admin.createUser({
    email, password, email_confirm: true,
    user_metadata: {
      full_name: name, company, business_type: type, role_title: text(b.roleTitle, 120), phone: text(b.phone, 30),
      serves: text(b.serves, 600), experience_years: exp, about: text(b.about, 1200), address: text(b.address, 300), city: text(b.city, 80),
      work: Array.isArray(b.work) ? b.work.slice(0, 10) : [],
    },
  });
  if (createErr) return res.status(400).json({ error: /already/i.test(createErr.message) ? 'An account with this email already exists.' : createErr.message });
  const id = created.user.id;

  // The database trigger made the profile; mark it approved and onboarded by this team member
  const full = { member_status: 'approved', listed: true, onboarded_by: me.full_name, status_changed_by: me.full_name, status_changed_at: new Date().toISOString(), profile_completed_at: new Date().toISOString() };
  let { error: updErr } = await admin.from('business_profiles').update(full).eq('user_id', id);
  if (updErr && /member_status|onboarded_by|status_changed|column/i.test(updErr.message)) {
    // Before the v0.11/v0.12 database update these columns do not exist yet
    ({ error: updErr } = await admin.from('business_profiles').update({ business_type: type, listed: true, profile_completed_at: full.profile_completed_at }).eq('user_id', id));
  }
  if (updErr) { await admin.auth.admin.deleteUser(id); return res.status(400).json({ error: /check constraint/i.test(updErr.message) ? 'This kind of member opens after the latest database update.' : updErr.message }); }
  const { data: bp } = await admin.from('business_profiles').select('slug, business_type').eq('user_id', id).single();
  return res.status(201).json({ userId: id, email, slug: bp?.slug || null, businessType: bp?.business_type || type });
}
