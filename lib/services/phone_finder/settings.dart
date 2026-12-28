import '../logging.dart';
import '../prefs_reader.dart';
import '../settings/persist.dart';
import '../settings/store.dart';

/// Whether the Flipper may ring this phone, and how the phone rings.
///
/// Off until the user turns it on: it keeps the app running in the background,
/// and whoever holds the Flipper can make the phone ring.
class PhoneFinderSettings extends PrefsBackedSettings {
  static const String _prefEnabled = 'phone_finder.enabled';
  static const String _prefSound = 'phone_finder.sound';
  static const String _prefSoundName = 'phone_finder.sound_name';
  static const String _prefVibrate = 'phone_finder.vibrate';
  static const String _prefFlash = 'phone_finder.flash';
  static const String _prefFoundButton = 'phone_finder.found_button';
  static const String _prefAutoStop = 'phone_finder.auto_stop';

  bool _enabled = false;
  String? _sound;
  String? _soundName;
  bool _vibrate = true;
  bool _flash = false;
  bool _foundButton = true;
  bool _autoStop = true;

  bool get enabled => _enabled;

  /// The address of the chosen sound, or null for the system's alarm sound.
  String? get sound => _sound;

  /// What the system calls [sound], where it gave a name.
  String? get soundName => _soundName;

  bool get vibrate => _vibrate;
  bool get flash => _flash;
  bool get foundButton => _foundButton;
  bool get autoStop => _autoStop;

  @override
  void readFrom(PrefsReader reader) {
    _enabled = reader.or(_prefEnabled, false);
    _sound = reader.orNull(_prefSound);
    _soundName = reader.orNull(_prefSoundName);
    _vibrate = reader.or(_prefVibrate, true);
    _flash = reader.or(_prefFlash, false);
    _foundButton = reader.or(_prefFoundButton, true);
    _autoStop = reader.or(_prefAutoStop, true);
    reader.report('[PhoneFinder]');
  }

  @override
  void onLoadFailed(Object error, StackTrace stack) {
    LogService.warn(
      '[PhoneFinder] load failed: ${LogService.describe(error, stack)}',
    );
  }

  @override
  void resetFields() {
    _enabled = false;
    _sound = _soundName = null;
    _vibrate = true;
    _flash = false;
    _foundButton = true;
    _autoStop = true;
  }

  Future<void> setEnabled(bool value) {
    _enabled = value;
    return _save(_prefEnabled, value);
  }

  Future<void> setVibrate(bool value) {
    _vibrate = value;
    return _save(_prefVibrate, value);
  }

  Future<void> setFlash(bool value) {
    _flash = value;
    return _save(_prefFlash, value);
  }

  Future<void> setFoundButton(bool value) {
    _foundButton = value;
    return _save(_prefFoundButton, value);
  }

  Future<void> setAutoStop(bool value) {
    _autoStop = value;
    return _save(_prefAutoStop, value);
  }

  Future<void> setSound(String uri, String? name) async {
    _sound = uri;
    _soundName = name;
    notifyListeners();
    await persistSetting(
      _prefSound,
      (prefs) => prefs.setString(_prefSound, uri),
    );
    await persistSetting(
      _prefSoundName,
      (prefs) => name == null
          ? prefs.remove(_prefSoundName)
          : prefs.setString(_prefSoundName, name),
    );
  }

  Future<void> _save(String key, bool value) async {
    notifyListeners();
    await persistSetting(key, (prefs) => prefs.setBool(key, value));
  }
}
