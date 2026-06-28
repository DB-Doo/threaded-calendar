import 'package:flutter/material.dart';

import '../application/calendar_controller.dart';
import '../data/sample_calendar_repository.dart';
import '../domain/calendar_models.dart';
import 'delete_card_dialog.dart';
import 'edit_card_sheet.dart';
import 'timeline/week_timeline_view.dart';

final class CalendarHomeScreen extends StatefulWidget {
  const CalendarHomeScreen({super.key});

  @override
  State<CalendarHomeScreen> createState() => _CalendarHomeScreenState();
}

final class _CalendarHomeScreenState extends State<CalendarHomeScreen> {
  static final DateTime _visibleDate = DateTime.utc(2026, 5, 22);

  late final CalendarController _controller = CalendarController(
    SampleCalendarRepository(),
  );
  CalendarState? _state;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('May 2026'),
        actions: [
          IconButton(
            tooltip: 'Create sample card',
            icon: const Icon(Icons.add),
            onPressed: _showCreateSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_error case final error?)
            MaterialBanner(
              content: Text(error.toString()),
              actions: [
                TextButton(
                  onPressed: () => setState(() => _error = null),
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          Expanded(
            child: WeekTimelineView(
              snapshot: state.snapshot,
              onCardTap: _showEditSheet,
              onDeleteCard: _showDeleteDialog,
              onReschedule: _rescheduleCard,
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
    if (state == null || title.isEmpty) {
      return;
    }
    final thread = state.snapshot.threads.firstWhere(
      (thread) => thread.id == 'reminders',
      orElse: () => state.snapshot.threads.first,
    );
    final start = DateTime.utc(
      state.visibleDate.year,
      state.visibleDate.month,
      state.visibleDate.day,
      8,
    );
    final card = TimelineCard(
      id: 'sample-${DateTime.now().microsecondsSinceEpoch}',
      threadId: thread.id,
      title: title,
      start: start,
      end: start.add(const Duration(hours: 1)),
      kind: TimelineCardKind.reminder,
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
        _error = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _error = error);
    }
  }
}
