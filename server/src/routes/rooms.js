import { Router } from 'express';
import { z } from 'zod';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import agora from 'agora-token';
import { env, levelFromExp, expForLevel, SEAT_COUNT } from '../config.js';
import { wrap, HttpError, publicUser, uniqueNumber, today, isActive } from '../util.js';
import { ensureSeats } from '../db.js';
import { hasInvite, useInvite, addInvite, calcView, SEAT_OPTIONS } from './roomfun.js';

const { RtcTokenBuilder, RtcRole } = agora;
export const MAX_ADMINS = 200;
export const MAX_SUPERVISORS = 5;
export const KICK_MINUTES = [10, 30, 60, 1440];
const RANK = { owner: 3, supervisor: 2, admin: 1 };

/** owner | supervisor | admin | null */
export async function roomRoleOf(db, room, userId) {
  if (room.owner_id === userId) return 'owner';
  const a = await db('room_admins').where({ room_id: room.id, user_id: userId }).first();
  return a ? a.role || 'admin' : null;
}
export const rankOf = (role) => RANK[role] || 0;

export async function loadSeats(db, roomId) {
  const rows = await db('room_seats as s')
    .leftJoin('users as u', 'u.id', 's.user_id')
    .where('s.room_id', roomId)
    .orderBy('s.seat_no')
    .select('s.seat_no', 's.locked', 's.muted', 's.mute_by', 's.user_id', 'u.sid', 'u.name', 'u.avatar', 'u.svip_level', 'u.svip_until', 'u.pretty_id', 'u.pretty_style', 'u.pretty_until', 'u.queen_until', 'u.wealth_exp', 'u.charm_exp', 'u.role', 'u.country', 'u.gender', 'u.bio', 'u.id', 'u.frame_id', 'u.frame_until', 'u.ride_id', 'u.ride_until', 'u.family_id', 'u.family_role', 'u.family_badge');
  const room = await db('rooms').where({ id: roomId }).first('owner_id');
  const seated = rows.filter((r) => r.user_id).map((r) => r.user_id);
  const staff = new Map(seated.length
    ? (await db('room_admins').where({ room_id: roomId }).whereIn('user_id', seated)).map((a) => [a.user_id, a.role || 'admin'])
    : []);
  const roomRole = (id) => (room && id === room.owner_id ? 'owner' : staff.get(id) || null);
  return rows.map((r) => ({
    no: r.seat_no,
    locked: !!r.locked,
    muted: !!r.muted,
    mutedBy: r.muted ? r.mute_by || 'self' : null,
    user: r.user_id ? { ...publicUser({ ...r, id: r.user_id }), roomRole: roomRole(r.user_id) } : null,
  }));
}

export function makeRoomCard(db, rt) {
  return async function roomCard(room) {
    const owner = await db('users').where({ id: room.owner_id }).first();
    return {
      rid: Number(room.rid),
      title: room.title,
      cover: room.cover || null,
      country: room.country,
      level: levelFromExp(room.exp),
      locked: !!room.password_hash,
      online: rt.online(room.id),
      seatCount: room.seat_count || SEAT_COUNT,
      owner: publicUser(owner),
    };
  };
}

export default function roomRoutes(db, rt) {
  const r = Router();

  async function getRoom(rid) {
    const room = await db('rooms').where({ rid: Number(rid) }).first();
    if (!room) throw new HttpError(404, 'Room not found');
    return room;
  }
  async function isAdmin(room, userId) {
    return rankOf(await roomRoleOf(db, room, userId)) >= 1;
  }
  async function requireAdmin(room, userId) {
    if (!(await isAdmin(room, userId))) throw new HttpError(403, 'Only the owner or an admin');
  }
  /** Staff can only act on people below them: owner > supervisor > admin > everyone. */
  async function requireAbove(room, meId, targetId) {
    const mine = rankOf(await roomRoleOf(db, room, meId));
    if (mine < 1) throw new HttpError(403, 'Only the owner or an admin');
    if (targetId === meId) return;
    const theirs = rankOf(await roomRoleOf(db, room, targetId));
    if (theirs >= mine) {
      throw new HttpError(403, theirs === 3 ? 'Nobody can do this to the room owner' : theirs === 2 ? 'Only the owner can do this to a supervisor' : 'Only the owner or a supervisor can do this to an admin');
    }
  }

  const roomCard = makeRoomCard(db, rt);
  async function calcFor(room) {
    const users = await db('room_seats as s').join('users as u', 'u.id', 's.user_id').where('s.room_id', room.id).select('u.id', 'u.sid');
    return calcView(room.id, new Map(users.map((u) => [u.id, Number(u.sid)])));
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
    const [visitors, followers, admins, supers, following, myRole] = await Promise.all([
      db('room_visits').where({ room_id: room.id, day: today() }).count({ c: '*' }).first(),
      db('room_follows').where({ room_id: room.id }).count({ c: '*' }).first(),
      db('room_admins').where({ room_id: room.id, role: 'admin' }).count({ c: '*' }).first(),
      db('room_admins').where({ room_id: room.id, role: 'supervisor' }).count({ c: '*' }).first(),
      db('room_follows').where({ room_id: room.id, user_id: req.user.id }).first(),
      roomRoleOf(db, room, req.user.id),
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
        seatCount: room.seat_count || SEAT_COUNT,
        micMode: room.mic_mode || 'free',
        calc: await calcFor(room),
      },
      stats: {
        visitorsToday: Number(visitors.c), followers: Number(followers.c),
        admins: Number(admins.c), maxAdmins: MAX_ADMINS, supervisors: Number(supers.c), maxSupervisors: MAX_SUPERVISORS,
      },
      seats: await loadSeats(db, room.id),
      me: { isOwner: myRole === 'owner', isSupervisor: myRole === 'supervisor', isAdmin: rankOf(myRole) >= 1, role: myRole, following: !!following },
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
      seatCount: z.number().int().refine((n) => SEAT_OPTIONS.includes(n), 'Choose 5, 10 or 15 seats').optional(),
      micMode: z.enum(['free', 'approval']).optional(),
    }).parse(req.body);
    if (body.password !== undefined && room.owner_id !== req.user.id) throw new HttpError(403, 'Only the room owner can lock or unlock the room');
    const upd = {};
    for (const k of ['title', 'announcement', 'country', 'theme', 'cover']) if (body[k] !== undefined) upd[k] = body[k];
    if (body.emojisOn !== undefined) upd.emojis_on = body.emojisOn;
    if (body.diceOn !== undefined) upd.dice_on = body.diceOn;
    if (body.password !== undefined) upd.password_hash = body.password ? await bcrypt.hash(body.password, 10) : null;
    if (body.seatCount !== undefined) upd.seat_count = body.seatCount;
    if (body.micMode !== undefined) upd.mic_mode = body.micMode;
    if (Object.keys(upd).length) await db('rooms').where({ id: room.id }).update(upd);
    if (body.seatCount !== undefined) {
      // fewer seats: people on the removed seats come off the mic
      await ensureSeats(db, room.id);
      const off = await db('room_seats').where({ room_id: room.id }).where('seat_no', '>', body.seatCount).whereNotNull('user_id');
      if (off.length) {
        await db('room_seats').where({ room_id: room.id }).where('seat_no', '>', body.seatCount).update({ user_id: null, muted: false });
        for (const s of off) await rt.micStop(s.user_id);
      }
      await broadcastSeats(room);
    }
    const fresh = await db('rooms').where({ id: room.id }).first();
    rt.emitRoom(room.id, 'room:update', { title: fresh.title, announcement: fresh.announcement, theme: fresh.theme, emojisOn: !!fresh.emojis_on, diceOn: !!fresh.dice_on, locked: !!fresh.password_hash, seatCount: fresh.seat_count || SEAT_COUNT, micMode: fresh.mic_mode || 'free' });
    res.json({ room: await roomCard(fresh) });
  }));

  // Enter: checks block + password, records a visit, returns a short-lived ticket for the socket.
  r.post('/:rid/enter', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    const blocked = await db('room_blocks').where({ room_id: room.id, user_id: req.user.id }).first();
    if (blocked) throw new HttpError(403, 'You are blocked from this room');
    const kicked = await db('room_kicks').where({ room_id: room.id, user_id: req.user.id }).where('until_ms', '>', Date.now()).first();
    if (kicked) throw new HttpError(403, `You were removed from this room. Try again in ${Math.ceil((Number(kicked.until_ms) - Date.now()) / 60000)} min`);
    // owner and supervisors walk into a locked room without the code
    if (room.password_hash && rankOf(await roomRoleOf(db, room, req.user.id)) < 2) {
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
  async function staffList(room, role) {
    const rows = await db('room_admins as a').join('users as u', 'u.id', 'a.user_id').where('a.room_id', room.id).where('a.role', role).select('u.*');
    return rows.map((u) => ({ ...publicUser(u), roomRole: role }));
  }
  r.get('/:rid/admins', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    res.json({ admins: await staffList(room, 'admin'), max: MAX_ADMINS });
  }));
  // owner and supervisors add admins
  r.post('/:rid/admins', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    if (rankOf(await roomRoleOf(db, room, req.user.id)) < 2) throw new HttpError(403, 'Only the owner or a supervisor can add admins');
    const u = await userBySid(req.body.sid);
    if (u.id === room.owner_id) throw new HttpError(400, 'This is the room owner');
    const cur = await db('room_admins').where({ room_id: room.id, user_id: u.id }).first();
    if (cur && cur.role === 'supervisor') throw new HttpError(400, 'Already a supervisor');
    if (cur) return res.json({ ok: true });
    const n = await db('room_admins').where({ room_id: room.id, role: 'admin' }).count({ c: '*' }).first();
    if (Number(n.c) >= MAX_ADMINS) throw new HttpError(400, `A room can have at most ${MAX_ADMINS} admins`);
    await db('room_admins').insert({ room_id: room.id, user_id: u.id, role: 'admin' }).onConflict(['room_id', 'user_id']).ignore();
    rt.emitUser(u.id, 'room:role', { rid: Number(room.rid), role: 'admin' });
    await broadcastSeats(room);
    res.json({ ok: true });
  }));
  r.delete('/:rid/admins/:sid', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    if (rankOf(await roomRoleOf(db, room, req.user.id)) < 2) throw new HttpError(403, 'Only the owner or a supervisor can remove admins');
    const u = await userBySid(req.params.sid);
    await db('room_admins').where({ room_id: room.id, user_id: u.id, role: 'admin' }).del();
    rt.emitUser(u.id, 'room:role', { rid: Number(room.rid), role: null });
    await broadcastSeats(room);
    res.json({ ok: true });
  }));
  // only the owner picks supervisors (5 per room); an admin can be promoted
  r.get('/:rid/supervisors', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    res.json({ supervisors: await staffList(room, 'supervisor'), max: MAX_SUPERVISORS });
  }));
  r.post('/:rid/supervisors', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    if (room.owner_id !== req.user.id) throw new HttpError(403, 'Only the room owner can add supervisors');
    const u = await userBySid(req.body.sid);
    if (u.id === room.owner_id) throw new HttpError(400, 'This is the room owner');
    const n = await db('room_admins').where({ room_id: room.id, role: 'supervisor' }).whereNot('user_id', u.id).count({ c: '*' }).first();
    if (Number(n.c) >= MAX_SUPERVISORS) throw new HttpError(400, `A room can have at most ${MAX_SUPERVISORS} supervisors`);
    await db('room_admins').insert({ room_id: room.id, user_id: u.id, role: 'supervisor' }).onConflict(['room_id', 'user_id']).merge(['role']);
    rt.emitUser(u.id, 'room:role', { rid: Number(room.rid), role: 'supervisor' });
    await broadcastSeats(room);
    res.json({ ok: true });
  }));
  r.delete('/:rid/supervisors/:sid', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    if (room.owner_id !== req.user.id) throw new HttpError(403, 'Only the room owner can remove supervisors');
    const u = await userBySid(req.params.sid);
    await db('room_admins').where({ room_id: room.id, user_id: u.id, role: 'supervisor' }).del();
    rt.emitUser(u.id, 'room:role', { rid: Number(room.rid), role: null });
    await broadcastSeats(room);
    res.json({ ok: true });
  }));

  // ---- room moderation: kick out for a while, mute in chat, clear chat
  r.post('/:rid/kickout', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    const body = z.object({ sid: z.number().int(), minutes: z.number().int().refine((m) => KICK_MINUTES.includes(m)).default(10) }).parse(req.body);
    const u = await userBySid(body.sid);
    if (u.id === req.user.id) throw new HttpError(400, 'You cannot kick yourself');
    await requireAbove(room, req.user.id, u.id);
    await db('room_kicks').insert({ room_id: room.id, user_id: u.id, until_ms: Date.now() + body.minutes * 60000 }).onConflict(['room_id', 'user_id']).merge(['until_ms']);
    const onSeat = await db('room_seats').where({ room_id: room.id, user_id: u.id }).first();
    if (onSeat) {
      await db('room_seats').where({ room_id: room.id, user_id: u.id }).update({ user_id: null, muted: false });
      await rt.micStop(u.id);
    }
    rt.kick(u.id, room.id, `You were removed from this room for ${body.minutes >= 60 ? `${body.minutes / 60} h` : `${body.minutes} min`}`);
    rt.emitRoom(room.id, 'room:sys', { text: `${u.name} was removed from the room by ${req.user.name}` });
    await broadcastSeats(room);
    res.json({ ok: true });
  }));
  r.post('/:rid/silence', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    const body = z.object({ sid: z.number().int(), minutes: z.number().int().refine((m) => [0, 10, 30, 60, 1440].includes(m)) }).parse(req.body);
    const u = await userBySid(body.sid);
    if (u.id === req.user.id) throw new HttpError(400, 'You cannot mute yourself in chat');
    await requireAbove(room, req.user.id, u.id);
    if (body.minutes === 0) {
      await db('room_silences').where({ room_id: room.id, user_id: u.id }).del();
      rt.emitUser(u.id, 'room:silence', { rid: Number(room.rid), untilMs: 0 });
    } else {
      const until = Date.now() + body.minutes * 60000;
      await db('room_silences').insert({ room_id: room.id, user_id: u.id, until_ms: until }).onConflict(['room_id', 'user_id']).merge(['until_ms']);
      rt.emitUser(u.id, 'room:silence', { rid: Number(room.rid), untilMs: until });
      rt.emitRoom(room.id, 'room:sys', { text: `${u.name} was muted in chat by ${req.user.name}` });
    }
    res.json({ ok: true });
  }));
  r.post('/:rid/chat/clear', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    await requireAdmin(room, req.user.id);
    rt.emitRoom(room.id, 'chat:clear', { by: publicUser(req.user) });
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
    await requireAbove(room, req.user.id, u.id);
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
  // admin: turn every mic in the room off or back on (never the owner's, unless the owner does it)
  r.post('/:rid/mics', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    await requireAdmin(room, req.user.id);
    const body = z.object({ muted: z.boolean() }).parse(req.body);
    const mine = rankOf(await roomRoleOf(db, room, req.user.id));
    const staff = await db('room_admins').where({ room_id: room.id });
    const protectedIds = [room.owner_id, ...staff.filter((a) => rankOf(a.role || 'admin') >= mine).map((a) => a.user_id)];
    const q = db('room_seats').where({ room_id: room.id }).whereNotNull('user_id').whereNot('user_id', req.user.id).whereNotIn('user_id', mine === 3 ? [] : protectedIds);
    await q.update(body.muted ? { muted: true, mute_by: 'admin' } : { muted: false, mute_by: null });
    await broadcastSeats(room);
    res.json({ seats: await loadSeats(db, room.id) });
  }));

  r.post('/:rid/seats/:no/:action', wrap(async (req, res) => {
    const room = await getRoom(req.params.rid);
    const no = Number(req.params.no);
    if (!(no >= 1 && no <= (room.seat_count || SEAT_COUNT))) throw new HttpError(400, 'Invalid seat number');
    const action = req.params.action;
    await ensureSeats(db, room.id);
    const seat = await db('room_seats').where({ room_id: room.id, seat_no: no }).first();
    const admin = await isAdmin(room, req.user.id);
    const me = req.user.id;

    if (action === 'take') {
      if (!rt.isInRoom(me, room.id)) throw new HttpError(403, 'Join the room first');
      if (seat.locked && !admin) throw new HttpError(403, 'This seat is locked');
      if (seat.user_id && seat.user_id !== me) throw new HttpError(409, 'Someone is already on this seat');
      if (room.mic_mode === 'approval' && !admin && !hasInvite(room.id, me, no)) throw new HttpError(403, 'Request the mic first. An admin will let you in.');
      await db.transaction(async (trx) => {
        await trx('room_seats').where({ room_id: room.id, user_id: me }).update({ user_id: null, muted: false });
        const n = await trx('room_seats').where({ room_id: room.id, seat_no: no }).whereNull('user_id').update({ user_id: me, muted: false });
        if (!n) throw new HttpError(409, 'Someone just took this seat');
      });
      useInvite(room.id, me);
      await rt.micStart(me, room.id);
    } else if (action === 'leave') {
      await db('room_seats').where({ room_id: room.id, user_id: me }).update({ user_id: null, muted: false });
      await rt.micStop(me);
    } else if (['lock', 'unlock', 'kick', 'mute', 'unmute', 'invite'].includes(action)) {
      const selfMute = (action === 'mute' || action === 'unmute') && seat.user_id === me;
      if (!admin && !selfMute) throw new HttpError(403, 'Only the owner or an admin');
      if ((action === 'mute' || action === 'kick') && seat.user_id && seat.user_id !== me) await requireAbove(room, me, seat.user_id);
      // a mic an admin turned off stays off until an admin turns it back on
      if (action === 'unmute' && !admin && seat.muted && seat.mute_by === 'admin') throw new HttpError(403, 'An admin turned off your mic. Ask them to turn it back on.');
      if (action === 'lock') await db('room_seats').where({ room_id: room.id, seat_no: no }).update({ locked: true, user_id: null, muted: false });
      if (action === 'unlock') await db('room_seats').where({ room_id: room.id, seat_no: no }).update({ locked: false });
      if (action === 'kick' && seat.user_id) {
        // SVIP5+ privilege: only the room owner can take them off a seat
        const target = await db('users').where({ id: seat.user_id }).first();
        if (room.owner_id !== me && target && isActive(target.svip_until) && target.svip_level >= 5) throw new HttpError(403, 'Only the room owner can remove SVIP5+ users');
        await db('room_seats').where({ room_id: room.id, seat_no: no }).update({ user_id: null, muted: false });
        await rt.micStop(seat.user_id);
      }
      if (action === 'mute') await db('room_seats').where({ room_id: room.id, seat_no: no }).update({ muted: true, mute_by: seat.user_id === me ? 'self' : 'admin' });
      if (action === 'unmute') await db('room_seats').where({ room_id: room.id, seat_no: no }).update({ muted: false });
      if (action === 'invite') {
        const u = await userBySid(req.body.sid);
        addInvite(room.id, u.id, no);
        rt.emitUser(u.id, 'mic:invite', { rid: Number(room.rid), seat: no, from: publicUser(req.user) });
      }
    } else {
      throw new HttpError(400, 'Invalid action');
    }
    await broadcastSeats(room);
    res.json({ seats: await loadSeats(db, room.id) });
  }));

  return r;
}
