import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qunleashed/components/codec/fap/info.dart';
import 'package:qunleashed/pages/option/pages/phone_finder.dart';
import 'package:qunleashed/pages/option/phone_finder_scope.dart';
import 'package:qunleashed/services/localization/l10n.dart';
import 'package:qunleashed/services/permissions/center.dart';
import 'package:qunleashed/services/permissions/scope.dart';
import 'package:qunleashed/services/phone_finder/settings.dart';
import 'package:qunleashed/theme/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'view_size.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(const {}));

  test('off until the user turns it on', () async {
    final settings = PhoneFinderSettings();
    await settings.load();
    expect(settings.enabled, isFalse);
    expect(settings.sound, isNull);
    expect(settings.vibrate, isTrue);
    expect(settings.flash, isFalse);
    expect(settings.foundButton, isTrue);
    expect(settings.autoStop, isTrue);
  });

  test('every choice comes back', () async {
    final first = PhoneFinderSettings();
    await first.load();
    await first.setEnabled(true);
    await first.setSound('content://media/7', 'Argon');
    await first.setVibrate(false);
    await first.setFlash(true);
    await first.setFoundButton(false);
    await first.setAutoStop(false);

    final next = PhoneFinderSettings();
    await next.load();
    expect(next.enabled, isTrue);
    expect(next.sound, 'content://media/7');
    expect(next.soundName, 'Argon');
    expect(next.vibrate, isFalse);
    expect(next.flash, isTrue);
    expect(next.foundButton, isFalse);
    expect(next.autoStop, isFalse);

    await next.setSound('content://media/8', null);
    final last = PhoneFinderSettings();
    await last.load();
    expect(last.sound, 'content://media/8');
    expect(last.soundName, isNull);
  });

  test('the Flipper app that ships with this one is whole', () {
    final info = FapInfo.parse(
      File('assets/flipper/phone_finder.fap').readAsBytesSync(),
    );
    expect(info?.isValid, isTrue);
    expect(info?.manifest?.name, 'Phone Finder');
    expect(info?.manifest?.hasIcon, isTrue);
    expect(info?.manifest?.isPlugin, isFalse);
  });

  testWidgets('the page switches each setting', (tester) async {
    sizeView(tester, const Size(400, 900));
    final settings = PhoneFinderSettings();
    await settings.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.dark, const Color(0xFFCC241D)),
        localizationsDelegates: L10n.localizationsDelegates,
        home: PermissionScope(
          notifier: PermissionCenter(probes: const {}),
          child: PhoneFinderScope(
            notifier: settings,
            child: const PhoneFinderSettingsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Let my Flipper ring this phone'));
    await tester.tap(find.text('Vibrate'));
    await tester.tap(find.text('Blink the flashlight'));
    await tester.tap(find.text('Found it button'));
    await tester.tap(find.text('Stop after 2 minutes'));
    await tester.pumpAndSettle();
    expect(settings.enabled, isTrue);
    expect(settings.vibrate, isFalse);
    expect(settings.flash, isTrue);
    expect(settings.foundButton, isFalse);
    expect(settings.autoStop, isFalse);
    expect(find.text('Default alarm sound'), findsOneWidget);
  });
}
