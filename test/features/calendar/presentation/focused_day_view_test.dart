import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/data/calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/domain/calendar_models.dart';
import 'package:threaded_calendar/features/calendar/presentation/mobile/focused_day_view.dart';

void main() {
  testWidgets('shows selected day cards grouped by thread on mobile', (
    tester,
  ) async {
    await _pumpFocusedDay(tester);

    expect(find.text('Friday, May 22'), findsOneWidget);
    expect(find.text('Wheat export'), findsOneWidget);
    expect(find.text('Cereal launch'), findsOneWidget);
    expect(find.text('First draft received'), findsOneWidget);
    expect(find.text('12:00 Physio'), findsOneWidget);
    expect(find.text('Timeline'), findsOneWidget);
    expect(find.text('Agenda'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);

    expect(find.text('Supplier quote'), findsNothing);
    expect(find.text('Designer started poster'), findsNothing);
  });

  testWidgets('mobile cards expose edit and delete callbacks', (tester) async {
    String? tappedCardId;
    String? deletedCardId;

    await _pumpFocusedDay(
      tester,
      onCardTap: (card) => tappedCardId = card.id,
      onDeleteCard: (card) => deletedCardId = card.id,
    );

    await tester.tap(find.text('First draft received'));
    await tester.pumpAndSettle();

    expect(tappedCardId, 'draft');

    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('First draft received'),
          matching: find.byType(Card),
        ),
        matching: find.byTooltip('Delete'),
      ),
    );
    await tester.pumpAndSettle();

    expect(deletedCardId, 'draft');
  });
}

Future<void> _pumpFocusedDay(
  WidgetTester tester, {
  ValueChanged<TimelineCard>? onCardTap,
  ValueChanged<TimelineCard>? onDeleteCard,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final snapshot = await _sampleSnapshot();

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: FocusedDayView(
          snapshot: snapshot,
          selectedDate: DateTime.utc(2026, 5, 22),
          onCardTap: onCardTap,
          onDeleteCard: onDeleteCard,
        ),
      ),
    ),
  );
}

Future<CalendarSnapshot> _sampleSnapshot() {
  return SampleCalendarRepository().loadWeek(DateTime.utc(2026, 5, 22));
}
