# Supabase Setup

1. Create a Supabase project for `threaded-calendar`.
2. Apply `supabase/migrations/0001_calendar_core.sql`.
3. Enable Google as an auth provider, using the Supabase callback URL shape `https://<project-ref>.supabase.co/auth/v1/callback`.
4. Add local environment values to `.env.local`, which is ignored by git.
5. Store Google client secrets and production secrets only in Supabase project settings or function secrets, not `.env.local`.

Required local values:

```text
SUPABASE_URL=
SUPABASE_ANON_KEY=
```
