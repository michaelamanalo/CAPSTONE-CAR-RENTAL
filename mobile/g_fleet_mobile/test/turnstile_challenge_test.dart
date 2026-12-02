import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/auth/presentation/turnstile_challenge.dart';

void main() {
  testWidgets(
    'expired Turnstile challenge can retry and return a fresh token',
    (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await navigatorKey.currentState!.push<String>(
                  MaterialPageRoute(
                    builder: (_) => TurnstileChallengeScreen(
                      siteKey: 'public-test-key',
                      baseUri: Uri.parse('https://staging.example.test'),
                      viewBuilder:
                          ({
                            required key,
                            required onToken,
                            required onExpired,
                            required onError,
                          }) => _FakeChallenge(
                            key: key,
                            attempt: (key as ValueKey<int>).value,
                            onToken: onToken,
                            onExpired: onExpired,
                          ),
                    ),
                  ),
                );
              },
              child: const Text('Open challenge'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open challenge'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expire verification'));
      await tester.pumpAndSettle();
      expect(find.text('Verification expired. Try again.'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('challenge attempt 1'), findsOneWidget);
      await tester.tap(find.text('Complete verification'));
      await tester.pumpAndSettle();
      expect(result, 'single-use-token');
    },
  );

  testWidgets('cancelling Turnstile resolves without a token', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    String? result = 'pending';
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await navigatorKey.currentState!.push<String>(
                MaterialPageRoute(
                  builder: (_) => TurnstileChallengeScreen(
                    siteKey: 'public-test-key',
                    baseUri: Uri.parse('https://staging.example.test'),
                    viewBuilder:
                        ({
                          required key,
                          required onToken,
                          required onExpired,
                          required onError,
                        }) => _FakeChallenge(
                          key: key,
                          attempt: (key as ValueKey<int>).value,
                          onToken: onToken,
                          onExpired: onExpired,
                        ),
                  ),
                ),
              );
            },
            child: const Text('Open challenge'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open challenge'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cancel verification'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
}

class _FakeChallenge extends StatelessWidget {
  const _FakeChallenge({
    super.key,
    required this.attempt,
    required this.onToken,
    required this.onExpired,
  });

  final ValueChanged<String> onToken;
  final VoidCallback onExpired;
  final int attempt;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('challenge attempt $attempt'),
      TextButton(
        onPressed: onExpired,
        child: const Text('Expire verification'),
      ),
      TextButton(
        onPressed: () => onToken('single-use-token'),
        child: const Text('Complete verification'),
      ),
    ],
  );
}
