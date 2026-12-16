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
// Gift catalogue. `tab` groups the gift panel; the app draws each gift from
// assets/3d/<id>.png. Big gifts get the full-screen celebration.
export const GIFTS = [
  { id: 'rose', name: 'Rose', price: 10, type: 'normal', tab: 'hot' },
  { id: 'chai', name: 'Tea', price: 20, type: 'normal', tab: 'hot' },
  { id: 'heart', name: 'Heart', price: 50, type: 'normal', tab: 'hot' },
  { id: 'lollipop', name: 'Lollipop', price: 66, type: 'normal', tab: 'hot' },
  { id: 'mic', name: 'Mic', price: 99, type: 'normal', tab: 'hot' },
  { id: 'cake', name: 'Cake', price: 199, type: 'normal', tab: 'hot' },
  { id: 'crown', name: 'Crown', price: 299, type: 'normal', tab: 'hot' },
  { id: 'kiss', name: 'Kiss', price: 120, type: 'normal', tab: 'love' },
  { id: 'teddy', name: 'Teddy', price: 399, type: 'normal', tab: 'love' },
  { id: 'bouquet', name: 'Bouquet', price: 520, type: 'normal', tab: 'love' },
  { id: 'love_letter', name: 'Love letter', price: 666, type: 'normal', tab: 'love' },
  { id: 'ring', name: 'Ring', price: 888, type: 'normal', tab: 'love' },
  { id: 'car', name: 'Sports car', price: 999, type: 'big', tab: 'royal' },
  { id: 'helicopter', name: 'Helicopter', price: 1999, type: 'big', tab: 'royal' },
  { id: 'rocket', name: 'Rocket', price: 2999, type: 'big', tab: 'royal' },
  { id: 'yacht', name: 'Yacht', price: 4999, type: 'big', tab: 'royal' },
  { id: 'castle', name: 'Palace', price: 9999, type: 'big', tab: 'royal' },
  { id: 'dragon', name: 'Dragon', price: 19999, type: 'big', tab: 'royal' },
  { id: 'lion', name: 'Lion', price: 29999, type: 'big', tab: 'royal' },
  { id: 'planet', name: 'Planet', price: 52000, type: 'big', tab: 'royal' },
  { id: 'lucky_clover', name: 'Lucky Clover', price: 10, type: 'lucky', tab: 'lucky' },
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
  { id: 'rose_vine', name: 'Rose vine', price: 30000 },
  { id: 'firozi_wave', name: 'Turquoise wave', price: 30000 },
  { id: 'neon_pulse', name: 'Neon pulse', price: 60000 },
  { id: 'zari_crown', name: 'Golden crown', price: 90000 },
  { id: 'star_orbit', name: 'Star orbit', price: 140000 },
  { id: 'peacock', name: 'Royal peacock', price: 260000 },
  { id: 'phoenix', name: 'Phoenix wings', price: 400000 },
  { id: 'galaxy', name: 'Galaxy', price: 650000 },
  // animated picture frames (app: assets/frames/<id>.webp)
  { id: 'f_gulab', name: 'Rose wreath', price: 120000, animated: true },
  { id: 'f_dil', name: 'Heartbeat', price: 150000, animated: true },
  { id: 'f_sitare', name: 'Moon and stars', price: 200000, animated: true },
  { id: 'f_heera', name: 'Crystal crown', price: 350000, animated: true },
  { id: 'f_azdaha', name: 'Golden dragon', price: 800000, animated: true },
];

// Animated frames that come with a job. Shown when no bought frame is worn.
export const ROLE_FRAMES = {
  owner: 'role_official',
  official: 'role_official',
  superadmin: 'role_superadmin',
  manager: 'role_manager',
  bd: 'role_bd',
  agency: 'role_agency',
  host: 'role_host',
};
// Inside a room: the owner and the room's admins (supervisors).
export const ROOM_ROLE_FRAMES = { owner: 'role_room_owner', supervisor: 'role_room_super', admin: 'role_room_admin' };
export const RIDES = [
  { id: 'rickshaw', name: 'Colorful rickshaw', price: 40000 },
  { id: 'bike', name: 'Sports bike', price: 70000 },
  { id: 'truck_art', name: 'Truck art', price: 150000 },
  { id: 'sports_car', name: 'Red sports car', price: 220000 },
  { id: 'royal_horse', name: 'Royal horse', price: 380000 },
  { id: 'magic_carpet', name: 'Magic carpet', price: 520000 },
  { id: 'dragon', name: 'Dragon', price: 900000 },
  { id: 'jet', name: 'Private jet', price: 1300000 },
];
// Ride every SVIP level gets for free (index = level)
export const SVIP_RIDES = [null, 'rickshaw', 'rickshaw', 'bike', 'truck_art', 'sports_car', 'royal_horse', 'magic_carpet', 'dragon'];
export const QUEEN_RIDE = 'royal_horse';

// Sticker items are 3D image keys: the app draws assets/3d/<key>.png.
export const STICKER_PACKS = [
  { id: 'mehfil', name: 'Party', minSvip: 0, items: ['s_joy', 's_hearteyes', 's_party', 's_cool', 's_cry', 's_angry', 's_clap', 's_pray', 'heart', 'fire', 'hundred', 's_rofl', 's_sleep', 's_think', 's_wave', 'party'] },
  { id: 'pyar', name: 'Love', minSvip: 2, items: ['s_sparkheart', 's_arrowheart', 'rose', 'kiss', 's_smilehearts', 'bouquet', 's_hearthands', 's_revolving'] },
  { id: 'shahi', name: 'Royal', minSvip: 5, items: ['crown', 'gem', 'lion', 'tiger', 'eagle', 'trophy', 'money_bag', 'rocket'] },
];

// Privileges unlocked by SVIP level. All of these are enforced by the app or server.
export const SVIP_PRIVILEGES = [
  { key: 'badge', name: 'SVIP badge', from: 1 },
  { key: 'frame', name: 'SVIP frame', from: 1 },
  { key: 'entry_ride', name: 'Free entry ride', from: 1 },
  { key: 'color_name', name: 'Colored name', from: 2 },
  { key: 'love_stickers', name: 'Love stickers', from: 2 },
  { key: 'chat_bubble', name: 'Chat bubble', from: 3 },
  { key: 'mic_wave', name: 'Colored mic wave', from: 3 },
  { key: 'big_entry', name: 'Big entry banner', from: 4 },
  { key: 'royal_stickers', name: 'Royal stickers', from: 5 },
  { key: 'anti_kick', name: 'Kick protection', from: 5 },
  { key: 'store_discount', name: '10% off in the store', from: 6 },
  { key: 'gif_avatar', name: 'Animated GIF profile photo', from: 6 },
  { key: 'secret_visits', name: 'Secret profile visits', from: 7 },
  { key: 'store_discount_20', name: '20% off in the store', from: 8 },
];
// SVIP level needed for an animated (GIF / WebP) profile photo
export const GIF_AVATAR_SVIP = 6;
// SVIP level whose profile visits do not show up in the other person's visitor list
export const SECRET_VISIT_SVIP = 7;
export const svipDiscount = (level) => (level >= 8 ? 0.2 : level >= 6 ? 0.1 : 0);

// ---------------------------------------------------------------------------
// Bundles sold through Google Play (create the same productIds in Play Console
// as consumable in-app products). `worth` is the gold value shown crossed out.
export const BUNDLES = [
  { productId: 'bundle_starter', title: 'Starter bundle', tag: 'One time only', worth: 120000, coins: 30000, items: [{ kind: 'frame', id: 'rose_vine', days: 7 }, { kind: 'ride', id: 'rickshaw', days: 7 }], svip: null, oncePerUser: true },
  { productId: 'bundle_royal_week', title: 'Royal week', tag: 'Best seller', worth: 900000, coins: 150000, items: [{ kind: 'frame', id: 'zari_crown', days: 7 }, { kind: 'ride', id: 'sports_car', days: 7 }], svip: { level: 3, days: 7 } },
  { productId: 'bundle_mor_mehfil', title: 'Peacock party', tag: '-45%', worth: 2200000, coins: 400000, items: [{ kind: 'frame', id: 'peacock', days: 15 }, { kind: 'ride', id: 'royal_horse', days: 15 }], svip: { level: 5, days: 15 } },
  { productId: 'bundle_azdaha', title: 'Dragon pack', tag: 'Best value', worth: 6000000, coins: 1200000, items: [{ kind: 'frame', id: 'galaxy', days: 30 }, { kind: 'ride', id: 'dragon', days: 30 }], svip: { level: 7, days: 30 } },
];

// Default home slider; the owner panel can replace these (stored in `offers`).
// `image` names a banner bundled in the app (assets/banners/<image>.webp) or is a full https URL.
export const DEFAULT_OFFERS = [
  { title: 'Double gold on first recharge', subtitle: 'For new users only', badge: 'x2', colors: '#E5487D,#F2B544', action: 'recharge', target: '', sort: 1, image: 'recharge' },
  { title: 'Royal week bundle', subtitle: 'SVIP3 + Golden crown + sports car', badge: '-40%', colors: '#6D3FE0,#27C2B0', action: 'bundle', target: 'bundle_royal_week', sort: 2, image: 'bundle' },
  { title: 'New animated frames', subtitle: 'Rose wreath, Golden dragon and more', badge: 'New', colors: '#1E9E8F,#3B5BDB', action: 'store', target: 'frame', sort: 3, image: 'frames' },
  { title: 'Go SVIP, ride free', subtitle: 'Dragon entry at SVIP8', badge: 'SVIP', colors: '#8E1C2E,#F2B544', action: 'svip', target: '', sort: 4, image: 'svip' },
  { title: 'PK battle', subtitle: 'Red or Blue, lead your team to victory', badge: 'PK', colors: '#B91C1C,#1D4ED8', action: 'none', target: '', sort: 5, image: 'pk' },
  { title: 'Create your family', subtitle: 'Climb the ranking together', badge: '', colors: '#5B2BB5,#3B82F6', action: 'family', target: '', sort: 6, image: 'family' },
  { title: 'Daily rewards', subtitle: '5,000 gold on day 7', badge: '', colors: '#E0602C,#8A1C3A', action: 'tasks', target: '', sort: 7, image: 'checkin' },
];
export const BANNER_IMAGES = ['recharge', 'bundle', 'frames', 'svip', 'pk', 'family', 'checkin'];
