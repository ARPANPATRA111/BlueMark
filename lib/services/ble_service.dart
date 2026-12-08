import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/utils/app_logger.dart';
import 'ble_protocol.dart';

/// Radio availability as reported by the OS.
enum BluetoothAvailability { on, off, turning, unauthorized, unsupported, unknown }

class BleException implements Exception {
  const BleException(this.code, [this.detail]);

  /// Machine-readable reason (`bluetooth_off`, `permission`, `unsupported`…),
  /// mapped to localized copy by the UI.
  final String code;
  final String? detail;

  @override
  String toString() => detail == null ? code : '$code: $detail';
}

class BleStatus {
  const BleStatus({
    this.availability = BluetoothAvailability.unknown,
    this.advertising = false,
    this.advertiseError,
    this.advertiseUntil,
    this.scanning = false,
    this.scanError,
    this.sdkInt = 0,
    this.canAdvertise = true,
  });

  final BluetoothAvailability availability;
  final bool advertising;
  final String? advertiseError;
  final DateTime? advertiseUntil;
  final bool scanning;
  final String? scanError;

  /// Android API level, `0` on iOS.
  final int sdkInt;
  final bool canAdvertise;

  bool get isOn => availability == BluetoothAvailability.on;

  factory BleStatus.fromMap(Map<dynamic, dynamic> map) {
    final until = (map['advertiseUntil'] as num?)?.toInt() ?? 0;
    return BleStatus(
      availability: _parseAvailability(map['adapter']?.toString()),
      advertising: map['advertising'] == true,
      advertiseError: map['advertiseError']?.toString(),
      advertiseUntil: until > 0 ? DateTime.fromMillisecondsSinceEpoch(until) : null,
      scanning: map['scanning'] == true,
      scanError: map['scanError']?.toString(),
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
      canAdvertise: map['canAdvertise'] != false,
    );
  }

  static BluetoothAvailability _parseAvailability(String? value) {
    switch (value) {
      case 'on':
        return BluetoothAvailability.on;
      case 'off':
        return BluetoothAvailability.off;
      case 'turning':
        return BluetoothAvailability.turning;
      case 'unauthorized':
        return BluetoothAvailability.unauthorized;
      case 'unsupported':
        return BluetoothAvailability.unsupported;
      default:
        return BluetoothAvailability.unknown;
    }
  }
}

/// One coalesced batch of BlueMark tokens heard by the scanner (≤ 2 per second).
class ScanBatch {
  const ScanBatch(this.tokens, this.rssi);

  final List<Uint8List> tokens;
  final List<int> rssi;
}

/// Thin Dart façade over the native `bluemark/ble` bridge
/// (Kotlin: `BleBridge` / `BleAdvertiseService`, Swift: `BlueMarkBle`).
///
/// All heavy lifting (token rotation, hardware scan filtering, batching)
/// happens natively, so Dart only wakes up for meaningful events.
class BleService {
  BleService._();

  static final BleService instance = BleService._();

  static const MethodChannel _method = MethodChannel('bluemark/ble');
  static const EventChannel _events = EventChannel('bluemark/ble/events');

  final StreamController<BleStatus> _statusController = StreamController<BleStatus>.broadcast();
  final StreamController<ScanBatch> _scanController = StreamController<ScanBatch>.broadcast();
  StreamSubscription<dynamic>? _eventSubscription;
  BleStatus _status = const BleStatus();

  BleStatus get status => _status;

  /// Drops the native event subscription so a test can install a new fake.
  @visibleForTesting
  void resetForTesting() {
    _eventSubscription?.cancel();
    _eventSubscription = null;
    _status = const BleStatus();
  }
  Stream<BleStatus> get statusStream {
    _ensureListening();
    return _statusController.stream;
  }

  Stream<ScanBatch> get scanBatches {
    _ensureListening();
    return _scanController.stream;
  }

  void _ensureListening() {
    _eventSubscription ??= _events.receiveBroadcastStream().listen(
      _onEvent,
      onError: (Object error, StackTrace stackTrace) {
        AppLogger.bleError('Native event stream error', error, stackTrace);
      },
    );
  }

  void _onEvent(dynamic event) {
    if (event is! Map) {
      return;
    }
    switch (event['type']) {
      case 'state':
        _status = BleStatus.fromMap(event);
        _statusController.add(_status);
      case 'scan':
        final tokens = (event['tokens'] as List?)?.whereType<Uint8List>().toList() ?? const <Uint8List>[];
        final rssi = (event['rssi'] as List?)?.map((e) => (e as num).toInt()).toList() ?? const <int>[];
        if (tokens.isNotEmpty && tokens.length == rssi.length) {
          _scanController.add(ScanBatch(tokens, rssi));
        }
    }
  }

  Future<BleStatus> refreshStatus() async {
    _ensureListening();
    try {
      final map = await _method.invokeMapMethod<dynamic, dynamic>('getState');
      if (map != null) {
        _status = BleStatus.fromMap(map);
        _statusController.add(_status);
      }
    } on MissingPluginException {
      _status = const BleStatus(availability: BluetoothAvailability.unsupported);
    } on PlatformException catch (error) {
      AppLogger.bleError('getState failed', error);
    }
    return _status;
  }

  /// Android shows the system "turn on Bluetooth" dialog. iOS cannot switch
  /// Bluetooth on, so it shows the system alert that links to Settings.
  Future<bool> requestEnable() async {
    try {
      return await _method.invokeMethod<bool>('requestEnable') ?? false;
    } on PlatformException catch (error) {
      AppLogger.bleError('requestEnable failed', error);
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Waits for the first status that satisfies [test], or returns the latest
  /// status after [timeout].
  Future<BleStatus> _waitFor(bool Function(BleStatus) test, Duration timeout) async {
    if (test(_status)) {
      return _status;
    }
    try {
      return await statusStream.firstWhere(test).timeout(timeout);
    } on TimeoutException {
      return _status;
    } on StateError {
      return _status;
    }
  }

  // ── Student: check-in broadcast ──

  /// Starts a time-boxed broadcast of the student's rotating token.
  ///
  /// Resolves once the radio is actually advertising; throws [BleException]
  /// with a machine-readable code otherwise.
  Future<void> startCheckIn({
    required Uint8List studentKey,
    required Duration duration,
    required String notificationTitle,
    required String notificationBody,
    String? classCode,
  }) async {
    _ensureListening();
    AppLogger.ble('startCheckIn for ${duration.inSeconds}s');
    try {
      await _method.invokeMethod<void>('startAdvertising', <String, dynamic>{
        'studentKey': studentKey,
        'slotSeconds': BleProtocol.slotSeconds,
        'durationSeconds': duration.inSeconds,
        'title': notificationTitle,
        'body': notificationBody,
        'classCode': classCode,
      });
    } on MissingPluginException {
      throw const BleException('unsupported');
    } on PlatformException catch (error) {
      throw BleException(error.code, error.message);
    }

    final result = await _waitFor(
      (s) => s.advertising || s.advertiseError != null,
      const Duration(seconds: 8),
    );
    if (!result.advertising) {
      throw BleException(result.advertiseError ?? 'advertise_timeout');
    }
  }

  /// Stops the broadcast. When [doneTitle] is given, Android posts a short
  /// "you're marked present" notification for students who locked the screen.
  Future<void> stopCheckIn({String? doneTitle, String? doneBody}) async {
    try {
      await _method.invokeMethod<void>('stopAdvertising', <String, dynamic>{
        'doneTitle': doneTitle,
        'doneBody': doneBody,
      });
    } on MissingPluginException {
      // Nothing to stop on unsupported platforms.
    } on PlatformException catch (error) {
      AppLogger.bleError('stopAdvertising failed', error);
    }
  }

  // ── Teacher: scanning ──

  Future<void> startScan({bool lowLatency = true}) async {
    _ensureListening();
    try {
      await _method.invokeMethod<void>('startScan', <String, dynamic>{'lowLatency': lowLatency});
    } on MissingPluginException {
      throw const BleException('unsupported');
    } on PlatformException catch (error) {
      throw BleException(error.code, error.message);
    }
  }

  Future<void> stopScan() async {
    try {
      await _method.invokeMethod<void>('stopScan');
    } on MissingPluginException {
      // Nothing to stop on unsupported platforms.
    } on PlatformException catch (error) {
      AppLogger.bleError('stopScan failed', error);
    }
  }
}
