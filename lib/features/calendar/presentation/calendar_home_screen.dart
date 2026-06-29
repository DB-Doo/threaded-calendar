import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../app/app_config.dart';
import '../../auth/google_auth_controller.dart';
import '../../auth/google_auth_gateway.dart';
import '../application/calendar_controller.dart';
import '../data/calendar_repository.dart';
import '../data/sample_calendar_repository.dart';
import '../data/supabase_calendar_repository.dart';
import '../domain/calendar_models.dart';
import 'archive_card_dialog.dart';
import 'archive_view.dart';
import 'edit_card_sheet.dart';
import 'mobile/focused_day_view.dart';
import 'sync_banner.dart';
import 'timeline/week_timeline_view.dart';

final class CalendarHomeScreen extends StatefulWidget {
  const CalendarHomeScreen({
    this.repository,
    this.config,
    this.googleAuthController,
    super.key,
  });

  final CalendarRepository? repository;
  final AppConfig? config;
  final GoogleAuthController? googleAuthController;

  @override
  State<CalendarHomeScreen> createState() => _CalendarHomeScreenState();
}

final class _CalendarHomeScreenState extends State<CalendarHomeScreen> {
  static final DateTime _visibleDate = DateTime.utc(2026, 5, 22);
  static const Uuid _uuid = Uuid();
  static const AppConfig _sampleConfig = AppConfig(
    supabaseUrl: '',
    supabaseAnonKey: '',
  );

  late final AppConfig _config;
  late final CalendarController _controller;
  late final GoogleAuthController? _googleAuthController;
  GoogleConnectionState _googleState = GoogleConnectionState.sampleMode;
  CalendarState? _state;
  Object? _error;
  var _hasLoadedCalendarState = false;

  @override
  void initState() {
    super.initState();
    _config = widget.config ?? _sampleConfig;
    final needsSupabaseClient =
        _config.isSupabaseConfigured &&
        (widget.repository == null || widget.googleAuthController == null);
    final supabaseClient = needsSupabaseClient
        ? SupabaseGoogleAuthGateway.createClient(
            supabaseUrl: _config.supabaseUrl,
            supabaseAnonKey: _config.supabaseAnonKey,
          )
        : null;
    _controller = CalendarController(
      widget.repository ??
          (supabaseClient == null
              ? SampleCalendarRepository()
              : SupabaseCalendarRepository(supabaseClient)),
    );
    _googleAuthController =
        widget.googleAuthController ??
        (supabaseClient == null
            ? null
            : GoogleAuthController(SupabaseGoogleAuthGateway(supabaseClient)));
    _googleState = _config.isSupabaseConfigured
        ? GoogleConnectionState.signedOut
        : GoogleConnectionState.sampleMode;
    _initialize();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null) {
      if (_error case final error?) {
        return Scaffold(
          appBar: AppBar(title: const Text('May 2026'), actions: _authActions),
          body: Column(
            children: [
              MaterialBanner(
                content: Text(error.toString()),
                actions: [
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
              const Expanded(
                child: Center(child: Text('Calendar failed to load')),
              ),
            ],
          ),
        );
      }
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final cards = state.snapshot.cards;
    final pendingCount = cards
        .where((card) => card.syncStatus.isPending)
        .length;
    final failedCount = cards.where((card) => card.syncStatus.isFailed).length;
    final conflictCount = cards
        .where((card) => card.syncStatus.isConflict)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('May 2026'),
        actions: [
          ..._authActions,
          IconButton(
            tooltip: 'Archive',
            icon: const Icon(Icons.archive_outlined),
            onPressed: _hasLoadedCalendarState ? _showArchiveView : null,
          ),
          IconButton(
            tooltip: 'Create sample card',
            icon: const Icon(Icons.add),
            onPressed: state.snapshot.threads.isEmpty ? null : _showCreateSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          SyncBanner(
            pendingCount: pendingCount,
            conflictCount: conflictCount,
            errorMessage: _error?.toString(),
            failedCount: failedCount,
            onDismissError: () => setState(() => _error = null),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 700) {
                  return FocusedDayView(
                    snapshot: state.snapshot,
                    selectedDate: state.visibleDate,
                    onCardTap: _showEditSheet,
                    onArchiveCard: _showArchiveCardDialog,
                    onCompleteTask: _completeCard,
                  );
                }

                return WeekTimelineView(
                  snapshot: state.snapshot,
                  onCardTap: _showEditSheet,
                  onArchiveCard: _showArchiveCardDialog,
                  onArchiveThread: _showArchiveThreadDialog,
                  onReschedule: _rescheduleCard,
                  onCompleteTask: _completeCard,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> get _authActions {
    if (!_config.isSupabaseConfigured) {
      return const [];
    }

    return switch (_googleState) {
      GoogleConnectionState.sampleMode => const [],
      GoogleConnectionState.signedOut => [
        TextButton.icon(
          onPressed: _connectGoogle,
          icon: const Icon(Icons.login),
          label: const Text('Connect Google'),
        ),
      ],
      GoogleConnectionState.connecting => [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Center(
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      ],
      GoogleConnectionState.connected => [
        IconButton(
          tooltip: 'Refresh Google',
          icon: const Icon(Icons.sync),
          onPressed: _refreshGoogle,
        ),
      ],
      GoogleConnectionState.reconnectNeeded => [
        TextButton.icon(
          onPressed: _connectGoogle,
          icon: const Icon(Icons.sync_problem_outlined),
          label: const Text('Reconnect Google'),
        ),
      ],
      GoogleConnectionState.failed => [
        TextButton.icon(
          onPressed: _connectGoogle,
          icon: const Icon(Icons.login),
          label: const Text('Connect Google'),
        ),
      ],
    };
  }

  bool get _canLoadCalendar =>
      !_config.isSupabaseConfigured ||
      _googleState == GoogleConnectionState.connected;

  Future<void> _initialize() async {
    if (!_config.isSupabaseConfigured) {
      await _load();
      return;
    }

    final googleState = await _resolveGoogleState();
    if (!mounted) {
      return;
    }
    setState(() => _googleState = googleState);

    if (googleState == GoogleConnectionState.connected) {
      await _load();
      return;
    }

    _showEmptyCalendarShell();
  }

  Future<GoogleConnectionState> _resolveGoogleState() async {
    if (!_config.isSupabaseConfigured) {
      return GoogleConnectionState.sampleMode;
    }
    final googleAuthController = _googleAuthController;
    if (googleAuthController == null) {
      return GoogleConnectionState.signedOut;
    }

    return googleAuthController.handleCallback(Uri.base);
  }

  Future<bool> _load() async {
    if (!_canLoadCalendar) {
      if (_state == null) {
        _showEmptyCalendarShell();
      }
      return false;
    }

    try {
      final state = await _controller.load(_visibleDate);
      if (!mounted) {
        return false;
      }
      setState(() {
        _state = state;
        _error = null;
        _hasLoadedCalendarState = true;
      });
      return true;
    } catch (error) {
      if (!mounted) {
        return false;
      }
      setState(() => _error = error);
      return false;
    }
  }

  void _showEmptyCalendarShell() {
    if (!mounted) {
      return;
    }
    setState(() {
      _state = CalendarState(
        visibleDate: _visibleDate,
        snapshot: CalendarSnapshot(
          visibleDate: _visibleDate,
          threads: const [],
          cards: const [],
          dependencies: const [],
        ),
      );
      _error = null;
      _hasLoadedCalendarState = false;
    });
  }

  Future<void> _showEditSheet(TimelineCard card) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return EditCardSheet(
          initialTitle: card.title,
          onSave: (title) {
            Navigator.of(sheetContext).pop();
            _updateCardTitle(card, title);
          },
        );
      },
    );
  }

  Future<void> _showCreateSheet() {
    return showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return EditCardSheet(
          initialTitle: '',
          onSave: (title) {
            Navigator.of(sheetContext).pop();
            _createSampleCard(title);
          },
        );
      },
    );
  }

  Future<void> _showArchiveCardDialog(TimelineCard card) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return ArchiveCardDialog(
          title: card.title,
          onConfirm: () {
            Navigator.of(dialogContext).pop();
            _archiveCard(card);
          },
        );
      },
    );
  }

  Future<void> _showArchiveThreadDialog(CalendarThread thread) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Archive project?'),
          content: Text(
            '"${thread.name}" and its events can be restored for 30 days.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).maybePop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _archiveThread(thread);
              },
              child: const Text('Archive'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showArchiveView() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return FutureBuilder<CalendarArchiveSnapshot>(
          future: _controller.loadArchive(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(snapshot.error.toString()),
                ),
              );
            }
            final archive = snapshot.data;
            if (archive == null) {
              return const SizedBox(
                height: 240,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return ArchiveView(
              archive: archive,
              now: DateTime.now().toUtc(),
              onRestoreCard: (card) {
                Navigator.of(sheetContext).pop();
                _restoreCard(card);
              },
              onDeleteCardForever: (card) {
                Navigator.of(sheetContext).pop();
                _deleteCardForever(card);
              },
              onRestoreThread: (thread) {
                Navigator.of(sheetContext).pop();
                _restoreThread(thread);
              },
              onDeleteThreadForever: (thread) {
                Navigator.of(sheetContext).pop();
                _deleteThreadForever(thread);
              },
            );
          },
        );
      },
    );
  }

  Future<void> _connectGoogle() async {
    final googleAuthController = _googleAuthController;
    if (googleAuthController == null) {
      return;
    }

    setState(() {
      _googleState = GoogleConnectionState.connecting;
      _error = null;
    });
    try {
      await googleAuthController.connect(
        redirectTo: Uri.base.removeFragment().toString(),
      );
      if (!mounted) {
        return;
      }
      setState(() => _googleState = GoogleConnectionState.signedOut);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _googleState = GoogleConnectionState.failed;
        _error = error;
      });
    }
  }

  Future<void> _refreshGoogle() async {
    if (!_hasLoadedCalendarState) {
      final loaded = await _load();
      if (!loaded) {
        return;
      }
    }
    await _runMutation(() => _controller.refreshGoogle());
  }

  Future<void> _updateCardTitle(TimelineCard card, String title) async {
    if (title.isEmpty) {
      return;
    }
    await _runMutation(
      () => _controller.updateCard(card.copyWith(title: title)),
    );
  }

  Future<void> _createSampleCard(String title) async {
    final state = _state;
    if (state == null || state.snapshot.threads.isEmpty || title.isEmpty) {
      return;
    }
    final thread = state.snapshot.threads.first;
    final start = DateTime.utc(
      state.visibleDate.year,
      state.visibleDate.month,
      state.visibleDate.day,
      8,
    );
    final card = TimelineCard(
      id: _uuid.v4(),
      threadId: thread.id,
      title: title,
      start: start,
      end: start.add(const Duration(hours: 1)),
      kind: TimelineCardKind.task,
      syncStatus: const SyncStatus.synced(),
    );

    await _runMutation(() => _controller.createCard(card));
  }

  Future<void> _archiveCard(TimelineCard card) async {
    await _runMutation(() => _controller.archiveCard(card.id));
  }

  Future<void> _restoreCard(TimelineCard card) async {
    await _runMutation(() => _controller.restoreCard(card.id));
  }

  Future<void> _deleteCardForever(TimelineCard card) async {
    await _runMutation(() => _controller.deleteCardForever(card.id));
  }

  Future<void> _archiveThread(CalendarThread thread) async {
    await _runMutation(() => _controller.archiveThread(thread.id));
  }

  Future<void> _restoreThread(CalendarThread thread) async {
    await _runMutation(() => _controller.restoreThread(thread.id));
  }

  Future<void> _deleteThreadForever(CalendarThread thread) async {
    await _runMutation(() => _controller.deleteThreadForever(thread.id));
  }

  Future<void> _completeCard(TimelineCard card) async {
    await _runMutation(
      () =>
          _controller.completeCard(card.id, isCompleted: !card.isCompletedTask),
    );
  }

  Future<void> _rescheduleCard(
    String cardId,
    DateTime start,
    DateTime end,
  ) async {
    await _runMutation(
      () => _controller.rescheduleCard(cardId: cardId, start: start, end: end),
    );
  }

  Future<void> _runMutation(Future<void> Function() mutation) async {
    try {
      await mutation();
      if (!mounted) {
        return;
      }
      setState(() {
        _state = _controller.current;
        _error = _controller.current.errorMessage;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _error = error);
    }
  }
}
