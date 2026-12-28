import 'dart:async';
import 'dart:convert';

import 'package:flipperlib/flipperlib.dart';
import 'package:universal_ble/universal_ble.dart' show UniversalBle;

import '../guarded.dart';
import 'ringer.dart';
import 'settings.dart';

const String _dir = '/ext/apps_data/phone_finder';

/// Written by the Flipper app: `ring` or `quiet`. Gone when the search is over,
/// whichever side ended it.
const String finderRequestPath = '$_dir/request';

/// Written here: the signal in dBm and a counter that says it is a new one.
const String finderRssiPath = '$_dir/rssi';

/// Rings this phone when the Phone Finder app on the Flipper asks, and tells
/// that app how strong the signal is.
///
/// The two talk through files on the Flipper, since an app opened there cannot
/// send this one anything. Reading for them all day would cost both batteries,
/// so it happens for [lookFor] after a connect and after a search. The Flipper
/// app restarts Bluetooth when it gets no answer, which makes a connect.
///
/// [lookFor] is longer than [FlipperClient.quickDropWindow] on purpose. A few
/// links in a row that end sooner than that make the client stop reconnecting,
/// and this way a second search so soon is answered without a restart.
///
/// The Flipper half is `flipper_apps/phone_finder/phone_finder.c`.
class PhoneFinderService {
  PhoneFinderService({
    required this._client,
    required this._settings,
    required this._ringer,
    required this._onEnabled,
    Future<int> Function(String deviceId)? readRssi,
    this.interval = const Duration(seconds: 1),
  }) : _readRssi = readRssi ?? UniversalBle.readRssi;

  static const Duration lookFor = Duration(seconds: 40);
  static const Duration ringFor = Duration(minutes: 2);

  /// How long the phone goes on ringing with the link gone. The Flipper may
  /// have been carried out of range for a moment.
  static const Duration ringWithoutLink = Duration(seconds: 30);

  /// Both sides open the same two files, and the one that comes second is
  /// refused. That passes; this many in a row does not.
  static const int _maxFailures = 5;

  final FlipperClient _client;
  final PhoneFinderSettings _settings;
  final PhoneRinger _ringer;
  final void Function(bool enabled) _onEnabled;
  final Future<int> Function(String deviceId) _readRssi;
  final Duration interval;

  StreamSubscription<FlipperConnectionState>? _link;
  Timer? _linkLost;
  bool _enabled = false;

  /// The Flipper the loop is for, and which loop is the current one: one that
  /// waits on a link that has gone finds out here.
  String? _deviceId;
  int _run = 0;

  bool _ringing = false;
  int _ringingTicks = 0;
  int _counter = 0;

  Future<void> start() async {
    _settings.addListener(_onSettings);
    _link = _client.connectionStream.listen((_) => _onLink());
    await _settings.load();
    _onSettings();
  }

  Future<void> stop() async {
    _settings.removeListener(_onSettings);
    await _link?.cancel();
    _link = null;
    _enabled = false;
    _onLink();
  }

  void _onSettings() {
    if (_enabled == _settings.enabled) return;
    _enabled = _settings.enabled;
    _onEnabled(_enabled);
    _onLink();
  }

  void _onLink() {
    final device = _client.isRpcReady ? _client.connectedDevice : null;
    final id = _enabled && device != null && device.isBle ? device.id : null;
    if (id == _deviceId) return;
    _deviceId = id;
    final run = ++_run;
    _linkLost?.cancel();
    if (id != null) {
      unawaited(guarded('[PhoneFinder] answer', () => _look(run, id)));
    } else if (_ringing && _enabled) {
      _linkLost = Timer(ringWithoutLink, _silenceGuarded);
    } else {
      _silenceGuarded();
    }
  }

  void _silenceGuarded() =>
      unawaited(guarded('[PhoneFinder] stop ringing', _silence));

  Future<void> _look(int run, String deviceId) async {
    final limit = lookFor.inMilliseconds ~/ interval.inMilliseconds;
    var searching = false;
    var idle = 0;
    var failures = 0;
    try {
      while (run == _run && idle < limit) {
        try {
          final request = await _readRequest();
          if (run != _run) return;
          if (request == null) {
            searching = false;
            idle++;
            await _silence();
          } else if (searching || await _appIsOpen()) {
            if (run != _run) return;
            searching = true;
            idle = 0;
            await _serve(run, deviceId, request);
          } else {
            // Left behind by a Flipper that lost power in the middle.
            await _endSearch();
          }
          failures = 0;
        } on FlipperRpcException {
          if (++failures >= _maxFailures) rethrow;
        }
        await Future<void>.delayed(interval);
      }
    } finally {
      if (run == _run) await _silence();
    }
  }

  Future<void> _serve(int run, String deviceId, String request) async {
    if (_ringing) {
      _ringingTicks++;
      final tooLong = _settings.autoStop && interval * _ringingTicks >= ringFor;
      if (tooLong || await _ringer.wasDismissed()) {
        await _silence();
        await _endSearch();
        return;
      }
    }
    // Anything else is a request caught half written.
    if (request == 'ring' && !_ringing) {
      _ringing = true;
      _ringingTicks = 0;
      await _ringer.ring(_settings);
    } else if (request == 'quiet') {
      await _silence();
    }
    final rssi = await _readRssi(deviceId);
    if (run != _run) return;
    await _client.storageWrite(
      WriteRequest(
        path: finderRssiPath,
        file: File(data: utf8.encode('$rssi ${++_counter}')),
      ),
      priority: FlipperRequestPriority.unattended,
    );
  }

  Future<void> _silence() async {
    if (!_ringing) return;
    _ringing = false;
    await _ringer.silence();
  }

  /// Tells the Flipper app that the search is over.
  Future<void> _endSearch() =>
      _client.storageDelete(DeleteRequest(path: finderRequestPath));

  Future<bool> _appIsOpen() async {
    final status = await _client.appLockStatus();
    return status.items.any((item) => item.locked);
  }

  /// Null when the Flipper is not asking, which is the usual answer.
  Future<String?> _readRequest() async {
    try {
      final reply = await _client.storageRead(
        ReadRequest(path: finderRequestPath),
      );
      return utf8.decode([for (final part in reply.items) ...part.file.data]);
    } on FlipperRpcStorageNotExistException {
      return null;
    }
  }
}
