import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/router/app_router.dart';
import '../../../../core/utils/format_pesos.dart';
import '../../../../core/references/reference_label.dart';
import '../../domain/local_booking.dart';
import '../rental_shop.dart';
import 'booking_summary.dart';
import 'reservation_countdown.dart';
import 'resume_payment_button.dart';
import 'booking_lifecycle_summary.dart';
import '../../../emergency/presentation/emergency_controller.dart';
import '../booking_details_screen.dart';
import '../../../navigation/presentation/navigation_controller.dart';

class BookingCard extends StatelessWidget {
  const BookingCard({
    super.key,
    required this.booking,
    this.isDemo = false,
    this.emergency,
    this.navigation,
    this.onCreateReservation,
  });
  final LocalBooking booking;
  final bool isDemo;
  final EmergencyController? emergency;
  final NavigationController? navigation;
  final VoidCallback? onCreateReservation;

  void _openDetails(BuildContext context) {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pushNamed(
      AppRouter.bookingDetails,
      arguments: emergency == null
          ? (bookingId: booking.id, isDemo: kDebugMode && isDemo)
          : BookingDetailsRouteArguments(
              booking.id,
              emergency!,
              navigation: navigation,
              isDemo: kDebugMode && isDemo,
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => _openDetails(context),
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.fieldSpacing),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppTheme.smallSpacing,
            children: [
              ReferenceLabel(
                label: 'Reference',
                value: booking.referenceId,
                local: booking.isLocal,
                copyLabel: 'Copy booking reference',
              ),
              Text(
                booking.draft.vehicle.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text('Pickup: ${scheduleLabel(context, booking.draft.pickup)}'),
              Text('Return: ${scheduleLabel(context, booking.draft.returnAt)}'),
              Text('Estimated total: ${formatPesos(booking.quote.totalPesos)}'),
              const Text(rentalShopArrangement),
              Text('Status: ${booking.status}'),
              if (booking.isHold) BookingLifecycleSummary(booking: booking),
              if (booking.bookingState == BookingState.active)
                const Text('View remaining rental time in booking details.'),
              if (booking.bookingState == BookingState.expired &&
                  onCreateReservation != null)
                OutlinedButton(
                  onPressed: onCreateReservation,
                  child: const Text('Create a new reservation'),
                ),
              if (booking.isHold) ReservationCountdown(bookingId: booking.id),
              if (booking.isHold && booking.awaitingPayment)
                ResumePaymentButton(bookingId: booking.id, isDemo: isDemo),
              if (booking.isHold && booking.receiptSubmittedAt != null)
                ResumePaymentButton(
                  bookingId: booking.id,
                  isDemo: isDemo,
                  label: 'View submitted receipt',
                ),
              const Text('Not a real reservation.'),
              Text(
                'View booking details',
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppTheme.redOnDark
                      : AppTheme.racingRed,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
