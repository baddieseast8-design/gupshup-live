import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, publicUser } from '../util.js';
import { sniffImage } from './users.js';
import { loadSeats, makeRoomCard } from './rooms.js';

// Room extras: mic queue and invites, seat calculator, gift wall and room
// rankings, Truth or Dare, now-playing music, seat emoji, cover photo.
// Short-lived state (queue, invites, calculator) lives in memory, like PK.

export const SEAT_OPTIONS = [5, 10, 15];
const INVITE_MS = 60_000;

const queues = new Map(); // roomId -> Map(userId -> { at })
const invites = new Map(); // `${roomId}:${userId}` -> { seat, until }
const calcs = new Map(); // roomId -> { since, scores: Map(userId -> coins) }
const cooldown = new Map(); // key -> last ms

function slow(key, ms) {
  const last = cooldown.get(key) || 0;
  if (Date.now() - last < ms) throw new HttpError(429, 'Slow down a little');
  cooldown.set(key, Date.now());
}

export function hasInvite(roomId, userId, seat) {
  const k = `${roomId}:${userId}`;
  const inv = invites.get(k);
  if (!inv || inv.until < Date.now()) return false;
  return inv.seat == null || inv.seat === seat;
}
export function useInvite(roomId, userId) {
  invites.delete(`${roomId}:${userId}`);
  queues.get(roomId)?.delete(userId);
}
export function addInvite(roomId, userId, seat = null) {
  invites.set(`${roomId}:${userId}`, { seat, until: Date.now() + INVITE_MS });
}

export function calcView(roomId, sidOf) {
  const c = calcs.get(roomId);
  if (!c) return { on: false, scores: {} };
  const scores = {};
  for (const [uid, coins] of c.scores) scores[sidOf.get(uid) ?? uid] = coins;
  return { on: true, since: c.since, scores };
}

/** Called after a gift in a room is saved: log it and update the calculator. */
export async function recordRoomGift(db, rt, room, sender, results, gift, qty) {
  const now = Date.now();
  const rows = results.map((x) => ({ room_id: room.id, from_id: sender.id, to_id: x.toId, gift_id: gift.id, qty, coins: x.coins, created_ms: now }));
  if (rows.length) await db('room_gift_log').insert(rows);
  const c = calcs.get(room.id);
  if (c) {
    for (const x of results) c.scores.set(x.toId, (c.scores.get(x.toId) || 0) + x.coins);
    const sids = new Map((await db('users').whereIn('id', [...c.scores.keys()]).select('id', 'sid')).map((u) => [u.id, Number(u.sid)]));
    rt.emitRoom(room.id, 'calc', calcView(room.id, sids));
  }
}

const TRUTHS = [
  'What is the funniest thing that happened to you this year?',
  'Who in this room would you call first for advice?',
  'What song do you secretly listen to on repeat?',
  'What is one thing you have never told anyone here?',
  'What was your first impression of the room owner?',
  'What is the best gift you ever got?',
  'Which talent do you wish you had?',
  'What is your most embarrassing moment on a call?',
  'Who here makes you laugh the most?',
  'What would you do with a million coins?',
];
const DARES = [
  'Sing two lines of your favourite song.',
  'Speak like a news anchor for 30 seconds.',
  'Say something nice about every person on the mic.',
  'Do your best impression of someone in the room.',
  'Tell a joke. If nobody laughs, tell another one.',
  'Talk in a whisper until your next turn.',
  'Make up a short poem about this room.',
  'Laugh like a villain for 10 seconds.',
  'Describe your day using only three words.',
  'Change your room name to something funny for 5 minutes.',
];

export function roomFunRoutes(db, rt) {
  const r = Router();
  r.get('/top', topRoomsRoute(db, makeRoomCard(db, rt)));

  async function roomOf(rid) {
    const room = await db('rooms').where({ rid: Number(rid) }).first();
    if (!room) throw new HttpError(404, 'Room not found');
    return room;
  }
  async function isAdmin(room, userId) {
    if (room.owner_id === userId) return true;
    return !!(await db('room_admins').where({ room_id: room.id, user_id: userId }).first());
  }
  async function requireAdmin(room, userId) {
    if (!(await isAdmin(room, userId))) throw new HttpError(403, 'Only the owner or an admin');
  }
  const inRoom = (room, userId) => {
    if (!rt.isInRoom(userId, room.id)) throw new HttpError(403, 'Join the room first');
  };
  async function seatOf(room, userId) {
    return db('room_seats').where({ room_id: room.id, user_id: userId }).first();
  }
  async function queueView(room) {
    const q = queues.get(room.id);
    if (!q || !q.size) return [];
    const ids = [...q.keys()].filter((id) => rt.isInRoom(id, room.id));
    const users = await db('users').whereIn('id', ids);
    const byId = new Map(users.map((u) => [u.id, u]));
    return ids.map((id) => publicUser(byId.get(id))).filter(Boolean);
  }
  async function pushQueue(room) {
    const list = await queueView(room);
    rt.emitRoom(room.id, 'mic:queue', { queue: list });
    return list;
  }
  async function seatUser(room, userId, wanted = null) {
    const seats = await db('room_seats').where({ room_id: room.id }).where('seat_no', '<=', room.seat_count || 15).orderBy('seat_no');
    if (seats.find((s) => s.user_id === userId)) return;
    const free = seats.find((s) => !s.user_id && !s.locked && (wanted == null || s.seat_no === wanted)) || seats.find((s) => !s.user_id && !s.locked);
    if (!free) throw new HttpError(409, 'No free seat');
    const n = await db('room_seats').where({ room_id: room.id, seat_no: free.seat_no }).whereNull('user_id').update({ user_id: userId, muted: false });
    if (!n) throw new HttpError(409, 'Someone just took this seat');
    await rt.micStart(userId, room.id);
  }

  // ---- mic queue
  r.get('/:rid/mic/queue', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    res.json({ queue: await queueView(room), mode: room.mic_mode || 'free' });
  }));
  r.post('/:rid/mic/request', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    inRoom(room, req.user.id);
    if (await seatOf(room, req.user.id)) throw new HttpError(400, 'You are already on a seat');
    if (!queues.has(room.id)) queues.set(room.id, new Map());
    queues.get(room.id).set(req.user.id, { at: Date.now() });
    res.json({ ok: true, queue: await pushQueue(room) });
  }));
  r.delete('/:rid/mic/request', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    queues.get(room.id)?.delete(req.user.id);
    res.json({ ok: true, queue: await pushQueue(room) });
  }));
  r.post('/:rid/mic/approve', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    await requireAdmin(room, req.user.id);
    const body = z.object({ sid: z.number().int() }).parse(req.body);
    const u = await db('users').where({ sid: body.sid }).first();
    if (!u) throw new HttpError(404, 'User not found');
    if (!rt.isInRoom(u.id, room.id)) throw new HttpError(400, 'This user left the room');
    await seatUser(room, u.id);
    useInvite(room.id, u.id);
    rt.emitUser(u.id, 'mic:approved', { rid: Number(room.rid) });
    rt.emitRoom(room.id, 'seats', { seats: await loadSeats(db, room.id) });
    res.json({ ok: true, queue: await pushQueue(room) });
  }));
  r.post('/:rid/mic/decline', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    await requireAdmin(room, req.user.id);
    const body = z.object({ sid: z.number().int() }).parse(req.body);
    const u = await db('users').where({ sid: body.sid }).first();
    if (u) {
      queues.get(room.id)?.delete(u.id);
      rt.emitUser(u.id, 'mic:declined', { rid: Number(room.rid) });
    }
    res.json({ ok: true, queue: await pushQueue(room) });
  }));
  // invite someone in the room up to the mic; they accept with /mic/accept
  r.post('/:rid/mic/invite', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    await requireAdmin(room, req.user.id);
    const body = z.object({ sid: z.number().int(), seat: z.number().int().min(1).max(15).optional() }).parse(req.body);
    const u = await db('users').where({ sid: body.sid }).first();
    if (!u) throw new HttpError(404, 'User not found');
    if (!rt.isInRoom(u.id, room.id)) throw new HttpError(400, 'This user is not in the room');
    addInvite(room.id, u.id, body.seat ?? null);
    rt.emitUser(u.id, 'mic:invite', { rid: Number(room.rid), seat: body.seat ?? null, from: publicUser(req.user) });
    res.json({ ok: true });
  }));
  r.post('/:rid/mic/accept', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    inRoom(room, req.user.id);
    const inv = invites.get(`${room.id}:${req.user.id}`);
    if (!inv || inv.until < Date.now()) throw new HttpError(400, 'The invite has expired');
    await seatUser(room, req.user.id, inv.seat);
    useInvite(room.id, req.user.id);
    rt.emitRoom(room.id, 'seats', { seats: await loadSeats(db, room.id) });
    await pushQueue(room);
    res.json({ ok: true });
  }));

  // ---- seat calculator
  r.post('/:rid/calc', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    await requireAdmin(room, req.user.id);
    const body = z.object({ on: z.boolean() }).parse(req.body);
    if (body.on) calcs.set(room.id, { since: Date.now(), scores: new Map() });
    else calcs.delete(room.id);
    const v = calcView(room.id, new Map());
    rt.emitRoom(room.id, 'calc', v);
    res.json(v);
  }));

  // ---- gift wall and rankings
  const since = (period) => (period === 'day' ? Date.now() - 86400e3 : period === 'week' ? Date.now() - 7 * 86400e3 : 0);
  r.get('/:rid/giftwall', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    const rows = await db('room_gift_log').where({ room_id: room.id }).groupBy('gift_id').select('gift_id').sum({ qty: 'qty' }).sum({ coins: 'coins' });
    rows.sort((a, b) => Number(b.coins) - Number(a.coins));
    res.json({ gifts: rows.map((g) => ({ giftId: g.gift_id, qty: Number(g.qty), coins: Number(g.coins) })) });
  }));
  r.get('/:rid/ranking', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    const period = ['day', 'week', 'all'].includes(req.query.period) ? req.query.period : 'day';
    const rows = await db('room_gift_log').where({ room_id: room.id }).where('created_ms', '>=', since(period))
      .groupBy('from_id').select('from_id').sum({ coins: 'coins' }).orderBy('coins', 'desc').limit(20);
    const users = await db('users').whereIn('id', rows.map((x) => x.from_id));
    const byId = new Map(users.map((u) => [u.id, u]));
    res.json({ period, ranking: rows.map((x) => ({ user: publicUser(byId.get(x.from_id)), coins: Number(x.coins) })).filter((x) => x.user) });
  }));

  // ---- Truth or Dare: spins over the seats and picks someone
  r.post('/:rid/games/tod', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    await requireAdmin(room, req.user.id);
    slow(`tod:${room.id}`, 8000);
    const body = z.object({ kind: z.enum(['truth', 'dare', 'random']).default('random') }).parse(req.body || {});
    const seated = await db('room_seats as s').join('users as u', 'u.id', 's.user_id').where('s.room_id', room.id).whereNotNull('s.user_id').select('s.seat_no', 'u.*');
    if (seated.length < 2) throw new HttpError(400, 'At least 2 people need to be on the mic');
    const pick = seated[Math.floor(Math.random() * seated.length)];
    const kind = body.kind === 'random' ? (Math.random() < 0.5 ? 'truth' : 'dare') : body.kind;
    const list = kind === 'truth' ? TRUTHS : DARES;
    const data = { kind, prompt: list[Math.floor(Math.random() * list.length)], seat: pick.seat_no, seats: seated.map((s) => s.seat_no), user: publicUser(pick), by: publicUser(req.user) };
    rt.emitRoom(room.id, 'game:tod', data);
    res.json(data);
  }));

  // ---- music: the person playing tells the room what is on
  r.post('/:rid/music', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    const seat = await seatOf(room, req.user.id);
    if (!seat) throw new HttpError(403, 'Take a seat to play music');
    const body = z.object({ title: z.string().trim().max(80).nullable() }).parse(req.body);
    rt.emitRoom(room.id, 'music:now', { title: body.title, user: publicUser(req.user) });
    res.json({ ok: true });
  }));

  // ---- emoji on your own seat
  r.post('/:rid/seat-emoji', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    const seat = await seatOf(room, req.user.id);
    if (!seat) throw new HttpError(403, 'Take a seat first');
    slow(`emoji:${req.user.id}`, 1200);
    const body = z.object({ emoji: z.string().regex(/^[a-z0-9_]{1,24}$/) }).parse(req.body);
    rt.emitRoom(room.id, 'seat:emoji', { seat: seat.seat_no, emoji: body.emoji, sid: Number(req.user.sid) });
    res.json({ ok: true });
  }));

  // ---- cover photo
  r.post('/:rid/cover', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    await requireAdmin(room, req.user.id);
    const body = z.object({ image: z.string().max(3_000_000) }).parse(req.body);
    const m = /^data:(image\/(?:png|jpeg|webp));base64,([A-Za-z0-9+/=]+)$/.exec(body.image);
    if (!m) throw new HttpError(400, 'Only JPG, PNG or WebP pictures');
    const buf = Buffer.from(m[2], 'base64');
    if (sniffImage(buf) !== m[1].slice(6)) throw new HttpError(400, 'The picture is damaged');
    if (buf.length > 1.5 * 1024 * 1024) throw new HttpError(400, 'The cover must be under 1.5 MB');
    const now = Date.now();
    await db('room_covers').insert({ room_id: room.id, mime: m[1], data: m[2], updated_ms: now }).onConflict('room_id').merge(['mime', 'data', 'updated_ms']);
    const cover = `/covers/${room.rid}?v=${now}`;
    await db('rooms').where({ id: room.id }).update({ cover });
    rt.emitRoom(room.id, 'room:update', { cover });
    res.json({ ok: true, cover });
  }));

  return r;
}

/** Public: room cover pictures. */
export function coverRoute(db) {
  const r = Router();
  r.get('/:rid', wrap(async (req, res) => {
    const room = await db('rooms').where({ rid: Number(req.params.rid) }).first('id');
    const c = room && (await db('room_covers').where({ room_id: room.id }).first());
    if (!c) throw new HttpError(404, 'Cover not found');
    res.set('Content-Type', c.mime);
    res.set('Cache-Control', 'public, max-age=604800, immutable');
    res.send(Buffer.from(c.data, 'base64'));
  }));
  return r;
}

/** Top rooms by gifts received in a period. */
export function topRoomsRoute(db, roomCard) {
  return wrap(async (req, res) => {
    const period = ['day', 'week'].includes(req.query.period) ? req.query.period : 'day';
    const from = period === 'day' ? Date.now() - 86400e3 : Date.now() - 7 * 86400e3;
    const rows = await db('room_gift_log').where('created_ms', '>=', from).groupBy('room_id').select('room_id').sum({ coins: 'coins' }).orderBy('coins', 'desc').limit(20);
    const rooms = await db('rooms').whereIn('id', rows.map((x) => x.room_id));
    const byId = new Map(rooms.map((x) => [x.id, x]));
    const out = [];
    for (const x of rows) {
      const room = byId.get(x.room_id);
      if (room) out.push({ room: await roomCard(room), coins: Number(x.coins) });
    }
    res.json({ period, rooms: out });
  });
}
