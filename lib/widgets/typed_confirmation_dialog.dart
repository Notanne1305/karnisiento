import 'package:flutter/material.dart';

class TypedConfirmationDialog extends StatefulWidget {
  const TypedConfirmationDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.acceptedValues,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final List<String> acceptedValues;

  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required List<String> acceptedValues,
  }) async =>
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => TypedConfirmationDialog(
          title: title,
          message: message,
          confirmLabel: confirmLabel,
          acceptedValues: acceptedValues,
        ),
      ) ??
      false;

  @override
  State<TypedConfirmationDialog> createState() =>
      _TypedConfirmationDialogState();
}

class _TypedConfirmationDialogState extends State<TypedConfirmationDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _isConfirmed {
    final entered = _controller.text.trim().toLowerCase();
    return entered.isNotEmpty &&
        widget.acceptedValues.any(
          (value) => value.trim().toLowerCase() == entered,
        );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.message),
        const SizedBox(height: 8),
        Text(
          widget.acceptedValues.join(' or '),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name or ID'),
          onChanged: (_) => setState(() {}),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _isConfirmed ? () => Navigator.pop(context, true) : null,
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}
