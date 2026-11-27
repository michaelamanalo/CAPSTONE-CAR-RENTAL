import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/core/connectivity/connectivity_controller.dart';
import 'package:g_fleet_mobile/core/connectivity/connectivity_indicator.dart';
import 'package:g_fleet_mobile/core/connectivity/connectivity_service.dart';
import 'package:g_fleet_mobile/app/theme/app_theme.dart';

class FakeConnectivity implements ConnectivityService {
  FakeConnectivity() {
    events = StreamController<NetworkInterfaceState>.broadcast(
      sync: true,
      onListen: () => listens++,
      onCancel: () => cancels++,
    );
  }
  late final StreamController<NetworkInterfaceState> events;
  NetworkInterfaceState result = NetworkInterfaceState.unknown;
  Completer<NetworkInterfaceState>? pending;
  bool failCheck = false;
  int checks = 0, listens = 0, cancels = 0;
  @override
  Future<NetworkInterfaceState> check() async {
    checks++;
    if (failCheck) throw StateError('native unavailable');
    return pending == null ? result : pending!.future;
  }

  @override
  Stream<NetworkInterfaceState> get changes => events.stream;
}

void main() {
  test(
    'interface states and check errors remain separate from service access',
    () async {
      final source = FakeConnectivity();
      final c = ConnectivityController(source);
      addTearDown(c.dispose);
      addTearDown(source.events.close);
      expect(c.state, NetworkInterfaceState.unknown);
      await c.setForeground(true);
      for (final state in NetworkInterfaceState.values) {
        source.result = state;
        await c.refresh();
        expect(c.state, state);
      }
      source.failCheck = true;
      await c.refresh();
      expect(c.state, NetworkInterfaceState.unknown);
      source.events.add(NetworkInterfaceState.available);
      expect(c.state, NetworkInterfaceState.available);
      source.events.addError(StateError('stream failed'));
      expect(c.state, NetworkInterfaceState.unknown);
      source.events.add(NetworkInterfaceState.unavailable);
      expect(c.state, NetworkInterfaceState.unavailable);
    },
  );

  test(
    'new stream reading wins against obsolete check and duplicate events',
    () async {
      final source = FakeConnectivity()
        ..pending = Completer<NetworkInterfaceState>();
      final c = ConnectivityController(source);
      addTearDown(c.dispose);
      addTearDown(source.events.close);
      final starting = c.setForeground(true);
      await Future<void>.value();
      source.events.add(NetworkInterfaceState.unavailable);
      var updates = 0;
      c.addListener(() => updates++);
      source.events.add(NetworkInterfaceState.unavailable);
      expect(updates, 0);
      source.pending!.complete(NetworkInterfaceState.available);
      await starting;
      expect(c.state, NetworkInterfaceState.unavailable);
    },
  );

  testWidgets(
    'checks are bounded single-flight and late timeout results ignored',
    (tester) async {
      final source = FakeConnectivity()
        ..pending = Completer<NetworkInterfaceState>();
      final c = ConnectivityController(source);
      addTearDown(c.dispose);
      addTearDown(source.events.close);
      final starting = c.setForeground(true);
      await tester.pump();
      final repeat = c.refresh();
      final another = c.refresh();
      expect(source.checks, 1);
      expect(identical(repeat, another), isTrue);
      await tester.pump(const Duration(seconds: 6));
      await Future.wait([starting, repeat, another]);
      expect(c.state, NetworkInterfaceState.unknown);
      expect(c.checking, isFalse);
      final old = source.pending!;
      source.pending = null;
      source.result = NetworkInterfaceState.unavailable;
      await c.refresh();
      old.complete(NetworkInterfaceState.available);
      await tester.pump();
      expect(c.state, NetworkInterfaceState.unavailable);
    },
  );

  test('background stops observation; resume checks once and stale result is ignored', () async {
    final source = FakeConnectivity()
      ..pending = Completer<NetworkInterfaceState>();
    final c = ConnectivityController(source);
    addTearDown(c.dispose);
    addTearDown(source.events.close);
    final starting = c.setForeground(true);
    await Future<void>.value();
    expect(source.listens, 1);
    await c.setForeground(false);
    await starting;
    expect(source.cancels, 1);
    source.events.add(NetworkInterfaceState.available);
    expect(c.state, NetworkInterfaceState.unknown);
    final old = source.pending!;
    source.pending = null;
    source.result = NetworkInterfaceState.unavailable;
    await c.setForeground(true);
    await c.setForeground(true);
    expect(source.listens, 2);
    expect(source.checks, 2);
    old.complete(NetworkInterfaceState.available);
    await Future<void>.value();
    expect(c.state, NetworkInterfaceState.unavailable);
  });

  testWidgets('disposal cancels pending timeout and observation', (
    tester,
  ) async {
    final source = FakeConnectivity()
      ..pending = Completer<NetworkInterfaceState>();
    final c = ConnectivityController(source);
    addTearDown(source.events.close);
    final starting = c.setForeground(true);
    await tester.pump();
    c.dispose();
    await starting;
    source.pending!.complete(NetworkInterfaceState.available);
    await tester.pump();
    expect(source.cancels, 1);
    expect(c.state, NetworkInterfaceState.unknown);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'offline indicator yields keyboard space and returns at320px2x dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        final source = FakeConnectivity()
          ..result = NetworkInterfaceState.unavailable;
        final c = ConnectivityController(source);
        addTearDown(c.dispose);
        addTearDown(source.events.close);
        await c.setForeground(true);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.dark : AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: ConnectivityIndicator(controller: c, child: child!),
            ),
            home: const Scaffold(
              body: SingleChildScrollView(child: TextField()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Offline: no network interface'), findsNothing);
        expect(find.byType(TextField), findsOneWidget);
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(find.text('Offline: no network interface'), findsOneWidget);
        source.events.add(NetworkInterfaceState.available);
        await tester.pumpAndSettle();
        expect(find.text('Offline: no network interface'), findsNothing);
        expect(find.textContaining('reconnected'), findsNothing);
      },
    );
  }
}
