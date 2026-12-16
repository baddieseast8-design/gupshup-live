import { Router } from 'express';
import { wrap, HttpError, changeBalance, today } from '../util.js';

// 7-day check-in cycle; day 7 is the big one, then it starts again.
export const CHECKIN_REWARDS = [500, 800, 1000, 1500, 2000, 3000, 5000];

// Daily tasks, counted from what the user actually did today (PK time).
export const DAILY_TASKS = [
  { id: 'enter_room', title: 'Enter a room', target: 1, reward: 200, icon: 'room' },
  { id: 'mic_30', title: '30 minutes on mic', target: 30, reward: 600, icon: 'mic' },
  { id: 'send_gift', title: 'Send a gift', target: 1, reward: 300, icon: 'gift' },
  { id: 'chat_3', title: 'Send 3 messages', target: 3, reward: 200, icon: 'chat' },
  { id: 'moment_1', title: 'Post a Moment', target: 1, reward: 300, icon: 'moment' },
];

const DAY = 86400e3;
const PK = 5 * 3600e3;
const dayStartMs = () => {
  const d = today();
  return Date.parse(`${d}T00:00:00Z`) - PK;
};
const prevDay = (d) => new Date(Date.parse(`${d}T00:00:00Z`) - DAY).toISOString().slice(0, 10);

async function progressFor(db, userId) {
  const start = dayStartMs();
  const end = start + DAY;
  const count = async (q) => Number((await q.count({ c: '*' }).first()).c);
  const sessions = await db('mic_sessions').where({ user_id: userId }).where((b) => b.whereNull('end_ms').orWhere('end_ms', '>', start)).where('start_ms', '<', end);
  let micMs = 0;
  for (const s of sessions) micMs += Math.max(0, Math.min(Number(s.end_ms || Date.now()), end) - Math.max(Number(s.start_ms), start));
  return {
    enter_room: await count(db('room_visits').where({ user_id: userId, day: today() })),
    mic_30: Math.floor(micMs / 60000),
    send_gift: await count(db('gift_txn').where({ sender_id: userId }).where('created_ms', '>=', start)),
    chat_3: await count(db('messages').where({ from_id: userId, type: 'text' }).where('created_ms', '>=', start)),
    moment_1: await count(db('moments').where({ user_id: userId }).where('created_ms', '>=', start)),
  };
}

export default function taskRoutes(db) {
  const r = Router();

  async function state(userId) {
    const d = today();
    const last = await db('checkins').where({ user_id: userId }).orderBy('day', 'desc').first();
    const doneToday = last?.day === d;
    // streak continues only if yesterday was checked in
    const streak = last && (doneToday || last.day === prevDay(d)) ? last.streak : 0;
    const nextIndex = doneToday ? (streak - 1) % 7 : streak % 7;
    const progress = await progressFor(db, userId);
    const claimed = new Set((await db('task_claims').where({ user_id: userId, day: d })).map((c) => c.task_id));
    return {
      day: d,
      checkin: { streak, doneToday, todayIndex: nextIndex, rewards: CHECKIN_REWARDS },
      tasks: DAILY_TASKS.map((t) => ({ ...t, progress: Math.min(progress[t.id] || 0, t.target), done: (progress[t.id] || 0) >= t.target, claimed: claimed.has(t.id) })),
    };
  }

  r.get('/', wrap(async (req, res) => res.json(await state(req.user.id))));

  r.post('/checkin', wrap(async (req, res) => {
    const s = await state(req.user.id);
    if (s.checkin.doneToday) throw new HttpError(409, 'Already checked in today');
    const streak = s.checkin.streak + 1;
    const coins = CHECKIN_REWARDS[(streak - 1) % 7];
    const bal = await db.transaction(async (trx) => {
      await trx('checkins').insert({ user_id: req.user.id, day: s.day, streak, coins });
      return changeBalance(trx, req.user.id, 'coins', coins, 'checkin', `${s.day}#${streak}`);
    });
    res.json({ ok: true, coins, streak, balance: bal });
  }));

  r.post('/:id/claim', wrap(async (req, res) => {
    const s = await state(req.user.id);
    const t = s.tasks.find((x) => x.id === req.params.id);
    if (!t) throw new HttpError(404, 'Task not found');
    if (t.claimed) throw new HttpError(409, 'Reward already claimed');
    if (!t.done) throw new HttpError(400, 'Finish the task first');
    const bal = await db.transaction(async (trx) => {
      await trx('task_claims').insert({ user_id: req.user.id, day: s.day, task_id: t.id });
      return changeBalance(trx, req.user.id, 'coins', t.reward, 'task', `${s.day}:${t.id}`);
    });
    res.json({ ok: true, coins: t.reward, balance: bal });
  }));

  return r;
}
