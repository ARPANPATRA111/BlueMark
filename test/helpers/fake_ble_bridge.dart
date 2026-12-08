
import 'package:bluetooth_attendance_tracker/services/ble_service.dart';
import 'package:bluetooth_attendance_tracker/services/hive_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the native `bluemark/ble` bridge (Kotlin / Swift) at the
/// platform-channel boundary, so whole screens can be driven end to end.
class FakeBleBridge {
  FakeBleBridge() {
    BleService.instance.resetForTesting();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    // connectivity_plus: report Wi-Fi, never change.
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (call) async => <String>['wifi'],
    );
    messenger.setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(onListen: (arguments, sink) {}),
    );
    messenger.setMockMethodCallHandler(const MethodChannel('bluemark/ble'), _handle);
    messenger.setMockStreamHandler(
      const EventChannel('bluemark/ble/events'),
      MockStreamHandler.inline(
        onListen: (arguments, sink) {
          _sink = sink;
          sink.success(_state());
        },
        onCancel: (arguments) => _sink = null,
      ),
    );
  }

  final List<MethodCall> calls = <MethodCall>[];
  MockStreamHandlerEventSink? _sink;

  String adapter = 'on';
  bool advertising = false;
  bool scanning = false;

  /// When false, `startAdvertising` never confirms (simulates a stuck radio).
  bool confirmAdvertising = true;

  Map<String, Object?> _state() => <String, Object?>{
        'type': 'state',
        'adapter': adapter,
        'advertising': advertising,
        'advertiseUntil': 0,
        'scanning': scanning,
        'sdkInt': 34,
        'canAdvertise': true,
      };

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call);
    switch (call.method) {
      case 'getState':
        return _state();
      case 'requestEnable':
        return adapter == 'on';
      case 'startAdvertising':
        if (confirmAdvertising) {
          advertising = true;
          _emitSoon();
        }
        return null;
      case 'stopAdvertising':
        advertising = false;
        _emitSoon();
        return null;
      case 'startScan':
        scanning = true;
        _emitSoon();
        return null;
      case 'stopScan':
        scanning = false;
        _emitSoon();
        return null;
    }
    return null;
  }

  void emitState() => _sink?.success(_state());

  /// Real radios report state changes asynchronously, after the call returns.
  void _emitSoon() => Future<void>.delayed(const Duration(milliseconds: 20), emitState);

  /// Plays a batch of heard tokens, exactly as the native scanner reports them.
  void emitScan(List<Uint8List> tokens, List<int> rssi) {
    _sink?.success(<String, Object?>{'type': 'scan', 'tokens': tokens, 'rssi': rssi});
  }

  Iterable<MethodCall> callsTo(String method) => calls.where((c) => c.method == method);
}

/// Opens Hive with in-memory boxes for one test file.
Future<void> openTestHive() => HiveService.instance.init(inMemory: true);

/// Pumps frames for [duration] without waiting for animations to settle
/// (screens with live timers never "settle").
Future<void> pumpFor(WidgetTester tester, Duration duration, {Duration step = const Duration(milliseconds: 100)}) async {
  var elapsed = Duration.zero;
  while (elapsed < duration) {
    await tester.pump(step);
    elapsed += step;
  }
}

/// Lets real file I/O (Hive) finish, then pumps the resulting frames.
Future<void> settleIo(WidgetTester tester, {int rounds = 3}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// A typical phone screen (390 × 844 pt).
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Unmounts the app and lets the bridge's last (simulated, delayed) state
/// event fire, so no timers outlive the test.
Future<void> unmountApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 100));
}
