import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, privateUser, publicUser, changeBalance, isActive } from '../util.js';
import { FRAMES, RIDES, STORE_DAYS, STICKER_PACKS, SVIP_PRIVILEGES, SVIP_RIDES, svipDiscount } from '../config.js';

const DAY = 86400e3;
const catalog = { frame: FRAMES, ride: RIDES };
export const priceFor = (item, days, svipLevel = 0) => Math.round(((item.price * days) / 7) * (1 - svipDiscount(svipLevel)));

/** Frames, entry rides, stickers and SVIP privileges. Bought items live in `inventory`. */
export default function storeRoutes(db, rt) {
  const r = Router();

  const svipOf = (u) => (isActive(u.svip_until) ? u.svip_level : 0);

  async function mine(userId) {
    const rows = await db('inventory').where({ user_id: userId }).where('until_ms', '>', Date.now()).whereIn('kind', ['frame', 'ride', 'car']);
    const best = {};
    for (const x of rows) {
      const kind = x.kind === 'car' ? 'ride' : x.kind;
      const key = `${kind}:${x.item_id}`;
      if (!best[key] || Number(x.until_ms) > best[key].untilMs) best[key] = { kind, itemId: x.item_id, untilMs: Number(x.until_ms) };
    }
    return Object.values(best);
  }

  r.get('/', wrap(async (req, res) => {
    const u = req.user;
    const lvl = svipOf(u);
    res.json({
      days: STORE_DAYS,
      discount: svipDiscount(lvl),
      frames: FRAMES,
      rides: RIDES,
      stickers: STICKER_PACKS.map((p) => ({ ...p, unlocked: lvl >= p.minSvip })),
      privileges: SVIP_PRIVILEGES,
      svipRides: SVIP_RIDES,
      mine: await mine(u.id),
      equipped: { frame: u.frame_id || null, ride: u.ride_id || null },
      me: privateUser(u),
    });
  }));

  r.post('/buy', wrap(async (req, res) => {
    const body = z.object({ kind: z.enum(['frame', 'ride']), itemId: z.string(), days: z.number().int() }).parse(req.body);
    if (!STORE_DAYS.includes(body.days)) throw new HttpError(400, 'Invalid number of days');
    const item = catalog[body.kind].find((x) => x.id === body.itemId);
    if (!item) throw new HttpError(404, 'Item not found');
    const cost = priceFor(item, body.days, svipOf(req.user));
    const out = await db.transaction(async (trx) => {
      const coins = await changeBalance(trx, req.user.id, 'coins', -cost, 'store', `${body.kind}:${item.id}:${body.days}`);
      const existing = await trx('inventory').where({ user_id: req.user.id, kind: body.kind, item_id: item.id }).where('until_ms', '>', Date.now()).orderBy('until_ms', 'desc').first();
      const until = (existing ? Number(existing.until_ms) : Date.now()) + body.days * DAY;
      if (existing) await trx('inventory').where({ id: existing.id }).update({ until_ms: until });
      else await trx('inventory').insert({ user_id: req.user.id, kind: body.kind, item_id: item.id, until_ms: until });
      // wear it straight away
      const col = body.kind === 'frame' ? { frame_id: item.id, frame_until: until } : { ride_id: item.id, ride_until: until };
      await trx('users').where({ id: req.user.id }).update(col);
      return { coins, until };
    });
    const fresh = await db('users').where({ id: req.user.id }).first();
    rt?.emitUser?.(req.user.id, 'profile:update', { user: publicUser(fresh) });
    res.json({ ok: true, cost, coins: out.coins, untilMs: out.until, user: privateUser(fresh) });
  }));

  r.post('/equip', wrap(async (req, res) => {
    const body = z.object({ kind: z.enum(['frame', 'ride']), itemId: z.string().nullable() }).parse(req.body);
    let col;
    if (body.itemId === null) {
      col = body.kind === 'frame' ? { frame_id: null, frame_until: null } : { ride_id: null, ride_until: null };
    } else {
      const own = (await mine(req.user.id)).find((x) => x.kind === body.kind && x.itemId === body.itemId);
      if (!own) throw new HttpError(400, 'You do not own this item');
      col = body.kind === 'frame' ? { frame_id: own.itemId, frame_until: own.untilMs } : { ride_id: own.itemId, ride_until: own.untilMs };
    }
    await db('users').where({ id: req.user.id }).update(col);
    const fresh = await db('users').where({ id: req.user.id }).first();
    rt?.emitUser?.(req.user.id, 'profile:update', { user: publicUser(fresh) });
    res.json({ ok: true, user: privateUser(fresh) });
  }));

  return r;
}

/** Adds days of a frame/ride to inventory and wears it if nothing of that kind is worn. */
export async function grantItem(trx, userId, kind, itemId, days) {
  const existing = await trx('inventory').where({ user_id: userId, kind, item_id: itemId }).where('until_ms', '>', Date.now()).orderBy('until_ms', 'desc').first();
  const until = (existing ? Number(existing.until_ms) : Date.now()) + days * DAY;
  if (existing) await trx('inventory').where({ id: existing.id }).update({ until_ms: until });
  else await trx('inventory').insert({ user_id: userId, kind, item_id: itemId, until_ms: until });
  const u = await trx('users').where({ id: userId }).first();
  const worn = kind === 'frame' ? u.frame_id && Number(u.frame_until) > Date.now() : u.ride_id && Number(u.ride_until) > Date.now();
  const same = kind === 'frame' ? u.frame_id === itemId : u.ride_id === itemId;
  if (!worn || same) await trx('users').where({ id: userId }).update(kind === 'frame' ? { frame_id: itemId, frame_until: until } : { ride_id: itemId, ride_until: until });
  return until;
}

/** Sticker lookup for the socket: returns the emoji if the user may send it. */
export function stickerFor(user, packId, index) {
  const pack = STICKER_PACKS.find((p) => p.id === packId);
  if (!pack) return null;
  const lvl = isActive(user.svip_until) ? user.svip_level : 0;
  if (lvl < pack.minSvip) return null;
  const emoji = pack.items[Number(index)];
  return emoji ? { pack: pack.id, index: Number(index), emoji } : null;
}
