import { Router } from 'express';
import { z } from 'zod';
import bcrypt from 'bcryptjs';
import rateLimit from 'express-rate-limit';
import { wrap, HttpError, signToken, publicUser, privateUser, uniqueNumber, authRequired, changeBalance, isActive } from '../util.js';
import { getSettings, setSettings, broadcast } from '../settings.js';
import { sniffImage } from './users.js';
import { superAdminMonth, monthRange } from '../earnings.js';

// ---------------------------------------------------------------------------
// Web back office for the app owner and officials.
//   Owner    -> creates officials, sees everything, bans users, edits offers
//   Official -> builds a team of Super Admins and talks only to them
// Super Admins, managers, BDs, agencies and hosts work inside the app.
// ---------------------------------------------------------------------------

const loginSchema = z.object({ login: z.string().trim().min(3).max(40), password: z.string().min(6).max(100) });

/** Create or update the owner account from OWNER_LOGIN / OWNER_PASSWORD. */
export async function seedOwner(db) {
  const login = process.env.OWNER_LOGIN;
  const password = process.env.OWNER_PASSWORD;
  if (!login || !password) return;
  const hash = await bcrypt.hash(password, 10);
  const existing = await db('users').where({ phone_panel: login }).first();
  if (existing) {
    if (!(await bcrypt.compare(password, existing.panel_hash || ''))) await db('users').where({ id: existing.id }).update({ panel_hash: hash, role: 'owner' });
    return;
  }
  const sid = await uniqueNumber(db, 'users', 'sid', 8);
  await db('users').insert({ sid, name: 'Owner', role: 'owner', phone_panel: login, panel_hash: hash, coins: 0 });
}

/** Public: banner pictures uploaded from the control room (home slider). */
export function bannerRoute(db) {
  const r = Router();
  r.get('/:id', wrap(async (req, res) => {
    const b = await db('banner_images').where({ id: Number(req.params.id) }).first();
    if (!b) throw new HttpError(404, 'Banner not found');
    res.set('Content-Type', b.mime);
    res.set('Cache-Control', 'public, max-age=604800, immutable');
    res.send(Buffer.from(b.data, 'base64'));
  }));
  return r;
}

export default function panelRoutes(db, rt) {
  const r = Router();
  const limiter = rateLimit({ windowMs: 60_000, limit: process.env.NODE_ENV === 'test' ? 1000 : 10, standardHeaders: true, legacyHeaders: false });

  r.post('/login', limiter, wrap(async (req, res) => {
    const body = loginSchema.parse(req.body);
    const u = await db('users').where({ phone_panel: body.login }).first();
    if (!u || !u.panel_hash || !(await bcrypt.compare(body.password, u.panel_hash))) throw new HttpError(401, 'Wrong login or password');
    if (u.banned) throw new HttpError(403, 'This account is banned');
    if (!['owner', 'official'].includes(u.role)) throw new HttpError(403, 'The panel is for the Owner and Officials only');
    res.json({ token: signToken(u), user: privateUser(u) });
  }));

  r.use(authRequired(db));
  r.use((req, _res, next) => {
    if (!['owner', 'official'].includes(req.user.role)) return next(new HttpError(403, 'The panel is for the Owner and Officials only'));
    next();
  });
  const ownerOnly = (req) => {
    if (req.user.role !== 'owner') throw new HttpError(403, 'Only the Owner');
  };

  r.get('/me', (req, res) => res.json({ user: privateUser(req.user), login: req.user.phone_panel }));

  r.post('/password', wrap(async (req, res) => {
    const body = z.object({ old: z.string(), password: z.string().min(6).max(100) }).parse(req.body);
    if (!(await bcrypt.compare(body.old, req.user.panel_hash || ''))) throw new HttpError(400, 'Old password is wrong');
    await db('users').where({ id: req.user.id }).update({ panel_hash: await bcrypt.hash(body.password, 10) });
    res.json({ ok: true });
  }));

  // ---- dashboard
  r.get('/dashboard', wrap(async (req, res) => {
    const count = async (q) => Number((await q.count({ c: '*' }).first()).c);
    const dayStart = Date.now() - 86400e3;
    const mySAs = req.user.role === 'owner' ? null : await db('users').where({ role: 'superadmin', created_by: req.user.id }).pluck('id');
    const roles = {};
    for (const role of ['official', 'superadmin', 'manager', 'bd', 'agency', 'host', 'user']) roles[role] = await count(db('users').where({ role }));
    const sum = async (table, col, since) => Number((await db(table).where('created_ms', '>=', since).sum({ s: col }).first()).s || 0);
    res.json({
      role: req.user.role,
      roles,
      mySuperAdmins: mySAs ? mySAs.length : roles.superadmin,
      rooms: await count(db('rooms')),
      today: {
        newUsers: await count(db('users').where('created_at', '>=', new Date(dayStart).toISOString().slice(0, 19).replace('T', ' '))),
        giftGold: await sum('gift_txn', 'coins', dayStart),
        storePurchases: await count(db('purchases').where('created_ms', '>=', dayStart)),
        purchasedGold: await sum('purchases', 'coins', dayStart),
      },
    });
  }));

  // ---- officials (owner)
  r.get('/officials', wrap(async (req, res) => {
    ownerOnly(req);
    const rows = await db('users').where({ role: 'official' }).orderBy('id', 'desc');
    const out = [];
    for (const o of rows) {
      const n = Number((await db('users').where({ role: 'superadmin', created_by: o.id }).count({ c: '*' }).first()).c);
      out.push({ ...publicUser(o), login: o.phone_panel, banned: !!o.banned, superAdmins: n });
    }
    res.json({ officials: out });
  }));

  r.post('/officials', wrap(async (req, res) => {
    ownerOnly(req);
    const body = loginSchema.extend({ name: z.string().trim().min(2).max(30) }).parse(req.body);
    if (await db('users').where({ phone_panel: body.login }).first()) throw new HttpError(409, 'This login is taken');
    const sid = await uniqueNumber(db, 'users', 'sid', 8);
    await db('users').insert({ sid, name: body.name, role: 'official', created_by: req.user.id, phone_panel: body.login, panel_hash: await bcrypt.hash(body.password, 10), coins: 0 });
    res.json({ ok: true, sid });
  }));

  r.patch('/officials/:sid', wrap(async (req, res) => {
    ownerOnly(req);
    const body = z.object({ banned: z.boolean().optional(), password: z.string().min(6).max(100).optional(), name: z.string().trim().min(2).max(30).optional() }).parse(req.body);
    const o = await db('users').where({ sid: Number(req.params.sid), role: 'official' }).first();
    if (!o) throw new HttpError(404, 'Official not found');
    const upd = {};
    if (body.banned !== undefined) upd.banned = body.banned;
    if (body.name) upd.name = body.name;
    if (body.password) upd.panel_hash = await bcrypt.hash(body.password, 10);
    if (Object.keys(upd).length) await db('users').where({ id: o.id }).update(upd);
    res.json({ ok: true });
  }));

  // ---- super admins
  async function mySuperAdmin(req, sid) {
    const sa = await db('users').where({ sid: Number(sid), role: 'superadmin' }).first();
    if (!sa) throw new HttpError(404, 'Super Admin not found');
    if (req.user.role === 'official' && sa.created_by !== req.user.id) throw new HttpError(403, 'This Super Admin is not in your team');
    return sa;
  }

  r.get('/superadmins', wrap(async (req, res) => {
    let q = db('users as s').leftJoin('users as o', 'o.id', 's.created_by').where('s.role', 'superadmin');
    if (req.user.role === 'official') q = q.where('s.created_by', req.user.id);
    const rows = await q.select('s.*', 'o.name as official_name', 'o.sid as official_sid').orderBy('s.id', 'desc');
    const out = [];
    for (const s of rows) {
      const managers = await db('users').where({ created_by: s.id, role: 'manager' }).pluck('id');
      const bds = Number((await db('users').where({ role: 'bd' }).whereIn('created_by', [s.id, ...managers]).count({ c: '*' }).first()).c);
      const unread = Number((await db('messages').where({ from_id: s.id, to_id: req.user.id, read: false }).count({ c: '*' }).first()).c);
      out.push({ ...publicUser(s), banned: !!s.banned, official: s.official_name ? { name: s.official_name, sid: Number(s.official_sid) } : null, managers: managers.length, bds, unread });
    }
    res.json({ superAdmins: out });
  }));

  // Make an app user a Super Admin in my team (official), or in an official's team (owner).
  r.post('/superadmins', wrap(async (req, res) => {
    const body = z.object({ sid: z.number().int(), officialSid: z.number().int().optional() }).parse(req.body);
    let parentId = req.user.id;
    if (req.user.role === 'owner') {
      if (!body.officialSid) throw new HttpError(400, 'Pick an Official');
      const o = await db('users').where({ sid: body.officialSid, role: 'official' }).first();
      if (!o) throw new HttpError(404, 'Official not found');
      parentId = o.id;
    }
    const u = await db('users').where({ sid: body.sid }).first();
    if (!u) throw new HttpError(404, 'No user with this SID');
    if (u.role !== 'user') throw new HttpError(409, `This user is already ${u.role}`);
    await db('users').where({ id: u.id }).update({ role: 'superadmin', created_by: parentId });
    await db('messages').insert({ from_id: parentId, to_id: u.id, type: 'system', body: 'Congratulations! You are now a Super Admin. For questions, message your Official right here.', created_ms: Date.now() });
    rt?.emitUser?.(u.id, 'profile:update', { user: publicUser(await db('users').where({ id: u.id }).first()) });
    res.json({ ok: true });
  }));

  r.delete('/superadmins/:sid', wrap(async (req, res) => {
    const sa = await mySuperAdmin(req, req.params.sid);
    await db('users').where({ id: sa.id }).update({ role: 'user', created_by: null });
    rt?.emitUser?.(sa.id, 'profile:update', { user: publicUser(await db('users').where({ id: sa.id }).first()) });
    res.json({ ok: true });
  }));

  r.get('/superadmins/:sid/bill', wrap(async (req, res) => {
    const sa = await mySuperAdmin(req, req.params.sid);
    const key = /^\d{4}-\d{2}$/.test(String(req.query.month || '')) ? String(req.query.month) : null;
    const mo = monthRange(key);
    const m = await superAdminMonth(db, sa.id, mo);
    res.json({
      month: mo.key,
      superAdmin: publicUser(sa),
      pay: m.pay,
      agencies: m.agencies.map((x) => ({ agency: publicUser(x.agency), bd: publicUser(x.bd), usd: x.usd })),
      direct: m.direct.map((x) => ({ agency: publicUser(x.agency), usd: x.usd })),
    });
  }));

  // ---- chat: officials talk only to their own Super Admins; the owner talks to officials and Super Admins
  async function chatPeer(req, sid) {
    const peer = await db('users').where({ sid: Number(sid) }).first();
    if (!peer) throw new HttpError(404, 'User not found');
    if (req.user.role === 'official') {
      if (peer.role !== 'superadmin' || peer.created_by !== req.user.id) throw new HttpError(403, 'An Official can only chat with their own Super Admins');
    } else if (!['official', 'superadmin'].includes(peer.role)) {
      throw new HttpError(403, 'Here the Owner chats with Officials and Super Admins');
    }
    return peer;
  }

  r.get('/chats/:sid', wrap(async (req, res) => {
    const peer = await chatPeer(req, req.params.sid);
    const me = req.user.id;
    const rows = await db('messages')
      .where((b) => b.where({ from_id: me, to_id: peer.id }).orWhere({ from_id: peer.id, to_id: me }))
      .orderBy('id', 'desc').limit(200);
    await db('messages').where({ from_id: peer.id, to_id: me, read: false }).update({ read: true });
    res.json({ peer: publicUser(peer), messages: rows.reverse().map((m) => ({ id: m.id, mine: m.from_id === me, type: m.type, body: m.body, at: Number(m.created_ms) })) });
  }));

  r.post('/chats/:sid', wrap(async (req, res) => {
    const peer = await chatPeer(req, req.params.sid);
    const body = z.object({ body: z.string().trim().min(1).max(2000) }).parse(req.body);
    const created_ms = Date.now();
    const [row] = await db('messages').insert({ from_id: req.user.id, to_id: peer.id, type: 'text', body: body.body, created_ms }).returning('id');
    const id = typeof row === 'object' ? row.id : row;
    rt?.emitUser?.(peer.id, 'dm', { from: publicUser(req.user), message: { id, type: 'text', body: body.body, at: created_ms, mine: false } });
    res.json({ ok: true, id });
  }));

  // ---- users (owner)
  r.get('/users', wrap(async (req, res) => {
    ownerOnly(req);
    const q = String(req.query.q || '').trim();
    let query = db('users').orderBy('id', 'desc').limit(50);
    if (q) query = /^\d+$/.test(q) ? query.where((b) => b.where({ sid: Number(q) }).orWhere({ pretty_id: Number(q) })) : query.where('name', 'like', `%${q}%`);
    const rows = await query;
    res.json({ users: rows.map((u) => ({ ...privateUser(u), banned: !!u.banned })) });
  }));

  const userBySid = async (sid) => {
    const u = await db('users').where({ sid: Number(sid) }).first();
    if (!u) throw new HttpError(404, 'User not found');
    return u;
  };
  const sysMessage = async (userId, text) => {
    const owner = await db('users').where({ role: 'owner' }).first();
    if (!owner) return;
    const created_ms = Date.now();
    await db('messages').insert({ from_id: owner.id, to_id: userId, type: 'system', body: text, created_ms });
    rt?.emitUser?.(userId, 'dm', { from: publicUser(owner), message: { type: 'system', body: text, at: created_ms, mine: false } });
  };
  const fresh = async (id) => {
    const u = await db('users').where({ id }).first();
    rt?.emitUser?.(id, 'profile:update', { user: publicUser(u) });
    return { ...privateUser(u), banned: !!u.banned };
  };

  // give or take coins
  r.post('/users/:sid/coins', wrap(async (req, res) => {
    ownerOnly(req);
    const body = z.object({ amount: z.number().int().min(-1_000_000_000).max(1_000_000_000).refine((n) => n !== 0, 'Amount cannot be 0'), note: z.string().trim().max(120).optional() }).parse(req.body);
    const u = await userBySid(req.params.sid);
    await db.transaction((trx) => changeBalance(trx, u.id, 'coins', body.amount, body.amount > 0 ? 'reward' : 'owner_adjust', `owner${body.note ? `: ${body.note}` : ''}`));
    if (body.amount > 0) await sysMessage(u.id, `You received ${body.amount.toLocaleString('en-US')} coins from the Pizzu team${body.note ? `: ${body.note}` : ''}.`);
    res.json({ ok: true, user: await fresh(u.id) });
  }));

  // set an SVIP level for some days (level 0 removes it)
  r.post('/users/:sid/svip', wrap(async (req, res) => {
    ownerOnly(req);
    const body = z.object({ level: z.number().int().min(0).max(8), days: z.number().int().min(1).max(3650).default(30) }).parse(req.body);
    const u = await userBySid(req.params.sid);
    if (body.level === 0) {
      await db('users').where({ id: u.id }).update({ svip_level: 0, svip_until: null });
    } else {
      const base = isActive(u.svip_until) && Number(u.svip_level) === body.level ? new Date(u.svip_until).getTime() : Date.now();
      await db('users').where({ id: u.id }).update({ svip_level: body.level, svip_until: new Date(base + body.days * 86400e3) });
      await sysMessage(u.id, `You received SVIP${body.level} for ${body.days} days from the Pizzu team.`);
    }
    res.json({ ok: true, user: await fresh(u.id) });
  }));

  // give someone a job role in the team chain, under a parent if given:
  // host -> agency, agency -> BD or Super Admin, BD -> Manager or Super Admin, Manager -> Super Admin, Super Admin -> Official
  const PARENTS = { host: ['agency'], agency: ['bd', 'superadmin'], bd: ['manager', 'superadmin'], manager: ['superadmin'], superadmin: ['official'] };
  const ROLE_TITLE = { user: 'User', host: 'Host', agency: 'Agency', bd: 'BD', manager: 'Manager', superadmin: 'Super Admin' };
  r.post('/users/:sid/role', wrap(async (req, res) => {
    ownerOnly(req);
    const body = z.object({ role: z.enum(['user', 'host', 'agency', 'bd', 'manager', 'superadmin']), parentSid: z.number().int().nullable().optional() }).parse(req.body);
    const u = await userBySid(req.params.sid);
    if (['owner', 'official'].includes(u.role)) throw new HttpError(400, 'Change Officials on the Officials page');
    let parent = null;
    if (body.parentSid && body.role !== 'user') {
      parent = await db('users').where({ sid: body.parentSid }).first();
      if (!parent) throw new HttpError(404, 'No user with the "under" SID');
      if (parent.id === u.id) throw new HttpError(400, 'A user cannot be under themselves');
      if (!PARENTS[body.role].includes(parent.role)) {
        throw new HttpError(400, `A ${ROLE_TITLE[body.role]} goes under a ${PARENTS[body.role].map((x) => ROLE_TITLE[x] || 'Official').join(' or ')}. SID ${body.parentSid} is ${ROLE_TITLE[parent.role] || parent.role}.`);
      }
    }
    const upd = { role: body.role, agency_id: null, bd_id: null, created_by: parent ? parent.id : body.role === 'user' ? null : req.user.id };
    if (body.role === 'host' && parent) upd.agency_id = parent.id;
    if (body.role === 'agency' && parent) upd.bd_id = parent.id;
    await db('users').where({ id: u.id }).update(upd);
    if (body.role !== 'user') await sysMessage(u.id, `Congratulations! You are now ${ROLE_TITLE[body.role]}${parent ? ` in the team of ${parent.name}` : ''}.`);
    res.json({ ok: true, user: await fresh(u.id) });
  }));

  // make someone a reseller, or take it away
  r.post('/users/:sid/reseller', wrap(async (req, res) => {
    ownerOnly(req);
    const body = z.object({ type: z.enum(['private', 'public', 'none']), bondUsd: z.number().min(0).max(1_000_000).default(0) }).parse(req.body);
    const u = await userBySid(req.params.sid);
    if (body.type === 'none') {
      await db('users').where({ id: u.id }).update({ reseller_type: null, reseller_suspended: false });
    } else {
      await db('users').where({ id: u.id }).update({ reseller_type: body.type, reseller_bond_usd: body.bondUsd, reseller_suspended: false, reseller_cancelled_ms: null });
      await sysMessage(u.id, `You are now a ${body.type} reseller. Open the Earnings center to sell gold.`);
    }
    res.json({ ok: true, user: await fresh(u.id) });
  }));

  // special (VIP) ID number: 1 to 12 digits, unique, not someone else's real ID
  r.post('/users/:sid/pretty', wrap(async (req, res) => {
    ownerOnly(req);
    const body = z.object({
      prettyId: z.number().int().min(1).max(999_999_999_999).nullable(),
      style: z.enum(['gold', 'diamond', 'royal']).default('gold'),
      days: z.number().int().min(0).max(3650).default(0), // 0 = forever
    }).parse(req.body);
    const u = await userBySid(req.params.sid);
    if (body.prettyId === null) {
      await db('users').where({ id: u.id }).update({ pretty_id: null, pretty_style: null, pretty_until: null });
      return res.json({ ok: true, user: await fresh(u.id) });
    }
    const n = body.prettyId;
    const taken = await db('users').whereNot({ id: u.id }).where((b) => b.where({ pretty_id: n }).orWhere({ sid: n })).first('id', 'pretty_until', 'pretty_id');
    if (taken) {
      const expired = taken.pretty_id === n && taken.pretty_until && new Date(taken.pretty_until).getTime() <= Date.now();
      if (!expired) throw new HttpError(409, 'This ID is already in use');
      await db('users').where({ id: taken.id }).update({ pretty_id: null, pretty_style: null, pretty_until: null });
    }
    const until = body.days ? new Date(Date.now() + body.days * 86400e3) : null;
    await db('users').where({ id: u.id }).update({ pretty_id: n, pretty_style: body.style, pretty_until: until });
    await sysMessage(u.id, `You received the special ID ${n}${body.days ? ` for ${body.days} days` : ''} from the Pizzu team.`);
    res.json({ ok: true, user: await fresh(u.id) });
  }));

  // settings: lucky gifts and what gets announced to everyone
  r.get('/settings', wrap(async (req, res) => {
    ownerOnly(req);
    res.json({ settings: await getSettings(db) });
  }));
  r.patch('/settings', wrap(async (req, res) => {
    ownerOnly(req);
    const body = z.object({
      luckyGifts: z.boolean().optional(),
      giftBroadcastMin: z.number().int().min(1).max(100_000_000).optional(),
      bagBroadcastMin: z.number().int().min(1).max(100_000_000).optional(),
      luckyBroadcastX: z.number().int().min(1).max(10_000).optional(),
    }).parse(req.body);
    res.json({ settings: await setSettings(db, body) });
  }));

  // announcement bar for everyone online right now
  r.post('/broadcast', wrap(async (req, res) => {
    ownerOnly(req);
    const body = z.object({ text: z.string().trim().min(2).max(160) }).parse(req.body);
    broadcast(rt, { kind: 'notice', text: body.text });
    res.json({ ok: true });
  }));

  // banner pictures for the home slider
  r.post('/banners', wrap(async (req, res) => {
    if (!['owner', 'official'].includes(req.user.role)) throw new HttpError(403, 'Only owner/official');
    const body = z.object({ image: z.string().max(4_000_000) }).parse(req.body);
    const m = /^data:(image\/(?:png|jpeg|webp|gif));base64,([A-Za-z0-9+/=]+)$/.exec(body.image);
    if (!m) throw new HttpError(400, 'Only JPG, PNG, WebP or GIF pictures');
    const buf = Buffer.from(m[2], 'base64');
    if (sniffImage(buf) !== m[1].slice(6)) throw new HttpError(400, 'The picture is damaged');
    if (buf.length > 2.5 * 1024 * 1024) throw new HttpError(400, 'The banner must be under 2.5 MB');
    const [row] = await db('banner_images').insert({ mime: m[1], data: m[2], created_ms: Date.now() }).returning('id');
    const id = typeof row === 'object' ? row.id : row;
    res.json({ ok: true, url: `/banners/${id}` });
  }));

  r.post('/users/:sid/ban', wrap(async (req, res) => {
    ownerOnly(req);
    const body = z.object({ banned: z.boolean() }).parse(req.body);
    const u = await db('users').where({ sid: Number(req.params.sid) }).first();
    if (!u) throw new HttpError(404, 'User not found');
    if (u.role === 'owner') throw new HttpError(400, 'The Owner cannot be banned');
    await db('users').where({ id: u.id }).update({ banned: body.banned });
    if (body.banned) rt?.disconnectUser?.(u.id);
    res.json({ ok: true });
  }));

  return r;
}
