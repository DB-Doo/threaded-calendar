import 'package:flutter/material.dart';

final class DeleteCardDialog extends StatelessWidget {
  const DeleteCardDialog({
    required this.title,
    required this.isGoogleBacked,
    required this.onConfirm,
    super.key,
  });

  final String title;
  final bool isGoogleBacked;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        isGoogleBacked ? 'Delete real Google Calendar event?' : 'Delete card?',
      ),
      content: Text(title),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: onConfirm, child: const Text('Delete')),
      ],
    );
  }
}
