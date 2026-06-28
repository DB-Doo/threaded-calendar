import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/presentation/archive_card_dialog.dart';
import 'package:threaded_calendar/features/calendar/presentation/edit_card_sheet.dart';

void main() {
  testWidgets('edit sheet returns edited title', (tester) async {
    String? savedTitle;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditCardSheet(
            initialTitle: 'Old title',
            onSave: (title) => savedTitle = title,
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'New title');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(savedTitle, 'New title');
  });

  testWidgets('archive dialog requires explicit confirmation', (tester) async {
    var confirmed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ArchiveCardDialog(
            title: 'Contract sent',
            onConfirm: () => confirmed = true,
          ),
        ),
      ),
    );

    expect(find.text('Archive event?'), findsOneWidget);
    expect(find.textContaining('restored for 30 days'), findsOneWidget);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();

    expect(confirmed, isTrue);
  });

  testWidgets('archive dialog cancel dismisses without confirming', (
    tester,
  ) async {
    var confirmed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: TextButton(
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (context) => ArchiveCardDialog(
                      title: 'Contract sent',
                      onConfirm: () => confirmed = true,
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byType(ArchiveCardDialog), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(confirmed, isFalse);
    expect(find.byType(ArchiveCardDialog), findsNothing);
  });
}
