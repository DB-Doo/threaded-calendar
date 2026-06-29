import '../data/calendar_repository.dart';
import '../domain/calendar_models.dart';

final class CalendarState {
  const CalendarState({
    required this.visibleDate,
    required this.snapshot,
    this.isLoading = false,
    this.errorMessage,
  });

  final DateTime visibleDate;
  final CalendarSnapshot snapshot;
  final bool isLoading;
  final String? errorMessage;
}

final class CalendarController {
  CalendarController(this._repository);

  final CalendarRepository _repository;
  CalendarState? _state;

  CalendarState get current {
    final state = _state;
    if (state == null) {
      throw StateError('Calendar state has not been loaded');
    }
    return state;
  }

  Future<CalendarState> load(DateTime visibleDate) async {
    final snapshot = await _repository.loadWeek(visibleDate);
    _state = CalendarState(visibleDate: visibleDate, snapshot: snapshot);
    return current;
  }

  Future<CalendarArchiveSnapshot> loadArchive() {
    return _repository.loadArchive();
  }

  Future<void> createCard(TimelineCard card) async {
    await _runMutation(() => _repository.createCard(card));
  }

  Future<void> updateCard(TimelineCard card) async {
    await _runMutation(() => _repository.updateCard(card));
  }

  Future<void> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) async {
    await _runMutation(
      () => _repository.rescheduleCard(cardId: cardId, start: start, end: end),
    );
  }

  Future<void> deleteCard(String cardId) async {
    await _runMutation(() => _repository.deleteCard(cardId));
  }

  Future<void> refreshGoogle() async {
    await _runMutation(_repository.refreshGoogle);
  }

  Future<void> completeCard(String cardId, {required bool isCompleted}) async {
    await _runMutation(
      () => _repository.completeCard(cardId, isCompleted: isCompleted),
    );
  }

  Future<void> archiveCard(String cardId) async {
    await _runMutation(() => _repository.archiveCard(cardId));
  }

  Future<void> restoreCard(String cardId) async {
    await _runMutation(() => _repository.restoreCard(cardId));
  }

  Future<void> deleteCardForever(String cardId) async {
    await _runMutation(() => _repository.deleteCardForever(cardId));
  }

  Future<void> archiveThread(String threadId) async {
    await _runMutation(() => _repository.archiveThread(threadId));
  }

  Future<void> restoreThread(String threadId) async {
    await _runMutation(() => _repository.restoreThread(threadId));
  }

  Future<void> deleteThreadForever(String threadId) async {
    await _runMutation(() => _repository.deleteThreadForever(threadId));
  }

  Future<void> _runMutation(Future<void> Function() mutation) async {
    final visibleDate = current.visibleDate;
    final snapshot = current.snapshot;
    try {
      await mutation();
      await load(visibleDate);
    } catch (error) {
      _state = CalendarState(
        visibleDate: visibleDate,
        snapshot: snapshot,
        errorMessage: error.toString(),
      );
    }
  }
}
