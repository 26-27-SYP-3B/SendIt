import { DatabaseSync } from 'node:sqlite';
import { createRideStore } from './ride_store.js';

export class SocialError extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
    this.code = code;
  }
}

function pair(user, peer) {
  if (user === peer) throw new SocialError(400, 'invalid_peer');
  return user < peer ? [user, peer] : [peer, user];
}

// Number of messages returned when a chat is opened without a cursor.
export const HISTORY_LIMIT = 200;

function searchKey(name) {
  return name.normalize('NFKC').toLowerCase();
}

export class SocialStore {
  constructor(filename) {
    this.db = new DatabaseSync(filename);
    this.db.exec(`
      PRAGMA busy_timeout = 5000;
      PRAGMA journal_mode = WAL;
      PRAGMA foreign_keys = ON;
      CREATE TABLE IF NOT EXISTS drivers (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        search_name TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS drivers_search ON drivers(search_name, id);
      CREATE TABLE IF NOT EXISTS friendships (
        first_id TEXT NOT NULL REFERENCES drivers(id),
        second_id TEXT NOT NULL REFERENCES drivers(id),
        requester TEXT NOT NULL REFERENCES drivers(id),
        accepted INTEGER NOT NULL DEFAULT 0,
        relationship_id TEXT NOT NULL,
        PRIMARY KEY (first_id, second_id),
        CHECK (first_id < second_id),
        CHECK (requester IN (first_id, second_id)),
        CHECK (accepted IN (0, 1))
      );
      CREATE INDEX IF NOT EXISTS friendships_second ON friendships(second_id);
      CREATE TABLE IF NOT EXISTS messages (
        id INTEGER PRIMARY KEY,
        sender TEXT NOT NULL REFERENCES drivers(id),
        recipient TEXT NOT NULL REFERENCES drivers(id),
        client_id TEXT NOT NULL,
        text TEXT NOT NULL,
        sent_at INTEGER NOT NULL,
        read_at INTEGER,
        UNIQUE (sender, client_id)
      );
      CREATE INDEX IF NOT EXISTS messages_pair ON messages(sender, recipient, id);
      CREATE INDEX IF NOT EXISTS messages_unread
        ON messages(recipient, sender, id) WHERE read_at IS NULL;

    `);
    this.addRelationshipIds();
  }

  createRideStore() {
    return createRideStore({
      db: this.db,
      request: this.request.bind(this),
      respond: this.respond.bind(this),
      relationship: this.relationship.bind(this),
    });
  }

  addRelationshipIds() {
    this.db.exec('BEGIN IMMEDIATE');
    try {
      const columns = this.db.prepare('PRAGMA table_info(friendships)').all();
      if (!columns.some(({ name }) => name === 'relationship_id')) {
        this.db.exec(`
          ALTER TABLE friendships ADD COLUMN relationship_id TEXT NOT NULL DEFAULT '';
          UPDATE friendships SET relationship_id = lower(hex(randomblob(16)));
        `);
      }
      this.db.exec('COMMIT');
    } catch (error) {
      this.db.exec('ROLLBACK');
      throw error;
    }
  }

  saveDriver(user, name) {
    this.db.prepare(`
      INSERT INTO drivers (id, name, search_name) VALUES (?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET name = excluded.name, search_name = excluded.search_name
      WHERE drivers.name <> excluded.name
    `).run(user, name, searchKey(name));
  }

  search(user, query) {
    return this.db.prepare(`
      SELECT id, name FROM drivers
      WHERE id <> ? AND instr(search_name, ?) > 0
      ORDER BY search_name, id LIMIT 30
    `).all(user, searchKey(query));
  }

  discover(user) {
    return this.db.prepare(`
      SELECT driver.id, driver.name FROM drivers driver
      WHERE driver.id <> ? AND NOT EXISTS (
        SELECT 1 FROM friendships
        WHERE first_id = min(driver.id, ?) AND second_id = max(driver.id, ?)
      )
      ORDER BY driver.search_name, driver.id LIMIT 12
    `).all(user, user, user);
  }

  overview(user) {
    const overview = {
      friends: [],
      incoming: [],
      outgoing: [],
      discoverable: this.discover(user),
    };
    const relationships = this.db.prepare(`
      SELECT d.id, d.name, f.requester, f.accepted, f.relationship_id AS relationshipId
      FROM friendships f
      JOIN drivers d ON d.id = CASE WHEN f.first_id = ? THEN f.second_id ELSE f.first_id END
      WHERE f.first_id = ? OR f.second_id = ?
      ORDER BY d.search_name, d.id
    `).all(user, user, user);

    const latestMessage = this.db.prepare(`
      SELECT text, sent_at AS sentAt FROM messages
      WHERE (sender = ? AND recipient = ?) OR (sender = ? AND recipient = ?)
      ORDER BY id DESC LIMIT 1
    `);
    const unreadCount = this.db.prepare(`
      SELECT count(*) AS total FROM messages
      WHERE recipient = ? AND sender = ? AND read_at IS NULL
    `);

    for (const { id, name, requester, accepted, relationshipId } of relationships) {
      const driver = { id, name, relationshipId };
      if (accepted) {
        overview.friends.push({ ...driver, latest: latestMessage.get(user, id, id, user) ?? null, unread: unreadCount.get(user, id).total });
      } else {
        const list = requester === user ? overview.outgoing : overview.incoming;
        list.push(driver);
      }
    }
    return overview;
  }

  request(user, peer) {
    const [first, second] = pair(user, peer);
    const driverExists = this.db.prepare('SELECT 1 FROM drivers WHERE id = ?');
    if (!driverExists.get(user)) {
      throw new SocialError(409, 'driver_not_registered');
    }
    if (!driverExists.get(peer)) {
      throw new SocialError(404, 'driver_not_found');
    }
    const result = this.db.prepare(`
      INSERT INTO friendships (first_id, second_id, requester, relationship_id)
      VALUES (?, ?, ?, lower(hex(randomblob(16))))
      ON CONFLICT(first_id, second_id) DO NOTHING
    `).run(first, second, user);
    if (result.changes) return true;

    const current = this.relationship(user, peer);
    if (current && !current.accepted && current.requester === peer) {
      throw new SocialError(409, 'incoming_request');
    }
    return false;
  }

  respond(user, peer, relationshipId, accept) {
    const ids = pair(user, peer);
    const sql = accept ? 'UPDATE friendships SET accepted = 1' : 'DELETE FROM friendships';
    const result = this.db.prepare(`
      ${sql}
      WHERE first_id = ? AND second_id = ? AND relationship_id = ?
        AND requester = ? AND accepted = 0
    `).run(...ids, relationshipId, peer);
    if (result.changes) return true;

    const current = this.relationship(user, peer);
    if (accept && current?.relationshipId === relationshipId &&
        current.requester === peer && current.accepted) {
      return false;
    }
    throw new SocialError(409, 'request_unavailable');
  }

  remove(user, peer, relationshipId) {
    const result = this.db.prepare(`
      DELETE FROM friendships
      WHERE first_id = ? AND second_id = ? AND relationship_id = ? AND (accepted = 1 OR requester = ?)
    `).run(...pair(user, peer), relationshipId, user);
    if (result.changes) return true;
    if (this.relationship(user, peer)?.accepted) {
      throw new SocialError(409, 'friendship_unavailable');
    }
    return false;
  }

  relationship(user, peer) {
    return this.db.prepare(`
      SELECT requester, accepted, relationship_id AS relationshipId
      FROM friendships WHERE first_id = ? AND second_id = ?
    `).get(...pair(user, peer));
  }

  requireFriend(user, peer) {
    if (!this.relationship(user, peer)?.accepted) {
      throw new SocialError(403, 'not_friends');
    }
  }

  // Without a cursor only the latest HISTORY_LIMIT messages are returned, so
  // opening a long chat stays fast. With a cursor all newer messages follow.
  messages(user, peer, after) {
    this.requireFriend(user, peer);
    const latestOnly = after === 0;
    return this.db.prepare(`
      SELECT * FROM (
        SELECT id, sender, text, sent_at AS sentAt FROM messages
        WHERE id > ? AND ((sender = ? AND recipient = ?) OR (sender = ? AND recipient = ?))
        ORDER BY id ${latestOnly ? 'DESC' : 'ASC'} ${latestOnly ? 'LIMIT ?' : ''}
      ) ORDER BY id
    `).all(after, user, peer, peer, user, ...(latestOnly ? [HISTORY_LIMIT] : []));
  }

  sendMessage(user, peer, clientId, text) {
    this.requireFriend(user, peer);
    const result = this.db.prepare(`
      INSERT INTO messages (sender, recipient, client_id, text, sent_at)
      VALUES (?, ?, ?, ?, ?) ON CONFLICT(sender, client_id) DO NOTHING
    `).run(user, peer, clientId, text, Date.now());
    if (result.changes) return true;

    const previous = this.db.prepare(`
      SELECT recipient, text FROM messages WHERE sender = ? AND client_id = ?
    `).get(user, clientId);
    if (previous.recipient !== peer || previous.text !== text) {
      throw new SocialError(409, 'message_conflict');
    }
    return false;
  }

  markRead(user, peer, through) {
    this.requireFriend(user, peer);
    return this.db.prepare(`
      UPDATE messages SET read_at = ?
      WHERE recipient = ? AND sender = ? AND id <= ? AND read_at IS NULL
    `).run(Date.now(), user, peer, through).changes > 0;
  }

  close() {
    this.db.close();
  }
}
