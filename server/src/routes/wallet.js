import { Router } from 'express';
import { z } from 'zod';
import { env, GIFTS, COIN_PACKS, SVIP_TIERS, SVIP_PERKS, QUEEN_PRICE } from '../config.js';
import { wrap, HttpError, changeBalance, publicUser, privateUser, isActive } from '../util.js';
import { diamondsForCoins } from '../policy.js';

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

  r.get('/', (_req, res) => res.json({ gifts: GIFTS.filter((g) => g.type !== 'lucky' || env.luckyGiftsEnabled) }));

  r.post('/send', wrap(async (req, res) => {
    const body = z.object({
      giftId: z.string(),
      qty: z.number().int().min(1).max(9999),
      toSids: z.array(z.number().int()).min(1).max(15),
      rid: z.number().int().optional(),
    }).parse(req.body);
    const gift = GIFTS.find((g) => g.id === body.giftId);
    if (!gift || (gift.type === 'lucky' && !env.luckyGiftsEnabled)) throw new HttpError(400, 'Gift nahi mila');
    const receivers = await db('users').whereIn('sid', body.toSids);
    if (receivers.length !== new Set(body.toSids).size) throw new HttpError(404, 'Receiver nahi mila');
    if (receivers.some((u) => u.id === req.user.id)) throw new HttpError(400, 'Khud ko gift nahi bhej sakte');
    const room = body.rid ? await db('rooms').where({ rid: body.rid }).first() : null;
    if (body.rid && !room) throw new HttpError(404, 'Room nahi mila');

    const per = gift.price * body.qty;
    const total = per * receivers.length;
    const results = [];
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
      }
      if (room) await trx('rooms').where({ id: room.id }).increment({ exp: total, total_gifts: total });
      return bal;
    });

    if (room) {
      const sender = publicUser(req.user);
      for (const x of results) {
        rt.emitRoom(room.id, 'gift', { from: sender, to: x.to, gift, qty: body.qty, win: x.win });
        if (x.win >= gift.price * 50) rt.emitRoom(room.id, 'lucky:victory', { user: sender, win: x.win });
      }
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

  // Store purchase. In production verify the purchase token with Google Play / App Store first.
  r.post('/purchase', wrap(async (req, res) => {
    const body = z.object({
      platform: z.enum(['android', 'ios', 'dev']),
      productId: z.string(),
      orderId: z.string().min(4),
      purchaseToken: z.string().optional(),
    }).parse(req.body);
    const pack = COIN_PACKS.find((p) => p.productId === body.productId);
    if (!pack) throw new HttpError(400, 'Pack nahi mila');
    if (body.platform === 'dev' && !env.devRecharge) throw new HttpError(403, 'Dev recharge band hai');
    if (body.platform !== 'dev') {
      // TODO: call Google Play Developer API (purchases.products.get) or App Store Server API here.
      // Reject if not verified. Kept explicit so it is never silently skipped:
      if (!process.env.STORE_VERIFY_DISABLED) throw new HttpError(501, 'Store verification abhi set nahi');
    }
    const coins = await db.transaction(async (trx) => {
      const dup = await trx('purchases').where({ order_id: body.orderId }).first();
      if (dup) throw new HttpError(409, 'Ye order pehle hi use ho chuka');
      await trx('purchases').insert({ order_id: body.orderId, user_id: req.user.id, platform: body.platform, product_id: pack.productId, coins: pack.coins, created_ms: Date.now() });
      return changeBalance(trx, req.user.id, 'coins', pack.coins, 'recharge', body.orderId);
    });
    res.json({ ok: true, coins });
  }));

  // Reseller transfers coins to a user.
  r.post('/transfer', wrap(async (req, res) => {
    if (req.user.role !== 'superadmin') throw new HttpError(403, 'Resellers /reseller/sell istemal karein');
    const body = z.object({ toSid: z.number().int(), amount: z.number().int().min(1) }).parse(req.body);
    const to = await db('users').where({ sid: body.toSid }).first();
    if (!to) throw new HttpError(404, 'User nahi mila');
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
      if (!target) throw new HttpError(404, 'User nahi mila');
    }
    const coins = await db.transaction(async (trx) => {
      const bal = await changeBalance(trx, req.user.id, 'coins', -tier.price, 'svip', `svip${tier.level}:${target.sid}`);
      await trx('users').where({ id: req.user.id }).increment('wealth_exp', tier.price);
      await grantSvip(trx, target.id, tier.level, 30);
      if (target.id !== req.user.id) {
        await trx('messages').insert({ from_id: req.user.id, to_id: target.id, type: 'system', body: `${req.user.name} ne aap ko SVIP${tier.level} (30 din) bheja`, created_ms: Date.now() });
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
    if (!target) throw new HttpError(404, 'User nahi mila');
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
