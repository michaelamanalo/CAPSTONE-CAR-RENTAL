import 'package:flutter/material.dart';

import '../data/booking_store.dart';
import '../domain/booking_draft.dart';
import '../domain/local_booking.dart';
import 'booking_scope.dart';
import 'booking_source_gate.dart';
import 'widgets/booking_page.dart';
import 'widgets/booking_summary.dart';
import 'rental_shop.dart';
import 'payment_instructions_screen.dart';

class BookingReviewScreen extends StatefulWidget {
  const BookingReviewScreen({
    super.key,
    required this.draft,
    this.isDemo = false,
  });
  final BookingDraft draft;
  final bool isDemo;
  @override
  State<BookingReviewScreen> createState() => _BookingReviewScreenState();
}

class _BookingReviewScreenState extends State<BookingReviewScreen> {
  BookingStore? _store;
  int? _visitId;
  LocalBooking? _booking;
  String? _error;
  bool _leaving = false, _submitting = false;
  void _leave(bool confirmed) {
    if (_leaving || !mounted) return;
    _leaving = true;
    Navigator.of(context).pop(confirmed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_store == null) {
      _store = BookingScope.read(context);
      _store!.addListener(_refresh);
    }
    _visitId ??= _store!.visitId;
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _store?.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_booking != null || _submitting) return;
    setState(() => _submitting = true);
    try {
      final b = await _store!.confirm(widget.draft, visitId: _visitId!);
      if (mounted) {
        setState(() {
          _booking = b;
          _error = null;
        });
      }
    } on ArgumentError catch (e) {
      if (mounted) setState(() => _error = e.message.toString());
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (localBookingUnavailable(context)) {
      return const BackendBookingUnavailablePage();
    }
    if (_booking != null) {
      return PaymentInstructionsScreen(
        bookingId: _booking!.id,
        isDemo: widget.isDemo,
        onContinueLater: () => _leave(true),
      );
    }
    final invalid = BookingStore.validationError(widget.draft, _store!.clock());
    return BookingPage(
      title: 'Review booking',
      isDemo: widget.isDemo,
      children: [
        const Text(
          'Local prototype only. No actual reservation with the rental shop, payment, or staff approval is created.',
        ),
        const Text(rentalShopArrangement),
        const Text(rentalShopVisit),
        if (invalid == null) BookingSummary(draft: widget.draft),
        if (invalid == null)
          Text(
            _store!.availabilityError(widget.draft) ?? 'This rental schedule is available locally. Availability is checked again when you submit.',
          ),
        if (_error != null || invalid != null)
          Text(
            _error ?? invalid!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const Text(
          'Temporary estimate: each started 24-hour period at the sample daily rate. No extra fees.',
        ),
        OutlinedButton(
          onPressed: _submitting ? null : () => _leave(false),
          child: const Text('Edit Booking'),
        ),
        FilledButton(
          onPressed: invalid == null && !_submitting ? _confirm : null,
          child: Text(
            _submitting ? 'Saving reservation\u2026' : 'Confirm Mock Booking',
          ),
        ),
      ],
    );
  }
}
