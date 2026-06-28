import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../application/calendar_controller.dart';
import '../data/calendar_repository.dart';
import '../data/sample_calendar_repository.dart';
import '../domain/calendar_models.dart';
import 'delete_card_dialog.dart';
import 'edit_card_sheet.dart';
import 'mobile/focused_day_view.dart';
import 'sync_banner.dart';
import 'timeline/week_timeline_view.dart';

final class CalendarHomeScreen extends StatefulWidget {
  const CalendarHomeScreen({this.repository, super.key});

  final CalendarRepository? repository;

  @override
  State<CalendarHomeScreen> createState() => _CalendarHomeScreenState();
}

final class _CalendarHomeScreenState extends State<CalendarHomeScreen> {
  static final DateTime _visibleDate = DateTime.utc(2026, 5, 22);
  static const Uuid _uuid = Uuid();

  late final CalendarController _controller;
  CalendarState? _state;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _controller = CalendarController(
      widget.repository ?? SampleCalendarRepository(),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null) {
      if (_error case final error?) {
        return Scaffold(
          appBar: AppBar(title: const Text('May 2026')),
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
                    onDeleteCard: _showDeleteDialog,
                  );
                }

                return WeekTimelineView(
                  snapshot: state.snapshot,
                  onCardTap: _showEditSheet,
                  onDeleteCard: _showDeleteDialog,
                  onReschedule: _rescheduleCard,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _load() async {
    try {
      final state = await _controller.load(_visibleDate);
      if (!mounted) {
        return;
      }
      setState(() {
        _state = state;
        _error = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _error = error);
    }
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

  Future<void> _showDeleteDialog(TimelineCard card) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return DeleteCardDialog(
          title: card.title,
          isGoogleBacked: card.isGoogleBacked,
          onConfirm: () {
            Navigator.of(dialogContext).pop();
            _deleteCard(card);
          },
        );
      },
    );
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

  Future<void> _deleteCard(TimelineCard card) async {
    await _runMutation(() => _controller.deleteCard(card.id));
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
