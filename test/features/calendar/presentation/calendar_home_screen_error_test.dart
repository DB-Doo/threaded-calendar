import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/data/calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/domain/calendar_models.dart';
import 'package:threaded_calendar/features/calendar/presentation/calendar_home_screen.dart';
import 'package:threaded_calendar/features/calendar/presentation/edit_card_sheet.dart';

void main() {
  testWidgets('initial load error is visible with retry affordance', (
    tester,
  ) async {
    await _pumpHome(tester, repository: _FailingCalendarRepository());

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(MaterialBanner), findsOneWidget);
    expect(find.textContaining('load failed'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('create action is disabled when there are no threads', (
    tester,
  ) async {
    await _pumpHome(tester, repository: _EmptyThreadRepository());

    final createButton = tester.widget<IconButton>(
      find.byWidgetPredicate(
        (widget) =>
            widget is IconButton && widget.tooltip == 'Create sample card',
      ),
    );

    expect(createButton.onPressed, isNull);

    await tester.tap(find.byTooltip('Create sample card'));
    await tester.pumpAndSettle();

    expect(find.byType(EditCardSheet), findsNothing);
  });
}

Future<void> _pumpHome(
  WidgetTester tester, {
  required CalendarRepository repository,
}) async {
  await tester.binding.setSurfaceSize(const Size(1200, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(home: CalendarHomeScreen(repository: repository)),
  );
  await tester.pumpAndSettle();
}

mixin _UnsupportedArchiveOperations implements CalendarRepository {
  @override
  Future<CalendarArchiveSnapshot> loadArchive() async {
    return const CalendarArchiveSnapshot(cards: [], threads: []);
  }

  @override
  Future<void> refreshGoogle() {
    throw UnimplementedError();
  }

  @override
  Future<void> completeCard(String cardId, {required bool isCompleted}) {
    throw UnimplementedError();
  }

  @override
  Future<void> archiveCard(String cardId) {
    throw UnimplementedError();
  }

  @override
  Future<void> restoreCard(String cardId) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteCardForever(String cardId) {
    throw UnimplementedError();
  }

  @override
  Future<void> archiveThread(String threadId) {
    throw UnimplementedError();
  }

  @override
  Future<void> restoreThread(String threadId) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteThreadForever(String threadId) {
    throw UnimplementedError();
  }
}

final class _FailingCalendarRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) {
    throw StateError('load failed');
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) {
    throw UnimplementedError();
  }

  @override
  Future<TimelineCard> updateCard(TimelineCard card) {
    throw UnimplementedError();
  }

  @override
  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteCard(String cardId) {
    throw UnimplementedError();
  }
}

final class _EmptyThreadRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    return CalendarSnapshot(
      visibleDate: visibleDate,
      threads: const [],
      cards: const [],
      dependencies: const [],
    );
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) {
    throw StateError('create should stay disabled without threads');
  }

  @override
  Future<TimelineCard> updateCard(TimelineCard card) {
    throw UnimplementedError();
  }

  @override
  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteCard(String cardId) {
    throw UnimplementedError();
  }
}
