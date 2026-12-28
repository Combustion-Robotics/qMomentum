import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../components/cardlist.dart';
import '../../../components/icon.dart';
import '../../../components/navigation.dart';
import '../../../components/notification.dart';
import '../../../components/permission_notice.dart';
import '../../../services/guarded.dart';
import '../../../services/localization/l10n.dart';
import '../../../services/logging.dart';
import '../../../services/permissions/permission.dart';
import '../../../services/phone_finder/ringer.dart';
import '../../../services/phone_finder/settings.dart';
import '../../../theme/theme.dart';
import '../phone_finder_scope.dart';

/// A switch, or a row that opens something when it has no [value].
class _Item {
  const _Item({
    required this.title,
    required this.subtitle,
    required this.onTap,
  }) : value = null;

  _Item.toggle({
    required this.title,
    required this.subtitle,
    required bool this.value,
    required Future<void> Function(bool) set,
  }) : onTap = (() => unawaited(
         // Never rejects: the setters go through `persistSetting`.
         guarded('[PhoneFinder] change a setting', () => set(!value)),
       ));

  final String title;
  final String subtitle;
  final bool? value;
  final VoidCallback onTap;
}

/// Whether the Flipper may ring this phone, how it rings, and the way to get
/// the app onto the Flipper.
class PhoneFinderSettingsPage extends StatelessWidget {
  const PhoneFinderSettingsPage({super.key});

  /// Built for Momentum by `.github/workflows/phone-finder-app.yml`. The page
  /// this opens says so when the connected Flipper cannot run it.
  static const String _asset = 'assets/flipper/phone_finder.fap';

  Future<void> _install(BuildContext context) async {
    final data = await rootBundle.load(_asset);
    if (!context.mounted) return;
    await openRoute(
      context,
      AppRoute.installApp,
      args: InstallAppArgs(
        fileName: 'phone_finder.fap',
        bytes: Uint8List.sublistView(data),
      ),
    );
  }

  Future<void> _pickSound(
    BuildContext context,
    PhoneFinderSettings settings,
  ) async {
    try {
      final picked = await pickPhoneFinderSound(settings.sound);
      if (picked != null) await settings.setSound(picked.uri, picked.name);
    } on PlatformException catch (e) {
      LogService.warn('[PhoneFinder] sound picker: ${e.message}');
      if (!context.mounted) return;
      context.showNotification(
        context.l10n.phoneFinderSoundFailed,
        type: QNotificationType.error,
      );
    }
  }

  Widget _tile(BuildContext context, _Item item) {
    final colors = context.appColors;
    final value = item.value;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 14,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.subtitle,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 12,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (value != null)
          Switch(
            value: value,
            activeThumbColor: colors.accent,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: (_) => item.onTap(),
          )
        else
          QIcon(
            asset: 'assets/ic/nav/navigate-tool.svg',
            color: colors.textMuted,
            size: 16,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    final settings = PhoneFinderScope.maybeOf(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(l10n.settingsPhoneFinderTitle),
        backgroundColor: colors.background,
        surfaceTintColor: colors.transparent,
      ),
      body: settings == null
          ? null
          : ListView(
              padding: const EdgeInsets.symmetric(vertical: 10),
              children: [
                // Without it Android shows no ringing notification, and that
                // is what makes the sound.
                PermissionNotice(
                  permission: AppPermission.serviceNotification,
                  severity: PermissionNoticeSeverity.informational,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  icon: Icons.notifications_off_outlined,
                  title: l10n.permissionServiceNotificationTitle,
                  body: l10n.permissionServiceNotificationBody,
                  onAction: () => unawaited(
                    guarded(
                      '[PhoneFinder] open the permission settings',
                      () => openPermissionSettings(
                        context,
                        '[PhoneFinder] opening app settings',
                      ),
                    ),
                  ),
                ),
                GroupedCardList<_Item>(
                  items: [
                    _Item.toggle(
                      title: l10n.phoneFinderEnabled,
                      subtitle: l10n.phoneFinderEnabledSubtitle,
                      value: settings.enabled,
                      set: settings.setEnabled,
                    ),
                    _Item(
                      title: l10n.phoneFinderInstall,
                      subtitle: l10n.phoneFinderInstallSubtitle,
                      onTap: () => unawaited(
                        guarded(
                          '[PhoneFinder] open the installer',
                          () => _install(context),
                        ),
                      ),
                    ),
                  ],
                  onTap: (item) => item.onTap,
                  itemBuilder: _tile,
                ),
                const SizedBox(height: 10),
                GroupedCardList<_Item>(
                  title: l10n.phoneFinderGroupRinging,
                  items: [
                    _Item(
                      title: l10n.phoneFinderSound,
                      subtitle:
                          settings.soundName ?? l10n.phoneFinderSoundDefault,
                      onTap: () => unawaited(
                        guarded(
                          '[PhoneFinder] pick a sound',
                          () => _pickSound(context, settings),
                        ),
                      ),
                    ),
                    _Item.toggle(
                      title: l10n.phoneFinderVibrate,
                      subtitle: l10n.phoneFinderVibrateSubtitle,
                      value: settings.vibrate,
                      set: settings.setVibrate,
                    ),
                    _Item.toggle(
                      title: l10n.phoneFinderFlash,
                      subtitle: l10n.phoneFinderFlashSubtitle,
                      value: settings.flash,
                      set: settings.setFlash,
                    ),
                    _Item.toggle(
                      title: l10n.phoneFinderFoundButton,
                      subtitle: l10n.phoneFinderFoundButtonSubtitle,
                      value: settings.foundButton,
                      set: settings.setFoundButton,
                    ),
                    _Item.toggle(
                      title: l10n.phoneFinderAutoStop,
                      subtitle: l10n.phoneFinderAutoStopSubtitle,
                      value: settings.autoStop,
                      set: settings.setAutoStop,
                    ),
                  ],
                  onTap: (item) => item.onTap,
                  itemBuilder: _tile,
                ),
              ],
            ),
    );
  }
}
