import jwt from 'jsonwebtoken';

// Google Play purchase verification through the Android Publisher API.
// Needs two env vars on the server:
//   GOOGLE_PLAY_SERVICE_ACCOUNT  the service-account JSON key (whole file as one line)
//   ANDROID_PACKAGE              e.g. com.gupshuplive.gupshup_live
// The service account must be invited in Play Console with "View financial data".

let cached = { token: null, exp: 0 };

function account() {
  const raw = process.env.GOOGLE_PLAY_SERVICE_ACCOUNT;
  if (!raw) return null;
  try {
    return JSON.parse(raw);
  } catch {
    return null;
  }
}

export const playConfigured = () => !!(account() && process.env.ANDROID_PACKAGE);

async function accessToken() {
  if (cached.token && cached.exp > Date.now() + 60e3) return cached.token;
  const sa = account();
  const now = Math.floor(Date.now() / 1000);
  const assertion = jwt.sign(
    { iss: sa.client_email, scope: 'https://www.googleapis.com/auth/androidpublisher', aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600 },
    sa.private_key,
    { algorithm: 'RS256' },
  );
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }),
  });
  if (!res.ok) throw new Error(`google token ${res.status}`);
  const j = await res.json();
  cached = { token: j.access_token, exp: Date.now() + j.expires_in * 1000 };
  return cached.token;
}

/**
 * Returns { ok, orderId } for a purchased (state 0) product, else { ok:false, reason }.
 * https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.products/get
 */
export async function verifyPlayPurchase(productId, purchaseToken) {
  if (!playConfigured()) return { ok: false, reason: 'not_configured' };
  const pkg = process.env.ANDROID_PACKAGE;
  const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(pkg)}/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(purchaseToken)}`;
  const res = await fetch(url, { headers: { Authorization: `Bearer ${await accessToken()}` } });
  if (!res.ok) return { ok: false, reason: `http_${res.status}` };
  const p = await res.json();
  if (p.purchaseState !== 0) return { ok: false, reason: 'not_purchased' };
  return { ok: true, orderId: p.orderId || purchaseToken };
}
