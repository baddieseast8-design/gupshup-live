import { Router } from 'express';
import { z } from 'zod';
import { wrap, HttpError, publicUser, weekRange } from '../util.js';

export function messageRoutes(db, rt) {
  const r = Router();

  // Conversation list: last message per peer, unread count, pinned first.
  r.get('/', wrap(async (req, res) => {
    const me = req.user.id;
    const rows = await db('messages')
      .where((b) => b.where('from_id', me).orWhere('to_id', me))
      .orderBy('id', 'desc')
      .limit(1000);
    const byPeer = new Map();
    for (const m of rows) {
      const peer = m.from_id === me ? m.to_id : m.from_id;
      if (!byPeer.has(peer)) byPeer.set(peer, { last: m, unread: 0 });
      if (m.to_id === me && !m.read) byPeer.get(peer).unread++;
    }
    const peers = await db('users').whereIn('id', [...byPeer.keys()]);
    const pins = new Set((await db('pinned_chats').where({ user_id: me })).map((p) => p.peer_id));
    const list = peers.map((u) => {
      const x = byPeer.get(u.id);
      return { peer: publicUser(u), last: { body: x.last.body, type: x.last.type, at: Number(x.last.created_ms) }, unread: x.unread, pinned: pins.has(u.id), system: x.last.type === 'system' && x.last.from_id === u.id && u.role === 'superadmin' };
    });
    list.sort((a, b) => (b.system - a.system) || (b.pinned - a.pinned) || (b.last.at - a.last.at));
    res.json({ conversations: list, unreadTotal: list.reduce((s, c) => s + c.unread, 0) });
  }));

  r.post('/read-all', wrap(async (req, res) => {
    await db('messages').where({ to_id: req.user.id, read: false }).update({ read: true });
    res.json({ ok: true });
  }));

  async function peerBySid(sid) {
    const u = await db('users').where({ sid: Number(sid) }).first();
    if (!u) throw new HttpError(404, 'User not found');
    return u;
  }

  r.get('/:sid', wrap(async (req, res) => {
    const peer = await peerBySid(req.params.sid);
    const me = req.user.id;
    const before = req.query.before ? Number(req.query.before) : null;
    let q = db('messages').where((b) => b.where({ from_id: me, to_id: peer.id }).orWhere({ from_id: peer.id, to_id: me }));
    if (before) q = q.where('id', '<', before);
    const rows = await q.orderBy('id', 'desc').limit(50);
    await db('messages').where({ from_id: peer.id, to_id: me, read: false }).update({ read: true });
    res.json({ peer: publicUser(peer), messages: rows.reverse().map((m) => ({ id: m.id, mine: m.from_id === me, type: m.type, body: m.body, at: Number(m.created_ms) })) });
  }));

  r.post('/:sid', wrap(async (req, res) => {
    const peer = await peerBySid(req.params.sid);
    if (peer.id === req.user.id) throw new HttpError(400, 'You cannot message yourself');
    const body = z.object({ body: z.string().trim().min(1).max(2000) }).parse(req.body);
    const created_ms = Date.now();
    const [row] = await db('messages').insert({ from_id: req.user.id, to_id: peer.id, type: 'text', body: body.body, created_ms }).returning('id');
    const id = typeof row === 'object' ? row.id : row;
    const msg = { id, type: 'text', body: body.body, at: created_ms };
    rt.emitUser(peer.id, 'dm', { from: publicUser(req.user), message: { ...msg, mine: false } });
    res.json({ message: { ...msg, mine: true } });
  }));

  r.post('/:sid/pin', wrap(async (req, res) => {
    const peer = await peerBySid(req.params.sid);
    await db('pinned_chats').insert({ user_id: req.user.id, peer_id: peer.id }).onConflict(['user_id', 'peer_id']).ignore();
    res.json({ ok: true });
  }));
  r.delete('/:sid/pin', wrap(async (req, res) => {
    const peer = await peerBySid(req.params.sid);
    await db('pinned_chats').where({ user_id: req.user.id, peer_id: peer.id }).del();
    res.json({ ok: true });
  }));

  return r;
}

export function rankingRoutes(db) {
  const r = Router();
  // type: wealth (top senders) | charm (top receivers) | room (top rooms); period: day | week
  r.get('/', wrap(async (req, res) => {
    const type = z.enum(['wealth', 'charm', 'room']).parse(req.query.type || 'wealth');
    const period = z.enum(['day', 'week']).parse(req.query.period || 'day');
    const since = period === 'week' ? weekRange(0).startMs : Date.now() - 86400e3;
    if (type === 'room') {
      const rows = await db('gift_txn as g').join('rooms as r', 'r.id', 'g.room_id')
        .where('g.created_ms', '>=', since).groupBy('r.id', 'r.rid', 'r.title')
        .select('r.rid', 'r.title').sum({ score: 'g.coins' }).orderBy('score', 'desc').limit(50);
      return res.json({ items: rows.map((x, i) => ({ rank: i + 1, rid: Number(x.rid), title: x.title, score: Number(x.score) })) });
    }
    const col = type === 'wealth' ? 'sender_id' : 'receiver_id';
    const rows = await db('gift_txn as g').join('users as u', 'u.id', `g.${col}`)
      .where('g.created_ms', '>=', since).groupBy('u.id')
      .select('u.id').sum({ score: 'g.coins' }).orderBy('score', 'desc').limit(50);
    const users = await db('users').whereIn('id', rows.map((x) => x.id));
    const map = new Map(users.map((u) => [u.id, u]));
    res.json({ items: rows.map((x, i) => ({ rank: i + 1, user: publicUser(map.get(x.id)), score: Number(x.score) })) });
  }));
  return r;
}
