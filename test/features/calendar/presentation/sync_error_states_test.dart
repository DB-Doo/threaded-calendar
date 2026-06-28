import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/presentation/sync_banner.dart';

void main() {
  testWidgets('sync banner shows pending writes', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SyncBanner(pendingCount: 2, conflictCount: 0, errorMessage: null),
      ),
    );

    expect(find.text('2 pending changes'), findsOneWidget);
  });

  testWidgets('sync banner shows conflict count', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SyncBanner(pendingCount: 0, conflictCount: 1, errorMessage: null),
      ),
    );

    expect(find.text('1 conflict needs review'), findsOneWidget);
  });

  testWidgets('sync banner pluralizes conflicts', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SyncBanner(pendingCount: 0, conflictCount: 2, errorMessage: null),
      ),
    );

    expect(find.text('2 conflicts need review'), findsOneWidget);
  });

  testWidgets('sync banner shows singular pending change', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SyncBanner(pendingCount: 1, conflictCount: 0, errorMessage: null),
      ),
    );

    expect(find.text('1 pending change'), findsOneWidget);
  });

  testWidgets('sync banner shows failed changes', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SyncBanner(
          pendingCount: 0,
          conflictCount: 0,
          failedCount: 2,
          errorMessage: null,
        ),
      ),
    );

    expect(find.text('2 failed changes'), findsOneWidget);
  });

  testWidgets('sync banner shows error message', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SyncBanner(
          pendingCount: 0,
          conflictCount: 0,
          errorMessage: 'Reconnect Google',
        ),
      ),
    );

    expect(find.text('Reconnect Google'), findsOneWidget);
  });

  testWidgets(
    'sync banner prioritizes errors over conflicts and pending writes',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SyncBanner(
            pendingCount: 2,
            conflictCount: 1,
            errorMessage: 'Reconnect Google',
          ),
        ),
      );

      expect(find.text('Reconnect Google'), findsOneWidget);
      expect(find.text('1 conflict needs review'), findsNothing);
      expect(find.text('2 pending changes'), findsNothing);
    },
  );

  testWidgets('sync banner prioritizes conflicts over pending writes', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SyncBanner(pendingCount: 2, conflictCount: 1, errorMessage: null),
      ),
    );

    expect(find.text('1 conflict needs review'), findsOneWidget);
    expect(find.text('2 pending changes'), findsNothing);
  });

  testWidgets('sync banner prioritizes failed changes over conflicts', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SyncBanner(
          pendingCount: 2,
          conflictCount: 1,
          failedCount: 1,
          errorMessage: null,
        ),
      ),
    );

    expect(find.text('1 failed change'), findsOneWidget);
    expect(find.text('1 conflict needs review'), findsNothing);
    expect(find.text('2 pending changes'), findsNothing);
  });

  testWidgets('sync banner shows all synced fallback', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SyncBanner(pendingCount: 0, conflictCount: 0, errorMessage: null),
      ),
    );

    expect(find.text('All changes synced'), findsOneWidget);
  });
}
