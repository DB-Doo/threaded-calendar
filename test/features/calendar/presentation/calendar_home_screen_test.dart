import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/app/app_config.dart';
import 'package:threaded_calendar/features/auth/google_auth_controller.dart';
import 'package:threaded_calendar/features/auth/google_auth_gateway.dart';
import 'package:threaded_calendar/features/calendar/data/calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/data/sample_calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/domain/calendar_models.dart';
import 'package:threaded_calendar/features/calendar/presentation/archive_card_dialog.dart';
import 'package:threaded_calendar/features/calendar/presentation/archive_view.dart';
import 'package:threaded_calendar/features/calendar/presentation/calendar_home_screen.dart';
import 'package:threaded_calendar/features/calendar/presentation/edit_card_sheet.dart';
import 'package:threaded_calendar/features/calendar/presentation/mobile/focused_day_view.dart';
import 'package:threaded_calendar/features/calendar/presentation/sync_banner.dart';
import 'package:threaded_calendar/features/calendar/presentation/timeline/timeline_card_view.dart';
import 'package:threaded_calendar/features/calendar/presentation/timeline/week_timeline_view.dart';

void main() {
  testWidgets('signed-out Supabase mode shows Connect Google', (tester) async {
    final gateway = _FakeGoogleAuthGateway();

    await _pumpHome(
      tester,
      repository: SampleCalendarRepository(),
      config: _supabaseConfig,
      googleAuthController: GoogleAuthController(gateway),
    );

    expect(find.text('Connect Google'), findsOneWidget);
    expect(find.text('Sample mode'), findsNothing);

    await tester.tap(find.text('Connect Google'));
    await tester.pumpAndSettle();

    expect(gateway.redirectTos, [Uri.base.removeFragment().toString()]);
    expect(gateway.launchedUrls, [Uri.parse('https://auth.example/google')]);
  });

  testWidgets('signed-out Supabase mode does not load calendar data', (
    tester,
  ) async {
    final repository = _ThrowingLoadRepository();

    await _pumpHome(
      tester,
      repository: repository,
      config: _supabaseConfig,
      googleAuthController: GoogleAuthController(_FakeGoogleAuthGateway()),
    );

    expect(repository.loadCalls, 0);
    expect(find.text('Connect Google'), findsOneWidget);
    expect(find.text('Calendar failed to load'), findsNothing);
    expect(find.textContaining('sign-in required'), findsNothing);

    final createButton = tester.widget<IconButton>(
      find.byWidgetPredicate(
        (widget) =>
            widget is IconButton && widget.tooltip == 'Create sample card',
      ),
    );
    expect(createButton.onPressed, isNull);
  });

  testWidgets('connected mode shows refresh action', (tester) async {
    final repository = _RefreshTrackingRepository();

    await _pumpHome(
      tester,
      repository: repository,
      config: _supabaseConfig,
      googleAuthController: GoogleAuthController(
        _FakeGoogleAuthGateway.connected(),
      ),
    );

    expect(find.byTooltip('Refresh Google'), findsOneWidget);

    await tester.tap(find.byTooltip('Refresh Google'));
    await tester.pumpAndSettle();

    expect(repository.refreshGoogleCalls, 1);
  });

  testWidgets('connected callback loads after auth state is resolved', (
    tester,
  ) async {
    final gateway = _DelayedConnectedGoogleAuthGateway();
    final repository = _AuthSequencedRepository(gateway);

    await _pumpHome(
      tester,
      repository: repository,
      config: _supabaseConfig,
      googleAuthController: GoogleAuthController(gateway),
    );

    expect(gateway.callbackResolved, isTrue);
    expect(repository.loadBeforeCallbackResolvedCalls, 0);
    expect(repository.loadCalls, 1);
    expect(find.text('Send task update'), findsOneWidget);
    expect(find.byTooltip('Refresh Google'), findsOneWidget);

    await tester.tap(find.byTooltip('Refresh Google'));
    await tester.pumpAndSettle();

    expect(repository.refreshGoogleCalls, 1);
    expect(repository.loadCalls, 2);
    expect(
      find.textContaining('Calendar state has not been loaded'),
      findsNothing,
    );
  });

  testWidgets('refresh from unloaded error shell retries initial load first', (
    tester,
  ) async {
    final repository = _FirstLoadFailsRepository();

    await _pumpHome(
      tester,
      repository: repository,
      config: _supabaseConfig,
      googleAuthController: GoogleAuthController(
        _FakeGoogleAuthGateway.connected(),
      ),
    );

    expect(find.byTooltip('Refresh Google'), findsOneWidget);
    expect(find.textContaining('initial load failed'), findsOneWidget);

    await tester.tap(find.byTooltip('Refresh Google'));
    await tester.pumpAndSettle();

    expect(repository.loadCalls, 3);
    expect(repository.refreshGoogleCalls, 1);
    expect(find.text('Send task update'), findsOneWidget);
    expect(
      find.textContaining('Calendar state has not been loaded'),
      findsNothing,
    );
  });

  testWidgets('task card can be marked complete', (tester) async {
    final repository = _CompletingRepository();

    await _pumpHome(tester, repository: repository);

    await tester.tap(find.byTooltip('Complete task'));
    await tester.pumpAndSettle();

    expect(repository.completedCardIds, ['task-1']);
    expect(repository.completedValues, [true]);
    expect(find.byTooltip('Reopen task'), findsOneWidget);
  });

  testWidgets('shows sync banner from loaded card statuses', (tester) async {
    await _pumpHome(tester);

    expect(find.byType(SyncBanner), findsOneWidget);
    expect(find.text('1 conflict needs review'), findsOneWidget);
  });

  testWidgets('shows pending sync banner from loaded card statuses', (
    tester,
  ) async {
    await _pumpHome(tester, repository: _PendingOnlyRepository());

    expect(find.byType(SyncBanner), findsOneWidget);
    expect(find.text('1 pending change'), findsOneWidget);
    expect(find.text('1 conflict needs review'), findsNothing);
  });

  testWidgets('shows failed sync banner from loaded card statuses', (
    tester,
  ) async {
    await _pumpHome(tester, repository: _FailedOnlyRepository());

    expect(find.byType(SyncBanner), findsOneWidget);
    expect(find.text('1 failed change'), findsOneWidget);
    expect(find.text('All changes synced'), findsNothing);
  });

  testWidgets('card tap edits a sample card title', (tester) async {
    await _pumpHome(tester);

    await tester.tap(find.text('Supplier quote'));
    await tester.pumpAndSettle();

    expect(find.byType(EditCardSheet), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Updated supplier quote');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Updated supplier quote'), findsOneWidget);
    expect(find.text('Supplier quote'), findsNothing);
  });

  testWidgets('loaded mutation errors can be dismissed back to sync status', (
    tester,
  ) async {
    await _pumpHome(tester, repository: _FailingUpdateRepository());

    await tester.tap(find.text('Supplier quote'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Broken update');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.textContaining('update failed'), findsOneWidget);
    expect(find.text('1 conflict needs review'), findsNothing);

    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();

    expect(find.textContaining('update failed'), findsNothing);
    expect(find.text('1 conflict needs review'), findsOneWidget);
  });

  testWidgets('archive icon confirms and hides a sample card', (tester) async {
    await _pumpHome(tester);

    await tester.tap(
      find.descendant(
        of: _timelineCard('quote'),
        matching: find.byTooltip('Archive'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ArchiveCardDialog), findsOneWidget);
    expect(find.text('Archive event?'), findsOneWidget);
    expect(find.textContaining('restored for 30 days'), findsOneWidget);

    await tester.tap(find.text('Archive').last);
    await tester.pumpAndSettle();

    expect(find.text('Supplier quote'), findsNothing);
  });

  testWidgets('archive view restores archived events', (tester) async {
    await _pumpHome(tester);

    await _archiveQuote(tester);
    await _openArchive(tester);

    expect(find.byType(ArchiveView), findsOneWidget);
    expect(find.text('Events'), findsOneWidget);
    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('Supplier quote'), findsOneWidget);

    await tester.tap(find.text('Restore').first);
    await tester.pumpAndSettle();

    expect(find.text('Supplier quote'), findsOneWidget);
  });

  testWidgets('archive view deletes archived events forever', (tester) async {
    await _pumpHome(tester);

    await _archiveQuote(tester);
    await _openArchive(tester);

    await tester.tap(find.text('Delete forever').first);
    await tester.pumpAndSettle();

    expect(find.text('Supplier quote'), findsNothing);

    await _openArchive(tester);

    expect(find.text('No recoverable archived items'), findsOneWidget);
  });

  testWidgets('thread archive hides and restores a project', (tester) async {
    await _pumpHome(tester);

    await tester.tap(find.byTooltip('Archive project').first);
    await tester.pumpAndSettle();

    expect(find.text('Archive project?'), findsOneWidget);

    await tester.tap(find.text('Archive').last);
    await tester.pumpAndSettle();

    expect(find.text('Wheat export'), findsNothing);
    expect(find.text('Supplier quote'), findsNothing);

    await _openArchive(tester);

    expect(find.text('Wheat export'), findsOneWidget);

    await tester.tap(find.text('Restore').first);
    await tester.pumpAndSettle();

    expect(find.text('Wheat export'), findsOneWidget);
    expect(find.text('Supplier quote'), findsOneWidget);
  });

  testWidgets('create affordance adds a sample card to the first thread', (
    tester,
  ) async {
    await _pumpHome(tester);

    await tester.tap(find.byTooltip('Create sample card'));
    await tester.pumpAndSettle();

    expect(find.byType(EditCardSheet), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Water plants');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Water plants'), findsOneWidget);
    final createdCard = tester.widget<TimelineCardView>(
      find.ancestor(
        of: find.text('Water plants'),
        matching: find.byType(TimelineCardView),
      ),
    );
    expect(createdCard.card.threadId, 'wheat');
    expect(
      createdCard.card.id,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
  });

  testWidgets('drag reschedule moves a sample card locally', (tester) async {
    await _pumpHome(tester);

    await tester.drag(_timelineCard('quote'), Offset(_dayWidth(tester) * 2, 0));
    await tester.pumpAndSettle();

    final quote = _timelineCard('quote');
    final thursdayColumnLeft = _dayColumnLeft(tester, 'THU 21');

    expect(
      tester.getTopLeft(quote).dx - thursdayColumnLeft,
      moreOrLessEquals(WeekTimelineView.cardHorizontalInset, epsilon: 0.01),
    );
  });

  testWidgets(
    'narrow layout uses focused day view and keeps actions reachable',
    (tester) async {
      await _pumpHome(tester, surfaceSize: const Size(390, 844));

      expect(find.byType(FocusedDayView), findsOneWidget);
      expect(find.byType(WeekTimelineView), findsNothing);
      expect(find.text('First draft received'), findsOneWidget);
      expect(find.text('Supplier quote'), findsNothing);
      expect(find.byTooltip('Create sample card'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Archive'),
        ),
        findsOneWidget,
      );
      expect(find.byType(NavigationDestination), findsNWidgets(3));

      await tester.tap(find.text('First draft received'));
      await tester.pumpAndSettle();

      expect(find.byType(EditCardSheet), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Updated mobile draft');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Updated mobile draft'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text('Updated mobile draft'),
            matching: find.byType(Card),
          ),
          matching: find.byTooltip('Archive'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ArchiveCardDialog), findsOneWidget);
    },
  );
}

Finder _timelineCard(String id) {
  return find.byWidgetPredicate(
    (widget) => widget is TimelineCardView && widget.card.id == id,
  );
}

double _dayWidth(WidgetTester tester) {
  final timelineWidth =
      tester.getSize(find.byType(WeekTimelineView)).width -
      WeekTimelineView.sidebarWidth;
  return timelineWidth / 7;
}

double _dayColumnLeft(WidgetTester tester, String dayLabel) {
  return tester.getCenter(find.text(dayLabel)).dx - _dayWidth(tester) / 2;
}

Future<void> _pumpHome(
  WidgetTester tester, {
  Size surfaceSize = const Size(1200, 800),
  CalendarRepository? repository,
  AppConfig? config,
  GoogleAuthController? googleAuthController,
}) async {
  await tester.binding.setSurfaceSize(surfaceSize);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(
      home: CalendarHomeScreen(
        repository: repository,
        config: config,
        googleAuthController: googleAuthController,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _archiveQuote(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: _timelineCard('quote'),
      matching: find.byTooltip('Archive'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Archive').last);
  await tester.pumpAndSettle();
}

Future<void> _openArchive(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(AppBar),
      matching: find.byTooltip('Archive'),
    ),
  );
  await tester.pumpAndSettle();
}

const _supabaseConfig = AppConfig(
  supabaseUrl: 'https://project.supabase.co',
  supabaseAnonKey: 'anon-key',
);

final class _FakeGoogleAuthGateway implements GoogleAuthGateway {
  _FakeGoogleAuthGateway() : callbackSession = null;

  _FakeGoogleAuthGateway.connected()
    : callbackSession = const GoogleAuthSession(
        supabaseAccessToken: 'supabase-jwt',
        supabaseRefreshToken: 'supabase-refresh',
        providerToken: 'provider-token',
        providerRefreshToken: 'provider-refresh-token',
        expiresIn: 3600,
      );

  final GoogleAuthSession? callbackSession;
  final redirectTos = <String>[];
  final launchedUrls = <Uri>[];

  @override
  Future<GoogleAuthBootstrapResult> bootstrapGoogleTokens({
    required String supabaseAccessToken,
    required Map<String, Object?> body,
  }) async {
    return const GoogleAuthBootstrapResult.ok();
  }

  @override
  Future<Uri> googleOAuthUrl({
    required String redirectTo,
    required String scopes,
    required Map<String, String> queryParams,
  }) async {
    redirectTos.add(redirectTo);
    return Uri.parse('https://auth.example/google');
  }

  @override
  Future<void> launch(Uri url) async {
    launchedUrls.add(url);
  }

  @override
  Future<GoogleAuthSession?> sessionFromCallback(Uri uri) async {
    return callbackSession;
  }

  @override
  Future<void> restoreSupabaseSession({
    required String accessToken,
    required String refreshToken,
  }) async {}
}

final class _DelayedConnectedGoogleAuthGateway implements GoogleAuthGateway {
  var callbackResolved = false;
  final redirectTos = <String>[];
  final launchedUrls = <Uri>[];

  @override
  Future<GoogleAuthBootstrapResult> bootstrapGoogleTokens({
    required String supabaseAccessToken,
    required Map<String, Object?> body,
  }) async {
    return const GoogleAuthBootstrapResult.ok();
  }

  @override
  Future<Uri> googleOAuthUrl({
    required String redirectTo,
    required String scopes,
    required Map<String, String> queryParams,
  }) async {
    redirectTos.add(redirectTo);
    return Uri.parse('https://auth.example/google');
  }

  @override
  Future<void> launch(Uri url) async {
    launchedUrls.add(url);
  }

  @override
  Future<GoogleAuthSession?> sessionFromCallback(Uri uri) async {
    await Future<void>.delayed(Duration.zero);
    callbackResolved = true;
    return const GoogleAuthSession(
      supabaseAccessToken: 'supabase-jwt',
      supabaseRefreshToken: 'supabase-refresh',
      providerToken: 'provider-token',
      providerRefreshToken: 'provider-refresh-token',
      expiresIn: 3600,
    );
  }

  @override
  Future<void> restoreSupabaseSession({
    required String accessToken,
    required String refreshToken,
  }) async {}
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

final class _ThrowingLoadRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  var loadCalls = 0;

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    loadCalls += 1;
    throw StateError('sign-in required load should not run');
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

final class _RefreshTrackingRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  var refreshGoogleCalls = 0;

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    return _singleTaskSnapshot(visibleDate);
  }

  @override
  Future<void> refreshGoogle() async {
    refreshGoogleCalls += 1;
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

final class _AuthSequencedRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  _AuthSequencedRepository(this._gateway);

  final _DelayedConnectedGoogleAuthGateway _gateway;
  var loadCalls = 0;
  var loadBeforeCallbackResolvedCalls = 0;
  var refreshGoogleCalls = 0;

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    loadCalls += 1;
    if (!_gateway.callbackResolved) {
      loadBeforeCallbackResolvedCalls += 1;
      throw StateError('load raced auth callback');
    }
    return _singleTaskSnapshot(visibleDate);
  }

  @override
  Future<void> refreshGoogle() async {
    refreshGoogleCalls += 1;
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

final class _FirstLoadFailsRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  var loadCalls = 0;
  var refreshGoogleCalls = 0;

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    loadCalls += 1;
    if (loadCalls == 1) {
      throw StateError('initial load failed');
    }
    return _singleTaskSnapshot(visibleDate);
  }

  @override
  Future<void> refreshGoogle() async {
    refreshGoogleCalls += 1;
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

final class _CompletingRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  final completedCardIds = <String>[];
  final completedValues = <bool>[];
  var _isCompleted = false;

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    return _singleTaskSnapshot(visibleDate, isCompleted: _isCompleted);
  }

  @override
  Future<void> completeCard(String cardId, {required bool isCompleted}) async {
    completedCardIds.add(cardId);
    completedValues.add(isCompleted);
    _isCompleted = isCompleted;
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

CalendarSnapshot _singleTaskSnapshot(
  DateTime visibleDate, {
  bool isCompleted = false,
}) {
  return CalendarSnapshot(
    visibleDate: visibleDate,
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
        id: 'task-1',
        threadId: 'personal',
        title: 'Send task update',
        start: DateTime.utc(2026, 5, 22, 9),
        end: DateTime.utc(2026, 5, 22, 10),
        kind: TimelineCardKind.task,
        syncStatus: const SyncStatus.synced(),
        googleTaskListId: '@default',
        googleTaskId: 'task-1',
        googleTaskStatus: isCompleted
            ? GoogleTaskStatus.completed
            : GoogleTaskStatus.needsAction,
      ),
    ],
    dependencies: const [],
  );
}

final class _PendingOnlyRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    return CalendarSnapshot(
      visibleDate: visibleDate,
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
          id: 'pending-card',
          threadId: 'personal',
          title: 'Pending follow up',
          start: DateTime.utc(2026, 5, 22, 9),
          end: DateTime.utc(2026, 5, 22, 10),
          kind: TimelineCardKind.task,
          syncStatus: const SyncStatus.pending('update'),
        ),
      ],
      dependencies: const [],
    );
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

final class _FailedOnlyRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    return CalendarSnapshot(
      visibleDate: visibleDate,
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
      dependencies: const [],
    );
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

final class _FailingUpdateRepository
    with _UnsupportedArchiveOperations
    implements CalendarRepository {
  _FailingUpdateRepository() : _delegate = SampleCalendarRepository();

  final SampleCalendarRepository _delegate;

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) {
    return _delegate.loadWeek(visibleDate);
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) {
    return _delegate.createCard(card);
  }

  @override
  Future<TimelineCard> updateCard(TimelineCard card) {
    throw StateError('update failed');
  }

  @override
  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) {
    return _delegate.rescheduleCard(cardId: cardId, start: start, end: end);
  }

  @override
  Future<void> deleteCard(String cardId) {
    return _delegate.deleteCard(cardId);
  }
}
