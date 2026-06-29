import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/data/calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/domain/calendar_models.dart';
import 'package:threaded_calendar/features/calendar/presentation/archive_card_dialog.dart';
import 'package:threaded_calendar/features/calendar/presentation/archive_view.dart';
import 'package:threaded_calendar/features/calendar/presentation/calendar_home_screen.dart';
import 'package:threaded_calendar/features/calendar/presentation/edit_card_sheet.dart';
import 'package:threaded_calendar/features/calendar/presentation/mobile/focused_day_view.dart';
import 'package:threaded_calendar/features/calendar/presentation/sync_banner.dart';
import 'package:threaded_calendar/features/calendar/presentation/timeline/timeline_card_view.dart';
import 'package:threaded_calendar/features/calendar/presentation/timeline/week_timeline_view.dart';

void main() {
  testWidgets('shows sync banner from loaded card statuses', (tester) async {
    await _pumpHome(tester);

    expect(find.byType(SyncBanner), findsOneWidget);
    expect(find.text('1 conflict needs review'), findsOneWidget);
  });

  testWidgets('shows pending sync banner from loaded card statuses', (
    tester,
  ) async {
    await _pumpHome(tester, repository: _PendingOnlyRepository());

    expect(find.byType(SyncBanner), findsOneWidget);
    expect(find.text('1 pending change'), findsOneWidget);
    expect(find.text('1 conflict needs review'), findsNothing);
  });

  testWidgets('shows failed sync banner from loaded card statuses', (
    tester,
  ) async {
    await _pumpHome(tester, repository: _FailedOnlyRepository());

    expect(find.byType(SyncBanner), findsOneWidget);
    expect(find.text('1 failed change'), findsOneWidget);
    expect(find.text('All changes synced'), findsNothing);
  });

  testWidgets('card tap edits a sample card title', (tester) async {
    await _pumpHome(tester);

    await tester.tap(find.text('Supplier quote'));
    await tester.pumpAndSettle();

    expect(find.byType(EditCardSheet), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Updated supplier quote');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Updated supplier quote'), findsOneWidget);
    expect(find.text('Supplier quote'), findsNothing);
  });

  testWidgets('loaded mutation errors can be dismissed back to sync status', (
    tester,
  ) async {
    await _pumpHome(tester, repository: _FailingUpdateRepository());

    await tester.tap(find.text('Supplier quote'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Broken update');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.textContaining('update failed'), findsOneWidget);
    expect(find.text('1 conflict needs review'), findsNothing);

    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();

    expect(find.textContaining('update failed'), findsNothing);
    expect(find.text('1 conflict needs review'), findsOneWidget);
  });

  testWidgets('archive icon confirms and hides a sample card', (tester) async {
    await _pumpHome(tester);

    await tester.tap(
      find.descendant(
        of: _timelineCard('quote'),
        matching: find.byTooltip('Archive'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ArchiveCardDialog), findsOneWidget);
    expect(find.text('Archive event?'), findsOneWidget);
    expect(find.textContaining('restored for 30 days'), findsOneWidget);

    await tester.tap(find.text('Archive').last);
    await tester.pumpAndSettle();

    expect(find.text('Supplier quote'), findsNothing);
  });

  testWidgets('archive view restores archived events', (tester) async {
    await _pumpHome(tester);

    await _archiveQuote(tester);
    await _openArchive(tester);

    expect(find.byType(ArchiveView), findsOneWidget);
    expect(find.text('Events'), findsOneWidget);
    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('Supplier quote'), findsOneWidget);

    await tester.tap(find.text('Restore').first);
    await tester.pumpAndSettle();

    expect(find.text('Supplier quote'), findsOneWidget);
  });

  testWidgets('archive view deletes archived events forever', (tester) async {
    await _pumpHome(tester);

    await _archiveQuote(tester);
    await _openArchive(tester);

    await tester.tap(find.text('Delete forever').first);
    await tester.pumpAndSettle();

    expect(find.text('Supplier quote'), findsNothing);

    await _openArchive(tester);

    expect(find.text('No recoverable archived items'), findsOneWidget);
  });

  testWidgets('thread archive hides and restores a project', (tester) async {
    await _pumpHome(tester);

    await tester.tap(find.byTooltip('Archive project').first);
    await tester.pumpAndSettle();

    expect(find.text('Archive project?'), findsOneWidget);

    await tester.tap(find.text('Archive').last);
    await tester.pumpAndSettle();

    expect(find.text('Wheat export'), findsNothing);
    expect(find.text('Supplier quote'), findsNothing);

    await _openArchive(tester);

    expect(find.text('Wheat export'), findsOneWidget);

    await tester.tap(find.text('Restore').first);
    await tester.pumpAndSettle();

    expect(find.text('Wheat export'), findsOneWidget);
    expect(find.text('Supplier quote'), findsOneWidget);
  });

  testWidgets('create affordance adds a sample card to the first thread', (
    tester,
  ) async {
    await _pumpHome(tester);

    await tester.tap(find.byTooltip('Create sample card'));
    await tester.pumpAndSettle();

    expect(find.byType(EditCardSheet), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Water plants');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Water plants'), findsOneWidget);
    final createdCard = tester.widget<TimelineCardView>(
      find.ancestor(
        of: find.text('Water plants'),
        matching: find.byType(TimelineCardView),
      ),
    );
    expect(createdCard.card.threadId, 'wheat');
    expect(
      createdCard.card.id,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
  });

  testWidgets('drag reschedule moves a sample card locally', (tester) async {
    await _pumpHome(tester);

    await tester.drag(_timelineCard('quote'), Offset(_dayWidth(tester) * 2, 0));
    await tester.pumpAndSettle();

    final quote = _timelineCard('quote');
    final thursdayColumnLeft = _dayColumnLeft(tester, 'THU 21');

    expect(
      tester.getTopLeft(quote).dx - thursdayColumnLeft,
      moreOrLessEquals(WeekTimelineView.cardHorizontalInset, epsilon: 0.01),
    );
  });

  testWidgets(
    'narrow layout uses focused day view and keeps actions reachable',
    (tester) async {
      await _pumpHome(tester, surfaceSize: const Size(390, 844));

      expect(find.byType(FocusedDayView), findsOneWidget);
      expect(find.byType(WeekTimelineView), findsNothing);
      expect(find.text('First draft received'), findsOneWidget);
      expect(find.text('Supplier quote'), findsNothing);
      expect(find.byTooltip('Create sample card'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Archive'),
        ),
        findsOneWidget,
      );
      expect(find.byType(NavigationDestination), findsNWidgets(3));

      await tester.tap(find.text('First draft received'));
      await tester.pumpAndSettle();

      expect(find.byType(EditCardSheet), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Updated mobile draft');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Updated mobile draft'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text('Updated mobile draft'),
            matching: find.byType(Card),
          ),
          matching: find.byTooltip('Archive'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ArchiveCardDialog), findsOneWidget);
    },
  );
}

Finder _timelineCard(String id) {
  return find.byWidgetPredicate(
    (widget) => widget is TimelineCardView && widget.card.id == id,
  );
}

double _dayWidth(WidgetTester tester) {
  final timelineWidth =
      tester.getSize(find.byType(WeekTimelineView)).width -
      WeekTimelineView.sidebarWidth;
  return timelineWidth / 7;
}

double _dayColumnLeft(WidgetTester tester, String dayLabel) {
  return tester.getCenter(find.text(dayLabel)).dx - _dayWidth(tester) / 2;
}

Future<void> _pumpHome(
  WidgetTester tester, {
  Size surfaceSize = const Size(1200, 800),
  CalendarRepository? repository,
}) async {
  await tester.binding.setSurfaceSize(surfaceSize);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(home: CalendarHomeScreen(repository: repository)),
  );
  await tester.pumpAndSettle();
}

Future<void> _archiveQuote(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: _timelineCard('quote'),
      matching: find.byTooltip('Archive'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Archive').last);
  await tester.pumpAndSettle();
}

Future<void> _openArchive(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(AppBar),
      matching: find.byTooltip('Archive'),
    ),
  );
  await tester.pumpAndSettle();
}

mixin _UnsupportedArchiveOperations implements CalendarRepository {
  @override
  Future<CalendarArchiveSnapshot> loadArchive() async {
    return const CalendarArchiveSnapshot(cards: [], threads: []);
  }

  @override
  Future<void> refreshGoogle() {
    throw UnimplementedError();
  }

  @override
  Future<void> completeCard(String cardId, {required bool isCompleted}) {
    throw UnimplementedError();
  }

  @override
  Future<void> archiveCard(String cardId) {
    throw UnimplementedError();
  }

  @override
  Future<void> restoreCard(String cardId) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteCardForever(String cardId) {
    throw UnimplementedError();
  }

  @override
  Future<void> archiveThread(String threadId) {
    throw UnimplementedError();
  }

  @override
  Future<void> restoreThread(String threadId) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteThreadForever(String threadId) {
    throw UnimplementedError();
  }
}

final class _PendingOnlyRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    return CalendarSnapshot(
      visibleDate: visibleDate,
      threads: const [
        CalendarThread(
          id: 'personal',
          name: 'Personal',
          group: 'Personal',
          color: Color(0xFF0F766E),
        ),
      ],
      cards: [
        TimelineCard(
          id: 'pending-card',
          threadId: 'personal',
          title: 'Pending follow up',
          start: DateTime.utc(2026, 5, 22, 9),
          end: DateTime.utc(2026, 5, 22, 10),
          kind: TimelineCardKind.task,
          syncStatus: const SyncStatus.pending('update'),
        ),
      ],
      dependencies: const [],
    );
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) {
    throw UnimplementedError();
  }

  @override
  Future<TimelineCard> updateCard(TimelineCard card) {
    throw UnimplementedError();
  }

  @override
  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteCard(String cardId) {
    throw UnimplementedError();
  }
}

final class _FailedOnlyRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    return CalendarSnapshot(
      visibleDate: visibleDate,
      threads: const [
        CalendarThread(
          id: 'personal',
          name: 'Personal',
          group: 'Personal',
          color: Color(0xFF0F766E),
        ),
      ],
      cards: [
        TimelineCard(
          id: 'failed-card',
          threadId: 'personal',
          title: 'Failed follow up',
          start: DateTime.utc(2026, 5, 22, 9),
          end: DateTime.utc(2026, 5, 22, 10),
          kind: TimelineCardKind.task,
          syncStatus: const SyncStatus.failed('network'),
        ),
      ],
      dependencies: const [],
    );
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) {
    throw UnimplementedError();
  }

  @override
  Future<TimelineCard> updateCard(TimelineCard card) {
    throw UnimplementedError();
  }

  @override
  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteCard(String cardId) {
    throw UnimplementedError();
  }
}

final class _FailingUpdateRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  _FailingUpdateRepository() : _delegate = SampleCalendarRepository();

  final SampleCalendarRepository _delegate;

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) {
    return _delegate.loadWeek(visibleDate);
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) {
    return _delegate.createCard(card);
  }

  @override
  Future<TimelineCard> updateCard(TimelineCard card) {
    throw StateError('update failed');
  }

  @override
  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) {
    return _delegate.rescheduleCard(cardId: cardId, start: start, end: end);
  }

  @override
  Future<void> deleteCard(String cardId) {
    return _delegate.deleteCard(cardId);
  }
}
