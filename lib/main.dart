import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app_config.dart';
import 'app/threaded_calendar_app.dart';

void main() {
  final config = AppConfig.fromEnvironment();
  runApp(ProviderScope(child: ThreadedCalendarApp(config: config)));
}
