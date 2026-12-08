import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/utils/format_pesos.dart';
import '../../../core/references/reference_label.dart';
import '../data/booking_store.dart';
import '../domain/rental_schedule.dart';
import 'booking_scope.dart';
import 'booking_source_gate.dart';
import 'widgets/booking_page.dart';
import 'rental_shop.dart';
import 'widgets/booking_summary.dart';
import 'widgets/reservation_countdown.dart';
import 'widgets/resume_payment_button.dart';
import 'widgets/booking_lifecycle_summary.dart';
import '../domain/local_booking.dart';
import '../../../app/router/app_router.dart';
import '../../emergency/presentation/emergency_controller.dart';
import '../../emergency/presentation/emergency_screen.dart';
import '../../navigation/presentation/navigation_screen.dart';
import '../../navigation/presentation/navigation_controller.dart';

final class BookingDetailsRouteArguments {
  const BookingDetailsRouteArguments(
    this.bookingId,
    this.emergency, {
    this.isDemo = false,
    this.navigation,
  });
  final String bookingId;
  final EmergencyController emergency;
  final NavigationController? navigation;
  final bool isDemo;
}

class BookingDetailsScreen extends StatefulWidget {
  const BookingDetailsScreen({
    super.key,
    required this.bookingId,
    this.isDemo = false,
    this.emergency,
    this.navigation,
  });
  final String bookingId;
  final bool isDemo;
  final EmergencyController? emergency;
  final NavigationController? navigation;

  @override
  State<BookingDetailsScreen> createState() => _BookingDetailsScreenState();
}

class _BookingDetailsScreenState extends State<BookingDetailsScreen>
    with WidgetsBindingObserver {
  BookingStore? _store;
  Timer? _timer;
  DateTime _now = DateTime.now();
  bool _foreground = true;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_store == null) {
      _store = BookingScope.read(context);
      _now = _store!.clock();
      _store!.addListener(_refresh);
      _syncTimer();
    }
  }

  void _syncTimer() {
    final booking = _store!.findById(widget.bookingId);
    if (!_foreground ||
        booking == null ||
        (booking.isHold && booking.bookingState != BookingState.active) ||
        !_now.isBefore(booking.draft.returnAt)) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
    }
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _now = _store!.clock());
    _syncTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _refresh();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _store?.removeListener(_refresh);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _back() {
    if (_leaving) return;
    _leaving = true;
    Navigator.of(context).pop();
  }

  String _remaining(Duration duration) {
    // Round up so a positive sub-minute interval never reads as zero remaining.
    final minutes =
        (duration.inMicroseconds + Duration.microsecondsPerMinute - 1) ~/
        Duration.microsecondsPerMinute;
    return '${minutes ~/ 1440}d ${(minutes ~/ 60) % 24}h ${minutes % 60}m';
  }

  @override
  Widget build(BuildContext context) {
    if (localBookingUnavailable(context)) {
      return const BackendBookingUnavailablePage();
    }
    // Always resolve current data by ID, including after a store reset.
    final booking = _store!.findById(widget.bookingId);
    if (booking == null) {
      return BookingPage(
        title: 'Booking details',
        isDemo: widget.isDemo,
        children: [
          const Icon(Icons.event_busy_outlined, size: 48),
          Text(
            'Booking Unavailable',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const Text('This local mock booking is no longer available.'),
          FilledButton(
            onPressed: _back,
            child: const Text(
              'Back to My Bookings',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }
    final schedule = RentalSchedule.evaluate(
      pickup: booking.draft.pickup,
      returnAt: booking.draft.returnAt,
      now: _now,
    );
    final scheduleIndicator = switch (schedule.phase) {
      SchedulePhase.pickupPending =>
        'Until scheduled pickup: ${_remaining(schedule.remaining)}',
      SchedulePhase.returnPending =>
        'Until scheduled return: ${_remaining(schedule.remaining)}',
      SchedulePhase.returnPassed => 'Scheduled return time has passed.',
    };
    final indicator = !booking.isHold
        ? scheduleIndicator
        : switch (booking.bookingState) {
            BookingState.active =>
              booking.rentalRemainingAt(_now) == Duration.zero
                  ? 'Rental return time has passed. Awaiting staff return confirmation.'
                  : 'Active rental remaining: ${_remaining(booking.rentalRemainingAt(_now))}',
            BookingState.completed =>
              'Rental countdown stopped. Return confirmed by staff.',
            _ => 'Rental countdown has not started. Pickup requires staff confirmation.',
          };
    return BookingPage(
      title: 'Booking details',
      isDemo: widget.isDemo,
      children: [
        ReferenceLabel(
          label: 'Reference',
          value: booking.referenceId,
          local: booking.isLocal,
          copyLabel: 'Copy booking reference',
        ),
        Text('Status: ${booking.status}'),
        if (booking.isHold) BookingLifecycleSummary(booking: booking),
        if (booking.isHold) ReservationCountdown(bookingId: booking.id),
        if (booking.isHold)
          ResumePaymentButton(
            bookingId: booking.id,
            isDemo: widget.isDemo,
            label: booking.awaitingPayment
                ? 'Resume Payment'
                : 'View payment details',
          ),
        if (widget.navigation != null && widget.emergency != null)
          OutlinedButton.icon(
            icon: const Icon(Icons.map_outlined),
            label: const Text('Open navigation'),
            onPressed: () {
              if (ModalRoute.of(context)?.isCurrent != true) return;
              Navigator.of(context).pushNamed(
                AppRouter.navigation,
                arguments: NavigationRouteArguments(
                  widget.navigation!,
                  widget.emergency!,
                  bookingReference: booking.id,
                  isDemo: widget.isDemo,
                ),
              );
            },
          ),
        if (widget.emergency != null)
          OutlinedButton.icon(
            icon: const Icon(Icons.sos),
            label: const Text('Emergency assistance'),
            onPressed: () {
              if (ModalRoute.of(context)?.isCurrent != true) return;
              Navigator.of(context).pushNamed(
                AppRouter.emergency,
                arguments: EmergencyRouteArguments(
                  widget.emergency!,
                  bookingReference: booking.id,
                  isDemo: widget.isDemo,
                ),
              );
            },
          ),
        const Text(
          'Mock data only. Not a real reservation, payment, approval, or vehicle handover.',
        ),
        const Text(rentalShopArrangement),
        const Text(rentalShopVisit),
        BookingSummary(draft: booking.draft, quote: booking.quote),
        Text('Category: ${booking.draft.vehicle.category}'),
        Text(
          'Illustrative daily rate: ${formatPesos(booking.draft.vehicle.dailyRatePesos)}',
        ),
        Text(indicator, style: Theme.of(context).textTheme.titleMedium),
        if (!booking.isHold)
          const Text(
            'Schedule only — based on local pickup and return times. No collection or return is confirmed. Refreshes each minute while this screen is open.',
          ),
      ],
    );
  }
}
