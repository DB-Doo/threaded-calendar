import 'package:flutter/material.dart';

import '../../domain/calendar_models.dart';

final class TimelineCardView extends StatelessWidget {
  const TimelineCardView({required this.card, required this.thread, super.key});

  final TimelineCard card;
  final CalendarThread thread;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x220F172A),
            blurRadius: 12,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(color: thread.color, child: const SizedBox(width: 4)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      card.title,
                      maxLines:
                          card.syncStatus.isPending ||
                              card.syncStatus.isConflict
                          ? 1
                          : 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (card.syncStatus.isPending)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          'Pending',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFFB45309),
                          ),
                        ),
                      ),
                    if (card.syncStatus.isConflict)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          'Conflict',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
