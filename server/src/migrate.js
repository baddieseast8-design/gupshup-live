import { makeDb, migrate } from './db.js';

const db = makeDb();
await migrate(db);
console.log('Database tayyar');
await db.destroy();
