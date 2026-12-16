import http from 'node:http';
import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import { ZodError } from 'zod';
import { makeDb, migrate } from './db.js';
import { createRealtime } from './socket.js';
import { authRequired, HttpError } from './util.js';
import authRoutes from './routes/auth.js';
import userRoutes from './routes/users.js';
import roomRoutes from './routes/rooms.js';
import { giftRoutes, walletRoutes, svipRoutes } from './routes/wallet.js';
import { messageRoutes, rankingRoutes } from './routes/social.js';
import adminRoutes from './routes/admin.js';
import earningsRoutes from './routes/earnings.js';
import resellerRoutes from './routes/reseller.js';
import storeRoutes from './routes/store.js';
import offerRoutes from './routes/offers.js';
import taskRoutes from './routes/tasks.js';
import momentRoutes, { momentImageRoute } from './routes/moments.js';
import { avatarRoute } from './routes/users.js';
import bagRoutes, { refundExpiredBags } from './routes/bags.js';
import { bannerRoute } from './routes/panel.js';
import { resetSettingsCache } from './settings.js';
import familyRoutes from './routes/family.js';
import pkRoutes, { makePk } from './routes/pk.js';
import { roomFunRoutes, coverRoute } from './routes/roomfun.js';
import panelRoutes, { seedOwner } from './routes/panel.js';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

async function defaultSendSms(phone, text) {
  // Wire a real SMS provider here (Twilio, Jazz/Zong bulk SMS, etc.).
  console.log(`[sms] ${phone}: ${text}`);
}

export async function createApp({ db = makeDb(), sendSms = defaultSendSms } = {}) {
  await migrate(db);
  await seedOwner(db);
  resetSettingsCache();
  const app = express();
  // Railway sits in front of us: trust its X-Forwarded-For so rate limits see the real phone
  app.set('trust proxy', 1);
  const server = http.createServer(app);
  const rt = createRealtime(server, db);
  rt.pk = makePk(rt);

  app.use(helmet());
  app.use(cors());
  // profile pictures (animated GIFs) need a bigger body than everything else
  const bigJson = express.json({ limit: '4mb' });
  const json = express.json({ limit: '1mb' });
  app.use((req, res, next) => (req.path === '/users/me/avatar' || req.path === '/panel/api/banners' || /^\/rooms\/\d+\/cover$/.test(req.path) ? bigJson : json)(req, res, next));

  app.get('/health', (_req, res) => res.json({ ok: true }));
  app.use('/auth', authRoutes(db, { sendSms }));

  const auth = authRequired(db);
  app.use('/users', auth, userRoutes(db));
  app.use('/rooms', auth, roomFunRoutes(db, rt));
  app.use('/rooms', auth, roomRoutes(db, rt));
  app.use('/rooms', auth, pkRoutes(db, rt));
  app.use('/rooms', auth, bagRoutes(db, rt));
  app.use('/gifts', auth, giftRoutes(db, rt));
  app.use('/wallet', auth, walletRoutes(db));
  app.use('/svip', auth, svipRoutes(db, rt));
  app.use('/messages', auth, messageRoutes(db, rt));
  app.use('/rankings', auth, rankingRoutes(db));
  app.use('/admin', auth, adminRoutes(db, rt));
  app.use('/earnings', auth, earningsRoutes(db));
  app.use('/reseller', auth, resellerRoutes(db));
  app.use('/store', auth, storeRoutes(db, rt));
  app.use('/offers', auth, offerRoutes(db));
  app.use('/tasks', auth, taskRoutes(db));
  app.use('/moments', momentImageRoute(db));
  app.use('/avatars', avatarRoute(db));
  app.use('/banners', bannerRoute(db));
  app.use('/covers', coverRoute(db));
  app.use('/moments', auth, momentRoutes(db, rt));
  app.use('/families', auth, familyRoutes(db, rt));
  app.use('/panel/api', panelRoutes(db, rt));
  app.get('/', (_req, res) => res.redirect('/panel/'));
  app.use('/panel', express.static(path.join(path.dirname(fileURLToPath(import.meta.url)), 'panel')));

  app.use((_req, _res, next) => next(new HttpError(404, 'Not found')));
  // eslint-disable-next-line no-unused-vars
  app.use((err, _req, res, _next) => {
    if (err instanceof ZodError) return res.status(400).json({ error: err.issues[0]?.message || 'Invalid data' });
    const status = err.status || 500;
    if (status >= 500) console.error(err);
    res.status(status).json({ error: status >= 500 ? 'Server error' : err.message });
  });

  // give back what is left in expired lucky bags
  const bagTimer = setInterval(() => refundExpiredBags(db, rt).catch((e) => console.error('bag refund', e)), 30_000);
  bagTimer.unref();
  server.on('close', () => clearInterval(bagTimer));

  return { app, server, db, rt };
}
