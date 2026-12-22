// Vercel serverless function: POST /api/meetings/join  { meetingId }
// Rules R10.3: the database decides who may join (meeting_join, run as the
// person joining). Only then does this make a private Daily video room and a
// pass that works for this one person, for this meeting's time only.
// Needs DAILY_API_KEY (daily.co → Developers). Without it, meetings still work
// for scheduling, invites and notes, and the room says video isn't set up.
import { createClient } from '@supabase/supabase-js';

const DAILY = (process.env.DAILY_API_URL || 'https://api.daily.co/v1').replace(/\/$/, '');
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function daily(path, method, body) {
  const r = await fetch(`${DAILY}${path}`, {
    method,
    headers: { Authorization: `Bearer ${process.env.DAILY_API_KEY}`, 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });
  let data = {};
  try { data = await r.json(); } catch { /* empty body */ }
  return { ok: r.ok, status: r.status, data };
}

export default async function handler(req, res) {
  if (req.method !== 'POST') {
    res.setHeader('Allow', 'POST');
    return res.status(405).json({ error: 'Use POST.' });
  }
  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL;
  const anon = process.env.SUPABASE_ANON_KEY || process.env.VITE_SUPABASE_ANON_KEY;
  if (!url || !anon) return res.status(500).json({ error: 'The server is missing the Supabase settings.' });
  const token = String(req.headers.authorization || '').replace(/^Bearer\s+/i, '');
  if (!token) return res.status(401).json({ error: 'Please log in first.' });
  const meetingId = String(req.body?.meetingId || '');
  if (!UUID.test(meetingId)) return res.status(400).json({ error: 'Meeting not found.' });

  // Ask the database as the person joining; it applies every rule
  const asUser = createClient(url, anon, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
  const { data: pass, error } = await asUser.rpc('meeting_join', { p_id: meetingId });
  if (error) return res.status(error.code === '28000' ? 401 : 403).json({ error: error.message });

  if (!process.env.DAILY_API_KEY) {
    return res.status(503).json({ error: 'Video calls are not set up yet. The Superadmin needs to add DAILY_API_KEY in Vercel (see README).', notConfigured: true });
  }

  // A private room per meeting, closed an hour after the planned end
  const props = {
    exp: pass.expiresAt, nbf: pass.notBefore, eject_at_room_exp: true,
    enable_chat: true, enable_screenshare: true, enable_prejoin_ui: true, max_participants: 25,
  };
  let room = await daily('/rooms', 'POST', { name: pass.roomName, privacy: 'private', properties: props });
  // Already made: bring its open and close times in line with the meeting (it may have moved)
  if (!room.ok && room.status === 400) room = await daily(`/rooms/${encodeURIComponent(pass.roomName)}`, 'POST', { properties: props });
  if (!room.ok || !room.data?.url) {
    console.error('Daily room error', room.status, room.data?.error, room.data?.info);
    return res.status(502).json({ error: 'The video service did not answer. Try again in a minute.' });
  }
  const pass2 = await daily('/meeting-tokens', 'POST', {
    properties: {
      room_name: pass.roomName, user_name: String(pass.userName).slice(0, 100), user_id: pass.userId,
      is_owner: !!pass.isHost, exp: pass.expiresAt, eject_at_token_exp: true, enable_screenshare: true,
    },
  });
  if (!pass2.ok || !pass2.data?.token) {
    console.error('Daily token error', pass2.status, pass2.data?.error, pass2.data?.info);
    return res.status(502).json({ error: 'The video service did not answer. Try again in a minute.' });
  }
  return res.status(200).json({ url: room.data.url, token: pass2.data.token, isHost: !!pass.isHost, title: pass.title, ref: pass.ref });
}
