# Archive Recovery Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build recoverable 30-day archive behavior for calendar cards/events and threads/projects.

**Architecture:** Archive state lives on `TimelineCard` and `CalendarThread`, while `CalendarRepository` exposes archive/restore/delete-forever operations plus a typed archive snapshot. Normal week loads filter archived cards, archived threads, and cards under archived threads. The UI replaces destructive delete with archive confirmations and opens a compact Archive view from the app bar.

**Tech Stack:** Flutter, Dart, Material 3, Supabase client, PostgreSQL migrations, Flutter widget tests.

---

## File Map

- Modify `lib/features/calendar/domain/timeline_card.dart`: add `archivedAt`, `archiveExpiresAt`, `isArchived`, and `copyWith` clearing support.
- Modify `lib/features/calendar/domain/thread.dart`: add `archivedAt`, `archiveExpiresAt`, `isArchived`, and `copyWith`.
- Modify `lib/features/calendar/data/calendar_repository.dart`: add `CalendarArchiveSnapshot`, `ArchiveClock`, and archive methods.
- Modify `lib/features/calendar/data/sample_calendar_repository.dart`: keep archived items in memory, filter normal loads, implement archive restore and delete forever.
- Modify `lib/features/calendar/data/supabase_calendar_repository.dart`: map archive columns, filter normal loads, and implement archive methods without Google calls.
- Modify `lib/features/calendar/application/calendar_controller.dart`: route archive operations and expose `loadArchive`.
- Rename or replace `lib/features/calendar/presentation/delete_card_dialog.dart`: archive confirmation copy.
- Create `lib/features/calendar/presentation/archive_view.dart`: recoverable Events and Projects sections with restore and delete forever actions.
- Modify `lib/features/calendar/presentation/calendar_home_screen.dart`: app bar Archive entry point, archive mutations, thread archive action wiring.
- Modify `lib/features/calendar/presentation/timeline/thread_sidebar.dart`: optional archive icon per thread.
- Modify `lib/features/calendar/presentation/timeline/week_timeline_view.dart`: pass thread archive callback.
- Modify `lib/features/calendar/presentation/mobile/focused_day_view.dart`: use archive tooltip/callback copy.
- Modify `lib/features/calendar/presentation/timeline/timeline_card_view.dart`: use archive tooltip/icon.
- Modify `supabase/migrations/0001_calendar_core.sql`: add archive columns and query indexes.
- Modify tests under `test/features/calendar/...`: add failing tests first for repository, controller, Supabase, and UI behavior.

## Task 1: Domain And Repository Contract

**Files:**
- Modify: `lib/features/calendar/domain/timeline_card.dart`
- Modify: `lib/features/calendar/domain/thread.dart`
- Modify: `lib/features/calendar/data/calendar_repository.dart`
- Test: `test/features/calendar/domain/calendar_models_test.dart`

- [ ] **Step 1: Write failing model tests**

Add tests that expect archive fields to be preserved and clearable:

```dart
test('timeline cards expose and clear archive metadata', () {
  final archivedAt = DateTime.utc(2026, 6, 1, 12);
  final expiresAt = DateTime.utc(2026, 7, 1, 12);
  final card = _sampleCard().copyWith(
    archivedAt: archivedAt,
    archiveExpiresAt: expiresAt,
  );

  expect(card.isArchived, isTrue);
  expect(card.archivedAt, archivedAt);
  expect(card.archiveExpiresAt, expiresAt);

  final restored = card.copyWith(archivedAt: null, archiveExpiresAt: null);

  expect(restored.isArchived, isFalse);
  expect(restored.archivedAt, isNull);
  expect(restored.archiveExpiresAt, isNull);
});

test('calendar threads expose and clear archive metadata', () {
  final archivedAt = DateTime.utc(2026, 6, 1, 12);
  final expiresAt = DateTime.utc(2026, 7, 1, 12);
  final thread = const CalendarThread(
    id: 'thread-1',
    name: 'Wheat export',
    group: 'Company work',
    color: Color(0xFF7C3AED),
  ).copyWith(archivedAt: archivedAt, archiveExpiresAt: expiresAt);

  expect(thread.isArchived, isTrue);
  expect(thread.archivedAt, archivedAt);
  expect(thread.archiveExpiresAt, expiresAt);

  final restored = thread.copyWith(archivedAt: null, archiveExpiresAt: null);

  expect(restored.isArchived, isFalse);
  expect(restored.archivedAt, isNull);
  expect(restored.archiveExpiresAt, isNull);
});
```

- [ ] **Step 2: Verify the tests fail**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test test/features/calendar/domain/calendar_models_test.dart`

Expected: FAIL because `archivedAt`, `archiveExpiresAt`, `isArchived`, and thread `copyWith` do not exist.

- [ ] **Step 3: Implement the domain and repository contract**

Add nullable archive fields to both model constructors and `copyWith` methods. Add `CalendarArchiveSnapshot` with `cards` and `threads`, `ArchiveClock` typedef, and methods:

```dart
typedef ArchiveClock = DateTime Function();

abstract interface class CalendarRepository {
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate);
  Future<CalendarArchiveSnapshot> loadArchive();
  Future<TimelineCard> createCard(TimelineCard card);
  Future<TimelineCard> updateCard(TimelineCard card);
  Future<TimelineCard> rescheduleCard({required String cardId, required DateTime start, required DateTime end});
  Future<void> archiveCard(String cardId);
  Future<void> restoreCard(String cardId);
  Future<void> deleteCardForever(String cardId);
  Future<void> archiveThread(String threadId);
  Future<void> restoreThread(String threadId);
  Future<void> deleteThreadForever(String threadId);
  Future<void> deleteCard(String cardId);
}
```

- [ ] **Step 4: Verify the model tests pass**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test test/features/calendar/domain/calendar_models_test.dart`

Expected: PASS.

## Task 2: Sample Repository And Controller

**Files:**
- Modify: `lib/features/calendar/data/sample_calendar_repository.dart`
- Modify: `lib/features/calendar/application/calendar_controller.dart`
- Test: `test/features/calendar/data/sample_calendar_repository_test.dart`
- Test: `test/features/calendar/application/calendar_controller_test.dart`

- [ ] **Step 1: Write failing repository tests**

Add tests:

```dart
test('archive card hides it from normal loads and keeps it recoverable', () async {
  final repository = SampleCalendarRepository(clock: () => DateTime.utc(2026, 6, 1));

  await repository.archiveCard('quote');

  final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
  expect(snapshot.cards.any((card) => card.id == 'quote'), isFalse);

  final archive = await repository.loadArchive();
  final archived = archive.cards.singleWhere((card) => card.id == 'quote');
  expect(archived.archivedAt, DateTime.utc(2026, 6, 1));
  expect(archived.archiveExpiresAt, DateTime.utc(2026, 7, 1));
  expect(archived.googleEventId, 'google-quote');
});

test('restore card makes it visible again', () async {
  final repository = SampleCalendarRepository(clock: () => DateTime.utc(2026, 6, 1));

  await repository.archiveCard('quote');
  await repository.restoreCard('quote');

  final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
  expect(snapshot.cards.any((card) => card.id == 'quote'), isTrue);
  expect((await repository.loadArchive()).cards, isEmpty);
});

test('archive thread hides thread cards without individually archiving cards', () async {
  final repository = SampleCalendarRepository(clock: () => DateTime.utc(2026, 6, 1));

  await repository.archiveThread('wheat');

  final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
  expect(snapshot.threads.any((thread) => thread.id == 'wheat'), isFalse);
  expect(snapshot.cards.any((card) => card.threadId == 'wheat'), isFalse);

  final archive = await repository.loadArchive();
  expect(archive.threads.single.id, 'wheat');
  expect(archive.cards, isEmpty);
});

test('restore thread does not restore individually archived cards', () async {
  final repository = SampleCalendarRepository(clock: () => DateTime.utc(2026, 6, 1));

  await repository.archiveCard('quote');
  await repository.archiveThread('wheat');
  await repository.restoreThread('wheat');

  final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
  expect(snapshot.threads.any((thread) => thread.id == 'wheat'), isTrue);
  expect(snapshot.cards.any((card) => card.id == 'quote'), isFalse);
});
```

- [ ] **Step 2: Verify repository tests fail**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test test/features/calendar/data/sample_calendar_repository_test.dart`

Expected: FAIL because archive methods and constructor clock do not exist.

- [ ] **Step 3: Implement sample archive behavior**

Use `_clock`, `_archiveExpiry(now) => now.add(const Duration(days: 30))`, `_visibleThreads()`, `_visibleCards(visibleThreadIds)`, `_visibleDependencies(visibleCardIds)`, and `_recoverable*()` helpers. Keep `deleteCard` delegating to `deleteCardForever` temporarily for compatibility.

- [ ] **Step 4: Write failing controller tests**

Add controller tests for `archiveCard`, `restoreCard`, `archiveThread`, `restoreThread`, `loadArchive`, and mutation-error preservation.

- [ ] **Step 5: Verify controller tests fail**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test test/features/calendar/application/calendar_controller_test.dart`

Expected: FAIL because controller archive methods do not exist.

- [ ] **Step 6: Implement controller archive operations**

Add methods that call repository archive operations through `_runMutation`, and `loadArchive()` that delegates to the repository.

- [ ] **Step 7: Verify repository and controller tests pass**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test test/features/calendar/data/sample_calendar_repository_test.dart test/features/calendar/application/calendar_controller_test.dart`

Expected: PASS.

## Task 3: Supabase Archive Persistence

**Files:**
- Modify: `lib/features/calendar/data/supabase_calendar_repository.dart`
- Modify: `supabase/migrations/0001_calendar_core.sql`
- Test: `test/features/calendar/data/supabase_calendar_repository_test.dart`

- [ ] **Step 1: Write failing Supabase tests**

Add tests that verify:

```dart
test('repository loadWeek requests only unarchived rows', () async {
  final gateway = _FakeSupabaseCalendarGateway();
  final repository = SupabaseCalendarRepository.withGateway(gateway);

  await repository.loadWeek(DateTime.utc(2026, 5, 22));

  expect(gateway.loadedOnlyVisibleThreads, isTrue);
  expect(gateway.loadedOnlyVisibleCards, isTrue);
});

test('archive card updates local archive columns without invoking Google sync', () async {
  final gateway = _FakeSupabaseCalendarGateway();
  final repository = SupabaseCalendarRepository.withGateway(
    gateway,
    clock: () => DateTime.utc(2026, 6, 1),
  );

  await repository.archiveCard('card-1');

  expect(gateway.syncBodies, isEmpty);
  expect(gateway.updatedCards.single.row['archived_at'], '2026-06-01T00:00:00.000Z');
  expect(gateway.updatedCards.single.row['archive_expires_at'], '2026-07-01T00:00:00.000Z');
  expect(gateway.updatedCards.single.row['google_event_id'], 'google-existing-1');
});
```

Also add tests for `restoreCard`, `deleteCardForever`, `archiveThread`, `restoreThread`, `deleteThreadForever`, `loadArchive`, and expired archive filtering through gateway parameters.

- [ ] **Step 2: Verify Supabase tests fail**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test test/features/calendar/data/supabase_calendar_repository_test.dart`

Expected: FAIL because gateway archive APIs and mappings do not exist.

- [ ] **Step 3: Implement Supabase mappings and gateway methods**

Add `archived_at` and `archive_expires_at` to card/thread mapping. Extend `SupabaseCalendarGateway` with visible load flags, archive load methods, card/thread load/update/delete methods, and client implementations using `.isFilter('archived_at', null)`, `.gt('archive_expires_at', now)`, and owner filters. Do not call `_writeGoogle` from archive or restore methods.

- [ ] **Step 4: Update migration**

Add archive columns and indexes:

```sql
alter table public.calendar_threads
  add column archived_at timestamptz,
  add column archive_expires_at timestamptz;

alter table public.timeline_cards
  add column archived_at timestamptz,
  add column archive_expires_at timestamptz;

create index calendar_threads_owner_archive_idx
on public.calendar_threads (owner_id, archived_at, archive_expires_at);

create index timeline_cards_owner_archive_idx
on public.timeline_cards (owner_id, archived_at, archive_expires_at);
```

- [ ] **Step 5: Verify Supabase tests pass**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test test/features/calendar/data/supabase_calendar_repository_test.dart`

Expected: PASS.

## Task 4: Archive UI

**Files:**
- Modify: `lib/features/calendar/presentation/delete_card_dialog.dart`
- Create: `lib/features/calendar/presentation/archive_view.dart`
- Modify: `lib/features/calendar/presentation/calendar_home_screen.dart`
- Modify: `lib/features/calendar/presentation/timeline/thread_sidebar.dart`
- Modify: `lib/features/calendar/presentation/timeline/week_timeline_view.dart`
- Modify: `lib/features/calendar/presentation/timeline/timeline_card_view.dart`
- Modify: `lib/features/calendar/presentation/mobile/focused_day_view.dart`
- Test: `test/features/calendar/presentation/calendar_home_screen_test.dart`
- Test: `test/features/calendar/presentation/week_timeline_view_test.dart`
- Test: `test/features/calendar/presentation/focused_day_view_test.dart`

- [ ] **Step 1: Write failing home-screen tests**

Add widget tests that archive a card through the icon and confirm dialog, open Archive from the app bar, restore the card, permanently delete it, archive a thread, and confirm mobile uses the app-bar Archive entry point without a fourth bottom-nav destination.

- [ ] **Step 2: Verify home-screen tests fail**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test test/features/calendar/presentation/calendar_home_screen_test.dart`

Expected: FAIL because the UI still says Delete and has no Archive view.

- [ ] **Step 3: Write failing component tests**

Update timeline and mobile tests to expect tooltip `Archive`, icon `Icons.archive_outlined`, and optional thread archive callback in `ThreadSidebar`.

- [ ] **Step 4: Verify component tests fail**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test test/features/calendar/presentation/week_timeline_view_test.dart test/features/calendar/presentation/focused_day_view_test.dart`

Expected: FAIL because component callbacks and tooltip copy still use delete.

- [ ] **Step 5: Implement UI**

Change card mutation naming to archive, add `ArchiveCardDialog` copy with title `Archive event?`, add app bar archive icon with tooltip `Archive`, build `ArchiveView` with `Events` and `Projects`, restore and delete-forever buttons, and add thread archive icon in the sidebar row.

- [ ] **Step 6: Verify UI tests pass**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test test/features/calendar/presentation/calendar_home_screen_test.dart test/features/calendar/presentation/week_timeline_view_test.dart test/features/calendar/presentation/focused_day_view_test.dart`

Expected: PASS.

## Task 5: Full Verification And Commit

**Files:**
- All modified files.

- [ ] **Step 1: Format**

Run: `PATH="$HOME/development/flutter/bin:$PATH" dart format lib test`

Expected: formatted Dart files.

- [ ] **Step 2: Analyze**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter analyze`

Expected: no issues found.

- [ ] **Step 3: Run all Flutter tests**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter test`

Expected: all tests pass.

- [ ] **Step 4: Build web**

Run: `PATH="$HOME/development/flutter/bin:$PATH" flutter build web --release`

Expected: web build exits 0.

- [ ] **Step 5: Review diff**

Run: `git diff --stat` and `git diff --check`

Expected: archive implementation files only, no whitespace errors.

- [ ] **Step 6: Commit**

Run:

```bash
git add lib test supabase docs/superpowers/plans/2026-06-28-archive-recovery-implementation.md
git commit -m "feat: add recoverable archive"
```

Expected: one feature commit on `feature/archive-recovery`.

## Self-Review

- Spec coverage: card archive/restore/delete forever, thread archive/restore/delete forever, Archive view, 30-day recoverability, Supabase persistence, and no Google calls during archive/restore are represented in tasks.
- Placeholder scan: no `TBD`, `TODO`, or open-ended "add tests" instructions remain; each test step names concrete expectations.
- Type consistency: archive fields use `archivedAt` and `archiveExpiresAt` in Dart, `archived_at` and `archive_expires_at` in Supabase rows, and repository methods match the approved spec.
