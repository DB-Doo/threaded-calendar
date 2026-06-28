import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/domain/calendar_models.dart';

void main() {
  test('card can be rescheduled without changing identity', () {
    final card = TimelineCard(
      id: 'card-1',
      threadId: 'thread-1',
      title: 'Supplier quote',
      start: DateTime.utc(2026, 5, 19, 14),
      end: DateTime.utc(2026, 5, 19, 15),
      kind: TimelineCardKind.event,
      syncStatus: const SyncStatus.synced(),
    );

    final moved = card.rescheduled(
      start: DateTime.utc(2026, 5, 20, 9),
      end: DateTime.utc(2026, 5, 20, 10),
    );

    expect(moved.id, 'card-1');
    expect(moved.start, DateTime.utc(2026, 5, 20, 9));
    expect(moved.end, DateTime.utc(2026, 5, 20, 10));
  });

  test('dependency links preserve direction', () {
    const link = DependencyLink(
      id: 'dep-1',
      sourceCardId: 'request',
      targetCardId: 'quote',
    );

    expect(link.sourceCardId, 'request');
    expect(link.targetCardId, 'quote');
  });

  test('google backed cards require delete confirmation', () {
    final card = TimelineCard(
      id: 'card-2',
      threadId: 'thread-1',
      title: 'Contract sent',
      start: DateTime.utc(2026, 5, 22, 9),
      end: DateTime.utc(2026, 5, 22, 10),
      kind: TimelineCardKind.event,
      googleEventId: 'google-event-123',
      syncStatus: const SyncStatus.synced(),
    );

    expect(card.requiresDeleteConfirmation, isTrue);
  });

  test('copyWith can clear nullable card fields', () {
    final card = TimelineCard(
      id: 'card-3',
      threadId: 'thread-1',
      title: 'Permit review',
      start: DateTime.utc(2026, 5, 23, 9),
      end: DateTime.utc(2026, 5, 23, 10),
      kind: TimelineCardKind.task,
      notes: 'Call inspector first',
      googleCalendarId: 'primary',
      googleEventId: 'google-event-456',
      syncStatus: const SyncStatus.synced(),
    );

    final cleared = card.copyWith(
      notes: null,
      googleCalendarId: null,
      googleEventId: null,
    );

    expect(cleared.notes, isNull);
    expect(cleared.googleCalendarId, isNull);
    expect(cleared.googleEventId, isNull);
    expect(cleared.requiresDeleteConfirmation, isFalse);
  });
}
