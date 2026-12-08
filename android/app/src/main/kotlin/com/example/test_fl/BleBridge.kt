package com.example.test_fl

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import io.flutter.plugin.common.EventChannel

/**
 * Process-wide BLE state shared by the Flutter channel, the advertise service
 * and the scanner. Every event to Dart goes through [emit] on the main thread.
 */
object BleBridge {
    private val main = Handler(Looper.getMainLooper())
    private const val FLUSH_INTERVAL_MS = 500L

    var events: EventChannel.EventSink? = null
        set(value) {
            field = value
            if (value != null) appContext?.let { emitState(it) }
        }

    private var appContext: Context? = null

    // ── Advertising state (written by BleAdvertiseService) ──
    @Volatile var advertising = false
    @Volatile var advertiseError: String? = null
    @Volatile var advertiseUntil: Long = 0L

    // ── Scanning ──
    private var scanner: BluetoothLeScanner? = null
    private var scanCallback: ScanCallback? = null
    private var scanError: String? = null
    private val pending = HashMap<java.util.UUID, Int>()
    private val flushRunnable = object : Runnable {
        override fun run() {
            flushScanBatch()
            if (scanCallback != null) main.postDelayed(this, FLUSH_INTERVAL_MS)
        }
    }

    fun attach(context: Context) {
        appContext = context.applicationContext
    }

    fun adapter(context: Context): BluetoothAdapter? =
        (context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

    fun adapterState(context: Context): String {
        val adapter = adapter(context) ?: return "unsupported"
        return when (adapter.state) {
            BluetoothAdapter.STATE_ON -> "on"
            BluetoothAdapter.STATE_OFF -> "off"
            BluetoothAdapter.STATE_TURNING_ON, BluetoothAdapter.STATE_TURNING_OFF -> "turning"
            else -> "unknown"
        }
    }

    fun stateMap(context: Context): Map<String, Any?> = mapOf(
        "type" to "state",
        "adapter" to adapterState(context),
        "advertising" to advertising,
        "advertiseError" to advertiseError,
        "advertiseUntil" to advertiseUntil,
        "scanning" to (scanCallback != null),
        "scanError" to scanError,
        "sdkInt" to Build.VERSION.SDK_INT,
        "canAdvertise" to (adapter(context)?.isMultipleAdvertisementSupported ?: false),
    )

    fun emitState(context: Context) {
        val state = stateMap(context)
        main.post { events?.success(state) }
    }

    // ── Teacher scanning ──

    /**
     * Starts a scan that the controller filters in hardware on the 3-byte
     * BlueMark prefix, so the app only wakes up for BlueMark packets.
     */
    fun startScan(context: Context, lowLatency: Boolean): String? {
        stopScan(context, emit = false)
        val adapter = adapter(context) ?: return "unsupported"
        if (!adapter.isEnabled) return "bluetooth_off"
        val leScanner = adapter.bluetoothLeScanner ?: return "unsupported"

        val filter = ScanFilter.Builder()
            .setServiceUuid(ParcelUuid(BlueMarkToken.SCAN_PREFIX), ParcelUuid(BlueMarkToken.SCAN_MASK))
            .build()
        val settings = ScanSettings.Builder()
            .setScanMode(if (lowLatency) ScanSettings.SCAN_MODE_LOW_LATENCY else ScanSettings.SCAN_MODE_BALANCED)
            .setReportDelay(0)
            .build()

        val callback = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) = record(result)

            override fun onBatchScanResults(results: MutableList<ScanResult>) {
                results.forEach { record(it) }
            }

            override fun onScanFailed(errorCode: Int) {
                scanError = "scan_failed_$errorCode"
                scanCallback = null
                emitState(context)
            }
        }

        return try {
            leScanner.startScan(listOf(filter), settings, callback)
            scanner = leScanner
            scanCallback = callback
            scanError = null
            main.removeCallbacks(flushRunnable)
            main.postDelayed(flushRunnable, FLUSH_INTERVAL_MS)
            emitState(context)
            null
        } catch (e: SecurityException) {
            "permission"
        } catch (e: Exception) {
            e.message ?: "scan_failed"
        }
    }

    fun stopScan(context: Context, emit: Boolean = true) {
        val callback = scanCallback
        scanCallback = null
        main.removeCallbacks(flushRunnable)
        if (callback != null) {
            try {
                scanner?.stopScan(callback)
            } catch (_: Exception) {
                // Adapter already off or permission revoked; nothing to stop.
            }
        }
        synchronized(pending) { pending.clear() }
        if (emit) emitState(context)
    }

    private fun record(result: ScanResult) {
        val uuids = result.scanRecord?.serviceUuids ?: return
        synchronized(pending) {
            for (parcel in uuids) {
                val uuid = parcel.uuid
                if (uuid.mostSignificantBits ushr 40 != 0xB14D02L) continue
                val previous = pending[uuid]
                if (previous == null || result.rssi > previous) pending[uuid] = result.rssi
            }
        }
    }

    /** Coalesces packets into one event per [FLUSH_INTERVAL_MS] (max RSSI per token). */
    private fun flushScanBatch() {
        val tokens = ArrayList<ByteArray>()
        val rssi = ArrayList<Int>()
        synchronized(pending) {
            if (pending.isEmpty()) return
            for ((uuid, value) in pending) {
                tokens.add(BlueMarkToken.fromUuid(uuid))
                rssi.add(value)
            }
            pending.clear()
        }
        events?.success(mapOf("type" to "scan", "tokens" to tokens, "rssi" to rssi))
    }
}
