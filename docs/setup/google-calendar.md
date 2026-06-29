# Google Calendar And Tasks Setup

Use one Google Cloud project for both Calendar and Tasks sync.

1. Create a Google Cloud project.
2. Enable the Google Calendar API and Google Tasks API.
3. Configure the OAuth consent screen for personal testing.
4. Add your Google account as a test user while the OAuth app remains in testing mode.
5. Create a web OAuth client.
6. Add local app origins as authorized JavaScript origins, including
   `http://127.0.0.1:56691` for the pinned Flutter dev server.
7. Add the Supabase callback URL as an authorized redirect URI:
   `https://<project-ref>.supabase.co/auth/v1/callback`.
8. In Supabase Auth, enable the Google provider and configure it with the Google
   client id and client secret.

The app requests these Google scopes:

```text
https://www.googleapis.com/auth/calendar.calendarlist.readonly
https://www.googleapis.com/auth/calendar.events.owned
https://www.googleapis.com/auth/tasks
```

Local web redirects must match the URL Flutter actually serves. The Supabase
setup below pins local web runs to `http://127.0.0.1:56691/`; if you use a
different Flutter URL, add that exact URL to Supabase Auth URL Configuration.

The Flutter app starts in sample mode until Supabase URL and anon key values are
provided. In Supabase mode, the Flutter client starts Google sign-in through
Supabase Auth and calls authenticated Supabase Edge Functions for sync.

Keep Google refresh tokens and service secrets behind the backend boundary.
Per-user Google refresh tokens belong in the private `google_oauth_tokens`
database table protected from client access by RLS. Google client credentials and
Supabase service-role secrets belong in Supabase Auth provider settings or
server-side Edge Function secrets. Do not store Google refresh tokens, Google
client secrets, or Supabase service-role secrets in Flutter widgets, client-side
state, or checked-in local files.

Deploy `google-token-bootstrap`, `calendar-sync`, and `tasks-sync` with JWT
verification enabled; `supabase/config.toml` pins `verify_jwt = true` for those
functions. The functions derive the user id from the Supabase JWT before loading
or refreshing Google credentials.
