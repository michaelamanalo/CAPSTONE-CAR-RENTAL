import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_fleet_mobile/core/references/sgt_reference.dart';
import 'package:g_fleet_mobile/core/references/local_reference_registry.dart';
import 'package:g_fleet_mobile/features/home/data/sample_vehicles.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('all entity standards preserve approved case and minimum widths', () {
    const expected = {
      ReferenceKind.administrator: 'SGT-Admin-0001',
      ReferenceKind.staff: 'SGT-Staff-0001',
      ReferenceKind.customer: 'SGT-Customer-00001',
      ReferenceKind.booking: 'SGT-Booking-00001',
      ReferenceKind.payment: 'SGT-Payment-00001',
      ReferenceKind.sos: 'SGT-SOS-00001',
      ReferenceKind.alert: 'SGT-Alert-00001',
      ReferenceKind.geofence: 'SGT-Geofence-00001',
      ReferenceKind.report: 'SGT-Report-00001',
    };
    for (final entry in expected.entries) {
      expect(SgtReference.format(entry.key, 1), entry.value);
      expect(SgtReference.isValid(entry.value), isTrue);
      expect(
        SgtReference.format(entry.key, 1234567),
        '${entry.value.substring(0, entry.value.lastIndexOf('-'))}-1234567',
      );
    }
    for (final category in sampleVehicleCategories) {
      expect(
        SgtReference.format(
          ReferenceKind.vehicle,
          1,
          vehicleCategory: category,
        ),
        'SGT-$category-00001',
      );
    }
    expect(sampleVehicleCategories, ['Sedan', 'SUV', 'MPV']);
    for (final category in ['Van', 'Pickup', 'Hatchback']) {
      expect(SgtReference.isValid('SGT-$category-00001'), isTrue);
      expect(
        () => SgtReference.format(
          ReferenceKind.vehicle,
          1,
          vehicleCategory: category,
        ),
        throwsArgumentError,
      );
    }
  });
  test('invalid case, widths, zero, model and personal names are rejected', () {
    for (final value in [
      'sgt-SOS-00001',
      'SGT-suv-00001',
      'SGT-Staff-001',
      'SGT-Booking-0001',
      'SGT-SOS-00000',
      'SGT-Fortuner-00001',
      'SGT-JohnSmith-00001',
      ' SGT-SOS-00001',
      'SGT-SOS--00001',
    ]) {
      expect(SgtReference.isValid(value), isFalse, reason: value);
    }
    expect(
      () => SgtReference.format(ReferenceKind.customer, 0),
      throwsArgumentError,
    );
    expect(
      () => SgtReference.format(ReferenceKind.customer, -1),
      throwsArgumentError,
    );
    expect(SgtReference.readOptional(null, ReferenceKind.customer), isNull);
    expect(
      () => SgtReference.readOptional('SGT-Booking-00001', ReferenceKind.sos),
      throwsFormatException,
    );
  });
  test(
    'concurrent duplicate calls share bindings; distinct calls stay unique',
    () async {
      final registry = LocalReferenceRegistry();
      final same = await Future.wait(
        List.generate(20, (_) => registry.assign(ReferenceKind.booking, 'one')),
      );
      expect(same.toSet(), {'SGT-Booking-00005'});
      final distinct = await Future.wait(
        List.generate(
          30,
          (i) => registry.assign(ReferenceKind.booking, 'booking-$i'),
        ),
      );
      expect(distinct.toSet(), hasLength(30));
      expect(distinct.first, 'SGT-Booking-00006');
      expect(distinct.last, 'SGT-Booking-00035');
    },
  );
  test(
    'restart preserves assignments and monotonic sequence across gaps',
    () async {
      final registry = LocalReferenceRegistry();
      final first = await registry.assign(ReferenceKind.customer, 'internal-a');
      expect(first, 'SGT-Customer-00002');
      await registry.assign(
        ReferenceKind.customer,
        'imported',
        existingReference: 'SGT-Customer-01000',
      );
      final recreated = LocalReferenceRegistry();
      expect(
        await recreated.assign(ReferenceKind.customer, 'internal-a'),
        first,
      );
      expect(
        await recreated.assign(ReferenceKind.customer, 'new'),
        'SGT-Customer-01001',
      );
      // Assignments are retained even if the associated visit/record goes away.
      expect(
        await LocalReferenceRegistry().assign(ReferenceKind.customer, 'later'),
        'SGT-Customer-01002',
      );
    },
  );
  test(
    'role and category changes preserve assigned reference values',
    () async {
      final registry = LocalReferenceRegistry();
      final customer = await registry.assign(
        ReferenceKind.customer,
        'same-user',
      );
      expect(await registry.assign(ReferenceKind.staff, 'same-user'), customer);
      final vehicle = await registry.assign(
        ReferenceKind.vehicle,
        'same-car',
        vehicleCategory: 'SUV',
      );
      expect(vehicle, 'SGT-SUV-00002');
      expect(
        await registry.assign(
          ReferenceKind.vehicle,
          'same-car',
          vehicleCategory: 'Sedan',
        ),
        vehicle,
      );
      for (final v in sampleVehicles) {
        expect(
          await registry.assign(
            ReferenceKind.vehicle,
            LocalReferenceRegistry.vehicleKey(v),
            vehicleCategory: v.category,
          ),
          v.referenceId,
        );
      }
    },
  );
  test(
    'conflicting references fail without rewriting existing bindings',
    () async {
      final registry = LocalReferenceRegistry();
      final value = await registry.assign(ReferenceKind.payment, 'one');
      await expectLater(
        registry.assign(ReferenceKind.payment, 'two', existingReference: value),
        throwsA(isA<ReferenceUnavailable>()),
      );
      await expectLater(
        registry.assign(
          ReferenceKind.payment,
          'one',
          existingReference: 'SGT-Payment-00999',
        ),
        throwsA(isA<ReferenceUnavailable>()),
      );
      expect(await registry.assign(ReferenceKind.payment, 'one'), value);
      expect(
        await registry.assign(ReferenceKind.payment, 'two'),
        'SGT-Payment-00003',
      );
    },
  );
  test('corrupt ledger fails closed and is never reset', () async {
    final prefs = await SharedPreferences.getInstance();
    for (final raw in [
      'broken',
      jsonEncode({'version': 2}),
      jsonEncode({
        'version': 1,
        'highWater': {'SGT-SOS': 0},
        'assignments': {
          jsonEncode(['sos', 'one']): 'SGT-SOS-00042',
        },
      }),
    ]) {
      await prefs.setString(LocalReferenceRegistry.storageKey, raw);
      await expectLater(
        LocalReferenceRegistry().assign(ReferenceKind.sos, 'new'),
        throwsA(isA<ReferenceUnavailable>()),
      );
      expect(prefs.getString(LocalReferenceRegistry.storageKey), raw);
    }
  });
}
