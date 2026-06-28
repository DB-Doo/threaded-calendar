import 'package:flutter/material.dart';

final class EditCardSheet extends StatefulWidget {
  const EditCardSheet({
    required this.initialTitle,
    required this.onSave,
    super.key,
  });

  final String initialTitle;
  final ValueChanged<String> onSave;

  @override
  State<EditCardSheet> createState() => _EditCardSheetState();
}

final class _EditCardSheetState extends State<EditCardSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialTitle,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => widget.onSave(_controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
