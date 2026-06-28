import '../domain/calendar_models.dart';

final class CalendarSnapshot {
  const CalendarSnapshot({
    required this.visibleDate,
    required this.threads,
    required this.cards,
    required this.dependencies,
  });

  final DateTime visibleDate;
  final List<CalendarThread> threads;
  final List<TimelineCard> cards;
  final List<DependencyLink> dependencies;
}

abstract interface class CalendarRepository {
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate);

  Future<TimelineCard> createCard(TimelineCard card);

  Future<TimelineCard> updateCard(TimelineCard card);

  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  });

  Future<void> deleteCard(String cardId);
}
