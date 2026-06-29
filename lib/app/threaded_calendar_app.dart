import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/calendar/presentation/calendar_home_screen.dart';
import 'app_config.dart';
import 'app_theme.dart';

final class ThreadedCalendarApp extends StatelessWidget {
  ThreadedCalendarApp({required this.config, super.key});

  final AppConfig config;

  late final GoRouter _router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => CalendarHomeScreen(config: config),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Threaded Calendar',
      theme: AppTheme.light(),
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
    );
  }
}
