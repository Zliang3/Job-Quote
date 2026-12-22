import * as SQLite from "expo-sqlite";

import { MoodKey } from "../constants/theme";

export const DATABASE_NAME = "places.db";

export type Entry = {
  id: string;
  name: string;
  items: string[];
  date: string;
  location: string;
  latitude: number | null;
  longitude: number | null;
  notes: string;
  rating: number;
  mood: MoodKey | null;
  moodCustom: string | null;
  photoUri: string | null;
  createdAt: number;
};

type EntryRow = Omit<Entry, "items"> & { items: string };

const LATEST_VERSION = 1;

export async function migrateDbIfNeeded(db: SQLite.SQLiteDatabase) {
  const versionRow = await db.getFirstAsync<{ user_version: number }>(
    "PRAGMA user_version"
  );
  let currentVersion = versionRow?.user_version ?? 0;
  if (currentVersion >= LATEST_VERSION) return;

  if (currentVersion === 0) {
    await db.execAsync(`
      CREATE TABLE IF NOT EXISTS entries (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        items TEXT NOT NULL,
        date TEXT NOT NULL,
        location TEXT NOT NULL,
        latitude REAL,
        longitude REAL,
        notes TEXT NOT NULL,
        rating INTEGER NOT NULL,
        mood TEXT,
        moodCustom TEXT,
        photoUri TEXT,
        createdAt INTEGER NOT NULL
      );
    `);
    currentVersion = 1;
  }

  await db.execAsync(`PRAGMA user_version = ${LATEST_VERSION}`);
}

function rowToEntry(row: EntryRow): Entry {
  return { ...row, items: JSON.parse(row.items) as string[] };
}

export async function listEntries(
  db: SQLite.SQLiteDatabase
): Promise<Entry[]> {
  const rows = await db.getAllAsync<EntryRow>(
    "SELECT * FROM entries ORDER BY date DESC, createdAt DESC"
  );
  return rows.map(rowToEntry);
}

export async function getEntry(
  db: SQLite.SQLiteDatabase,
  id: string
): Promise<Entry | null> {
  const row = await db.getFirstAsync<EntryRow>(
    "SELECT * FROM entries WHERE id = ?",
    id
  );
  return row ? rowToEntry(row) : null;
}

export async function upsertEntry(db: SQLite.SQLiteDatabase, entry: Entry) {
  await db.runAsync(
    `INSERT INTO entries
       (id, name, items, date, location, latitude, longitude, notes, rating, mood, moodCustom, photoUri, createdAt)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT(id) DO UPDATE SET
       name = excluded.name,
       items = excluded.items,
       date = excluded.date,
       location = excluded.location,
       latitude = excluded.latitude,
       longitude = excluded.longitude,
       notes = excluded.notes,
       rating = excluded.rating,
       mood = excluded.mood,
       moodCustom = excluded.moodCustom,
       photoUri = excluded.photoUri`,
    entry.id,
    entry.name,
    JSON.stringify(entry.items),
    entry.date,
    entry.location,
    entry.latitude,
    entry.longitude,
    entry.notes,
    entry.rating,
    entry.mood,
    entry.moodCustom,
    entry.photoUri,
    entry.createdAt
  );
}

export async function deleteEntry(db: SQLite.SQLiteDatabase, id: string) {
  await db.runAsync("DELETE FROM entries WHERE id = ?", id);
}
