import 'package:flutter/material.dart';

import '../../domain/calendar_models.dart';

final class ThreadSidebar extends StatelessWidget {
  const ThreadSidebar({required this.threads, super.key});

  final List<CalendarThread> threads;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 180,
      color: Colors.white,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: threads.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 18),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Text(
              'THREADS',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: Colors.blueGrey),
            );
          }
          final thread = threads[index - 1];
          return DecoratedBox(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: thread.color, width: 4)),
            ),
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
          );
        },
      ),
    );
  }
}
