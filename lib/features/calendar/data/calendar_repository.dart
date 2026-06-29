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

final class CalendarArchiveSnapshot {
  const CalendarArchiveSnapshot({required this.cards, required this.threads});

  final List<TimelineCard> cards;
  final List<CalendarThread> threads;
}

typedef ArchiveClock = DateTime Function();

abstract interface class CalendarRepository {
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate);

  Future<CalendarArchiveSnapshot> loadArchive();

  Future<TimelineCard> createCard(TimelineCard card);

  Future<TimelineCard> updateCard(TimelineCard card);

  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  });

  Future<void> refreshGoogle();

  Future<void> completeCard(String cardId, {required bool isCompleted});

  Future<void> archiveCard(String cardId);

  Future<void> restoreCard(String cardId);

  Future<void> deleteCardForever(String cardId);

  Future<void> archiveThread(String threadId);

  Future<void> restoreThread(String threadId);

  Future<void> deleteThreadForever(String threadId);

  Future<void> deleteCard(String cardId);
}
