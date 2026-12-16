import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, publicUser } from '../util.js';

const MAX_IMAGE_CHARS = 700_000; // ~500 KB jpeg as a data URL

const postBody = z.object({
  text: z.string().trim().max(500).default(''),
  image: z.string().startsWith('data:image/').max(MAX_IMAGE_CHARS).optional(),
});

/** Public: the picture of a moment (no login, so Image.network can load it). */
export function momentImageRoute(db) {
  const r = Router();
  r.get('/:id/image', wrap(async (req, res) => {
    const m = await db('moments').where({ id: Number(req.params.id) }).first();
    if (!m || !m.image) throw new HttpError(404, 'Picture not found');
    const match = /^data:(image\/[a-z+]+);base64,(.+)$/.exec(m.image);
    if (!match) throw new HttpError(404, 'Picture not found');
    res.set('Content-Type', match[1]);
    res.set('Cache-Control', 'public, max-age=604800, immutable');
    res.send(Buffer.from(match[2], 'base64'));
  }));
  return r;
}

export default function momentRoutes(db, rt) {
  const r = Router();

  const userCols = ['u.id as uid', 'u.sid', 'u.name', 'u.avatar', 'u.svip_level', 'u.svip_until', 'u.pretty_id', 'u.pretty_style', 'u.pretty_until', 'u.queen_until', 'u.wealth_exp', 'u.charm_exp', 'u.role', 'u.country', 'u.gender', 'u.frame_id', 'u.frame_until', 'u.family_id', 'u.family_role', 'u.family_badge'];
  const shape = (m, liked) => ({
    id: m.id,
    user: publicUser({ ...m, id: m.uid }),
    text: m.text,
    imageUrl: m.has_image ? `/moments/${m.id}/image` : null,
    likes: m.likes,
    comments: m.comments,
    liked,
    at: Number(m.created_ms),
  });

  async function feed(req, q) {
    const before = Number(req.query.before) || null;
    let query = db('moments as m').join('users as u', 'u.id', 'm.user_id').where('u.banned', false)
      .select('m.id', 'm.text', 'm.likes', 'm.comments', 'm.created_ms', db.raw('(m.image is not null) as has_image'), ...userCols)
      .orderBy('m.id', 'desc').limit(20);
    if (before) query = query.where('m.id', '<', before);
    query = q(query);
    const rows = await query;
    const liked = new Set((await db('moment_likes').where({ user_id: req.user.id }).whereIn('moment_id', rows.map((x) => x.id))).map((x) => x.moment_id));
    return rows.map((m) => shape({ ...m, has_image: !!m.has_image }, liked.has(m.id)));
  }

  r.get('/', wrap(async (req, res) => {
    const tab = String(req.query.tab || 'all');
    const sid = Number(req.query.sid) || null;
    const moments = await feed(req, (q) => {
      if (sid) return q.where('u.sid', sid);
      if (tab === 'following') return q.whereIn('m.user_id', db('follows').where({ follower_id: req.user.id }).select('followee_id'));
      return q;
    });
    res.json({ moments });
  }));

  r.post('/', wrap(async (req, res) => {
    const body = postBody.parse(req.body);
    if (!body.text && !body.image) throw new HttpError(400, 'Write something or add a picture');
    const recent = await db('moments').where({ user_id: req.user.id }).where('created_ms', '>', Date.now() - 30_000).first();
    if (recent) throw new HttpError(429, 'Please wait a little before posting again');
    const [row] = await db('moments').insert({ user_id: req.user.id, text: body.text, image: body.image || null, created_ms: Date.now() }).returning('id');
    res.json({ ok: true, id: typeof row === 'object' ? row.id : row });
  }));

  r.delete('/:id', wrap(async (req, res) => {
    const m = await db('moments').where({ id: Number(req.params.id) }).first();
    if (!m) throw new HttpError(404, 'Moment not found');
    if (m.user_id !== req.user.id && !['owner', 'official'].includes(req.user.role)) throw new HttpError(403, 'You can only delete your own moment');
    await db.transaction(async (trx) => {
      await trx('moment_likes').where({ moment_id: m.id }).del();
      await trx('moment_comments').where({ moment_id: m.id }).del();
      await trx('moments').where({ id: m.id }).del();
    });
    res.json({ ok: true });
  }));

  r.post('/:id/like', wrap(async (req, res) => {
    const m = await db('moments').where({ id: Number(req.params.id) }).first();
    if (!m) throw new HttpError(404, 'Moment not found');
    const out = await db.transaction(async (trx) => {
      const had = await trx('moment_likes').where({ moment_id: m.id, user_id: req.user.id }).first();
      if (had) {
        await trx('moment_likes').where({ moment_id: m.id, user_id: req.user.id }).del();
        await trx('moments').where({ id: m.id }).decrement('likes', 1);
      } else {
        await trx('moment_likes').insert({ moment_id: m.id, user_id: req.user.id });
        await trx('moments').where({ id: m.id }).increment('likes', 1);
      }
      const fresh = await trx('moments').where({ id: m.id }).first();
      return { liked: !had, likes: fresh.likes };
    });
    if (out.liked && m.user_id !== req.user.id) rt?.emitUser?.(m.user_id, 'moment:like', { momentId: m.id, from: publicUser(req.user) });
    res.json(out);
  }));

  r.get('/:id/comments', wrap(async (req, res) => {
    const rows = await db('moment_comments as c').join('users as u', 'u.id', 'c.user_id').where('c.moment_id', Number(req.params.id))
      .orderBy('c.id').limit(200).select('c.id', 'c.text', 'c.created_ms', ...userCols);
    res.json({ comments: rows.map((c) => ({ id: c.id, text: c.text, at: Number(c.created_ms), user: publicUser({ ...c, id: c.uid }) })) });
  }));

  r.post('/:id/comments', wrap(async (req, res) => {
    const body = z.object({ text: z.string().trim().min(1).max(300) }).parse(req.body);
    const m = await db('moments').where({ id: Number(req.params.id) }).first();
    if (!m) throw new HttpError(404, 'Moment not found');
    await db.transaction(async (trx) => {
      await trx('moment_comments').insert({ moment_id: m.id, user_id: req.user.id, text: body.text, created_ms: Date.now() });
      await trx('moments').where({ id: m.id }).increment('comments', 1);
    });
    if (m.user_id !== req.user.id) rt?.emitUser?.(m.user_id, 'moment:comment', { momentId: m.id, from: publicUser(req.user), text: body.text });
    res.json({ ok: true });
  }));

  return r;
}
