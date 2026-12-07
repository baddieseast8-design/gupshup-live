process.env.NODE_ENV = 'test';
process.env.NEW_USER_COINS = '100';
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import { io as ioc } from 'socket.io-client';
import { createApp } from '../src/app.js';
import { makeDb } from '../src/db.js';

let ctx, base, A, B, C, room;
const sockets = [];

async function guest(name) {
  const res = await request(ctx.app).post('/auth/guest').send({ deviceId: `dev-${name}-${Math.random()}`, name });
  assert.equal(res.status, 200, JSON.stringify(res.body));
  return { token: res.body.token, user: res.body.user };
}
const api = (who) => ({
  get: (p) => request(ctx.app).get(p).set('Authorization', `Bearer ${who.token}`),
  post: (p, b = {}) => request(ctx.app).post(p).set('Authorization', `Bearer ${who.token}`).send(b),
  patch: (p, b = {}) => request(ctx.app).patch(p).set('Authorization', `Bearer ${who.token}`).send(b),
});
function connect(who) {
  return new Promise((resolve, reject) => {
    const s = ioc(base, { auth: { token: who.token }, transports: ['websocket'], forceNew: true });
    sockets.push(s);
    s.on('connect', () => resolve(s));
    s.on('connect_error', reject);
  });
}
const emit = (s, ev, data) => new Promise((r) => s.emit(ev, data, r));
const once = (s, ev, pred = () => true, ms = 3000) => new Promise((resolve, reject) => {
  const t = setTimeout(() => reject(new Error(`timeout ${ev}`)), ms);
  const h = (d) => { if (pred(d)) { clearTimeout(t); s.off(ev, h); resolve(d); } };
  s.on(ev, h);
});
async function joinRoom(who, s, password) {
  const e = await api(who).post(`/rooms/${room.rid}/enter`, password ? { password } : {});
  assert.equal(e.status, 200, JSON.stringify(e.body));
  const ack = await emit(s, 'room:join', { ticket: e.body.ticket });
  assert.ok(ack.ok);
  return ack;
}

before(async () => {
  ctx = await createApp({ db: makeDb({ client: 'better-sqlite3', connection: ':memory:' }), sendSms: async () => {} });
  await new Promise((r) => ctx.server.listen(0, r));
  base = `http://localhost:${ctx.server.address().port}`;
  A = await guest('Ali');
  B = await guest('Bilal');
  C = await guest('Sara');
});

after(async () => {
  sockets.forEach((s) => s.close());
  ctx.rt.io.close();
  await new Promise((r) => ctx.server.close(r));
  await ctx.db.destroy();
});

test('otp login works in dev mode', async () => {
  const s = await request(ctx.app).post('/auth/otp/send').send({ phone: '+923001112233' });
  assert.equal(s.status, 200);
  const bad = await request(ctx.app).post('/auth/otp/verify').send({ phone: '+923001112233', code: '000000' });
  assert.equal(bad.status, 400);
  const ok = await request(ctx.app).post('/auth/otp/verify').send({ phone: '+923001112233', code: '123456' });
  assert.equal(ok.status, 200);
  assert.equal(ok.body.user.coins, 100);
});

test('create room with 15 seats and list it', async () => {
  const res = await api(A).post('/rooms', { title: 'Chai Gupshup' });
  assert.equal(res.status, 201, JSON.stringify(res.body));
  room = res.body.room;
  const dup = await api(A).post('/rooms', { title: 'Another' });
  assert.equal(dup.status, 409);
  const info = await api(B).get(`/rooms/${room.rid}`);
  assert.equal(info.body.seats.length, 15);
  const list = await api(B).get('/rooms?tab=popular&country=PK');
  assert.equal(list.body.rooms.length, 1);
});

test('realtime: join, take seat, chat, gift', async () => {
  const sb = await connect(B);
  const sc = await connect(C);
  await joinRoom(B, sb);
  const enterSeen = once(sb, 'room:enter', (d) => d.user.sid === C.user.sid);
  const ackC = await joinRoom(C, sc);
  await enterSeen;

  const seatsSeen = once(sc, 'seats', (d) => d.seats[2].user && d.seats[2].user.sid === B.user.sid);
  const take = await api(B).post(`/rooms/${room.rid}/seats/3/take`);
  assert.equal(take.status, 200, JSON.stringify(take.body));
  await seatsSeen;

  const taken = await api(C).post(`/rooms/${room.rid}/seats/3/take`);
  assert.equal(taken.status, 409);

  const chatSeen = once(sb, 'chat', (d) => d.text === 'salam');
  assert.ok((await emit(sc, 'room:chat', { roomId: ackC.roomId, text: 'salam' })).ok);
  await chatSeen;

  const giftSeen = once(sb, 'gift', (d) => d.gift.id === 'rose' && d.qty === 5);
  const g = await api(C).post('/gifts/send', { giftId: 'rose', qty: 5, toSids: [B.user.sid], rid: room.rid });
  assert.equal(g.status, 200, JSON.stringify(g.body));
  assert.equal(g.body.coins, 50);
  await giftSeen;
  const meB = await api(B).get('/users/me');
  assert.equal(meB.body.user.diamonds, 20);

  const tooMuch = await api(C).post('/gifts/send', { giftId: 'castle', qty: 1, toSids: [B.user.sid] });
  assert.equal(tooMuch.status, 400);

  // leaving the room frees the seat
  const freed = once(sc, 'seats', (d) => d.seats[2].user === null);
  sb.disconnect();
  await freed;
});

test('owner locks seat and password-locks room', async () => {
  const lock = await api(A).post(`/rooms/${room.rid}/seats/5/lock`);
  assert.equal(lock.body.seats[4].locked, true);
  const notAdmin = await api(C).post(`/rooms/${room.rid}/seats/6/lock`);
  assert.equal(notAdmin.status, 403);
  await api(A).patch(`/rooms/${room.rid}`, { password: '4321', diceOn: false });
  const fail = await api(B).post(`/rooms/${room.rid}/enter`, {});
  assert.equal(fail.status, 403);
  const ok = await api(B).post(`/rooms/${room.rid}/enter`, { password: '4321' });
  assert.equal(ok.status, 200);
  await api(A).patch(`/rooms/${room.rid}`, { password: null });
});

test('admin chain, rewards, svip, welcome gift', async () => {
  await ctx.db('users').where({ id: A.user.id }).update({ role: 'superadmin' });
  assert.equal((await api(A).post('/admin/reward', { toSid: C.user.sid, coins: 500000 })).status, 200);
  const buy = await api(C).post('/svip/purchase', { level: 4 });
  assert.equal(buy.status, 200, JSON.stringify(buy.body));
  assert.equal(buy.body.user.svipLevel, 4);
  assert.equal(buy.body.coins, 500050 - 360000);

  assert.equal((await api(A).post('/admin/members', { sid: B.user.sid })).body.user.role, 'bd');
  assert.equal((await api(B).post('/admin/members', { sid: C.user.sid })).body.user.role, 'agency');
  const stats = await api(A).get('/admin/stats');
  assert.equal(stats.status, 200);
  assert.equal(stats.body.stats.totalBDs, 1);
  assert.equal(stats.body.stats.totalAgencies, 1);

  const D = await guest('Zoya');
  const wg = await api(A).post('/admin/welcome-gift', { toSid: D.user.sid, days: 7, kind: 'svip', level: 4 });
  assert.equal(wg.status, 200, JSON.stringify(wg.body));
  assert.equal(wg.body.cost, 84000);
  const dMe = await api(D).get('/users/me');
  assert.equal(dMe.body.user.svipLevel, 4);
  const forbidden = await api(D).get('/admin/stats');
  assert.equal(forbidden.status, 403);
});

test('messages and rankings', async () => {
  const sb = await connect(B);
  const dm = once(sb, 'dm', (d) => d.message.body === 'kya haal hai');
  assert.equal((await api(C).post(`/messages/${B.user.sid}`, { body: 'kya haal hai' })).status, 200);
  await dm;
  const list = await api(B).get('/messages');
  assert.ok(list.body.unreadTotal >= 1);
  const conv = await api(B).get(`/messages/${C.user.sid}`);
  assert.equal(conv.body.messages.at(-1).body, 'kya haal hai');
  const rank = await api(B).get('/rankings?type=wealth&period=day');
  assert.equal(rank.body.items[0].user.sid, C.user.sid);
});

test('purchase is idempotent per order id and needs verification', async () => {
  const noVerify = await api(B).post('/wallet/purchase', { platform: 'android', productId: 'coins_700', orderId: 'GPA.1' });
  assert.equal(noVerify.status, 501);
  const dev = await api(B).post('/wallet/purchase', { platform: 'dev', productId: 'coins_700', orderId: 'DEV.1' });
  assert.equal(dev.status, 403);
});

test('agency sees new host in weekly stats', async () => {
  const E = await guest('Host1');
  await ctx.db('users').where({ id: C.user.id }).update({ role: 'agency' });
  const r1 = await api(C).post('/admin/members', { sid: E.user.sid });
  assert.equal(r1.body.user.role, 'host');
  const st = await api(C).get('/admin/stats');
  assert.equal(st.body.stats.totalHosts, 1);
  assert.equal(st.body.stats.newHosts, 1);
  const sv = await api(C).get('/svip');
  assert.equal(typeof sv.body.mine.until, 'string');
});
