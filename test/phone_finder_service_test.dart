import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flipperlib/flipperlib.dart' hide File;
import 'package:flipperlib/flipperlib.dart' as fl show File;
import 'package:flutter_test/flutter_test.dart';
import 'package:qunleashed/services/phone_finder/ringer.dart';
import 'package:qunleashed/services/phone_finder/service.dart';
import 'package:qunleashed/services/phone_finder/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_app_client.dart';
import 'fake_device.dart';

/// A Flipper with the two files Phone Finder talks through.
class _Flipper extends FakeAppClient {
  final _states = StreamController<FlipperConnectionState>.broadcast();
  final signals = <String>[];
  String? request;
  bool appOpen = true;
  int reads = 0;

  /// This many reads from now are refused, as when both sides have the file.
  int refusals = 0;

  FlipperDevice device = ble('aa:bb');

  _Flipper() {
    connected = false;
  }

  @override
  bool get isRpcReady => connected;

  @override
  FlipperDevice? get connectedDevice => connected ? device : null;

  @override
  Stream<FlipperConnectionState> get connectionStream => _states.stream;

  void link({required bool up}) {
    connected = up;
    _states.add(
      FlipperConnectionState(
        mode: up ? FlipperMode.rpc : FlipperMode.disconnected,
        device: device,
        connected: up,
      ),
    );
  }

  @override
  Future<List<Main>> callRpcFrames(
    Main request, {
    Duration timeout = const Duration(seconds: 8),
    FlipperRequestPriority priority = FlipperRequestPriority.unattended,
    void Function(Main frame)? onFrame,
    void Function()? onSent,
    bool retainFrames = true,
    bool interleavable = false,
    bool pipelined = true,
  }) async {
    if (request.hasStorageReadRequest()) {
      reads++;
      if (refusals > 0) {
        refusals--;
        throw FlipperRpcException(Main());
      }
      final text = this.request;
      if (text == null) throw FlipperRpcStorageNotExistException(Main());
      return [
        Main(
          storageReadResponse: ReadResponse(
            file: fl.File(data: utf8.encode(text)),
          ),
        ),
      ];
    }
    if (request.hasAppLockStatusRequest()) {
      return [Main(appLockStatusResponse: LockStatusResponse(locked: appOpen))];
    }
    if (request.hasStorageDeleteRequest()) {
      expect(request.storageDeleteRequest.path, finderRequestPath);
      this.request = null;
      return const [];
    }
    expect(request.storageWriteRequest.path, finderRssiPath);
    signals.add(utf8.decode(request.storageWriteRequest.file.data));
    return const [];
  }
}

class _Ringer implements PhoneRinger {
  final log = <String>[];
  bool dismissed = false;

  @override
  Future<void> ring(PhoneFinderSettings settings) async => log.add('ring');

  @override
  Future<void> silence() async => log.add('silence');

  @override
  Future<bool> wasDismissed() async => dismissed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Flipper flipper;
  late _Ringer ringer;
  late PhoneFinderSettings settings;
  late List<bool> enabled;

  /// Runs [body] with the service started on a fake clock.
  void run(void Function(FakeAsync async) body, {bool on = true}) {
    fakeAsync((async) {
      SharedPreferences.setMockInitialValues({'phone_finder.enabled': on});
      flipper = _Flipper();
      ringer = _Ringer();
      settings = PhoneFinderSettings();
      enabled = [];
      final service = PhoneFinderService(
        client: flipper,
        settings: settings,
        ringer: ringer,
        onEnabled: enabled.add,
        readRssi: (_) async => -63,
      );
      unawaited(service.start());
      async.flushMicrotasks();
      body(async);
      unawaited(service.stop());
      async.elapse(const Duration(seconds: 2));
    });
  }

  test('rings, reports the signal, mutes, and stops with the request', () {
    run((async) {
      flipper.request = 'ring';
      flipper.link(up: true);
      async.elapse(const Duration(milliseconds: 1500));
      expect(ringer.log, ['ring']);
      expect(flipper.signals, ['-63 1', '-63 2']);

      flipper.request = 'quiet';
      async.elapse(const Duration(seconds: 2));
      expect(ringer.log, ['ring', 'silence']);
      expect(flipper.signals, hasLength(4), reason: 'the meter goes on');

      flipper.request = 'ring';
      async.elapse(const Duration(seconds: 1));
      flipper.request = null;
      async.elapse(const Duration(seconds: 1));
      expect(ringer.log, ['ring', 'silence', 'ring', 'silence']);
    });
  });

  test('switched off, it does not even look', () {
    run(on: false, (async) {
      flipper.request = 'ring';
      flipper.link(up: true);
      async.elapse(const Duration(seconds: 5));
      expect(flipper.reads, 0);
      expect(ringer.log, isEmpty);
      expect(enabled, isEmpty);

      unawaited(settings.setEnabled(true));
      async.elapse(const Duration(seconds: 1));
      expect(ringer.log, ['ring']);

      unawaited(settings.setEnabled(false));
      async.elapse(const Duration(seconds: 1));
      expect(ringer.log, ['ring', 'silence']);
      expect(enabled, [true, false]);
    });
  });

  test('stops looking a while after a connect, and starts with the next', () {
    run((async) {
      flipper.link(up: true);
      async.elapse(const Duration(minutes: 2));
      final reads = flipper.reads;
      expect(reads, PhoneFinderService.lookFor.inSeconds);
      flipper.request = 'ring';
      async.elapse(const Duration(minutes: 2));
      expect(flipper.reads, reads);
      expect(ringer.log, isEmpty);

      flipper.link(up: false);
      async.elapse(const Duration(seconds: 1));
      flipper.link(up: true);
      async.elapse(const Duration(seconds: 1));
      expect(ringer.log, ['ring']);
    });
  });

  test('looks for longer than a quick drop, so a second call needs none', () {
    expect(
      PhoneFinderService.lookFor,
      greaterThan(FlipperClient.quickDropWindow),
    );
  });

  test('Found it on the phone ends the search on the Flipper', () {
    run((async) {
      flipper.request = 'ring';
      flipper.link(up: true);
      async.elapse(const Duration(seconds: 1));
      ringer.dismissed = true;
      async.elapse(const Duration(seconds: 2));
      expect(flipper.request, isNull);
      expect(ringer.log, ['ring', 'silence']);
    });
  });

  test('rings for two minutes, or on and on with that switched off', () {
    run((async) {
      flipper.request = 'ring';
      flipper.link(up: true);
      async.elapse(const Duration(seconds: 115));
      expect(ringer.log, ['ring']);
      async.elapse(const Duration(seconds: 10));
      expect(ringer.log, ['ring', 'silence']);
      expect(flipper.request, isNull);
    });
    run((async) {
      unawaited(settings.setAutoStop(false));
      flipper.request = 'ring';
      flipper.link(up: true);
      async.elapse(const Duration(minutes: 10));
      expect(ringer.log, ['ring']);
      expect(flipper.request, 'ring');
    });
  });

  test(
    'a short gap in the link does not stop the ringing, a long one does',
    () {
      run((async) {
        flipper.request = 'ring';
        flipper.link(up: true);
        async.elapse(const Duration(seconds: 2));
        flipper.link(up: false);
        async.elapse(const Duration(seconds: 20));
        flipper.link(up: true);
        async.elapse(const Duration(seconds: 40));
        expect(ringer.log, ['ring']);

        flipper.link(up: false);
        async.elapse(const Duration(seconds: 31));
        expect(ringer.log, ['ring', 'silence']);
      });
    },
  );

  test('a request left by a crash is removed and rings nothing', () {
    run((async) {
      flipper
        ..appOpen = false
        ..request = 'ring'
        ..link(up: true);
      async.elapse(const Duration(seconds: 3));
      expect(flipper.request, isNull);
      expect(ringer.log, isEmpty);
    });
  });

  test('a file the Flipper has open is asked for again', () {
    run((async) {
      flipper.request = 'ring';
      flipper.link(up: true);
      async.elapse(const Duration(seconds: 2));
      final before = flipper.signals.length;
      flipper.refusals = 3;
      async.elapse(const Duration(seconds: 6));
      expect(ringer.log, ['ring']);
      expect(flipper.signals.length, greaterThan(before));
    });
  });

  test('a cable carries no signal to measure', () {
    run((async) {
      flipper
        ..device = usb('ttyACM0')
        ..request = 'ring'
        ..link(up: true);
      async.elapse(const Duration(seconds: 3));
      expect(flipper.reads, 0);
    });
  });
}
