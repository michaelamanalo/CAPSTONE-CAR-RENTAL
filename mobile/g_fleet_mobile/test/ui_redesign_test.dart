import 'customer_profile_test_support.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/app/theme/app_theme.dart';
import 'package:g_fleet_mobile/core/connectivity/connectivity_service.dart';
import 'package:g_fleet_mobile/features/auth/presentation/login_screen.dart';

import 'connectivity_test.dart' show FakeConnectivity;

double contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return ((first > second ? first : second) + .05) /
      ((first > second ? second : first) + .05);
}

Future<void> loadUiCaptureFonts() async {
  // Optional review artifacts use the SDK's fonts; app assets stay unchanged.
  const fontDir = String.fromEnvironment('UI_CAPTURE_FONT_DIR');
  if (fontDir.isNotEmpty) {
    final loader = FontLoader('Roboto');
    for (final name in ['regular', 'medium', 'bold', 'black', 'italic']) {
      loader.addFont(
        File('$fontDir/roboto-$name.ttf')
            .readAsBytes()
            .then((bytes) => ByteData.sublistView(bytes)),
      );
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        File('$fontDir/materialicons-regular.otf')
            .readAsBytes()
            .then((bytes) => ByteData.sublistView(bytes)),
      );
    await icons.load();
  }
}

void main() {
  const saveCaptures = bool.fromEnvironment('UI_CAPTURES');
  setUpAll(loadUiCaptureFonts);

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    test(
      'automotive navigation and controls remain readable in ${theme.brightness.name}',
      () {
        final colors = theme.colorScheme;
        final nav = theme.navigationBarTheme;
        expect(nav.backgroundColor!.computeLuminance(), lessThan(.03));
        for (final states in [
          <WidgetState>{},
          {WidgetState.selected},
        ]) {
          final selected = states.contains(WidgetState.selected);
          final background = selected
              ? nav.indicatorColor!
              : nav.backgroundColor!;
          expect(
            contrast(nav.iconTheme!.resolve(states)!.color!, background),
            greaterThanOrEqualTo(3),
          );
          // Labels sit below the selected icon's light indicator.
          expect(
            contrast(
              nav.labelTextStyle!.resolve(states)!.color!,
              nav.backgroundColor!,
            ),
            greaterThanOrEqualTo(4.5),
          );
        }
        for (final pair in [
          (colors.onPrimary, colors.primary),
          (colors.onSurface, colors.surface),
          (colors.onSurfaceVariant, colors.surfaceContainer),
          (colors.onTertiaryContainer, colors.tertiaryContainer),
        ]) {
          expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
        }
        expect(
          contrast(colors.outline, theme.inputDecorationTheme.fillColor!),
          greaterThanOrEqualTo(3),
        );
        expect(
          theme.filledButtonTheme.style!.minimumSize!.resolve({})!.height,
          greaterThanOrEqualTo(48),
        );
        expect(
          theme.outlinedButtonTheme.style!.minimumSize!.resolve({})!.height,
          greaterThanOrEqualTo(48),
        );
      },
    );
  }

  for (final brightness in Brightness.values) {
    for (final small in [false, true]) {
      testWidgets(
        '${small ? '320px 2x keyboard' : '390px'} presentation in ${brightness.name}',
        (tester) async {
          tester.view.physicalSize = small
              ? const Size(320, 640)
              : const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          tester.platformDispatcher.textScaleFactorTestValue = small ? 2 : 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetViewInsets);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final boundary = GlobalKey();
          Future<void> capture(String name) async {
            expect(tester.takeException(), isNull);
            if (!saveCaptures) return;
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await render.toImage(pixelRatio: 1);
              final bytes = (await image.toByteData(
                format: ui.ImageByteFormat.png,
              ))!;
              final file = File(
                '.dart_tool/ui_redesign/${brightness.name}_${small ? '320_2x' : '390'}_$name.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes.buffer.asUint8List());
              image.dispose();
            });
          }

          final connectivity = FakeConnectivity()
            ..result = NetworkInterfaceState.available;
          addTearDown(connectivity.events.close);
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundary,
              child: GFleetApp(
                profileRepository: const CompletedCustomerProfiles(),
                connectivityService: connectivity,
              ),
            ),
          );
          await tester.pumpAndSettle();
          // A completed returning profile now opens Home automatically.
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await capture('entry');
          connectivity.events.add(NetworkInterfaceState.unknown);
          await tester.pumpAndSettle();
          expect(find.text('Connectivity unknown'), findsOneWidget);
          await capture('entry_unknown');
          connectivity.events.add(NetworkInterfaceState.available);
          await tester.pumpAndSettle();
          final continueButton = find.widgetWithText(FilledButton, 'Continue');
          await tester.ensureVisible(continueButton);
          expect(
            tester.getSize(continueButton).height,
            greaterThanOrEqualTo(48),
          );
          await tester.tap(continueButton);
          await tester.pumpAndSettle();
          await capture('home');
          await tester.tap(find.byTooltip('Profile'));
          await tester.pumpAndSettle();
          await capture('profile');
          await tester.tap(find.byTooltip('Profile'));
          await tester.pumpAndSettle();
          final field = find.widgetWithText(TextField, 'Search vehicles');
          await tester.ensureVisible(field);
          await tester.showKeyboard(field);
          if (small) {
            tester.view.viewInsets = const FakeViewPadding(bottom: 240);
          }
          await tester.enterText(field, 'Vios');
          await tester.pumpAndSettle();
          final vehicle = find.text('Toyota Vios');
          await tester.ensureVisible(vehicle);
          await tester.pumpAndSettle();
          expect(vehicle.hitTestable(), findsOneWidget);
          await capture('search_keyboard');
          tester.view.resetViewInsets();
          tester.testTextInput.hide();
          await tester.tap(vehicle);
          await tester.pumpAndSettle();
          final book = find.widgetWithText(FilledButton, 'Book This Vehicle');
          await tester.ensureVisible(book);
          await tester.pumpAndSettle();
          expect(book.hitTestable(), findsOneWidget);
          await capture('details');
          final navigator = Navigator.of(
            tester.element(find.byType(Scaffold).last),
          );
          navigator.push(
            MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
          );
          await tester.pumpAndSettle();
          final formTheme = Theme.of(tester.element(find.byType(Form)));
          final inputTheme = formTheme.inputDecorationTheme;
          final fill = inputTheme.fillColor!;
          for (final color in [
            formTheme.textTheme.bodyLarge!.color!,
            inputTheme.labelStyle!.color!,
            inputTheme.floatingLabelStyle!.color!,
            inputTheme.errorStyle!.color!,
          ]) {
            expect(contrast(color, fill), greaterThanOrEqualTo(4.5));
          }
          // Floating labels and validation also cross onto the navy panel.
          expect(
            contrast(inputTheme.floatingLabelStyle!.color!, AppTheme.navy),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            contrast(inputTheme.errorStyle!.color!, AppTheme.navy),
            greaterThanOrEqualTo(4.5),
          );
          await capture('login');
          await tester.ensureVisible(
            find.widgetWithText(FilledButton, 'Login'),
          );
          await tester.tap(find.widgetWithText(FilledButton, 'Login'));
          await tester.pumpAndSettle();
          final email = find.widgetWithText(TextFormField, 'Email address');
          await tester.ensureVisible(email);
          await tester.showKeyboard(email);
          if (small) {
            tester.view.viewInsets = const FakeViewPadding(bottom: 240);
          }
          await tester.enterText(email, 'invalid');
          await tester.pumpAndSettle();
          expect(find.text('Enter a valid email address.'), findsOneWidget);
          await capture('login_validation');
          final login = find.widgetWithText(FilledButton, 'Login');
          await tester.ensureVisible(login);
          await tester.pumpAndSettle();
          expect(login.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
