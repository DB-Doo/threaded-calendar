# Archive Recovery Design

## Goal

Replace destructive delete behavior with a recoverable archive for both calendar cards/events and threads/projects. Archived items should disappear from the main calendar immediately, remain recoverable for 30 days, and avoid touching Google Calendar during archive or restore.

## Scope

This design covers:

- Archiving and restoring individual timeline cards.
- Archiving and restoring calendar threads and their cards.
- An Archive view for recovery and permanent deletion.
- Supabase persistence for 30-day retention.
- Local sample repository behavior for the current web prototype.

This design does not cover:

- Automatic background purge infrastructure beyond schema/query support.
- Removing Google Calendar events when archiving.
- Fully removing the internal thread data model.

## Behavior

Archive replaces delete in the primary calendar UI.

When a card is archived:

- Set `archived_at` to the current timestamp.
- Set `archive_expires_at` to 30 days after `archived_at`.
- Hide it from the main calendar and focused day views.
- Do not call the Google Calendar delete operation.
- Keep `google_calendar_id` and `google_event_id` unchanged so restore can continue syncing the same event.

When a thread is archived:

- Set `archived_at` and `archive_expires_at` on the thread.
- Hide the thread from the main calendar.
- Hide all cards in that thread from the main calendar.
- Do not copy the thread archive timestamp onto each card; thread archive state hides the cards through their parent.
- Restoring the thread makes its cards visible again except cards that were individually archived before or after the thread archive.

When an item is restored:

- Clear `archived_at` and `archive_expires_at`.
- Return it to the normal calendar views.
- Do not create, update, or delete anything in Google Calendar solely because of restore.

When an item is deleted forever:

- Permanently delete it from local storage.
- Do not delete the Google Calendar event as part of this version.
- A separate explicit Google-delete feature can be designed later.

After 30 days:

- Items whose `archive_expires_at` is older than the current time are no longer restorable.
- The Archive view hides expired items.
- A later scheduled cleanup can permanently remove expired archive rows.

## Data Model

Add archive fields to `calendar_threads` and `timeline_cards`:

- `archived_at timestamptz`
- `archive_expires_at timestamptz`

Queries for normal calendar views must exclude archived data:

- Timeline cards: `archived_at is null`.
- Threads: `archived_at is null`.
- Cards under archived threads must also be excluded even if their own `archived_at` is null.

Archive queries should include only recoverable items:

- `archived_at is not null`.
- `archive_expires_at > now()`.
- Scoped by `owner_id`.

Dependency links stay attached to cards. Because archived cards are hidden from normal timeline views, dependency rendering should naturally ignore links whose source or target card is not visible.

## Repository Contract

Extend `CalendarRepository` with archive-specific methods instead of overloading delete:

- `archiveCard(String cardId)`
- `restoreCard(String cardId)`
- `deleteCardForever(String cardId)`
- `archiveThread(String threadId)`
- `restoreThread(String threadId)`
- `deleteThreadForever(String threadId)`
- `loadArchive()`

Keep `deleteCard` only temporarily if needed during migration, but presentation code should call archive methods.

`loadArchive()` should return separate recoverable lists for cards and threads so the UI can show Events and Projects sections without coupling itself to database rows.

## UI

Primary calendar:

- Rename delete affordances to archive affordances.
- Confirmation dialog title becomes `Archive event?` or `Archive project?`.
- Copy explains that the item can be restored for 30 days.
- The primary destructive action label becomes `Archive`.

Archive view:

- Add an Archive entry point as an app bar icon/menu item on desktop and mobile.
- Show two sections or tabs: `Events` and `Projects`.
- Each item shows title/name, archived date, days remaining, `Restore`, and `Delete forever`.
- Empty state should be compact and direct.

Mobile:

- Keep the bottom navigation pattern.
- Do not add a fourth bottom navigation item for Archive in this version.
- Use the same app bar Archive entry point as desktop.

## Error Handling

- If archive, restore, or delete-forever fails, keep the current calendar/archive snapshot visible and show a dismissible error banner.
- If a Google-backed card is restored but later Google sync fails, surface that through existing sync failure states.
- Restoring a thread does not restore cards that have their own individual archive timestamp.

## Testing

Add focused coverage for:

- Card archive hides it from main calendar.
- Card restore makes it visible again.
- Thread archive hides the thread and its cards.
- Thread restore makes them visible again.
- Archive view shows recoverable cards and threads with days remaining.
- Delete forever permanently removes an archived card/thread locally.
- Google sync delete is not called when archiving a Google-backed card.
- Supabase queries filter normal views by archive fields and owner.
- Expired archive rows do not appear as restorable.

## Implementation Notes

Start with the sample repository and UI so behavior is visible in the web prototype, then wire the same contract into Supabase. Keep Google Calendar deletion separate from archive semantics.
