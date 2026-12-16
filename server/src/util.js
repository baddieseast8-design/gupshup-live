import jwt from 'jsonwebtoken';
import { env, levelFromExp, SVIP_RIDES, QUEEN_RIDE, ROLE_FRAMES } from './config.js';

export class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

export const wrap = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);

export function signToken(user) {
  return jwt.sign({ uid: user.id }, env.jwtSecret, { expiresIn: '60d' });
}

export function verifyToken(token) {
  return jwt.verify(token, env.jwtSecret);
}

export function authRequired(db) {
  return wrap(async (req, _res, next) => {
    const h = req.headers.authorization || '';
    const token = h.startsWith('Bearer ') ? h.slice(7) : null;
    if (!token) throw new HttpError(401, 'Login required');
    let payload;
    try {
      payload = verifyToken(token);
    } catch {
      throw new HttpError(401, 'Token invalid or expired');
    }
    const user = await db('users').where({ id: payload.uid }).first();
    if (!user) throw new HttpError(401, 'User not found');
    if (user.banned) throw new HttpError(403, 'This account is banned');
    req.user = user;
    next();
  });
}

export function requireRole(...roles) {
  return (req, _res, next) => {
    if (!roles.includes(req.user.role)) return next(new HttpError(403, 'You are not allowed to do this'));
    next();
  };
}

export async function uniqueNumber(db, table, column, digits) {
  for (let i = 0; i < 20; i++) {
    const min = 10 ** (digits - 1);
    const n = min + Math.floor(Math.random() * 9 * min);
    const exists = await db(table).where(column, n).first();
    if (!exists) return n;
  }
  throw new Error('Could not generate unique id');
}

export function isActive(until) {
  if (!until) return false;
  return new Date(until).getTime() > Date.now();
}

/** Equipped frame and entry ride; falls back to the free SVIP / Queen ride. */
export function decor(u, svipActive = isActive(u.svip_until)) {
  const now = Date.now();
  const frame = u.frame_id && Number(u.frame_until || 0) > now ? u.frame_id : null;
  let ride = u.ride_id && Number(u.ride_until || 0) > now ? u.ride_id : null;
  if (!ride && svipActive) ride = SVIP_RIDES[u.svip_level] || null;
  if (!ride && isActive(u.queen_until)) ride = QUEEN_RIDE;
  return { frame, ride };
}

/** Special ID: shown while it lasts (no end date = forever). */
export function prettyOf(u) {
  const live = u.pretty_id && (!u.pretty_until || new Date(u.pretty_until).getTime() > Date.now());
  return live ? { prettyId: Number(u.pretty_id), prettyStyle: u.pretty_style || 'gold' } : { prettyId: null, prettyStyle: null };
}

export function publicUser(u) {
  if (!u) return null;
  const svipActive = isActive(u.svip_until);
  return {
    id: u.id,
    sid: Number(u.sid),
    name: u.name,
    avatar: u.avatar || null,
    gender: u.gender || '',
    country: u.country,
    bio: u.bio || '',
    role: u.role,
    wealthLevel: levelFromExp(u.wealth_exp),
    charmLevel: levelFromExp(u.charm_exp),
    svipLevel: svipActive ? u.svip_level : 0,
    svipUntil: svipActive ? new Date(u.svip_until).toISOString() : null,
    queen: isActive(u.queen_until),
    ...decor(u, svipActive),
    roleFrame: ROLE_FRAMES[u.role] || null,
    ...prettyOf(u),
    family: u.family_id ? { badge: u.family_badge || '', role: u.family_role || 'member' } : null,
  };
}

export function privateUser(u) {
  return { ...publicUser(u), phone: u.phone || null, coins: Number(u.coins), diamonds: Number(u.diamonds), beans: Number(u.beans || 0), resellerType: u.reseller_type || null, resellerSuspended: !!u.reseller_suspended };
}

// Change a balance inside a transaction. Throws if it would go negative.
export async function changeBalance(trx, userId, currency, amount, type, ref = '') {
  const col = currency === 'coins' ? 'coins' : currency === 'beans' ? 'beans' : 'diamonds';
  const user = await trx('users').where({ id: userId }).first();
  if (!user) throw new HttpError(404, 'User not found');
  const next = Number(user[col]) + Number(amount);
  if (next < 0) throw new HttpError(400, currency === 'coins' ? 'Not enough coins' : 'Not enough diamonds');
  // guarded update so two parallel requests cannot both spend the same coins
  const updated = await trx('users')
    .where({ id: userId })
    .andWhere(col, '>=', amount < 0 ? -amount : 0)
    .update({ [col]: trx.raw(`${col} + ?`, [amount]) });
  if (!updated) throw new HttpError(400, 'Not enough balance');
  const after = await trx('users').where({ id: userId }).first(col);
  const next2 = Number(after[col]);
  await trx('wallet_txn').insert({
    user_id: userId,
    currency,
    type,
    amount,
    balance_after: next2,
    ref,
    created_ms: Date.now(),
  });
  return next2;
}

// Week key in Pakistan time (UTC+5), weeks start Monday.
export function weekRange(offsetWeeks = 0, tzHours = 5) {
  const now = new Date(Date.now() + tzHours * 3600e3);
  const day = (now.getUTCDay() + 6) % 7; // Monday = 0
  const start = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() - day - 7 * offsetWeeks);
  const startMs = start - tzHours * 3600e3;
  const endMs = startMs + 7 * 86400e3;
  const fmt = (ms) => new Date(ms + tzHours * 3600e3).toISOString().slice(0, 10);
  return { key: fmt(startMs), startMs, endMs, label: `${fmt(startMs)} ~ ${fmt(endMs - 1)}` };
}

export function today(tzHours = 5) {
  return new Date(Date.now() + tzHours * 3600e3).toISOString().slice(0, 10);
}
