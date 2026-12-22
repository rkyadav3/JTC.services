// Vercel serverless function: GET or POST /api/email/flush
// Sends queued emails from the email_outbox table through Resend (Rules R7.1).
// Runs from Vercel Cron, and the app also calls it after anyone does something
// that queues an email, so most emails go out within seconds.
// Needs RESEND_API_KEY and EMAIL_FROM. Without them, emails stay queued and the
// Superadmin can see them in Operations → Email.
import { adminClient, allowJob } from '../_lib/server.js';

const escape = (s) => s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

export function toHtml(text) {
  const body = escape(text)
    .replace(/(https?:\/\/[^\s<]+)/g, '<a href="$1" style="color:#93000B">$1</a>')
    .split(/\n{2,}/).map((p) => `<p style="margin:0 0 14px">${p.replace(/\n/g, '<br>')}</p>`).join('');
  return `<div style="font-family:Inter,Arial,sans-serif;font-size:15px;line-height:1.55;color:#191c1e;max-width:560px;margin:0 auto;padding:24px">
<div style="font-weight:700;font-size:17px;color:#93000B;margin-bottom:18px">Jaipur Technology</div>${body}</div>`;
}

export default async function handler(req, res) {
  if (!['GET', 'POST'].includes(req.method)) {
    res.setHeader('Allow', 'GET, POST');
    return res.status(405).json({ error: 'Use GET or POST.' });
  }
  const admin = adminClient();
  if (!admin) return res.status(500).json({ error: 'The server is missing SUPABASE_SERVICE_ROLE_KEY.' });
  const allowed = await allowJob(req, admin);
  if (!allowed.ok) return res.status(allowed.status).json({ error: allowed.error });

  const key = process.env.RESEND_API_KEY;
  const from = process.env.EMAIL_FROM;
  if (!key || !from) {
    return res.status(200).json({ configured: false, message: 'Set RESEND_API_KEY and EMAIL_FROM in Vercel to send email. Emails stay queued until then.' });
  }
  const endpoint = process.env.RESEND_API_URL || 'https://api.resend.com/emails';
  const started = Date.now();
  let sent = 0, failed = 0;
  while (Date.now() - started < 8000) {
    const { data: batch, error } = await admin.rpc('email_claim_batch', { p_limit: 20 });
    if (error) return res.status(500).json({ error: error.message, sent, failed });
    if (!batch?.length) break;
    for (const e of batch) {
      let ok = false, providerId = '', err = '';
      try {
        const r = await fetch(endpoint, {
          method: 'POST',
          headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', 'Idempotency-Key': `jt-email-${e.id}` },
          body: JSON.stringify({ from, to: [e.to_email], subject: e.subject, text: e.body_text, html: toHtml(e.body_text) }),
          signal: AbortSignal.timeout(10000),
        });
        const out = await r.json().catch(() => ({}));
        ok = r.ok;
        providerId = out.id || '';
        err = ok ? '' : `${r.status} ${out.message || out.error || r.statusText}`.slice(0, 400);
      } catch (x) {
        err = String(x?.message || x).slice(0, 400);
      }
      await admin.rpc('email_mark_result', { p_id: e.id, p_ok: ok, p_provider_id: providerId, p_error: err });
      ok ? sent++ : failed++;
    }
  }
  return res.status(200).json({ configured: true, sent, failed });
}
