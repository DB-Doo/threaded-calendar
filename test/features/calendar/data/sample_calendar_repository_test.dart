import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/domain/calendar_models.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';

void main() {
  test('sample repository returns threads, cards, and dependencies', () async {
    final repository = SampleCalendarRepository();
    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));

    expect(
      snapshot.threads.map((thread) => thread.name),
      contains('Wheat export'),
    );
    expect(
      snapshot.cards.any((card) => card.title.contains('Supplier')),
      isTrue,
    );
    expect(snapshot.dependencies, isNotEmpty);
  });

  test('reschedule updates a card in sample repository', () async {
    final repository = SampleCalendarRepository();
    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
    final card = snapshot.cards.first;

    final moved = await repository.rescheduleCard(
      cardId: card.id,
      start: DateTime.utc(2026, 5, 23, 9),
      end: DateTime.utc(2026, 5, 23, 10),
    );

    expect(moved.start, DateTime.utc(2026, 5, 23, 9));
    expect(moved.end, DateTime.utc(2026, 5, 23, 10));
    expect(moved.id, card.id);
    expect(moved.threadId, card.threadId);
    _expectPending(moved.syncStatus, 'update');

    final reloaded = await repository.loadWeek(DateTime.utc(2026, 5, 22));
    final stored = reloaded.cards.singleWhere((item) => item.id == card.id);
    expect(stored.start, DateTime.utc(2026, 5, 23, 9));
    expect(stored.end, DateTime.utc(2026, 5, 23, 10));
    expect(stored.id, card.id);
    expect(stored.threadId, card.threadId);
    _expectPending(stored.syncStatus, 'update');
  });

  test('create returns and stores a card with pending create status', () async {
    final repository = SampleCalendarRepository();
    final card = TimelineCard(
      id: 'custom-card',
      threadId: 'reminders',
      title: 'Send documents',
      start: DateTime.utc(2026, 5, 24, 9),
      end: DateTime.utc(2026, 5, 24, 10),
      kind: TimelineCardKind.task,
      syncStatus: const SyncStatus.synced(),
    );

    final created = await repository.createCard(card);
    _expectPending(created.syncStatus, 'create');

    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
    final stored = snapshot.cards.singleWhere((item) => item.id == card.id);
    expect(stored, same(created));
    _expectPending(stored.syncStatus, 'create');
  });

  test('sample task conflict refers to Google task changes', () async {
    final repository = SampleCalendarRepository();

    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
    final draft = snapshot.cards.singleWhere((card) => card.id == 'draft');

    expect(
      draft.syncStatus,
      isA<ConflictSyncStatus>().having(
        (status) => status.message,
        'message',
        'Google task changed title',
      ),
    );
  });

  test('delete removes a card and dependent links', () async {
    final repository = SampleCalendarRepository();

    await repository.deleteCard('quote');

    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
    expect(snapshot.cards.any((card) => card.id == 'quote'), isFalse);
    expect(
      snapshot.dependencies.any(
        (dependency) =>
            dependency.sourceCardId == 'quote' ||
            dependency.targetCardId == 'quote',
      ),
      isFalse,
    );
    expect(
      snapshot.dependencies.map((dependency) => dependency.id),
      contains('poster-to-draft'),
    );
  });

  test(
    'archive card hides it from normal loads and keeps it recoverable',
    () async {
      final repository = SampleCalendarRepository(
        clock: () => DateTime.utc(2026, 6),
      );

      await repository.archiveCard('quote');

      final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
      expect(snapshot.cards.any((card) => card.id == 'quote'), isFalse);
      expect(
        snapshot.dependencies.any(
          (dependency) =>
              dependency.sourceCardId == 'quote' ||
              dependency.targetCardId == 'quote',
        ),
        isFalse,
      );

      final archive = await repository.loadArchive();
      final archived = archive.cards.singleWhere((card) => card.id == 'quote');
      expect(archived.archivedAt, DateTime.utc(2026, 6));
      expect(archived.archiveExpiresAt, DateTime.utc(2026, 7));
      expect(archived.googleEventId, 'google-quote');
      expect(archive.threads, isEmpty);
    },
  );

  test('restore card makes it visible again', () async {
    final repository = SampleCalendarRepository(
      clock: () => DateTime.utc(2026, 6),
    );

    await repository.archiveCard('quote');
    await repository.restoreCard('quote');

    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
    expect(snapshot.cards.any((card) => card.id == 'quote'), isTrue);
    expect(
      snapshot.dependencies.map((dependency) => dependency.id),
      contains('request-to-quote'),
    );
    expect((await repository.loadArchive()).cards, isEmpty);
  });

  test('delete forever permanently removes an archived card locally', () async {
    final repository = SampleCalendarRepository(
      clock: () => DateTime.utc(2026, 6),
    );

    await repository.archiveCard('quote');
    await repository.deleteCardForever('quote');

    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
    final archive = await repository.loadArchive();
    expect(snapshot.cards.any((card) => card.id == 'quote'), isFalse);
    expect(archive.cards.any((card) => card.id == 'quote'), isFalse);
    expect(
      snapshot.dependencies.any(
        (dependency) =>
            dependency.sourceCardId == 'quote' ||
            dependency.targetCardId == 'quote',
      ),
      isFalse,
    );
  });

  test(
    'archive thread hides thread cards without individually archiving cards',
    () async {
      final repository = SampleCalendarRepository(
        clock: () => DateTime.utc(2026, 6),
      );

      await repository.archiveThread('wheat');

      final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
      expect(snapshot.threads.any((thread) => thread.id == 'wheat'), isFalse);
      expect(snapshot.cards.any((card) => card.threadId == 'wheat'), isFalse);

      final archive = await repository.loadArchive();
      final archivedThread = archive.threads.singleWhere(
        (thread) => thread.id == 'wheat',
      );
      expect(archivedThread.archivedAt, DateTime.utc(2026, 6));
      expect(archivedThread.archiveExpiresAt, DateTime.utc(2026, 7));
      expect(archive.cards, isEmpty);
    },
  );

  test('restore thread does not restore individually archived cards', () async {
    final repository = SampleCalendarRepository(
      clock: () => DateTime.utc(2026, 6),
    );

    await repository.archiveCard('quote');
    await repository.archiveThread('wheat');
    await repository.restoreThread('wheat');

    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
    expect(snapshot.threads.any((thread) => thread.id == 'wheat'), isTrue);
    expect(snapshot.cards.any((card) => card.id == 'request'), isTrue);
    expect(snapshot.cards.any((card) => card.id == 'quote'), isFalse);
  });

  test('delete forever permanently removes archived thread locally', () async {
    final repository = SampleCalendarRepository(
      clock: () => DateTime.utc(2026, 6),
    );

    await repository.archiveThread('wheat');
    await repository.deleteThreadForever('wheat');

    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
    final archive = await repository.loadArchive();
    expect(snapshot.threads.any((thread) => thread.id == 'wheat'), isFalse);
    expect(snapshot.cards.any((card) => card.threadId == 'wheat'), isFalse);
    expect(archive.threads.any((thread) => thread.id == 'wheat'), isFalse);
  });

  test('expired archive rows are not recoverable', () async {
    var now = DateTime.utc(2026, 6);
    final repository = SampleCalendarRepository(clock: () => now);

    await repository.archiveCard('quote');
    await repository.archiveThread('cereal');
    now = DateTime.utc(2026, 7, 2);

    final archive = await repository.loadArchive();
    expect(archive.cards, isEmpty);
    expect(archive.threads, isEmpty);
  });

  test('missing cards throw state errors', () {
    final repository = SampleCalendarRepository();

    expect(
      repository.rescheduleCard(
        cardId: 'missing-card',
        start: DateTime.utc(2026, 5, 23, 9),
        end: DateTime.utc(2026, 5, 23, 10),
      ),
      throwsStateError,
    );
    expect(repository.deleteCard('missing-card'), throwsStateError);
    expect(repository.archiveCard('missing-card'), throwsStateError);
    expect(repository.restoreCard('missing-card'), throwsStateError);
    expect(repository.deleteCardForever('missing-card'), throwsStateError);
    expect(repository.archiveThread('missing-thread'), throwsStateError);
    expect(repository.restoreThread('missing-thread'), throwsStateError);
    expect(repository.deleteThreadForever('missing-thread'), throwsStateError);
  });
}

void _expectPending(SyncStatus status, String operation) {
  expect(
    status,
    isA<PendingSyncStatus>().having(
      (status) => status.operation,
      'operation',
      operation,
    ),
  );
}
