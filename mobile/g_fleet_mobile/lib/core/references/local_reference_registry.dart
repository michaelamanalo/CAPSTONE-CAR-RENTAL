import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../../features/home/data/sample_vehicles.dart';
import 'sgt_reference.dart';
import 'local_fixture_references.dart';

class ReferenceUnavailable implements Exception {
  const ReferenceUnavailable();
}

/// App-owned, local-only assignment ledger. Not a production/database sequence.
class LocalReferenceRegistry {
  static const storageKey = 'g_fleet.local_sgt_references.v1';
  Future<void> _queue = Future.value();
  static String newLocalKey() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static String vehicleKey(SampleVehicle v) => jsonEncode([v.make, v.model]);
  static String bookingKey(String id, String requestId) =>
      jsonEncode([id, requestId]);
  Future<String> assign(
    ReferenceKind kind,
    String internalId, {
    String? vehicleCategory,
    String? existingReference,
  }) {
    final result = _queue.then((_) async {
      if (internalId.isEmpty) throw const ReferenceUnavailable();
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(storageKey);
        final json = raw == null
            ? <String, dynamic>{
                'version': 1,
                'highWater': <String, dynamic>{},
                'assignments': <String, dynamic>{},
              }
            : jsonDecode(raw) as Map<String, dynamic>;
        if (json['version'] != 1) throw const ReferenceUnavailable();
        final water = Map<String, int>.from(json['highWater'] as Map);
        final assignments = Map<String, String>.from(
          json['assignments'] as Map,
        );
        final used = <String>{};
        for (final item in assignments.entries) {
          final binding = jsonDecode(item.key) as List;
          if (binding.length != 2 ||
              binding[0] != SgtReference.referenceFamily(item.value) ||
              binding[1] is! String ||
              (binding[1] as String).isEmpty ||
              !used.add(item.value)) {
            throw const ReferenceUnavailable();
          }
          final prefix = item.value.substring(0, item.value.lastIndexOf('-'));
          final number = int.parse(item.value.split('-').last);
          if ((water[prefix] ?? 0) < number) throw const ReferenceUnavailable();
        }
        for (final entry in water.entries) {
          if (entry.value < 0 ||
              !SgtReference.isValid(
                '${entry.key}-${(entry.value > 0 ? entry.value : 1).toString().padLeft(5, '0')}',
              )) {
            throw const ReferenceUnavailable();
          }
        }
        String bind(
          ReferenceKind type,
          String id, {
          String? category,
          String? supplied,
        }) {
          final key = jsonEncode([SgtReference.family(type), id]);
          final old = assignments[key];
          if (old != null) {
            if (supplied != null && old != supplied) {
              throw const ReferenceUnavailable();
            }
            return old; // Role/category changes never replace an assignment.
          }
          String value;
          if (supplied != null) {
            if (!SgtReference.isValid(supplied) ||
                SgtReference.referenceFamily(supplied) !=
                    SgtReference.family(type)) {
              throw const ReferenceUnavailable();
            }
            value = supplied;
          } else {
            final prefix = SgtReference.prefix(type, vehicleCategory: category);
            value = SgtReference.format(
              type,
              (water[prefix] ?? 0) + 1,
              vehicleCategory: category,
            );
          }
          if (!used.add(value)) throw const ReferenceUnavailable();
          final prefix = value.substring(0, value.lastIndexOf('-'));
          final number = int.parse(value.split('-').last);
          water[prefix] = max(water[prefix] ?? 0, number);
          assignments[key] = value;
          return value;
        }

        // Reserve fixed sample values before allocating anything in that namespace.
        for (final vehicle in sampleVehicles) {
          if (vehicle.referenceId != null) {
            bind(
              ReferenceKind.vehicle,
              vehicleKey(vehicle),
              category: vehicle.category,
              supplied: vehicle.referenceId,
            );
          }
        }
        bind(
          ReferenceKind.customer,
          'DEV-CUSTOMER',
          supplied: LocalFixtureReferences.customer,
        );
        bind(
          ReferenceKind.payment,
          'DEV-LIFECYCLE:payment',
          supplied: LocalFixtureReferences.payment,
        );
        bind(
          ReferenceKind.sos,
          'DEV-SOS-1',
          supplied: LocalFixtureReferences.sos,
        );
        for (final entry in LocalFixtureReferences.bookings.entries) {
          bind(ReferenceKind.booking, entry.key, supplied: entry.value);
        }
        final value = bind(
          kind,
          internalId,
          category: vehicleCategory,
          supplied: existingReference,
        );
        if (!await prefs.setString(
          storageKey,
          jsonEncode({
            'version': 1,
            'highWater': water,
            'assignments': assignments,
          }),
        )) {
          throw const ReferenceUnavailable();
        }
        return value;
      } catch (_) {
        throw const ReferenceUnavailable();
      }
    });
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
}
