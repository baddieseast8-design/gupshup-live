// Turns raw activity (gifts received, mic time) into policy pay.
import { weekRange } from './util.js';
import { hostWeeklyPay, agencyWeeklySettlement, bdMonthlyPay, superAdminMonthlyPay } from './policy.js';

const TZ = 5 * 3600e3; // Pakistan time
const DAY = 86400e3;

export function monthRange(key) {
  // key 'YYYY-MM' or null for the current month (PK time)
  const now = new Date(Date.now() + TZ);
  const [y, m] = key ? key.split('-').map(Number) : [now.getUTCFullYear(), now.getUTCMonth() + 1];
  const startMs = Date.UTC(y, m - 1, 1) - TZ;
  const endMs = Date.UTC(y, m, 1) - TZ;
  return { key: `${y}-${String(m).padStart(2, '0')}`, startMs, endMs };
}

/** Hours on mic for each of the 7 days of a week. */
export async function micHoursByDay(db, userId, wk) {
  const rows = await db('mic_sessions').where({ user_id: userId }).where('start_ms', '<', wk.endMs)
    .andWhere((b) => b.whereNull('end_ms').orWhere('end_ms', '>', wk.startMs));
  const days = Array(7).fill(0);
  for (const s of rows) {
    let a = Math.max(Number(s.start_ms), wk.startMs);
    const b = Math.min(Number(s.end_ms || Date.now()), wk.endMs);
    while (a < b) {
      const d = Math.floor((a - wk.startMs) / DAY);
      const dayEnd = wk.startMs + (d + 1) * DAY;
      const piece = Math.min(b, dayEnd) - a;
      if (d >= 0 && d < 7) days[d] += piece / 3600e3;
      a += piece;
    }
  }
  return days.map((h) => Math.round(h * 100) / 100);
}

export async function coinsReceived(db, userId, startMs, endMs) {
  const r = await db('gift_txn').where({ receiver_id: userId }).where('created_ms', '>=', startMs).where('created_ms', '<', endMs).sum({ s: 'coins' }).first();
  return Number(r.s || 0);
}

export async function hostWeek(db, userId, wk) {
  const [coins, hours] = await Promise.all([coinsReceived(db, userId, wk.startMs, wk.endMs), micHoursByDay(db, userId, wk)]);
  return { ...hostWeeklyPay(coins, hours), dayHours: hours };
}

export async function agencyWeek(db, agencyId, wk) {
  const hosts = await db('users').where({ agency_id: agencyId, role: 'host' });
  const rows = [];
  for (const h of hosts) rows.push({ host: h, pay: await hostWeek(db, h.id, wk) });
  return { rows, settlement: agencyWeeklySettlement(rows.map((r) => r.pay.agentUsd)) };
}

/** Weeks (Monday starts) that begin inside a month. */
export function weeksOfMonth(mo) {
  const out = [];
  for (let off = 0; off < 60; off++) {
    const wk = weekRange(off);
    if (wk.startMs < mo.startMs) break;
    if (wk.startMs < mo.endMs) out.push(wk);
  }
  return out.reverse();
}

export async function agencyMonthIncome(db, agencyId, mo) {
  let total = 0;
  for (const wk of weeksOfMonth(mo)) total += (await agencyWeek(db, agencyId, wk)).settlement.usd;
  return Math.round(total * 100) / 100;
}

export async function bdMonth(db, bdId, mo) {
  const agencies = await db('users').where({ bd_id: bdId, role: 'agency' });
  const incomes = [];
  for (const a of agencies) incomes.push({ agency: a, usd: await agencyMonthIncome(db, a.id, mo) });
  return { agencies: incomes, pay: bdMonthlyPay(incomes.map((x) => x.usd)) };
}

export async function superAdminMonth(db, saId, mo) {
  // BDs recruited by the super admin or by one of their managers
  const managers = await db('users').where({ created_by: saId, role: 'manager' }).pluck('id');
  const bds = await db('users').where({ role: 'bd' }).whereIn('created_by', [saId, ...managers]);
  const all = [];
  for (const bd of bds) {
    const agencies = await db('users').where({ bd_id: bd.id, role: 'agency' });
    for (const a of agencies) all.push({ agency: a, bd, usd: await agencyMonthIncome(db, a.id, mo) });
  }
  // agencies the super admin recruited directly (acting as BD)
  const direct = await db('users').where({ bd_id: saId, role: 'agency' });
  const directIncomes = [];
  for (const a of direct) directIncomes.push({ agency: a, usd: await agencyMonthIncome(db, a.id, mo) });
  return {
    agencies: all,
    direct: directIncomes,
    pay: superAdminMonthlyPay([...all, ...directIncomes].map((x) => x.usd), directIncomes.map((x) => x.usd)),
  };
}
