import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/data/calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/domain/calendar_models.dart';
import 'package:threaded_calendar/features/calendar/presentation/calendar_home_screen.dart';
import 'package:threaded_calendar/features/calendar/presentation/delete_card_dialog.dart';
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

  testWidgets('delete icon confirms and removes a sample card', (tester) async {
    await _pumpHome(tester);

    await tester.tap(
      find.descendant(
        of: _timelineCard('quote'),
        matching: find.byTooltip('Delete'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DeleteCardDialog), findsOneWidget);
    expect(find.text('Delete real Google Calendar event?'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Supplier quote'), findsNothing);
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
          matching: find.byTooltip('Delete'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DeleteCardDialog), findsOneWidget);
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

final class _PendingOnlyRepository implements CalendarRepository {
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

final class _FailedOnlyRepository implements CalendarRepository {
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

final class _FailingUpdateRepository implements CalendarRepository {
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
