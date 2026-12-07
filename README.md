# Gupshup Live: voice chat room app

Is folder mein do hisse hain:

- `server/`: backend (Node.js + Socket.IO + database). Login, rooms, 15 seats, gifts, coins, SVIP, messages, rankings, Super Admin / BD / Agency, welcome gift.
- `app/`: Flutter app (Android + iPhone). Voice ke liye Agora.

---

## 1. Server chalana (aap ke computer par)

Zaroorat: Node.js 20 ya naya ([nodejs.org](https://nodejs.org)).

```bash
cd server
npm install
cp .env.example .env        # Windows: copy .env.example .env
npm test                    # 8 tests pass hone chahiye
npm start                   # server http://localhost:4000 par chal jayega
```

Apna Super Admin account banayein (apna phone number likhein):

```bash
SUPERADMIN_PHONE=+923001234567 DEMO_ROOMS=true npm run seed
```

Windows PowerShell mein:

```powershell
$env:SUPERADMIN_PHONE="+923001234567"; $env:DEMO_ROOMS="true"; npm run seed
```

**Test mode:** jab tak SMS provider set nahi, har number ka OTP code `123456` hai. Live karne se pehle SMS provider zaroor lagayein.

### Voice (Agora) on karna

1. [agora.io](https://www.agora.io) par free account banayein.
2. Naya project banayein, "Secured mode: APP ID + Token" chunein.
3. App ID aur App Certificate `.env` mein likhein:

```
AGORA_APP_ID=...
AGORA_APP_CERTIFICATE=...
```

4. Server restart karein.

## 2. App chalana

Zaroorat: [Flutter SDK](https://docs.flutter.dev/get-started/install) aur Android Studio (ya iPhone ke liye Mac + Xcode).

```bash
cd app
flutter create --org com.gupshuplive --platforms android,ios .
dart run tool/setup_platforms.dart     # mic aur internet ki ijazat add karta hai
flutter pub get
flutter run --dart-define=API_URL=http://10.0.2.2:4000
```

- Android emulator: `http://10.0.2.2:4000`
- Asli phone (same WiFi): apne computer ka IP, misal `http://192.168.1.10:4000`
- Live server: `https://api.aapkidomain.com`

APK banana:

```bash
flutter build apk --release --dart-define=API_URL=https://api.aapkidomain.com
```

## 3. Kya kya chal raha hai

| Hissa | Status |
| --- | --- |
| Phone OTP login, guest login | Chal raha hai (SMS provider lagana baqi) |
| Home: My / Popular / New, country filter, ranking banner | Chal raha hai |
| Room banana, 15 seats, seat lena/chhorna, lock, mute, kick, block | Chal raha hai |
| Room chat, dice, entry message, online count (live) | Chal raha hai |
| Voice (Agora), bolne wale ki seat par ring | Agora keys ke baad chalega |
| Room info, settings, password lock, admins (100 tak), block list | Chal raha hai |
| Gifts (aik ya kai logon ko), coins kat-te hain, diamonds milte hain | Chal raha hai |
| Wealth / Charm level, daily/weekly ranking | Chal raha hai |
| SVIP 1-8 khareedna ya bhejna, Queen | Chal raha hai |
| Messages (1-to-1), pinned, unread, system messages | Chal raha hai |
| Super Admin / BD / Agency / Host chain, weekly data | Chal raha hai |
| Send Welcome Gift (weekly points) | Chal raha hai |
| Coins recharge (Google Play / App Store) | App mein laga hua hai; server par store verification baqi |
| Lucky gifts | Code mein hai, lekin band (`LUCKY_GIFTS_ENABLED=false`) |
| Salary bill, USDT payment | Abhi nahi (qanooni mashwara pehle) |
| Mini-games, Family, Moments feed, Store/frames/cars | Agla phase |

## 4. Live karne se pehle zaroori

1. `.env` mein `JWT_SECRET` lamba random rakhein.
2. Production mein PostgreSQL: `docker compose up -d` (server folder mein), ya `DB_CLIENT=pg` aur `DATABASE_URL` set karein.
3. SMS provider lagayein (`src/app.js` mein `defaultSendSms`).
4. Google Play / App Store purchase verification lagayein (`src/routes/wallet.js` mein TODO). Iske baghair coins recharge server mana kar dega, taake koi muft coins na le sake.
5. Privacy policy, terms, report/block, aur 24 ghante moderation.
6. Lucky gifts sirf qanooni mashwara ke baad on karein.
