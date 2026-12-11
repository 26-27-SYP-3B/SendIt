import { DatabaseSync } from 'node:sqlite';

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

function searchKey(name) {
  return name.normalize('NFKC').toLowerCase();
}

export class SocialStore {
  constructor(filename) {
    this.db = new DatabaseSync(filename);
    this.db.exec(`
      PRAGMA busy_timeout = 5000;
      PRAGMA journal_mode = WAL;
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
    `);
    this.addRelationshipIds();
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

    for (const { id, name, requester, accepted, relationshipId } of relationships) {
      const driver = { id, name, relationshipId };
      if (accepted) {
        overview.friends.push(driver);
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
      WHERE first_id = ? AND second_id = ? AND relationship_id = ? AND accepted = 1
    `).run(...pair(user, peer), relationshipId);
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

  close() {
    this.db.close();
  }
}
