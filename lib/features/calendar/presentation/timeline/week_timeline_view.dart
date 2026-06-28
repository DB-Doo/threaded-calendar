import 'package:flutter/material.dart';

import '../../data/calendar_repository.dart';
import '../../domain/calendar_models.dart';
import 'day_header.dart';
import 'dependency_layer.dart';
import 'thread_sidebar.dart';
import 'timeline_card_view.dart';

typedef TimelineCardAction = void Function(TimelineCard card);
typedef TimelineCardReschedule = void Function(String cardId, DateTime start);

final class WeekTimelineView extends StatelessWidget {
  const WeekTimelineView({
    required this.snapshot,
    this.onCardTap,
    this.onDeleteCard,
    this.onReschedule,
    super.key,
  });

  final CalendarSnapshot snapshot;
  final TimelineCardAction? onCardTap;
  final TimelineCardAction? onDeleteCard;
  final TimelineCardReschedule? onReschedule;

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
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => onCardTap?.call(card),
                                child: Draggable<String>(
                                  data: card.id,
                                  feedback: Material(
                                    type: MaterialType.transparency,
                                    child: SizedBox(
                                      width: rect.width,
                                      height: rect.height,
                                      child: TimelineCardView(
                                        card: card,
                                        thread: snapshot.threads.firstWhere(
                                          (thread) =>
                                              thread.id == card.threadId,
                                        ),
                                      ),
                                    ),
                                  ),
                                  childWhenDragging: Opacity(
                                    opacity: 0.4,
                                    child: TimelineCardView(
                                      card: card,
                                      thread: snapshot.threads.firstWhere(
                                        (thread) => thread.id == card.threadId,
                                      ),
                                      onDelete: () => onDeleteCard?.call(card),
                                    ),
                                  ),
                                  child: TimelineCardView(
                                    card: card,
                                    thread: snapshot.threads.firstWhere(
                                      (thread) => thread.id == card.threadId,
                                    ),
                                    onDelete: () => onDeleteCard?.call(card),
                                  ),
                                ),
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
                      child: DragTarget<String>(
                        onWillAcceptWithDetails: (_) => onReschedule != null,
                        onAcceptWithDetails: (details) {
                          final card = cardsById[details.data];
                          if (card == null) {
                            return;
                          }
                          onReschedule?.call(
                            details.data,
                            _startOnDay(card.start, day),
                          );
                        },
                        builder: (context, candidateData, rejectedData) {
                          return const DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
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

  bool _sameDate(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}
