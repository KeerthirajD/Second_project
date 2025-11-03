// lib/widgets/cash_payment_dialog.dart
import 'package:flutter/material.dart';

/// Shows a simple cash payment dialog and returns the entered amount (double)
/// or null if the user cancelled.
Future<double?> showCashPaymentDialog(
  BuildContext context, {
  required String invoiceNumber,
  required double maxAmount,
  String? initialText,
}) {
  final controller = TextEditingController(text: initialText ?? (maxAmount > 0 ? maxAmount.toStringAsFixed(0) : '0'));
  return showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Cash payment — $invoiceNumber'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Max allowed: ₹${maxAmount.toStringAsFixed(2)}', style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Enter amount',
              hintText: '0',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () {
            final v = double.tryParse(controller.text.trim());
            Navigator.pop(ctx, v);
          },
          child: const Text('Apply'),
        ),
      ],
    ),
  );
}
