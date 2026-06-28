import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';

void main() {
  test('sample repository returns threads, cards, and dependencies', () async {
    final repository = SampleCalendarRepository();
    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));

    expect(
      snapshot.threads.map((thread) => thread.name),
      contains('Wheat export'),
    );
    expect(
      snapshot.cards.any((card) => card.title.contains('Supplier')),
      isTrue,
    );
    expect(snapshot.dependencies, isNotEmpty);
  });

  test('reschedule updates a card in sample repository', () async {
    final repository = SampleCalendarRepository();
    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));
    final card = snapshot.cards.first;

    final moved = await repository.rescheduleCard(
      cardId: card.id,
      start: DateTime.utc(2026, 5, 23, 9),
      end: DateTime.utc(2026, 5, 23, 10),
    );

    expect(moved.start, DateTime.utc(2026, 5, 23, 9));
  });
}
