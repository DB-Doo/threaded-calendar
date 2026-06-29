import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/application/calendar_controller.dart';
import 'package:threaded_calendar/features/calendar/data/calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/domain/calendar_models.dart';

void main() {
  test('controller loads sample timeline on build', () async {
    final controller = CalendarController(SampleCalendarRepository());
    final state = await controller.load(DateTime.utc(2026, 5, 22));

    expect(state.snapshot.cards, isNotEmpty);
    expect(state.visibleDate, DateTime.utc(2026, 5, 22));
  });

  test('controller can move a card', () async {
    final controller = CalendarController(SampleCalendarRepository());
    await controller.load(DateTime.utc(2026, 5, 22));

    await controller.rescheduleCard(
      cardId: 'quote',
      start: DateTime.utc(2026, 5, 21, 12),
      end: DateTime.utc(2026, 5, 21, 13),
    );

    final moved = controller.current.snapshot.cards.singleWhere(
      (card) => card.id == 'quote',
    );
    expect(moved.start, DateTime.utc(2026, 5, 21, 12));
    expect(moved.end, DateTime.utc(2026, 5, 21, 13));
  });

  test('controller refreshGoogle reloads current visible week', () async {
    final repository = _RecordingRepository();
    final controller = CalendarController(repository);
    await controller.load(DateTime.utc(2026, 5, 22));

    await controller.refreshGoogle();

    expect(repository.refreshGoogleCalls, 1);
    expect(repository.loadedDates, [
      DateTime.utc(2026, 5, 22),
      DateTime.utc(2026, 5, 22),
    ]);
  });

  test('controller completeCard reloads current visible week', () async {
    final repository = _RecordingRepository();
    final controller = CalendarController(repository);
    await controller.load(DateTime.utc(2026, 5, 22));

    await controller.completeCard('quote', isCompleted: true);

    expect(repository.completedCards, {'quote': true});
    expect(repository.loadedDates, [
      DateTime.utc(2026, 5, 22),
      DateTime.utc(2026, 5, 22),
    ]);
  });

  test(
    'reschedule before load throws without moving the repository card',
    () async {
      final repository = SampleCalendarRepository();
      final controller = CalendarController(repository);

      expect(
        controller.rescheduleCard(
          cardId: 'quote',
          start: DateTime.utc(2026, 5, 21, 12),
          end: DateTime.utc(2026, 5, 21, 13),
        ),
        throwsStateError,
      );

      final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
      final quote = snapshot.cards.singleWhere((card) => card.id == 'quote');
      expect(quote.start, DateTime.utc(2026, 5, 19, 10));
      expect(quote.end, DateTime.utc(2026, 5, 19, 11));
    },
  );

  test('controller can create, update, and delete a card', () async {
    final controller = CalendarController(SampleCalendarRepository());
    await controller.load(DateTime.utc(2026, 5, 22));

    final card = TimelineCard(
      id: 'follow-up',
      threadId: 'reminders',
      title: 'Follow up',
      start: DateTime.utc(2026, 5, 22, 16),
      end: DateTime.utc(2026, 5, 22, 17),
      kind: TimelineCardKind.task,
      syncStatus: const SyncStatus.synced(),
    );

    await controller.createCard(card);

    final created = controller.current.snapshot.cards.singleWhere(
      (item) => item.id == 'follow-up',
    );
    expect(created.title, 'Follow up');
    expect(
      created.syncStatus,
      isA<PendingSyncStatus>().having(
        (status) => status.operation,
        'operation',
        'create',
      ),
    );

    await controller.updateCard(created.copyWith(title: 'Updated follow up'));

    final updated = controller.current.snapshot.cards.singleWhere(
      (item) => item.id == 'follow-up',
    );
    expect(updated.title, 'Updated follow up');
    expect(
      updated.syncStatus,
      isA<PendingSyncStatus>().having(
        (status) => status.operation,
        'operation',
        'update',
      ),
    );

    await controller.deleteCard('follow-up');

    expect(
      controller.current.snapshot.cards.any((item) => item.id == 'follow-up'),
      isFalse,
    );
  });

  test('controller can archive and restore a card', () async {
    final controller = CalendarController(
      SampleCalendarRepository(clock: () => DateTime.utc(2026, 6)),
    );
    await controller.load(DateTime.utc(2026, 5, 22));

    await controller.archiveCard('quote');

    expect(
      controller.current.snapshot.cards.any((item) => item.id == 'quote'),
      isFalse,
    );
    final archive = await controller.loadArchive();
    expect(archive.cards.single.id, 'quote');

    await controller.restoreCard('quote');

    expect(
      controller.current.snapshot.cards.any((item) => item.id == 'quote'),
      isTrue,
    );
    expect((await controller.loadArchive()).cards, isEmpty);
  });

  test('controller can archive and restore a thread', () async {
    final controller = CalendarController(
      SampleCalendarRepository(clock: () => DateTime.utc(2026, 6)),
    );
    await controller.load(DateTime.utc(2026, 5, 22));

    await controller.archiveThread('wheat');

    expect(
      controller.current.snapshot.threads.any((item) => item.id == 'wheat'),
      isFalse,
    );
    expect(
      controller.current.snapshot.cards.any((item) => item.threadId == 'wheat'),
      isFalse,
    );
    final archive = await controller.loadArchive();
    expect(archive.threads.single.id, 'wheat');

    await controller.restoreThread('wheat');

    expect(
      controller.current.snapshot.threads.any((item) => item.id == 'wheat'),
      isTrue,
    );
    expect(
      controller.current.snapshot.cards.any((item) => item.id == 'quote'),
      isTrue,
    );
  });

  test('controller can delete archived items forever', () async {
    final controller = CalendarController(
      SampleCalendarRepository(clock: () => DateTime.utc(2026, 6)),
    );
    await controller.load(DateTime.utc(2026, 5, 22));

    await controller.archiveCard('quote');
    await controller.deleteCardForever('quote');
    await controller.archiveThread('cereal');
    await controller.deleteThreadForever('cereal');

    final archive = await controller.loadArchive();
    expect(archive.cards, isEmpty);
    expect(archive.threads, isEmpty);
    expect(
      controller.current.snapshot.cards.any((item) => item.id == 'quote'),
      isFalse,
    );
    expect(
      controller.current.snapshot.threads.any((item) => item.id == 'cereal'),
      isFalse,
    );
  });

  test(
    'reschedule errors preserve the loaded snapshot and set errorMessage',
    () async {
      final repository = _FailingWriteRepository();
      final controller = CalendarController(repository);
      final loaded = await controller.load(DateTime.utc(2026, 5, 22));

      await controller.rescheduleCard(
        cardId: 'quote',
        start: DateTime.utc(2026, 5, 21, 12),
        end: DateTime.utc(2026, 5, 21, 13),
      );

      expect(controller.current.visibleDate, DateTime.utc(2026, 5, 22));
      expect(controller.current.snapshot, same(loaded.snapshot));
      expect(
        controller.current.errorMessage,
        'Bad state: calendar write failed',
      );
    },
  );

  test(
    'create, update, and delete errors preserve snapshot and set errorMessage',
    () async {
      final operations = <Future<void> Function(CalendarController)>[
        (controller) => controller.createCard(_followUpCard()),
        (controller) => controller.updateCard(_followUpCard()),
        (controller) => controller.deleteCard('follow-up'),
      ];

      for (final operation in operations) {
        final repository = _FailingWriteRepository();
        final controller = CalendarController(repository);
        final loaded = await controller.load(DateTime.utc(2026, 5, 22));

        await operation(controller);

        expect(controller.current.visibleDate, DateTime.utc(2026, 5, 22));
        expect(controller.current.snapshot, same(loaded.snapshot));
        expect(
          controller.current.errorMessage,
          'Bad state: calendar write failed',
        );
      }
    },
  );

  test(
    'archive errors preserve the loaded snapshot and set errorMessage',
    () async {
      final operations = <Future<void> Function(CalendarController)>[
        (controller) => controller.archiveCard('quote'),
        (controller) => controller.restoreCard('quote'),
        (controller) => controller.deleteCardForever('quote'),
        (controller) => controller.archiveThread('reminders'),
        (controller) => controller.restoreThread('reminders'),
        (controller) => controller.deleteThreadForever('reminders'),
      ];

      for (final operation in operations) {
        final repository = _FailingWriteRepository();
        final controller = CalendarController(repository);
        final loaded = await controller.load(DateTime.utc(2026, 5, 22));

        await operation(controller);

        expect(controller.current.visibleDate, DateTime.utc(2026, 5, 22));
        expect(controller.current.snapshot, same(loaded.snapshot));
        expect(
          controller.current.errorMessage,
          'Bad state: calendar write failed',
        );
      }
    },
  );

  test(
    'refresh and complete errors preserve snapshot and set errorMessage',
    () async {
      final operations = <Future<void> Function(CalendarController)>[
        (controller) => controller.refreshGoogle(),
        (controller) => controller.completeCard('quote', isCompleted: true),
      ];

      for (final operation in operations) {
        final repository = _FailingWriteRepository();
        final controller = CalendarController(repository);
        final loaded = await controller.load(DateTime.utc(2026, 5, 22));

        await operation(controller);

        expect(controller.current.visibleDate, DateTime.utc(2026, 5, 22));
        expect(controller.current.snapshot, same(loaded.snapshot));
        expect(
          controller.current.errorMessage,
          'Bad state: calendar write failed',
        );
      }
    },
  );
}

TimelineCard _followUpCard() {
  return TimelineCard(
    id: 'follow-up',
    threadId: 'reminders',
    title: 'Follow up',
    start: DateTime.utc(2026, 5, 22, 16),
    end: DateTime.utc(2026, 5, 22, 17),
    kind: TimelineCardKind.task,
    syncStatus: const SyncStatus.synced(),
  );
}

final class _RecordingRepository implements CalendarRepository {
  final loadedDates = <DateTime>[];
  final completedCards = <String, bool>{};
  var refreshGoogleCalls = 0;

  final _snapshot = CalendarSnapshot(
    visibleDate: DateTime.utc(2026, 5, 22),
    threads: const [
      CalendarThread(
        id: 'reminders',
        name: 'Reminders',
        group: 'Personal',
        color: Color(0xFFDB2777),
      ),
    ],
    cards: [
      TimelineCard(
        id: 'quote',
        threadId: 'reminders',
        title: 'Supplier quote',
        start: DateTime.utc(2026, 5, 19, 10),
        end: DateTime.utc(2026, 5, 19, 11),
        kind: TimelineCardKind.event,
        syncStatus: const SyncStatus.synced(),
      ),
    ],
    dependencies: const [],
  );

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    loadedDates.add(visibleDate);
    return _snapshot;
  }

  @override
  Future<CalendarArchiveSnapshot> loadArchive() async {
    return const CalendarArchiveSnapshot(cards: [], threads: []);
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) async => card;

  @override
  Future<TimelineCard> updateCard(TimelineCard card) async => card;

  @override
  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) async {
    return _snapshot.cards.first.rescheduled(start: start, end: end);
  }

  @override
  Future<void> refreshGoogle() async {
    refreshGoogleCalls += 1;
  }

  @override
  Future<void> completeCard(String cardId, {required bool isCompleted}) async {
    completedCards[cardId] = isCompleted;
  }

  @override
  Future<void> deleteCard(String cardId) async {}

  @override
  Future<void> archiveCard(String cardId) async {}

  @override
  Future<void> restoreCard(String cardId) async {}

  @override
  Future<void> deleteCardForever(String cardId) async {}

  @override
  Future<void> archiveThread(String threadId) async {}

  @override
  Future<void> restoreThread(String threadId) async {}

  @override
  Future<void> deleteThreadForever(String threadId) async {}
}

final class _FailingWriteRepository implements CalendarRepository {
  final _snapshot = CalendarSnapshot(
    visibleDate: DateTime.utc(2026, 5, 22),
    threads: const [
      CalendarThread(
        id: 'reminders',
        name: 'Reminders',
        group: 'Personal',
        color: Color(0xFFDB2777),
      ),
    ],
    cards: [
      TimelineCard(
        id: 'quote',
        threadId: 'reminders',
        title: 'Supplier quote',
        start: DateTime.utc(2026, 5, 19, 10),
        end: DateTime.utc(2026, 5, 19, 11),
        kind: TimelineCardKind.event,
        syncStatus: const SyncStatus.synced(),
      ),
    ],
    dependencies: const [],
  );

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    return _snapshot;
  }

  @override
  Future<CalendarArchiveSnapshot> loadArchive() {
    throw StateError('calendar write failed');
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) {
    throw StateError('calendar write failed');
  }

  @override
  Future<TimelineCard> updateCard(TimelineCard card) {
    throw StateError('calendar write failed');
  }

  @override
  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) {
    throw StateError('calendar write failed');
  }

  @override
  Future<void> refreshGoogle() {
    throw StateError('calendar write failed');
  }

  @override
  Future<void> completeCard(String cardId, {required bool isCompleted}) {
    throw StateError('calendar write failed');
  }

  @override
  Future<void> deleteCard(String cardId) {
    throw StateError('calendar write failed');
  }

  @override
  Future<void> archiveCard(String cardId) {
    throw StateError('calendar write failed');
  }

  @override
  Future<void> restoreCard(String cardId) {
    throw StateError('calendar write failed');
  }

  @override
  Future<void> deleteCardForever(String cardId) {
    throw StateError('calendar write failed');
  }

  @override
  Future<void> archiveThread(String threadId) {
    throw StateError('calendar write failed');
  }

  @override
  Future<void> restoreThread(String threadId) {
    throw StateError('calendar write failed');
  }

  @override
  Future<void> deleteThreadForever(String threadId) {
    throw StateError('calendar write failed');
  }
}
