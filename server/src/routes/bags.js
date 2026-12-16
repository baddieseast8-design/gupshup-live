import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, changeBalance, publicUser } from '../util.js';
import { getSettings, broadcast } from '../settings.js';

// Lucky bags: a user drops coins in a room, split into random parts that
// people in the room grab. Whatever is left after BAG_LIFE goes back to them.
export const BAG_COINS = [1000, 5000, 10000, 50000, 100000];
export const BAG_PARTS = [5, 10, 20, 50];
export const BAG_DELAY_MS = 5000; // countdown before it can be opened
export const BAG_LIFE_MS = 3 * 60 * 1000;

/** Random share for the next grab ("double the average" split; the last part takes the rest). */
export function nextShare(remainingCoins, remainingParts, rand = Math.random) {
  if (remainingParts <= 1) return remainingCoins;
  const max = Math.max(1, Math.floor((remainingCoins / remainingParts) * 2));
  const share = 1 + Math.floor(rand() * max);
  // leave at least 1 coin for every part still to come
  return Math.min(share, remainingCoins - (remainingParts - 1));
}

const shape = (b, sender) => ({
  id: b.id,
  from: sender,
  coins: Number(b.total_coins),
  parts: b.parts,
  left: b.remaining_parts,
  opensAt: Number(b.opens_ms),
  expiresAt: Number(b.expires_ms),
});

/** Give back whatever is left in expired bags. */
export async function refundExpiredBags(db, rt) {
  const due = await db('lucky_bags').where('expires_ms', '<', Date.now()).where({ settled: false });
  for (const b of due) {
    await db.transaction(async (trx) => {
      const n = await trx('lucky_bags').where({ id: b.id, settled: false }).update({ settled: true });
      if (!n) return;
      const left = Number(b.remaining_coins);
      if (left > 0) await changeBalance(trx, b.sender_id, 'coins', left, 'bag_refund', `bag:${b.id}`);
    });
    rt?.emitRoom?.(b.room_id, 'bag:done', { id: b.id });
  }
}

export default function bagRoutes(db, rt) {
  const r = Router();

  async function roomOf(rid) {
    const room = await db('rooms').where({ rid: Number(rid) }).first();
    if (!room) throw new HttpError(404, 'Room not found');
    return room;
  }

  r.get('/:rid/bags', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    const rows = await db('lucky_bags as b').join('users as u', 'u.id', 'b.sender_id')
      .where('b.room_id', room.id).where({ 'b.settled': false }).where('b.expires_ms', '>', Date.now()).where('b.remaining_parts', '>', 0)
      .select('b.*', 'u.id as uid', 'u.sid', 'u.name', 'u.avatar', 'u.svip_level', 'u.svip_until', 'u.pretty_id', 'u.pretty_style', 'u.pretty_until', 'u.queen_until', 'u.wealth_exp', 'u.charm_exp', 'u.role', 'u.country', 'u.gender', 'u.frame_id', 'u.frame_until');
    const mine = new Set((await db('lucky_bag_grabs').where({ user_id: req.user.id }).whereIn('bag_id', rows.map((b) => b.id))).map((g) => g.bag_id));
    res.json({ bags: rows.map((b) => ({ ...shape(b, publicUser({ ...b, id: b.uid })), grabbed: mine.has(b.id) })), coins: BAG_COINS, parts: BAG_PARTS });
  }));

  r.post('/:rid/bags', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    const body = z.object({ coins: z.number().int(), parts: z.number().int() }).parse(req.body);
    if (!BAG_COINS.includes(body.coins)) throw new HttpError(400, 'Pick one of the bag sizes');
    if (!BAG_PARTS.includes(body.parts)) throw new HttpError(400, 'Pick how many people can grab it');
    if (rt?.isInRoom && !rt.isInRoom(req.user.id, room.id)) throw new HttpError(403, 'Join the room first');
    const now = Date.now();
    const bag = await db.transaction(async (trx) => {
      await changeBalance(trx, req.user.id, 'coins', -body.coins, 'bag_send', `room:${room.rid}`);
      const [row] = await trx('lucky_bags').insert({
        room_id: room.id, sender_id: req.user.id, total_coins: body.coins, parts: body.parts,
        remaining_coins: body.coins, remaining_parts: body.parts,
        created_ms: now, opens_ms: now + BAG_DELAY_MS, expires_ms: now + BAG_LIFE_MS, settled: false,
      }).returning('id');
      const id = typeof row === 'object' ? row.id : row;
      return trx('lucky_bags').where({ id }).first();
    });
    const sender = publicUser(req.user);
    const data = shape(bag, sender);
    rt?.emitRoom?.(room.id, 'bag:new', { bag: data });
    const s = await getSettings(db);
    if (body.coins >= s.bagBroadcastMin) {
      broadcast(rt, { kind: 'bag', from: sender, coins: body.coins, room: { rid: Number(room.rid), title: room.title } });
    }
    const fresh = await db('users').where({ id: req.user.id }).first('coins');
    res.json({ ok: true, bag: data, coins: Number(fresh.coins) });
  }));

  r.post('/:rid/bags/:id/grab', wrap(async (req, res) => {
    const room = await roomOf(req.params.rid);
    if (rt?.isInRoom && !rt.isInRoom(req.user.id, room.id)) throw new HttpError(403, 'Join the room first');
    const id = Number(req.params.id);
    const out = await db.transaction(async (trx) => {
      let q = trx('lucky_bags').where({ id, room_id: room.id });
      if (trx.client.config.client === 'pg') q = q.forUpdate();
      const b = await q.first();
      if (!b) throw new HttpError(404, 'Lucky bag not found');
      if (b.sender_id === req.user.id) throw new HttpError(400, 'You cannot grab your own lucky bag');
      if (Date.now() < Number(b.opens_ms)) throw new HttpError(400, 'Wait for the countdown');
      if (b.settled || Date.now() > Number(b.expires_ms)) throw new HttpError(400, 'This lucky bag has expired');
      if (b.remaining_parts <= 0) throw new HttpError(400, 'Too late, the bag is empty');
      const had = await trx('lucky_bag_grabs').where({ bag_id: id, user_id: req.user.id }).first();
      if (had) throw new HttpError(400, 'You already grabbed this bag');
      const share = nextShare(Number(b.remaining_coins), b.remaining_parts);
      const n = await trx('lucky_bags').where({ id, remaining_parts: b.remaining_parts })
        .update({ remaining_parts: b.remaining_parts - 1, remaining_coins: Number(b.remaining_coins) - share, settled: b.remaining_parts - 1 === 0 });
      if (!n) throw new HttpError(409, 'Try again');
      await trx('lucky_bag_grabs').insert({ bag_id: id, user_id: req.user.id, coins: share, created_ms: Date.now() });
      const coins = await changeBalance(trx, req.user.id, 'coins', share, 'bag_grab', `bag:${id}`);
      return { share, coins, left: b.remaining_parts - 1, senderId: b.sender_id };
    });
    const sender = await db('users').where({ id: out.senderId }).first();
    rt?.emitRoom?.(room.id, 'bag:grab', { id, user: publicUser(req.user), from: publicUser(sender), coins: out.share, left: out.left });
    if (out.left === 0) rt?.emitRoom?.(room.id, 'bag:done', { id });
    res.json({ ok: true, coins: out.share, balance: out.coins, left: out.left });
  }));

  return r;
}
