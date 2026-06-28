import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/application/calendar_controller.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';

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
}
