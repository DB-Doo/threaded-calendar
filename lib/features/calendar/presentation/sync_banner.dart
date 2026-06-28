import 'package:flutter/material.dart';

final class SyncBanner extends StatelessWidget {
  const SyncBanner({
    required this.pendingCount,
    required this.conflictCount,
    required this.errorMessage,
    this.failedCount = 0,
    this.onDismissError,
    super.key,
  });

  final int pendingCount;
  final int conflictCount;
  final String? errorMessage;
  final int failedCount;
  final VoidCallback? onDismissError;

  @override
  Widget build(BuildContext context) {
    return Material(
      child: Container(
        width: double.infinity,
        color: _backgroundColor,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Text(_message),
              ),
            ),
            if (errorMessage != null && onDismissError != null) ...[
              const SizedBox(width: 12),
              TextButton(
                onPressed: onDismissError,
                child: const Text('Dismiss'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String get _message {
    final error = errorMessage;
    if (error != null) {
      return error;
    }
    if (failedCount > 0) {
      final noun = failedCount == 1 ? 'change' : 'changes';
      return '$failedCount failed $noun';
    }
    if (conflictCount > 0) {
      final noun = conflictCount == 1 ? 'conflict' : 'conflicts';
      final verb = conflictCount == 1 ? 'needs' : 'need';
      return '$conflictCount $noun $verb review';
    }
    if (pendingCount > 0) {
      final noun = pendingCount == 1 ? 'change' : 'changes';
      return '$pendingCount pending $noun';
    }

    return 'All changes synced';
  }

  Color get _backgroundColor {
    if (errorMessage != null || failedCount > 0 || conflictCount > 0) {
      return const Color(0xFFFEE2E2);
    }
    if (pendingCount > 0) {
      return const Color(0xFFFEF3C7);
    }

    return const Color(0xFFDCFCE7);
  }
}
