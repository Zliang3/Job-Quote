# Places We've Been

A personal, two-person food journal app (iOS + Android) for logging restaurant
visits with a mood tag, to spot patterns over time. Not on the public App
Store — Expo Go for dev, EAS/sideload later (Phase 6).

## Stack

- Expo (React Native) + TypeScript, expo-router (file-based routing)
- expo-sqlite for local on-device storage, no backend/auth
- NativeWind (Tailwind v3 — NativeWind 4.2.6 does not support Tailwind v4)

## Architecture

- `app/_layout.tsx` — loads fonts, wraps the app in `SQLiteProvider`
  (runs `lib/db.ts`'s `migrateDbIfNeeded` on init), sets up the `Stack`
  navigator with the shared editorial header style.
- `app/index.tsx` — the feed: single scrolling list of entries, newest first.
- `app/entry/[id].tsx` — entry form, used for both create (`id === "new"`)
  and edit (`id` = entry id). Loads existing values via `getEntry`.
- `app/insights.tsx` — per-mood pattern breakdown (most-logged spot per
  mood, sorted by mood with the most entries first).
- `components/` — `EntryRow` (feed row), `FormField` (labeled input used
  throughout the form), `StarRating` (display + interactive), `MoodPill`
  (small read-only tag), `MoodSelector` (tappable mood picker for the form),
  `MoodFilterRow` (horizontal toggleable mood chips for the feed).
- `lib/db.ts` — all SQLite access (`migrateDbIfNeeded`, `listEntries`,
  `getEntry`, `upsertEntry`, `deleteEntry`). Nothing outside this file talks
  to the database directly. All filtering (search text, mood chip) happens
  client-side over the full `listEntries` result — the dataset is small
  (personal, two-person use), so there's no separate SQL query path per
  filter.
- `lib/format.ts` — date label formatting, notes excerpting.
- `lib/id.ts` — id generation for new entries (timestamp + random, no deps).
- `lib/insights.ts` — `computeMoodInsights` (per-mood top-restaurant
  aggregation for the Insights screen) and `matchesQuery` (feed search
  predicate over name/items/notes/location).
- `constants/theme.ts` — every Design System color/font/spacing token.
  `tailwind.config.js` mirrors these values — keep both in sync if either
  changes.

## Data schema (`entries` table, see `lib/db.ts`)

```
id TEXT PRIMARY KEY, name TEXT, items TEXT (JSON string[]), date TEXT (ISO),
location TEXT, latitude REAL?, longitude REAL?, notes TEXT, rating INTEGER,
mood TEXT?, moodCustom TEXT?, photoUri TEXT?, createdAt INTEGER
```

Migrations are version-gated via `PRAGMA user_version` in
`migrateDbIfNeeded` — bump `LATEST_VERSION` and add a new `if (currentVersion
=== N)` block for future schema changes, don't rewrite the existing ones.

## Phase checklist

- [x] Phase 0 — scaffold, theme tokens, fonts, NativeWind, expo-router.
      `tsc --noEmit` clean, `expo export --platform ios` bundles clean.
      Device verification via Expo Go was inconclusive last session (tunnel
      reachable externally, phone-side connection unresolved) — revisit if
      it still doesn't connect.
- [x] Phase 1 — Core CRUD: SQLite schema + migrations, feed screen, new/edit
      entry form (date picker, star rating, mood pills + custom text),
      delete with confirmation. Needs on-device verification (write an
      entry, force-quit, reopen, confirm it persists).
- [x] Phase 2 — Search, mood filter chips, Insights screen (most-logged
      spot per mood, sorted by count), empty states for no-entries and
      no-matches. Built ahead of on-device verification of Phase 1 at the
      user's request — Phases 1 and 2 both still need a real device pass.
- [ ] Phase 3 — expo-location auto-fill, Maps deep link.
- [ ] Phase 4 — Photos (expo-image-picker), haptics, pull-to-refresh,
      app icon/splash.
- [ ] Phase 5 — JSON export/import backup via share sheet.
- [ ] Phase 6 — EAS Build for permanent install (no Expo Go).

## Working style

- Build in phases, stop after each for the user to test on their phone via
  Expo Go before continuing — don't skip ahead to a later phase's features.
- Keep this file's checklist and schema notes current as phases land.
