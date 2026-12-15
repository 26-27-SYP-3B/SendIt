import { createSessionVerifier } from './auth.js';
import { createSocialServer } from './server.js';
import { SocialStore } from './store.js';

const issuer = new URL(process.env.CLERK_ISSUER ?? '');
if (issuer.protocol !== 'https:' || issuer.href !== issuer.origin + '/') {
  throw new Error('CLERK_ISSUER must be the HTTPS origin of the Clerk Frontend API.');
}

const store = new SocialStore(process.env.SENDIT_DB_PATH ?? 'sendit.sqlite');
const port = Number(process.env.PORT ?? 3000);
createSocialServer({
  store,
  verifySession: createSessionVerifier(issuer.origin),
  rides: store.createRideStore(),
})
  .listen(port, process.env.HOST ?? '127.0.0.1', () => {
    console.log(`SendIt social service listening on port ${port}`);
  });
