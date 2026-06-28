import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/data/calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/domain/calendar_models.dart';
import 'package:threaded_calendar/features/calendar/presentation/timeline/dependency_layer.dart';
import 'package:threaded_calendar/features/calendar/presentation/timeline/timeline_card_view.dart';
import 'package:threaded_calendar/features/calendar/presentation/timeline/week_timeline_view.dart';

void main() {
  testWidgets('week timeline renders threads, days, cards, and sync markers', (
    tester,
  ) async {
    await _pumpWeek(tester);

    expect(find.text('Wheat export'), findsOneWidget);
    expect(find.text('FRI 22'), findsOneWidget);
    expect(find.text('Supplier quote'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(_dependencyPaint, findsOneWidget);

    final fridayLabel = find.text('FRI 22');
    final fridayCard = _timelineCard('contract');

    expect(fridayLabel, findsOneWidget);
    expect(fridayCard, findsOneWidget);
    final fridayColumnLeft = _dayColumnLeft(tester, 'FRI 22');
    expect(
      tester.getTopLeft(fridayCard).dx - fridayColumnLeft,
      moreOrLessEquals(WeekTimelineView.cardHorizontalInset, epsilon: 0.01),
    );
  });

  testWidgets('thread labels align with timeline rows', (tester) async {
    await _pumpWeek(tester);

    final timelineTop = tester.getTopLeft(find.byType(WeekTimelineView)).dy;

    expect(
      tester.getTopLeft(find.text('Wheat export')).dy - timelineTop,
      moreOrLessEquals(
        WeekTimelineView.headerHeight + WeekTimelineView.cardTopInset,
        epsilon: 0.01,
      ),
    );
  });

  testWidgets('body highlight follows the visible selected day', (
    tester,
  ) async {
    await _pumpWeek(tester, visibleDate: DateTime.utc(2026, 5, 20));

    final highlightedBodyColumn = find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).color == const Color(0xFFE0F2FE),
    );

    expect(find.text('WED 20'), findsOneWidget);
    expect(highlightedBodyColumn, findsOneWidget);
    expect(
      tester.getTopLeft(highlightedBodyColumn).dx,
      moreOrLessEquals(_dayColumnLeft(tester, 'WED 20'), epsilon: 0.01),
    );
  });

  testWidgets('cards stay within responsive day columns', (tester) async {
    await _pumpWeek(tester, surfaceSize: const Size(840, 800));

    final fridayCard = _timelineCard('contract');
    final fridayColumnLeft = _dayColumnLeft(tester, 'FRI 22');
    final dayWidth = _dayWidth(tester);

    expect(fridayCard, findsOneWidget);
    expect(
      tester.getTopLeft(fridayCard).dx - fridayColumnLeft,
      moreOrLessEquals(WeekTimelineView.cardHorizontalInset, epsilon: 0.01),
    );
    expect(
      tester.getTopRight(fridayCard).dx,
      lessThanOrEqualTo(fridayColumnLeft + dayWidth + 0.01),
    );
  });

  testWidgets('no-callback mode does not expose enabled mutation affordances', (
    tester,
  ) async {
    await _pumpWeek(tester);

    final quoteGestures = tester.widgetList<GestureDetector>(
      find.ancestor(
        of: _timelineCard('quote'),
        matching: find.byType(GestureDetector),
      ),
    );
    expect(find.byTooltip('Archive'), findsNothing);
    expect(find.byTooltip('Archive project'), findsNothing);
    expect(quoteGestures.where((gesture) => gesture.onTap != null), isEmpty);
    expect(find.byType(DragTarget<String>), findsNothing);
    expect(_draggableCards, findsNothing);
  });

  testWidgets('card tap callback supports edit entry', (tester) async {
    String? tappedCardId;

    await _pumpWeek(tester, onCardTap: (card) => tappedCardId = card.id);

    await tester.tap(find.text('Supplier quote'));
    await tester.pumpAndSettle();

    expect(tappedCardId, 'quote');
  });

  testWidgets('archive action does not also trigger card tap', (tester) async {
    String? tappedCardId;
    String? archivedCardId;

    await _pumpWeek(
      tester,
      onCardTap: (card) => tappedCardId = card.id,
      onArchiveCard: (card) => archivedCardId = card.id,
    );

    await tester.tap(
      find.descendant(
        of: _timelineCard('quote'),
        matching: find.byTooltip('Archive'),
      ),
    );
    await tester.pumpAndSettle();

    expect(archivedCardId, 'quote');
    expect(tappedCardId, isNull);
  });

  testWidgets('thread archive callback supports project archive entry', (
    tester,
  ) async {
    String? archivedThreadId;

    await _pumpWeek(
      tester,
      onArchiveThread: (thread) => archivedThreadId = thread.id,
    );

    await tester.tap(find.byTooltip('Archive project').first);
    await tester.pumpAndSettle();

    expect(archivedThreadId, 'wheat');
  });

  testWidgets('failed cards show a failed sync marker', (tester) async {
    final snapshot = await _sampleSnapshot();
    final failedQuote = snapshot.cards
        .singleWhere((card) => card.id == 'quote')
        .copyWith(syncStatus: const SyncStatus.failed('network'));

    await _pumpSnapshot(tester, snapshot.copyWithCard(failedQuote));

    expect(find.text('Failed'), findsOneWidget);
  });

  testWidgets('drag reschedule passes start and end times', (tester) async {
    String? rescheduledCardId;
    DateTime? rescheduledStart;
    DateTime? rescheduledEnd;

    await _pumpWeek(
      tester,
      onReschedule: (cardId, start, end) {
        rescheduledCardId = cardId;
        rescheduledStart = start;
        rescheduledEnd = end;
      },
    );

    await tester.drag(_timelineCard('quote'), Offset(_dayWidth(tester) * 2, 0));
    await tester.pumpAndSettle();

    expect(rescheduledCardId, 'quote');
    expect(rescheduledStart, DateTime.utc(2026, 5, 21, 10));
    expect(rescheduledEnd, DateTime.utc(2026, 5, 21, 11));
  });

  testWidgets('drag reschedule preserves non-one-hour duration', (
    tester,
  ) async {
    String? rescheduledCardId;
    DateTime? rescheduledStart;
    DateTime? rescheduledEnd;
    final snapshot = await _sampleSnapshot();
    final longQuote = snapshot.cards
        .singleWhere((card) => card.id == 'quote')
        .copyWith(end: DateTime.utc(2026, 5, 19, 11, 30));

    await _pumpSnapshot(
      tester,
      snapshot.copyWithCard(longQuote),
      onReschedule: (cardId, start, end) {
        rescheduledCardId = cardId;
        rescheduledStart = start;
        rescheduledEnd = end;
      },
    );

    await tester.drag(_timelineCard('quote'), Offset(_dayWidth(tester) * 2, 0));
    await tester.pumpAndSettle();

    expect(rescheduledCardId, 'quote');
    expect(rescheduledStart, DateTime.utc(2026, 5, 21, 10));
    expect(rescheduledEnd, DateTime.utc(2026, 5, 21, 11, 30));
  });

  testWidgets('drag reschedule accepts drops over occupied cards', (
    tester,
  ) async {
    String? rescheduledCardId;
    DateTime? rescheduledStart;
    DateTime? rescheduledEnd;

    await _pumpWeek(
      tester,
      onReschedule: (cardId, start, end) {
        rescheduledCardId = cardId;
        rescheduledStart = start;
        rescheduledEnd = end;
      },
    );

    final quoteCenter = tester.getCenter(_timelineCard('quote'));
    final contractCenter = tester.getCenter(_timelineCard('contract'));

    await tester.dragFrom(quoteCenter, contractCenter - quoteCenter);
    await tester.pumpAndSettle();

    expect(rescheduledCardId, 'quote');
    expect(rescheduledStart, DateTime.utc(2026, 5, 22, 10));
    expect(rescheduledEnd, DateTime.utc(2026, 5, 22, 11));
  });
}

final Finder _dependencyPaint = find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is DependencyPainter,
);

Finder _timelineCard(String id) {
  return find.byWidgetPredicate(
    (widget) => widget is TimelineCardView && widget.card.id == id,
  );
}

final Finder _draggableCards = find.byWidgetPredicate(
  (widget) => widget is Draggable<String>,
);

double _dayWidth(WidgetTester tester) {
  final timelineWidth =
      tester.getSize(find.byType(WeekTimelineView)).width -
      WeekTimelineView.sidebarWidth;
  return timelineWidth / 7;
}

double _dayColumnLeft(WidgetTester tester, String dayLabel) {
  return tester.getCenter(find.text(dayLabel)).dx - _dayWidth(tester) / 2;
}

Future<void> _pumpWeek(
  WidgetTester tester, {
  Size surfaceSize = const Size(1200, 800),
  DateTime? visibleDate,
  ValueChanged<TimelineCard>? onCardTap,
  ValueChanged<TimelineCard>? onArchiveCard,
  ValueChanged<CalendarThread>? onArchiveThread,
  void Function(String cardId, DateTime start, DateTime end)? onReschedule,
}) async {
  await _pumpSnapshot(
    tester,
    await SampleCalendarRepository().loadWeek(
      visibleDate ?? DateTime.utc(2026, 5, 22),
    ),
    surfaceSize: surfaceSize,
    onCardTap: onCardTap,
    onArchiveCard: onArchiveCard,
    onArchiveThread: onArchiveThread,
    onReschedule: onReschedule,
  );
}

Future<CalendarSnapshot> _sampleSnapshot({DateTime? visibleDate}) {
  return SampleCalendarRepository().loadWeek(
    visibleDate ?? DateTime.utc(2026, 5, 22),
  );
}

Future<void> _pumpSnapshot(
  WidgetTester tester,
  CalendarSnapshot snapshot, {
  Size surfaceSize = const Size(1200, 800),
  ValueChanged<TimelineCard>? onCardTap,
  ValueChanged<TimelineCard>? onArchiveCard,
  ValueChanged<CalendarThread>? onArchiveThread,
  void Function(String cardId, DateTime start, DateTime end)? onReschedule,
}) async {
  await tester.binding.setSurfaceSize(surfaceSize);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: surfaceSize.width,
          height: surfaceSize.height,
          child: WeekTimelineView(
            snapshot: snapshot,
            onCardTap: onCardTap,
            onArchiveCard: onArchiveCard,
            onArchiveThread: onArchiveThread,
            onReschedule: onReschedule,
          ),
        ),
      ),
    ),
  );
}

extension on CalendarSnapshot {
  CalendarSnapshot copyWithCard(TimelineCard replacement) {
    return CalendarSnapshot(
      visibleDate: visibleDate,
      threads: threads,
      cards: [
        for (final card in cards)
          if (card.id == replacement.id) replacement else card,
      ],
      dependencies: dependencies,
    );
  }
}
