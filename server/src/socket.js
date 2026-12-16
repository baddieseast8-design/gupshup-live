import { Server } from 'socket.io';
import { verifyToken, publicUser } from './util.js';
import { loadSeats } from './routes/rooms.js';
import { stickerFor } from './routes/store.js';

export function createRealtime(httpServer, db) {
  const io = new Server(httpServer, { cors: { origin: '*' } });
  // roomId -> Map(userId -> socket count)
  const presence = new Map();

  const rt = {
    io,
    online: (roomId) => (presence.get(roomId) ? presence.get(roomId).size : 0),
    isInRoom: (userId, roomId) => !!(presence.get(roomId) && presence.get(roomId).has(userId)),
    emitRoom: (roomId, ev, data) => io.to(`r:${roomId}`).emit(ev, data),
    emitUser: (userId, ev, data) => io.to(`u:${userId}`).emit(ev, data),
    emitAll: (ev, data) => io.emit(ev, data),
    async micStart(userId, roomId) {
      await db('mic_sessions').where({ user_id: userId }).whereNull('end_ms').update({ end_ms: Date.now() });
      await db('mic_sessions').insert({ user_id: userId, room_id: roomId, start_ms: Date.now() });
    },
    async micStop(userId) {
      await db('mic_sessions').where({ user_id: userId }).whereNull('end_ms').update({ end_ms: Date.now() });
    },
    kick(userId, roomId, reason) {
      for (const s of io.sockets.sockets.values()) {
        if (s.data.userId === userId && s.data.rooms.has(roomId)) {
          s.emit('room:kicked', { reason });
          leaveRoom(s, roomId, true);
        }
      }
    },
    disconnectUser(userId) {
      for (const s of io.sockets.sockets.values()) if (s.data.userId === userId) s.disconnect(true);
    },
  };

  async function leaveRoom(socket, roomId, silent = false) {
    if (!socket.data.rooms.has(roomId)) return;
    socket.data.rooms.delete(roomId);
    socket.leave(`r:${roomId}`);
    const map = presence.get(roomId);
    if (!map) return;
    const uid = socket.data.userId;
    const left = (map.get(uid) || 1) - 1;
    if (left > 0) { map.set(uid, left); return; }
    map.delete(uid);
    if (!map.size) presence.delete(roomId);
    const n = await db('room_seats').where({ room_id: roomId, user_id: uid }).update({ user_id: null, muted: false });
    if (n) {
      await rt.micStop(uid);
      rt.emitRoom(roomId, 'seats', { seats: await loadSeats(db, roomId) });
    }
    if (!silent) rt.emitRoom(roomId, 'room:exit', { userId: uid });
    rt.emitRoom(roomId, 'room:online', { online: rt.online(roomId) });
  }

  io.use(async (socket, next) => {
    try {
      const { uid } = verifyToken(socket.handshake.auth && socket.handshake.auth.token);
      const user = await db('users').where({ id: uid }).first();
      if (!user || user.banned) return next(new Error('unauthorized'));
      socket.data.userId = uid;
      socket.data.rooms = new Set();
      socket.data.lastChat = 0;
      next();
    } catch {
      next(new Error('unauthorized'));
    }
  });

  io.on('connection', (socket) => {
    const uid = socket.data.userId;
    socket.join(`u:${uid}`);

    socket.on('room:join', async ({ ticket } = {}, ack = () => {}) => {
      try {
        const t = verifyToken(ticket);
        if (t.uid !== uid) throw new Error('bad ticket');
        const roomId = t.roomId;
        // one room at a time
        for (const other of [...socket.data.rooms]) if (other !== roomId) await leaveRoom(socket, other);
        if (!socket.data.rooms.has(roomId)) {
          socket.data.rooms.add(roomId);
          socket.join(`r:${roomId}`);
          if (!presence.has(roomId)) presence.set(roomId, new Map());
          const map = presence.get(roomId);
          const first = !map.has(uid);
          map.set(uid, (map.get(uid) || 0) + 1);
          if (first) {
            const user = await db('users').where({ id: uid }).first();
            socket.to(`r:${roomId}`).emit('room:enter', { user: publicUser(user) });
          }
          rt.emitRoom(roomId, 'room:online', { online: rt.online(roomId) });
        }
        ack({ ok: true, roomId, online: rt.online(roomId), seats: await loadSeats(db, roomId) });
      } catch (e) {
        console.warn(`room:join failed for user ${uid}: ${e.message}`);
        ack({ ok: false, error: 'Could not join the room' });
      }
    });

    socket.on('room:leave', async ({ roomId } = {}, ack = () => {}) => {
      await leaveRoom(socket, Number(roomId));
      ack({ ok: true });
    });

    socket.on('room:chat', async ({ roomId, text } = {}, ack = () => {}) => {
      roomId = Number(roomId);
      if (!socket.data.rooms.has(roomId)) return ack({ ok: false, error: 'You are not in the room' });
      const msg = String(text || '').trim().slice(0, 300);
      if (!msg) return ack({ ok: false });
      if (Date.now() - socket.data.lastChat < 800) return ack({ ok: false, error: 'Slow down a little' });
      const hush = await db('room_silences').where({ room_id: roomId, user_id: uid }).where('until_ms', '>', Date.now()).first();
      if (hush) return ack({ ok: false, error: `An admin muted you in chat. ${Math.ceil((Number(hush.until_ms) - Date.now()) / 60000)} min left` });
      socket.data.lastChat = Date.now();
      const user = await db('users').where({ id: uid }).first();
      rt.emitRoom(roomId, 'chat', { user: publicUser(user), text: msg, at: Date.now() });
      ack({ ok: true });
    });

    socket.on('room:dice', async ({ roomId } = {}, ack = () => {}) => {
      roomId = Number(roomId);
      if (!socket.data.rooms.has(roomId)) return ack({ ok: false });
      const room = await db('rooms').where({ id: roomId }).first();
      if (!room || !room.dice_on) return ack({ ok: false, error: 'Dice is turned off' });
      const user = await db('users').where({ id: uid }).first();
      rt.emitRoom(roomId, 'dice', { user: publicUser(user), value: 1 + Math.floor(Math.random() * 6) });
      ack({ ok: true });
    });

    socket.on('room:emoji', async ({ roomId, emoji } = {}, ack = () => {}) => {
      roomId = Number(roomId);
      if (!socket.data.rooms.has(roomId)) return ack({ ok: false });
      const room = await db('rooms').where({ id: roomId }).first();
      if (!room || !room.emojis_on) return ack({ ok: false, error: 'Emojis are turned off' });
      rt.emitRoom(roomId, 'emoji', { userId: uid, emoji: String(emoji || '').slice(0, 16) });
      ack({ ok: true });
    });

    socket.on('room:sticker', async ({ roomId, pack, index } = {}, ack = () => {}) => {
      roomId = Number(roomId);
      if (!socket.data.rooms.has(roomId)) return ack({ ok: false });
      if (Date.now() - (socket.data.lastSticker || 0) < 1500) return ack({ ok: false, error: 'Slow down a little' });
      const user = await db('users').where({ id: uid }).first();
      const st = stickerFor(user, String(pack || ''), index);
      if (!st) return ack({ ok: false, error: 'This sticker is not available at your SVIP level' });
      socket.data.lastSticker = Date.now();
      rt.emitRoom(roomId, 'sticker', { user: publicUser(user), ...st });
      ack({ ok: true });
    });

    socket.on('disconnect', async () => {
      for (const roomId of [...socket.data.rooms]) await leaveRoom(socket, roomId);
    });
  });

  return rt;
}
