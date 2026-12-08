import CommonCrypto
import CoreBluetooth
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let ble = BlueMarkBle()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Channels must be created once the implicit engine exists.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BlueMarkBle") {
      ble.attach(messenger: registrar.messenger())
    }
  }
}

/// Native side of `lib/services/ble_service.dart` (protocol v2).
///
/// iOS only advertises service UUIDs (and a local name), never manufacturer
/// data, which is why protocol v2 carries the token in a 128-bit service UUID.
/// iOS moves service UUIDs into an "overflow" area when the app is in the
/// background, so students keep BlueMark open for the few seconds a check-in
/// takes.
final class BlueMarkBle: NSObject, FlutterStreamHandler, CBPeripheralManagerDelegate,
  CBCentralManagerDelegate
{
  private static let magic: [UInt8] = [0xB1, 0x4D, 0x02]
  private static let eidLength = 13

  private var methodChannel: FlutterMethodChannel?
  private var eventChannel: FlutterEventChannel?
  private var sink: FlutterEventSink?

  private var peripheral: CBPeripheralManager?
  private var central: CBCentralManager?

  // Advertising
  private var studentKey: Data?
  private var classCode: String?
  private var slotSeconds = 30
  private var currentSlot: Int64 = -1
  private var deadline: Date?
  private var wantAdvertising = false
  private var advertising = false
  private var advertiseError: String?
  private var rotateTimer: Timer?

  // Scanning
  private var wantScanning = false
  private var scanning = false
  private var pending: [Data: Int] = [:]
  private var flushTimer: Timer?

  func attach(messenger: FlutterBinaryMessenger) {
    let method = FlutterMethodChannel(name: "bluemark/ble", binaryMessenger: messenger)
    method.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "unavailable", message: nil, details: nil))
        return
      }
      self.handle(call, result: result)
    }
    let events = FlutterEventChannel(name: "bluemark/ble/events", binaryMessenger: messenger)
    events.setStreamHandler(self)
    methodChannel = method
    eventChannel = events
  }

  // MARK: FlutterStreamHandler

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    sink = events
    emitState()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  // MARK: Method calls

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "getState":
      result(stateMap())

    case "requestEnable":
      // iOS cannot switch Bluetooth on for the user. Creating a manager with
      // the power-alert option shows the system prompt that links to Settings.
      ensureCentral(showPowerAlert: true)
      result(adapterState() == "on")

    case "startAdvertising":
      guard let typed = args["studentKey"] as? FlutterStandardTypedData, typed.data.count >= 16
      else {
        result(
          FlutterError(code: "invalid_args", message: "studentKey is required", details: nil))
        return
      }
      studentKey = typed.data
      classCode = (args["classCode"] as? String).flatMap { $0.isEmpty ? nil : $0 }
      slotSeconds = max(5, min(300, args["slotSeconds"] as? Int ?? 30))
      let duration = max(10, min(900, args["durationSeconds"] as? Int ?? 180))
      deadline = Date().addingTimeInterval(TimeInterval(duration))
      wantAdvertising = true
      advertiseError = nil
      currentSlot = -1
      ensurePeripheral()
      if peripheral?.state == .poweredOn {
        rotate()
      }
      emitState()
      result(nil)

    case "stopAdvertising":
      stopAdvertising(error: nil)
      result(nil)

    case "startScan":
      wantScanning = true
      ensureCentral(showPowerAlert: false)
      if central?.state == .poweredOn {
        beginScan()
      }
      result(nil)

    case "stopScan":
      stopScan()
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: State

  private func adapterState() -> String {
    if let state = central?.state ?? peripheral?.state {
      switch state {
      case .poweredOn: return "on"
      case .poweredOff: return "off"
      case .unauthorized: return "unauthorized"
      case .unsupported: return "unsupported"
      default: return "unknown"
      }
    }
    if #available(iOS 13.1, *) {
      switch CBManager.authorization {
      case .denied, .restricted: return "unauthorized"
      default: break
      }
    }
    return "unknown"
  }

  private func stateMap() -> [String: Any] {
    var map: [String: Any] = [
      "type": "state",
      "adapter": adapterState(),
      "advertising": advertising,
      "advertiseUntil": Int64((deadline?.timeIntervalSince1970 ?? 0) * 1000),
      "scanning": scanning,
      "sdkInt": 0,
      "canAdvertise": true,
    ]
    if let error = advertiseError {
      map["advertiseError"] = error
    }
    return map
  }

  private func emitState() {
    sink?(stateMap())
  }

  // MARK: Advertising

  private func ensurePeripheral() {
    if peripheral == nil {
      peripheral = CBPeripheralManager(
        delegate: self, queue: nil,
        options: [CBPeripheralManagerOptionShowPowerAlertKey: true])
    }
  }

  func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
    switch peripheral.state {
    case .poweredOn:
      if wantAdvertising {
        currentSlot = -1
        rotate()
      }
    case .poweredOff:
      if wantAdvertising { stopAdvertising(error: "bluetooth_off") }
    case .unauthorized:
      if wantAdvertising { stopAdvertising(error: "permission") }
    case .unsupported:
      if wantAdvertising { stopAdvertising(error: "unsupported") }
    default:
      break
    }
    emitState()
  }

  func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
    if let error = error {
      stopAdvertising(error: error.localizedDescription)
      return
    }
    advertising = true
    advertiseError = nil
    emitState()
  }

  /// Re-advertises when the slot changes, then sleeps until the next boundary.
  private func rotate() {
    rotateTimer?.invalidate()
    rotateTimer = nil
    guard wantAdvertising, let key = studentKey, let manager = peripheral,
      manager.state == .poweredOn
    else { return }

    if let deadline = deadline, Date() >= deadline {
      stopAdvertising(error: nil)
      return
    }

    let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
    let slotMs = Int64(slotSeconds) * 1000
    let slot = nowMs / slotMs
    if slot != currentSlot {
      currentSlot = slot
      let token = BlueMarkBle.token(key: key, slot: slot, code: classCode)
      manager.stopAdvertising()
      manager.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [CBUUID(data: token)]])
    }

    var delay = Double((slot + 1) * slotMs - nowMs + 50) / 1000.0
    if let deadline = deadline {
      delay = min(delay, deadline.timeIntervalSinceNow)
    }
    rotateTimer = Timer.scheduledTimer(withTimeInterval: max(0.25, delay), repeats: false) {
      [weak self] _ in
      self?.rotate()
    }
  }

  private func stopAdvertising(error: String?) {
    rotateTimer?.invalidate()
    rotateTimer = nil
    wantAdvertising = false
    if peripheral?.state == .poweredOn {
      peripheral?.stopAdvertising()
    }
    advertising = false
    deadline = nil
    studentKey = nil
    classCode = nil
    advertiseError = error
    emitState()
  }

  static func token(key: Data, slot: Int64, code: String? = nil) -> Data {
    var message = Data("BM2/eid/".utf8)
    let s = UInt32(truncatingIfNeeded: slot)
    message.append(contentsOf: [
      UInt8((s >> 24) & 0xFF), UInt8((s >> 16) & 0xFF), UInt8((s >> 8) & 0xFF), UInt8(s & 0xFF),
    ])
    if let code = code, !code.isEmpty {
      message.append(Data(code.utf8))
    }
    var out = Data(magic)
    out.append(hmacSha256(key: key, message: message).prefix(eidLength))
    return out
  }

  static func hmacSha256(key: Data, message: Data) -> Data {
    var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
    key.withUnsafeBytes { keyPtr in
      message.withUnsafeBytes { messagePtr in
        CCHmac(
          CCHmacAlgorithm(kCCHmacAlgSHA256), keyPtr.baseAddress, key.count,
          messagePtr.baseAddress, message.count, &digest)
      }
    }
    return Data(digest)
  }

  // MARK: Scanning

  private func ensureCentral(showPowerAlert: Bool) {
    if central == nil {
      central = CBCentralManager(
        delegate: self, queue: nil,
        options: [CBCentralManagerOptionShowPowerAlertKey: showPowerAlert])
    }
  }

  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    if central.state == .poweredOn {
      if wantScanning { beginScan() }
    } else {
      scanning = false
      flushTimer?.invalidate()
      flushTimer = nil
    }
    emitState()
  }

  private func beginScan() {
    guard let manager = central, manager.state == .poweredOn else { return }
    // Token UUIDs rotate, so iOS cannot filter on them; filter in didDiscover.
    manager.scanForPeripherals(
      withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    scanning = true
    flushTimer?.invalidate()
    flushTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
      self?.flush()
    }
    emitState()
  }

  private func stopScan() {
    wantScanning = false
    if central?.state == .poweredOn {
      central?.stopScan()
    }
    scanning = false
    flushTimer?.invalidate()
    flushTimer = nil
    pending.removeAll()
    emitState()
  }

  func centralManager(
    _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any], rssi RSSI: NSNumber
  ) {
    let rssi = RSSI.intValue
    if rssi >= 0 || rssi == 127 { return }
    guard let uuids = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] else {
      return
    }
    for uuid in uuids {
      let bytes = [UInt8](uuid.data)
      guard bytes.count == 16, bytes[0] == BlueMarkBle.magic[0], bytes[1] == BlueMarkBle.magic[1],
        bytes[2] == BlueMarkBle.magic[2]
      else { continue }
      let key = Data(bytes)
      if let previous = pending[key], previous >= rssi { continue }
      pending[key] = rssi
    }
  }

  /// Coalesces packets into one event every 500 ms (max RSSI per token).
  private func flush() {
    guard !pending.isEmpty else { return }
    var tokens: [FlutterStandardTypedData] = []
    var rssi: [Int] = []
    for (data, value) in pending {
      tokens.append(FlutterStandardTypedData(bytes: data))
      rssi.append(value)
    }
    pending.removeAll()
    sink?(["type": "scan", "tokens": tokens, "rssi": rssi])
  }
}
