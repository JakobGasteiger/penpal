# Penpal — Project Overview

High-level orientation for working in this repo. Deliberately skips anything
already obvious from code comments; focuses on architecture, intent, and the
non-obvious gotchas. For agent workflow rules see `AGENTS.md` in this folder.

## What this project is

**Penpal** — an AI conversational language-learning app. The Flutter client is
still the `supabase-community/flutter-chat` example, renamed, but **the
database schema has been reworked for the AI chat**: per-user chats whose
messages carry a `user`/`assistant` role, with AI replies expected to arrive
from an Edge Function rather than the client. The client does not match the
new schema yet — **the AI layer does not exist yet**, and neither does the
chat-list UI on top of the new `chats` table. (Note: the commented-out
"Start Colibri" task in `.vscode/tasks.json` is the owner's personal coding
assistant, unrelated to this project — never read it as a hint about the AI
backend; see `.vibe/tasks/lessons.md`.)

## Architecture at a glance

```
Flutter app (lib/)  ──►  Supabase (supabase/, local CLI project, Postgres 17)
   email/password auth     auth (GoTrue), email confirmations OFF locally
   realtime chat stream    public.chats / public.messages, per-user RLS, realtime publication
```

- **Schema and client disagree on the chat model.** The database now has
  per-user `chats` with messages scoped to a chat and a `user`/`assistant`
  role; the client still renders one global room readable by every signed-in
  user. Migrating the client to the per-user model is the core of the
  remaining work.
- **No state-management library.** Pages use `setState` plus in-memory maps;
  `lib/utils/constants.dart` exposes a global `supabase` client that everything
  imports. No DI, no codegen, no dotenv.
- **Navigation is auth-driven and centralized.** `main.dart` subscribes to
  `supabase.auth.onAuthStateChange` and swaps the whole stack via a global
  navigator key: no session → Register, signed in → Chat, signed out → Register.
  Pages never navigate themselves after auth; `SplashPage` is just a placeholder
  until the initial session resolves. Pages expose `static route()` factories;
  there is no named-route map.

## App flow

`Splash → Register ⇄ Login → Chat`

- Register passes `username` in sign-up metadata; a DB trigger
  (`handle_new_user`) copies it into `profiles`. **Username metadata is
  mandatory** — without it the trigger fails and sign-up itself fails.
- Chat loads the latest 20 messages via a realtime `stream()`, paginates older
  messages with a keyset cursor that explicitly handles equal `created_at`
  timestamps, and fetches sender profiles in a separate batched query (streams
  don't support joins). Sending is a plain insert — **no optimistic UI**; your
  own message appears when the realtime echo arrives.
- Attachments: file picked → uploaded to `attachments/<uid>/<timestamp>.<ext>`
  → message row references the path. Images render inline via short-lived signed
  URLs (cached in-page with a 5-min early-refresh margin); other files render as
  a download row. `CoverResizeImage` (lib/utils) downscales images at decode
  time for the small thumbnails — the only unit-tested code in the repo.

## Backend (supabase/)

One from-zero migration (`..._create_ai_chat_schema.sql`) defines everything;
the old single-room and attachments migrations were removed:

- `profiles` (id = auth.users id, unique username with a regex check) — RLS is
  now **own-profile only** for select and update; users can no longer read
  each other's profiles.
- `chats` — per-user chats (owner `profile_id`, `title` defaulting to
  "New chat"). Full CRUD policies, all scoped to the owner. A trigger on every
  message insert keeps `chats.updated_at` current so the chat list can sort by
  recent activity.
- `messages` — now belong to a `chat_id` and carry a `role` (`user` |
  `assistant`); a check constraint requires user messages to have an author
  and assistant messages to have none. Read/insert/delete are scoped to the
  owner's chats, and the insert policy forces `role = 'user'` — **assistant
  rows can only be written by a service-role Edge Function, never forged from
  the client**.
- `chats` and `messages` are both in the `supabase_realtime` publication;
  subscribers only receive rows their select policies allow.
- The sign-up trigger (`handle_new_user`) is idempotent (`drop trigger if
  exists` first), so re-running migrations against a dirty database is safe.

The current schema has **no attachments** — the bucket, the message columns,
and the storage policies from the old migration are gone.

`config.toml` is a stock local-dev config (all default ports, PG17, fake SMTP on
54324, Studio on 54323) with `project_id = "penpal"`. Gotchas: `seed.sql` exists
but is an empty placeholder; no edge functions exist despite the edge runtime
being on — the AI reply function is still to be written.

## How to run

```bash
supabase start                                    # local backend (Docker), then apply migrations
flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...
flutter test                                      # only test/cover_resize_image_test.dart exists
```

Credentials come **only** from `--dart-define` (`String.fromEnvironment` in
`main.dart`) — there is no `.env` and no fallback; missing flags initialize
Supabase with empty strings and fail late at runtime. The VS Code launch
config (`.vscode/launch.json`) supplies the local-dev flags; the JetBrains run
config still does not. Note the modern
`publishableKey` parameter (supabase_flutter 2.18), not the legacy `anonKey`.

## Conventions worth knowing

- Dart package name is **`penpal`** — every import is `package:penpal/...`,
  matching the app title, bundle IDs, and `.iml` files.
- Classes are declared `class const Foo(...)` (Dart 3.3+ syntax), used
  consistently.
- Models are hand-rolled immutable classes with `fromMap`; `Message.isMine` is
  derived at parse time from the current user, not stored.
- Errors surface as red snackbars via a `BuildContext` extension; auth pages
  distinguish `AuthException` messages from a generic fallback string.
- Table and bucket names are centralized as consts in `constants.dart`
  (`profilesTable`, `messagesTable`, `attachmentsBucket`).

## Gotchas / pitfalls

- **Release Android builds currently have no INTERNET permission** — it is only
  in the debug/profile manifests, so release APKs can't reach Supabase.
- `pubspec.lock` is gitignored (unusual for an app); `.widget_preview/` is a
  generated, gitignored widget-preview scaffold (no `@Preview`s) that only
  exists on disk.
- **Client/schema mismatch.** The Flutter client still implements the old
  upstream model — one global room, batched reads of *other users'* profiles,
  attachments in a private bucket — but the current schema has per-user chats,
  own-profile-only RLS, and no attachments. The app will not work against the
  new schema until the client is migrated to it.
- The README still credits the upstream `flutter-chat` example; migrations
  carry 2026 dates.
- Only direct deps: `supabase_flutter`, `file_picker`, `timeago`,
  `url_launcher`. No mocking packages, no integration tests - limited test coverage.

## Map of the repo

| Path | What lives there |
|---|---|
| `lib/main.dart` | App entry, Supabase init, auth-driven navigation |
| `lib/pages/` | splash / register / login / chat (chat_page.dart is the core screen, ~580 lines) |
| `lib/models/` | `Profile`, `Message` (fromMap models) |
| `lib/utils/` | `constants.dart` (global supabase client, theme, snackbar ext), `cover_resize_image.dart` |
| `supabase/` | CLI project: `config.toml`, one from-zero migration, no functions/seed |
| `test/` | Widget test for `CoverResizeImage` + unit tests for the models |
| `android/ ios/ web/ linux/ macos/ windows/` | Stock Flutter platform scaffolding (see gotchas) |
| `.vscode/` | `tasks.json` + `launch.json` (launch config with local Supabase `--dart-define`s) |
| `.vibe/` | This overview + `AGENTS.md` (workflow rules, old version kept as `AGENTS_old.md`), `skills/` (e.g. `update-overview`), `tasks/` (todo/lessons); `.overview-sync` is the gitignored local sync marker |
