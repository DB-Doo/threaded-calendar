# Google Calendar Setup

1. Create a Google Cloud project.
2. Enable the Google Calendar API.
3. Configure OAuth consent for personal use.
4. Add OAuth clients for web, Android, and iOS.
5. Use the least calendar scope that supports create, edit, and delete events.
6. Store client IDs in platform config and store server-side secrets only in Supabase function secrets.

The Flutter client signs the user in. Long-lived refresh token handling belongs to the backend boundary, not directly in widgets.
