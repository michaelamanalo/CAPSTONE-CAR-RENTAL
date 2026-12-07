import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/development/development_seed_controller.dart';
import '../../../core/location/phone_location_service.dart';
import '../data/emergency_repository.dart';
import '../domain/emergency_request.dart';
import '../../../core/references/local_fixture_references.dart';

enum DevelopmentEmergencyScenario {
  locationAvailable,
  locationUnavailable,
  inaccurateLocation,
  saved,
  saveFailure,
  fictionalAcknowledgment,
}

/// Private to one Home visit. No emergency information is transmitted.
final class EmergencyController extends ChangeNotifier {
  EmergencyController({
    required this.repository,
    required this.locationService,
    required this.customerReference,
    required this.isOwnerActive,
    required this.canUseLocal,
    required this.bookingExists,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;
  final EmergencyRepository repository;
  final PhoneLocationService locationService;
  final String customerReference;
  final bool Function() isOwnerActive;
  final bool Function() canUseLocal;
  final bool Function(String) bookingExists;
  final DateTime Function() _clock;
  bool _disposed = false;
  int _locationRevision = 0;
  int _nextId = 0;
  int _seedRevision = -1;
  bool _failNext = false;
  bool saveTimedOut = false;
  PhoneLocationResult? _fixture;
  final List<EmergencyRequest> _seeded = [];
  final List<EmergencyRequest> _manual = [];
  AssistanceCategory category = AssistanceCategory.breakdown;
  String description = '';
  String? bookingReference;
  PhoneLocationResult location = const PhoneLocationResult(
    PhoneLocationStatus.unavailable,
  );
  LocalEmergencyState state = LocalEmergencyState.draft;
  EmergencyRequest? current;
  bool get isDisposed => _disposed;
  bool get active => !_disposed && isOwnerActive();
  bool get available => active && canUseLocal();
  bool get busy =>
      state == LocalEmergencyState.preparingLocation ||
      state == LocalEmergencyState.savingLocally;
  bool developmentActive = false;
  List<EmergencyRequest> get requests =>
      active ? List.unmodifiable([..._manual, ..._seeded]) : const [];

  void setDescription(String value) {
    if (!active || busy || saveTimedOut || description == value) return;
    description = value;
    _edited();
  }

  void setCategory(AssistanceCategory value) {
    if (!active || busy || saveTimedOut || category == value) return;
    category = value;
    _edited();
  }

  void associateBooking(String? value) {
    if (!active || busy || saveTimedOut) return;
    final next = value != null && bookingExists(value) ? value : null;
    if (bookingReference == next) return;
    bookingReference = next;
    _edited();
  }

  void _edited() {
    current = null;
    saveTimedOut = false;
    state = LocalEmergencyState.draft;
    notifyListeners();
  }

  void newRequest() {
    if (!active || busy) return;
    description = '';
    bookingReference = null;
    _edited();
  }

  String? get validatedBooking =>
      bookingReference != null && bookingExists(bookingReference!)
      ? bookingReference
      : null;

  Future<bool> prepareLocation() async {
    if (!active || busy) return false;
    // An uncertain timed-out save must retry exactly the reviewed snapshot.
    if (saveTimedOut && current != null) return true;
    final revision = ++_locationRevision;
    state = LocalEmergencyState.preparingLocation;
    notifyListeners();
    PhoneLocationResult result;
    try {
      result =
          _fixture ??
          await locationService.requestCurrentLocation().timeout(
            const Duration(seconds: 15),
          );
    } on TimeoutException {
      if (active && revision == _locationRevision) {
        locationService.cancelPending();
      }
      result = const PhoneLocationResult(PhoneLocationStatus.timedOut);
    } catch (_) {
      result = const PhoneLocationResult(PhoneLocationStatus.error);
    }
    if (!active || revision != _locationRevision) return false;
    location =
        (result.status == PhoneLocationStatus.available &&
                result.fix == null) ||
            result.fix != null &&
                (!result.fix!.isValid ||
                    result.fix!.capturedAt.isAfter(_clock()))
        ? const PhoneLocationResult(PhoneLocationStatus.error)
        : result.status == PhoneLocationStatus.available
        ? result
        : PhoneLocationResult(result.status);
    state = current?.state ?? LocalEmergencyState.draft;
    notifyListeners();
    return true;
  }

  void cancelLocation({bool notify = true}) {
    _locationRevision++;
    if (state == LocalEmergencyState.preparingLocation) {
      locationService.cancelPending();
    }
    if (!_disposed && state == LocalEmergencyState.preparingLocation) {
      state = current?.state ?? LocalEmergencyState.draft;
      if (notify && active) notifyListeners();
    }
  }

  Future<void> save() async {
    if (!available || busy || state == LocalEmergencyState.savedLocally) return;
    // Re-resolve local association immediately before saving, including retries.
    current = saveTimedOut && current != null
        ? current!.withState(LocalEmergencyState.draft)
        : EmergencyRequest(
            id: current?.id ?? 'LOCAL-SOS-${++_nextId}',
            customerReference: customerReference,
            category: category,
            createdAt: current?.createdAt ?? _clock(),
            state: LocalEmergencyState.draft,
            bookingReference: validatedBooking,
            description: description,
            location:
                location.status == PhoneLocationStatus.available &&
                    location.fix?.isValid == true
                ? location.fix
                : null,
          );
    final request = current!;
    state = LocalEmergencyState.savingLocally;
    notifyListeners();
    try {
      await Future<void>.value();
      if (!available) return;
      if (_failNext) {
        _failNext = false;
        throw StateError('Debug fixture failure');
      }
      final saved = await repository
          .save(request)
          .timeout(const Duration(seconds: 15));
      if (!available) return;
      current = saved;
      _manual.removeWhere((r) => r.id == saved.id);
      _manual.add(saved);
      state = LocalEmergencyState.savedLocally;
      saveTimedOut = false;
    } catch (error) {
      if (!available) return;
      saveTimedOut = saveTimedOut || error is TimeoutException;
      current = request.withState(LocalEmergencyState.localSaveFailed);
      state = LocalEmergencyState.localSaveFailed;
    } finally {
      if (active) notifyListeners();
    }
  }

  void applyDevelopment(DevelopmentSeedController seed) {
    if (!available || !kDebugMode || _seedRevision == seed.emergencyRevision) {
      return;
    }
    _seedRevision = seed.emergencyRevision;
    developmentActive = seed.active;
    _fixture = null;
    _failNext = false;
    _seeded.clear();
    if (location.fix?.source == LocationSource.developmentFixture) {
      location = const PhoneLocationResult(PhoneLocationStatus.unavailable);
    }
    if (seed.active) {
      final scenario = seed.emergencyScenario;
      final fix = PhoneLocationFix(
        latitude: 14.5995,
        longitude: 120.9842,
        capturedAt: seed.referenceTime,
        source: LocationSource.developmentFixture,
        accuracyMeters:
            scenario == DevelopmentEmergencyScenario.inaccurateLocation
            ? 900
            : 12,
        approximate:
            scenario == DevelopmentEmergencyScenario.inaccurateLocation,
      );
      _fixture = scenario == DevelopmentEmergencyScenario.locationUnavailable
          ? const PhoneLocationResult(PhoneLocationStatus.unavailable)
          : PhoneLocationResult(PhoneLocationStatus.available, fix: fix);
      _failNext = scenario == DevelopmentEmergencyScenario.saveFailure;
      if ([
        DevelopmentEmergencyScenario.saved,
        DevelopmentEmergencyScenario.saveFailure,
        DevelopmentEmergencyScenario.fictionalAcknowledgment,
      ].contains(scenario)) {
        _seeded.add(
          EmergencyRequest(
            id: 'DEV-SOS-1',
            referenceId: LocalFixtureReferences.sos,
            customerReference: customerReference,
            category: AssistanceCategory.breakdown,
            createdAt: seed.referenceTime,
            state: scenario == DevelopmentEmergencyScenario.saveFailure
                ? LocalEmergencyState.localSaveFailed
                : LocalEmergencyState.savedLocally,
            description: 'Fictional roadside sample',
            location: fix,
            seeded: true,
            fictionalAcknowledgment:
                scenario ==
                DevelopmentEmergencyScenario.fictionalAcknowledgment,
          ),
        );
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    cancelLocation(notify: false);
    _disposed = true;
    _manual.clear();
    _seeded.clear();
    current = null;
    description = '';
    location = const PhoneLocationResult(PhoneLocationStatus.unavailable);
    super.dispose();
  }
}
