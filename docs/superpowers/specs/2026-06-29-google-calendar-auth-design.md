# Google Calendar Auth Design

## Purpose

Let the user connect their Google account from the app, see Google's permission
screen for Calendar access, and then create, edit, and delete app events through
Google Calendar. This design is for the first secure sync milestone, not full
Google Calendar import.

## Scope

In scope:

- Web-first Google sign-in through Supabase Auth.
- Google OAuth consent that requests Calendar event privileges.
- Switching the app from sample data to Supabase-backed data after sign-in.
- Server-side Google token storage and refresh for the `calendar-sync` Edge
  Function.
- Create, update, and delete writes from the app to Google Calendar.
- Clear signed-out, connected, reconnect-needed, and sample-mode UI states.

Out of scope for this milestone:

- Importing existing Google Calendar events into the threaded timeline.
- Multi-calendar selection beyond using the primary Google calendar.
- Mobile native OAuth client setup for Android and iOS.
- Publishing or verifying the Google Cloud OAuth app for public users.

## Recommended Approach

Use Supabase as the OAuth broker and backend token boundary.

The Flutter app starts in sample mode when `SUPABASE_URL` or
`SUPABASE_ANON_KEY` is missing. When both values are present, it initializes a
core `SupabaseClient`, shows a `Connect Google Calendar` action if no session is
active, and calls Supabase Google OAuth with this scope:

```text
https://www.googleapis.com/auth/calendar.events.owned
```

The app should request offline access so Google can return refresh capability:

```text
access_type=offline
prompt=consent
```

After the OAuth redirect returns, the app uses `SupabaseCalendarRepository`
instead of `SampleCalendarRepository`. Calendar write operations continue to go
through the existing `calendar-sync` function so the client never performs
Google Calendar REST calls directly.

## Alternatives Considered

### Direct Google OAuth in Flutter

This would make the Flutter app responsible for Google OAuth and token handling.
It is not recommended because it spreads token and refresh logic into client
code, complicates web/mobile differences, and weakens the existing Supabase
Edge Function boundary.

### Manual API key or service account

This does not fit personal Google Calendar access. A user calendar needs OAuth
consent from the calendar owner, not an API key.

### Supabase OAuth broker

This is recommended because the app already has Supabase persistence, row-level
security, authenticated Edge Functions, and a repository that expects a
Supabase user id.

## App Behavior

### Sample mode

If Supabase config is absent, the app keeps using sample data and shows a small
non-blocking sample-mode status. The calendar remains fully usable as a local
prototype, but Google sync actions are unavailable.

### Signed out

If Supabase config is present and no session exists, the calendar shell shows a
`Connect Google Calendar` action. Selecting it starts Google OAuth through
Supabase. If the user cancels, the app stays signed out and shows a concise
message.

### Connected

When a Supabase session exists, the app shows the connected account state and
loads data through `SupabaseCalendarRepository`. New cards are written locally
and then synced to Google through `calendar-sync`. Edits and deletes follow the
same existing repository write path.

### Reconnect needed

If the backend reports missing, revoked, or expired Google credentials that
cannot be refreshed, the app shows a reconnect prompt. Existing app data remains
visible if Supabase can load it, but Google writes remain failed until the user
reconnects.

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
with service-role access. The existing `calendar-sync` function then loads the
user's token set, refreshes the Google access token when needed, and calls the
Google Calendar API.

## Data Flow

1. The user selects `Connect Google Calendar`.
2. Flutter calls Supabase Google OAuth with the owned-calendar event scope and
   offline-access query parameters.
3. Google shows the consent screen and redirects back through Supabase.
4. The app receives a Supabase session and switches to the Supabase repository.
5. Flutter immediately sends the transient Google provider tokens to the
   token-bootstrap Edge Function.
6. Server-side code stores or refreshes Google credentials for the signed-in
   user.
7. App create, edit, and delete actions call the repository.
8. The repository writes Supabase rows and invokes `calendar-sync` with the
   authenticated Supabase JWT.
9. `calendar-sync` loads the user's Google tokens and writes the matching event
   in the primary Google calendar.

## Security Requirements

- Use the least Google scope that supports create, change, and delete events on
  calendars the user owns: `calendar.events.owned`.
- Do not request broad full-calendar scopes in this milestone.
- Do not copy or persist Google client secrets or refresh tokens in
  Flutter-owned storage.
- Keep Google client secrets in Supabase provider settings or function secrets.
- Keep Supabase service-role credentials only in Edge Function secrets.
- Require a Supabase authenticated user for all calendar sync writes.
- Preserve existing owner-based row-level security for calendar data.

## Setup Requirements

The developer needs:

- A Supabase project with Google enabled as an auth provider.
- A Google Cloud project with Calendar API enabled.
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
- The signed-out UI shows `Connect Google Calendar`.
- The connect action calls Supabase OAuth with the exact
  `calendar.events.owned` scope and offline-access query parameters.
- The connected UI uses `SupabaseCalendarRepository`.
- The reconnect-needed state is shown when the backend reports missing or
  revoked Google credentials.
- No Google refresh token is stored in Flutter widgets, local calendar rows, or
  app-visible state.
- Edge Function token loading fails safely when no token exists for the user.
- Edge Function Google writes refresh expired access tokens before create,
  update, or delete.

## Implementation Order

1. Add app configuration and auth-state boundaries without changing calendar
   mutation behavior.
2. Add the web sign-in UI and OAuth call.
3. Add backend token persistence and refresh logic.
4. Wire `calendar-sync` to a real Google Calendar client.
5. Add setup documentation for local Google/Supabase configuration.

This order keeps the app runnable in sample mode while moving toward real
Google sync one boundary at a time.
