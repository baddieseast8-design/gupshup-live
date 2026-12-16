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
  let db;
  if (process.env.TEST_PG_URL) {
    db = makeDb({ client: 'pg', connection: process.env.TEST_PG_URL });
    await db.raw('DROP SCHEMA public CASCADE; CREATE SCHEMA public;');
  } else {
    db = makeDb({ client: 'better-sqlite3', connection: ':memory:' });
  }
  ctx = await createApp({ db, sendSms: async () => {} });
  await new Promise((r) => ctx.server.listen(0, r));
  base = `http://localhost:${ctx.server.address().port}`;
  A = await guest('Ali');
  B = await guest('Bilal');
  C = await guest('Sara');
});

after(async () => {
  sockets.forEach((s) => s.close());
  await new Promise((r) => setTimeout(r, 500)); // let disconnect handlers finish their queries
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
  assert.equal(meB.body.user.diamonds, 15); // 50 coins -> 15 diamonds (10:3)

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
  const noVerify = await api(B).post('/wallet/purchase', { platform: 'android', productId: 'coins_700', orderId: 'GPA.1', purchaseToken: 'tok' });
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

test('earnings + reseller endpoints', async () => {
  // A is superadmin (set earlier). Make reseller R (private) and agency AG with host H.
  const R = await guest('Reseller');
  const AG = await guest('Agency2');
  const H = await guest('Host2');
  assert.equal((await api(A).post('/admin/members', { sid: AG.user.sid, role: 'agency' })).body.user.role, 'agency');
  assert.equal((await api(AG).post('/admin/members', { sid: H.user.sid })).body.user.role, 'host');

  const pol = await api(H).get('/earnings/policy');
  assert.equal(pol.body.host.levels.length, 17);

  // host receives 80,000 coins of gifts this week -> level 1
  await api(A).post('/admin/reward', { toSid: C.user.sid, coins: 100000 });
  const g = await api(C).post('/gifts/send', { giftId: 'castle', qty: 9, toSids: [H.user.sid] });
  assert.equal(g.status, 200, JSON.stringify(g.body));
  const hw = await api(H).get('/earnings/host');
  assert.equal(hw.body.level, 1);
  assert.equal(hw.body.coinsReceived, 89991);
  assert.equal(hw.body.agentUsd, 0.56);
  const ag = await api(AG).get('/earnings/agency');
  assert.equal(ag.status, 200, JSON.stringify(ag.body));
  assert.equal(ag.body.hosts.length, 1);

  // reseller policy
  const pub = await api(A).post('/reseller/grant', { sid: R.user.sid, type: 'public', bondUsd: 100 });
  assert.equal(pub.status, 400); // bond too small
  assert.equal((await api(A).post('/reseller/grant', { sid: R.user.sid, type: 'private' })).status, 200);
  const rc = await api(A).post('/reseller/recharge', { sid: R.user.sid, usd: 205, txRef: 'USDT-TX-1' });
  assert.equal(rc.body.coins, 205 * 13600 + 205 * 6700);
  assert.equal((await api(A).post('/reseller/recharge', { sid: R.user.sid, usd: 205, txRef: 'USDT-TX-1' })).status, 409);
  const rMe = await api(R).get('/users/me');
  assert.equal(rMe.body.user.svipLevel, 5);
  // private reseller cannot sell outside the team
  assert.equal((await api(R).post('/reseller/sell', { toSid: B.user.sid, usd: 1, coins: 19000 })).status, 403);
  await api(A).post('/reseller/grant', { sid: R.user.sid, type: 'public', bondUsd: 500 });
  const sale = await api(R).post('/reseller/sell', { toSid: B.user.sid, usd: 1, coins: 19000 });
  assert.equal(sale.status, 200, JSON.stringify(sale.body));
  assert.equal((await api(R).post('/reseller/sell', { toSid: B.user.sid, usd: 1, coins: 25000 })).status, 400);
  const under = await api(R).post('/reseller/sell', { toSid: B.user.sid, usd: 1, coins: 15000 });
  assert.equal(under.body.suspended, true);
  assert.equal((await api(R).post('/reseller/sell', { toSid: B.user.sid, usd: 1, coins: 19000 })).status, 403);
  // salary payout through reseller
  await api(A).post('/reseller/suspend', { sid: R.user.sid, suspended: false });
  const pay = await api(R).post('/reseller/pay-salary', { agencySid: AG.user.sid, usd: 20 });
  assert.equal(pay.status, 200, JSON.stringify(pay.body));
  assert.equal(pay.body.coins, 20 * 13600 + 20 * 6700);
  // settlement runs twice without duplicates
  const OW = await guest('Malik');
  await ctx.db('users').where({ id: OW.user.id }).update({ role: 'owner' });
  assert.equal((await api(A).post('/earnings/settle', { type: 'week', period: 'current' })).status, 403);
  const s1 = await api(OW).post('/earnings/settle', { type: 'week', period: 'current' });
  const s2 = await api(OW).post('/earnings/settle', { type: 'week', period: 'current' });
  assert.equal(s1.status, 200, JSON.stringify(s1.body));
  assert.equal(s2.body.created, 0);
  const mine = await api(H).get('/earnings/settlements');
  assert.equal(mine.body.settlements[0].kind, 'host');
});

test('store: buy frame + ride, equip, decor in profile, sticker rules', async () => {
  const { app, db } = ctx;
  const g = await request(app).post('/auth/guest').send({ deviceId: 'store-dev-1' });
  const tok = g.body.token;
  const auth = { Authorization: `Bearer ${tok}` };
  await db('users').where({ id: g.body.user.id }).update({ coins: 1000000 });
  const cat = await request(app).get('/store').set(auth);
  assert.equal(cat.status, 200);
  assert.ok(cat.body.frames.length >= 8 && cat.body.rides.length >= 8);
  assert.equal(cat.body.stickers.find((p) => p.id === 'shahi').unlocked, false);
  const buy = await request(app).post('/store/buy').set(auth).send({ kind: 'frame', itemId: 'galaxy', days: 7 });
  assert.equal(buy.status, 200, JSON.stringify(buy.body));
  assert.equal(buy.body.cost, 650000);
  assert.equal(buy.body.user.frame, 'galaxy');
  const poor = await request(app).post('/store/buy').set(auth).send({ kind: 'ride', itemId: 'jet', days: 30 });
  assert.equal(poor.status, 400);
  const ride = await request(app).post('/store/buy').set(auth).send({ kind: 'ride', itemId: 'rickshaw', days: 15 });
  assert.equal(ride.status, 200);
  assert.equal(ride.body.user.ride, 'rickshaw');
  const off = await request(app).post('/store/equip').set(auth).send({ kind: 'frame', itemId: null });
  assert.equal(off.body.user.frame, null);
  const notMine = await request(app).post('/store/equip').set(auth).send({ kind: 'frame', itemId: 'peacock' });
  assert.equal(notMine.status, 400);
  // SVIP gives a free ride
  await db('users').where({ id: g.body.user.id }).update({ ride_id: null, svip_level: 8, svip_until: new Date(Date.now() + 86400e3) });
  const me = await request(app).get('/users/me').set(auth);
  assert.equal(me.body.user.ride, 'dragon');
  const { stickerFor } = await import('../src/routes/store.js');
  assert.equal(stickerFor({ svip_level: 0, svip_until: null }, 'shahi', 0), null);
  assert.equal(stickerFor({ svip_level: 5, svip_until: new Date(Date.now() + 1e6) }, 'shahi', 0).emoji, 'crown');
});

test('offers slider + bundle purchase grants coins, items and svip once', async () => {
  const g = await request(ctx.app).post('/auth/guest').send({ deviceId: 'bundle-dev-1' });
  const auth = { Authorization: `Bearer ${g.body.token}` };
  const o = await request(ctx.app).get('/offers').set(auth);
  assert.equal(o.status, 200);
  assert.ok(o.body.offers.length >= 4 && Array.isArray(o.body.offers[0].colors));
  assert.ok(o.body.bundles.find((b) => b.productId === 'bundle_starter'));
  process.env.STORE_VERIFY_DISABLED = '1';
  const p = await request(ctx.app).post('/wallet/purchase').set(auth).send({ platform: 'ios', productId: 'bundle_royal_week', orderId: 'order-royal-1' });
  assert.equal(p.status, 200, JSON.stringify(p.body));
  assert.equal(p.body.user.frame, 'zari_crown');
  assert.equal(p.body.user.svipLevel, 3);
  assert.equal(p.body.user.coins, 100 + 150000);
  const again = await request(ctx.app).post('/wallet/purchase').set(auth).send({ platform: 'ios', productId: 'bundle_royal_week', orderId: 'order-royal-1' });
  assert.equal(again.status, 409);
  await request(ctx.app).post('/wallet/purchase').set(auth).send({ platform: 'ios', productId: 'bundle_starter', orderId: 'order-starter-1' });
  const twice = await request(ctx.app).post('/wallet/purchase').set(auth).send({ platform: 'ios', productId: 'bundle_starter', orderId: 'order-starter-2' });
  assert.equal(twice.status, 409);
  const o2 = await request(ctx.app).get('/offers').set(auth);
  assert.equal(o2.body.bundles.find((b) => b.productId === 'bundle_starter'), undefined);
  delete process.env.STORE_VERIFY_DISABLED;
  const nov = await request(ctx.app).post('/wallet/purchase').set(auth).send({ platform: 'android', productId: 'coins_700', orderId: 'x-123456', purchaseToken: 'tok' });
  assert.equal(nov.status, 501);
});

test('owner panel: officials, super admin teams, chat rules, manager -> bd chain', async () => {
  process.env.OWNER_LOGIN = 'owner01';
  process.env.OWNER_PASSWORD = 'secret-123';
  const { seedOwner } = await import('../src/routes/panel.js');
  await seedOwner(ctx.db);
  await seedOwner(ctx.db); // idempotent
  const bad = await request(ctx.app).post('/panel/api/login').send({ login: 'owner01', password: 'wrong-pass' });
  assert.equal(bad.status, 401);
  const lo = await request(ctx.app).post('/panel/api/login').send({ login: 'owner01', password: 'secret-123' });
  assert.equal(lo.status, 200, JSON.stringify(lo.body));
  const OWN = { token: lo.body.token };
  const off = await api(OWN).post('/panel/api/officials', { name: 'Official One', login: 'off01', password: 'offpass1' });
  assert.equal(off.status, 200, JSON.stringify(off.body));
  const ol = await request(ctx.app).post('/panel/api/login').send({ login: 'off01', password: 'offpass1' });
  const OFF = { token: ol.body.token };
  assert.equal((await api(OFF).get('/panel/api/officials')).status, 403);
  // app users cannot open the panel
  assert.equal((await api(C).get('/panel/api/dashboard')).status, 403);
  const S = await guest('Saima');
  const add = await api(OFF).post('/panel/api/superadmins', { sid: S.user.sid });
  assert.equal(add.status, 200, JSON.stringify(add.body));
  const list = await api(OFF).get('/panel/api/superadmins');
  assert.equal(list.body.superAdmins.length, 1);
  // official chats only with own super admin
  assert.equal((await api(OFF).post(`/panel/api/chats/${S.user.sid}`, { body: 'Salam' })).status, 200);
  assert.equal((await api(OFF).post(`/panel/api/chats/${C.user.sid}`, { body: 'Hi' })).status, 403);
  const inbox = await api(S).get(`/messages/${(await api(OFF).get('/panel/api/me')).body.user.sid}`);
  assert.ok(inbox.body.messages.some((m) => m.body === 'Salam'));
  // super admin -> manager -> bd, BD counts in SA team
  const M = await guest('Manager');
  const BD = await guest('Bdx');
  assert.equal((await api(S).post('/admin/members', { sid: M.user.sid, role: 'manager' })).status, 200);
  assert.equal((await api(M).post('/admin/members', { sid: BD.user.sid })).status, 200);
  const bdRow = await ctx.db('users').where({ id: BD.user.id }).first();
  assert.equal(bdRow.role, 'bd');
  const list2 = await api(OFF).get('/panel/api/superadmins');
  assert.equal(list2.body.superAdmins[0].bds, 1);
  assert.equal(list2.body.superAdmins[0].managers, 1);
  const mem = await api(S).get('/admin/members');
  assert.ok(mem.body.members.some((u) => u.role === 'manager'));
  const dash = await api(OWN).get('/panel/api/dashboard');
  assert.equal(dash.status, 200, JSON.stringify(dash.body));
  assert.ok(dash.body.roles.official >= 1);
  const bill = await api(OFF).get(`/panel/api/superadmins/${S.user.sid}/bill`);
  assert.equal(bill.status, 200, JSON.stringify(bill.body));
});

test('daily check-in and tasks', async () => {
  const U = await guest('Tasker');
  const s0 = await api(U).get('/tasks');
  assert.equal(s0.status, 200, JSON.stringify(s0.body));
  assert.equal(s0.body.checkin.doneToday, false);
  const c1 = await api(U).post('/tasks/checkin');
  assert.equal(c1.status, 200, JSON.stringify(c1.body));
  assert.equal(c1.body.coins, 500);
  assert.equal(c1.body.balance, 600);
  assert.equal((await api(U).post('/tasks/checkin')).status, 409);
  // not done yet
  assert.equal((await api(U).post('/tasks/moment_1/claim')).status, 400);
  assert.equal((await api(U).post('/moments', { text: 'Pehla moment!' })).status, 200);
  const cl = await api(U).post('/tasks/moment_1/claim');
  assert.equal(cl.status, 200, JSON.stringify(cl.body));
  assert.equal((await api(U).post('/tasks/moment_1/claim')).status, 409);
  const s1 = await api(U).get('/tasks');
  assert.equal(s1.body.checkin.streak, 1);
  assert.equal(s1.body.tasks.find((t) => t.id === 'moment_1').claimed, true);
});

test('moments: post with image, feed, like, comment, delete', async () => {
  const P = await guest('Poster');
  const V = await guest('Viewer');
  const png = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
  const p = await api(P).post('/moments', { text: 'Chai time', image: png });
  assert.equal(p.status, 200, JSON.stringify(p.body));
  assert.equal((await api(P).post('/moments', { text: 'jaldi' })).status, 429);
  assert.equal((await api(V).post('/moments', {})).status, 400);
  const feed = await api(V).get('/moments');
  const m = feed.body.moments.find((x) => x.id === p.body.id);
  assert.ok(m && m.imageUrl && m.user.sid === P.user.sid);
  const img = await request(ctx.app).get(m.imageUrl);
  assert.equal(img.status, 200);
  assert.equal(img.headers['content-type'], 'image/png');
  const lk = await api(V).post(`/moments/${m.id}/like`);
  assert.deepEqual(lk.body, { liked: true, likes: 1 });
  const un = await api(V).post(`/moments/${m.id}/like`);
  assert.deepEqual(un.body, { liked: false, likes: 0 });
  assert.equal((await api(V).post(`/moments/${m.id}/comments`, { text: 'Wah!' })).status, 200);
  const cm = await api(P).get(`/moments/${m.id}/comments`);
  assert.equal(cm.body.comments[0].text, 'Wah!');
  const mine = await api(V).get(`/moments?sid=${P.user.sid}`);
  assert.ok(mine.body.moments.every((x) => x.user.sid === P.user.sid));
  assert.equal((await request(ctx.app).delete(`/moments/${m.id}`).set('Authorization', `Bearer ${V.token}`)).status, 403);
  assert.equal((await request(ctx.app).delete(`/moments/${m.id}`).set('Authorization', `Bearer ${P.token}`)).status, 200);
});

test('families: create, join, badge on profile, kick, leave hands over', async () => {
  const L = await guest('Leader');
  const M = await guest('Member');
  assert.equal((await api(L).post('/families', { name: 'Shaheen', badge: 'SHN' })).status, 400); // not enough gold
  await ctx.db('users').where({ id: L.user.id }).update({ coins: 60000 });
  const f = await api(L).post('/families', { name: 'Shaheen', badge: 'SHN', slogan: 'Oonchi parwaz' });
  assert.equal(f.status, 200, JSON.stringify(f.body));
  assert.equal((await api(M).post('/families', { name: 'shaheen', badge: 'X' })).status, 409);
  assert.equal((await api(M).post(`/families/${f.body.fid}/join`)).status, 200);
  const me = await api(M).get('/users/me');
  assert.deepEqual(me.body.user.family, { badge: 'SHN', role: 'member' });
  const info = await api(M).get(`/families/${f.body.fid}`);
  assert.equal(info.body.family.members, 2);
  assert.equal(info.body.members[0].family.role, 'leader');
  assert.equal((await api(M).post(`/families/members/${L.user.sid}`, { action: 'kick' })).status, 403);
  assert.equal((await api(L).post(`/families/members/${M.user.sid}`, { action: 'elder' })).status, 200);
  const list = await api(M).get('/families');
  assert.ok(list.body.families.some((x) => x.fid === f.body.fid));
  // leader leaves -> elder becomes leader
  assert.equal((await api(L).post('/families/leave')).status, 200);
  const mine = await api(M).get('/families/mine');
  assert.equal(mine.body.myRole, 'leader');
  assert.equal(mine.body.family.members, 1);
});

test('room PK: gifts to red/blue seats score for their team', async () => {
  const O = await guest('PkOwner');
  const R1 = await guest('RedSeat');
  const B1 = await guest('BlueSeat');
  const F = await guest('Fan');
  await ctx.db('users').where({ id: F.user.id }).update({ coins: 100000 });
  const rm = (await api(O).post('/rooms', { title: 'PK Mehfil' })).body.room;
  for (const [who, seat] of [[R1, 2], [B1, 9]]) {
    const s = await connect(who);
    const e = await api(who).post(`/rooms/${rm.rid}/enter`);
    assert.ok((await emit(s, 'room:join', { ticket: e.body.ticket })).ok);
    const t = await api(who).post(`/rooms/${rm.rid}/seats/${seat}/take`);
    assert.equal(t.status, 200, JSON.stringify(t.body));
  }
  assert.equal((await api(F).post(`/rooms/${rm.rid}/pk`, { minutes: 3 })).status, 403);
  assert.equal((await api(O).post(`/rooms/${rm.rid}/pk`, { minutes: 7 })).status, 400);
  const st = await api(O).post(`/rooms/${rm.rid}/pk`, { minutes: 3 });
  assert.equal(st.status, 200, JSON.stringify(st.body));
  assert.equal(st.body.pk.running, true);
  const gifts = (await api(F).get('/gifts')).body.gifts;
  const g = gifts.find((x) => x.type !== 'lucky');
  assert.equal((await api(F).post('/gifts/send', { giftId: g.id, qty: 2, toSids: [R1.user.sid], rid: rm.rid })).status, 200);
  assert.equal((await api(F).post('/gifts/send', { giftId: g.id, qty: 1, toSids: [B1.user.sid], rid: rm.rid })).status, 200);
  const now = await api(F).get(`/rooms/${rm.rid}/pk`);
  assert.equal(now.body.pk.red, g.price * 2);
  assert.equal(now.body.pk.blue, g.price);
  assert.equal(now.body.pk.topRed[0].user.sid, F.user.sid);
  const end = await api(O).post(`/rooms/${rm.rid}/pk/stop`);
  assert.equal(end.body.pk.winner, 'red');
  assert.equal(end.body.pk.running, false);
});

test('profile picture: animated gif upload, public url, role and room frames', async () => {
  const H = await guest('GifHost');
  const gif = 'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
  const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
  // still photos are for everyone, animated ones need SVIP6+
  const still = await api(H).post('/users/me/avatar', { image: `data:image/png;base64,${png}` });
  assert.equal(still.status, 200, JSON.stringify(still.body));
  assert.equal(still.body.animated, false);
  const denied = await api(H).post('/users/me/avatar', { image: `data:image/gif;base64,${gif}`, still: `data:image/png;base64,${png}` });
  assert.equal(denied.status, 403);
  await ctx.db('users').where({ id: H.user.id }).update({ svip_level: 6, svip_until: new Date(Date.now() + 86400000) });
  assert.equal((await api(H).post('/users/me/avatar', { image: `data:image/gif;base64,${gif}` })).status, 400); // still copy missing
  const up = await api(H).post('/users/me/avatar', { image: `data:image/gif;base64,${gif}`, still: `data:image/png;base64,${png}` });
  assert.equal(up.status, 200, JSON.stringify(up.body));
  assert.match(up.body.user.avatar, /^\/avatars\/\d+\?v=\d+$/);
  assert.equal(up.body.animated, true);
  const pic = await request(ctx.app).get(up.body.user.avatar).buffer(true).parse((res, cb) => {
    const chunks = [];
    res.on('data', (c) => chunks.push(c));
    res.on('end', () => cb(null, Buffer.concat(chunks)));
  });
  assert.equal(pic.status, 200);
  assert.equal(pic.headers['content-type'], 'image/gif');
  assert.equal(pic.body.toString('ascii', 0, 4), 'GIF8');
  // once SVIP runs out the still frame is served instead
  await ctx.db('users').where({ id: H.user.id }).update({ svip_until: new Date(Date.now() - 1000) });
  const lapsed = await request(ctx.app).get(up.body.user.avatar);
  assert.equal(lapsed.headers['content-type'], 'image/png');
  // the label has to match the bytes, and junk is refused
  assert.equal((await api(H).post('/users/me/avatar', { image: `data:image/png;base64,${gif}` })).status, 400);
  assert.equal((await api(H).post('/users/me/avatar', { image: 'data:image/gif;base64,aGVsbG8gd29ybGQgaGVsbG8=' })).status, 400);
  assert.equal((await api(H).post('/users/me/avatar', { image: `data:image/gif;base64,${'A'.repeat(2_900_000)}` })).status, 400);

  // job frames
  assert.equal((await api(H).get('/users/me')).body.user.roleFrame, null);
  await ctx.db('users').where({ id: H.user.id }).update({ role: 'host' });
  assert.equal((await api(H).get('/users/me')).body.user.roleFrame, 'role_host');

  // room owner and supervisor frames on seats
  const O = await guest('FrameOwner');
  const K = await guest('FrameAdmin');
  const rm = (await api(O).post('/rooms', { title: 'Frame room' })).body.room;
  assert.equal((await api(O).post(`/rooms/${rm.rid}/admins`, { sid: K.user.sid })).status, 200);
  for (const [who, seat] of [[O, 1], [K, 2], [H, 3]]) {
    const s = await connect(who);
    const e = await api(who).post(`/rooms/${rm.rid}/enter`);
    assert.ok((await emit(s, 'room:join', { ticket: e.body.ticket })).ok);
    assert.equal((await api(who).post(`/rooms/${rm.rid}/seats/${seat}/take`)).status, 200);
  }
  const seats = (await api(H).get(`/rooms/${rm.rid}`)).body.seats;
  assert.equal(seats[0].user.roomRole, 'owner');
  assert.equal(seats[1].user.roomRole, 'admin');
  assert.equal(seats[2].user.roomRole, null);
  assert.equal(seats[2].user.roleFrame, 'role_host');

  // animated frames are in the shop
  const cat = await api(H).get('/store');
  assert.ok(cat.body.frames.find((f) => f.id === 'f_azdaha' && f.animated));
  await ctx.db('users').where({ id: H.user.id }).update({ coins: 500000 });
  const buy = await api(H).post('/store/buy', { kind: 'frame', itemId: 'f_gulab', days: 7 });
  assert.equal(buy.status, 200, JSON.stringify(buy.body));
  assert.equal(buy.body.user.frame, 'f_gulab');

  const del = await request(ctx.app).delete('/users/me/avatar').set('Authorization', `Bearer ${H.token}`);
  assert.equal(del.body.user.avatar, null);
  assert.equal((await request(ctx.app).get(up.body.user.avatar)).status, 404);
});

test('old Roman Urdu slider offers are renamed to English on start', async () => {
  const { migrate } = await import('../src/db.js');
  await ctx.db('offers').insert({ title: 'Rozana inaam', subtitle: '7ve din 5,000 gold', badge: '', colors: '#000000,#ffffff', action: 'tasks', target: '', sort: 99, active: true });
  await migrate(ctx.db);
  assert.equal(await ctx.db('offers').where({ title: 'Rozana inaam' }).first(), undefined);
  const row = await ctx.db('offers').where({ sort: 99 }).first();
  assert.equal(row.title, 'Daily rewards');
  assert.equal(row.subtitle, '5,000 gold on day 7');
});

test('SVIP7+ visit profiles in secret', async () => {
  const V = await guest('Visitor7');
  const T = await guest('Target');
  await api(V).get(`/users/${T.user.sid}`);
  assert.equal((await api(T).get('/users/me/visitors')).body.visitors.length, 1);
  const S = await guest('Secret7');
  await ctx.db('users').where({ id: S.user.id }).update({ svip_level: 7, svip_until: new Date(Date.now() + 86400000) });
  await api(S).get(`/users/${T.user.sid}`);
  const v = (await api(T).get('/users/me/visitors')).body.visitors;
  assert.equal(v.length, 1);
  assert.equal(v[0].sid, V.user.sid);
  const cat = await api(S).get('/store');
  assert.ok(cat.body.privileges.find((p) => p.key === 'gif_avatar' && p.from === 6));
  assert.ok(cat.body.privileges.find((p) => p.key === 'secret_visits' && p.from === 7));
});

test('owner control: coins, SVIP, reseller, settings, broadcast bar, banners, ban kicks', async () => {
  process.env.OWNER_LOGIN = 'owner01';
  process.env.OWNER_PASSWORD = 'secret-123';
  const { seedOwner } = await import('../src/routes/panel.js');
  await seedOwner(ctx.db);
  const lo = await request(ctx.app).post('/panel/api/login').send({ login: 'owner01', password: 'secret-123' });
  const OWN = { token: lo.body.token };
  const U = await guest('Lucky');
  const c0 = (await api(U).get('/users/me')).body.user.coins;
  const give = await api(OWN).post(`/panel/api/users/${U.user.sid}/coins`, { amount: 25000, note: 'event' });
  assert.equal(give.status, 200, JSON.stringify(give.body));
  assert.equal(give.body.user.coins, c0 + 25000);
  assert.equal((await api(OWN).post(`/panel/api/users/${U.user.sid}/coins`, { amount: -5000 })).body.user.coins, c0 + 20000);
  const sv = await api(OWN).post(`/panel/api/users/${U.user.sid}/svip`, { level: 6, days: 30 });
  assert.equal(sv.body.user.svipLevel, 6);
  const rs = await api(OWN).post(`/panel/api/users/${U.user.sid}/reseller`, { type: 'private' });
  assert.equal(rs.body.user.resellerType, 'private');
  assert.equal((await api(OWN).post(`/panel/api/users/${U.user.sid}/reseller`, { type: 'none' })).body.user.resellerType, null);
  // non-owner cannot
  assert.equal((await api(U).post(`/panel/api/users/${U.user.sid}/coins`, { amount: 5 })).status, 403);

  // lucky gifts switch
  assert.ok(!(await api(U).get('/gifts')).body.gifts.find((g) => g.type === 'lucky'));
  const st = await api(OWN).patch('/panel/api/settings', { luckyGifts: true, giftBroadcastMin: 50 });
  assert.equal(st.body.settings.luckyGifts, true);
  assert.ok((await api(U).get('/gifts')).body.gifts.find((g) => g.type === 'lucky'));

  // announcement bar reaches every connected user
  const sU = await connect(U);
  const W = await guest('Watcher');
  const sW = await connect(W);
  const notice = once(sW, 'broadcast', (d) => d.kind === 'notice');
  assert.equal((await api(OWN).post('/panel/api/broadcast', { text: 'Big event tonight at 9' })).status, 200);
  assert.equal((await notice).text, 'Big event tonight at 9');
  const big = once(sW, 'broadcast', (d) => d.kind === 'gift');
  assert.equal((await api(U).post('/gifts/send', { giftId: 'heart', qty: 2, toSids: [W.user.sid] })).status, 200);
  const b = await big;
  assert.equal(b.from.sid, U.user.sid);
  assert.equal(b.coins, 100);
  await api(OWN).patch('/panel/api/settings', { luckyGifts: false, giftBroadcastMin: 9999 });
  sU.disconnect();

  // banner upload
  const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
  const up = await api(OWN).post('/panel/api/banners', { image: `data:image/png;base64,${png}` });
  assert.equal(up.status, 200, JSON.stringify(up.body));
  const img = await request(ctx.app).get(up.body.url);
  assert.equal(img.headers['content-type'], 'image/png');
  const off = await api(OWN).post('/offers', { title: 'Eid event', subtitle: 'Double gold', badge: 'Eid', colors: '#000000,#ffffff', action: 'recharge', target: '', sort: 50, image: up.body.url });
  assert.equal(off.status, 200, JSON.stringify(off.body));

  // ban disconnects the user straight away
  const gone = new Promise((r) => sW.on('disconnect', r));
  assert.equal((await api(OWN).post(`/panel/api/users/${W.user.sid}/ban`, { banned: true })).status, 200);
  await gone;
  assert.equal((await api(W).get('/users/me')).status, 403);
  await api(OWN).post(`/panel/api/users/${W.user.sid}/ban`, { banned: false });
});

test('lucky bags: drop, countdown, random grabs add up, no double grab, refund', async () => {
  const { nextShare, refundExpiredBags } = await import('../src/routes/bags.js');
  // the split always leaves a coin for everyone and spends it all
  for (let i = 0; i < 50; i++) {
    let coins = 1000; let parts = 10; let sum = 0;
    while (parts > 0) { const s = nextShare(coins, parts); assert.ok(s >= 1); coins -= s; parts -= 1; sum += s; }
    assert.equal(sum, 1000);
  }
  const D = await guest('Dropper');
  await ctx.db('users').where({ id: D.user.id }).update({ coins: 200000 });
  const rm = (await api(D).post('/rooms', { title: 'Bag room' })).body.room;
  const people = [D];
  for (let i = 0; i < 5; i++) people.push(await guest(`Grab${i}`));
  const socks = [];
  for (const who of people) {
    const s = await connect(who);
    socks.push(s);
    const e = await api(who).post(`/rooms/${rm.rid}/enter`);
    assert.ok((await emit(s, 'room:join', { ticket: e.body.ticket })).ok);
  }
  assert.equal((await api(D).post(`/rooms/${rm.rid}/bags`, { coins: 1234, parts: 5 })).status, 400);
  const newBag = once(socks[1], 'bag:new');
  const drop = await api(D).post(`/rooms/${rm.rid}/bags`, { coins: 1000, parts: 5 });
  assert.equal(drop.status, 200, JSON.stringify(drop.body));
  assert.equal(drop.body.coins, 200000 - 1000);
  const bag = (await newBag).bag;
  assert.equal(bag.coins, 1000);
  assert.equal((await api(people[1]).post(`/rooms/${rm.rid}/bags/${bag.id}/grab`)).status, 400); // countdown
  await ctx.db('lucky_bags').where({ id: bag.id }).update({ opens_ms: Date.now() - 1 });
  assert.equal((await api(D).post(`/rooms/${rm.rid}/bags/${bag.id}/grab`)).status, 400); // own bag
  let sum = 0;
  for (const who of people.slice(1)) {
    const g = await api(who).post(`/rooms/${rm.rid}/bags/${bag.id}/grab`);
    assert.equal(g.status, 200, JSON.stringify(g.body));
    sum += g.body.coins;
  }
  assert.equal(sum, 1000);
  assert.equal((await api(people[1]).post(`/rooms/${rm.rid}/bags/${bag.id}/grab`)).status, 400);
  // leftover goes back when the bag expires
  const b2 = (await api(D).post(`/rooms/${rm.rid}/bags`, { coins: 5000, parts: 10 })).body.bag;
  await ctx.db('lucky_bags').where({ id: b2.id }).update({ opens_ms: Date.now() - 1 });
  const g1 = (await api(people[2]).post(`/rooms/${rm.rid}/bags/${b2.id}/grab`)).body.coins;
  const before = Number((await ctx.db('users').where({ id: D.user.id }).first()).coins);
  await ctx.db('lucky_bags').where({ id: b2.id }).update({ expires_ms: Date.now() - 1 });
  await refundExpiredBags(ctx.db, null);
  await refundExpiredBags(ctx.db, null); // only once
  const after = Number((await ctx.db('users').where({ id: D.user.id }).first()).coins);
  assert.equal(after - before, 5000 - g1);
  const list = await api(people[3]).get(`/rooms/${rm.rid}/bags`);
  assert.equal(list.body.bags.length, 0);
});
