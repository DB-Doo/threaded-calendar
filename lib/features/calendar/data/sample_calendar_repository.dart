import 'dart:ui' show Color;

import '../domain/calendar_models.dart';
import 'calendar_repository.dart';

final class SampleCalendarRepository implements CalendarRepository {
  SampleCalendarRepository()
    : _threads = _buildThreads(),
      _cards = _buildCards(),
      _dependencies = _buildDependencies();

  final List<CalendarThread> _threads;
  final List<TimelineCard> _cards;
  final List<DependencyLink> _dependencies;

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    return CalendarSnapshot(
      visibleDate: visibleDate,
      threads: List.unmodifiable(_threads),
      cards: List.unmodifiable(_cards),
      dependencies: List.unmodifiable(_dependencies),
    );
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) async {
    final created = card.copyWith(
      syncStatus: const SyncStatus.pending('create'),
    );
    _cards.add(created);
    return created;
  }

  @override
  Future<TimelineCard> updateCard(TimelineCard card) async {
    final index = _cards.indexWhere((item) => item.id == card.id);
    if (index == -1) {
      throw StateError('Card not found: ${card.id}');
    }
    _cards[index] = card.copyWith(
      syncStatus: const SyncStatus.pending('update'),
    );
    return _cards[index];
  }

  @override
  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) async {
    final index = _cards.indexWhere((item) => item.id == cardId);
    if (index == -1) {
      throw StateError('Card not found: $cardId');
    }
    _cards[index] = _cards[index]
        .rescheduled(start: start, end: end)
        .copyWith(syncStatus: const SyncStatus.pending('update'));
    return _cards[index];
  }

  @override
  Future<void> deleteCard(String cardId) async {
    final index = _cards.indexWhere((card) => card.id == cardId);
    if (index == -1) {
      throw StateError('Card not found: $cardId');
    }
    _cards.removeAt(index);
    _dependencies.removeWhere(
      (dependency) =>
          dependency.sourceCardId == cardId ||
          dependency.targetCardId == cardId,
    );
  }
}

List<CalendarThread> _buildThreads() {
  return const [
    CalendarThread(
      id: 'wheat',
      name: 'Wheat export',
      group: 'Company work',
      color: Color(0xFF7C3AED),
    ),
    CalendarThread(
      id: 'cereal',
      name: 'Cereal launch',
      group: 'Company work',
      color: Color(0xFF0284C7),
    ),
    CalendarThread(
      id: 'reminders',
      name: 'Reminders',
      group: 'Personal',
      color: Color(0xFFDB2777),
    ),
    CalendarThread(
      id: 'appointments',
      name: 'Appointments',
      group: 'Personal',
      color: Color(0xFF10B981),
    ),
  ];
}

List<TimelineCard> _buildCards() {
  return [
    TimelineCard(
      id: 'request',
      threadId: 'wheat',
      title: 'Received requirement',
      start: DateTime.utc(2026, 5, 18, 9),
      end: DateTime.utc(2026, 5, 18, 10),
      kind: TimelineCardKind.event,
      syncStatus: const SyncStatus.synced(),
      googleCalendarId: 'primary',
      googleEventId: 'google-request',
    ),
    TimelineCard(
      id: 'quote',
      threadId: 'wheat',
      title: 'Supplier quote',
      start: DateTime.utc(2026, 5, 19, 10),
      end: DateTime.utc(2026, 5, 19, 11),
      kind: TimelineCardKind.event,
      syncStatus: const SyncStatus.synced(),
      googleCalendarId: 'primary',
      googleEventId: 'google-quote',
    ),
    TimelineCard(
      id: 'contract',
      threadId: 'wheat',
      title: 'Contract received',
      start: DateTime.utc(2026, 5, 22, 9),
      end: DateTime.utc(2026, 5, 22, 10),
      kind: TimelineCardKind.event,
      syncStatus: const SyncStatus.synced(),
    ),
    TimelineCard(
      id: 'poster',
      threadId: 'cereal',
      title: 'Designer started poster',
      start: DateTime.utc(2026, 5, 20, 13),
      end: DateTime.utc(2026, 5, 20, 14),
      kind: TimelineCardKind.task,
      syncStatus: const SyncStatus.pending('update'),
    ),
    TimelineCard(
      id: 'draft',
      threadId: 'cereal',
      title: 'First draft received',
      start: DateTime.utc(2026, 5, 22, 14),
      end: DateTime.utc(2026, 5, 22, 15),
      kind: TimelineCardKind.task,
      syncStatus: const SyncStatus.conflict('Google event changed title'),
    ),
    TimelineCard(
      id: 'physio',
      threadId: 'appointments',
      title: '12:00 Physio',
      start: DateTime.utc(2026, 5, 22, 17),
      end: DateTime.utc(2026, 5, 22, 18),
      kind: TimelineCardKind.event,
      syncStatus: const SyncStatus.synced(),
    ),
  ];
}

List<DependencyLink> _buildDependencies() {
  return [
    const DependencyLink(
      id: 'request-to-quote',
      sourceCardId: 'request',
      targetCardId: 'quote',
    ),
    const DependencyLink(
      id: 'quote-to-contract',
      sourceCardId: 'quote',
      targetCardId: 'contract',
    ),
    const DependencyLink(
      id: 'poster-to-draft',
      sourceCardId: 'poster',
      targetCardId: 'draft',
    ),
  ];
}
