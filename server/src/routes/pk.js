import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, publicUser } from '../util.js';

// Room PK battle: seats 1-7 are team Laal (red), seats 8-14 team Neela (blue).
// Seat 0 is the host and stays neutral. Gifts to a seated player score for that
// player's team while the PK is running. State lives in memory (one server).
export const PK_MINUTES = [3, 5, 10];
// With fewer seats the teams shrink: 10 seats -> 1-5 vs 6-10, 5 seats -> 1-2 vs 3-4.
export const teamOfSeat = (no, count = 15) => {
  const half = Math.floor(count / 2);
  return no >= 1 && no <= half ? 'red' : no > half && no <= half * 2 ? 'blue' : null;
};

export function makePk(rt) {
  const battles = new Map(); // roomId -> state

  const view = (b) =>
    b && {
      running: !b.ended,
      startedMs: b.startedMs,
      endsMs: b.endsMs,
      red: b.red,
      blue: b.blue,
      winner: b.winner || null,
      topRed: top(b.supporters.red),
      topBlue: top(b.supporters.blue),
    };
  const top = (m) => [...m.values()].sort((a, b) => b.gold - a.gold).slice(0, 3);

  function finish(roomId) {
    const b = battles.get(roomId);
    if (!b || b.ended) return;
    clearTimeout(b.timer);
    b.ended = true;
    b.winner = b.red === b.blue ? 'draw' : b.red > b.blue ? 'red' : 'blue';
    rt.emitRoom(roomId, 'pk:end', view(b));
    // keep the result visible for a while, then forget it
    setTimeout(() => {
      if (battles.get(roomId) === b) battles.delete(roomId);
    }, 60_000).unref?.();
  }

  return {
    get: (roomId) => view(battles.get(roomId)),
    start(roomId, minutes) {
      const old = battles.get(roomId);
      if (old && !old.ended) throw new HttpError(409, 'A PK is already running');
      const now = Date.now();
      const b = { startedMs: now, endsMs: now + minutes * 60_000, red: 0, blue: 0, supporters: { red: new Map(), blue: new Map() }, ended: false };
      b.timer = setTimeout(() => finish(roomId), minutes * 60_000);
      b.timer.unref?.();
      battles.set(roomId, b);
      rt.emitRoom(roomId, 'pk:update', view(b));
      return view(b);
    },
    stop: (roomId) => finish(roomId),
    /** seatsByUser: Map(userId -> seat no). Called after a room gift is saved. */
    gift(roomId, sender, receivers, perReceiver, seatsByUser, seatCount = 15) {
      const b = battles.get(roomId);
      if (!b || b.ended || Date.now() > b.endsMs) return;
      let changed = false;
      for (const u of receivers) {
        const team = teamOfSeat(seatsByUser.get(u.id), seatCount);
        if (!team) continue;
        b[team] += perReceiver;
        const s = b.supporters[team].get(sender.id) || { user: publicUser(sender), gold: 0 };
        s.gold += perReceiver;
        b.supporters[team].set(sender.id, s);
        changed = true;
      }
      if (changed) rt.emitRoom(roomId, 'pk:update', view(b));
    },
  };
}

export default function pkRoutes(db, rt) {
  const r = Router();

  async function adminRoom(req) {
    const room = await db('rooms').where({ rid: Number(req.params.rid) }).first();
    if (!room) throw new HttpError(404, 'Room not found');
    const admin = room.owner_id === req.user.id || !!(await db('room_admins').where({ room_id: room.id, user_id: req.user.id }).first());
    if (!admin) throw new HttpError(403, 'Only the owner or an admin can start a PK');
    return room;
  }

  r.get('/:rid/pk', wrap(async (req, res) => {
    const room = await db('rooms').where({ rid: Number(req.params.rid) }).first();
    if (!room) throw new HttpError(404, 'Room not found');
    res.json({ pk: rt.pk.get(room.id) || null });
  }));

  r.post('/:rid/pk', wrap(async (req, res) => {
    const body = z.object({ minutes: z.number().int().refine((m) => PK_MINUTES.includes(m), 'A PK lasts 3, 5 or 10 minutes') }).parse(req.body);
    const room = await adminRoom(req);
    res.json({ pk: rt.pk.start(room.id, body.minutes) });
  }));

  r.post('/:rid/pk/stop', wrap(async (req, res) => {
    const room = await adminRoom(req);
    rt.pk.stop(room.id);
    res.json({ pk: rt.pk.get(room.id) || null });
  }));

  return r;
}
