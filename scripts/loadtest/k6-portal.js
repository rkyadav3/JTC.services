// k6 load test for the Jaipur Technology portal. FOR A STAGING PROJECT ONLY.
// See LOADTEST.md. It signs in a pool of load-test customers once, then many
// virtual users repeat what a real customer does on the dashboard.
//
//   k6 run -e SUPABASE_URL=https://xyz.supabase.co -e ANON_KEY=... \
//          -e SITE_URL=https://your-staging.vercel.app scripts/loadtest/k6-portal.js
//
// Options (with -e): USERS (sign-ins to make, default 100), LOGIN_GAP_MS (wait
// between sign-ins, default 2100 to stay under Supabase's default limit of 150
// sign-ins per 5 minutes per IP), PEAK (most virtual users, default 500),
// WRITE=1 (also send chat messages), SITE_URL (also load the web page).
import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate, Trend } from 'k6/metrics';

const URL = __ENV.SUPABASE_URL;
const ANON = __ENV.ANON_KEY;
const SITE = __ENV.SITE_URL || '';
const USERS = Number(__ENV.USERS || 100);
const GAP = Number(__ENV.LOGIN_GAP_MS || 2100);
const PEAK = Number(__ENV.PEAK || 500);
const WRITE = __ENV.WRITE === '1';

const rpcTime = new Trend('rpc_ms', true);
const failed = new Rate('failed_calls');

export const options = {
  setupTimeout: `${Math.ceil((USERS * GAP) / 1000) + 120}s`,
  scenarios: {
    customers: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: '2m', target: Math.round(PEAK * 0.2) },
        { duration: '3m', target: Math.round(PEAK * 0.2) },
        { duration: '3m', target: PEAK },
        { duration: '5m', target: PEAK },
        { duration: '2m', target: 0 },
      ],
      gracefulRampDown: '30s',
    },
  },
  thresholds: {
    rpc_ms: ['p(95)<800'],          // 95% of database calls answer within 0.8 s
    failed_calls: ['rate<0.01'],    // fewer than 1% fail
  },
};

export function setup() {
  if (!URL || !ANON) throw new Error('Set SUPABASE_URL and ANON_KEY (use a staging project).');
  const tokens = [];
  for (let i = 1; i <= USERS; i++) {
    const email = `lt-customer-${String(i).padStart(6, '0')}@loadtest.example`;
    const r = http.post(`${URL}/auth/v1/token?grant_type=password`, JSON.stringify({ email, password: 'Demo@1234' }),
      { headers: { apikey: ANON, 'Content-Type': 'application/json' }, tags: { name: 'sign-in' } });
    if (r.status === 200) tokens.push(r.json('access_token'));
    else console.warn(`Sign-in ${email} failed: ${r.status} ${String(r.body).slice(0, 120)}`);
    sleep(GAP / 1000);
  }
  if (tokens.length === 0) throw new Error('No sign-ins worked. Did you run scripts/loadtest/seed_1lakh.sql on this project?');
  console.log(`Signed in ${tokens.length} load-test customers. Tokens last 1 hour, so keep the test under an hour.`);
  return { tokens };
}

function rpc(token, fn, body = {}) {
  const r = http.post(`${URL}/rest/v1/rpc/${fn}`, JSON.stringify(body), {
    headers: { apikey: ANON, Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    tags: { name: fn },
  });
  rpcTime.add(r.timings.duration, { fn });
  const ok = check(r, { [`${fn} 200`]: (x) => x.status === 200 });
  failed.add(!ok);
  return r;
}

export default function (data) {
  const token = data.tokens[(__VU + __ITER) % data.tokens.length];
  if (SITE && __ITER === 0) http.get(SITE, { tags: { name: 'web page' } });
  // Opening the dashboard
  rpc(token, 'customer_overview');
  rpc(token, 'chat_unread_total');
  rpc(token, 'list_meetings', { p_scope: 'upcoming' });
  sleep(2 + Math.random() * 3);
  // My Requests and Messages
  rpc(token, 'my_requests');
  const chats = rpc(token, 'my_chats');
  sleep(2 + Math.random() * 3);
  if (WRITE && Math.random() < 0.3) {
    let list = [];
    try { list = chats.json() || []; } catch (e) { list = []; }
    if (list.length) {
      rpc(token, 'chat_history', { p_thread: list[0].id });
      rpc(token, 'send_chat', { p_thread: list[0].id, p_body: 'Load test message, please ignore' });
    }
  }
  sleep(3 + Math.random() * 5);
}
