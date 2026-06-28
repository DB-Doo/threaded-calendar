import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/presentation/timeline/timeline_card_view.dart';
import 'package:threaded_calendar/features/calendar/presentation/timeline/week_timeline_view.dart';

void main() {
  testWidgets('week timeline renders threads, days, cards, and sync markers', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final snapshot = await SampleCalendarRepository().loadWeek(
      DateTime.utc(2026, 5, 22),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1200,
            height: 800,
            child: WeekTimelineView(snapshot: snapshot),
          ),
        ),
      ),
    );

    expect(find.text('Wheat export'), findsOneWidget);
    expect(find.text('FRI 22'), findsOneWidget);
    expect(find.text('Supplier quote'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);

    final fridayLabel = find.text('FRI 22');
    final fridayCard = find.byWidgetPredicate(
      (widget) => widget is TimelineCardView && widget.card.id == 'contract',
    );

    expect(fridayLabel, findsOneWidget);
    expect(fridayCard, findsOneWidget);
    final timelineWidth =
        tester.getSize(find.byType(WeekTimelineView)).width -
        WeekTimelineView.sidebarWidth;
    final dayWidth = timelineWidth / 7;
    final fridayColumnLeft = tester.getCenter(fridayLabel).dx - dayWidth / 2;
    expect(
      tester.getTopLeft(fridayCard).dx - fridayColumnLeft,
      moreOrLessEquals(18, epsilon: 0.01),
    );
  });
}
