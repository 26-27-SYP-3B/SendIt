import { createServer } from 'node:http';
import { createRideHandler } from './api.js';
import { SocialError } from './store.js';

function json(response, status, value) {
  response.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  });
  response.end(JSON.stringify(value));
}

async function body(request) {
  const chunks = [];
  let length = 0;
  for await (const chunk of request.iterator({ destroyOnReturn: false })) {
    length += chunk.length;
    if (length > 32_768) {
      request.resume();
      throw new SocialError(413, 'body_too_large');
    }
    chunks.push(chunk);
  }
  let value;
  try {
    value = JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch {
    throw new SocialError(400, 'invalid_input');
  }
  if (!value || Array.isArray(value) || typeof value !== 'object') {
    throw new SocialError(400, 'invalid_input');
  }
  return value;
}

function requiredText(value, maxLength) {
  if (typeof value !== 'string' || !value.trim() || Array.from(value).length > maxLength) {
    throw new SocialError(400, 'invalid_input');
  }
  return value.trim();
}

function cursor(value) {
  if (!Number.isSafeInteger(value) || value < 0) {
    throw new SocialError(400, 'invalid_input');
  }
  return value;
}

export function createSocialServer({ store, verifySession, rides }) {
  const streams = new Map();

  function notify(...users) {
    for (const user of users) {
      for (const response of streams.get(user) ?? []) {
        if (!response.write('{}\n')) response.destroy();
      }
    }
  }

  const handleRide = rides ? createRideHandler(rides, notify) : null;

  function subscribe(response, user, expiresAt) {
    const listeners = streams.get(user) ?? new Set();
    listeners.add(response);
    streams.set(user, listeners);
    response.writeHead(200, {
      'Content-Type': 'application/x-ndjson; charset=utf-8',
      'Cache-Control': 'no-store, no-transform',
      'X-Accel-Buffering': 'no',
    });
    response.write('{}\n');

    const heartbeat = setInterval(() => {
      if (!response.write('\n')) response.destroy();
    }, 15_000);
    const expiry = setTimeout(() => response.end(), Math.min(60_000, expiresAt - Date.now()));
    response.on('close', () => {
      clearInterval(heartbeat);
      clearTimeout(expiry);
      listeners.delete(response);
      if (!listeners.size) streams.delete(user);
    });
  }

  async function session(request) {
    const match = /^Bearer (\S+)$/.exec(request.headers.authorization ?? '');
    if (!match) throw new SocialError(401, 'unauthenticated');
    try {
      return await verifySession(match[1]);
    } catch (error) {
      if (error.code === 'ERR_JWKS_TIMEOUT' || error instanceof TypeError) {
        throw new SocialError(503, 'unavailable');
      }
      throw new SocialError(401, 'unauthenticated');
    }
  }

  return createServer(async (request, response) => {
    try {
      const { user, expiresAt } = await session(request);
      if (response.destroyed) return;
      const url = new URL(request.url, 'http://localhost');
      const method = request.method;
      const path = url.pathname;
      if (handleRide && (/^\/(rides|groups|invites)(?:\/|$)/.test(path) || path === '/friends')) {
        return handleRide(request, response, path, user);
      }
      if (method === 'GET' && path === '/events') {
        return subscribe(response, user, expiresAt);
      }
      if (method === 'PUT' && path === '/driver') {
        const { name } = await body(request);
        store.saveDriver(user, requiredText(name, 120));
        return json(response, 200, {});
      }
      if (method === 'GET' && path === '/overview') {
        return json(response, 200, store.overview(user));
      }
      if (method === 'GET' && path === '/drivers') {
        const query = url.searchParams.get('q');
        const drivers = query === null
          ? store.discover(user)
          : store.search(user, requiredText(query, 120));
        return json(response, 200, drivers);
      }

      const match = /^\/friends\/(user_[a-zA-Z0-9]+)(?:\/([0-9a-f]{32}))?$/.exec(path);
      const chatMatch = /^\/chat\/(user_[a-zA-Z0-9]+)(?:\/(read))?$/.exec(path);
      if (!match && !chatMatch) throw new SocialError(404, 'not_found');
      const [, peer, relationshipId] = match ?? chatMatch;
      const area = match ? 'friends' : 'chat';
      const action = chatMatch?.[2];
      let changed;
      if (area === 'friends' && method === 'POST' && !relationshipId) {
        changed = store.request(user, peer);
      }
      if (area === 'friends' && method === 'DELETE' && relationshipId) {
        changed = store.remove(user, peer, relationshipId);
      }
      if (area === 'friends' && method === 'PATCH' && relationshipId) {
        const { accept } = await body(request);
        if (typeof accept !== 'boolean') throw new SocialError(400, 'invalid_input');
        changed = store.respond(user, peer, relationshipId, accept);
      }

      if (area === 'chat' && !action) {
        if (method === 'GET') {
          const after = cursor(Number(url.searchParams.get('after') ?? 0));
          return json(response, 200, store.messages(user, peer, after));
        }
        if (method === 'POST') {
          const { text, clientId } = await body(request);
          changed = store.sendMessage(
            user, peer, requiredText(clientId, 80), requiredText(text, 2000),
          );
        }
      }
      if (area === 'chat' && action === 'read' && method === 'POST') {
        const { through } = await body(request);
        if (store.markRead(user, peer, cursor(through))) notify(user);
        return json(response, 200, {});
      }
      if (changed === undefined) throw new SocialError(404, 'not_found');
      if (changed) notify(user, peer);
      return json(response, 200, {});
    } catch (error) {
      if (response.destroyed) return;
      if (error instanceof SocialError) {
        json(response, error.status, { error: error.code });
      } else {
        console.error(error);
        json(response, 500, { error: 'unavailable' });
      }
    }
  });
}
