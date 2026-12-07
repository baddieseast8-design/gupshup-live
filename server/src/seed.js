// Creates a Super Admin account and a few demo rooms.
// Usage: SUPERADMIN_PHONE=+923001234567 npm run seed
import { makeDb, migrate, ensureSeats } from './db.js';
import { uniqueNumber } from './util.js';

const db = makeDb();
await migrate(db);

const phone = process.env.SUPERADMIN_PHONE;
if (!phone) {
  console.error('SUPERADMIN_PHONE set karein, misal: SUPERADMIN_PHONE=+923001234567 npm run seed');
  process.exit(1);
}
let admin = await db('users').where({ phone }).first();
if (!admin) {
  const sid = await uniqueNumber(db, 'users', 'sid', 8);
  await db('users').insert({ sid, phone, name: 'Gupshup Admin', role: 'superadmin', coins: 0 });
  admin = await db('users').where({ phone }).first();
} else {
  await db('users').where({ id: admin.id }).update({ role: 'superadmin' });
}
console.log(`Super Admin: SID ${admin.sid} (phone ${phone})`);

if (process.env.DEMO_ROOMS === 'true') {
  const titles = ['Chai Gupshup', 'Raat ki baatein', 'Shayari Mehfil', '5 Star Club'];
  for (const title of titles) {
    const sid = await uniqueNumber(db, 'users', 'sid', 8);
    await db('users').insert({ sid, name: `${title.split(' ')[0]} Host`, role: 'user', coins: 0 });
    const owner = await db('users').where({ sid }).first();
    const rid = await uniqueNumber(db, 'rooms', 'rid', 6);
    await db('rooms').insert({ rid, owner_id: owner.id, title, announcement: `Welcome to ${title}`, country: 'PK' });
    const room = await db('rooms').where({ rid }).first();
    await ensureSeats(db, room.id);
  }
  console.log('Demo rooms ban gaye');
}
await db.destroy();
