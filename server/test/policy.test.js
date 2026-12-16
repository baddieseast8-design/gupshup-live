import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  hostWeeklyPay, workTimeMet, agencyWeeklySettlement, bdMonthlyPay, superAdminMonthlyPay,
  resellerRecharge, resellerSalaryPayout, checkResellerPrice, diamondsForCoins,
} from '../src/policy.js';

test('diamonds: 10 coins = 3 diamonds', () => {
  assert.equal(diamondsForCoins(80000), 24000);
});

test('work time: 10 valid hours over 5 days, 2h per valid day', () => {
  assert.equal(workTimeMet([2, 2, 2, 2, 2, 0, 0]).met, true);
  assert.equal(workTimeMet([2, 2, 2, 2, 1.9, 5, 0]).met, true); // 5 valid days (5h day counts)
  assert.equal(workTimeMet([3, 3, 3, 3, 0, 0, 0]).met, false); // only 4 days
  assert.equal(workTimeMet([1, 1, 1, 1, 1, 1, 1]).met, false);
});

test('host pay: level by coin target, bonus only with time', () => {
  const full = [2, 2, 2, 2, 2, 0, 0];
  assert.equal(hostWeeklyPay(79999, full).level, 0);
  const l1 = hostWeeklyPay(80000, full);
  assert.equal(l1.level, 1);
  assert.equal(l1.hostUsd, 2.26);
  assert.equal(l1.agentUsd, 0.56);
  const noTime = hostWeeklyPay(80000, [0, 0, 0, 0, 0, 0, 0]);
  assert.equal(noTime.hostUsd, 1.77); // 0.68 + 1.09, no 0.49 bonus
  assert.equal(hostWeeklyPay(30000000, full).hostUsd, 799.95);
  assert.equal(hostWeeklyPay(150000, full).nextLevel.level, 3);
});

test('agency under $20 a week is paid in coins', () => {
  assert.deepEqual(agencyWeeklySettlement([5, 4]).payIn, 'coins');
  assert.equal(agencyWeeklySettlement([15, 6]).payIn, 'usd');
});

test('BD: agencies under $20 ignored, level 1 at $600, 7% commission', () => {
  const p = bdMonthlyPay([590, 10, 19]);
  assert.equal(p.income, 590);
  assert.equal(p.level, 0);
  assert.equal(p.fixedSalary, 0);
  const p2 = bdMonthlyPay([400, 300]);
  assert.equal(p2.level, 1);
  assert.equal(p2.total, 28 + 49);
});

test('Super Admin: level and recruit reward', () => {
  const p = superAdminMonthlyPay([4000], [450]);
  assert.equal(p.level, 1);
  assert.equal(p.total, 180 + 200);
  assert.equal(p.recruit.level, 1);
  assert.equal(p.recruit.coins, 200000);
});

test('reseller recharge tiers', () => {
  const a = resellerRecharge(100);
  assert.equal(a.coins, 100 * 13600 + 100 * 4500);
  assert.equal(a.svip, null);
  const b = resellerRecharge(205);
  assert.equal(b.beans, 10000);
  assert.deepEqual(b.svip, { level: 5, days: 7 });
  assert.equal(resellerRecharge(2000).bonusCoins, 2000 * 7400);
});

test('reseller salary payout and price range', () => {
  const s = resellerSalaryPayout(60);
  assert.equal(s.coins, 60 * 13600 + 60 * 6750);
  assert.equal(s.agentSvip.level, 6);
  assert.equal(checkResellerPrice(18500).ok, true);
  assert.equal(checkResellerPrice(18499).reason, 'below');
  assert.equal(checkResellerPrice(21001).reason, 'above');
});
