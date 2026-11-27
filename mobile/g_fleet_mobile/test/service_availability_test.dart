import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/core/location/location_preview.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';
import 'package:g_fleet_mobile/core/widgets/service_availability_notice.dart';
import 'package:g_fleet_mobile/features/messages/domain/local_message.dart';
import 'package:g_fleet_mobile/features/messages/presentation/chat_screen.dart';
import 'package:g_fleet_mobile/features/messages/presentation/messaging_controller.dart';

import 'offline_recovery_test.dart' show PendingMessages;

void main() {
  for (final timeoutFirst in [true, false]) {
    testWidgets(
      'timeout recovery describes latest attempt without mislabeling bubbles timeoutFirst=$timeoutFirst',
      (tester) async {
        final repo = PendingMessages();
        final c = MessagingController(
          repository: repo,
          canUseLocal: () => true,
        );
        addTearDown(c.dispose);
        await tester.pumpWidget(MaterialApp(home: ChatScreen(controller: c)));
        for (var index = 0; index < 2; index++) {
          c.setDraft('message $index');
          final saving = c.send();
          await tester.pump();
          if (index == (timeoutFirst ? 0 : 1)) {
            await tester.pump(const Duration(seconds: 16));
          } else {
            repo.saves[index].completeError(
              StateError('ordinary local failure'),
            );
            await tester.pump();
          }
          await saving;
        }
        await tester.pumpAndSettle();
        expect(c.messages.length, 2);
        expect(
          c.messages.every((message) => message.state == LocalSendState.failed),
          isTrue,
        );
        const notice =
            'Local save timed out. Your text is retained. Retry when ready.';
        expect(find.text(notice), timeoutFirst ? findsNothing : findsOneWidget);
        for (final message in c.messages) {
          expect(
            find.descendant(
              of: find.byKey(ValueKey(message.id)),
              matching: find.text(notice),
            ),
            findsNothing,
          );
        }
        await tester.pumpWidget(const SizedBox());
        for (var index = 0; index < repo.saves.length; index++) {
          if (!repo.saves[index].isCompleted) {
            repo.saves[index].complete(repo.submitted[index]);
          }
        }
      },
    );
  }

  for (final status in [
    PhoneLocationStatus.available,
    PhoneLocationStatus.permissionRequired,
  ]) {
    testWidgets(
      'location $status does not announce incorrect denied or unknown availability',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LocationPreview(result: PhoneLocationResult(status)),
            ),
          ),
        );
        final notices = tester.widgetList<ServiceAvailabilityNotice>(
          find.byType(ServiceAvailabilityNotice),
        );
        expect(
          notices.where(
            (notice) =>
                notice.availability == ServiceAvailability.permissionDenied ||
                notice.availability == ServiceAvailability.unknown,
          ),
          isEmpty,
        );
      },
    );
  }
}
