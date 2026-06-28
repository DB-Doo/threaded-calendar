# Supabase Setup

1. Create a Supabase project for `threaded-calendar`.
2. Apply `supabase/migrations/0001_calendar_core.sql`.
3. Enable Google as an auth provider.
4. Add local environment values to `.env.local`, which is ignored by git.
5. Store production secrets only in Supabase project settings or function secrets.

Required local values:

```text
SUPABASE_URL=
SUPABASE_ANON_KEY=
```
