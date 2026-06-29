create extension if not exists "pgcrypto";

create table public.calendar_threads (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  thread_group text not null,
  color text not null,
  archived_at timestamptz,
  archive_expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (owner_id, id)
);

create table public.timeline_cards (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  thread_id uuid not null,
  title text not null,
  notes text,
  kind text not null check (kind in ('event', 'task', 'reminder')),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  sync_status text not null default 'synced' check (sync_status in ('synced', 'pending', 'failed', 'conflict')),
  sync_message text,
  google_calendar_id text,
  google_event_id text,
  archived_at timestamptz,
  archive_expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at > starts_at),
  foreign key (owner_id, thread_id) references public.calendar_threads(owner_id, id) on delete cascade,
  unique (owner_id, id)
);

create table public.dependency_links (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  source_card_id uuid not null,
  target_card_id uuid not null,
  created_at timestamptz not null default now(),
  check (source_card_id <> target_card_id),
  foreign key (owner_id, source_card_id) references public.timeline_cards(owner_id, id) on delete cascade,
  foreign key (owner_id, target_card_id) references public.timeline_cards(owner_id, id) on delete cascade,
  unique (owner_id, source_card_id, target_card_id)
);

create table public.calendar_sync_states (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  google_calendar_id text not null,
  sync_token text,
  synced_through timestamptz,
  last_error text,
  updated_at timestamptz not null default now(),
  unique (owner_id, google_calendar_id)
);

create table public.conflict_records (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  card_id uuid not null,
  message text not null,
  google_payload jsonb,
  app_payload jsonb,
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  foreign key (owner_id, card_id) references public.timeline_cards(owner_id, id) on delete cascade
);

create table public.google_oauth_tokens (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  access_token text,
  refresh_token text not null,
  expires_at timestamptz,
  scopes text[] not null default '{}',
  updated_at timestamptz not null default now()
);

alter table public.calendar_threads enable row level security;
alter table public.timeline_cards enable row level security;
alter table public.dependency_links enable row level security;
alter table public.calendar_sync_states enable row level security;
alter table public.conflict_records enable row level security;
alter table public.google_oauth_tokens enable row level security;

create index timeline_cards_owner_thread_idx
on public.timeline_cards (owner_id, thread_id);

create index calendar_threads_owner_archive_idx
on public.calendar_threads (owner_id, archived_at, archive_expires_at);

create index timeline_cards_owner_archive_idx
on public.timeline_cards (owner_id, archived_at, archive_expires_at);

create unique index timeline_cards_google_event_unique_idx
on public.timeline_cards (owner_id, google_calendar_id, google_event_id)
where google_event_id is not null;

create index dependency_links_owner_source_idx
on public.dependency_links (owner_id, source_card_id);

create index dependency_links_owner_target_idx
on public.dependency_links (owner_id, target_card_id);

create index conflict_records_owner_card_idx
on public.conflict_records (owner_id, card_id);

create policy "calendar_threads_owner_access"
on public.calendar_threads for all
using (auth.uid() = owner_id)
with check (auth.uid() = owner_id);

create policy "timeline_cards_owner_access"
on public.timeline_cards for all
using (auth.uid() = owner_id)
with check (auth.uid() = owner_id);

create policy "dependency_links_owner_access"
on public.dependency_links for all
using (auth.uid() = owner_id)
with check (auth.uid() = owner_id);

create policy "calendar_sync_states_owner_access"
on public.calendar_sync_states for all
using (auth.uid() = owner_id)
with check (auth.uid() = owner_id);

create policy "conflict_records_owner_access"
on public.conflict_records for all
using (auth.uid() = owner_id)
with check (auth.uid() = owner_id);

create policy "google_oauth_tokens_no_client_access"
on public.google_oauth_tokens for all
using (false)
with check (false);
