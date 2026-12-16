import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, publicUser, weekRange, changeBalance } from '../util.js';
import { SVIP_TIERS, WELCOME_ITEM_PER_DAY, WELCOME_WEEKLY_POINTS, NEW_HOST_REWARD } from '../config.js';

const DAY = 86400e3;
// Who may create whom: superadmin -> manager | bd | agency, manager -> bd, bd -> agency, agency -> host.
const CHILD_ROLE = { superadmin: 'bd', manager: 'bd', bd: 'agency', agency: 'host' };
const SA_CHOICES = ['manager', 'bd', 'agency'];

export default function adminRoutes(db, rt) {
  const r = Router();

  r.use((req, _res, next) => {
    if (!['superadmin', 'manager', 'bd', 'agency'].includes(req.user.role)) return next(new HttpError(403, 'Only Super Admin, Manager, BD or Agency'));
    next();
  });

  async function hostsUnder(user) {
    if (user.role === 'agency') return db('users').where({ agency_id: user.id, role: 'host' }).pluck('id');
    if (user.role === 'bd') {
      const agencies = await db('users').where({ bd_id: user.id, role: 'agency' }).pluck('id');
      return agencies.length ? db('users').whereIn('agency_id', agencies).where({ role: 'host' }).pluck('id') : [];
    }
    const bds = await bdsUnder(user);
    const agencies = await db('users').where({ role: 'agency' }).whereIn('bd_id', [...bds, user.id]).pluck('id');
    return agencies.length ? db('users').whereIn('agency_id', agencies).where({ role: 'host' }).pluck('id') : [];
  }

  async function bdsUnder(user) {
    if (user.role === 'manager') return db('users').where({ created_by: user.id, role: 'bd' }).pluck('id');
    const managers = await db('users').where({ created_by: user.id, role: 'manager' }).pluck('id');
    return db('users').where({ role: 'bd' }).whereIn('created_by', [user.id, ...managers]).pluck('id');
  }

  async function micHostsOver(ids, startMs, endMs, minMs) {
    if (!ids.length) return 0;
    const rows = await db('mic_sessions').whereIn('user_id', ids).where('start_ms', '<', endMs)
      .andWhere((b) => b.whereNull('end_ms').orWhere('end_ms', '>', startMs));
    const total = new Map();
    for (const s of rows) {
      const a = Math.max(Number(s.start_ms), startMs);
      const b = Math.min(Number(s.end_ms || Date.now()), endMs);
      total.set(s.user_id, (total.get(s.user_id) || 0) + Math.max(0, b - a));
    }
    return [...total.values()].filter((ms) => ms > minMs).length;
  }

  r.get('/stats', wrap(async (req, res) => {
    const period = req.query.period === 'last' ? 1 : 0;
    const wk = weekRange(period);
    const u = req.user;
    const hostIds = await hostsUnder(u);
    const sum = async (currency) => {
      if (!hostIds.length) return 0;
      const col = currency === 'gold' ? 'coins' : 'diamonds';
      const row = await db('gift_txn').whereIn('receiver_id', hostIds).whereBetween('created_ms', [wk.startMs, wk.endMs - 1]).sum({ s: col }).first();
      return Number(row.s || 0);
    };
    const giftedHosts = hostIds.length
      ? (await db('gift_txn').whereIn('receiver_id', hostIds).whereBetween('created_ms', [wk.startMs, wk.endMs - 1]).where('diamonds', '>', 0).distinct('receiver_id')).length
      : 0;
    const stats = {
      weeklyGold: await sum('gold'),
      weeklyDiamonds: await sum('diamonds'),
      totalHosts: hostIds.length,
      hostsMicOver0: await micHostsOver(hostIds, wk.startMs, wk.endMs, 0),
      hostsWithDiamondGifts: giftedHosts,
    };
    if (u.role === 'superadmin' || u.role === 'manager') {
      const bds = await bdsUnder(u);
      stats.totalBDs = bds.length;
      if (u.role === 'superadmin') stats.totalManagers = Number((await db('users').where({ created_by: u.id, role: 'manager' }).count({ c: '*' }).first()).c);
      stats.totalAgencies = Number((await db('users').where({ role: 'agency' }).whereIn('bd_id', [...bds, u.id]).count({ c: '*' }).first()).c);
    }
    if (u.role === 'bd') stats.totalAgencies = Number((await db('users').where({ bd_id: u.id, role: 'agency' }).count({ c: '*' }).first()).c);
    if (u.role === 'superadmin' || u.role === 'agency') {
      const rows = hostIds.length ? await db('users').whereIn('id', hostIds).select('id', 'created_at') : [];
      const toMs = (v) => (v instanceof Date ? v.getTime() : typeof v === 'number' ? v : Date.parse(String(v).includes('T') ? v : `${String(v).replace(' ', 'T')}Z`));
      const newHosts = rows.filter((x) => { const ms = toMs(x.created_at); return ms >= wk.startMs && ms < wk.endMs; }).map((x) => x.id);
      stats.newHosts = newHosts.length;
      stats.newHostsMicOver1h = await micHostsOver(newHosts, wk.startMs, wk.endMs, 3600e3);
      stats.newHostReward = Math.min(stats.newHostsMicOver1h * NEW_HOST_REWARD.perHost, NEW_HOST_REWARD.weeklyMax);
    }
    res.json({ period: wk.label, timezone: 'UTC+5', role: u.role, stats });
  }));

  // List my direct children (BDs / agencies / hosts).
  r.get('/members', wrap(async (req, res) => {
    const u = req.user;
    let rows;
    if (u.role === 'superadmin') {
      rows = await db('users').where((b) => b.where({ created_by: u.id }).whereIn('role', ['manager', 'bd']).orWhere((c) => c.where({ bd_id: u.id, role: 'agency' }))).orderBy('id', 'desc').limit(500);
    } else {
      const q = u.role === 'manager' ? { created_by: u.id, role: 'bd' } : u.role === 'bd' ? { bd_id: u.id, role: 'agency' } : { agency_id: u.id, role: 'host' };
      rows = await db('users').where(q).orderBy('id', 'desc').limit(500);
    }
    res.json({ members: rows.map(publicUser) });
  }));

  // Promote a user to the next role below mine, linked to me.
  r.post('/members', wrap(async (req, res) => {
    const u = req.user;
    const body = z.object({ sid: z.number().int(), role: z.enum(['manager', 'bd', 'agency']).optional() }).parse(req.body);
    const target = await db('users').where({ sid: body.sid }).first();
    if (!target) throw new HttpError(404, 'User not found');
    if (target.role !== 'user' && !(u.role === 'agency' && target.role === 'host' && !target.agency_id)) throw new HttpError(409, 'This user already has a role');
    // a Super Admin may also recruit agencies directly (acting as BD)
    const role = u.role === 'superadmin' && SA_CHOICES.includes(body.role) ? body.role : CHILD_ROLE[u.role];
    const upd = { role, created_by: u.id };
    if (role === 'agency') upd.bd_id = u.id;
    if (role === 'host') upd.agency_id = u.id;
    await db('users').where({ id: target.id }).update(upd);
    await db('messages').insert({ from_id: u.id, to_id: target.id, type: 'system', body: `You are now ${role.toUpperCase()}`, created_ms: Date.now() });
    res.json({ ok: true, user: publicUser(await db('users').where({ id: target.id }).first()) });
  }));

  r.delete('/members/:sid', wrap(async (req, res) => {
    const u = req.user;
    const target = await db('users').where({ sid: Number(req.params.sid) }).first();
    if (!target) throw new HttpError(404, 'User not found');
    const mine = ((u.role === 'superadmin' || u.role === 'manager') && (target.created_by === u.id || target.bd_id === u.id)) || (u.role === 'bd' && target.bd_id === u.id) || (u.role === 'agency' && target.agency_id === u.id);
    if (!mine) throw new HttpError(403, 'This member is not in your team');
    await db('users').where({ id: target.id }).update({ role: 'user', agency_id: null, bd_id: null });
    res.json({ ok: true });
  }));

  // ---- Welcome gift
  async function pointsLeft(user) {
    const wk = weekRange(0);
    const row = await db('welcome_points').where({ user_id: user.id, week: wk.key }).first();
    return { left: (WELCOME_WEEKLY_POINTS[user.role] || 0) - Number(row ? row.used : 0), week: wk.key };
  }
  function welcomeCost(kind, level, days) {
    if (kind === 'svip') return Math.round((SVIP_TIERS[level - 1].price / 30) * days);
    return WELCOME_ITEM_PER_DAY[kind] * days;
  }

  r.get('/welcome-gift', wrap(async (req, res) => {
    const p = await pointsLeft(req.user);
    res.json({ sid: Number(req.user.sid), pointsLeft: p.left, days: [7, 15, 30], items: ['svip', 'car', 'frame'], perDay: { ...WELCOME_ITEM_PER_DAY, svip: SVIP_TIERS.map((t) => Math.round(t.price / 30)) } });
  }));

  r.post('/welcome-gift', wrap(async (req, res) => {
    const body = z.object({
      toSid: z.number().int(),
      days: z.union([z.literal(7), z.literal(15), z.literal(30)]),
      kind: z.enum(['svip', 'car', 'frame']),
      level: z.number().int().min(1).max(8).optional(),
      itemId: z.string().max(40).optional(),
    }).parse(req.body);
    if (body.kind === 'svip' && !body.level) throw new HttpError(400, 'Pick an SVIP level');
    const target = await db('users').where({ sid: body.toSid }).first();
    if (!target) throw new HttpError(404, 'User not found');
    const cost = welcomeCost(body.kind, body.level, body.days);
    const p = await pointsLeft(req.user);
    if (cost > p.left) throw new HttpError(400, 'Not enough points left this week');
    await db.transaction(async (trx) => {
      await trx('welcome_points').insert({ user_id: req.user.id, week: p.week, used: cost })
        .onConflict(['user_id', 'week']).merge({ used: trx.raw('welcome_points.used + ?', [cost]) });
      if (body.kind === 'svip') {
        const active = target.svip_until && new Date(target.svip_until).getTime() > Date.now();
        const base = active && target.svip_level === body.level ? new Date(target.svip_until).getTime() : Date.now();
        await trx('users').where({ id: target.id }).update({ svip_level: active ? Math.max(target.svip_level, body.level) : body.level, svip_until: new Date(base + body.days * DAY) });
      } else {
        await trx('inventory').insert({ user_id: target.id, kind: body.kind === 'car' ? 'ride' : body.kind, item_id: body.itemId || (body.kind === 'car' ? 'rickshaw' : 'rose_vine'), until_ms: Date.now() + body.days * DAY });
      }
      await trx('messages').insert({ from_id: req.user.id, to_id: target.id, type: 'system', body: `Welcome gift: ${body.kind === 'svip' ? 'SVIP' + body.level : body.kind} (${body.days} days)`, created_ms: Date.now() });
    });
    rt.emitUser(target.id, 'profile:update', { user: publicUser(await db('users').where({ id: target.id }).first()) });
    res.json({ ok: true, cost, pointsLeft: p.left - cost });
  }));

  // Super admin only: give coins as a reward (logged in wallet).
  r.post('/reward', wrap(async (req, res) => {
    if (req.user.role !== 'superadmin') throw new HttpError(403, 'Only Super Admin');
    const body = z.object({ toSid: z.number().int(), coins: z.number().int().min(1).max(10_000_000), note: z.string().max(200).optional() }).parse(req.body);
    const target = await db('users').where({ sid: body.toSid }).first();
    if (!target) throw new HttpError(404, 'User not found');
    await db.transaction(async (trx) => {
      await changeBalance(trx, target.id, 'coins', body.coins, 'reward', body.note || 'admin');
      await trx('messages').insert({ from_id: req.user.id, to_id: target.id, type: 'system', body: `Congratulations, you received ${body.coins} coins`, created_ms: Date.now() });
    });
    res.json({ ok: true });
  }));

  r.get('/reports', wrap(async (req, res) => {
    if (req.user.role !== 'superadmin') throw new HttpError(403, 'Only Super Admin');
    res.json({ reports: await db('reports').where({ status: 'open' }).orderBy('id', 'desc').limit(200) });
  }));

  r.post('/ban', wrap(async (req, res) => {
    if (req.user.role !== 'superadmin') throw new HttpError(403, 'Only Super Admin');
    const body = z.object({ sid: z.number().int(), banned: z.boolean() }).parse(req.body);
    await db('users').where({ sid: body.sid }).update({ banned: body.banned });
    const t = await db('users').where({ sid: body.sid }).first();
    if (t && body.banned) rt.disconnectUser(t.id);
    res.json({ ok: true });
  }));

  return r;
}
