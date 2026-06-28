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

  testWidgets('mobile cards expose edit and archive callbacks', (tester) async {
    String? tappedCardId;
    String? archivedCardId;

    await _pumpFocusedDay(
      tester,
      onCardTap: (card) => tappedCardId = card.id,
      onArchiveCard: (card) => archivedCardId = card.id,
    );

    await tester.tap(find.text('First draft received'));
    await tester.pumpAndSettle();

    expect(tappedCardId, 'draft');
    tappedCardId = null;

    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('First draft received'),
          matching: find.byType(Card),
        ),
        matching: find.byTooltip('Archive'),
      ),
    );
    await tester.pumpAndSettle();

    expect(archivedCardId, 'draft');
    expect(tappedCardId, isNull);
  });

  testWidgets('uses stored card dates consistently for filtering and time', (
    tester,
  ) async {
    final snapshot = _snapshotWith(
      threads: const [
        CalendarThread(
          id: 'personal',
          name: 'Personal',
          group: 'Personal',
          color: Color(0xFF0F766E),
        ),
      ],
      cards: [
        TimelineCard(
          id: 'boundary',
          threadId: 'personal',
          title: 'Boundary appointment',
          start: DateTime.utc(2026, 5, 23, 1, 15),
          end: DateTime.utc(2026, 5, 23, 2, 45),
          kind: TimelineCardKind.event,
          syncStatus: SyncStatus.synced(),
        ),
      ],
    );

    await _pumpFocusedDay(
      tester,
      snapshot: snapshot,
      selectedDate: DateTime.utc(2026, 5, 22),
    );

    expect(find.text('Boundary appointment'), findsNothing);

    await _pumpFocusedDay(
      tester,
      snapshot: snapshot,
      selectedDate: DateTime.utc(2026, 5, 23),
    );

    expect(find.text('Boundary appointment'), findsOneWidget);
    expect(find.text('1:15 AM'), findsOneWidget);
  });

  testWidgets('failed mobile cards show a failed sync marker', (tester) async {
    final snapshot = _snapshotWith(
      threads: const [
        CalendarThread(
          id: 'personal',
          name: 'Personal',
          group: 'Personal',
          color: Color(0xFF0F766E),
        ),
      ],
      cards: [
        TimelineCard(
          id: 'failed-card',
          threadId: 'personal',
          title: 'Failed follow up',
          start: DateTime.utc(2026, 5, 22, 9),
          end: DateTime.utc(2026, 5, 22, 10),
          kind: TimelineCardKind.task,
          syncStatus: const SyncStatus.failed('network'),
        ),
      ],
    );

    await _pumpFocusedDay(tester, snapshot: snapshot);

    expect(find.text('Failed follow up'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
  });

  testWidgets('long thread names ellipsize on narrow mobile widths', (
    tester,
  ) async {
    const longThreadName =
        'A very long operational calendar thread name that should not overflow';
    final snapshot = _snapshotWith(
      threads: const [
        CalendarThread(
          id: 'long-thread',
          name: longThreadName,
          group: 'Work',
          color: Color(0xFF7C3AED),
        ),
      ],
      cards: [
        TimelineCard(
          id: 'long-thread-card',
          threadId: 'long-thread',
          title: 'Review supplier terms',
          start: DateTime.utc(2026, 5, 22, 9),
          end: DateTime.utc(2026, 5, 22, 10),
          kind: TimelineCardKind.task,
          syncStatus: SyncStatus.synced(),
        ),
      ],
    );

    await _pumpFocusedDay(
      tester,
      snapshot: snapshot,
      surfaceSize: const Size(320, 640),
    );

    expect(find.text(longThreadName), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpFocusedDay(
  WidgetTester tester, {
  CalendarSnapshot? snapshot,
  DateTime? selectedDate,
  Size surfaceSize = const Size(390, 844),
  ValueChanged<TimelineCard>? onCardTap,
  ValueChanged<TimelineCard>? onArchiveCard,
}) async {
  await tester.binding.setSurfaceSize(surfaceSize);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final resolvedSnapshot = snapshot ?? await _sampleSnapshot();

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: FocusedDayView(
          snapshot: resolvedSnapshot,
          selectedDate: selectedDate ?? DateTime.utc(2026, 5, 22),
          onCardTap: onCardTap,
          onArchiveCard: onArchiveCard,
        ),
      ),
    ),
  );
}

Future<CalendarSnapshot> _sampleSnapshot() {
  return SampleCalendarRepository().loadWeek(DateTime.utc(2026, 5, 22));
}

CalendarSnapshot _snapshotWith({
  required List<CalendarThread> threads,
  required List<TimelineCard> cards,
}) {
  return CalendarSnapshot(
    visibleDate: DateTime.utc(2026, 5, 22),
    threads: threads,
    cards: cards,
    dependencies: const [],
  );
}
