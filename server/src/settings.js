import { env } from './config.js';

// Settings the Owner can change from the control room. Stored in `app_settings`
// (key -> JSON value) and cached in memory.
export const SETTING_DEFAULTS = {
  luckyGifts: env.luckyGiftsEnabled, // lucky gifts in the gift panel
  giftBroadcastMin: 9999, // a gift send worth this many coins or more is announced to everyone
  bagBroadcastMin: 10000, // a lucky bag of this many coins or more is announced to everyone
  luckyBroadcastX: 50, // a lucky gift win of this many times the price is announced to everyone
};

let cache = null;

export async function getSettings(db) {
  if (cache) return cache;
  const rows = await db('app_settings').select();
  const out = { ...SETTING_DEFAULTS };
  for (const r of rows) {
    if (r.key in out) {
      try { out[r.key] = JSON.parse(r.value); } catch { /* keep default */ }
    }
  }
  cache = out;
  return out;
}

export async function setSettings(db, patch) {
  for (const [key, value] of Object.entries(patch)) {
    if (!(key in SETTING_DEFAULTS) || value === undefined) continue;
    await db('app_settings').insert({ key, value: JSON.stringify(value) }).onConflict('key').merge(['value']);
  }
  cache = null;
  return getSettings(db);
}

export function resetSettingsCache() {
  cache = null;
}

/** Announce something to every connected user (the gold bar at the top of the app). */
let seq = 0;
export function broadcast(rt, payload) {
  rt?.emitAll?.('broadcast', { id: `${Date.now()}-${++seq}`, at: Date.now(), ...payload });
}
