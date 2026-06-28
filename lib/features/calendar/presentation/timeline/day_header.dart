import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

final class DayHeader extends StatelessWidget {
  const DayHeader({
    required this.days,
    required this.today,
    required this.dayWidth,
    super.key,
  });

  final List<DateTime> days;
  final DateTime today;
  final double dayWidth;

  @override
  Widget build(BuildContext context) {
    final labelFormat = DateFormat('EEE d');
    return Row(
      children: [
        for (final day in days)
          SizedBox(
            width: dayWidth,
            height: 56,
            child: ColoredBox(
              color: _sameDate(day, today)
                  ? const Color(0xFFBFDBFE)
                  : Colors.white,
              child: Center(child: Text(labelFormat.format(day).toUpperCase())),
            ),
          ),
      ],
    );
  }

  bool _sameDate(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}
