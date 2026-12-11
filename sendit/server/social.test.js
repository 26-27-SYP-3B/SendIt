import assert from 'node:assert/strict';
import { once } from 'node:events';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { createLocalJWKSet, exportJWK, generateKeyPair, SignJWT } from 'jose';
import { createSessionVerifier } from './auth.js';
import { createSocialServer } from './server.js';
import { SocialStore } from './store.js';

test('friendship lifecycle across authenticated accounts', async (t) => {
  const issuer = 'https://sendit.clerk.example';
  const { privateKey, publicKey } = await generateKeyPair('RS256', { extractable: true });
  const keys = createLocalJWKSet({ keys: [await exportJWK(publicKey)] });
  const verifySession = createSessionVerifier(issuer, keys);

  async function token(user, signingIssuer = issuer) {
    return new SignJWT({ sid: 'sess_sendit' })
      .setProtectedHeader({ alg: 'RS256' })
      .setIssuer(signingIssuer)
      .setSubject(user)
      .setExpirationTime('5m')
      .sign(privateKey);
  }

  const [anna, ben, outsider, invalid] = await Promise.all([
    token('user_anna'),
    token('user_ben'),
    token('user_outsider'),
    token('user_anna', 'https://different.clerk.example'),
  ]);

  const directory = mkdtempSync(join(tmpdir(), 'sendit-test-'));
  const filename = join(directory, 'test.sqlite');
  const store = new SocialStore(filename);
  const server = createSocialServer({ store, verifySession });
  server.listen(0, '127.0.0.1');
  t.after(() => {
    server.closeAllConnections();
    server.close();
    store.close();
    rmSync(directory, { recursive: true, force: true });
  });
  await once(server, 'listening');
  const base = `http://127.0.0.1:${server.address().port}`;

  async function api(actor, path, method = 'GET', body, expected = 200) {
    const headers = { 'Content-Type': 'application/json' };
    if (actor) headers.Authorization = `Bearer ${actor}`;
    const response = await fetch(base + path, { method, headers, body: JSON.stringify(body) });
    const data = await response.json();
    assert.equal(response.status, expected, JSON.stringify(data));
    return data;
  }

  await api(null, '/overview', 'GET', undefined, 401);
  await api(invalid, '/overview', 'GET', undefined, 401);
  await api(anna, '/driver', 'PUT', { name: 'Änna' });
  await api(ben, '/driver', 'PUT', { name: 'Ben' });
  await api(outsider, '/driver', 'PUT', { name: 'Chris' });
  assert.deepEqual(await api(ben, '/drivers?q=%C3%A4N'), [{ id: 'user_anna', name: 'Änna' }]);
  assert.deepEqual(await api(anna, '/drivers?q=%C3%A4n'), []);
  assert.deepEqual(await api(anna, '/drivers'), [
    { id: 'user_ben', name: 'Ben' },
    { id: 'user_outsider', name: 'Chris' },
  ]);
  await api(anna, '/friends/user_anna', 'POST', undefined, 400);
  await api(anna, '/friends/user_missing', 'POST', undefined, 404);
  await api(await token('user_new'), '/friends/user_ben', 'POST', undefined, 409);

  const stream = await fetch(base + '/events', {
    headers: { Authorization: `Bearer ${ben}` },
  });
  assert.equal(stream.status, 200);
  const reader = stream.body.getReader();
  t.after(() => reader.cancel());
  const nextEvent = async () => {
    const timeout = AbortSignal.timeout(2000);
    const next = reader.read();
    const event = await new Promise((resolve, reject) => {
      timeout.addEventListener('abort', () => reject(timeout.reason), { once: true });
      next.then(resolve, reject);
    });
    assert.equal(Buffer.from(event.value).toString(), '{}\n');
  };
  await nextEvent();

  await api(anna, '/friends/user_ben', 'POST');
  await nextEvent();
  await Promise.all([
    api(anna, '/friends/user_ben', 'POST'),
    api(anna, '/friends/user_ben', 'POST'),
  ]);
  assert.equal((await api(ben, '/overview')).incoming.length, 1);
  const firstRequest = (await api(ben, '/overview')).incoming[0];
  assert.equal(firstRequest.id, 'user_anna');
  assert.match(firstRequest.relationshipId, /^[0-9a-f]{32}$/);
  const earlierRequest = `/friends/user_anna/${firstRequest.relationshipId}`;
  const senderRequest = `/friends/user_ben/${firstRequest.relationshipId}`;
  assert.equal((await api(anna, '/overview')).outgoing[0].id, 'user_ben');
  for (const actor of [anna, ben]) {
    assert.deepEqual((await api(actor, '/overview')).discoverable, [
      { id: 'user_outsider', name: 'Chris' },
    ]);
  }
  await api(ben, '/friends/user_anna', 'POST', undefined, 409);
  await api(anna, senderRequest, 'PATCH', { accept: true }, 409);
  await api(outsider, earlierRequest, 'PATCH', { accept: true }, 409);
  await api(anna, senderRequest, 'DELETE');
  assert.equal((await api(ben, '/overview')).incoming.length, 1);
  await api(ben, earlierRequest, 'PATCH', { accept: false });
  await nextEvent();
  assert.deepEqual((await api(ben, '/overview')).incoming, []);
  assert.deepEqual((await api(anna, '/overview')).outgoing, []);
  assert.equal((await api(anna, '/overview')).discoverable[0].id, 'user_ben');

  await api(anna, '/friends/user_ben', 'POST');
  await nextEvent();
  const newRequest = (await api(ben, '/overview')).incoming[0];
  const currentRequest = `/friends/user_anna/${newRequest.relationshipId}`;
  assert.notEqual(newRequest.relationshipId, firstRequest.relationshipId);
  await api(ben, earlierRequest, 'PATCH', { accept: false }, 409);
  await api(ben, earlierRequest, 'PATCH', { accept: true }, 409);
  assert.deepEqual((await api(ben, '/overview')).incoming, [newRequest]);
  await api(ben, currentRequest, 'PATCH', { accept: true });
  await nextEvent();
  await api(ben, currentRequest, 'PATCH', { accept: true });
  assert.equal((await api(ben, '/overview')).friends[0].id, 'user_anna');

  assert.equal((await api(anna, '/overview')).friends[0].id, 'user_ben');
  assert.deepEqual(await api(anna, '/drivers'), [{ id: 'user_outsider', name: 'Chris' }]);
  assert.deepEqual(await api(anna, '/drivers?q=ben'), [{ id: 'user_ben', name: 'Ben' }]);
  assert.deepEqual((await api(outsider, '/overview')).friends, []);

  const reopened = new SocialStore(filename);
  try {
    assert.equal(reopened.overview('user_ben').friends[0].id, 'user_anna');
  } finally {
    reopened.close();
  }

  await api(ben, earlierRequest, 'DELETE', undefined, 409);
  assert.equal((await api(ben, '/overview')).friends.length, 1);
  await api(ben, currentRequest, 'DELETE');
  await nextEvent();
  assert.deepEqual((await api(anna, '/overview')).friends, []);
  assert.deepEqual((await api(ben, '/overview')).friends, []);
});

test('preserves pending and accepted friendships when adding relationship IDs', (t) => {
  const directory = mkdtempSync(join(tmpdir(), 'sendit-migration-'));
  t.after(() => rmSync(directory, { recursive: true, force: true }));
  const filename = join(directory, 'test.sqlite');
  const oldStore = new SocialStore(filename);
  try {
    oldStore.saveDriver('user_anna', 'Anna');
    oldStore.saveDriver('user_ben', 'Ben');
    oldStore.saveDriver('user_chris', 'Chris');
    oldStore.request('user_anna', 'user_ben');
    const [request] = oldStore.overview('user_ben').incoming;
    oldStore.respond('user_ben', 'user_anna', request.relationshipId, true);
    oldStore.request('user_ben', 'user_chris');
    oldStore.db.exec('ALTER TABLE friendships DROP COLUMN relationship_id');
  } finally {
    oldStore.close();
  }

  const migrated = new SocialStore(filename);
  try {
    const [friend] = migrated.overview('user_ben').friends;
    const [pending] = migrated.overview('user_chris').incoming;
    assert.equal(friend.id, 'user_anna');
    assert.equal(pending.id, 'user_ben');
    assert.match(friend.relationshipId, /^[0-9a-f]{32}$/);
    assert.match(pending.relationshipId, /^[0-9a-f]{32}$/);
    assert.notEqual(friend.relationshipId, pending.relationshipId);
    assert.equal(migrated.respond('user_chris', 'user_ben', pending.relationshipId, true), true);
  } finally {
    migrated.close();
  }
});
