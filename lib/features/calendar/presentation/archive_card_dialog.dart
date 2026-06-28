import 'package:flutter/material.dart';

final class ArchiveCardDialog extends StatelessWidget {
  const ArchiveCardDialog({
    required this.title,
    required this.onConfirm,
    super.key,
  });

  final String title;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Archive event?'),
      content: Text('"$title" can be restored for 30 days.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: onConfirm, child: const Text('Archive')),
      ],
    );
  }
}
