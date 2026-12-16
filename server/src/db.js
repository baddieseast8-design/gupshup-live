import knexFactory from 'knex';
import pg from 'pg';

// Postgres sends BIGINT and NUMERIC as strings; our values fit in a JS number.
pg.types.setTypeParser(20, (v) => (v === null ? null : Number(v)));
pg.types.setTypeParser(1700, (v) => (v === null ? null : Number(v)));
import { env, SEAT_COUNT } from './config.js';

export function makeDb(overrides = {}) {
  const client = overrides.client || env.dbClient;
  const connection = overrides.connection || env.databaseUrl;
  if (client === 'pg') {
    const ssl = /sslmode=require/.test(String(connection)) ? { rejectUnauthorized: false } : undefined;
    return knexFactory({ client: 'pg', connection: ssl ? { connectionString: connection, ssl } : connection, pool: { min: 0, max: 10 } });
  }
  return knexFactory({
    client: 'better-sqlite3',
    connection: { filename: connection },
    useNullAsDefault: true,
  });
}

export async function migrate(db) {
  const has = (t) => db.schema.hasTable(t);
  if (!(await has('users'))) {
    await db.schema.createTable('users', (t) => {
      t.increments('id');
      t.bigInteger('sid').unique().notNullable();
      t.string('phone').unique();
      t.string('device_id').unique();
      t.string('name').notNullable();
      t.string('avatar');
      t.string('gender').defaultTo('');
      t.string('country').defaultTo('PK');
      t.string('bio').defaultTo('');
      t.bigInteger('coins').notNullable().defaultTo(0);
      t.bigInteger('diamonds').notNullable().defaultTo(0);
      t.bigInteger('wealth_exp').notNullable().defaultTo(0);
      t.bigInteger('charm_exp').notNullable().defaultTo(0);
      t.string('role').notNullable().defaultTo('user'); // user | host | agency | bd | superadmin | reseller
      t.integer('agency_id').references('users.id');
      t.integer('bd_id').references('users.id');
      t.integer('created_by').references('users.id');
      t.integer('svip_level').notNullable().defaultTo(0);
      t.timestamp('svip_until');
      t.timestamp('queen_until');
      t.boolean('banned').notNullable().defaultTo(false);
      t.timestamp('created_at').defaultTo(db.fn.now());
    });
  }
  if (!(await has('otp_codes'))) {
    await db.schema.createTable('otp_codes', (t) => {
      t.string('phone').primary();
      t.string('code').notNullable();
      t.bigInteger('expires_at').notNullable();
      t.integer('tries').notNullable().defaultTo(0);
    });
  }
  if (!(await has('follows'))) {
    await db.schema.createTable('follows', (t) => {
      t.integer('follower_id').notNullable().references('users.id');
      t.integer('followee_id').notNullable().references('users.id');
      t.timestamp('created_at').defaultTo(db.fn.now());
      t.primary(['follower_id', 'followee_id']);
    });
  }
  if (!(await has('profile_visits'))) {
    await db.schema.createTable('profile_visits', (t) => {
      t.integer('visitor_id').notNullable().references('users.id');
      t.integer('user_id').notNullable().references('users.id');
      t.boolean('seen').notNullable().defaultTo(false);
      t.timestamp('created_at').defaultTo(db.fn.now());
      t.primary(['visitor_id', 'user_id']);
    });
  }
  if (!(await has('rooms'))) {
    await db.schema.createTable('rooms', (t) => {
      t.increments('id');
      t.bigInteger('rid').unique().notNullable();
      t.integer('owner_id').notNullable().unique().references('users.id');
      t.string('title').notNullable();
      t.string('cover');
      t.text('announcement').defaultTo('');
      t.string('country').defaultTo('PK');
      t.string('theme').defaultTo('night');
      t.string('password_hash');
      t.boolean('emojis_on').notNullable().defaultTo(false);
      t.boolean('dice_on').notNullable().defaultTo(true);
      t.bigInteger('exp').notNullable().defaultTo(0);
      t.bigInteger('total_gifts').notNullable().defaultTo(0);
      t.timestamp('created_at').defaultTo(db.fn.now());
    });
  }
  if (!(await has('room_seats'))) {
    await db.schema.createTable('room_seats', (t) => {
      t.integer('room_id').notNullable().references('rooms.id');
      t.integer('seat_no').notNullable();
      t.integer('user_id').references('users.id');
      t.boolean('locked').notNullable().defaultTo(false);
      t.boolean('muted').notNullable().defaultTo(false);
      t.primary(['room_id', 'seat_no']);
    });
  }
  if (!(await has('room_admins'))) {
    await db.schema.createTable('room_admins', (t) => {
      t.integer('room_id').notNullable().references('rooms.id');
      t.integer('user_id').notNullable().references('users.id');
      t.primary(['room_id', 'user_id']);
    });
  }
  if (!(await has('room_blocks'))) {
    await db.schema.createTable('room_blocks', (t) => {
      t.integer('room_id').notNullable().references('rooms.id');
      t.integer('user_id').notNullable().references('users.id');
      t.primary(['room_id', 'user_id']);
    });
  }
  if (!(await has('room_follows'))) {
    await db.schema.createTable('room_follows', (t) => {
      t.integer('room_id').notNullable().references('rooms.id');
      t.integer('user_id').notNullable().references('users.id');
      t.primary(['room_id', 'user_id']);
    });
  }
  if (!(await has('room_visits'))) {
    await db.schema.createTable('room_visits', (t) => {
      t.integer('room_id').notNullable().references('rooms.id');
      t.integer('user_id').notNullable().references('users.id');
      t.string('day').notNullable();
      t.primary(['room_id', 'user_id', 'day']);
    });
  }
  if (!(await has('gift_txn'))) {
    await db.schema.createTable('gift_txn', (t) => {
      t.increments('id');
      t.integer('sender_id').notNullable().references('users.id');
      t.integer('receiver_id').notNullable().references('users.id');
      t.integer('room_id').references('rooms.id');
      t.string('gift_id').notNullable();
      t.integer('qty').notNullable();
      t.bigInteger('coins').notNullable();
      t.bigInteger('diamonds').notNullable();
      t.bigInteger('win').notNullable().defaultTo(0);
      t.bigInteger('created_ms').notNullable();
      t.index(['created_ms']);
    });
  }
  if (!(await has('wallet_txn'))) {
    await db.schema.createTable('wallet_txn', (t) => {
      t.increments('id');
      t.integer('user_id').notNullable().references('users.id');
      t.string('currency').notNullable(); // coins | diamonds
      t.string('type').notNullable(); // recharge | gift_send | gift_receive | svip | transfer | reward | lucky_win | welcome
      t.bigInteger('amount').notNullable();
      t.bigInteger('balance_after').notNullable();
      t.string('ref').defaultTo('');
      t.bigInteger('created_ms').notNullable();
    });
  }
  if (!(await has('purchases'))) {
    await db.schema.createTable('purchases', (t) => {
      t.string('order_id').primary(); // store order id, prevents double credit
      t.integer('user_id').notNullable().references('users.id');
      t.string('platform').notNullable();
      t.string('product_id').notNullable();
      t.bigInteger('coins').notNullable();
      t.bigInteger('created_ms').notNullable();
    });
  }
  if (!(await has('messages'))) {
    await db.schema.createTable('messages', (t) => {
      t.increments('id');
      t.integer('from_id').notNullable().references('users.id');
      t.integer('to_id').notNullable().references('users.id');
      t.string('type').notNullable().defaultTo('text'); // text | system | gift | image
      t.text('body').notNullable();
      t.boolean('read').notNullable().defaultTo(false);
      t.bigInteger('created_ms').notNullable();
      t.index(['to_id', 'read']);
    });
  }
  if (!(await has('pinned_chats'))) {
    await db.schema.createTable('pinned_chats', (t) => {
      t.integer('user_id').notNullable().references('users.id');
      t.integer('peer_id').notNullable().references('users.id');
      t.primary(['user_id', 'peer_id']);
    });
  }
  if (!(await has('welcome_points'))) {
    await db.schema.createTable('welcome_points', (t) => {
      t.integer('user_id').notNullable().references('users.id');
      t.string('week').notNullable();
      t.bigInteger('used').notNullable().defaultTo(0);
      t.primary(['user_id', 'week']);
    });
  }
  if (!(await has('inventory'))) {
    await db.schema.createTable('inventory', (t) => {
      t.increments('id');
      t.integer('user_id').notNullable().references('users.id');
      t.string('kind').notNullable(); // car | frame
      t.string('item_id').notNullable();
      t.bigInteger('until_ms').notNullable();
    });
  }
  if (!(await has('reports'))) {
    await db.schema.createTable('reports', (t) => {
      t.increments('id');
      t.integer('reporter_id').notNullable().references('users.id');
      t.string('target_type').notNullable();
      t.integer('target_id').notNullable();
      t.text('reason').notNullable();
      t.string('status').notNullable().defaultTo('open');
      t.bigInteger('created_ms').notNullable();
    });
  }
  if (!(await has('mic_sessions'))) {
    await db.schema.createTable('mic_sessions', (t) => {
      t.increments('id');
      t.integer('user_id').notNullable().references('users.id');
      t.integer('room_id').notNullable().references('rooms.id');
      t.bigInteger('start_ms').notNullable();
      t.bigInteger('end_ms');
    });
  }
  await addColumns(db);
}

export async function addColumns(db) {
  const add = async (table, col, fn) => {
    if (!(await db.schema.hasColumn(table, col))) await db.schema.alterTable(table, (t) => fn(t));
  };
  await add('users', 'beans', (t) => t.bigInteger('beans').notNullable().defaultTo(0));
  await add('users', 'reseller_type', (t) => t.string('reseller_type')); // private | public | null
  await add('users', 'reseller_bond_usd', (t) => t.decimal('reseller_bond_usd', 12, 2).notNullable().defaultTo(0));
  await add('users', 'reseller_suspended', (t) => t.boolean('reseller_suspended').notNullable().defaultTo(false));
  await add('users', 'reseller_cancelled_ms', (t) => t.bigInteger('reseller_cancelled_ms'));
  await add('users', 'frame_id', (t) => t.string('frame_id'));
  await add('users', 'panel_hash', (t) => t.string('panel_hash')); // owner/official web panel password
  await add('users', 'phone_panel', (t) => t.string('phone_panel'));
  await add('users', 'frame_until', (t) => t.bigInteger('frame_until'));
  await add('users', 'ride_id', (t) => t.string('ride_id'));
  await add('users', 'ride_until', (t) => t.bigInteger('ride_until'));
  const mk = async (name, fn) => {
    if (!(await db.schema.hasTable(name))) await db.schema.createTable(name, fn);
  };
  // daily check-in and tasks
  await mk('checkins', (t) => {
    t.integer('user_id').notNullable();
    t.string('day', 10).notNullable();
    t.integer('streak').notNullable();
    t.bigInteger('coins').notNullable().defaultTo(0);
    t.primary(['user_id', 'day']);
  });
  await mk('task_claims', (t) => {
    t.integer('user_id').notNullable();
    t.string('day', 10).notNullable();
    t.string('task_id', 30).notNullable();
    t.primary(['user_id', 'day', 'task_id']);
  });
  // moments
  await mk('moments', (t) => {
    t.increments('id');
    t.integer('user_id').notNullable().index();
    t.text('text').notNullable().defaultTo('');
    t.text('image'); // data URL (jpeg), served through /moments/:id/image
    t.integer('likes').notNullable().defaultTo(0);
    t.integer('comments').notNullable().defaultTo(0);
    t.bigInteger('created_ms').notNullable().index();
  });
  await mk('moment_likes', (t) => {
    t.integer('moment_id').notNullable();
    t.integer('user_id').notNullable();
    t.primary(['moment_id', 'user_id']);
  });
  await mk('moment_comments', (t) => {
    t.increments('id');
    t.integer('moment_id').notNullable().index();
    t.integer('user_id').notNullable();
    t.string('text', 300).notNullable();
    t.bigInteger('created_ms').notNullable();
  });
  // uploaded profile pictures (jpeg / png / animated gif / webp), served by /avatars/:sid
  await mk('user_avatars', (t) => {
    t.integer('user_id').primary();
    t.string('mime', 20).notNullable();
    t.text('data').notNullable(); // base64
    t.bigInteger('updated_ms').notNullable();
  });
  // first frame of an animated photo, shown once the owner is no longer SVIP6+
  await add('user_avatars', 'still_mime', (t) => t.string('still_mime', 20));
  await add('user_avatars', 'still_data', (t) => t.text('still_data'));
  // special (VIP) ID numbers the owner hands out; shown instead of the SID
  await add('users', 'pretty_id', (t) => t.bigInteger('pretty_id').unique());
  await add('users', 'pretty_style', (t) => t.string('pretty_style', 12));
  await add('users', 'pretty_until', (t) => t.timestamp('pretty_until', { useTz: true }));
  // owner settings (lucky gifts on/off, broadcast limits)
  await mk('app_settings', (t) => {
    t.string('key', 40).primary();
    t.text('value').notNullable();
  });
  // lucky bags dropped in rooms
  await mk('lucky_bags', (t) => {
    t.increments('id');
    t.integer('room_id').notNullable().index();
    t.integer('sender_id').notNullable();
    t.bigInteger('total_coins').notNullable();
    t.integer('parts').notNullable();
    t.bigInteger('remaining_coins').notNullable();
    t.integer('remaining_parts').notNullable();
    t.bigInteger('created_ms').notNullable();
    t.bigInteger('opens_ms').notNullable();
    t.bigInteger('expires_ms').notNullable().index();
    t.boolean('settled').notNullable().defaultTo(false);
  });
  await mk('lucky_bag_grabs', (t) => {
    t.integer('bag_id').notNullable();
    t.integer('user_id').notNullable();
    t.bigInteger('coins').notNullable();
    t.bigInteger('created_ms').notNullable();
    t.primary(['bag_id', 'user_id']);
  });
  // banner pictures uploaded from the control room, served by /banners/:id
  await mk('banner_images', (t) => {
    t.increments('id');
    t.string('mime', 20).notNullable();
    t.text('data').notNullable();
    t.bigInteger('created_ms').notNullable();
  });
  // room extras: seat layout, mic approval, cover photo, gift log for walls and rankings
  await add('rooms', 'seat_count', (t) => t.integer('seat_count').notNullable().defaultTo(15));
  // room staff: owner > supervisor (5 per room) > admin (200 per room)
  await add('room_admins', 'role', (t) => t.string('role', 12).notNullable().defaultTo('admin'));
  // kicked out for a while, and muted in chat for a while
  await mk('room_kicks', (t) => {
    t.integer('room_id').notNullable().references('rooms.id');
    t.integer('user_id').notNullable().references('users.id');
    t.bigInteger('until_ms').notNullable();
    t.primary(['room_id', 'user_id']);
  });
  await mk('room_silences', (t) => {
    t.integer('room_id').notNullable().references('rooms.id');
    t.integer('user_id').notNullable().references('users.id');
    t.bigInteger('until_ms').notNullable();
    t.primary(['room_id', 'user_id']);
  });
  await add('room_seats', 'mute_by', (t) => t.string('mute_by', 8)); // self | admin
  await add('rooms', 'mic_mode', (t) => t.string('mic_mode', 12).notNullable().defaultTo('free'));
  await mk('room_covers', (t) => {
    t.integer('room_id').primary().references('rooms.id');
    t.string('mime', 20).notNullable();
    t.text('data').notNullable();
    t.bigInteger('updated_ms').notNullable();
  });
  await mk('room_gift_log', (t) => {
    t.increments('id');
    t.integer('room_id').notNullable().references('rooms.id');
    t.integer('from_id').notNullable().references('users.id');
    t.integer('to_id').notNullable().references('users.id');
    t.string('gift_id', 40).notNullable();
    t.integer('qty').notNullable();
    t.bigInteger('coins').notNullable();
    t.bigInteger('created_ms').notNullable();
    t.index(['room_id', 'created_ms']);
    t.index(['created_ms']);
  });
  // families
  await mk('families', (t) => {
    t.increments('id');
    t.bigInteger('fid').unique().notNullable();
    t.string('name', 24).unique().notNullable();
    t.string('badge', 6).notNullable();
    t.string('slogan', 80).notNullable().defaultTo('');
    t.integer('owner_id').notNullable();
    t.bigInteger('created_ms').notNullable();
  });
  await add('users', 'family_id', (t) => t.integer('family_id'));
  await add('users', 'family_role', (t) => t.string('family_role'));
  await add('users', 'family_badge', (t) => t.string('family_badge'));

  if (!(await db.schema.hasTable('offers'))) {
    await db.schema.createTable('offers', (t) => {
      t.increments('id');
      t.string('title').notNullable();
      t.string('subtitle').notNullable().defaultTo('');
      t.string('badge').notNullable().defaultTo('');
      t.string('colors').notNullable().defaultTo('#6D3FE0,#E5487D');
      t.string('action').notNullable().defaultTo('none'); // recharge | bundle | store | svip | none
      t.string('target').notNullable().defaultTo('');
      t.integer('sort').notNullable().defaultTo(0);
      t.boolean('active').notNullable().defaultTo(true);
    });
    const { DEFAULT_OFFERS } = await import('./config.js');
    await db('offers').insert(DEFAULT_OFFERS.map(({ image, ...o }) => o));
  }
  // banner images for the home slider (added later): fill the defaults once
  if (!(await db.schema.hasColumn('offers', 'image'))) {
    await db.schema.alterTable('offers', (t) => t.string('image'));
    const { DEFAULT_OFFERS } = await import('./config.js');
    for (const o of DEFAULT_OFFERS) {
      const n = await db('offers').where({ title: o.title }).update({ image: o.image });
      if (!n) await db('offers').insert(o);
    }
  }
  // the app went English: rename the slider offers that still carry the old default text
  const OLD_OFFER_TITLES = {
    'Pehli recharge par double gold': 0, 'Shahi hafta bundle': 1, 'Naye frames aa gaye': 2, 'SVIP le kar muft sawari': 3,
    'PK battle': 4, 'Apni family banayein': 5, 'Rozana inaam': 6,
  };
  {
    const { DEFAULT_OFFERS } = await import('./config.js');
    for (const [old, i] of Object.entries(OLD_OFFER_TITLES)) {
      const o = DEFAULT_OFFERS[i];
      const q = db('offers').where({ title: old });
      if (old === 'PK battle') q.where({ subtitle: 'Laal ya Neela, apni team jitayein' });
      await q.update({ title: o.title, subtitle: o.subtitle, badge: o.badge });
    }
  }
  await add('purchases', 'kind', (t) => t.string('kind').notNullable().defaultTo('coins'));
  if (!(await db.schema.hasTable('settlements'))) {
    await db.schema.createTable('settlements', (t) => {
      t.increments('id');
      t.string('period_type').notNullable(); // week | month
      t.string('period_key').notNullable();
      t.integer('user_id').notNullable().references('users.id');
      t.string('kind').notNullable(); // host | agency | bd | superadmin | recruit
      t.decimal('usd', 12, 2).notNullable().defaultTo(0);
      t.bigInteger('coins').notNullable().defaultTo(0);
      t.bigInteger('beans').notNullable().defaultTo(0);
      t.text('details').notNullable().defaultTo('{}');
      t.string('status').notNullable().defaultTo('pending'); // pending | paid
      t.bigInteger('created_ms').notNullable();
      t.unique(['period_type', 'period_key', 'user_id', 'kind']);
    });
  }
  if (!(await db.schema.hasTable('reseller_sales'))) {
    await db.schema.createTable('reseller_sales', (t) => {
      t.increments('id');
      t.integer('reseller_id').notNullable().references('users.id');
      t.integer('buyer_id').notNullable().references('users.id');
      t.decimal('usd', 12, 2).notNullable();
      t.bigInteger('coins').notNullable();
      t.integer('rate').notNullable();
      t.bigInteger('fine').notNullable().defaultTo(0);
      t.bigInteger('created_ms').notNullable();
    });
  }
  if (!(await db.schema.hasTable('reseller_recharges'))) {
    await db.schema.createTable('reseller_recharges', (t) => {
      t.increments('id');
      t.integer('reseller_id').notNullable().references('users.id');
      t.decimal('usd', 12, 2).notNullable();
      t.bigInteger('coins').notNullable();
      t.bigInteger('beans').notNullable();
      t.string('tx_ref').notNullable().unique();
      t.integer('by_id').notNullable().references('users.id');
      t.bigInteger('created_ms').notNullable();
    });
  }
}

export async function ensureSeats(db, roomId) {
  const n = await db('room_seats').where({ room_id: roomId }).count({ c: '*' }).first();
  if (Number(n.c) >= SEAT_COUNT) return;
  const rows = [];
  for (let i = 1; i <= SEAT_COUNT; i++) rows.push({ room_id: roomId, seat_no: i, locked: false, muted: false });
  await db('room_seats').insert(rows).onConflict(['room_id', 'seat_no']).ignore();
}
