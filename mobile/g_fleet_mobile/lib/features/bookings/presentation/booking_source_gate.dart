import 'package:flutter/material.dart';

import '../../../core/data/customer_data_source.dart';
import '../../../core/widgets/placeholder_page.dart';
import '../../auth/customer_auth_scope.dart';
import 'booking_scope.dart';

bool localBookingUnavailable(BuildContext context) =>
    CustomerAuthScope.maybeOf(context)?.identity?.isBackend == true ||
    context
            .dependOnInheritedWidgetOfExactType<BookingScope>()
            ?.notifier
            ?.localOperationsAvailable ==
        false;

class BookingSourceGate extends StatelessWidget {
  const BookingSourceGate({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => localBookingUnavailable(context)
      ? const BackendBookingUnavailablePage()
      : child;
}

class BackendBookingUnavailablePage extends StatelessWidget {
  const BackendBookingUnavailablePage({super.key});
  @override
  Widget build(BuildContext context) => const PlaceholderPage(
    title: 'Booking service unavailable',
    message: backendBookingUnavailable,
  );
}
