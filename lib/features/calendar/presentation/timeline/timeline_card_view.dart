import 'package:flutter/material.dart';

import '../../domain/calendar_models.dart';

final class TimelineCardView extends StatelessWidget {
  const TimelineCardView({
    required this.card,
    required this.thread,
    this.onTap,
    this.onArchive,
    this.onCompleteTask,
    super.key,
  });

  final TimelineCard card;
  final CalendarThread thread;
  final VoidCallback? onTap;
  final VoidCallback? onArchive;
  final VoidCallback? onCompleteTask;

  @override
  Widget build(BuildContext context) {
    final hasSyncMarker =
        card.syncStatus.isPending ||
        card.syncStatus.isFailed ||
        card.syncStatus.isConflict;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: DecoratedBox(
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
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              card.title,
                              maxLines: hasSyncMarker ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, height: 1.1),
                            ),
                          ),
                          if (card.kind == TimelineCardKind.task)
                            Align(
                              alignment: Alignment.centerRight,
                              child: IconButton(
                                tooltip: card.isCompletedTask
                                    ? 'Reopen task'
                                    : 'Complete task',
                                icon: Icon(
                                  card.isCompletedTask
                                      ? Icons.check_circle
                                      : Icons.radio_button_unchecked,
                                  size: 16,
                                ),
                                onPressed: onCompleteTask,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(
                                  width: 24,
                                  height: 24,
                                ),
                                visualDensity: VisualDensity.compact,
                                style: IconButton.styleFrom(
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                            ),
                          if (onArchive != null)
                            Align(
                              alignment: Alignment.centerRight,
                              child: IconButton(
                                tooltip: 'Archive',
                                icon: const Icon(
                                  Icons.archive_outlined,
                                  size: 16,
                                ),
                                onPressed: onArchive,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(
                                  width: 24,
                                  height: 24,
                                ),
                                visualDensity: VisualDensity.compact,
                                style: IconButton.styleFrom(
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (card.syncStatus.isPending)
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text(
                            'Pending',
                            style: TextStyle(
                              fontSize: 10,
                              height: 1,
                              color: Color(0xFFB45309),
                            ),
                          ),
                        ),
                      if (card.syncStatus.isFailed)
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text(
                            'Failed',
                            style: TextStyle(
                              fontSize: 10,
                              height: 1,
                              color: Color(0xFFB91C1C),
                            ),
                          ),
                        ),
                      if (card.syncStatus.isConflict)
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text(
                            'Conflict',
                            style: TextStyle(
                              fontSize: 10,
                              height: 1,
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
      ),
    );
  }
}
