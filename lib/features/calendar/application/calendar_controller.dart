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

  Future<void> createCard(TimelineCard card) async {
    final visibleDate = current.visibleDate;
    await _repository.createCard(card);
    await load(visibleDate);
  }

  Future<void> updateCard(TimelineCard card) async {
    final visibleDate = current.visibleDate;
    await _repository.updateCard(card);
    await load(visibleDate);
  }

  Future<void> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) async {
    final visibleDate = current.visibleDate;
    await _repository.rescheduleCard(cardId: cardId, start: start, end: end);
    await load(visibleDate);
  }

  Future<void> deleteCard(String cardId) async {
    final visibleDate = current.visibleDate;
    await _repository.deleteCard(cardId);
    await load(visibleDate);
  }
}
