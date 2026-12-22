// Loads the demo accounts and data into your Supabase project.
//   npm run seed
// Needs VITE_SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY in .env.local (or .env).
// It WIPES requests, offers and banks, so only run it on a demo/test project.
import fs from 'node:fs';
import { createClient } from '@supabase/supabase-js';

for (const f of ['.env.local', '.env']) {
  if (fs.existsSync(f) && typeof process.loadEnvFile === 'function') {
    const before = { ...process.env };
    process.loadEnvFile(f);
    Object.assign(process.env, before);
  }
}
const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL;
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key) {
  console.error('Set VITE_SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY in .env.local first.');
  process.exit(1);
}

export const DEMO_PASSWORD = 'Demo@1234';
const ACCOUNTS = [
  ['arjun.sharma@jaipurtech.in', 'Arjun Sharma'],
  ['pooja.rathi@jaipurtech.in', 'Pooja Rathi'],
  ['vikram@aravalliprecision.in', 'Vikram Rathore'],
  ['meera@sitapuraauto.in', 'Meera Kulkarni'],
  ['rohan@kukasforgings.in', 'Rohan Deshmukh'],
  ['ananya@bhiwadisteel.in', 'Ananya Verma'],
  ['credit.desk@hdfcbank-partner.in', 'Neha Agarwal'],
  ['machinery@sidbi-partner.in', 'Sanjay Iyer'],
  ['corporate@icici-partner.in', 'Kavita Menon'],
  ['sme@sbi-partner.in', 'Rajesh Gupta'],
  // Marketplace providers
  ['sales@apexcontrols.in', 'Karan Mehta'],
  ['services@jaipurmechatronics.in', 'Priya Shekhawat'],
  ['projects@rajputanasi.in', 'Devendra Singh'],
];

const sb = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });

async function findUser(email) {
  for (let page = 1; page < 50; page++) {
    const { data, error } = await sb.auth.admin.listUsers({ page, perPage: 200 });
    if (error) throw error;
    const hit = data.users.find((u) => u.email?.toLowerCase() === email);
    if (hit || data.users.length < 200) return hit || null;
  }
  return null;
}

for (const [email, name] of ACCOUNTS) {
  const { error } = await sb.auth.admin.createUser({ email, password: DEMO_PASSWORD, email_confirm: true, user_metadata: { full_name: name } });
  if (error) {
    if (!/already/i.test(error.message)) throw error;
    const existing = await findUser(email);
    if (existing) await sb.auth.admin.updateUserById(existing.id, { password: DEMO_PASSWORD, email_confirm: true });
    console.log(`  exists, password reset: ${email}`);
  } else {
    console.log(`  created: ${email}`);
  }
}

const { data, error } = await sb.rpc('seed_demo_data');
if (error) {
  console.error('Loading demo data failed:', error.message);
  console.error('Have you run the SQL in supabase/migrations first?');
  process.exit(1);
}
const market = await sb.rpc('seed_marketplace_demo');
if (market.error) {
  console.error('Loading marketplace demo data failed:', market.error.message);
  console.error('Have you run supabase/migrations/20261221110000_marketplace.sql?');
  process.exit(1);
}
const platform = await sb.rpc('seed_platform_demo');
if (platform.error) {
  console.error('Loading platform demo data failed:', platform.error.message);
  console.error('Have you run the whole jaipur-portal-supabase-schema.sql?');
  process.exit(1);
}
const b2b = await sb.rpc('seed_b2b_demo');
if (b2b.error) {
  console.error('Loading B2B demo data failed:', b2b.error.message);
  console.error('Have you run the whole jaipur-portal-supabase-schema.sql?');
  process.exit(1);
}
console.log(`\n${data}. ${market.data}. ${platform.data}. ${b2b.data}. All demo accounts use the password ${DEMO_PASSWORD}`);
console.log('  Type 3 Superadmin: arjun.sharma@jaipurtech.in (User Login → Operations Center)');
console.log('  Type 3 Team:       pooja.rathi@jaipurtech.in (User Login → Operations Center)');
console.log('  Type 2 Customer:   vikram@aravalliprecision.in (User Login → My Dashboard)');
console.log('  Type 1 Bank:       credit.desk@hdfcbank-partner.in (Partner Login → HDFC Bank Industrial Desk)');
console.log('  Type 1 Provider:   sales@apexcontrols.in (User Login → Provider Dashboard)');
console.log('  Type 1 Provider:   services@jaipurmechatronics.in (User Login → Provider Dashboard)');
console.log('  Applicant:         projects@rajputanasi.in (User Login; provider application waiting for the Superadmin)');
