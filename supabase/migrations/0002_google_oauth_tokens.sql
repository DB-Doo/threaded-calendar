create table public.google_oauth_tokens (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  access_token text,
  refresh_token text not null,
  expires_at timestamptz,
  scopes text[] not null default '{}',
  updated_at timestamptz not null default now()
);

alter table public.google_oauth_tokens enable row level security;

create policy "google_oauth_tokens_no_client_access"
on public.google_oauth_tokens for all
using (false)
with check (false);
