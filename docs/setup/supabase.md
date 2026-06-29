# Supabase Setup

1. Create a Supabase project for `threaded-calendar`.
2. Link the local checkout to the hosted project before running CLI commands:

   ```bash
   supabase login
   supabase link --project-ref <project-ref>
   ```

3. Apply migrations from the project root with `supabase db push`, or apply the
   files in `supabase/migrations/` through the Supabase SQL editor.
4. Keep the Google Auth callback configured in both Supabase and Google Cloud:
   `https://<project-ref>.supabase.co/auth/v1/callback`.
5. Add the pinned local app URL to Supabase Auth URL Configuration:
   `http://127.0.0.1:56691/`.
6. Enable Google as a Supabase Auth provider with the Google client id and
   client secret.
7. Store production secrets only in Supabase project settings or function
   secrets, not `.env.local`.
8. Before applying future migration edits, run `supabase db lint` when the
   Supabase CLI is installed.

Run the web app with:

```bash
flutter run -d chrome \
  --web-hostname 127.0.0.1 \
  --web-port 56691 \
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<anon-key>
```

Deploy Edge Functions:

```bash
supabase functions deploy google-token-bootstrap
supabase functions deploy calendar-sync
supabase functions deploy tasks-sync
```

Set required function secrets:

```bash
supabase secrets set SUPABASE_SERVICE_ROLE_KEY=<service-role-key>
supabase secrets set GOOGLE_CLIENT_ID=<google-client-id>
supabase secrets set GOOGLE_CLIENT_SECRET=<google-client-secret>
```

Required local values for Supabase mode:

```text
SUPABASE_URL=
SUPABASE_ANON_KEY=
```

The anon key, also called a publishable key in newer Supabase projects, is safe
for Flutter client configuration. The service-role key and Google client secret
must remain in Supabase server-side boundaries. Per-user Google refresh tokens
are stored by the app in the private `google_oauth_tokens` table, not in Flutter
client state or checked-in files.
