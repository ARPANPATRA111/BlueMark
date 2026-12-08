package com.example.test_fl

import android.bluetooth.BluetoothAdapter
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the `bluemark/ble` method channel and `bluemark/ble/events` event
 * channel. See `lib/services/ble_service.dart` for the Dart side.
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "bluemark/ble"
        private const val EVENT_CHANNEL = "bluemark/ble/events"
        private const val REQUEST_ENABLE_BT = 4107
    }

    private var pendingEnableResult: MethodChannel.Result? = null
    private var receiverRegistered = false

    private val adapterReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, -1) == BluetoothAdapter.STATE_OFF) {
                BleBridge.stopScan(context, emit = false)
            }
            BleBridge.emitState(context)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        BleBridge.attach(this)
        registerReceiver(adapterReceiver, IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED))
        receiverRegistered = true
    }

    override fun onDestroy() {
        if (receiverRegistered) {
            runCatching { unregisterReceiver(adapterReceiver) }
            receiverRegistered = false
        }
        // Scanning is tied to the visible teacher screen; never leak it.
        BleBridge.stopScan(this, emit = false)
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                BleBridge.events = events
            }

            override fun onCancel(arguments: Any?) {
                BleBridge.events = null
            }
        })

        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getState" -> result.success(BleBridge.stateMap(this))

                "requestEnable" -> requestEnable(result)

                "startAdvertising" -> {
                    val key = call.argument<ByteArray>("studentKey")
                    if (key == null || key.size < 16) {
                        result.error("invalid_args", "studentKey is required", null)
                        return@setMethodCallHandler
                    }
                    BleBridge.advertiseError = null
                    val intent = Intent(this, BleAdvertiseService::class.java).apply {
                        action = BleAdvertiseService.ACTION_START
                        putExtra(BleAdvertiseService.EXTRA_KEY, key)
                        putExtra(BleAdvertiseService.EXTRA_CODE, call.argument<String>("classCode"))
                        putExtra(BleAdvertiseService.EXTRA_SLOT_SECONDS, call.argument<Int>("slotSeconds") ?: 30)
                        putExtra(BleAdvertiseService.EXTRA_DURATION_SECONDS, call.argument<Int>("durationSeconds") ?: 180)
                        putExtra(BleAdvertiseService.EXTRA_TITLE, call.argument<String>("title"))
                        putExtra(BleAdvertiseService.EXTRA_BODY, call.argument<String>("body"))
                    }
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("start_failed", e.message, null)
                    }
                }

                "stopAdvertising" -> {
                    val intent = Intent(this, BleAdvertiseService::class.java).apply {
                        action = BleAdvertiseService.ACTION_STOP
                        putExtra(BleAdvertiseService.EXTRA_DONE_TITLE, call.argument<String>("doneTitle"))
                        putExtra(BleAdvertiseService.EXTRA_DONE_BODY, call.argument<String>("doneBody"))
                    }
                    if (BleBridge.advertising || BleBridge.advertiseUntil > 0L) {
                        // Delivering to a running service; no new foreground start needed.
                        runCatching { startService(intent) }.onFailure {
                            stopService(Intent(this, BleAdvertiseService::class.java))
                        }
                    } else {
                        stopService(Intent(this, BleAdvertiseService::class.java))
                    }
                    result.success(null)
                }

                "startScan" -> {
                    val error = BleBridge.startScan(this, call.argument<Boolean>("lowLatency") ?: true)
                    if (error == null) result.success(null) else result.error(error, error, null)
                }

                "stopScan" -> {
                    BleBridge.stopScan(this)
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun requestEnable(result: MethodChannel.Result) {
        val adapter = BleBridge.adapter(this)
        if (adapter == null) {
            result.success(false)
            return
        }
        if (adapter.isEnabled) {
            result.success(true)
            return
        }
        try {
            pendingEnableResult?.success(false)
            pendingEnableResult = result
            @Suppress("DEPRECATION")
            startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), REQUEST_ENABLE_BT)
        } catch (e: Exception) {
            // SecurityException when BLUETOOTH_CONNECT is missing on Android 12+.
            pendingEnableResult = null
            result.success(false)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_ENABLE_BT) {
            pendingEnableResult?.success(resultCode == RESULT_OK)
            pendingEnableResult = null
            BleBridge.emitState(this)
        }
    }
}
