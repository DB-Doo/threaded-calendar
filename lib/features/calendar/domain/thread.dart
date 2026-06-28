import 'package:flutter/material.dart';

final class CalendarThread {
  const CalendarThread({
    required this.id,
    required this.name,
    required this.group,
    required this.color,
  });

  final String id;
  final String name;
  final String group;
  final Color color;
}
