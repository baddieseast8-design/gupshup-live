import { Router } from 'express';
import { z } from 'zod';
import rateLimit from 'express-rate-limit';
import { env } from '../config.js';
import { wrap, HttpError, signToken, uniqueNumber, privateUser, changeBalance } from '../util.js';

const phoneSchema = z.string().regex(/^\+?[0-9]{10,15}$/, 'Phone number ghalat hai');

async function createUser(db, fields) {
  return db.transaction(async (trx) => {
    const sid = await uniqueNumber(trx, 'users', 'sid', 8);
    const [row] = await trx('users')
      .insert({ ...fields, sid, name: (fields.name || '').trim().slice(0, 30) || `User${String(sid).slice(-4)}`, coins: 0 })
      .returning('id');
    const id = typeof row === 'object' ? row.id : row;
    if (env.newUserCoins > 0) await changeBalance(trx, id, 'coins', env.newUserCoins, 'reward', 'signup');
    return trx('users').where({ id }).first();
  });
}

export default function authRoutes(db, { sendSms }) {
  const r = Router();
  const limiter = rateLimit({ windowMs: 60_000, limit: process.env.NODE_ENV === 'test' ? 1000 : 5, standardHeaders: true, legacyHeaders: false });

  r.post('/otp/send', limiter, wrap(async (req, res) => {
    const phone = phoneSchema.parse(req.body.phone);
    const code = env.smsProvider ? String(Math.floor(100000 + Math.random() * 900000)) : env.devOtp;
    await db('otp_codes')
      .insert({ phone, code, expires_at: Date.now() + 5 * 60_000, tries: 0 })
      .onConflict('phone')
      .merge();
    if (env.smsProvider) await sendSms(phone, `Gupshup Live code: ${code}`);
    res.json({ ok: true, devMode: !env.smsProvider });
  }));

  r.post('/otp/verify', wrap(async (req, res) => {
    const phone = phoneSchema.parse(req.body.phone);
    const code = z.string().length(6).parse(String(req.body.code || ''));
    const row = await db('otp_codes').where({ phone }).first();
    if (!row || Number(row.expires_at) < Date.now()) throw new HttpError(400, 'Code expire ho gaya, dobara mangwayein');
    if (row.tries >= 5) throw new HttpError(429, 'Bohat ghalat koshishein, dobara code mangwayein');
    if (row.code !== code) {
      await db('otp_codes').where({ phone }).increment('tries', 1);
      throw new HttpError(400, 'Code ghalat hai');
    }
    await db('otp_codes').where({ phone }).del();
    let user = await db('users').where({ phone }).first();
    const isNew = !user;
    if (!user) user = await createUser(db, { phone, name: req.body.name });
    if (user.banned) throw new HttpError(403, 'Account band hai');
    res.json({ token: signToken(user), user: privateUser(user), isNew });
  }));

  // Guest login by device id (useful for testing; can be disabled in production).
  r.post('/guest', limiter, wrap(async (req, res) => {
    const deviceId = z.string().min(6).max(128).parse(req.body.deviceId);
    let user = await db('users').where({ device_id: deviceId }).first();
    const isNew = !user;
    if (!user) user = await createUser(db, { device_id: deviceId, name: req.body.name });
    if (user.banned) throw new HttpError(403, 'Account band hai');
    res.json({ token: signToken(user), user: privateUser(user), isNew });
  }));

  return r;
}
