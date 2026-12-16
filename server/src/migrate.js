import { makeDb, migrate } from './db.js';

const db = makeDb();
await migrate(db);
console.log('Database ready');
await db.destroy();
