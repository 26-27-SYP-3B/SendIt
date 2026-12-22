import assert from 'node:assert/strict';
import { generateKeyPairSync, randomBytes, sign } from 'node:crypto';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { once } from 'node:events';
import { DatabaseSync } from 'node:sqlite';
import { test } from 'node:test';
import { createLocalJWKSet } from 'jose';
import { createSessionVerifier } from './auth.js';
import { createSocialServer } from './server.js';
import { SocialStore } from './store.js';

const issuer = 'https://sendit-test.clerk.accounts.dev';
const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const verifySession = createSessionVerifier(issuer, createLocalJWKSet({
  keys: [{ ...publicKey.export({ format: 'jwk' }), kid: 'test-key' }],
}));
const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');

function token(user, claims = {}) {
  const now = Math.floor(Date.now() / 1000);
  const header = encode({
    alg: 'RS256', typ: 'JWT', kid: 'test-key',
  });
  const payload = encode({
    sub: user, sid: 'sess_test', iss: issuer, iat: now, nbf: now, exp: now + 60,
    ...claims,
  });
  const unsigned = `${header}.${payload}`;
  return `${unsigned}.${sign('RSA-SHA256', Buffer.from(unsigned), privateKey).toString('base64url')}`;
}

async function startApi(t, database = ':memory:') {
  const store = new SocialStore(database);
  const server = createSocialServer({ store, verifySession, rides: store.createRideStore() });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    await new Promise((resolve) => server.close(resolve));
    store.close();
  });

  return async (user, path, method = 'GET', body) => {
    const headers = {};
    if (user) headers.Authorization = `Bearer ${token(user)}`;
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    const response = await fetch(`http://127.0.0.1:${server.address().port}${path}`, {
      method, headers, body: JSON.stringify(body),
    });
    assert.equal(response.headers.get('cache-control'), 'no-store');
    return { status: response.status, body: await response.json() };
  };
}

const owner = 'user_Organisator';
const friend = 'user_Freund';
const member = 'user_Mitglied';
const stranger = 'user_Gast';

const draft = (fields = {}) => ({
  id: randomBytes(16).toString('hex'),
  title: '  Mühlviertelrunde  ',
  departure: Date.now() + 60 * 60 * 1000,
  meetingPoint: { lat: 48.305, lng: 14.286 },
  visibility: 'public',
  ...fields,
});

test('Clerk-Authentifizierung verlangt ein signiertes, aktives Session-Token dieser Instanz', async () => {
  assert.equal((await verifySession(token(owner))).user, owner);
  const valid = token(owner).split('.');
  valid[1] = encode({ sub: stranger });
  for (const value of [
    'abc',
    valid.join('.'),
    token(owner, { sid: null }),
    token(owner, { sts: 'pending' }),
    token(owner, { exp: 1 }),
    token(owner, { iss: 'https://other.clerk.accounts.dev' }),
  ]) {
    await assert.rejects(verifySession(value));
  }
});

test('Pflichtfelder, Koordinaten, Sichtbarkeit und Gruppenzugehörigkeit werden geprüft', async (t) => {
  const request = await startApi(t);
  assert.equal((await request(null, '/rides')).status, 401);
  assert.equal((await request(null, '/rides', 'POST', draft())).status, 401);

  for (const fields of [
    { title: '   ' }, { departure: undefined }, { departure: 0 },
    { meetingPoint: undefined }, { meetingPoint: { lat: 100, lng: 14 } },
    { visibility: 'unknown' }, { visibility: 'group' },
    { route: { points: [] } },
    { description: 123 }, { description: 'a'.repeat(1001) },
    { maxParticipants: 0 }, { maxParticipants: -1 }, { maxParticipants: 1.5 },
    { maxParticipants: '3' }, { maxParticipants: Number.MAX_SAFE_INTEGER + 1 },
    { ridingStyle: 'unknown' },
  ]) {
    assert.equal((await request(owner, '/rides', 'POST', draft(fields))).status, 400);
  }

  const group = await request(member, '/groups', 'POST', { name: 'Mittwochsrunde' });
  assert.equal(group.status, 201);
  assert.equal((await request(owner, '/rides', 'POST', draft({
    visibility: 'group', groupId: group.body.id,
  }))).status, 403);
  assert.deepEqual((await request(owner, '/rides')).body, []);
});

test('Öffentliche Ausfahrt mit Route ist geräteübergreifend abrufbar und Beitritt ist idempotent', async (t) => {
  const request = await startApi(t);
  const route = {
    name: 'Donaurunde',
    points: [{ lat: 48.305, lng: 14.286 }, { lat: 48.32, lng: 14.29 }],
    distanceMeters: 1700,
    durationSeconds: 680,
  };
  const ride = draft({ route, ownerId: stranger });
  const saves = await Promise.all([
    request(owner, '/rides', 'POST', ride), request(owner, '/rides', 'POST', ride),
  ]);
  assert.ok(saves.every(({ status, body }) => status === 201 && body.isOwner));
  const feed = (await request(stranger, '/rides')).body;
  assert.equal(feed.length, 1);
  assert.equal(feed[0].title, 'Mühlviertelrunde');
  assert.equal(feed[0].departure, ride.departure);
  assert.deepEqual(feed[0].meetingPoint, ride.meetingPoint);
  assert.deepEqual(feed[0].route, route);
  assert.equal(feed[0].isOwner, false);
  assert.equal(feed[0].description, null);
  assert.equal(feed[0].maxParticipants, null);
  assert.equal(feed[0].ridingStyle, null);

  const path = `/rides/${ride.id}/join`;
  assert.equal((await request(owner, path, 'POST')).status, 409);
  for (let i = 0; i < 2; i++) {
    const joined = await request(stranger, path, 'POST');
    assert.equal(joined.status, 200);
    assert.equal(joined.body.joined, true);
    assert.equal(joined.body.participantCount, 1);
  }
  assert.equal((await request(owner, '/rides')).body[0].participantCount, 1);
});

test('Optionale Angaben werden gespeichert und das Teilnehmerlimit wird auch bei gleichzeitigen Anmeldungen eingehalten', async (t) => {
  const request = await startApi(t);
  const ride = draft({
    description: '  Kaffeepause in Freistadt  ',
    maxParticipants: 1,
    ridingStyle: 'relaxed',
  });
  const created = await request(owner, '/rides', 'POST', ride);
  assert.equal(created.status, 201);
  assert.equal(created.body.description, 'Kaffeepause in Freistadt');
  assert.equal(created.body.maxParticipants, 1);
  assert.equal(created.body.ridingStyle, 'relaxed');
  assert.equal(created.body.route, null);

  const users = [friend, stranger];
  const path = `/rides/${ride.id}/join`;
  const results = await Promise.all(users.map((user) => request(user, path, 'POST')));
  assert.deepEqual(results.map(({ status }) => status).sort(), [200, 409]);
  const accepted = users[results.findIndex(({ status }) => status === 200)];
  const retry = await request(accepted, path, 'POST');
  assert.equal(retry.status, 200);
  assert.equal(retry.body.participantCount, 1);
  assert.equal(retry.body.joined, true);
  assert.equal(retry.body.ridingStyle, 'relaxed');

  const [listed] = (await request(owner, '/rides')).body;
  assert.equal(listed.description, 'Kaffeepause in Freistadt');
  assert.equal(listed.maxParticipants, 1);
  assert.equal(listed.participantCount, 1);
});

test('Freundes- und Gruppenausfahrten sind ausschließlich für den aktuellen Empfängerkreis sichtbar', async (t) => {
  const request = await startApi(t);
  const group = (await request(owner, '/groups', 'POST', { name: 'Runde 1' })).body;
  const secondGroup = (await request(owner, '/groups', 'POST', { name: 'Runde 2' })).body;
  for (const user of [owner, friend]) {
    assert.equal((await request(user, '/driver', 'PUT', { name: user })).status, 200);
  }
  assert.equal((await request(owner, `/friends/${friend}`, 'POST')).status, 200);

  const groupCode = (await request(owner, '/invites', 'POST', { groupId: group.id })).body.code;
  assert.equal((await request(member, '/invites/redeem', 'POST', { code: groupCode })).status, 200);
  assert.equal((await request(member, '/invites', 'POST', { groupId: group.id })).status, 403);
  assert.deepEqual((await request(member, '/groups')).body, [{ ...group, isOwner: false }]);

  const friendsRide = draft({ title: 'Nur Freunde', visibility: 'friends' });
  const groupRide = draft({ title: 'Nur erste Gruppe', visibility: 'group', groupId: group.id });
  const secondGroupRide = draft({ title: 'Nur zweite Gruppe', visibility: 'group', groupId: secondGroup.id });
  for (const ride of [friendsRide, groupRide, secondGroupRide]) {
    assert.equal((await request(owner, '/rides', 'POST', ride)).status, 201);
  }
  assert.equal((await request(owner, '/rides')).body.length, 3);
  assert.deepEqual((await request(friend, '/rides')).body, []);
  assert.equal((await request(friend, `/rides/${friendsRide.id}/join`, 'POST')).status, 404);

  const friendCode = (await request(owner, '/invites', 'POST', {})).body.code;
  assert.equal((await request(friend, '/invites/redeem', 'POST', { code: friendCode })).status, 200);
  assert.equal((await request(stranger, '/invites/redeem', 'POST', { code: friendCode })).status, 404);

  for (const [viewer, visible] of [[friend, [friendsRide]], [member, [groupRide]], [stranger, []]]) {
    const rides = (await request(viewer, '/rides')).body;
    assert.deepEqual(rides.map(({ id }) => id), visible.map(({ id }) => id));
    for (const ride of [friendsRide, groupRide, secondGroupRide]) {
      const { status } = await request(viewer, `/rides/${ride.id}/join`, 'POST');
      assert.equal(status, visible.includes(ride) ? 200 : 404);
    }
  }

  const [relationship] = (await request(owner, '/friends')).body;
  assert.equal(relationship.id, friend);
  const removed = await request(owner, `/friends/${friend}/${relationship.relationshipId}`, 'DELETE');
  assert.equal(removed.status, 200);
  await request(member, `/groups/${group.id}`, 'DELETE');
  assert.deepEqual((await request(friend, '/rides')).body, []);
  assert.deepEqual((await request(member, '/rides')).body, []);
});

test('Ausfahrten bleiben nach erneutem Öffnen der Datenbank erhalten', () => {
  const directory = mkdtempSync(join(tmpdir(), 'sendit-rides-'));
  try {
    const database = join(directory, 'data.sqlite');
    const ride = draft({
      route: null, groupId: null, description: 'Pause am See', maxParticipants: 3,
      ridingStyle: 'balanced',
    });
    let store = new SocialStore(database);
    try {
      store.createRideStore().createRide(owner, ride);
    } finally {
      store.close();
    }
    store = new SocialStore(database);
    try {
      const [saved] = store.createRideStore().rides(stranger);
      assert.equal(saved.id, ride.id);
      assert.equal(saved.description, ride.description);
      assert.equal(saved.maxParticipants, ride.maxParticipants);
      assert.equal(saved.ridingStyle, ride.ridingStyle);
    } finally {
      store.close();
    }
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});

test('Bestehende Ausfahrten und Anmeldungen bleiben bei der Datenbankmigration erhalten', () => {
  const directory = mkdtempSync(join(tmpdir(), 'sendit-old-rides-'));
  const database = join(directory, 'data.sqlite');
  try {
    const ride = draft();
    const db = new DatabaseSync(database);
    try {
      db.exec(`
        CREATE TABLE groups (id TEXT PRIMARY KEY, name TEXT NOT NULL, owner_id TEXT NOT NULL);
        CREATE TABLE rides (
          id TEXT PRIMARY KEY, owner_id TEXT NOT NULL, title TEXT NOT NULL,
          departure INTEGER NOT NULL, latitude REAL NOT NULL, longitude REAL NOT NULL,
          route TEXT NOT NULL,
          visibility TEXT NOT NULL CHECK (visibility IN ('public', 'friends', 'group')),
          group_id TEXT REFERENCES groups(id),
          CHECK ((visibility = 'group') = (group_id IS NOT NULL))
        );
        CREATE TABLE participants (
          ride_id TEXT NOT NULL REFERENCES rides(id), user_id TEXT NOT NULL,
          PRIMARY KEY (ride_id, user_id)
        );
      `);
      db.prepare('INSERT INTO rides VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)').run(
        ride.id, owner, ride.title.trim(), ride.departure, ride.meetingPoint.lat,
        ride.meetingPoint.lng, 'null', 'public', null,
      );
      db.prepare('INSERT INTO participants VALUES (?, ?)').run(ride.id, friend);
    } finally {
      db.close();
    }
    const store = new SocialStore(database);
    try {
      const rides = store.createRideStore();
      const [saved] = rides.rides(friend);
      assert.equal(saved.id, ride.id);
      assert.equal(saved.participantCount, 1);
      assert.equal(saved.joined, true);
      assert.equal(saved.description, null);
      assert.equal(saved.maxParticipants, null);
      assert.equal(saved.ridingStyle, null);
      assert.equal(rides.joinRide(stranger, ride.id).participantCount, 2);
      assert.equal(store.createRideStore().rides(stranger)[0].participantCount, 2);
    } finally {
      store.close();
    }
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});
