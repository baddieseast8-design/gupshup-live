import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError } from '../util.js';
import { BUNDLES, FRAMES, RIDES } from '../config.js';

const offerBody = z.object({
  title: z.string().min(1).max(60),
  subtitle: z.string().max(90).default(''),
  badge: z.string().max(12).default(''),
  colors: z.string().regex(/^#[0-9A-Fa-f]{6},#[0-9A-Fa-f]{6}$/).default('#6D3FE0,#E5487D'),
  action: z.enum(['recharge', 'bundle', 'store', 'svip', 'family', 'tasks', 'none']).default('none'),
  image: z.string().max(300).nullable().optional(),
  target: z.string().max(60).default(''),
  sort: z.number().int().default(0),
  active: z.boolean().default(true),
});

const nameOf = (kind, id) => (kind === 'frame' ? FRAMES : RIDES).find((x) => x.id === id)?.name || id;

/** Home slider offers and Play Store bundles. Owner/official can edit offers. */
export default function offerRoutes(db) {
  const r = Router();
  const canEdit = (u) => u.role === 'owner' || u.role === 'official';

  r.get('/', wrap(async (req, res) => {
    const offers = await db('offers').where({ active: true }).orderBy('sort');
    const bought = new Set((await db('purchases').where({ user_id: req.user.id }).select('product_id')).map((p) => p.product_id));
    res.json({
      offers: offers.map((o) => ({ ...o, active: !!o.active, colors: o.colors.split(',') })),
      bundles: BUNDLES.filter((b) => !(b.oncePerUser && bought.has(b.productId))).map((b) => ({
        ...b,
        items: b.items.map((it) => ({ ...it, name: nameOf(it.kind, it.id) })),
      })),
    });
  }));

  r.get('/all', wrap(async (req, res) => {
    if (!canEdit(req.user)) throw new HttpError(403, 'Sirf owner/official');
    res.json({ offers: await db('offers').orderBy('sort') });
  }));
  r.post('/', wrap(async (req, res) => {
    if (!canEdit(req.user)) throw new HttpError(403, 'Sirf owner/official');
    const [id] = await db('offers').insert(offerBody.parse(req.body)).returning('id');
    res.json({ ok: true, id: typeof id === 'object' ? id.id : id });
  }));
  r.patch('/:id', wrap(async (req, res) => {
    if (!canEdit(req.user)) throw new HttpError(403, 'Sirf owner/official');
    const n = await db('offers').where({ id: Number(req.params.id) }).update(offerBody.partial().parse(req.body));
    if (!n) throw new HttpError(404, 'Offer nahi mila');
    res.json({ ok: true });
  }));
  r.delete('/:id', wrap(async (req, res) => {
    if (!canEdit(req.user)) throw new HttpError(403, 'Sirf owner/official');
    await db('offers').where({ id: Number(req.params.id) }).del();
    res.json({ ok: true });
  }));
  return r;
}
