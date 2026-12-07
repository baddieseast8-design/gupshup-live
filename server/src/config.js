import 'dotenv/config';

export const env = {
  port: Number(process.env.PORT || 4000),
  jwtSecret: process.env.JWT_SECRET || 'dev-secret-change-me',
  dbClient: process.env.DB_CLIENT || 'better-sqlite3', // 'pg' in production
  databaseUrl: process.env.DATABASE_URL || './data.sqlite',
  agoraAppId: process.env.AGORA_APP_ID || '',
  agoraCert: process.env.AGORA_APP_CERTIFICATE || '',
  devOtp: process.env.DEV_OTP || '123456', // used only when no SMS provider is set
  smsProvider: process.env.SMS_PROVIDER || '', // e.g. 'twilio' (not wired yet)
  luckyGiftsEnabled: process.env.LUCKY_GIFTS_ENABLED === 'true',
  devRecharge: process.env.DEV_RECHARGE === 'true', // allow free coins in dev only
  newUserCoins: Number(process.env.NEW_USER_COINS || 100),
};

export const SEAT_COUNT = 15;

// Gift catalog. price in coins. Receiver gets diamonds = price * hostShare.
export const GIFTS = [
  { id: 'rose', name: 'Rose', price: 10, type: 'normal' },
  { id: 'chai', name: 'Chai', price: 20, type: 'normal' },
  { id: 'heart', name: 'Heart', price: 50, type: 'normal' },
  { id: 'mic', name: 'Mic', price: 99, type: 'normal' },
  { id: 'crown', name: 'Crown', price: 299, type: 'normal' },
  { id: 'car', name: 'Car', price: 999, type: 'big' },
  { id: 'rocket', name: 'Rocket', price: 2999, type: 'big' },
  { id: 'castle', name: 'Castle', price: 9999, type: 'big' },
  { id: 'lucky_clover', name: 'Lucky Clover', price: 10, type: 'lucky' },
];
export const HOST_SHARE = 0.4;

// SVIP tiers: price in coins for 30 days.
export const SVIP_TIERS = [
  { level: 1, price: 40000, name: 'Deer' },
  { level: 2, price: 100000, name: 'Elephant' },
  { level: 3, price: 200000, name: 'Wolf' },
  { level: 4, price: 360000, name: 'Leopard' },
  { level: 5, price: 720000, name: 'Bear' },
  { level: 6, price: 1440000, name: 'Eagle' },
  { level: 7, price: 1840000, name: 'Tiger' },
  { level: 8, price: 2480000, name: 'Lion' },
];
export const SVIP_PERKS = ['color_name', 'frame', 'chat_bubble', 'entry_float', 'mic_wave'];
export const QUEEN_PRICE = 2200000;

// Coin packs sold through Google Play / App Store. productId must match store setup.
export const COIN_PACKS = [
  { productId: 'coins_700', coins: 700 },
  { productId: 'coins_3500', coins: 3500 },
  { productId: 'coins_7000', coins: 7000 },
  { productId: 'coins_21000', coins: 21000 },
];

// Welcome gift (admins): points cost per day.
export const WELCOME_ITEM_PER_DAY = { car: 5000, frame: 3000 };
export const WELCOME_WEEKLY_POINTS = { superadmin: 30000000, bd: 5000000, agency: 1000000 };
export const NEW_HOST_REWARD = { perHost: 500, weeklyMax: 150000 };

export function levelFromExp(exp) {
  return Math.floor(Math.sqrt(Number(exp || 0) / 1000));
}
export function expForLevel(level) {
  return level * level * 1000;
}
