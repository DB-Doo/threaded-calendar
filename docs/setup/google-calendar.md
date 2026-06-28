# Google Calendar Setup

1. Create a Google Cloud project.
2. Enable the Google Calendar API.
3. Configure OAuth consent for personal use.
4. Add OAuth clients for web, Android, and iOS.
5. Use the least calendar scope that supports create, edit, and delete events.
6. Store client IDs in platform config and store server-side secrets only in Supabase function secrets.

The app currently boots with the sample-data repository by default. When the Supabase repository is wired into the app shell, the Flutter client should sign the user in and call the Supabase Edge Function with the authenticated session.

Deploy `calendar-sync` with JWT verification enabled; `supabase/config.toml` pins `verify_jwt = true` for that function. The function handles CORS preflight, derives the user id from the Supabase JWT, and passes that user context into the Google Calendar client boundary. Long-lived refresh token handling belongs behind that backend boundary, not directly in widgets.
