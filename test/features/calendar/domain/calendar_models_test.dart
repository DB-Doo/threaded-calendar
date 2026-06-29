import 'dart:ui' show Color;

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

  test('task card exposes Google task identity and completion state', () {
    final card = TimelineCard(
      id: 'task-1',
      threadId: 'thread-1',
      title: 'Pay bill',
      kind: TimelineCardKind.task,
      start: DateTime.utc(2026, 5, 22, 9),
      end: DateTime.utc(2026, 5, 22, 10),
      syncStatus: const SyncStatus.synced(),
      googleTaskListId: '@default',
      googleTaskId: 'google-task-1',
      googleTaskStatus: GoogleTaskStatus.needsAction,
    );

    expect(card.isGoogleBacked, isTrue);
    expect(card.isGoogleTaskBacked, isTrue);
    expect(card.isCompletedTask, isFalse);

    final completed = card.completedTask(DateTime.utc(2026, 5, 22, 15));

    expect(completed.googleTaskStatus, GoogleTaskStatus.completed);
    expect(completed.googleTaskCompletedAt, DateTime.utc(2026, 5, 22, 15));
    expect(completed.isCompletedTask, isTrue);

    final reopened = completed.reopenedTask();

    expect(reopened.googleTaskStatus, GoogleTaskStatus.needsAction);
    expect(reopened.googleTaskCompletedAt, isNull);
    expect(reopened.isCompletedTask, isFalse);
  });

  test('partial Google task identity is not Google-backed', () {
    final cases = [
      _sampleCard().copyWith(googleTaskListId: '@default'),
      _sampleCard().copyWith(googleTaskId: 'google-task-1'),
      _sampleCard().copyWith(googleTaskListId: '@default', googleTaskId: ''),
      _sampleCard().copyWith(
        googleTaskListId: '   ',
        googleTaskId: 'google-task-1',
      ),
    ];

    for (final card in cases) {
      expect(card.isGoogleTaskBacked, isFalse);
      expect(card.isGoogleBacked, isFalse);
      expect(card.requiresDeleteConfirmation, isFalse);
    }
  });

  test('Google task identity backing uses SQL whitespace semantics', () {
    final asciiWhitespace = String.fromCharCodes([
      0x09,
      0x0a,
      0x0b,
      0x0c,
      0x0d,
      0x20,
    ]);

    expect(
      _sampleCard()
          .copyWith(
            googleTaskListId: asciiWhitespace,
            googleTaskId: 'google-task-1',
          )
          .isGoogleTaskBacked,
      isFalse,
    );
    expect(
      _sampleCard()
          .copyWith(googleTaskListId: '\u00a0', googleTaskId: '\u00a0')
          .isGoogleTaskBacked,
      isTrue,
    );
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
      googleTaskListId: '@default',
      googleTaskId: 'google-task-456',
      googleTaskStatus: GoogleTaskStatus.completed,
      googleTaskCompletedAt: DateTime.utc(2026, 5, 23, 11),
      syncStatus: const SyncStatus.synced(),
    );

    final cleared = card.copyWith(
      notes: null,
      googleCalendarId: null,
      googleEventId: null,
      googleTaskListId: null,
      googleTaskId: null,
      googleTaskStatus: null,
      googleTaskCompletedAt: null,
    );

    expect(cleared.notes, isNull);
    expect(cleared.googleCalendarId, isNull);
    expect(cleared.googleEventId, isNull);
    expect(cleared.googleTaskListId, isNull);
    expect(cleared.googleTaskId, isNull);
    expect(cleared.googleTaskStatus, isNull);
    expect(cleared.googleTaskCompletedAt, isNull);
    expect(cleared.requiresDeleteConfirmation, isFalse);
  });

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
}

TimelineCard _sampleCard() {
  return TimelineCard(
    id: 'card-archive',
    threadId: 'thread-1',
    title: 'Archive me',
    start: DateTime.utc(2026, 5, 23, 9),
    end: DateTime.utc(2026, 5, 23, 10),
    kind: TimelineCardKind.task,
    syncStatus: const SyncStatus.synced(),
  );
}
