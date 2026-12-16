import { Router } from 'express';
import { z } from 'zod';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import agora from 'agora-token';
import { env, levelFromExp, expForLevel, SEAT_COUNT } from '../config.js';
import { wrap, HttpError, publicUser, uniqueNumber, today, isActive } from '../util.js';
import { ensureSeats } from '../db.js';

const { RtcTokenBuilder, RtcRole } = agora;
const MAX_ADMINS = 100;

export async function loadSeats(db, roomId) {
  const rows = await db('room_seats as s')
    .leftJoin('users as u', 'u.id', 's.user_id')
    .where('s.room_id', roomId)
    .orderBy('s.seat_no')
    .select('s.seat_no', 's.locked', 's.muted', 's.user_id', 'u.sid', 'u.name', 'u.avatar', 'u.svip_level', 'u.svip_until', 'u.queen_until', 'u.wealth_exp', 'u.charm_exp', 'u.role', 'u.country', 'u.gender', 'u.bio', 'u.id', 'u.frame_id', 'u.frame_until', 'u.ride_id', 'u.ride_until', 'u.family_id', 'u.family_role', 'u.family_badge');
  const room = await db('rooms').where({ id: roomId }).first('owner_id');
  const seated = rows.filter((r) => r.user_id).map((r) => r.user_id);
  const admins = new Set(seated.length
    ? (await db('room_admins').where({ room_id: roomId }).whereIn('user_id', seated)).map((a) => a.user_id)
    : []);
  const roomRole = (id) => (room && id === room.owner_id ? 'owner' : admins.has(id) ? 'admin' : null);
  return rows.map((r) => ({
    no: r.seat_no,
    locked: !!r.locked,
    muted: !!r.muted,
    user: r.user_id ? { ...publicUser({ ...r, id: r.user_id }), roomRole: roomRole(r.user_id) } : null,
  }));
}

export default function roomRoutes(db, rt) {
  const r = Router();

  async function getRoom(rid) {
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

  async function roomCard(room) {
    const owner = await db('users').where({ id: room.owner_id }).first();
    return {
      rid: Number(room.rid),
      title: room.title,
      cover: room.cover || null,
      country: room.country,
      level: levelFromExp(room.exp),
      locked: !!room.password_hash,
      online: rt.online(room.id),
      owner: publicUser(owner),
    };
  }

  async function broadcastSeats(room) {
    rt.emitRoom(room.id, 'seats', { seats: await loadSeats(db, room.id) });
  }

  r.get('/', wrap(async (req, res) => {
    const tab = String(req.query.tab || 'popular');
    const country = req.query.country ? String(req.query.country).toUpperCase() : null;
    let q = db('rooms');
    if (country) q = q.where({ country });
    if (tab === 'mine') {
      q = q.where((b) => b.where('owner_id', req.user.id)
        .orWhereIn('id', db('room_follows').where({ user_id: req.user.id }).select('room_id')));
    }
    const rows = await q.orderBy(tab === 'new' ? 'created_at' : 'exp', 'desc').limit(100);
    let cards = await Promise.all(rows.map(roomCard));
    if (tab === 'popular') cards = cards.sort((a, b) => b.online - a.online || b.level - a.level);
    res.json({ rooms: cards });
  }));

  r.post('/', wrap(async (req, res) => {
    const body = z.object({
      title: z.string().trim().min(1).max(40),
      announcement: z.string().max(1000).optional(),
      country: z.string().length(2).toUpperCase().optional(),
    }).parse(req.body);
    const exists = await db('rooms').where({ owner_id: req.user.id }).first();
    if (exists) throw new HttpError(409, 'You already have a room');
    const rid = await uniqueNumber(db, 'rooms', 'rid', 6);
    const [row] = await db('rooms').insert({
      rid, owner_id: req.user.id, title: body.title,
      announcement: body.announcement || '', country: body.country || req.user.country || 'PK',
    }).returning('id');
    const id = typeof row === 'object' ? row.id : row;
    await ensureSeats(db, id);
    res.status(201).json({ room: await roomCard(await db('rooms').where({ id }).first()) });
  }));

  r.get('/:rid', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    await ensureSeats(db, room.id);
    const [visitors, followers, admins, following] = await Promise.all([
      db('room_visits').where({ room_id: room.id, day: today() }).count({ c: '*' }).first(),
      db('room_follows').where({ room_id: room.id }).count({ c: '*' }).first(),
      db('room_admins').where({ room_id: room.id }).count({ c: '*' }).first(),
      db('room_follows').where({ room_id: room.id, user_id: req.user.id }).first(),
    ]);
    const level = levelFromExp(room.exp);
    res.json({
      room: {
        ...(await roomCard(room)),
        announcement: room.announcement,
        theme: room.theme,
        emojisOn: !!room.emojis_on,
        diceOn: !!room.dice_on,
        exp: Number(room.exp),
        nextExp: expForLevel(level + 1),
        totalGifts: Number(room.total_gifts),
      },
      stats: { visitorsToday: Number(visitors.c), followers: Number(followers.c), admins: Number(admins.c), maxAdmins: MAX_ADMINS },
      seats: await loadSeats(db, room.id),
      me: { isOwner: room.owner_id === req.user.id, isAdmin: await isAdmin(room, req.user.id), following: !!following },
    });
  }));

  r.patch('/:rid', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    await requireAdmin(room, req.user.id);
    const body = z.object({
      title: z.string().trim().min(1).max(40).optional(),
      announcement: z.string().max(1000).optional(),
      country: z.string().length(2).toUpperCase().optional(),
      theme: z.string().max(30).optional(),
      cover: z.string().url().max(500).optional(),
      password: z.string().min(4).max(20).nullable().optional(),
      emojisOn: z.boolean().optional(),
      diceOn: z.boolean().optional(),
    }).parse(req.body);
    const upd = {};
    for (const k of ['title', 'announcement', 'country', 'theme', 'cover']) if (body[k] !== undefined) upd[k] = body[k];
    if (body.emojisOn !== undefined) upd.emojis_on = body.emojisOn;
    if (body.diceOn !== undefined) upd.dice_on = body.diceOn;
    if (body.password !== undefined) upd.password_hash = body.password ? await bcrypt.hash(body.password, 10) : null;
    if (Object.keys(upd).length) await db('rooms').where({ id: room.id }).update(upd);
    const fresh = await db('rooms').where({ id: room.id }).first();
    rt.emitRoom(room.id, 'room:update', { title: fresh.title, announcement: fresh.announcement, theme: fresh.theme, emojisOn: !!fresh.emojis_on, diceOn: !!fresh.dice_on, locked: !!fresh.password_hash });
    res.json({ room: await roomCard(fresh) });
  }));

  // Enter: checks block + password, records a visit, returns a short-lived ticket for the socket.
  r.post('/:rid/enter', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    const blocked = await db('room_blocks').where({ room_id: room.id, user_id: req.user.id }).first();
    if (blocked) throw new HttpError(403, 'You are blocked from this room');
    if (room.password_hash && !(await isAdmin(room, req.user.id))) {
      const ok = req.body.password && (await bcrypt.compare(String(req.body.password), room.password_hash));
      if (!ok) throw new HttpError(403, 'Wrong room password');
    }
    await db('room_visits').insert({ room_id: room.id, user_id: req.user.id, day: today() }).onConflict(['room_id', 'user_id', 'day']).ignore();
    const ticket = jwt.sign({ uid: req.user.id, roomId: room.id }, env.jwtSecret, { expiresIn: '2m' });
    res.json({ ticket, roomId: room.id });
  }));

  r.get('/:rid/rtc-token', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    if (!rt.isInRoom(req.user.id, room.id)) throw new HttpError(403, 'Join the room first');
    const channel = `room_${room.rid}`;
    if (!env.agoraAppId) return res.json({ appId: '', token: null, channel, uid: req.user.id });
    const expire = Math.floor(Date.now() / 1000) + 3600 * 4;
    const token = env.agoraCert
      ? RtcTokenBuilder.buildTokenWithUid(env.agoraAppId, env.agoraCert, channel, req.user.id, RtcRole.PUBLISHER, expire, expire)
      : null;
    res.json({ appId: env.agoraAppId, token, channel, uid: req.user.id });
  }));

  r.post('/:rid/follow', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    await db('room_follows').insert({ room_id: room.id, user_id: req.user.id }).onConflict(['room_id', 'user_id']).ignore();
    res.json({ ok: true });
  }));
  r.delete('/:rid/follow', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    await db('room_follows').where({ room_id: room.id, user_id: req.user.id }).del();
    res.json({ ok: true });
  }));

  // ---- admins & blocks
  async function userBySid(sid) {
    const u = await db('users').where({ sid: Number(sid) }).first();
    if (!u) throw new HttpError(404, 'User not found');
    return u;
  }
  r.get('/:rid/admins', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    const rows = await db('room_admins as a').join('users as u', 'u.id', 'a.user_id').where('a.room_id', room.id).select('u.*');
    res.json({ admins: rows.map(publicUser), max: MAX_ADMINS });
  }));
  r.post('/:rid/admins', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    if (room.owner_id !== req.user.id) throw new HttpError(403, 'Only the owner can add admins');
    const u = await userBySid(req.body.sid);
    const n = await db('room_admins').where({ room_id: room.id }).count({ c: '*' }).first();
    if (Number(n.c) >= MAX_ADMINS) throw new HttpError(400, `At most ${MAX_ADMINS} admins`);
    await db('room_admins').insert({ room_id: room.id, user_id: u.id }).onConflict(['room_id', 'user_id']).ignore();
    res.json({ ok: true });
  }));
  r.delete('/:rid/admins/:sid', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    if (room.owner_id !== req.user.id) throw new HttpError(403, 'Only the owner');
    const u = await userBySid(req.params.sid);
    await db('room_admins').where({ room_id: room.id, user_id: u.id }).del();
    res.json({ ok: true });
  }));
  r.get('/:rid/blocks', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    await requireAdmin(room, req.user.id);
    const rows = await db('room_blocks as b').join('users as u', 'u.id', 'b.user_id').where('b.room_id', room.id).select('u.*');
    res.json({ blocked: rows.map(publicUser) });
  }));
  r.post('/:rid/blocks', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    await requireAdmin(room, req.user.id);
    const u = await userBySid(req.body.sid);
    if (u.id === room.owner_id) throw new HttpError(400, 'The owner cannot be blocked');
    await db('room_blocks').insert({ room_id: room.id, user_id: u.id }).onConflict(['room_id', 'user_id']).ignore();
    await db('room_seats').where({ room_id: room.id, user_id: u.id }).update({ user_id: null, muted: false });
    rt.kick(u.id, room.id, 'You are blocked from this room');
    await broadcastSeats(room);
    res.json({ ok: true });
  }));
  r.delete('/:rid/blocks/:sid', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    await requireAdmin(room, req.user.id);
    const u = await userBySid(req.params.sid);
    await db('room_blocks').where({ room_id: room.id, user_id: u.id }).del();
    res.json({ ok: true });
  }));

  // ---- seats
  r.post('/:rid/seats/:no/:action', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    const no = Number(req.params.no);
    if (!(no >= 1 && no <= SEAT_COUNT)) throw new HttpError(400, 'Invalid seat number');
    const action = req.params.action;
    await ensureSeats(db, room.id);
    const seat = await db('room_seats').where({ room_id: room.id, seat_no: no }).first();
    const admin = await isAdmin(room, req.user.id);
    const me = req.user.id;

    if (action === 'take') {
      if (!rt.isInRoom(me, room.id)) throw new HttpError(403, 'Join the room first');
      if (seat.locked && !admin) throw new HttpError(403, 'This seat is locked');
      if (seat.user_id && seat.user_id !== me) throw new HttpError(409, 'Someone is already on this seat');
      await db.transaction(async (trx) => {
        await trx('room_seats').where({ room_id: room.id, user_id: me }).update({ user_id: null, muted: false });
        const n = await trx('room_seats').where({ room_id: room.id, seat_no: no }).whereNull('user_id').update({ user_id: me, muted: false });
        if (!n) throw new HttpError(409, 'Someone just took this seat');
      });
      await rt.micStart(me, room.id);
    } else if (action === 'leave') {
      await db('room_seats').where({ room_id: room.id, user_id: me }).update({ user_id: null, muted: false });
      await rt.micStop(me);
    } else if (['lock', 'unlock', 'kick', 'mute', 'unmute', 'invite'].includes(action)) {
      const selfMute = (action === 'mute' || action === 'unmute') && seat.user_id === me;
      if (!admin && !selfMute) throw new HttpError(403, 'Only the owner or an admin');
      if (action === 'lock') await db('room_seats').where({ room_id: room.id, seat_no: no }).update({ locked: true, user_id: null, muted: false });
      if (action === 'unlock') await db('room_seats').where({ room_id: room.id, seat_no: no }).update({ locked: false });
      if (action === 'kick' && seat.user_id) {
        // SVIP5+ privilege: only the room owner can take them off a seat
        const target = await db('users').where({ id: seat.user_id }).first();
        if (room.owner_id !== me && target && isActive(target.svip_until) && target.svip_level >= 5) throw new HttpError(403, 'Only the room owner can remove SVIP5+ users');
        await db('room_seats').where({ room_id: room.id, seat_no: no }).update({ user_id: null, muted: false });
        await rt.micStop(seat.user_id);
      }
      if (action === 'mute') await db('room_seats').where({ room_id: room.id, seat_no: no }).update({ muted: true });
      if (action === 'unmute') await db('room_seats').where({ room_id: room.id, seat_no: no }).update({ muted: false });
      if (action === 'invite') {
        const u = await userBySid(req.body.sid);
        rt.emitUser(u.id, 'seat:invite', { rid: Number(room.rid), seat: no, from: publicUser(req.user) });
      }
    } else {
      throw new HttpError(400, 'Invalid action');
    }
    await broadcastSeats(room);
    res.json({ seats: await loadSeats(db, room.id) });
  }));

  return r;
}
