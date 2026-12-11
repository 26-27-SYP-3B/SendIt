import assert from 'node:assert/strict';
import { once } from 'node:events';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { createLocalJWKSet, exportJWK, generateKeyPair, SignJWT } from 'jose';
import { createSessionVerifier } from './auth.js';
import { createSocialServer } from './server.js';
import { HISTORY_LIMIT, SocialStore } from './store.js';

test('friendship and private chat across authenticated accounts', async (t) => {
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
  await api(anna, '/friends/user_anna', 'POST', undefined, 400);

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
  assert.equal((await api(ben, '/overview')).incoming[0].id, 'user_anna');
  assert.equal((await api(anna, '/overview')).outgoing[0].id, 'user_ben');
  await api(ben, '/friends/user_anna', 'POST', undefined, 409);
  await api(anna, '/friends/user_ben', 'PATCH', { accept: true }, 409);
  await api(anna, '/chat/user_ben', 'POST', { text: 'Hallo', clientId: 'draft' }, 403);
  await api(ben, '/friends/user_anna', 'PATCH', { accept: false });
  await nextEvent();
  assert.deepEqual((await api(ben, '/overview')).incoming, []);
  assert.deepEqual((await api(anna, '/overview')).outgoing, []);

  await api(anna, '/friends/user_ben', 'POST');
  await nextEvent();
  await api(ben, '/friends/user_anna', 'DELETE');
  assert.equal((await api(ben, '/overview')).incoming[0].id, 'user_anna');
  await api(anna, '/friends/user_ben', 'DELETE');
  await nextEvent();
  assert.deepEqual((await api(ben, '/overview')).incoming, []);
  assert.deepEqual((await api(anna, '/overview')).outgoing, []);

  await api(anna, '/friends/user_ben', 'POST');
  await nextEvent();
  await api(ben, '/friends/user_anna', 'PATCH', { accept: true });
  await nextEvent();
  assert.equal((await api(ben, '/overview')).friends[0].id, 'user_anna');
  await api(outsider, '/chat/user_anna', 'GET', undefined, 403);

  const message = { text: 'Hallo 🏍️', clientId: 'unique-draft' };
  await api(anna, '/chat/user_ben', 'POST', message);
  await nextEvent();
  await api(anna, '/chat/user_ben', 'POST', message);
  assert.equal((await api(ben, '/overview')).friends[0].unread, 1);
  assert.equal((await api(anna, '/overview')).friends[0].unread, 0);
  const history = await api(ben, '/chat/user_anna');
  assert.equal(history.length, 1);
  assert.equal(history[0].text, message.text);
  assert.equal((await api(ben, '/overview')).friends[0].unread, 1);

  await api(anna, '/chat/user_ben', 'POST', { text: 'Noch eine', clientId: 'second-draft' });
  await nextEvent();
  await api(ben, '/chat/user_anna/read', 'POST', { through: history[0].id });
  await nextEvent();
  assert.equal((await api(ben, '/overview')).friends[0].unread, 1);
  const updates = await api(ben, `/chat/user_anna?after=${history[0].id}`);
  assert.equal(updates.length, 1);
  await api(ben, '/chat/user_anna/read', 'POST', { through: updates[0].id });
  await nextEvent();
  assert.equal((await api(ben, '/overview')).friends[0].unread, 0);

  const reopened = new SocialStore(filename);
  try {
    assert.equal(reopened.messages('user_ben', 'user_anna', 0).length, 2);
    assert.equal(reopened.overview('user_ben').friends[0].unread, 0);
  } finally {
    reopened.close();
  }

  await api(ben, '/friends/user_anna', 'DELETE');
  await nextEvent();
  assert.deepEqual((await api(anna, '/overview')).friends, []);
  assert.deepEqual((await api(ben, '/overview')).friends, []);
  await api(ben, '/chat/user_anna', 'GET', undefined, 403);
  await api(anna, '/chat/user_ben', 'POST', { text: 'Hallo', clientId: 'removed' }, 403);
});

test('drivers need a profile before sending requests', () => {
  const store = new SocialStore(':memory:');
  try {
    store.saveDriver('user_anna', 'Anna');
    assert.throws(() => store.request('user_ghost', 'user_anna'), { code: 'profile_missing' });
    assert.throws(() => store.request('user_anna', 'user_ghost'), { code: 'driver_not_found' });
    assert.throws(() => store.db.prepare(`
      INSERT INTO friendships (first_id, second_id, requester) VALUES ('user_anna', 'user_x', 'user_anna')
    `).run(), /FOREIGN KEY/);
  } finally {
    store.close();
  }
});

test('opening a chat returns only the latest messages', () => {
  const store = new SocialStore(':memory:');
  try {
    store.saveDriver('user_anna', 'Anna');
    store.saveDriver('user_ben', 'Ben');
    store.request('user_anna', 'user_ben');
    store.respond('user_ben', 'user_anna', true);
    const total = HISTORY_LIMIT + 5;
    for (let i = 0; i < total; i++) {
      store.sendMessage('user_anna', 'user_ben', `draft-${i}`, `Nachricht ${i}`);
    }
    const latest = store.messages('user_ben', 'user_anna', 0);
    assert.equal(latest.length, HISTORY_LIMIT);
    assert.equal(latest.at(-1).text, `Nachricht ${total - 1}`);
    assert.equal(latest[0].text, 'Nachricht 5');
    assert.ok(latest.every((message, i) => i === 0 || message.id > latest[i - 1].id));
    assert.equal(store.messages('user_ben', 'user_anna', latest[0].id - 3).length, HISTORY_LIMIT + 2);
  } finally {
    store.close();
  }
});
