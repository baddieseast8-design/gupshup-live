import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, publicUser, privateUser, isActive } from '../util.js';
import { expForLevel, levelFromExp, GIF_AVATAR_SVIP, SECRET_VISIT_SVIP } from '../config.js';

export const AVATAR_MAX_BYTES = 2 * 1024 * 1024;
const AVATAR_MAX_CHARS = Math.ceil((AVATAR_MAX_BYTES * 4) / 3) + 64;

/** Which picture format the bytes really are. */
export function sniffImage(b) {
  if (b.length < 12) return null;
  if (b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x38) return 'gif';
  if (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return 'png';
  if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'jpeg';
  if (b.toString('ascii', 0, 4) === 'RIFF' && b.toString('ascii', 8, 12) === 'WEBP') return 'webp';
  return null;
}

const svipOf = (u) => (u && isActive(u.svip_until) ? Number(u.svip_level) : 0);
const animatedMime = (m) => m === 'image/gif' || m === 'image/webp';

/** Public: a user's uploaded picture (no login, so Image.network can load it).
 *  Animated photos only move while the owner is SVIP6+; after that the still frame is shown. */
export function avatarRoute(db) {
  const r = Router();
  r.get('/:sid', wrap(async (req, res) => {
    const u = await db('users').where({ sid: Number(req.params.sid) }).first('id', 'svip_level', 'svip_until');
    const a = u && (await db('user_avatars').where({ user_id: u.id }).first());
    if (!a) throw new HttpError(404, 'Picture not found');
    let mime = a.mime;
    let data = a.data;
    if (animatedMime(mime) && svipOf(u) < GIF_AVATAR_SVIP && a.still_data) {
      mime = a.still_mime;
      data = a.still_data;
    }
    res.set('Content-Type', mime);
    // animated photos are re-checked hourly, so a lapsed SVIP stops moving soon
    res.set('Cache-Control', animatedMime(a.mime) ? 'public, max-age=3600' : 'public, max-age=604800, immutable');
    res.send(Buffer.from(data, 'base64'));
  }));
  return r;
}

export default function userRoutes(db) {
  const r = Router();

  async function counts(userId) {
    const [follow, fans, visitors, newVisitors] = await Promise.all([
      db('follows').where({ follower_id: userId }).count({ c: '*' }).first(),
      db('follows').where({ followee_id: userId }).count({ c: '*' }).first(),
      db('profile_visits').where({ user_id: userId }).count({ c: '*' }).first(),
      db('profile_visits').where({ user_id: userId, seen: false }).count({ c: '*' }).first(),
    ]);
    const friends = await db('follows as a')
      .join('follows as b', function () {
        this.on('a.followee_id', 'b.follower_id').andOn('a.follower_id', 'b.followee_id');
      })
      .where('a.follower_id', userId)
      .count({ c: '*' })
      .first();
    return {
      follow: Number(follow.c),
      fans: Number(fans.c),
      friends: Number(friends.c),
      visitors: Number(visitors.c),
      newVisitors: Number(newVisitors.c),
    };
  }

  r.get('/me', wrap(async (req, res) => {
    const u = req.user;
    const room = await db('rooms').where({ owner_id: u.id }).first('id', 'rid', 'title');
    res.json({
      user: privateUser(u),
      counts: await counts(u.id),
      levels: {
        wealth: { level: levelFromExp(u.wealth_exp), exp: Number(u.wealth_exp), next: expForLevel(levelFromExp(u.wealth_exp) + 1) },
        charm: { level: levelFromExp(u.charm_exp), exp: Number(u.charm_exp), next: expForLevel(levelFromExp(u.charm_exp) + 1) },
      },
      myRoom: room || null,
    });
  }));

  r.patch('/me', wrap(async (req, res) => {
    const body = z.object({
      name: z.string().trim().min(1).max(30).optional(),
      avatar: z.string().url().max(500).optional(),
      gender: z.enum(['male', 'female', '']).optional(),
      country: z.string().length(2).toUpperCase().optional(),
      bio: z.string().max(200).optional(),
    }).parse(req.body);
    await db('users').where({ id: req.user.id }).update(body);
    res.json({ user: privateUser(await db('users').where({ id: req.user.id }).first()) });
  }));

  // Profile picture from the phone. GIF and WebP keep their animation.
  r.post('/me/avatar', wrap(async (req, res) => {
    const body = z.object({
      image: z.string().max(AVATAR_MAX_CHARS, 'The picture must be under 2 MB'),
      still: z.string().max(1_000_000).optional(), // first frame of an animated photo
    }).parse(req.body);
    const m = /^data:(image\/(?:gif|png|jpeg|webp));base64,([A-Za-z0-9+/=]+)$/.exec(body.image);
    if (!m) throw new HttpError(400, 'Only JPG, PNG, GIF or WebP pictures');
    const buf = Buffer.from(m[2], 'base64');
    const kind = sniffImage(buf);
    if (!kind || `image/${kind}` !== m[1]) throw new HttpError(400, 'The picture is damaged');
    if (buf.length > AVATAR_MAX_BYTES) throw new HttpError(400, 'The picture must be under 2 MB');
    let still = { mime: null, data: null };
    if (animatedMime(m[1])) {
      if (svipOf(req.user) < GIF_AVATAR_SVIP) throw new HttpError(403, `Animated photos are an SVIP${GIF_AVATAR_SVIP}+ privilege`);
      const sm = /^data:(image\/(?:png|jpeg));base64,([A-Za-z0-9+/=]+)$/.exec(body.still || '');
      if (!sm || sniffImage(Buffer.from(sm[2], 'base64')) !== sm[1].slice(6)) throw new HttpError(400, 'A still copy of the animated photo is needed');
      still = { mime: sm[1], data: sm[2] };
    }
    const now = Date.now();
    const row = { user_id: req.user.id, mime: m[1], data: m[2], still_mime: still.mime, still_data: still.data, updated_ms: now };
    await db('user_avatars').insert(row).onConflict('user_id').merge(['mime', 'data', 'still_mime', 'still_data', 'updated_ms']);
    await db('users').where({ id: req.user.id }).update({ avatar: `/avatars/${req.user.sid}?v=${now}` });
    res.json({ user: privateUser(await db('users').where({ id: req.user.id }).first()), animated: kind === 'gif' || kind === 'webp' });
  }));

  r.delete('/me/avatar', wrap(async (req, res) => {
    await db('user_avatars').where({ user_id: req.user.id }).del();
    await db('users').where({ id: req.user.id }).update({ avatar: null });
    res.json({ user: privateUser(await db('users').where({ id: req.user.id }).first()) });
  }));

  r.post('/me/visitors/seen', wrap(async (req, res) => {
    await db('profile_visits').where({ user_id: req.user.id }).update({ seen: true });
    res.json({ ok: true });
  }));

  r.get('/me/visitors', wrap(async (req, res) => {
    const rows = await db('profile_visits as v').join('users as u', 'u.id', 'v.visitor_id')
      .where('v.user_id', req.user.id).orderBy('v.created_at', 'desc').limit(100).select('u.*');
    res.json({ visitors: rows.map(publicUser) });
  }));

  r.get('/search', wrap(async (req, res) => {
    const q = String(req.query.q || '').trim();
    if (!q) return res.json({ users: [] });
    const rows = await db('users')
      .where((b) => { if (/^\d+$/.test(q)) b.where('sid', Number(q)).orWhere('pretty_id', Number(q)); else b.where('name', 'like', `%${q}%`); })
      .limit(30);
    res.json({ users: rows.map(publicUser) });
  }));

  r.get('/:sid', wrap(async (req, res) => {
    // a special ID finds its owner too
    const n = Number(req.params.sid);
    const u = (await db('users').where({ sid: n }).first()) || (await db('users').where({ pretty_id: n }).first());
    if (!u) throw new HttpError(404, 'User not found');
    // SVIP7+ visit in secret: nothing is recorded in the other person's visitor list
    if (u.id !== req.user.id && svipOf(req.user) < SECRET_VISIT_SVIP) {
      await db('profile_visits')
        .insert({ visitor_id: req.user.id, user_id: u.id, seen: false, created_at: new Date() })
        .onConflict(['visitor_id', 'user_id']).merge({ seen: false, created_at: new Date() });
    }
    const following = await db('follows').where({ follower_id: req.user.id, followee_id: u.id }).first();
    res.json({ user: publicUser(u), counts: await counts(u.id), following: !!following });
  }));

  r.post('/:sid/follow', wrap(async (req, res) => {
    const u = await db('users').where({ sid: Number(req.params.sid) }).first();
    if (!u) throw new HttpError(404, 'User not found');
    if (u.id === req.user.id) throw new HttpError(400, 'You cannot follow yourself');
    await db('follows').insert({ follower_id: req.user.id, followee_id: u.id }).onConflict(['follower_id', 'followee_id']).ignore();
    res.json({ ok: true });
  }));

  r.delete('/:sid/follow', wrap(async (req, res) => {
    const u = await db('users').where({ sid: Number(req.params.sid) }).first();
    if (!u) throw new HttpError(404, 'User not found');
    await db('follows').where({ follower_id: req.user.id, followee_id: u.id }).del();
    res.json({ ok: true });
  }));

  r.post('/report', wrap(async (req, res) => {
    const body = z.object({
      targetType: z.enum(['user', 'room', 'message']),
      targetId: z.number().int(),
      reason: z.string().min(3).max(500),
    }).parse(req.body);
    await db('reports').insert({ reporter_id: req.user.id, target_type: body.targetType, target_id: body.targetId, reason: body.reason, created_ms: Date.now() });
    res.json({ ok: true });
  }));

  return r;
}
