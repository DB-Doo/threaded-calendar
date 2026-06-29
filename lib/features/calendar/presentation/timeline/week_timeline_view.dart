import 'package:flutter/material.dart';

import '../../data/calendar_repository.dart';
import '../../domain/calendar_models.dart';
import 'day_header.dart';
import 'dependency_layer.dart';
import 'thread_sidebar.dart';
import 'timeline_card_view.dart';

typedef TimelineCardAction = void Function(TimelineCard card);
typedef TimelineThreadAction = void Function(CalendarThread thread);
typedef TimelineCardReschedule =
    void Function(String cardId, DateTime start, DateTime end);

final class WeekTimelineView extends StatelessWidget {
  const WeekTimelineView({
    required this.snapshot,
    this.onCardTap,
    this.onArchiveCard,
    this.onArchiveThread,
    this.onReschedule,
    this.onCompleteTask,
    super.key,
  });

  final CalendarSnapshot snapshot;
  final TimelineCardAction? onCardTap;
  final TimelineCardAction? onArchiveCard;
  final TimelineThreadAction? onArchiveThread;
  final TimelineCardReschedule? onReschedule;
  final TimelineCardAction? onCompleteTask;

  static const double sidebarWidth = 180;
  static const double headerHeight = 56;
  static const double rowHeight = 128;
  static const double cardWidth = 132;
  static const double cardHeight = 72;
  static const double cardHorizontalInset = 18;
  static const double cardTopInset = 20;

  @override
  Widget build(BuildContext context) {
    final days = _weekDays(snapshot.visibleDate);

    return Row(
      children: [
        ThreadSidebar(
          threads: snapshot.threads,
          width: sidebarWidth,
          headerHeight: headerHeight,
          rowHeight: rowHeight,
          rowTopInset: cardTopInset,
          onArchiveThread: onArchiveThread,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final dayWidth = constraints.maxWidth / days.length;
              final cardRects = _cardRects(days, dayWidth);
              final cardsById = {
                for (final card in snapshot.cards) card.id: card,
              };

              return Column(
                children: [
                  DayHeader(
                    days: days,
                    today: snapshot.visibleDate,
                    dayWidth: dayWidth,
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        _GridBackground(
                          days: days,
                          selectedDay: snapshot.visibleDate,
                          rowCount: snapshot.threads.length,
                          dayWidth: dayWidth,
                          cardsById: cardsById,
                          onReschedule: onReschedule,
                        ),
                        IgnorePointer(
                          child: DependencyLayer(
                            dependencies: snapshot.dependencies,
                            cardRects: cardRects,
                          ),
                        ),
                        for (final card in snapshot.cards)
                          if (cardRects[card.id] case final rect?)
                            Positioned(
                              left: rect.left,
                              top: rect.top,
                              width: rect.width,
                              height: rect.height,
                              child: _TimelineCard(
                                card: card,
                                thread: _threadFor(card),
                                width: rect.width,
                                height: rect.height,
                                cardsById: cardsById,
                                onTap: onCardTap == null
                                    ? null
                                    : () => onCardTap?.call(card),
                                onArchive: onArchiveCard == null
                                    ? null
                                    : () => onArchiveCard?.call(card),
                                onReschedule: onReschedule,
                                onCompleteTask: onCompleteTask == null
                                    ? null
                                    : () => onCompleteTask?.call(card),
                              ),
                            ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Map<String, Rect> _cardRects(List<DateTime> days, double dayWidth) {
    final result = <String, Rect>{};
    final responsiveCardWidth = _cardWidthForDay(dayWidth);
    for (final card in snapshot.cards) {
      final threadIndex = snapshot.threads.indexWhere(
        (thread) => thread.id == card.threadId,
      );
      final dayIndex = days.indexWhere(
        (day) =>
            day.year == card.start.year &&
            day.month == card.start.month &&
            day.day == card.start.day,
      );
      if (threadIndex == -1 || dayIndex == -1) {
        continue;
      }
      result[card.id] = Rect.fromLTWH(
        dayIndex * dayWidth + cardHorizontalInset,
        threadIndex * rowHeight + cardTopInset,
        responsiveCardWidth,
        cardHeight,
      );
    }
    return result;
  }

  double _cardWidthForDay(double dayWidth) {
    final availableWidth = dayWidth - cardHorizontalInset * 2;
    if (availableWidth <= 0) {
      return 0;
    }
    return availableWidth < cardWidth ? availableWidth : cardWidth;
  }

  List<DateTime> _weekDays(DateTime date) {
    final start = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).subtract(Duration(days: date.weekday - 1));
    return [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
  }

  CalendarThread _threadFor(TimelineCard card) {
    return snapshot.threads.firstWhere((thread) => thread.id == card.threadId);
  }
}

final class _TimelineCard extends StatelessWidget {
  const _TimelineCard({
    required this.card,
    required this.thread,
    required this.width,
    required this.height,
    required this.cardsById,
    required this.onTap,
    required this.onArchive,
    required this.onReschedule,
    required this.onCompleteTask,
  });

  final TimelineCard card;
  final CalendarThread thread;
  final double width;
  final double height;
  final Map<String, TimelineCard> cardsById;
  final VoidCallback? onTap;
  final VoidCallback? onArchive;
  final TimelineCardReschedule? onReschedule;
  final VoidCallback? onCompleteTask;

  @override
  Widget build(BuildContext context) {
    final cardView = TimelineCardView(
      card: card,
      thread: thread,
      onTap: onTap,
      onArchive: onArchive,
      onCompleteTask: onCompleteTask,
    );
    final reschedule = onReschedule;
    if (reschedule == null) {
      return cardView;
    }

    final dropTarget = DragTarget<String>(
      onAcceptWithDetails: (details) {
        _acceptReschedule(
          cardId: details.data,
          targetDay: card.start,
          cardsById: cardsById,
          onReschedule: reschedule,
        );
      },
      builder: (context, candidateData, rejectedData) => cardView,
    );

    return Draggable<String>(
      data: card.id,
      feedback: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          width: width,
          height: height,
          child: TimelineCardView(card: card, thread: thread),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: cardView),
      child: dropTarget,
    );
  }
}

final class _GridBackground extends StatelessWidget {
  const _GridBackground({
    required this.days,
    required this.selectedDay,
    required this.rowCount,
    required this.dayWidth,
    required this.cardsById,
    required this.onReschedule,
  });

  final List<DateTime> days;
  final DateTime selectedDay;
  final int rowCount;
  final double dayWidth;
  final Map<String, TimelineCard> cardsById;
  final TimelineCardReschedule? onReschedule;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final day in days)
          SizedBox(
            width: dayWidth,
            child: Container(
              decoration: BoxDecoration(
                color: _sameDate(day, selectedDay)
                    ? const Color(0xFFE0F2FE)
                    : const Color(0xFFF8FAFC),
                border: const Border(
                  right: BorderSide(color: Color(0xFFE2E8F0)),
                ),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < rowCount; i++)
                    SizedBox(
                      width: double.infinity,
                      height: WeekTimelineView.rowHeight,
                      child: _GridDropTarget(
                        day: day,
                        cardsById: cardsById,
                        onReschedule: onReschedule,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  bool _sameDate(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}

final class _GridDropTarget extends StatelessWidget {
  const _GridDropTarget({
    required this.day,
    required this.cardsById,
    required this.onReschedule,
    required this.child,
  });

  final DateTime day;
  final Map<String, TimelineCard> cardsById;
  final TimelineCardReschedule? onReschedule;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reschedule = onReschedule;
    if (reschedule == null) {
      return child;
    }

    return DragTarget<String>(
      onAcceptWithDetails: (details) {
        _acceptReschedule(
          cardId: details.data,
          targetDay: day,
          cardsById: cardsById,
          onReschedule: reschedule,
        );
      },
      builder: (context, candidateData, rejectedData) => child,
    );
  }
}

void _acceptReschedule({
  required String cardId,
  required DateTime targetDay,
  required Map<String, TimelineCard> cardsById,
  required TimelineCardReschedule onReschedule,
}) {
  final card = cardsById[cardId];
  if (card == null) {
    return;
  }

  final start = _startOnDay(card.start, targetDay);
  final end = start.add(card.end.difference(card.start));
  onReschedule(cardId, start, end);
}

DateTime _startOnDay(DateTime start, DateTime day) {
  return DateTime.utc(
    day.year,
    day.month,
    day.day,
    start.hour,
    start.minute,
    start.second,
    start.millisecond,
    start.microsecond,
  );
}
