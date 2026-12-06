import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_persistence.dart';
import 'package:g_fleet_mobile/features/bookings/data/receipt_files.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';

import 'booking_store_test.dart' show exampleDraft;
import 'reservation_hold_test.dart' show PausedPersistence;
import 'payment_test_support.dart';

class DelayedPaymentPersistence implements BookingPersistence {
  final delegate = PreferencesBookingPersistence();
  final writing = Completer<void>(), release = Completer<void>();
  bool paused = false;
  @override
  Future<List<LocalBooking>> read() => delegate.read();
  @override
  Future<void> write(List<LocalBooking> bookings) async {
    if (paused) {
      if (!writing.isCompleted) writing.complete();
      await release.future;
    }
    await delegate.write(bookings);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;
  late MemoryReceiptFiles files;
  late BookingStore store;
  late LocalBooking b;
  late Uint8List png;
  late XFile source;
  setUp(() async {
    now = DateTime.utc(2039);
    png = await receiptPng();
    source = XFile.fromData(png, name: 'receipt.png', path: 'receipt.png');
    files = MemoryReceiptFiles(png);
    store = BookingStore(
      clock: () => now,
      receiptFiles: files,
      persistence: PreferencesBookingPersistence(),
    );
    store.startVisit(customerId: 'owner-a');
    b = await store.confirm(exampleDraft(), visitId: store.visitId);
  });
  tearDown(() => store.dispose());
  Future<LocalBooking> select() =>
      store.selectReceipt(b.id, source, visitId: store.visitId);
  Future<LocalBooking> submit() =>
      store.submitReceipt(b.id, visitId: store.visitId);

  test('receipt submission has an explicit unverified reservation state', () {
    expect(
      ReservationState.values.map((s) => s.name),
      contains('awaitingVerification'),
    );
  });
  test('draft is attached to saved booking without extending deadline or submitting', () async {
    final selected = await select();
    expect(selected.receipt, isNotNull);
    expect(selected.paymentStatus, PaymentStatus.notSubmitted);
    expect(selected.state, ReservationState.awaitingPayment);
    expect(selected.expiresAt, b.expiresAt);
    expect(store.bookings, hasLength(1));
    expect(await store.receiptPreview(b.id, visitId: store.visitId), png);
  });
  test(
    'replace and remove persist drafts and delete superseded private copies',
    () async {
      final first = await select();
      final second = await select();
      expect(second.receipt!.fileName, isNot(first.receipt!.fileName));
      expect(files.files, hasLength(1));
      await store.removeReceipt(b.id, visitId: store.visitId);
      expect(store.findById(b.id)!.receipt, isNull);
      expect(files.files, isEmpty);
      final persisted = await PreferencesBookingPersistence().read();
      expect(persisted.single.receipt, isNull);
    },
  );
  test('valid submission records Submitted and Awaiting Payment Verification without approval', () async {
    await select();
    now = now.add(const Duration(minutes: 20));
    final submitted = await submit();
    expect(submitted.paymentStatus, PaymentStatus.submitted);
    expect(submitted.state, ReservationState.awaitingVerification);
    expect(submitted.status, 'Awaiting payment verification');
    expect(submitted.receiptSubmittedAt, now);
    expect(submitted.expiresAt, b.expiresAt);
    expect(submitted.remainingAt(now), Duration.zero);
    expect(submitted.status.toLowerCase(), isNot(contains('approved')));
    now = b.expiresAt!.add(const Duration(days: 1));
    await store.refresh();
    expect(store.findById(b.id)!.state, ReservationState.awaitingVerification);
    expect(
      store.availabilityError(exampleDraft()),
      contains('temporarily reserved'),
    );
    store.startVisit(customerId: 'owner-b');
    await expectLater(
      store.confirm(exampleDraft(), visitId: store.visitId),
      throwsStateError,
    );
  });
  test(
    'concurrent submission taps return original timestamp and never duplicate',
    () async {
      await select();
      final submitted = await Future.wait(List.generate(8, (_) => submit()));
      expect(submitted.map((v) => v.receiptSubmittedAt).toSet(), hasLength(1));
      now = b.expiresAt!.add(const Duration(hours: 2));
      expect(
        (await submit()).receiptSubmittedAt,
        submitted.first.receiptSubmittedAt,
      );
      expect(store.bookings, hasLength(1));
      await expectLater(select(), throwsStateError);
      await expectLater(
        store.removeReceipt(b.id, visitId: store.visitId),
        throwsStateError,
      );
    },
  );
  test('missing receipt cannot submit', () async {
    await expectLater(submit(), throwsA(isA<ReceiptFailure>()));
    expect(store.findById(b.id)!.receiptSubmittedAt, isNull);
  });
  test(
    'exact deadline rejects submission and preserves expired history',
    () async {
      await select();
      now = b.expiresAt!;
      await expectLater(submit(), throwsStateError);
      expect(store.bookings.single.state, ReservationState.expired);
      expect(store.bookings.single.receiptSubmittedAt, isNull);
      expect(store.availabilityError(exampleDraft()), isNull);
    },
  );
  test('expiry during copying rejects selection and cleans the unused private copy', () async {
    files.beforeImport = () async {
      now = b.expiresAt!;
    };
    await expectLater(select(), throwsStateError);
    expect(store.bookings.single.state, ReservationState.expired);
    expect(store.bookings.single.receipt, isNull);
    expect(files.files, isEmpty);
  });
  test('expiry during final image validation rejects submission', () async {
    await select();
    files.beforeRead = () async {
      now = b.expiresAt!;
    };
    await expectLater(submit(), throwsStateError);
    expect(store.bookings.single.state, ReservationState.expired);
    expect(
      (await PreferencesBookingPersistence().read()).single.state,
      ReservationState.expired,
    );
  });
  test(
    'new app store restores draft, original deadline and later submitted state',
    () async {
      final draft = await select();
      now = now.add(const Duration(minutes: 15));
      final restarted = BookingStore(
        clock: () => now,
        receiptFiles: files,
        persistence: PreferencesBookingPersistence(),
      );
      addTearDown(restarted.dispose);
      restarted.startVisit(customerId: 'owner-a');
      await restarted.refresh();
      expect(restarted.bookings.single.expiresAt, b.expiresAt);
      expect(
        restarted.bookings.single.remainingAt(now),
        const Duration(minutes: 45),
      );
      expect(
        restarted.bookings.single.receipt!.fileName,
        draft.receipt!.fileName,
      );
      await restarted.submitReceipt(b.id, visitId: restarted.visitId);
      final third = BookingStore(
        clock: () => b.expiresAt!.add(const Duration(days: 2)),
        receiptFiles: files,
        persistence: PreferencesBookingPersistence(),
      );
      addTearDown(third.dispose);
      third.startVisit(customerId: 'owner-a');
      await third.refresh();
      expect(
        third.bookings.single.state,
        ReservationState.awaitingVerification,
      );
      expect(await third.receiptPreview(b.id, visitId: third.visitId), png);
    },
  );
  test(
    'another customer cannot select, preview, remove or submit owner receipt',
    () async {
      await select();
      store.startVisit(customerId: 'owner-b');
      expect(store.findById(b.id), isNull);
      await expectLater(
        store.selectReceipt(b.id, source, visitId: store.visitId),
        throwsStateError,
      );
      await expectLater(
        store.receiptPreview(b.id, visitId: store.visitId),
        throwsStateError,
      );
      await expectLater(
        store.removeReceipt(b.id, visitId: store.visitId),
        throwsStateError,
      );
      await expectLater(submit(), throwsStateError);
    },
  );
  test('customer change during image copying cannot attach to either current customer', () async {
    files.beforeImport = () async {
      store.startVisit(customerId: 'owner-b');
    };
    final visit = store.visitId;
    await expectLater(
      store.selectReceipt(b.id, source, visitId: visit),
      throwsStateError,
    );
    expect(files.files, isEmpty);
    store.startVisit(customerId: 'owner-a');
    expect(store.bookings.single.receipt, isNull);
  });
  test('failed submission save leaves draft retryable and no false submitted state', () async {
    final disk = PausedPersistence();
    disk.release.complete();
    final other = BookingStore(
      clock: () => now,
      receiptFiles: files,
      persistence: disk,
    );
    addTearDown(other.dispose);
    other.startVisit(customerId: 'owner-a');
    final booking = await other.confirm(exampleDraft(), visitId: other.visitId);
    await other.selectReceipt(booking.id, source, visitId: other.visitId);
    disk.fail = true;
    await expectLater(
      other.submitReceipt(booking.id, visitId: other.visitId),
      throwsStateError,
    );
    expect(other.bookings.single.state, ReservationState.awaitingPayment);
    expect(other.bookings.single.receiptSubmittedAt, isNull);
    disk.fail = false;
    expect(
      (await other.submitReceipt(
        booking.id,
        visitId: other.visitId,
      )).paymentStatus,
      PaymentStatus.submitted,
    );
  });

  for (final operation in ['select', 'remove', 'submit']) {
    test(
      'expiry while $operation metadata is saving cannot resurrect booking',
      () async {
        final disk = DelayedPaymentPersistence();
        final other = BookingStore(
          clock: () => now,
          receiptFiles: files,
          persistence: disk,
        );
        addTearDown(other.dispose);
        other.startVisit(customerId: 'owner-a');
        final booking = await other.confirm(
          exampleDraft(),
          visitId: other.visitId,
        );
        await other.selectReceipt(booking.id, source, visitId: other.visitId);
        disk.paused = true;
        final pending = switch (operation) {
          'select' => other.selectReceipt(
            booking.id,
            source,
            visitId: other.visitId,
          ),
          'remove' => other.removeReceipt(booking.id, visitId: other.visitId),
          _ => other.submitReceipt(booking.id, visitId: other.visitId),
        };
        final rejected = expectLater(pending, throwsStateError);
        await disk.writing.future;
        now = booking.expiresAt!;
        expect(other.findById(booking.id)!.state, ReservationState.expired);
        disk.release.complete();
        await rejected;
        expect(other.findById(booking.id)!.state, ReservationState.expired);
        expect(other.findById(booking.id)!.receiptSubmittedAt, isNull);
        expect((await disk.read()).single.state, ReservationState.expired);
        expect(other.availabilityError(exampleDraft()), isNull);
      },
    );
  }
  test('decode size bounds both portrait and landscape dimensions without upscaling', () {
    for (final dimensions in [
      (32, 100000),
      (100000, 32),
      (4, 4),
      (1920, 1080),
    ]) {
      final size = ReceiptValidator.decodeSize(dimensions.$1, dimensions.$2);
      expect(size.width, inInclusiveRange(1, 512));
      expect(size.height, inInclusiveRange(1, 512));
      expect(size.width, lessThanOrEqualTo(dimensions.$1));
      expect(size.height, lessThanOrEqualTo(dimensions.$2));
    }
  });
  group('private receipt files', () {
    late Directory root;
    late PrivateReceiptFiles privateFiles;
    setUp(() async {
      root = await Directory.systemTemp.createTemp('g_fleet_receipt_test_');
      privateFiles = PrivateReceiptFiles(directory: () async => root);
    });
    tearDown(() async {
      final prefix =
          '${Directory.systemTemp.absolute.path}${Platform.pathSeparator}g_fleet_receipt_test_';
      if (!root.absolute.path.startsWith(prefix)) {
        throw StateError('Invalid test cleanup target');
      }
      await root.delete(recursive: true);
    });
    test(
      'copies valid PNG privately and survives deletion of picker source',
      () async {
        final temp = File('${root.path}/source.png');
        await temp.writeAsBytes(png);
        final receipt = await privateFiles.importImage(XFile(temp.path));
        await temp.delete();
        expect(PrivateReceiptFiles.validName(receipt.fileName), isTrue);
        expect(await privateFiles.read(receipt), png);
        await privateFiles.delete(receipt);
        await expectLater(
          privateFiles.read(receipt),
          throwsA(isA<ReceiptFailure>()),
        );
      },
    );
    test(
      'accepts JPEG content and normalizes a case-insensitive JPEG extension',
      () async {
        final jpeg = base64Decode(
          '/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsNFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBT/wAARCAACAAIDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD8tNW1a+1/Vb3U9TvbjUdSvZnubq8u5WlmnldizyO7ElmZiSWJJJJJooooA//Z',
        );
        final saved = await privateFiles.importImage(
          XFile.fromData(jpeg, path: 'synthetic.JPEG'),
        );
        expect(saved.fileName.endsWith('.jpg'), isTrue);
        expect(await privateFiles.read(saved), jpeg);
      },
    );
    for (final name in ['receipt.gif', 'receipt.pdf', 'receipt.jpg']) {
      test('rejects unsupported or content-mismatched $name', () async {
        await expectLater(
          privateFiles.importImage(XFile.fromData(png, name: name, path: name)),
          throwsA(isA<ReceiptFailure>()),
        );
      });
    }
    test('rejects corrupt image even with PNG header', () async {
      final bad = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 0, 0]);
      await expectLater(
        privateFiles.importImage(
          XFile.fromData(bad, name: 'receipt.png', path: 'receipt.png'),
        ),
        throwsA(isA<ReceiptFailure>()),
      );
    });
    test('rejects oversized and empty receipts', () async {
      final capped = PrivateReceiptFiles(
        directory: () async => root,
        policy: ReceiptPolicy(maxBytes: png.length - 1),
      );
      await expectLater(
        capped.importImage(source),
        throwsA(isA<ReceiptFailure>()),
      );
      await expectLater(
        privateFiles.importImage(
          XFile.fromData(Uint8List(0), name: 'empty.png', path: 'empty.png'),
        ),
        throwsA(isA<ReceiptFailure>()),
      );
    });
    test(
      'rejects excessive image dimensions before decoding a frame',
      () async {
        final bounded = PrivateReceiptFiles(
          directory: () async => root,
          policy: const ReceiptPolicy(maxPixels: 1),
        );
        await expectLater(
          bounded.importImage(source),
          throwsA(isA<ReceiptFailure>()),
        );
      },
    );
    test(
      'refuses traversal references and missing or changed copies',
      () async {
        await expectLater(
          privateFiles.read(
            const ReceiptAttachment(fileName: '../source.png', byteLength: 10),
          ),
          throwsA(isA<ReceiptFailure>()),
        );
        final receipt = await privateFiles.importImage(source);
        await expectLater(
          privateFiles.read(
            ReceiptAttachment(fileName: receipt.fileName, byteLength: 1),
          ),
          throwsA(isA<ReceiptFailure>()),
        );
      },
    );
  });
}
