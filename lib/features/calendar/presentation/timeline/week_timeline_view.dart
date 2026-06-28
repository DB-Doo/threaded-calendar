import 'package:flutter/material.dart';

import '../../data/calendar_repository.dart';
import 'day_header.dart';
import 'dependency_layer.dart';
import 'thread_sidebar.dart';
import 'timeline_card_view.dart';

final class WeekTimelineView extends StatelessWidget {
  const WeekTimelineView({required this.snapshot, super.key});

  final CalendarSnapshot snapshot;

  static const double sidebarWidth = 180;
  static const double headerHeight = 56;
  static const double rowHeight = 128;
  static const double cardWidth = 132;
  static const double cardHeight = 72;

  @override
  Widget build(BuildContext context) {
    final days = _weekDays(snapshot.visibleDate);

    return Row(
      children: [
        ThreadSidebar(threads: snapshot.threads),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final dayWidth = constraints.maxWidth / days.length;
              final cardRects = _cardRects(days, dayWidth);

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
                          rowCount: snapshot.threads.length,
                          dayWidth: dayWidth,
                        ),
                        DependencyLayer(
                          dependencies: snapshot.dependencies,
                          cardRects: cardRects,
                        ),
                        for (final card in snapshot.cards)
                          if (cardRects[card.id] case final rect?)
                            Positioned(
                              left: rect.left,
                              top: rect.top,
                              width: rect.width,
                              height: rect.height,
                              child: TimelineCardView(
                                card: card,
                                thread: snapshot.threads.firstWhere(
                                  (thread) => thread.id == card.threadId,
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
        dayIndex * dayWidth + 18,
        threadIndex * rowHeight + 20,
        cardWidth,
        cardHeight,
      );
    }
    return result;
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
    required this.rowCount,
    required this.dayWidth,
  });

  final List<DateTime> days;
  final int rowCount;
  final double dayWidth;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final day in days)
          SizedBox(
            width: dayWidth,
            child: Container(
              decoration: BoxDecoration(
                color: day.weekday == DateTime.friday
                    ? const Color(0xFFE0F2FE)
                    : const Color(0xFFF8FAFC),
                border: const Border(
                  right: BorderSide(color: Color(0xFFE2E8F0)),
                ),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < rowCount; i++)
                    const SizedBox(
                      height: WeekTimelineView.rowHeight,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Color(0xFFE2E8F0)),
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
}
