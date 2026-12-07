import { createApp } from './app.js';
import { env } from './config.js';

const { server } = await createApp();
server.listen(env.port, () => console.log(`Gupshup Live server on :${env.port}`));
