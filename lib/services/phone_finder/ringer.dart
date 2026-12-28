import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../localization/l10n.dart';
import '../notifications/notification_center.dart';
import 'settings.dart';

const MethodChannel _channel = MethodChannel('qunleashed/phone_finder');

/// Opens the system's sound picker on [current]. Null when the user backs out.
/// Throws a [PlatformException] when there is no picker to open.
Future<({String uri, String? name})?> pickPhoneFinderSound(
  String? current,
) async {
  final picked = await _channel.invokeMapMethod<String, Object?>(
    'pickSound',
    current,
  );
  final uri = picked?['uri'];
  if (uri is! String || uri.isEmpty) return null;
  return (uri: uri, name: picked?['name'] as String?);
}

/// Makes the phone noticeable, for [PhoneFinderService].
abstract interface class PhoneRinger {
  Future<void> ring(PhoneFinderSettings settings);

  Future<void> silence();

  /// Whether the user has stopped the ringing on the phone since [ring].
  Future<bool> wasDismissed();
}

/// Rings with a notification and not with a player of its own: Android plays
/// the sound, so it needs no audio focus and works with the screen off, and
/// one played as an alarm is heard on silent.
class AndroidPhoneRinger implements PhoneRinger {
  static const int _notificationId = 2003;
  static const String _channelPrefix = 'phone_finder';
  static const String _alarmSound = 'content://settings/system/alarm_alert';

  /// `Notification.FLAG_INSISTENT`: over and over until dismissed.
  static const int _insistent = 4;

  FlutterLocalNotificationsPlugin get _plugin =>
      NotificationCenter.instance.plugin;

  /// Whether the notification has been up since the last [ring]. One the user
  /// does not allow never is, and that is not a dismissal.
  bool _seen = false;

  @override
  Future<void> ring(PhoneFinderSettings settings) async {
    _seen = false;
    final center = NotificationCenter.instance;
    // Push notifications do this at startup, unless Firebase is not there.
    if (!center.isReady) await center.initialize(requestPermissions: false);
    if (settings.flash) await _channel.invokeMethod<void>('blink', true);

    final sound = settings.sound ?? _alarmSound;
    final vibrate = settings.vibrate;
    // Android fixes a channel's sound and vibration when it is made, so each
    // choice is a channel of its own, and the one before it is removed.
    final channelId =
        '${_channelPrefix}_${vibrate ? 'v' : 's'}_${_stableHash(sound)}';
    await _removeOtherChannels(channelId);
    await _plugin.show(
      id: _notificationId,
      title: l10n.notificationPhoneFinderTitle,
      body: l10n.notificationPhoneFinderBody,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          l10n.notificationChannelPhoneFinder,
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          visibility: NotificationVisibility.public,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          sound: UriAndroidNotificationSound(sound),
          enableVibration: vibrate,
          vibrationPattern: vibrate
              ? Int64List.fromList([0, 800, 400, 800, 400])
              : null,
          additionalFlags: Int32List.fromList([_insistent]),
          actions: [
            if (settings.foundButton)
              AndroidNotificationAction(
                'found',
                l10n.notificationPhoneFinderFound,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Future<void> silence() async {
    await _channel.invokeMethod<void>('blink', false);
    await _plugin.cancel(id: _notificationId);
  }

  @override
  Future<bool> wasDismissed() async {
    final active = await _plugin.getActiveNotifications();
    final up = active.any((shown) => shown.id == _notificationId);
    if (up) _seen = true;
    return _seen && !up;
  }

  Future<void> _removeOtherChannels(String keep) async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;
    for (final channel in await android.getNotificationChannels() ?? const []) {
      if (channel.id.startsWith(_channelPrefix) && channel.id != keep) {
        await android.deleteNotificationChannel(channelId: channel.id);
      }
    }
  }

  /// Not `hashCode`, which may differ from one launch to the next.
  static String _stableHash(String text) => text.codeUnits
      .fold<int>(7, (hash, unit) => (hash * 31 + unit) & 0x3fffffff)
      .toRadixString(36);
}
