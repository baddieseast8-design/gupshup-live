import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, publicUser, weekRange, changeBalance } from '../util.js';
import { publicPolicy, HOST_LEVELS } from '../policy.js';
import { hostWeek, agencyWeek, bdMonth, superAdminMonth, monthRange } from '../earnings.js';

const periodWeek = (q) => weekRange(q === 'last' ? 1 : 0);
const lastMonthKey = () => {
  const d = new Date(Date.now() + 5 * 3600e3);
  d.setUTCDate(1);
  d.setUTCMonth(d.getUTCMonth() - 1);
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`;
};
const periodMonth = (q) => monthRange(q === 'last' ? lastMonthKey() : /^\d{4}-\d{2}$/.test(q || '') ? q : null);

export default function earningsRoutes(db) {
  const r = Router();

  r.get('/policy', (_req, res) => res.json(publicPolicy()));

  async function targetUser(req, allowed) {
    if (!req.query.sid) return req.user;
    const t = await db('users').where({ sid: Number(req.query.sid) }).first();
    if (!t) throw new HttpError(404, 'User not found');
    if (['superadmin', 'owner', 'official'].includes(req.user.role)) return t;
    if (allowed(t)) return t;
    throw new HttpError(403, 'You cannot see this user data');
  }

  // Host: this or last week's progress and pay
  r.get('/host', wrap(async (req, res) => {
    const u = await targetUser(req, (t) => t.agency_id === req.user.id);
    const wk = periodWeek(req.query.period);
    const pay = await hostWeek(db, u.id, wk);
    const lvl = HOST_LEVELS.find((l) => l.level === pay.level);
    res.json({ period: wk.label, user: publicUser(u), ...pay, levelInfo: lvl || null });
  }));

  r.get('/agency', wrap(async (req, res) => {
    const u = await targetUser(req, (t) => t.bd_id === req.user.id);
    if (u.role !== 'agency') throw new HttpError(400, 'This user is not an agency');
    const wk = periodWeek(req.query.period);
    const a = await agencyWeek(db, u.id, wk);
    res.json({
      period: wk.label,
      agency: publicUser(u),
      hosts: a.rows.map((x) => ({ host: publicUser(x.host), level: x.pay.level, coinsReceived: x.pay.coinsReceived, hostUsd: x.pay.hostUsd, agentUsd: x.pay.agentUsd, time: x.pay.time })),
      settlement: a.settlement,
    });
  }));

  r.get('/bd', wrap(async (req, res) => {
    const u = await targetUser(req, () => false);
    if (u.role !== 'bd') throw new HttpError(400, 'This user is not a BD');
    const mo = periodMonth(req.query.period);
    const m = await bdMonth(db, u.id, mo);
    res.json({ month: mo.key, bd: publicUser(u), agencies: m.agencies.map((x) => ({ agency: publicUser(x.agency), usd: x.usd })), pay: m.pay });
  }));

  r.get('/superadmin', wrap(async (req, res) => {
    if (req.user.role !== 'superadmin') throw new HttpError(403, 'Only Super Admin');
    const mo = periodMonth(req.query.period);
    const m = await superAdminMonth(db, req.user.id, mo);
    res.json({
      month: mo.key,
      agencies: m.agencies.map((x) => ({ agency: publicUser(x.agency), bd: publicUser(x.bd), usd: x.usd })),
      direct: m.direct.map((x) => ({ agency: publicUser(x.agency), usd: x.usd })),
      pay: m.pay,
    });
  }));

  // ---- settlements (records of what is owed; payment itself happens outside the app)
  r.get('/settlements', wrap(async (req, res) => {
    const rows = await db('settlements').where({ user_id: req.user.id }).orderBy('id', 'desc').limit(100);
    res.json({ settlements: rows.map((s) => ({ ...s, usd: Number(s.usd), coins: Number(s.coins), beans: Number(s.beans), details: JSON.parse(s.details) })) });
  }));

  async function upsertSettlement(trx, row) {
    const exists = await trx('settlements').where({ period_type: row.period_type, period_key: row.period_key, user_id: row.user_id, kind: row.kind }).first();
    if (exists) return false;
    await trx('settlements').insert({ ...row, details: JSON.stringify(row.details || {}), created_ms: Date.now() });
    return true;
  }

  // Super Admin closes a week (hosts + agencies) or a month (BDs + super admin). Safe to run twice.
  r.post('/settle', wrap(async (req, res) => {
    if (req.user.role !== 'owner') throw new HttpError(403, 'Only the Owner closes a week or month');
    const body = z.object({ type: z.enum(['week', 'month']), period: z.string().default('last') }).parse(req.body);
    let created = 0;
    if (body.type === 'week') {
      const wk = periodWeek(body.period);
      const agencies = await db('users').where({ role: 'agency' });
      for (const a of agencies) {
        const w = await agencyWeek(db, a.id, wk);
        await db.transaction(async (trx) => {
          for (const x of w.rows) {
            if (x.pay.level > 0 && (await upsertSettlement(trx, { period_type: 'week', period_key: wk.key, user_id: x.host.id, kind: 'host', usd: x.pay.hostUsd, details: { level: x.pay.level, coins: x.pay.coinsReceived, time: x.pay.time } }))) created++;
          }
          const s = w.settlement;
          if (s.usd > 0) {
            const made = await upsertSettlement(trx, { period_type: 'week', period_key: wk.key, user_id: a.id, kind: 'agency', usd: s.payIn === 'usd' ? s.usd : 0, coins: s.coins, details: { usd: s.usd, payIn: s.payIn }, status: s.payIn === 'coins' ? 'paid' : 'pending' });
            if (made) {
              created++;
              if (s.payIn === 'coins') await changeBalance(trx, a.id, 'coins', s.coins, 'reward', `agency-week:${wk.key}`);
            }
          }
        });
      }
    } else {
      const mo = periodMonth(body.period);
      for (const bd of await db('users').where({ role: 'bd' })) {
        const m = await bdMonth(db, bd.id, mo);
        if (m.pay.total > 0 && (await upsertSettlement(db, { period_type: 'month', period_key: mo.key, user_id: bd.id, kind: 'bd', usd: m.pay.total, details: m.pay }))) created++;
      }
      for (const sa of await db('users').where({ role: 'superadmin' })) {
        const m = await superAdminMonth(db, sa.id, mo);
        if (m.pay.total > 0 && (await upsertSettlement(db, { period_type: 'month', period_key: mo.key, user_id: sa.id, kind: 'superadmin', usd: m.pay.total, details: m.pay }))) created++;
        const rc = m.pay.recruit;
        if (rc.level > 0) {
          await db.transaction(async (trx) => {
            if (await upsertSettlement(trx, { period_type: 'month', period_key: mo.key, user_id: sa.id, kind: 'recruit', coins: rc.coins, beans: rc.beans, details: rc, status: 'paid' })) {
              created++;
              await changeBalance(trx, sa.id, 'coins', rc.coins, 'reward', `recruit:${mo.key}`);
              await changeBalance(trx, sa.id, 'beans', rc.beans, 'reward', `recruit:${mo.key}`);
            }
          });
        }
      }
    }
    res.json({ ok: true, created });
  }));

  r.get('/settlements/all', wrap(async (req, res) => {
    if (req.user.role !== 'owner') throw new HttpError(403, 'Only the Owner');
    const q = db('settlements as s').join('users as u', 'u.id', 's.user_id').orderBy('s.id', 'desc').limit(300).select('s.*', 'u.name', 'u.sid', 'u.role');
    if (req.query.status) q.where('s.status', String(req.query.status));
    const rows = await q;
    res.json({ settlements: rows.map((s) => ({ ...s, sid: Number(s.sid), usd: Number(s.usd), coins: Number(s.coins), beans: Number(s.beans), details: JSON.parse(s.details) })) });
  }));

  r.post('/settlements/:id/paid', wrap(async (req, res) => {
    if (req.user.role !== 'owner') throw new HttpError(403, 'Only the Owner');
    const n = await db('settlements').where({ id: Number(req.params.id) }).update({ status: 'paid' });
    if (!n) throw new HttpError(404, 'Settlement not found');
    res.json({ ok: true });
  }));

  return r;
}
