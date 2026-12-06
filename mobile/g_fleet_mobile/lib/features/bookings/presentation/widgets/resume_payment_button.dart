import 'package:flutter/material.dart';

import '../../../../app/router/app_router.dart';

class ResumePaymentButton extends StatelessWidget {
  const ResumePaymentButton({
    super.key,
    required this.bookingId,
    this.isDemo = false,
    this.label = 'Resume Payment',
  });
  final String bookingId;
  final bool isDemo;
  final String label;
  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: () {
      if (ModalRoute.of(context)?.isCurrent != true) return;
      Navigator.of(context).pushNamed(
        AppRouter.paymentInstructions,
        arguments: (bookingId: bookingId, isDemo: isDemo),
      );
    },
    child: Text(label),
  );
}
