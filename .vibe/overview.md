# Penpal — Project Overview

High-level orientation for working in this repo. Deliberately skips anything
already obvious from code comments; focuses on architecture, intent, and the
non-obvious gotchas. For agent workflow rules see `AGENTS.md` in this folder.

## What this project is

**Penpal** — an AI conversational language-learning app, originally the
`supabase-community/flutter-chat` example. Both the database schema and the
Flutter client now follow the AI-chat model: per-user chats whose messages
carry a `user`/`assistant` role, with AI replies expected to arrive from an
Edge Function rather than the client. **The AI layer does not exist yet** —
no Edge Function is written, so chats currently only ever show the user's own
messages. (Note: the commented-out
"Start Colibri" task in `.vscode/tasks.json` is the owner's personal coding
assistant, unrelated to this project — never read it as a hint about the AI
backend; see `.vibe/tasks/lessons.md`.)

## Architecture at a glance

```
Flutter app (lib/)  ──►  Supabase (supabase/, local CLI project, Postgres 17)
   email/password auth     auth (GoTrue), email confirmations OFF locally
   realtime chat stream    public.chats / public.messages, per-user RLS, realtime publication
```

- **Client and schema both use the per-user chat model.** Messages are
  scoped to a `chats` row via `chat_id`; the chat-list page streams `chats`,
  the chat page streams only its own chat's messages.
- **No state-management library.** Pages use `setState` plus in-memory maps;
  `lib/utils/constants.dart` exposes a global `supabase` client that everything
  imports. No DI, no codegen, no dotenv.
- **Navigation is auth-driven and centralized.** `main.dart` subscribes to
  `supabase.auth.onAuthStateChange` and swaps the whole stack via a global
  navigator key: no session → Register, signed in → Chat list, signed out → Register.
  Pages never navigate themselves after auth; `SplashPage` is just a placeholder
  until the initial session resolves. Pages expose `static route()` factories;
  there is no named-route map.

## App flow

`Splash → Register ⇄ Login → Chat list → Chat`

- Register passes `username` in sign-up metadata; a DB trigger
  (`handle_new_user`) copies it into `profiles`. **Username metadata is
  mandatory** — without it the trigger fails and sign-up itself fails.
- The chat list streams the user's `chats` ordered by `updated_at` (kept
  current by a DB trigger); the FAB inserts a new chat and navigates into it.
- Chat loads the latest 20 messages of its `chat_id` via a realtime `stream()`
  filtered by `chat_id`, paginates older messages with a keyset cursor that
  explicitly handles equal `created_at` timestamps. Sending is a plain insert
  with `chat_id` + `role: 'user'` — **no optimistic UI**; your own message
  appears when the realtime echo arrives. Assistant messages (written by the
  future Edge Function) render with a robot avatar instead of a user profile —
  the schema gives them no author and RLS hides other users' profiles anyway.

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
flutter run --dart-define-from-file=.env           # or explicit --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...
flutter test                                      # unit tests for the fromMap models in test/models_test.dart
```

Credentials come **only** from `--dart-define` (`String.fromEnvironment` in
`main.dart`) — there is no code fallback; missing flags initialize Supabase
with empty strings and fail late at runtime. In practice the keys live in the
gitignored `.env` (local) / `.env.production` files and are passed via
`--dart-define-from-file`, so they never appear in the repo. The VS Code launch
configs (`.vscode/launch.json`) wire this up: the local one also runs
`supabase start` as a pre-launch task (failing fast if Docker is down), the
production one reads `.env.production`; the JetBrains run config still has
none. Note the modern `publishableKey` parameter (supabase_flutter 2.18), not
the legacy `anonKey`.

## Conventions worth knowing

- Dart package name is **`penpal`** — every import is `package:penpal/...`,
  matching the app title, bundle IDs, and `.iml` files.
- Classes are declared `class const Foo(...)` (Dart 3.3+ syntax), used
  consistently.
- Models are hand-rolled immutable classes with `fromMap`; `Message.isMine` is
  derived at parse time from the current user, not stored.
- Errors surface as red snackbars via a `BuildContext` extension; auth pages
  distinguish `AuthException` messages from a generic fallback string.
- Table names are centralized as consts in `constants.dart`
  (`profilesTable`, `chatsTable`, `messagesTable`); there is no storage bucket.

## Gotchas / pitfalls

- **Release Android builds currently have no INTERNET permission** — it is only
  in the debug/profile manifests, so release APKs can't reach Supabase.
- `pubspec.lock` is gitignored (unusual for an app); `.widget_preview/` is a
  generated, gitignored widget-preview scaffold (no `@Preview`s) that only
  exists on disk.
- **No AI replies yet.** The insert policy forces `role = 'user'`, so
  assistant messages can only come from a service-role Edge Function that
  does not exist yet — until then, chats are one-sided.
- The README still credits the upstream `flutter-chat` example; migrations
  carry 2026 dates.
- Only direct deps: `supabase_flutter`, `timeago`. No mocking packages, no
  integration tests — limited test coverage.

## Map of the repo

| Path | What lives there |
|---|---|
| `lib/main.dart` | App entry, Supabase init, auth-driven navigation |
| `lib/pages/` | splash / register / login / chat_list / chat (chat_page.dart is a per-chat screen) |
| `lib/models/` | `Profile`, `Chat`, `Message` (fromMap models) |
| `lib/utils/` | `constants.dart` (global supabase client, theme, snackbar ext) |
| `supabase/` | CLI project: `config.toml`, one from-zero migration, no functions/seed |
| `test/` | Unit tests for the fromMap models |
| `android/ ios/ web/ linux/ macos/ windows/` | Stock Flutter platform scaffolding (see gotchas) |
| `Planning/` | Obsidian-managed notes (`TODO.md`); `/Planning/.obsidian` is gitignored |
| `.vscode/` | `tasks.json` (incl. the `supabase: start local stack` pre-launch task) + `launch.json` (local and production configs using `--dart-define-from-file=.env*`) |
| `.vibe/` | This overview + `AGENTS.md` (workflow rules, old version kept as `AGENTS_old.md`), `config.toml` (shell allowlist; also allowlists `write_file`/`edit` on `overview.md` and `.overview-sync` so the update-overview skill runs prompt-free), `skills/` (e.g. `update-overview`), `tasks/` (todo/lessons); `.overview-sync` is the gitignored local sync marker |
