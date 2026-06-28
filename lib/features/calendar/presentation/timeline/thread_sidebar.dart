import 'package:flutter/material.dart';

import '../../domain/calendar_models.dart';

final class ThreadSidebar extends StatelessWidget {
  const ThreadSidebar({
    required this.threads,
    required this.width,
    required this.headerHeight,
    required this.rowHeight,
    required this.rowTopInset,
    super.key,
  });

  final List<CalendarThread> threads;
  final double width;
  final double headerHeight;
  final double rowHeight;
  final double rowTopInset;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: ColoredBox(
        color: Colors.white,
        child: ListView.builder(
          padding: EdgeInsets.zero,
          itemCount: threads.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return SizedBox(
                height: headerHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'THREADS',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: Colors.blueGrey),
                    ),
                  ),
                ),
              );
            }
            final thread = threads[index - 1];
            return SizedBox(
              height: rowHeight,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, rowTopInset, 16, 0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: thread.color, width: 4),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          thread.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          thread.group,
                          style: const TextStyle(
                            color: Colors.blueGrey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
