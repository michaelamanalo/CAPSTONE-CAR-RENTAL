import 'dart:typed_data';

import '../../../core/references/reference_label.dart';

import 'package:flutter/material.dart';

import '../data/booking_store.dart';
import '../data/receipt_files.dart';
import '../domain/local_booking.dart';
import '../domain/payment_instructions.dart';
import 'booking_scope.dart';
import 'booking_source_gate.dart';
import 'rental_shop.dart';
import 'widgets/booking_page.dart';
import 'widgets/booking_summary.dart';
import 'widgets/reservation_countdown.dart';
import 'widgets/booking_lifecycle_summary.dart';

class PaymentInstructionsScreen extends StatefulWidget {
  const PaymentInstructionsScreen({
    super.key,
    required this.bookingId,
    this.isDemo = false,
    this.instructions = const PaymentInstructions(),
    this.picker,
    this.onContinueLater,
  });
  final String bookingId;
  final bool isDemo;
  final PaymentInstructions instructions;
  final ReceiptPicker? picker;
  final VoidCallback? onContinueLater;
  @override
  State<PaymentInstructionsScreen> createState() =>
      _PaymentInstructionsScreenState();
}

class _PaymentInstructionsScreenState extends State<PaymentInstructionsScreen> {
  BookingStore? _store;
  late int _visit;
  bool _busy = false, _leaving = false;
  String? _error, _previewName;
  Future<Uint8List>? _preview;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_store == null) {
      _store = BookingScope.read(context);
      _visit = _store!.visitId;
      _store!.addListener(_refresh);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _store?.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _action(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ReceiptFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Receipt action could not be completed. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _select() => _action(() async {
    final source = await (widget.picker ?? GalleryReceiptPicker()).pick();
    if (source == null || !mounted) return;
    await _store!.selectReceipt(widget.bookingId, source, visitId: _visit);
  });
  void _continue() {
    if (_busy || _leaving) return;
    _leaving = true;
    if (widget.onContinueLater != null) {
      widget.onContinueLater!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (localBookingUnavailable(context)) {
      return const BackendBookingUnavailablePage();
    }
    final b = _store!.findById(widget.bookingId);
    if (b == null || !b.isHold) {
      return BookingPage(
        title: 'Payment instructions',
        isDemo: widget.isDemo,
        children: const [
          Text(
            'Booking unavailable. Open a saved reservation from My Bookings.',
          ),
        ],
      );
    }
    final development = b.id.startsWith('DEV-');
    final open = b.awaitingPayment && !development;
    final submitted = b.receiptSubmittedAt != null;
    if (!development && b.receipt?.fileName != _previewName) {
      _previewName = b.receipt?.fileName;
      _preview = b.receipt == null
          ? null
          : _store!.receiptPreview(b.id, visitId: _visit);
    }
    return PopScope<Object?>(
      canPop: !_busy && widget.onContinueLater == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_busy) _continue();
      },
      child: BookingPage(
        title: 'Payment instructions',
        isDemo: widget.isDemo,
        children: [
          const Text('Mock booking saved'),
          ReferenceLabel(
            label: 'Reference',
            value: b.referenceId,
            local: b.isLocal,
            copyLabel: 'Copy booking reference',
          ),
          if (b.paymentReferenceId != null)
            ReferenceLabel(
              label: 'Payment reference',
              value: b.paymentReferenceId,
              local: b.isLocal,
              copyLabel: 'Copy payment reference',
            ),
          Text('Status: ${b.status}'),
          BookingLifecycleSummary(booking: b),
          if (submitted) Text('Payment status: ${b.paymentLabel}'),
          if (development)
            const Text(
              'Development lifecycle fixture only. No real receipt file or staff event.',
            ),
          BookingSummary(draft: b.draft, quote: b.quote),
          ReservationCountdown(bookingId: b.id),
          if (open) ...[
            const Text(
              'Complete your payment and submit a screenshot of your payment receipt before your reservation expires.',
            ),
            const Text(
              'DEMONSTRATION ONLY. No actual SGT payment accounts are configured. Do not send money using these demonstration details.',
            ),
            for (final method in widget.instructions.methods.entries) ...[
              Text(method.key, style: Theme.of(context).textTheme.titleMedium),
              Text(method.value),
            ],
            const Text(rentalShopArrangement),
            const Text('For physical payment: $rentalShopVisit'),
            const Text(
              'G-FLEET displays instructions only. Any actual payment takes place outside the app. Selecting a receipt does not submit it.',
            ),
          ],
          if (b.state == ReservationState.expired) ...[
            const Text(
              'This reservation has expired. Payment receipts can no longer be submitted for this booking.',
            ),
            const Text(
              'If you have already made a payment, please contact SGT Car Rentals for assistance.',
            ),
          ],
          if (b.bookingState == BookingState.pending &&
              b.paymentStatus == PaymentStatus.submitted)
            const Text(
              'Payment receipt submitted. Awaiting verification by SGT. This does not confirm payment or approve your booking.',
            ),
          if (b.receipt != null) ...[
            Text(
              submitted
                  ? 'Submitted receipt'
                  : 'Selected receipt draft (saved on this device)',
            ),
            if (!development)
              FutureBuilder<Uint8List>(
                future: _preview,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text(
                      'Saved receipt preview is unavailable. Before submission, select the image again.',
                    );
                  }
                  if (!snapshot.hasData) return const LinearProgressIndicator();
                  return Image.memory(
                    snapshot.data!,
                    height: 220,
                    cacheWidth: 800,
                    fit: BoxFit.contain,
                    semanticLabel: 'Payment receipt preview',
                    errorBuilder: (_, _, _) =>
                        const Text('Receipt preview cannot be opened.'),
                  );
                },
              ),
          ],
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_busy) const LinearProgressIndicator(),
          if (open) ...[
            const Text(
              'JPEG or PNG only. Maximum 5 MiB. The receipt is stored privately on this device.',
            ),
            OutlinedButton(
              onPressed: _busy ? null : _select,
              child: Text(
                b.receipt == null
                    ? 'Select receipt image'
                    : 'Replace receipt image',
              ),
            ),
            if (b.receipt != null)
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _action(
                        () => _store!.removeReceipt(b.id, visitId: _visit),
                      ),
                child: const Text('Remove receipt image'),
              ),
          ],
          FilledButton(
            onPressed: !open || _busy || b.receipt == null
                ? null
                : () => _action(() async {
                    await _store!.submitReceipt(b.id, visitId: _visit);
                  }),
            child: Text(
              _busy ? 'Saving receipt...' : 'Submit proof of payment',
            ),
          ),
          OutlinedButton(
            onPressed: _busy ? null : _continue,
            child: const Text('Continue later'),
          ),
          FilledButton(
            onPressed: _busy ? null : _continue,
            child: const Text('View My Bookings'),
          ),
        ],
      ),
    );
  }
}
