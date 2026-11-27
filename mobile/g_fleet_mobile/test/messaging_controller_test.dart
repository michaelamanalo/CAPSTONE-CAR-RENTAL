import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/core/development/development_fixtures.dart';
import 'package:g_fleet_mobile/core/development/development_seed_controller.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/messages/data/messaging_repository.dart';
import 'package:g_fleet_mobile/features/messages/domain/local_message.dart';
import 'package:g_fleet_mobile/features/messages/presentation/messaging_controller.dart';

class PendingRepository implements MessagingRepository {
  final loadResult = Completer<List<LocalMessage>>();
  final saveResult = Completer<LocalMessage>();
  LocalMessage? submitted;
  @override
  Future<List<LocalMessage>> load() => loadResult.future;
  @override
  Future<LocalMessage> save(LocalMessage message) {
    submitted = message;
    return saveResult.future;
  }
}

class RecoveringRepository implements MessagingRepository {
  bool failing = true;
  @override
  Future<List<LocalMessage>> load() async {
    if (failing) throw StateError('Local load unavailable');
    return [];
  }

  @override
  Future<LocalMessage> save(LocalMessage message) async =>
      message.copyWith(state: LocalSendState.saved);
}

void main() {
  final now = DateTime.utc(2026, 11, 27);
  late BookingStore bookings;
  late DevelopmentSeedController seed;
  late MessagingController controller;

  setUp(() {
    bookings = BookingStore();
    final visit = bookings.startVisit(developmentAllowed: () => true);
    seed = DevelopmentSeedController(
      bookings: bookings,
      visitId: visit,
      referenceTime: now,
      canSeed: () => true,
    );
    controller = MessagingController(
      repository: LocalMessagingRepository(),
      canUseLocal: () => true,
      clock: () => now.add(const Duration(days: 1)),
    );
  });
  tearDown(() {
    controller.dispose();
    seed.dispose();
    bookings.dispose();
  });

  test(
    'expired ownership hides private conversation, draft and unread state',
    () async {
      controller.dispose();
      var owned = true;
      controller = MessagingController(
        repository: LocalMessagingRepository(),
        canUseLocal: () => owned,
      );
      controller.setDraft('private saved');
      await controller.send();
      seed.selectMessageScenario(DevelopmentMessageScenario.unread);
      seed.load();
      controller.applyDevelopment(seed);
      controller.setDraft('private draft');
      expect(controller.messages, isNotEmpty);
      expect(controller.unreadCount, 1);
      owned = false;
      expect(controller.messages, isEmpty);
      expect(controller.latest, isNull);
      expect(controller.unreadCount, 0);
      expect(controller.draft, isEmpty);
    },
  );

  test(
    'rejects whitespace and coalesces rapid Send preserving original content',
    () async {
      controller.setDraft(' \n ');
      await controller.send();
      expect(controller.messages, isEmpty);
      controller.setDraft('  original\ntext  ');
      final first = controller.send();
      final duplicate = controller.send();
      expect(controller.messages.single.state, LocalSendState.sending);
      await Future.wait([first, duplicate]);
      expect(controller.messages.single.text, '  original\ntext  ');
      expect(controller.messages.single.state, LocalSendState.saved);
      expect(controller.draft, isEmpty);
    },
  );

  test(
    'debug failure retains draft and rapid retries save the same message ID',
    () async {
      seed.load();
      controller.applyDevelopment(seed);
      controller.simulateNextFailure();
      controller.setDraft('recover this');
      final send = controller.send();
      final repeated = controller.send();
      await Future.wait([send, repeated]);
      final failed = controller.messages.last;
      expect(failed.state, LocalSendState.failed);
      expect(controller.draft, 'recover this');
      final retry = controller.send();
      final retryAgain = controller.retry(failed.id);
      await Future.wait([retry, retryAgain]);
      expect(
        controller.messages.where((m) => m.id == failed.id).single.state,
        LocalSendState.saved,
      );
      expect(
        controller.messages.where((m) => m.text == 'recover this').length,
        1,
      );
      expect(controller.draft, isEmpty);
    },
  );

  test('new typing during pending save is retained and disposal silences completion', () async {
    controller.dispose();
    final repository = PendingRepository();
    controller = MessagingController(
      repository: repository,
      canUseLocal: () => true,
    );
    controller.setDraft('submitted');
    final saving = controller.send();
    await Future<void>.value();
    controller.setDraft('next draft');
    repository.saveResult.complete(
      repository.submitted!.copyWith(state: LocalSendState.saved),
    );
    await saving;
    expect(controller.draft, 'next draft');

    controller.dispose();
    final pending = PendingRepository();
    controller = MessagingController(
      repository: pending,
      canUseLocal: () => true,
    );
    var updates = 0;
    controller.addListener(() => updates++);
    final loading = controller.load();
    controller.setDraft('private pending');
    final sending = controller.send(); // loading blocks submission.
    controller.dispose();
    final before = updates;
    pending.loadResult.complete([]);
    await Future.wait([loading, sending]);
    expect(updates, before);
    expect(controller.draft, isEmpty);
    expect(controller.messages, isEmpty);
    // tearDown owns the current live instance.
    controller = MessagingController(
      repository: LocalMessagingRepository(),
      canUseLocal: () => true,
    );
  });

  test(
    'pending save after disposal cannot restore messages or notify',
    () async {
      controller.dispose();
      final repository = PendingRepository();
      controller = MessagingController(
        repository: repository,
        canUseLocal: () => true,
      );
      controller.setDraft('private pending');
      var updates = 0;
      controller.addListener(() => updates++);
      final saving = controller.send();
      await Future<void>.value();
      controller.dispose();
      final before = updates;
      repository.saveResult.complete(
        repository.submitted!.copyWith(state: LocalSendState.saved),
      );
      await saving;
      expect(updates, before);
      expect(controller.messages, isEmpty);
      expect(controller.draft, isEmpty);
      controller = MessagingController(
        repository: LocalMessagingRepository(),
        canUseLocal: () => true,
      );
    },
  );

  test(
    'fixtures order previews, unread reading and incoming are explicitly gated',
    () async {
      controller.simulateIncoming();
      controller.simulateNextFailure();
      expect(controller.messages, isEmpty);
      seed.selectMessageScenario(DevelopmentMessageScenario.unread);
      seed.load();
      controller.applyDevelopment(seed);
      expect(controller.messages.map((m) => m.id), [
        'DEV-MESSAGE-1',
        'DEV-MESSAGE-2',
        'DEV-MESSAGE-3',
      ]);
      expect(controller.latest!.id, 'DEV-MESSAGE-3');
      expect(controller.unreadCount, 1);
      controller.setReading(true);
      expect(controller.unreadCount, 0);
      controller.simulateIncoming();
      expect(controller.unreadCount, 0);
      expect(controller.latest!.id, startsWith('DEV-INCOMING-'));
      controller.setReading(false);
      controller.simulateIncoming();
      expect(controller.unreadCount, 1);
      controller.setDraft('manual draft');
      await controller.send();
      controller.setDraft('unsent draft');
      seed.reset();
      controller.applyDevelopment(seed);
      expect(
        controller.messages.where((m) => !m.seeded).single.text,
        'manual draft',
      );
      expect(
        controller.messages.where((m) => m.id.startsWith('DEV-INCOMING-')),
        isEmpty,
      );
      expect(controller.draft, 'unsent draft');
      seed.clear();
      controller.applyDevelopment(seed);
      controller.simulateIncoming();
      expect(controller.messages.single.text, 'manual draft');
      expect(controller.draft, 'unsent draft');
    },
  );

  test(
    'late fixture retry cannot overwrite a newer revision with the same ID',
    () async {
      controller.dispose();
      final repository = PendingRepository();
      controller = MessagingController(
        repository: repository,
        canUseLocal: () => true,
      );
      seed.selectMessageScenario(DevelopmentMessageScenario.sendFailure);
      seed.load();
      controller.applyDevelopment(seed);
      final retry = controller.retry('DEV-MESSAGE-1');
      await Future<void>.value();
      seed.reset();
      controller.applyDevelopment(seed);
      repository.saveResult.complete(
        repository.submitted!.copyWith(state: LocalSendState.saved),
      );
      await retry;
      expect(controller.messages.first.state, LocalSendState.failed);
      expect(controller.sending, isFalse);
    },
  );

  test(
    'late load retains current fixtures and deterministic timestamp ties',
    () async {
      controller.dispose();
      final repository = PendingRepository();
      controller = MessagingController(
        repository: repository,
        canUseLocal: () => true,
      );
      final loading = controller.load();
      seed.load();
      controller.applyDevelopment(seed);
      seed.clear();
      controller.applyDevelopment(seed);
      repository.loadResult.complete([
        LocalMessage(
          id: 'b',
          sender: MessageSender.customer,
          text: 'second',
          createdAt: now,
        ),
        LocalMessage(
          id: 'a',
          sender: MessageSender.customer,
          text: 'first',
          createdAt: now,
        ),
        LocalMessage(
          id: 'DEV-old',
          sender: MessageSender.staff,
          text: 'old fixture',
          createdAt: now,
          seeded: true,
        ),
      ]);
      await loading;
      expect(controller.messages.map((m) => m.text), ['first', 'second']);
      expect(controller.latest!.text, 'second');
    },
  );

  test('load failure exposes retry and backend/expired ownership forbids all saves', () async {
    controller.dispose();
    final repository = RecoveringRepository();
    var local = true;
    controller = MessagingController(
      repository: repository,
      canUseLocal: () => local,
    );
    await controller.load();
    expect(controller.loadFailed, isTrue);
    repository.failing = false;
    await controller.load();
    expect(controller.loadFailed, isFalse);
    expect(controller.loading, isFalse);
    controller.setDraft('private');
    local = false;
    await controller.send();
    seed.load();
    controller.applyDevelopment(seed);
    controller.simulateIncoming();
    expect(controller.available, isFalse);
    expect(controller.messages, isEmpty);
  });
}
