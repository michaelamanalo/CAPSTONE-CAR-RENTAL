import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ReferenceLabel extends StatelessWidget {
  const ReferenceLabel({
    super.key,
    required this.label,
    this.value,
    this.copyLabel,
    this.local = false,
  });
  final String label;
  final String? value, copyLabel;
  final bool local;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: Text('$label: ${value ?? 'Not assigned'}')),
          if (value != null)
            IconButton(
              tooltip: copyLabel ?? 'Copy $label',
              icon: const Icon(Icons.copy_outlined),
              onPressed: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: value!));
                  if (context.mounted) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(content: Text('Reference copied')),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Could not copy reference. Please try again.',
                        ),
                      ),
                    );
                  }
                }
              },
            ),
        ],
      ),
      if (local && value != null) const Text('Local demonstration reference'),
    ],
  );
}
