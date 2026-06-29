import 'dart:ui' show Color;

import '../domain/calendar_models.dart';
import 'calendar_repository.dart';

final class SampleCalendarRepository implements CalendarRepository {
  SampleCalendarRepository({ArchiveClock? clock})
    : _threads = List.of(_buildThreads()),
      _cards = _buildCards(),
      _dependencies = _buildDependencies(),
      _clock = clock ?? DateTime.now;

  final List<CalendarThread> _threads;
  final List<TimelineCard> _cards;
  final List<DependencyLink> _dependencies;
  final ArchiveClock _clock;

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    final threads = _visibleThreads();
    final visibleThreadIds = threads.map((thread) => thread.id).toSet();
    final cards = _visibleCards(visibleThreadIds);
    final visibleCardIds = cards.map((card) => card.id).toSet();

    return CalendarSnapshot(
      visibleDate: visibleDate,
      threads: List.unmodifiable(threads),
      cards: List.unmodifiable(cards),
      dependencies: List.unmodifiable(_visibleDependencies(visibleCardIds)),
    );
  }

  @override
  Future<CalendarArchiveSnapshot> loadArchive() async {
    final now = _clock().toUtc();
    return CalendarArchiveSnapshot(
      cards: List.unmodifiable(_recoverableCards(now)),
      threads: List.unmodifiable(_recoverableThreads(now)),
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
    await deleteCardForever(cardId);
  }

  @override
  Future<void> refreshGoogle() async {}

  @override
  Future<void> completeCard(String cardId, {required bool isCompleted}) async {
    final index = _cardIndex(cardId);
    final card = _cards[index];
    if (card.kind != TimelineCardKind.task) {
      return;
    }
    final updated = isCompleted
        ? card
              .completedTask(_clock().toUtc())
              .copyWith(syncStatus: const SyncStatus.pending('complete'))
        : card.reopenedTask().copyWith(
            syncStatus: const SyncStatus.pending('reopen'),
          );
    _cards[index] = updated;
  }

  @override
  Future<void> archiveCard(String cardId) async {
    final index = _cardIndex(cardId);
    final archivedAt = _clock().toUtc();
    _cards[index] = _cards[index].copyWith(
      archivedAt: archivedAt,
      archiveExpiresAt: _archiveExpiresAt(archivedAt),
    );
  }

  @override
  Future<void> restoreCard(String cardId) async {
    final index = _cardIndex(cardId);
    _cards[index] = _cards[index].copyWith(
      archivedAt: null,
      archiveExpiresAt: null,
    );
  }

  @override
  Future<void> deleteCardForever(String cardId) async {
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

  @override
  Future<void> archiveThread(String threadId) async {
    final index = _threadIndex(threadId);
    final archivedAt = _clock().toUtc();
    _threads[index] = _threads[index].copyWith(
      archivedAt: archivedAt,
      archiveExpiresAt: _archiveExpiresAt(archivedAt),
    );
  }

  @override
  Future<void> restoreThread(String threadId) async {
    final index = _threadIndex(threadId);
    _threads[index] = _threads[index].copyWith(
      archivedAt: null,
      archiveExpiresAt: null,
    );
  }

  @override
  Future<void> deleteThreadForever(String threadId) async {
    final threadIndex = _threadIndex(threadId);
    final cardIds = _cards
        .where((card) => card.threadId == threadId)
        .map((card) => card.id)
        .toSet();
    _threads.removeAt(threadIndex);
    _cards.removeWhere((card) => card.threadId == threadId);
    _dependencies.removeWhere(
      (dependency) =>
          cardIds.contains(dependency.sourceCardId) ||
          cardIds.contains(dependency.targetCardId),
    );
  }

  int _cardIndex(String cardId) {
    final index = _cards.indexWhere((card) => card.id == cardId);
    if (index == -1) {
      throw StateError('Card not found: $cardId');
    }
    return index;
  }

  int _threadIndex(String threadId) {
    final index = _threads.indexWhere((thread) => thread.id == threadId);
    if (index == -1) {
      throw StateError('Thread not found: $threadId');
    }
    return index;
  }

  List<CalendarThread> _visibleThreads() {
    return [
      for (final thread in _threads)
        if (!thread.isArchived) thread,
    ];
  }

  List<TimelineCard> _visibleCards(Set<String> visibleThreadIds) {
    return [
      for (final card in _cards)
        if (!card.isArchived && visibleThreadIds.contains(card.threadId)) card,
    ];
  }

  List<DependencyLink> _visibleDependencies(Set<String> visibleCardIds) {
    return [
      for (final dependency in _dependencies)
        if (visibleCardIds.contains(dependency.sourceCardId) &&
            visibleCardIds.contains(dependency.targetCardId))
          dependency,
    ];
  }

  List<TimelineCard> _recoverableCards(DateTime now) {
    return [
      for (final card in _cards)
        if (_isRecoverable(card.archivedAt, card.archiveExpiresAt, now)) card,
    ];
  }

  List<CalendarThread> _recoverableThreads(DateTime now) {
    return [
      for (final thread in _threads)
        if (_isRecoverable(thread.archivedAt, thread.archiveExpiresAt, now))
          thread,
    ];
  }

  DateTime _archiveExpiresAt(DateTime archivedAt) {
    return archivedAt.add(const Duration(days: 30));
  }

  bool _isRecoverable(
    DateTime? archivedAt,
    DateTime? archiveExpiresAt,
    DateTime now,
  ) {
    return archivedAt != null &&
        archiveExpiresAt != null &&
        archiveExpiresAt.isAfter(now);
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
      googleTaskListId: '@default',
      googleTaskId: 'google-poster',
      googleTaskStatus: GoogleTaskStatus.needsAction,
    ),
    TimelineCard(
      id: 'draft',
      threadId: 'cereal',
      title: 'First draft received',
      start: DateTime.utc(2026, 5, 22, 14),
      end: DateTime.utc(2026, 5, 22, 15),
      kind: TimelineCardKind.task,
      syncStatus: const SyncStatus.conflict('Google task changed title'),
      googleTaskListId: '@default',
      googleTaskId: 'google-draft',
      googleTaskStatus: GoogleTaskStatus.needsAction,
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
