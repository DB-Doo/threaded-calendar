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
}
