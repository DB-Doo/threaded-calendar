import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/presentation/timeline/week_timeline_view.dart';

void main() {
  testWidgets('week timeline renders threads, days, cards, and sync markers', (
    tester,
  ) async {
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
  });
}
