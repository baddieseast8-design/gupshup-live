import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, publicUser, changeBalance, uniqueNumber, weekRange } from '../util.js';

export const FAMILY_CREATE_COST = 50000;
export const FAMILY_MAX_MEMBERS = 100;

/** Families: create, join, leave, members, weekly ranking by gifts sent. */
export default function familyRoutes(db, rt) {
  const r = Router();

  async function weeklyGold(familyId) {
    const w = weekRange(0);
    const row = await db('gift_txn as g').join('users as u', 'u.id', 'g.sender_id').where('u.family_id', familyId)
      .where('g.created_ms', '>=', w.startMs).sum({ s: 'g.coins' }).first();
    return Number(row?.s || 0);
  }

  async function card(f) {
    const members = Number((await db('users').where({ family_id: f.id }).count({ c: '*' }).first()).c);
    const owner = await db('users').where({ id: f.owner_id }).first();
    return { fid: Number(f.fid), name: f.name, badge: f.badge, slogan: f.slogan, members, maxMembers: FAMILY_MAX_MEMBERS, leader: publicUser(owner), weekGold: await weeklyGold(f.id) };
  }

  async function notifyProfile(userId) {
    const u = await db('users').where({ id: userId }).first();
    rt?.emitUser?.(userId, 'profile:update', { user: publicUser(u) });
  }

  // Ranking of families by this week's gifts sent by their members
  r.get('/', wrap(async (req, res) => {
    const q = String(req.query.q || '').trim();
    let query = db('families').limit(50);
    if (q) query = /^\d+$/.test(q) ? query.where({ fid: Number(q) }) : query.where('name', 'like', `%${q}%`);
    const rows = await query;
    const cards = await Promise.all(rows.map(card));
    cards.sort((a, b) => b.weekGold - a.weekGold || b.members - a.members);
    res.json({ families: cards, createCost: FAMILY_CREATE_COST });
  }));

  r.get('/mine', wrap(async (req, res) => {
    if (!req.user.family_id) return res.json({ family: null, createCost: FAMILY_CREATE_COST });
    const f = await db('families').where({ id: req.user.family_id }).first();
    if (!f) return res.json({ family: null, createCost: FAMILY_CREATE_COST });
    res.json({ family: await card(f), myRole: req.user.family_role });
  }));

  r.get('/:fid', wrap(async (req, res) => {
    const f = await db('families').where({ fid: Number(req.params.fid) }).first();
    if (!f) throw new HttpError(404, 'Family nahi mili');
    const w = weekRange(0);
    const members = await db('users as u').where('u.family_id', f.id)
      .leftJoin(db('gift_txn').where('created_ms', '>=', w.startMs).groupBy('sender_id').select('sender_id').sum({ gold: 'coins' }).as('g'), 'g.sender_id', 'u.id')
      .select('u.*', 'g.gold').limit(FAMILY_MAX_MEMBERS);
    const order = { leader: 0, elder: 1, member: 2 };
    members.sort((a, b) => (order[a.family_role] ?? 3) - (order[b.family_role] ?? 3) || Number(b.gold || 0) - Number(a.gold || 0));
    res.json({ family: await card(f), members: members.map((m) => ({ ...publicUser(m), weekGold: Number(m.gold || 0) })), mine: req.user.family_id === f.id });
  }));

  r.post('/', wrap(async (req, res) => {
    const body = z.object({
      name: z.string().trim().min(2).max(24),
      badge: z.string().trim().min(1).max(6),
      slogan: z.string().trim().max(80).default(''),
    }).parse(req.body);
    if (req.user.family_id) throw new HttpError(409, 'Pehle maujooda family chhorein');
    if (await db('families').whereRaw('lower(name) = ?', [body.name.toLowerCase()]).first()) throw new HttpError(409, 'Ye naam pehle se hai');
    const fid = await uniqueNumber(db, 'families', 'fid', 6);
    await db.transaction(async (trx) => {
      await changeBalance(trx, req.user.id, 'coins', -FAMILY_CREATE_COST, 'family_create', body.name);
      const [row] = await trx('families').insert({ fid, name: body.name, badge: body.badge, slogan: body.slogan, owner_id: req.user.id, created_ms: Date.now() }).returning('id');
      const id = typeof row === 'object' ? row.id : row;
      await trx('users').where({ id: req.user.id }).update({ family_id: id, family_role: 'leader', family_badge: body.badge });
    });
    await notifyProfile(req.user.id);
    res.json({ ok: true, fid });
  }));

  r.post('/:fid/join', wrap(async (req, res) => {
    if (req.user.family_id) throw new HttpError(409, 'Aap pehle se ek family mein hain');
    const f = await db('families').where({ fid: Number(req.params.fid) }).first();
    if (!f) throw new HttpError(404, 'Family nahi mili');
    const n = Number((await db('users').where({ family_id: f.id }).count({ c: '*' }).first()).c);
    if (n >= FAMILY_MAX_MEMBERS) throw new HttpError(409, 'Family bhar chuki hai');
    await db('users').where({ id: req.user.id }).update({ family_id: f.id, family_role: 'member', family_badge: f.badge });
    await db('messages').insert({ from_id: req.user.id, to_id: f.owner_id, type: 'system', body: `${req.user.name} aap ki family "${f.name}" mein shamil hue`, created_ms: Date.now() });
    await notifyProfile(req.user.id);
    res.json({ ok: true });
  }));

  r.post('/leave', wrap(async (req, res) => {
    if (!req.user.family_id) throw new HttpError(400, 'Aap kisi family mein nahi');
    const f = await db('families').where({ id: req.user.family_id }).first();
    await db.transaction(async (trx) => {
      if (f && f.owner_id === req.user.id) {
        // leader leaves: hand over to the oldest elder/member, or close the family
        const next = await trx('users').where({ family_id: f.id }).whereNot({ id: req.user.id }).orderByRaw("case when family_role = 'elder' then 0 else 1 end").orderBy('id').first();
        if (next) {
          await trx('families').where({ id: f.id }).update({ owner_id: next.id });
          await trx('users').where({ id: next.id }).update({ family_role: 'leader' });
        } else {
          await trx('families').where({ id: f.id }).del();
        }
      }
      await trx('users').where({ id: req.user.id }).update({ family_id: null, family_role: null, family_badge: null });
    });
    await notifyProfile(req.user.id);
    res.json({ ok: true });
  }));

  // Leader: kick or promote; elders can kick members.
  r.post('/members/:sid', wrap(async (req, res) => {
    const body = z.object({ action: z.enum(['kick', 'elder', 'member']) }).parse(req.body);
    const me = req.user;
    if (!me.family_id || !['leader', 'elder'].includes(me.family_role)) throw new HttpError(403, 'Sirf leader ya elder');
    const target = await db('users').where({ sid: Number(req.params.sid), family_id: me.family_id }).first();
    if (!target || target.id === me.id) throw new HttpError(404, 'Member nahi mila');
    if (target.family_role === 'leader') throw new HttpError(403, 'Leader ko nahi hata sakte');
    if (body.action !== 'kick' && me.family_role !== 'leader') throw new HttpError(403, 'Sirf leader rutba badal sakta hai');
    if (body.action === 'kick' && me.family_role === 'elder' && target.family_role === 'elder') throw new HttpError(403, 'Elder doosre elder ko nahi hata sakta');
    if (body.action === 'kick') await db('users').where({ id: target.id }).update({ family_id: null, family_role: null, family_badge: null });
    else await db('users').where({ id: target.id }).update({ family_role: body.action });
    await notifyProfile(target.id);
    res.json({ ok: true });
  }));

  r.patch('/mine', wrap(async (req, res) => {
    const body = z.object({ slogan: z.string().trim().max(80).optional(), badge: z.string().trim().min(1).max(6).optional() }).parse(req.body);
    if (req.user.family_role !== 'leader') throw new HttpError(403, 'Sirf leader');
    await db('families').where({ id: req.user.family_id }).update(body);
    if (body.badge) await db('users').where({ family_id: req.user.family_id }).update({ family_badge: body.badge });
    res.json({ ok: true });
  }));

  return r;
}
