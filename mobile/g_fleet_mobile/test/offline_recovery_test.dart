import 'customer_profile_test_support.dart';

import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/features/messages/data/messaging_repository.dart';
import 'package:g_fleet_mobile/features/messages/domain/local_message.dart';
import 'package:g_fleet_mobile/features/messages/presentation/messaging_controller.dart';
import 'package:g_fleet_mobile/features/emergency/domain/emergency_request.dart';

import 'emergency_controller_test.dart' as emergency;
import 'connectivity_test.dart' show FakeConnectivity;

class PendingMessages implements MessagingRepository {
  final loads = <Completer<List<LocalMessage>>>[];
  final saves = <Completer<LocalMessage>>[];
  final submitted = <LocalMessage>[];
  @override
  Future<List<LocalMessage>> load() {
    final result = Completer<List<LocalMessage>>();
    loads.add(result);
    return result.future;
  }

  @override
  Future<LocalMessage> save(LocalMessage message) {
    submitted.add(message);
    final result = Completer<LocalMessage>();
    saves.add(result);
    return result.future;
  }
}

void main() {
  testWidgets('unknown connectivity is explicit without claiming offline', (
    tester,
  ) async {
    final source = FakeConnectivity();
    addTearDown(source.events.close);
    await tester.pumpWidget(
      GFleetApp(
        profileRepository: const CompletedCustomerProfiles(),
        connectivityService: source,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Connectivity unknown'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'message load times out and late completion cannot replace retry',
    (tester) async {
      final repo = PendingMessages();
      final c = MessagingController(repository: repo, canUseLocal: () => true);
      addTearDown(c.dispose);
      final first = c.load();
      await tester.pump(const Duration(seconds: 16));
      expect(c.loading, isFalse);
      expect(c.loadFailed, isTrue);
      await first;
      final retry = c.load();
      repo.loads[1].complete([]);
      await retry;
      repo.loads[0].complete([
        LocalMessage(
          id: 'old',
          sender: MessageSender.staff,
          text: 'obsolete',
          createdAt: DateTime.now(),
        ),
      ]);
      await tester.pump();
      expect(c.messages, isEmpty);
      expect(c.loadFailed, isFalse);
    },
  );

  testWidgets('message save timeout keeps draft and retries same ID once', (
    tester,
  ) async {
    final repo = PendingMessages();
    final c = MessagingController(repository: repo, canUseLocal: () => true);
    addTearDown(c.dispose);
    c.setDraft('recover me');
    final first = c.send();
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    expect(c.sending, isFalse);
    expect(c.draft, 'recover me');
    expect(c.messages.single.state, LocalSendState.failed);
    await first;
    final retry = c.retry(c.messages.single.id);
    final duplicate = c.send();
    await tester.pump();
    expect(repo.submitted.length, 2);
    expect(repo.submitted[0].id, repo.submitted[1].id);
    c.setDraft('new draft');
    repo.saves[1].complete(
      repo.submitted[1].copyWith(state: LocalSendState.saved),
    );
    await Future.wait([retry, duplicate]);
    repo.saves[0].complete(
      repo.submitted[0].copyWith(state: LocalSendState.failed),
    );
    await tester.pump();
    expect(c.messages.single.state, LocalSendState.saved);
    expect(c.draft, 'new draft');
  });

  testWidgets(
    'local SOS save times out retaining preparation and stable retry',
    (tester) async {
      final repo = emergency.FailingEmergencyRepository()
        ..fail = false
        ..pending = Completer<EmergencyRequest>();
      final c = emergency.controller(repository: repo);
      addTearDown(c.dispose);
      c.setDescription('prepared without internet');
      final first = c.save();
      await tester.pump();
      await tester.pump(const Duration(seconds: 16));
      expect(c.busy, isFalse);
      expect(c.state, LocalEmergencyState.localSaveFailed);
      expect(c.description, 'prepared without internet');
      final id = c.current!.id;
      await first;
      final old = repo.pending!;
      repo.pending = Completer<EmergencyRequest>();
      final retry = c.save();
      await tester.pump();
      repo.pending!.complete(
        c.current!.withState(LocalEmergencyState.savedLocally),
      );
      await retry;
      old.complete(c.current!.withState(LocalEmergencyState.localSaveFailed));
      await tester.pump();
      expect(c.current!.id, id);
      expect(c.state, LocalEmergencyState.savedLocally);
      expect(c.requests.length, 1);
    },
  );
}
