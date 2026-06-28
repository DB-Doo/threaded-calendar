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
