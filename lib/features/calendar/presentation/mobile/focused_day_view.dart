import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/calendar_repository.dart';
import '../../domain/calendar_models.dart';

final class FocusedDayView extends StatelessWidget {
  const FocusedDayView({
    required this.snapshot,
    required this.selectedDate,
    this.onCardTap,
    this.onArchiveCard,
    this.onCompleteTask,
    super.key,
  });

  final CalendarSnapshot snapshot;
  final DateTime selectedDate;
  final ValueChanged<TimelineCard>? onCardTap;
  final ValueChanged<TimelineCard>? onArchiveCard;
  final ValueChanged<TimelineCard>? onCompleteTask;

  @override
  Widget build(BuildContext context) {
    final groupedCards = _groupCardsForSelectedDate();

    return Column(
      children: [
        _MobileDateBar(selectedDate: selectedDate),
        Expanded(
          child: groupedCards.isEmpty
              ? const _EmptyAgenda()
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  itemBuilder: (context, index) {
                    final group = groupedCards[index];
                    return _ThreadGroup(
                      thread: group.thread,
                      cards: group.cards,
                      onCardTap: onCardTap,
                      onArchiveCard: onArchiveCard,
                      onCompleteTask: onCompleteTask,
                    );
                  },
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 18),
                  itemCount: groupedCards.length,
                ),
        ),
        SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: 1,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.view_timeline_outlined),
                selectedIcon: Icon(Icons.view_timeline),
                label: 'Timeline',
              ),
              NavigationDestination(
                icon: Icon(Icons.view_agenda_outlined),
                selectedIcon: Icon(Icons.view_agenda),
                label: 'Agenda',
              ),
              NavigationDestination(
                icon: Icon(Icons.search_outlined),
                selectedIcon: Icon(Icons.search),
                label: 'Search',
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<_ThreadCardGroup> _groupCardsForSelectedDate() {
    final cardsByThreadId = <String, List<TimelineCard>>{};
    for (final card in snapshot.cards) {
      if (!_sameDate(card.start, selectedDate)) {
        continue;
      }
      cardsByThreadId.putIfAbsent(card.threadId, () => []).add(card);
    }

    final groups = <_ThreadCardGroup>[];
    for (final thread in snapshot.threads) {
      final cards = cardsByThreadId[thread.id];
      if (cards == null || cards.isEmpty) {
        continue;
      }
      cards.sort((a, b) => a.start.compareTo(b.start));
      groups.add(_ThreadCardGroup(thread: thread, cards: cards));
    }
    return groups;
  }
}

final class _ThreadCardGroup {
  const _ThreadCardGroup({required this.thread, required this.cards});

  final CalendarThread thread;
  final List<TimelineCard> cards;
}

final class _MobileDateBar extends StatelessWidget {
  const _MobileDateBar({required this.selectedDate});

  final DateTime selectedDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.surface,
      elevation: 1,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  DateFormat('EEEE, MMMM d').format(selectedDate),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _ThreadGroup extends StatelessWidget {
  const _ThreadGroup({
    required this.thread,
    required this.cards,
    required this.onCardTap,
    required this.onArchiveCard,
    required this.onCompleteTask,
  });

  final CalendarThread thread;
  final List<TimelineCard> cards;
  final ValueChanged<TimelineCard>? onCardTap;
  final ValueChanged<TimelineCard>? onArchiveCard;
  final ValueChanged<TimelineCard>? onCompleteTask;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ThreadChip(thread: thread),
        const SizedBox(height: 10),
        for (final card in cards) ...[
          _MobileTimelineCard(
            card: card,
            thread: thread,
            onTap: onCardTap == null ? null : () => onCardTap?.call(card),
            onArchive: onArchiveCard == null
                ? null
                : () => onArchiveCard?.call(card),
            onCompleteTask: onCompleteTask == null
                ? null
                : () => onCompleteTask?.call(card),
          ),
          if (card != cards.last) const SizedBox(height: 10),
        ],
        if (cards.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${cards.length} cards in this thread',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

final class _ThreadChip extends StatelessWidget {
  const _ThreadChip({required this.thread});

  final CalendarThread thread;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Align(
      alignment: Alignment.centerLeft,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: thread.color.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(20),
          color: thread.color.withValues(alpha: 0.08),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: thread.color,
                  shape: BoxShape.circle,
                ),
                child: const SizedBox.square(dimension: 8),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  thread.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _MobileTimelineCard extends StatelessWidget {
  const _MobileTimelineCard({
    required this.card,
    required this.thread,
    required this.onTap,
    required this.onArchive,
    required this.onCompleteTask,
  });

  final TimelineCard card;
  final CalendarThread thread;
  final VoidCallback? onTap;
  final VoidCallback? onArchive;
  final VoidCallback? onCompleteTask;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(color: thread.color, child: const SizedBox(width: 5)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _timeLabel(context, card.start),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        card.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (card.syncStatus.isPending ||
                          card.syncStatus.isFailed ||
                          card.syncStatus.isConflict)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: _SyncPill(syncStatus: card.syncStatus),
                        ),
                    ],
                  ),
                ),
              ),
              if (card.kind == TimelineCardKind.task)
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: IconButton(
                      tooltip: card.isCompletedTask
                          ? 'Reopen task'
                          : 'Complete task',
                      icon: Icon(
                        card.isCompletedTask
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                      ),
                      onPressed: onCompleteTask,
                    ),
                  ),
                ),
              if (onArchive != null)
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4, right: 4),
                    child: IconButton(
                      tooltip: 'Archive',
                      icon: const Icon(Icons.archive_outlined),
                      onPressed: onArchive,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _timeLabel(BuildContext context, DateTime start) {
    final materialLocalizations = MaterialLocalizations.of(context);
    return materialLocalizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(start),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
  }
}

final class _SyncPill extends StatelessWidget {
  const _SyncPill({required this.syncStatus});

  final SyncStatus syncStatus;

  @override
  Widget build(BuildContext context) {
    final isConflict = syncStatus.isConflict;
    final isFailed = syncStatus.isFailed;
    final color = isConflict || isFailed
        ? const Color(0xFFB91C1C)
        : const Color(0xFFB45309);
    final label = isFailed
        ? 'Failed'
        : isConflict
        ? 'Conflict'
        : 'Pending';

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: color.withValues(alpha: 0.1),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

final class _EmptyAgenda extends StatelessWidget {
  const _EmptyAgenda();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'No cards for this day',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

bool _sameDate(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}
