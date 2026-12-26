import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qunleashed/components/config.dart';
import 'package:qunleashed/pages/devices/firmware/directory.dart';
import 'package:qunleashed/pages/devices/firmware/matcher.dart';
import 'package:qunleashed/theme/theme.dart';

import 'firmware_fixture.dart';

final FirmwareEntry momentum = QAppConfig.firmware.firmwares.firstWhere(
  (f) => f.shortName == 'mntm',
);

InstallAction resolve({
  required String latest,
  required String installed,
  String channel = 'release',
  String? commit,
}) => FirmwareMatcher(
  entry: momentum,
  latestVersion: latest,
  deviceVersion: installed,
  deviceInfo: {'firmware_commit': ?commit},
  selectedChannelId: channel,
  selectedVariant: UnleashedVariant.base,
).resolve();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetFirmwareState);

  test('Momentum reads its own directory', () {
    expect(
      parserForEntry(momentum).directoryUrl,
      'https://up.momentum-fw.dev/firmware/directory.json',
    );
  });

  test('a release is compared by its tag', () {
    expect(
      resolve(latest: 'mntm-012', installed: 'mntm-012'),
      InstallAction.noUpdate,
    );
    expect(
      resolve(latest: 'mntm-012', installed: 'mntm-011'),
      InstallAction.update,
    );
    expect(
      resolve(latest: 'mntm-012', installed: 'unlshd-091'),
      InstallAction.install,
    );
  });

  test('a dev build is compared by its commit', () {
    for (final latest in ['abcdef12', 'mntm-dev-abcdef12']) {
      InstallAction dev(String commit) => resolve(
        latest: latest,
        installed: 'mntm-dev',
        channel: 'development',
        commit: commit,
      );
      expect(dev('abcdef12'), InstallAction.noUpdate);
      expect(dev('99999999'), InstallAction.update);
    }
    expect(
      resolve(latest: 'mntm-012', installed: 'mntm-dev', commit: 'abcdef12'),
      InstallAction.install,
    );
  });

  test('a Momentum device turns the app to the Momentum theme', () {
    final theme = QAppThemeController.instance;
    theme.syncFirmwareFromDeviceInfo({
      'firmware_version': 'mntm-012',
      'firmware_origin_fork': 'Momentum',
      'firmware_origin_git': 'https://github.com/Next-Flip/Momentum-Firmware',
    });
    expect(theme.activeFirmware.shortName, 'mntm');
    expect(theme.brightness, Brightness.dark);
    expect(theme.accent, momentum.colors.primary);

    theme.setActiveFirmware(unleashed);
    expect(theme.accent, unleashed.colors.primary);
  });
}
