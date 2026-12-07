import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/booking_store.dart';
import '../../domain/local_booking.dart';
import '../booking_scope.dart';

/// The timer only refreshes the view; the saved deadline determines remaining time.
class ReservationCountdown extends StatefulWidget {
  const ReservationCountdown({super.key, required this.bookingId});
  final String bookingId;
  @override
  State<ReservationCountdown> createState() => _ReservationCountdownState();
}

class _ReservationCountdownState extends State<ReservationCountdown>
    with WidgetsBindingObserver {
  BookingStore? _store;
  Timer? _timer;
  bool _foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = BookingScope.read(context);
    _syncTimer();
  }

  void _syncTimer() {
    final b = _store?.findById(widget.bookingId);
    if (!_foreground ||
        b == null ||
        !b.awaitingPayment ||
        !b.blocksAt(_store!.clock())) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
    }
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {});
    _store!.refresh().catchError((Object _) {});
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
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = _store!.findById(widget.bookingId);
    if (b == null || !b.isHold) return const SizedBox.shrink();
    if (b.bookingState == BookingState.pending &&
        b.paymentStatus == PaymentStatus.submitted) {
      return const Text(
        'Receipt submitted. Payment countdown stopped while awaiting verification.',
      );
    }
    if (!b.awaitingPayment && b.bookingState != BookingState.expired) {
      return const SizedBox.shrink();
    }
    if (!b.blocksAt(_store!.clock())) {
      return const Text(
        'Reservation expired. Request a new reservation; availability will be checked again.',
      );
    }
    final duration = b.remainingAt(_store!.clock());
    final seconds =
        (duration.inMicroseconds + Duration.microsecondsPerSecond - 1) ~/
        Duration.microsecondsPerSecond;
    String pad(int value) => value.toString().padLeft(2, '0');
    final time =
        '${pad(seconds ~/ 3600)}:${pad((seconds ~/ 60) % 60)}:${pad(seconds % 60)}';
    return Text(
      'Your reservation expires in $time. Please submit your proof of payment before the reservation expires.',
    );
  }
}
