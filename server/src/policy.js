// Earning policy: every number the business runs on lives here, so the
// platform owner can change a rate in one place. Amounts in USD unless noted.

// ---- currencies
export const COINS_PER_DIAMOND_STEP = 10; // 10 coins received ...
export const DIAMONDS_PER_STEP = 3; //       ... give 3 diamonds
export const DIAMONDS_PER_USD = 22000;
export const diamondsForCoins = (coins) => Math.floor((Number(coins) * DIAMONDS_PER_STEP) / COINS_PER_DIAMOND_STEP);

// ---- hosts and agents (weekly, from 2026-07-01)
// time: 10 valid hours over 5 days; a valid day has at least 2 hours on mic.
export const HOST_TIME_RULE = { minHoursPerDay: 2, validDays: 5, totalHours: 10 };
export const HOST_LEVELS = [
  // level, coinTarget, diamonds, coinSalary, diamondSalary, workBonus, hostSalary, agentSalary
  [1, 80000, 24000, 0.68, 1.09, 0.49, 2.26, 0.56],
  [2, 140000, 42000, 1.18, 1.91, 0.85, 3.95, 0.99],
  [3, 200000, 60000, 1.69, 2.73, 1.22, 5.64, 1.41],
  [4, 300000, 90000, 2.36, 4.09, 1.47, 7.92, 2.03],
  [5, 480000, 144000, 3.84, 6.55, 2.38, 12.77, 3.19],
  [6, 760000, 228000, 6.08, 10.36, 3.85, 20.29, 5.07],
  [7, 1100000, 330000, 8.8, 15, 5.5, 29.3, 7.33],
  [8, 1700000, 510000, 13.6, 23.18, 8.54, 45.32, 11.33],
  [9, 2400000, 720000, 19.2, 32.73, 12.04, 63.97, 15.88],
  [10, 3200000, 960000, 25.6, 43.64, 16.07, 85.31, 21.33],
  [11, 4800000, 1440000, 38.4, 65.45, 24.11, 127.96, 31.88],
  [12, 7200000, 2160000, 57.62, 98.18, 36.36, 192.16, 47.78],
  [13, 10000000, 3000000, 80, 136.36, 50.32, 266.68, 66.18],
  [14, 13000000, 3900000, 104, 177.27, 65.44, 346.71, 86.64],
  [15, 17000000, 5100000, 136, 231.82, 85.48, 453.3, 113.33],
  [16, 20000000, 6000000, 160, 272.73, 100.55, 533.28, 133.37],
  [17, 30000000, 9000000, 240, 409.09, 150.86, 799.95, 200.61],
].map(([level, coinTarget, diamonds, coinSalary, diamondSalary, workBonus, hostSalary, agentSalary]) => ({
  level, coinTarget, diamonds, coinSalary, diamondSalary, workBonus, hostSalary, agentSalary,
}));
export const AGENCY_MIN_WEEKLY_USD = 20; // below this the agency is paid in coins
export const AGENCY_COINS_PER_USD = 13600;

// ---- BD (monthly, from 2026-11-09). commission = base + limited-time event bonus
export const BD_LEVELS = [
  { level: 1, agencyIncome: 600, fixedSalary: 28 },
  { level: 2, agencyIncome: 1000, fixedSalary: 50 },
  { level: 3, agencyIncome: 1500, fixedSalary: 70 },
  { level: 4, agencyIncome: 2200, fixedSalary: 100 },
  { level: 5, agencyIncome: 3500, fixedSalary: 160 },
];
export const BD_COMMISSION = { base: 0.06, event: 0.01 };

// ---- Super Admin (monthly, from 2026-11-09)
export const SUPERADMIN_LEVELS = [
  { level: 1, agencyIncome: 4000, fixedSalary: 180 },
  { level: 2, agencyIncome: 7000, fixedSalary: 350 },
  { level: 3, agencyIncome: 10000, fixedSalary: 460 },
  { level: 4, agencyIncome: 14000, fixedSalary: 580 },
  { level: 5, agencyIncome: 18000, fixedSalary: 680 },
];
export const SUPERADMIN_COMMISSION = { base: 0.04, event: 0.01 };
// When a Super Admin recruits agencies directly (acting as BD)
export const SUPERADMIN_RECRUIT_REWARDS = [
  { level: 1, agencyIncome: 400, coins: 200000, beans: 300000 },
  { level: 2, agencyIncome: 700, coins: 300000, beans: 400000 },
  { level: 3, agencyIncome: 1100, coins: 400000, beans: 700000 },
  { level: 4, agencyIncome: 1600, coins: 600000, beans: 1000000 },
  { level: 5, agencyIncome: 2200, coins: 1000000, beans: 1400000 },
];
export const MIN_AGENCY_INCOME_COUNTED = 20; // agencies below $20 don't count for BD/SA

// ---- Resellers (from 2026-09-15)
export const RESELLER_BASIC_COINS_PER_USD = 13600;
export const RESELLER_RECHARGE_TIERS = [
  { minUsd: 0, bonusPerUsd: 4500, beans: 0, svip: null },
  { minUsd: 205, bonusPerUsd: 6700, beans: 10000, svip: 5 },
  { minUsd: 500, bonusPerUsd: 6840, beans: 20000, svip: 6 },
  { minUsd: 1000, bonusPerUsd: 7120, beans: 50000, svip: 7 },
  { minUsd: 2000, bonusPerUsd: 7400, beans: 100000, svip: 8 },
];
export const RESELLER_SVIP_DAYS = 7;
export const RESELLER_SELL_RANGE = { min: 18500, max: 21000 }; // coins per USD to end users
export const RESELLER_UNDERSELL_FINE = 10000; // coins per order sold below the minimum
export const PUBLIC_RESELLER_BOND_USD = 500;
export const RESELLER_REAPPLY_COOLDOWN_DAYS = 30;
// Agency salary paid out through a reseller
export const RESELLER_SALARY_TIERS = [
  { minUsd: 0, bonusPerUsd: 6700, agentBeans: 2000, agentSvip: 5, resellerBeans: 4000 },
  { minUsd: 50, bonusPerUsd: 6750, agentBeans: 4000, agentSvip: 6, resellerBeans: 6000 },
  { minUsd: 100, bonusPerUsd: 6800, agentBeans: 6000, agentSvip: 6, resellerBeans: 8000 },
  { minUsd: 200, bonusPerUsd: 6840, agentBeans: 10000, agentSvip: 7, resellerBeans: 20000 },
  { minUsd: 500, bonusPerUsd: 7120, agentBeans: 20000, agentSvip: 8, resellerBeans: 60000 },
  { minUsd: 1000, bonusPerUsd: 7400, agentBeans: 30000, agentSvip: 8, resellerBeans: 200000 },
];

// ---------- pure calculations ----------

const round2 = (n) => Math.round(n * 100) / 100;
const tierFor = (tiers, usd) => [...tiers].reverse().find((t) => usd >= t.minUsd);

/** Highest host level whose coin target is met (null if below level 1). */
export function hostLevelFor(coinsReceived) {
  let found = null;
  for (const l of HOST_LEVELS) if (coinsReceived >= l.coinTarget) found = l;
  return found;
}

/** dayHours: array of hours on mic for each day of the week. */
export function workTimeMet(dayHours) {
  const valid = dayHours.filter((h) => h >= HOST_TIME_RULE.minHoursPerDay);
  const total = valid.reduce((s, h) => s + h, 0);
  return { validDays: valid.length, validHours: round2(total), met: valid.length >= HOST_TIME_RULE.validDays && total >= HOST_TIME_RULE.totalHours };
}

/** Weekly host + agent pay for one host. */
export function hostWeeklyPay(coinsReceived, dayHours) {
  const level = hostLevelFor(coinsReceived);
  const time = workTimeMet(dayHours);
  const next = HOST_LEVELS.find((l) => l.coinTarget > coinsReceived) || null;
  if (!level) {
    return { level: 0, coinsReceived, time, hostUsd: 0, agentUsd: 0, workBonusUsd: 0, nextLevel: next };
  }
  // bonus needs BOTH the coin target and the time rule
  const workBonusUsd = time.met ? level.workBonus : 0;
  const hostUsd = round2(level.coinSalary + level.diamondSalary + workBonusUsd);
  return { level: level.level, coinsReceived, time, hostUsd, agentUsd: level.agentSalary, workBonusUsd, nextLevel: next };
}

/** Agency weekly settlement: total agent salary; under $20 is paid in coins. */
export function agencyWeeklySettlement(agentUsdList) {
  const usd = round2(agentUsdList.reduce((s, x) => s + x, 0));
  if (usd < AGENCY_MIN_WEEKLY_USD) return { usd, payIn: 'coins', coins: Math.round(usd * AGENCY_COINS_PER_USD) };
  return { usd, payIn: 'usd', coins: 0 };
}

function levelTable(levels, income) {
  let found = null;
  for (const l of levels) if (income >= l.agencyIncome) found = l;
  return found;
}

/** BD monthly salary from the monthly incomes of the agencies they brought in. */
export function bdMonthlyPay(agencyIncomes) {
  const counted = agencyIncomes.filter((x) => x >= MIN_AGENCY_INCOME_COUNTED);
  const income = round2(counted.reduce((s, x) => s + x, 0));
  const level = levelTable(BD_LEVELS, income);
  const rate = BD_COMMISSION.base + BD_COMMISSION.event;
  const commission = round2(income * rate);
  return { income, level: level ? level.level : 0, fixedSalary: level ? level.fixedSalary : 0, commissionRate: rate, commission, total: round2((level ? level.fixedSalary : 0) + commission) };
}

/** Super Admin monthly salary from all agencies under their BDs. */
export function superAdminMonthlyPay(agencyIncomes, directAgencyIncomes = []) {
  const counted = agencyIncomes.filter((x) => x >= MIN_AGENCY_INCOME_COUNTED);
  const income = round2(counted.reduce((s, x) => s + x, 0));
  const level = levelTable(SUPERADMIN_LEVELS, income);
  const rate = SUPERADMIN_COMMISSION.base + SUPERADMIN_COMMISSION.event;
  const commission = round2(income * rate);
  const direct = round2(directAgencyIncomes.filter((x) => x >= MIN_AGENCY_INCOME_COUNTED).reduce((s, x) => s + x, 0));
  const recruit = levelTable(SUPERADMIN_RECRUIT_REWARDS, direct);
  return {
    income, level: level ? level.level : 0, fixedSalary: level ? level.fixedSalary : 0, commissionRate: rate, commission,
    total: round2((level ? level.fixedSalary : 0) + commission),
    recruit: { income: direct, level: recruit ? recruit.level : 0, coins: recruit ? recruit.coins : 0, beans: recruit ? recruit.beans : 0 },
  };
}

/** Coins, beans and SVIP a reseller gets for a USD recharge. */
export function resellerRecharge(usd) {
  const t = tierFor(RESELLER_RECHARGE_TIERS, usd);
  const basic = Math.round(usd * RESELLER_BASIC_COINS_PER_USD);
  const bonus = Math.round(usd * t.bonusPerUsd);
  return { usd, basicCoins: basic, bonusCoins: bonus, coins: basic + bonus, beans: t.beans, svip: t.svip ? { level: t.svip, days: RESELLER_SVIP_DAYS } : null };
}

/** What an agency salary paid through a reseller turns into. */
export function resellerSalaryPayout(usd) {
  const t = tierFor(RESELLER_SALARY_TIERS, usd);
  const basic = Math.round(usd * RESELLER_BASIC_COINS_PER_USD);
  const bonus = Math.round(usd * t.bonusPerUsd);
  return { usd, basicCoins: basic, bonusCoins: bonus, coins: basic + bonus, agentBeans: t.agentBeans, agentSvip: { level: t.agentSvip, days: RESELLER_SVIP_DAYS }, resellerBeans: t.resellerBeans };
}

/** Checks a reseller's sale price (coins per USD). */
export function checkResellerPrice(coinsPerUsd) {
  if (coinsPerUsd < RESELLER_SELL_RANGE.min) return { ok: false, reason: 'below', fine: RESELLER_UNDERSELL_FINE };
  if (coinsPerUsd > RESELLER_SELL_RANGE.max) return { ok: false, reason: 'above', fine: 0 };
  return { ok: true };
}

export function publicPolicy() {
  return {
    currency: { coinsPerDiamondStep: COINS_PER_DIAMOND_STEP, diamondsPerStep: DIAMONDS_PER_STEP, diamondsPerUsd: DIAMONDS_PER_USD },
    host: { timeRule: HOST_TIME_RULE, levels: HOST_LEVELS, agencyMinWeeklyUsd: AGENCY_MIN_WEEKLY_USD },
    bd: { levels: BD_LEVELS, commission: BD_COMMISSION, minAgencyIncome: MIN_AGENCY_INCOME_COUNTED },
    superAdmin: { levels: SUPERADMIN_LEVELS, commission: SUPERADMIN_COMMISSION, recruitRewards: SUPERADMIN_RECRUIT_REWARDS },
    reseller: {
      basicCoinsPerUsd: RESELLER_BASIC_COINS_PER_USD, rechargeTiers: RESELLER_RECHARGE_TIERS, salaryTiers: RESELLER_SALARY_TIERS,
      sellRange: RESELLER_SELL_RANGE, undersellFine: RESELLER_UNDERSELL_FINE, publicBondUsd: PUBLIC_RESELLER_BOND_USD,
      reapplyCooldownDays: RESELLER_REAPPLY_COOLDOWN_DAYS, svipDays: RESELLER_SVIP_DAYS,
    },
  };
}
