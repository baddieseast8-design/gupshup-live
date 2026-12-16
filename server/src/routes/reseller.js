import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, publicUser, privateUser, changeBalance, isActive } from '../util.js';
import {
  resellerRecharge, resellerSalaryPayout, checkResellerPrice, PUBLIC_RESELLER_BOND_USD,
  RESELLER_REAPPLY_COOLDOWN_DAYS, RESELLER_UNDERSELL_FINE,
} from '../policy.js';

const DAY = 86400e3;

async function grantSvip(trx, user, level, days) {
  const active = isActive(user.svip_until);
  const base = active && user.svip_level === level ? new Date(user.svip_until).getTime() : Date.now();
  await trx('users').where({ id: user.id }).update({
    svip_level: active ? Math.max(user.svip_level, level) : level,
    svip_until: new Date(base + days * DAY),
  });
}

/** A private reseller may only sell to their own team. */
function sameTeam(reseller, buyer) {
  if (buyer.created_by === reseller.id || buyer.agency_id === reseller.id) return true;
  if (reseller.agency_id && (buyer.agency_id === reseller.agency_id || buyer.id === reseller.agency_id)) return true;
  if (reseller.role === 'agency' && buyer.agency_id === reseller.id) return true;
  return false;
}

export default function resellerRoutes(db) {
  const r = Router();

  const requireReseller = (u) => {
    if (!u.reseller_type) throw new HttpError(403, 'You are not a reseller');
    if (u.reseller_suspended) throw new HttpError(403, 'Your reseller status is suspended');
  };

  r.get('/me', wrap(async (req, res) => {
    const u = req.user;
    const [sales, recharges] = await Promise.all([
      db('reseller_sales as s').join('users as b', 'b.id', 's.buyer_id').where('s.reseller_id', u.id).orderBy('s.id', 'desc').limit(50).select('s.*', 'b.sid as buyer_sid', 'b.name as buyer_name'),
      db('reseller_recharges').where({ reseller_id: u.id }).orderBy('id', 'desc').limit(50),
    ]);
    res.json({ user: privateUser(u), sales, recharges });
  }));

  // Super Admin makes someone a reseller (bond is collected outside the app).
  r.post('/grant', wrap(async (req, res) => {
    if (!['superadmin', 'owner'].includes(req.user.role)) throw new HttpError(403, 'Only Super Admin or Owner');
    const body = z.object({ sid: z.number().int(), type: z.enum(['private', 'public']), bondUsd: z.number().min(0).default(0) }).parse(req.body);
    const u = await db('users').where({ sid: body.sid }).first();
    if (!u) throw new HttpError(404, 'User not found');
    if (u.reseller_cancelled_ms && Date.now() - Number(u.reseller_cancelled_ms) < RESELLER_REAPPLY_COOLDOWN_DAYS * DAY) {
      throw new HttpError(400, `You cannot become a reseller again for ${RESELLER_REAPPLY_COOLDOWN_DAYS} days after leaving`);
    }
    if (body.type === 'public' && body.bondUsd < PUBLIC_RESELLER_BOND_USD) throw new HttpError(400, `A public reseller needs a bond of at least $${PUBLIC_RESELLER_BOND_USD}`);
    await db('users').where({ id: u.id }).update({ reseller_type: body.type, reseller_bond_usd: body.bondUsd, reseller_suspended: false });
    res.json({ ok: true, user: privateUser(await db('users').where({ id: u.id }).first()) });
  }));

  r.post('/suspend', wrap(async (req, res) => {
    if (!['superadmin', 'owner'].includes(req.user.role)) throw new HttpError(403, 'Only Super Admin or Owner');
    const body = z.object({ sid: z.number().int(), suspended: z.boolean() }).parse(req.body);
    await db('users').where({ sid: body.sid }).update({ reseller_suspended: body.suspended });
    res.json({ ok: true });
  }));

  r.post('/cancel', wrap(async (req, res) => {
    if (!req.user.reseller_type) throw new HttpError(400, 'You are not a reseller');
    await db('users').where({ id: req.user.id }).update({ reseller_type: null, reseller_cancelled_ms: Date.now() });
    res.json({ ok: true });
  }));

  // Super Admin records a USD/USDT payment received from a reseller and credits gold.
  r.post('/recharge', wrap(async (req, res) => {
    if (!['superadmin', 'owner'].includes(req.user.role)) throw new HttpError(403, 'Only Super Admin or Owner');
    const body = z.object({ sid: z.number().int(), usd: z.number().positive().max(1_000_000), txRef: z.string().min(4).max(120) }).parse(req.body);
    const u = await db('users').where({ sid: body.sid }).first();
    if (!u || !u.reseller_type) throw new HttpError(400, 'This user is not a reseller');
    const calc = resellerRecharge(body.usd);
    await db.transaction(async (trx) => {
      const dup = await trx('reseller_recharges').where({ tx_ref: body.txRef }).first();
      if (dup) throw new HttpError(409, 'This payment is already recorded');
      await trx('reseller_recharges').insert({ reseller_id: u.id, usd: body.usd, coins: calc.coins, beans: calc.beans, tx_ref: body.txRef, by_id: req.user.id, created_ms: Date.now() });
      await changeBalance(trx, u.id, 'coins', calc.coins, 'recharge', `reseller:${body.txRef}`);
      if (calc.beans) await changeBalance(trx, u.id, 'beans', calc.beans, 'reward', `reseller:${body.txRef}`);
      if (calc.svip) await grantSvip(trx, u, calc.svip.level, calc.svip.days);
      await trx('messages').insert({ from_id: req.user.id, to_id: u.id, type: 'system', body: `Recharge $${body.usd}: ${calc.coins} gold (${calc.basicCoins} basic + ${calc.bonusCoins} bonus)`, created_ms: Date.now() });
    });
    res.json({ ok: true, ...calc });
  }));

  // Reseller sells gold to a user. Price must stay inside the policy range.
  r.post('/sell', wrap(async (req, res) => {
    const me = req.user;
    requireReseller(me);
    const body = z.object({ toSid: z.number().int(), usd: z.number().positive(), coins: z.number().int().positive() }).parse(req.body);
    const buyer = await db('users').where({ sid: body.toSid }).first();
    if (!buyer) throw new HttpError(404, 'User not found');
    if (buyer.id === me.id) throw new HttpError(400, 'You cannot sell to yourself');
    if (me.reseller_type === 'private' && !sameTeam(me, buyer)) throw new HttpError(403, 'A private reseller can only sell to their own team');
    const rate = Math.round(body.coins / body.usd);
    const check = checkResellerPrice(rate);
    if (!check.ok && check.reason === 'above') throw new HttpError(400, `Rate ${rate} gold/$ is above the policy limit (max 21,000)`);
    const result = await db.transaction(async (trx) => {
      let bal = await changeBalance(trx, me.id, 'coins', -body.coins, 'transfer', `sale:${buyer.sid}`);
      await changeBalance(trx, buyer.id, 'coins', body.coins, 'transfer', `from-reseller:${me.sid}`);
      let fine = 0;
      if (!check.ok && check.reason === 'below') {
        fine = RESELLER_UNDERSELL_FINE;
        bal = await changeBalance(trx, me.id, 'coins', -Math.min(fine, bal), 'fine', `undersell:${rate}`);
        await trx('users').where({ id: me.id }).update({ reseller_suspended: true });
      }
      await trx('reseller_sales').insert({ reseller_id: me.id, buyer_id: buyer.id, usd: body.usd, coins: body.coins, rate, fine, created_ms: Date.now() });
      await trx('messages').insert({ from_id: me.id, to_id: buyer.id, type: 'system', body: `Transfer successful: ${body.coins} gold`, created_ms: Date.now() });
      return { bal, fine };
    });
    res.json({ ok: true, coins: result.bal, rate, fined: result.fine, suspended: result.fine > 0 });
  }));

  // Reseller pays an agency's salary in gold (with policy bonuses).
  r.post('/pay-salary', wrap(async (req, res) => {
    const me = req.user;
    requireReseller(me);
    const body = z.object({ agencySid: z.number().int(), usd: z.number().positive() }).parse(req.body);
    const agency = await db('users').where({ sid: body.agencySid }).first();
    if (!agency || agency.role !== 'agency') throw new HttpError(400, 'This user is not an agency');
    const calc = resellerSalaryPayout(body.usd);
    await db.transaction(async (trx) => {
      await changeBalance(trx, me.id, 'coins', -calc.coins, 'transfer', `salary:${agency.sid}`);
      await changeBalance(trx, agency.id, 'coins', calc.coins, 'transfer', `salary-from:${me.sid}`);
      await changeBalance(trx, agency.id, 'beans', calc.agentBeans, 'reward', 'salary-reseller');
      await grantSvip(trx, agency, calc.agentSvip.level, calc.agentSvip.days);
      await changeBalance(trx, me.id, 'beans', calc.resellerBeans, 'reward', `salary:${agency.sid}`);
      await trx('messages').insert({ from_id: me.id, to_id: agency.id, type: 'system', body: `Salary $${body.usd}: ${calc.coins} gold + ${calc.agentBeans} beans + SVIP${calc.agentSvip.level} ${calc.agentSvip.days} din`, created_ms: Date.now() });
    });
    res.json({ ok: true, ...calc, agency: publicUser(agency) });
  }));

  return r;
}
