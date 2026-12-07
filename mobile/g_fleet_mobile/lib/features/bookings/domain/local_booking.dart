import 'booking_draft.dart';
import 'rental_pricing.dart';

/// Legacy v1 snapshot/API projection. New logic uses bookingState/paymentStatus.
enum ReservationState {
  awaitingPayment,
  awaitingVerification,
  expired,
  approved,
  active,
  completed,
  cancelled,
  rejected,
}

enum BookingState {
  pending,
  approved,
  active,
  completed,
  cancelled,
  expired,
  rejected,
}

enum PaymentStatus {
  unpaid,
  submitted,
  verified,
  rejected;

  static const notSubmitted =
      unpaid; // Compatibility with Task 024.2.2 callers.
}

enum BookingEvent {
  receiptSubmitted,
  paymentVerified,
  paymentRejected,
  bookingApproved,
  pickupConfirmed,
  returnConfirmed,
  bookingRejected,
  cancelled,
  expired,
}

class ReceiptAttachment {
  const ReceiptAttachment({required this.fileName, required this.byteLength});
  final String fileName;
  final int byteLength;
}

/// Local prototype value; staff-originated events are simulated only by DEV fixtures.
class LocalBooking {
  const LocalBooking({
    required this.id,
    required this.draft,
    required this.quote,
    required this.createdAt,
    this.customerId,
    this.expiresAt,
    ReservationState state = ReservationState.awaitingPayment,
    this._bookingState,
    this._paymentStatus,
    this.receipt,
    this.receiptSubmittedAt,
    this.paymentReviewedAt,
    this.approvedAt,
    this.activatedAt,
    this.completedAt,
    this.closedAt,
    this.publicRejectionReason,
    this.referenceId,
    this.paymentReferenceId,
    this.isLocal = true,
  }) : _legacyState = state;
  final String id;
  final String? referenceId, paymentReferenceId;
  final bool isLocal;
  String get displayReference => referenceId ?? 'Not assigned';
  final BookingDraft draft;
  final RentalQuote quote;
  final DateTime createdAt;
  final String? customerId;
  final DateTime? expiresAt;
  final ReservationState _legacyState;
  final BookingState? _bookingState;
  final PaymentStatus? _paymentStatus;
  final ReceiptAttachment? receipt;
  final DateTime? receiptSubmittedAt,
      paymentReviewedAt,
      approvedAt,
      activatedAt,
      completedAt,
      closedAt;

  /// Only a customer-safe reason; internal administrative notes are not modeled.
  final String? publicRejectionReason;
  BookingState get bookingState =>
      _bookingState ??
      switch (_legacyState) {
        ReservationState.awaitingPayment ||
        ReservationState.awaitingVerification => BookingState.pending,
        ReservationState.expired => BookingState.expired,
        ReservationState.approved => BookingState.approved,
        ReservationState.active => BookingState.active,
        ReservationState.completed => BookingState.completed,
        ReservationState.cancelled => BookingState.cancelled,
        ReservationState.rejected => BookingState.rejected,
      };
  PaymentStatus get paymentStatus =>
      _paymentStatus ??
      (receiptSubmittedAt == null
          ? PaymentStatus.unpaid
          : PaymentStatus.submitted);
  ReservationState get state => switch (bookingState) {
    BookingState.pending =>
      paymentStatus == PaymentStatus.unpaid
          ? ReservationState.awaitingPayment
          : ReservationState.awaitingVerification,
    BookingState.expired => ReservationState.expired,
    BookingState.approved => ReservationState.approved,
    BookingState.active => ReservationState.active,
    BookingState.completed => ReservationState.completed,
    BookingState.cancelled => ReservationState.cancelled,
    BookingState.rejected => ReservationState.rejected,
  };
  bool get isHold => expiresAt != null;
  bool get awaitingPayment =>
      bookingState == BookingState.pending &&
      paymentStatus == PaymentStatus.unpaid;
  bool get isTerminal => const [
    BookingState.expired,
    BookingState.cancelled,
    BookingState.completed,
    BookingState.rejected,
  ].contains(bookingState);
  String get paymentLabel => switch (paymentStatus) {
    PaymentStatus.unpaid => 'Unpaid',
    PaymentStatus.submitted => 'Submitted',
    PaymentStatus.verified => 'Verified',
    PaymentStatus.rejected => 'Rejected',
  };
  String get bookingLabel =>
      '${bookingState.name[0].toUpperCase()}${bookingState.name.substring(1)}';
  String get status => !isHold
      ? 'Local mock'
      : switch (bookingState) {
          BookingState.pending => switch (paymentStatus) {
            PaymentStatus.unpaid => 'Awaiting payment',
            PaymentStatus.submitted => 'Awaiting payment verification',
            PaymentStatus.verified =>
              'Payment verified - awaiting booking approval',
            PaymentStatus.rejected => 'Payment rejected',
          },
          BookingState.approved => 'Booking confirmed',
          BookingState.active => 'Active rental',
          BookingState.completed => 'Completed',
          BookingState.cancelled => 'Cancelled',
          BookingState.expired => 'Reservation expired',
          BookingState.rejected =>
            paymentStatus == PaymentStatus.rejected
                ? 'Payment rejected'
                : 'Booking rejected',
        };
  bool blocksAt(DateTime now) =>
      isHold &&
      switch (bookingState) {
        BookingState.pending =>
          paymentStatus == PaymentStatus.submitted ||
              paymentStatus == PaymentStatus.verified ||
              (paymentStatus == PaymentStatus.unpaid &&
                  now.isBefore(expiresAt!)),
        BookingState.approved || BookingState.active => true,
        _ => false,
      };
  Duration remainingAt(DateTime now) => awaitingPayment && blocksAt(now)
      ? expiresAt!.difference(now)
      : Duration.zero;
  Duration rentalRemainingAt(DateTime now) =>
      bookingState == BookingState.active && now.isBefore(draft.returnAt)
      ? draft.returnAt.difference(now)
      : Duration.zero;
  DateTime get latestEventAt => [
    createdAt,
    receiptSubmittedAt,
    paymentReviewedAt,
    approvedAt,
    activatedAt,
    completedAt,
    closedAt,
  ].whereType<DateTime>().reduce((a, b) => a.isAfter(b) ? a : b);

  /// Central consistency check, also applied to restored snapshots.
  void validateLifecycle() {
    final pendingHistory =
        approvedAt != null ||
        activatedAt != null ||
        completedAt != null ||
        closedAt != null;
    if ((approvedAt != null && paymentStatus != PaymentStatus.verified) ||
        (activatedAt != null && approvedAt == null) ||
        (completedAt != null && activatedAt == null) ||
        (bookingState == BookingState.expired &&
            closedAt != null &&
            closedAt!.isBefore(expiresAt!))) {
      throw StateError('Invalid booking milestone history.');
    }
    if ((bookingState == BookingState.pending && pendingHistory) ||
        (bookingState == BookingState.approved &&
            (activatedAt != null || completedAt != null || closedAt != null)) ||
        (bookingState == BookingState.active &&
            (completedAt != null || closedAt != null)) ||
        (bookingState == BookingState.completed && closedAt != null) ||
        (bookingState == BookingState.expired &&
            (approvedAt != null ||
                activatedAt != null ||
                completedAt != null ||
                paymentReviewedAt != null)) ||
        (bookingState == BookingState.rejected &&
            (approvedAt != null ||
                activatedAt != null ||
                completedAt != null ||
                closedAt == null)) ||
        (bookingState == BookingState.cancelled &&
            (activatedAt != null || completedAt != null || closedAt == null)) ||
        ((paymentStatus == PaymentStatus.unpaid ||
                paymentStatus == PaymentStatus.submitted) &&
            paymentReviewedAt != null) ||
        (paymentStatus == PaymentStatus.rejected &&
            (bookingState != BookingState.rejected ||
                paymentReviewedAt == null)) ||
        (receiptSubmittedAt != null &&
            (!isHold || !receiptSubmittedAt!.isBefore(expiresAt!)))) {
      throw StateError('Contradictory booking event history.');
    }
    if ((bookingState == BookingState.pending &&
            paymentStatus == PaymentStatus.rejected) ||
        (const [
              BookingState.approved,
              BookingState.active,
              BookingState.completed,
            ].contains(bookingState) &&
            paymentStatus != PaymentStatus.verified) ||
        (bookingState == BookingState.expired &&
            paymentStatus != PaymentStatus.unpaid) ||
        (paymentStatus != PaymentStatus.unpaid &&
            (receipt == null || receiptSubmittedAt == null)) ||
        (paymentStatus == PaymentStatus.unpaid && receiptSubmittedAt != null) ||
        (paymentStatus == PaymentStatus.verified &&
            paymentReviewedAt == null) ||
        (bookingState == BookingState.approved && approvedAt == null) ||
        (bookingState == BookingState.active &&
            (approvedAt == null || activatedAt == null)) ||
        (bookingState == BookingState.completed &&
            (approvedAt == null ||
                activatedAt == null ||
                completedAt == null))) {
      throw StateError('Inconsistent booking/payment lifecycle.');
    }
    var previous = createdAt;
    for (final time in [
      receiptSubmittedAt,
      paymentReviewedAt,
      approvedAt,
      activatedAt,
      completedAt,
      closedAt,
    ].whereType<DateTime>()) {
      if (time.isBefore(previous)) {
        throw StateError('Booking event timestamps are out of order.');
      }
      previous = time;
    }
  }

  LocalBooking _copy({
    required ReceiptAttachment? receipt,
    BookingState? bookingState,
    PaymentStatus? paymentStatus,
    DateTime? submittedAt,
    DateTime? reviewedAt,
    DateTime? approvedAt,
    DateTime? activatedAt,
    DateTime? completedAt,
    DateTime? closedAt,
    String? reason,
    String? referenceId,
    String? paymentReferenceId,
  }) => LocalBooking(
    id: id,
    draft: draft,
    quote: quote,
    createdAt: createdAt,
    customerId: customerId,
    expiresAt: expiresAt,
    bookingState: bookingState ?? this.bookingState,
    paymentStatus: paymentStatus ?? this.paymentStatus,
    receipt: receipt,
    receiptSubmittedAt: submittedAt ?? receiptSubmittedAt,
    paymentReviewedAt: reviewedAt ?? paymentReviewedAt,
    approvedAt: approvedAt ?? this.approvedAt,
    activatedAt: activatedAt ?? this.activatedAt,
    completedAt: completedAt ?? this.completedAt,
    closedAt: closedAt ?? this.closedAt,
    publicRejectionReason: reason ?? publicRejectionReason,
    referenceId: referenceId ?? this.referenceId,
    paymentReferenceId: paymentReferenceId ?? this.paymentReferenceId,
    isLocal: isLocal,
  );
  LocalBooking withReferences({String? booking, String? payment}) => _copy(
    receipt: receipt,
    referenceId: booking,
    paymentReferenceId: payment,
  );
  LocalBooking withReceipt(ReceiptAttachment? value, {DateTime? submittedAt}) {
    if (!awaitingPayment) {
      throw StateError('Receipt changes are not allowed for this booking.');
    }
    final draft = _copy(receipt: value);
    return submittedAt == null
        ? draft
        : draft.transition(BookingEvent.receiptSubmitted, submittedAt);
  }

  LocalBooking expired() => bookingState == BookingState.expired
      ? this
      : transition(BookingEvent.expired, expiresAt!);

  /// Pure transition rules. No customer repository exposes staff-event mutation.
  LocalBooking transition(
    BookingEvent event,
    DateTime at, {
    String? publicReason,
  }) {
    if (!isHold || at.isBefore(latestEventAt) || isTerminal) {
      throw StateError('Invalid booking transition.');
    }
    LocalBooking? next;
    switch (event) {
      case BookingEvent.receiptSubmitted:
        if (awaitingPayment && receipt != null && at.isBefore(expiresAt!)) {
          next = _copy(
            receipt: receipt,
            paymentStatus: PaymentStatus.submitted,
            submittedAt: at,
          );
        }
      case BookingEvent.paymentVerified:
        if (bookingState == BookingState.pending &&
            paymentStatus == PaymentStatus.submitted) {
          next = _copy(
            receipt: receipt,
            paymentStatus: PaymentStatus.verified,
            reviewedAt: at,
          );
        }
      case BookingEvent.paymentRejected:
        if (bookingState == BookingState.pending &&
            paymentStatus == PaymentStatus.submitted) {
          next = _copy(
            receipt: receipt,
            bookingState: BookingState.rejected,
            paymentStatus: PaymentStatus.rejected,
            reviewedAt: at,
            closedAt: at,
            reason: publicReason,
          );
        }
      case BookingEvent.bookingApproved:
        if (bookingState == BookingState.pending &&
            paymentStatus == PaymentStatus.verified) {
          next = _copy(
            receipt: receipt,
            bookingState: BookingState.approved,
            approvedAt: at,
          );
        }
      case BookingEvent.pickupConfirmed:
        if (bookingState == BookingState.approved &&
            paymentStatus == PaymentStatus.verified) {
          next = _copy(
            receipt: receipt,
            bookingState: BookingState.active,
            activatedAt: at,
          );
        }
      case BookingEvent.returnConfirmed:
        if (bookingState == BookingState.active) {
          next = _copy(
            receipt: receipt,
            bookingState: BookingState.completed,
            completedAt: at,
          );
        }
      case BookingEvent.bookingRejected:
        if (bookingState == BookingState.pending) {
          next = _copy(
            receipt: receipt,
            bookingState: BookingState.rejected,
            closedAt: at,
            reason: publicReason,
          );
        }
      case BookingEvent.cancelled:
        if (bookingState == BookingState.pending ||
            bookingState == BookingState.approved) {
          next = _copy(
            receipt: receipt,
            bookingState: BookingState.cancelled,
            closedAt: at,
          );
        }
      case BookingEvent.expired:
        if (awaitingPayment && !at.isBefore(expiresAt!)) {
          next = _copy(
            receipt: receipt,
            bookingState: BookingState.expired,
            closedAt: at,
          );
        }
    }
    if (next == null) throw StateError('Invalid booking transition.');
    next.validateLifecycle();
    return next;
  }
}
