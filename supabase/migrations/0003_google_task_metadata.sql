alter table public.timeline_cards
  add column google_task_list_id text,
  add column google_task_id text,
  add column google_task_status text check (google_task_status in ('needsAction', 'completed')),
  add column google_task_completed_at timestamptz;

create unique index timeline_cards_google_task_unique_idx
on public.timeline_cards (owner_id, google_task_list_id, google_task_id)
where google_task_id is not null;
