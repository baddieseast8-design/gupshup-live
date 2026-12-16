import { Router } from 'express';
import { z } from 'zod';
import { env, GIFTS, COIN_PACKS, BUNDLES, SVIP_TIERS, SVIP_PERKS, QUEEN_PRICE } from '../config.js';
import { wrap, HttpError, changeBalance, publicUser, privateUser, isActive } from '../util.js';
import { diamondsForCoins } from '../policy.js';
import { verifyPlayPurchase } from '../play.js';
import { grantItem } from './store.js';
import { getSettings, broadcast } from '../settings.js';
import { recordRoomGift } from './roomfun.js';

const DAY = 86400e3;

// Lucky gift payout table: [multiplier, chance]. Only used when LUCKY_GIFTS_ENABLED=true.
const LUCKY_TABLE = [[0, 0.82], [1, 0.1], [5, 0.05], [50, 0.025], [500, 0.005]];
function luckyMultiplier() {
  let x = Math.random();
  for (const [m, p] of LUCKY_TABLE) { if (x < p) return m; x -= p; }
  return 0;
}

export function giftRoutes(db, rt) {
  const r = Router();

  r.get('/', wrap(async (_req, res) => {
    const s = await getSettings(db);
    res.json({ gifts: GIFTS.filter((g) => g.type !== 'lucky' || s.luckyGifts) });
  }));

  r.post('/send', wrap(async (req, res) => {
    const body = z.object({
      giftId: z.string(),
      qty: z.number().int().min(1).max(9999),
      toSids: z.array(z.number().int()).min(1).max(15),
      rid: z.number().int().optional(),
    }).parse(req.body);
    const gift = GIFTS.find((g) => g.id === body.giftId);
    const settings = await getSettings(db);
    if (!gift || (gift.type === 'lucky' && !settings.luckyGifts)) throw new HttpError(400, 'Gift not found');
    const receivers = await db('users').whereIn('sid', body.toSids);
    if (receivers.length !== new Set(body.toSids).size) throw new HttpError(404, 'Receiver not found');
    if (receivers.some((u) => u.id === req.user.id)) throw new HttpError(400, 'You cannot send a gift to yourself');
    const room = body.rid ? await db('rooms').where({ rid: body.rid }).first() : null;
    if (body.rid && !room) throw new HttpError(404, 'Room not found');

    const per = gift.price * body.qty;
    const total = per * receivers.length;
    const results = [];
    const logged = [];
    const balance = await db.transaction(async (trx) => {
      let bal = await changeBalance(trx, req.user.id, 'coins', -total, 'gift_send', `${gift.id}x${body.qty}`);
      await trx('users').where({ id: req.user.id }).increment('wealth_exp', total);
      for (const u of receivers) {
        const diamonds = diamondsForCoins(per);
        await changeBalance(trx, u.id, 'diamonds', diamonds, 'gift_receive', `${gift.id}x${body.qty}`);
        await trx('users').where({ id: u.id }).increment('charm_exp', per);
        let win = 0;
        if (gift.type === 'lucky') {
          win = gift.price * luckyMultiplier() * body.qty;
          if (win > 0) bal = await changeBalance(trx, req.user.id, 'coins', win, 'lucky_win', gift.id);
        }
        await trx('gift_txn').insert({
          sender_id: req.user.id, receiver_id: u.id, room_id: room ? room.id : null,
          gift_id: gift.id, qty: body.qty, coins: per, diamonds, win, created_ms: Date.now(),
        });
        results.push({ to: publicUser(u), win });
        logged.push({ toId: u.id, coins: per });
      }
      if (room) await trx('rooms').where({ id: room.id }).increment({ exp: total, total_gifts: total });
      return bal;
    });

    if (room && rt.pk) {
      const seats = await db('room_seats').where({ room_id: room.id }).whereIn('user_id', receivers.map((u) => u.id));
      rt.pk.gift(room.id, req.user, receivers, per, new Map(seats.map((s) => [s.user_id, s.seat_no])), room.seat_count || 15);
    }
    if (room) await recordRoomGift(db, rt, room, req.user, logged, gift, body.qty);
    const sender = publicUser(req.user);
    const where = room ? { rid: Number(room.rid), title: room.title } : null;
    if (room) {
      for (const x of results) {
        rt.emitRoom(room.id, 'gift', { from: sender, to: x.to, gift, qty: body.qty, win: x.win });
        if (x.win >= gift.price * 50) rt.emitRoom(room.id, 'lucky:victory', { user: sender, win: x.win });
      }
    }
    // tell everyone in the app about big gifts and big lucky wins
    if (total >= settings.giftBroadcastMin) {
      broadcast(rt, { kind: 'gift', from: sender, to: results[0].to, toCount: results.length, gift: { id: gift.id, name: gift.name }, qty: body.qty, coins: total, room: where });
    }
    const bestWin = Math.max(0, ...results.map((x) => x.win));
    if (gift.type === 'lucky' && bestWin > 0 && bestWin >= gift.price * body.qty * settings.luckyBroadcastX) {
      broadcast(rt, { kind: 'lucky', from: sender, gift: { id: gift.id, name: gift.name }, coins: bestWin, room: where });
    }
    res.json({ ok: true, coins: balance, results });
  }));

  return r;
}

export function walletRoutes(db) {
  const r = Router();

  r.get('/', wrap(async (req, res) => {
    const txns = await db('wallet_txn').where({ user_id: req.user.id }).orderBy('id', 'desc').limit(50);
    res.json({ user: privateUser(req.user), packs: COIN_PACKS, txns });
  }));

  // Google Play / App Store purchase of a coin pack or a bundle.
  r.post('/purchase', wrap(async (req, res) => {
    const body = z.object({
      platform: z.enum(['android', 'ios', 'dev']),
      productId: z.string(),
      orderId: z.string().min(4),
      purchaseToken: z.string().optional(),
    }).parse(req.body);
    const pack = COIN_PACKS.find((p) => p.productId === body.productId);
    const bundle = BUNDLES.find((b) => b.productId === body.productId);
    if (!pack && !bundle) throw new HttpError(400, 'Pack not found');
    let orderId = body.orderId;
    if (body.platform === 'dev') {
      if (!env.devRecharge) throw new HttpError(403, 'Dev recharge is off');
    } else if (body.platform === 'android') {
      if (!body.purchaseToken) throw new HttpError(400, 'Missing purchase token');
      const v = await verifyPlayPurchase(body.productId, body.purchaseToken);
      if (!v.ok && v.reason === 'not_configured' && !process.env.STORE_VERIFY_DISABLED) throw new HttpError(501, 'Play Store verification is not set up yet');
      if (!v.ok && v.reason !== 'not_configured') throw new HttpError(402, 'Purchase could not be verified');
      if (v.ok) orderId = v.orderId;
    } else if (!process.env.STORE_VERIFY_DISABLED) {
      throw new HttpError(501, 'App Store verification is not set up yet');
    }
    const out = await db.transaction(async (trx) => {
      const dup = await trx('purchases').where({ order_id: orderId }).first();
      if (dup) throw new HttpError(409, 'This order was already used');
      if (bundle?.oncePerUser) {
        const before = await trx('purchases').where({ user_id: req.user.id, product_id: bundle.productId }).first();
        if (before) throw new HttpError(409, 'This bundle can be bought only once');
      }
      const coinsAdded = pack ? pack.coins : bundle.coins;
      await trx('purchases').insert({ order_id: orderId, user_id: req.user.id, platform: body.platform, product_id: body.productId, coins: coinsAdded, kind: bundle ? 'bundle' : 'coins', created_ms: Date.now() });
      const bal = await changeBalance(trx, req.user.id, 'coins', coinsAdded, 'recharge', orderId);
      if (bundle) {
        for (const it of bundle.items) await grantItem(trx, req.user.id, it.kind, it.id, it.days);
        if (bundle.svip) await grantSvip(trx, req.user.id, bundle.svip.level, bundle.svip.days);
        await trx('messages').insert({ from_id: req.user.id, to_id: req.user.id, type: 'system', body: `${bundle.title} received: ${coinsAdded} gold and rewards`, created_ms: Date.now() });
      }
      return bal;
    });
    res.json({ ok: true, coins: out, user: privateUser(await db('users').where({ id: req.user.id }).first()) });
  }));

  async function grantSvip(trx, userId, level, days) {
    const u = await trx('users').where({ id: userId }).first();
    const active = isActive(u.svip_until);
    const base = active && u.svip_level === level ? new Date(u.svip_until).getTime() : Date.now();
    await trx('users').where({ id: userId }).update({ svip_level: active ? Math.max(u.svip_level, level) : level, svip_until: new Date(base + days * DAY) });
  }

  // Reseller transfers coins to a user.
  r.post('/transfer', wrap(async (req, res) => {
    if (req.user.role !== 'superadmin') throw new HttpError(403, 'Resellers must use /reseller/sell');
    const body = z.object({ toSid: z.number().int(), amount: z.number().int().min(1) }).parse(req.body);
    const to = await db('users').where({ sid: body.toSid }).first();
    if (!to) throw new HttpError(404, 'User not found');
    const coins = await db.transaction(async (trx) => {
      const bal = await changeBalance(trx, req.user.id, 'coins', -body.amount, 'transfer', `to:${to.sid}`);
      await changeBalance(trx, to.id, 'coins', body.amount, 'transfer', `from:${req.user.sid}`);
      await trx('messages').insert({ from_id: req.user.id, to_id: to.id, type: 'system', body: `Transfer successful: ${body.amount} coins`, created_ms: Date.now() });
      return bal;
    });
    res.json({ ok: true, coins });
  }));

  return r;
}

export function svipRoutes(db, rt) {
  const r = Router();

  r.get('/', (req, res) => {
    const u = req.user;
    res.json({
      tiers: SVIP_TIERS,
      perks: SVIP_PERKS,
      queenPrice: QUEEN_PRICE,
      mine: { level: isActive(u.svip_until) ? u.svip_level : 0, until: isActive(u.svip_until) ? new Date(u.svip_until).toISOString() : null, queenUntil: isActive(u.queen_until) ? new Date(u.queen_until).toISOString() : null },
    });
  });

  async function grantSvip(trx, userId, level, days) {
    const u = await trx('users').where({ id: userId }).first();
    const active = isActive(u.svip_until);
    const base = active && u.svip_level === level ? new Date(u.svip_until).getTime() : Date.now();
    const newLevel = active ? Math.max(u.svip_level, level) : level;
    await trx('users').where({ id: userId }).update({ svip_level: newLevel, svip_until: new Date(base + days * DAY) });
  }

  // Buy SVIP for yourself or send it to someone (toSid).
  r.post('/purchase', wrap(async (req, res) => {
    const body = z.object({ level: z.number().int().min(1).max(8), toSid: z.number().int().optional() }).parse(req.body);
    const tier = SVIP_TIERS.find((t) => t.level === body.level);
    let target = req.user;
    if (body.toSid) {
      target = await db('users').where({ sid: body.toSid }).first();
      if (!target) throw new HttpError(404, 'User not found');
    }
    const coins = await db.transaction(async (trx) => {
      const bal = await changeBalance(trx, req.user.id, 'coins', -tier.price, 'svip', `svip${tier.level}:${target.sid}`);
      await trx('users').where({ id: req.user.id }).increment('wealth_exp', tier.price);
      await grantSvip(trx, target.id, tier.level, 30);
      if (target.id !== req.user.id) {
        await trx('messages').insert({ from_id: req.user.id, to_id: target.id, type: 'system', body: `${req.user.name} sent you SVIP${tier.level} (30 days)`, created_ms: Date.now() });
      }
      return bal;
    });
    const fresh = await db('users').where({ id: target.id }).first();
    rt.emitUser(target.id, 'profile:update', { user: publicUser(fresh) });
    res.json({ ok: true, coins, user: publicUser(fresh) });
  }));

  r.post('/queen', wrap(async (req, res) => {
    const body = z.object({ toSid: z.number().int() }).parse(req.body);
    const target = await db('users').where({ sid: body.toSid }).first();
    if (!target) throw new HttpError(404, 'User not found');
    const coins = await db.transaction(async (trx) => {
      const bal = await changeBalance(trx, req.user.id, 'coins', -QUEEN_PRICE, 'svip', `queen:${target.sid}`);
      const base = isActive(target.queen_until) ? new Date(target.queen_until).getTime() : Date.now();
      await trx('users').where({ id: target.id }).update({ queen_until: new Date(base + 30 * DAY) });
      // supporter perk: SVIP7 for 30 days
      await grantSvip(trx, req.user.id, 7, 30);
      return bal;
    });
    res.json({ ok: true, coins });
  }));

  return r;
}

export { SVIP_TIERS };
