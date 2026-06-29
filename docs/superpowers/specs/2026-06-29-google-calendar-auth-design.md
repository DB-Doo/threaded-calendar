# Google Calendar And Tasks Auth Design

## Purpose

Let the user connect their Google account from the app, see Google's permission
screen for Calendar and Tasks access, and then use the threaded calendar as a
real personal Google Calendar plus Google Tasks client. The app should import
existing Google data and write app changes back to the matching Google service.

## Scope

In scope:

- Web-first Google sign-in through Supabase Auth.
- Google OAuth consent that requests Calendar event privileges and Google Tasks
  privileges in one login.
- Switching the app from sample data to Supabase-backed data after sign-in.
- Server-side Google token storage and refresh for all Google API calls.
- Importing existing Google Calendar events from owned calendars into the
  threaded timeline.
- Importing existing Google Tasks into task cards.
- Creating, editing, and deleting app event/reminder cards through Google
  Calendar.
- Creating, editing, completing, and deleting app task cards through Google
  Tasks.
- Clear signed-out, connected, reconnect-needed, syncing, failed-sync, and
  sample-mode UI states.

Out of scope for this milestone:

- Native Android and iOS OAuth client setup.
- Google Cloud OAuth app publication or verification for public users.
- Unattended background sync while the web app is closed.
- Multi-account support.

## Recommended Approach

Use Supabase as the OAuth broker, persistence layer, and backend token boundary.

The Flutter app starts in sample mode when `SUPABASE_URL` or
`SUPABASE_ANON_KEY` is missing. When both values are present, it initializes a
core `SupabaseClient`, shows a `Connect Google` action if no session is active,
and calls Supabase Google OAuth with these scopes:

```text
https://www.googleapis.com/auth/calendar.calendarlist.readonly
https://www.googleapis.com/auth/calendar.events.owned
https://www.googleapis.com/auth/tasks
```

The app should request offline access so Google can return refresh capability:

```text
access_type=offline
prompt=consent
```

After the OAuth redirect returns, the app uses `SupabaseCalendarRepository`
instead of `SampleCalendarRepository`. Calendar and Tasks reads/writes go
through Supabase Edge Functions so the Flutter client never performs Google REST
calls directly.

## Alternatives Considered

### Direct Google OAuth In Flutter

This would make the Flutter app responsible for Google OAuth and token handling.
It is not recommended because it spreads token and refresh logic into client
code, complicates web/mobile differences, and weakens the existing Supabase Edge
Function boundary.

### Calendar Now, Tasks Later

This would be simpler, but it does not meet the approved goal. The Google login
would still feel incomplete because task cards would not sync to Google Tasks.

### Supabase OAuth Broker With Dedicated Calendar And Tasks Clients

This is recommended because the app already has Supabase persistence, row-level
security, authenticated Edge Functions, and a repository that expects a Supabase
user id. Calendar and Tasks can share the same token store but keep separate API
mapping code.

## App Behavior

### Sample Mode

If Supabase config is absent, the app keeps using sample data and shows a small
non-blocking sample-mode status. The calendar remains fully usable as a local
prototype, but Google sync actions are unavailable.

### Signed Out

If Supabase config is present and no session exists, the calendar shell shows a
`Connect Google` action. Selecting it starts Google OAuth through Supabase. If
the user cancels, the app stays signed out and shows a concise message.

### Connected

When a Supabase session exists, the app shows the connected account state and
loads data through `SupabaseCalendarRepository`. On first connection and on
explicit refresh, the app imports Google Calendar events and Google Tasks through
backend sync functions. Create, edit, complete, archive, restore, and delete
actions continue to update Supabase rows first, then sync remote Google state.

### Reconnect Needed

If the backend reports missing, revoked, or expired Google credentials that
cannot be refreshed, the app shows a reconnect prompt. Existing Supabase data
remains visible if it can load, but Google reads and writes remain failed until
the user reconnects.

## Domain Mapping

### Calendar Events And Reminders

`TimelineCardKind.event` and `TimelineCardKind.reminder` map to Google Calendar
events. The app stores `google_calendar_id` and `google_event_id` on the card.
Create, update, and delete operations use the Google Calendar API.

Imported Google Calendar events become `event` cards unless the app can identify
one of its own reminder cards by stored metadata. Imported events without an
existing thread should be placed into a default imported-calendar thread.

### Google Tasks

`TimelineCardKind.task` maps to Google Tasks. The app needs separate remote
identity fields for task data:

- `google_task_list_id`
- `google_task_id`
- `google_task_status`
- `google_task_completed_at`

Google Tasks has a date-only `due` field. The app should sync the task date to
Google and preserve the app's local time fields for timeline placement. When a
task is imported from Google Tasks without an app-local time, place it at a
stable default task time for that due date and make that default easy to change
later.

Task notes map to Google Tasks `notes`. Completing a task sets Google Tasks
`status` to `completed`; reopening sets it back to `needsAction`. Deleting a
task card deletes the corresponding Google task when the user chooses a true
delete operation. Archiving remains recoverable locally and does not delete the
Google task.

## Backend Token Boundary

Long-lived Google refresh tokens must not live in Flutter widget state, local
storage, or app-visible calendar rows.

The backend should add a private token table, for example
`google_oauth_tokens`, keyed by `owner_id`. It stores the refresh token, current
access token if needed, expiry timestamp, granted scopes, and update time. Row
level security should block direct client access. Only trusted Edge Function
code using service-role credentials should read or update the table.

Supabase exposes Google provider tokens from the OAuth result. The Flutter
callback should treat those values as transient: immediately call a protected
token-bootstrap Edge Function with the authenticated Supabase session, then drop
the token values without copying them into controllers, widgets, calendar rows,
or local app storage. The token-bootstrap function persists the Google token set
with service-role access. Calendar and Tasks sync functions then load the user's
token set, refresh the Google access token when needed, and call Google APIs.

## Sync Functions

### Token Bootstrap

`google-token-bootstrap` accepts the transient provider token data after sign-in,
validates the authenticated Supabase user, stores the token set server-side, and
records granted scopes. If either required scope is missing, it returns a
reconnect-needed error.

### Calendar Sync

The existing `calendar-sync` function should become a real Google Calendar
client boundary. It handles create, update, and delete writes for event/reminder
cards and returns Google event ids. It also exposes a pull operation that imports
owned-calendar events for the visible date range or performs an incremental
sync when a stored sync token is available.

### Tasks Sync

Add a `tasks-sync` function for Google Tasks. It handles task import, create,
update, complete/reopen, and delete. It lists task lists, imports tasks from the
default task list first, and stores task list/task ids on app task cards.

## Data Flow

1. The user selects `Connect Google`.
2. Flutter calls Supabase Google OAuth with Calendar List Readonly, Calendar
   Events Owned, and Tasks scopes plus offline-access query parameters.
3. Google shows the consent screen and redirects back through Supabase.
4. The app receives a Supabase session.
5. Flutter immediately sends the transient Google provider tokens to the
   token-bootstrap Edge Function.
6. Server-side code stores or refreshes Google credentials for the signed-in
   user.
7. The app switches to `SupabaseCalendarRepository`.
8. The app calls backend sync functions to import Google Calendar events and
   Google Tasks into Supabase rows.
9. App create, edit, complete, archive, restore, and delete actions call the
   repository.
10. The repository writes Supabase rows and invokes `calendar-sync` or
   `tasks-sync` with the authenticated Supabase JWT.
11. The sync function loads the user's Google tokens and writes the matching
   remote resource.

## Security Requirements

- Use the least Google Calendar event scope that supports create, change, and
  delete events on calendars the user owns: `calendar.events.owned`.
- Use the narrow Calendar List read scope so the app can discover owned
  calendars without requesting broad calendar read/write access:
  `calendar.calendarlist.readonly`.
- Use the Google Tasks write scope only because the app must create, edit,
  organize, complete, and delete tasks: `tasks`.
- Do not request broad full-calendar scopes in this milestone.
- Do not copy or persist Google client secrets or refresh tokens in
  Flutter-owned storage.
- Keep Google client secrets in Supabase provider settings or function secrets.
- Keep Supabase service-role credentials only in Edge Function secrets.
- Require a Supabase authenticated user for all Google sync reads and writes.
- Preserve existing owner-based row-level security for app data.

## Setup Requirements

The developer needs:

- A Supabase project with Google enabled as an auth provider.
- A Google Cloud project with Calendar API and Tasks API enabled.
- OAuth consent configured for personal testing, with the owner account added as
  a test user if the Google app is not verified.
- Local web redirect URLs allowed by Supabase and Google for the development
  server.
- `SUPABASE_URL` and `SUPABASE_ANON_KEY` passed to Flutter build/run, preferably
  with `--dart-define`.
- Supabase function secrets for Google client credentials and service-role
  access.

## Testing

Add tests for:

- App configuration chooses sample mode when Supabase env values are absent.
- App configuration chooses Supabase mode when env values are present.
- The signed-out UI shows `Connect Google`.
- The connect action calls Supabase OAuth with the exact Calendar List Readonly,
  Calendar Events Owned, and Tasks scopes plus offline-access query parameters.
- The connected UI uses `SupabaseCalendarRepository`.
- The reconnect-needed state is shown when the backend reports missing, revoked,
  expired, or insufficient-scope Google credentials.
- No Google refresh token is stored in Flutter widgets, local calendar rows, or
  app-visible state.
- Edge Function token loading fails safely when no token exists for the user.
- Edge Function Google writes refresh expired access tokens before Calendar or
  Tasks calls.
- Calendar event/reminder cards invoke `calendar-sync`; task cards invoke
  `tasks-sync`.
- Google Calendar imports create or update event cards without duplicating
  existing Google-backed cards.
- Google Tasks imports create or update task cards without duplicating existing
  Google-backed task cards.
- Google Tasks due dates preserve date sync while app-local start/end times
  remain usable for timeline placement.
- Archive and restore do not delete remote Google Calendar events or Google
  Tasks.

## Implementation Order

1. Add app configuration and auth-state boundaries without changing calendar
   mutation behavior.
2. Add the web sign-in UI and OAuth call with both scopes.
3. Add backend token persistence, scope validation, and refresh logic.
4. Extend Supabase schema and Dart models for Google Tasks identity/status.
5. Wire `calendar-sync` to a real Google Calendar client, including import.
6. Add `tasks-sync` with Google Tasks import and write operations.
7. Route repository writes by card kind: events/reminders to Calendar, tasks to
   Tasks.
8. Add manual refresh/import UI and connected/reconnect status UI.
9. Add setup documentation for local Google/Supabase configuration.

This order keeps the app runnable in sample mode while moving toward real
Google Calendar and Google Tasks sync one boundary at a time.
