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

// ---------------------------------------------------------------------------
// Decorations. Prices are for 7 days; 15 and 30 days cost pro rata.
// The app draws each item from its id; colours here are for previews only.
export const STORE_DAYS = [7, 15, 30];
export const FRAMES = [
  { id: 'rose_vine', name: 'Gulab bel', price: 30000 },
  { id: 'firozi_wave', name: 'Firozi lehar', price: 30000 },
  { id: 'neon_pulse', name: 'Neon dhadkan', price: 60000 },
  { id: 'zari_crown', name: 'Zari taj', price: 90000 },
  { id: 'star_orbit', name: 'Sitaron ka chakkar', price: 140000 },
  { id: 'peacock', name: 'Shahi mor', price: 260000 },
  { id: 'phoenix', name: 'Qaqnus ke par', price: 400000 },
  { id: 'galaxy', name: 'Kehkashan', price: 650000 },
];
export const RIDES = [
  { id: 'rickshaw', name: 'Rangeela rickshaw', price: 40000 },
  { id: 'bike', name: 'Sports bike', price: 70000 },
  { id: 'truck_art', name: 'Truck art', price: 150000 },
  { id: 'sports_car', name: 'Lal sports car', price: 220000 },
  { id: 'royal_horse', name: 'Shahi ghora', price: 380000 },
  { id: 'magic_carpet', name: 'Uran khatola', price: 520000 },
  { id: 'dragon', name: 'Azdaha', price: 900000 },
  { id: 'jet', name: 'Private jet', price: 1300000 },
];
// Ride every SVIP level gets for free (index = level)
export const SVIP_RIDES = [null, 'rickshaw', 'rickshaw', 'bike', 'truck_art', 'sports_car', 'royal_horse', 'magic_carpet', 'dragon'];
export const QUEEN_RIDE = 'royal_horse';

export const STICKER_PACKS = [
  { id: 'mehfil', name: 'Mehfil', minSvip: 0, items: ['😂', '😍', '🥳', '😎', '😭', '😡', '👏', '🙏', '❤️', '🔥', '💯', '🤣', '😴', '🤔', '👋', '🎉'] },
  { id: 'pyar', name: 'Pyar', minSvip: 2, items: ['💖', '💘', '🌹', '💋', '🥰', '💐', '🫶', '💞'] },
  { id: 'shahi', name: 'Shahi', minSvip: 5, items: ['👑', '💎', '🦁', '🐯', '🦅', '🏆', '💰', '🚀'] },
];

// Privileges unlocked by SVIP level. All of these are enforced by the app or server.
export const SVIP_PRIVILEGES = [
  { key: 'badge', name: 'SVIP badge', from: 1 },
  { key: 'frame', name: 'SVIP frame', from: 1 },
  { key: 'entry_ride', name: 'Muft entry sawari', from: 1 },
  { key: 'color_name', name: 'Rangeen naam', from: 2 },
  { key: 'love_stickers', name: 'Pyar stickers', from: 2 },
  { key: 'chat_bubble', name: 'Chat bubble', from: 3 },
  { key: 'mic_wave', name: 'Rangeen mic lehar', from: 3 },
  { key: 'big_entry', name: 'Bara entry banner', from: 4 },
  { key: 'royal_stickers', name: 'Shahi stickers', from: 5 },
  { key: 'anti_kick', name: 'Kick se hifazat', from: 5 },
  { key: 'store_discount', name: 'Dukaan par 10% chhoot', from: 6 },
  { key: 'store_discount_20', name: 'Dukaan par 20% chhoot', from: 8 },
];
export const svipDiscount = (level) => (level >= 8 ? 0.2 : level >= 6 ? 0.1 : 0);

// ---------------------------------------------------------------------------
// Bundles sold through Google Play (create the same productIds in Play Console
// as consumable in-app products). `worth` is the gold value shown crossed out.
export const BUNDLES = [
  { productId: 'bundle_starter', title: 'Starter bundle', tag: 'Sirf ek dafa', worth: 120000, coins: 30000, items: [{ kind: 'frame', id: 'rose_vine', days: 7 }, { kind: 'ride', id: 'rickshaw', days: 7 }], svip: null, oncePerUser: true },
  { productId: 'bundle_royal_week', title: 'Shahi hafta', tag: 'Sab se zyada bikne wala', worth: 900000, coins: 150000, items: [{ kind: 'frame', id: 'zari_crown', days: 7 }, { kind: 'ride', id: 'sports_car', days: 7 }], svip: { level: 3, days: 7 } },
  { productId: 'bundle_mor_mehfil', title: 'Mor mehfil', tag: '-45%', worth: 2200000, coins: 400000, items: [{ kind: 'frame', id: 'peacock', days: 15 }, { kind: 'ride', id: 'royal_horse', days: 15 }], svip: { level: 5, days: 15 } },
  { productId: 'bundle_azdaha', title: 'Azdaha pack', tag: 'Best value', worth: 6000000, coins: 1200000, items: [{ kind: 'frame', id: 'galaxy', days: 30 }, { kind: 'ride', id: 'dragon', days: 30 }], svip: { level: 7, days: 30 } },
];

// Default home slider; the owner panel can replace these (stored in `offers`).
export const DEFAULT_OFFERS = [
  { title: 'Pehli recharge par double gold', subtitle: 'Sirf naye users ke liye', badge: 'x2', colors: '#E5487D,#F2B544', action: 'recharge', target: '', sort: 1 },
  { title: 'Shahi hafta bundle', subtitle: 'SVIP3 + Zari taj + sports car', badge: '-40%', colors: '#6D3FE0,#27C2B0', action: 'bundle', target: 'bundle_royal_week', sort: 2 },
  { title: 'Naye frames aa gaye', subtitle: 'Kehkashan aur Qaqnus ke par', badge: 'Naya', colors: '#1E9E8F,#3B5BDB', action: 'store', target: 'frame', sort: 3 },
  { title: 'SVIP le kar muft sawari', subtitle: 'SVIP8 par Azdaha entry', badge: 'SVIP', colors: '#8E1C2E,#F2B544', action: 'svip', target: '', sort: 4 },
];
