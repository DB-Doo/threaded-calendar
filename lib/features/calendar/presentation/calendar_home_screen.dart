import 'package:flutter/material.dart';

import '../data/sample_calendar_repository.dart';
import 'timeline/week_timeline_view.dart';

final class CalendarHomeScreen extends StatelessWidget {
  const CalendarHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: SampleCalendarRepository().loadWeek(DateTime.utc(2026, 5, 22)),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return Scaffold(
          appBar: AppBar(title: const Text('May 2026')),
          body: WeekTimelineView(snapshot: snapshot.requireData),
        );
      },
    );
  }
}
