alter table public.timeline_cards
  add column google_task_list_id text,
  add column google_task_id text,
  add column google_task_status text check (google_task_status in ('needsAction', 'completed')),
  add column google_task_completed_at timestamptz,
  add constraint timeline_cards_google_task_identity_pair_check
    check (
      (
        nullif(btrim(google_task_list_id, E' \t\n\r\f\x0b'), '') is null
        and nullif(btrim(google_task_id, E' \t\n\r\f\x0b'), '') is null
      )
      or (
        nullif(btrim(google_task_list_id, E' \t\n\r\f\x0b'), '') is not null
        and nullif(btrim(google_task_id, E' \t\n\r\f\x0b'), '') is not null
      )
    );

create unique index timeline_cards_google_task_unique_idx
on public.timeline_cards (
  owner_id,
  nullif(btrim(google_task_list_id, E' \t\n\r\f\x0b'), ''),
  nullif(btrim(google_task_id, E' \t\n\r\f\x0b'), '')
)
where nullif(btrim(google_task_list_id, E' \t\n\r\f\x0b'), '') is not null
  and nullif(btrim(google_task_id, E' \t\n\r\f\x0b'), '') is not null;
