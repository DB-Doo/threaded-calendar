import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/threaded_calendar_app.dart';

void main() {
  runApp(ProviderScope(child: ThreadedCalendarApp()));
}
