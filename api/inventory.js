// Vercel serverless function behind /api/v1/<what> (see the rewrite in vercel.json). Rules R35.
// Other platforms send a business's data here with the key that business made under Inventory, Connect:
//   GET  /api/v1/check       does this key work?
//   POST /api/v1/items       add or update items
//   POST /api/v1/stock       stock in, out or counted
//   POST /api/v1/sales       a sale: makes the bill and takes the stock out
//   POST /api/v1/purchases   a purchase: brings the stock in
// Header: Authorization: Bearer <key>. Body: JSON. The guide for developers is built in src/lib/inventoryApi.js.
// This file only passes the key and the message to inv_api() in the database, which decides everything. It needs no secret of its
// own. There is no CORS on purpose: a key belongs on a server, never in a web page.
import { createClient } from '@supabase/supabase-js';

const POST = new Set(['items', 'stock', 'sales', 'purchases']);
const send = (res, status, body, headers = {}) => {
  res.setHeader('Cache-Control', 'no-store');
  for (const [k, v] of Object.entries(headers)) res.setHeader(k, v);
  return res.status(status).json(body);
};
const fail = (res, status, error, message, headers) => send(res, status, { ok: false, error, message }, headers);

export default async function handler(req, res) {
  const q = req.query || Object.fromEntries(new URL(req.url, 'http://x').searchParams);
  const what = String((Array.isArray(q.what) ? q.what[0] : q.what) || '').toLowerCase();
  if (what !== 'check' && !POST.has(what)) return fail(res, 404, 'not_found', 'Send to /api/v1/items, /stock, /sales or /purchases.');
  const method = what === 'check' ? 'GET' : 'POST';
  if (req.method !== method) return fail(res, 405, 'wrong_method', `Use ${method} here.`, { Allow: method });

  const auth = String(req.headers.authorization || '');
  const key = (/^Bearer\s+(\S+)\s*$/i.exec(auth)?.[1] || String(req.headers['x-api-key'] || '')).trim();
  if (!key) return fail(res, 401, 'no_key', 'Send your key in the header: Authorization: Bearer YOUR_KEY', { 'WWW-Authenticate': 'Bearer' });

  let body = null;
  if (method === 'POST') {
    try {
      body = req.body; // Vercel reads JSON for us, and throws here when it is broken
      if (Buffer.isBuffer(body)) body = body.toString('utf8');
      if (typeof body === 'string') body = JSON.parse(body);
      if (!body || typeof body !== 'object') throw new Error('empty');
    } catch { return fail(res, 400, 'bad_json', 'The body must be JSON, with the header Content-Type: application/json.'); }
  }

  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL;
  const anon = process.env.SUPABASE_ANON_KEY || process.env.VITE_SUPABASE_ANON_KEY;
  if (!url || !anon) return fail(res, 500, 'server_error', 'The server is missing its settings.');
  try {
    const db = createClient(url, anon, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data, error } = await db.rpc('inv_api', { p_key: key, p_what: what, p_body: body });
    // The database could not even read the message (for example a broken character): sending it again won't help
    if (/^22|^PGRST102$/.test(error?.code || '')) return fail(res, 400, 'bad_json', 'The message has text that can not be read. Check its characters and numbers.');
    if (error || !data?.status) { console.error('inv_api', what, error?.code, error?.message); return fail(res, 503, 'busy', 'Could not save it just now. Send the same message again in a minute.', { 'Retry-After': '60' }); }
    return send(res, data.status, data.body, data.status === 429 || data.status === 503 ? { 'Retry-After': '60' } : {});
  } catch (e) {
    console.error('inv_api', what, e?.message);
    return fail(res, 503, 'busy', 'Could not save it just now. Send the same message again in a minute.', { 'Retry-After': '60' });
  }
}
