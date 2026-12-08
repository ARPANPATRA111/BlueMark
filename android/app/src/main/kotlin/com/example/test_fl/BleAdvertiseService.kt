package com.example.test_fl

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.bluetooth.BluetoothAdapter
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.ParcelUuid

/**
 * Short-lived foreground service that broadcasts the student's rotating
 * BlueMark token during a check-in window.
 *
 * Battery: it runs only for the requested window (a few minutes at most),
 * stops itself as soon as Dart reports the student was marked, and stops if
 * Bluetooth turns off. Nothing runs between check-ins.
 */
class BleAdvertiseService : Service() {
    companion object {
        const val ACTION_START = "com.bluemark.ble.START"
        const val ACTION_STOP = "com.bluemark.ble.STOP"
        const val EXTRA_KEY = "studentKey"
        const val EXTRA_CODE = "classCode"
        const val EXTRA_SLOT_SECONDS = "slotSeconds"
        const val EXTRA_DURATION_SECONDS = "durationSeconds"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_DONE_TITLE = "doneTitle"
        const val EXTRA_DONE_BODY = "doneBody"

        private const val CHANNEL_ID = "bluemark_check_in"
        private const val ONGOING_ID = 7742
        private const val DONE_ID = 7743
    }

    private val handler = Handler(Looper.getMainLooper())
    private var advertiser: BluetoothLeAdvertiser? = null
    private var callback: AdvertiseCallback? = null
    private var studentKey: ByteArray? = null
    private var classCode: String? = null
    private var slotSeconds = 30
    private var currentSlot = Long.MIN_VALUE
    private var receiverRegistered = false

    private val rotateRunnable = Runnable { rotate() }
    private val expireRunnable = Runnable { finish(error = null) }

    private val adapterReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)
            if (state == BluetoothAdapter.STATE_OFF || state == BluetoothAdapter.STATE_TURNING_OFF) {
                finish(error = "bluetooth_off")
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            val doneTitle = intent.getStringExtra(EXTRA_DONE_TITLE)
            if (doneTitle != null) {
                postDoneNotification(doneTitle, intent.getStringExtra(EXTRA_DONE_BODY) ?: "")
            }
            finish(error = null)
            return START_NOT_STICKY
        }

        val key = intent?.getByteArrayExtra(EXTRA_KEY)
        if (key == null || key.size < 16) {
            finish(error = "invalid_key")
            return START_NOT_STICKY
        }

        studentKey = key
        classCode = intent.getStringExtra(EXTRA_CODE)?.takeIf { it.isNotEmpty() }
        slotSeconds = intent.getIntExtra(EXTRA_SLOT_SECONDS, 30).coerceIn(5, 300)
        val durationSeconds = intent.getIntExtra(EXTRA_DURATION_SECONDS, 180).coerceIn(10, 900)
        val title = intent.getStringExtra(EXTRA_TITLE) ?: "BlueMark"
        val body = intent.getStringExtra(EXTRA_BODY) ?: ""

        try {
            startInForeground(buildOngoingNotification(title, body))
        } catch (e: Exception) {
            // Android 12+ refuses foreground starts from the background, and
            // Android 14 refuses them without a Bluetooth runtime permission.
            finish(error = "foreground_not_allowed")
            return START_NOT_STICKY
        }

        if (!receiverRegistered) {
            registerReceiver(adapterReceiver, IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED))
            receiverRegistered = true
        }

        BleBridge.advertiseUntil = System.currentTimeMillis() + durationSeconds * 1000L
        BleBridge.advertiseError = null
        handler.removeCallbacks(expireRunnable)
        handler.postDelayed(expireRunnable, durationSeconds * 1000L)

        currentSlot = Long.MIN_VALUE
        rotate()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        stopAdvertising()
        if (receiverRegistered) {
            runCatching { unregisterReceiver(adapterReceiver) }
            receiverRegistered = false
        }
        BleBridge.advertising = false
        BleBridge.advertiseUntil = 0L
        BleBridge.emitState(this)
        super.onDestroy()
    }

    /** Re-advertises when the slot changes, then sleeps until the next boundary. */
    private fun rotate() {
        val key = studentKey ?: return
        val now = System.currentTimeMillis()
        val slot = BlueMarkToken.slotAt(now, slotSeconds)
        if (slot != currentSlot) {
            currentSlot = slot
            val error = startAdvertising(BlueMarkToken.tokenBytes(key, slot, classCode))
            if (error != null) {
                finish(error)
                return
            }
        }
        val nextBoundary = (slot + 1) * slotSeconds * 1000L
        handler.postDelayed(rotateRunnable, (nextBoundary - now + 50).coerceAtLeast(250))
    }

    private fun startAdvertising(token: ByteArray): String? {
        val adapter = BleBridge.adapter(this) ?: return "unsupported"
        if (!adapter.isEnabled) return "bluetooth_off"
        val leAdvertiser = adapter.bluetoothLeAdvertiser ?: return "unsupported"

        stopAdvertising()

        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
            .setConnectable(false)
            .setTimeout(0)
            .build()
        // Flags (3) + 128-bit service UUID (18) = 21 of 31 bytes. No name.
        val data = AdvertiseData.Builder()
            .setIncludeDeviceName(false)
            .setIncludeTxPowerLevel(false)
            .addServiceUuid(ParcelUuid(BlueMarkToken.toUuid(token)))
            .build()

        val cb = object : AdvertiseCallback() {
            override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) {
                BleBridge.advertising = true
                BleBridge.advertiseError = null
                BleBridge.emitState(this@BleAdvertiseService)
            }

            override fun onStartFailure(errorCode: Int) {
                // ALREADY_STARTED is harmless during rotation.
                if (errorCode == ADVERTISE_FAILED_ALREADY_STARTED) return
                finish(error = "advertise_failed_$errorCode")
            }
        }

        return try {
            leAdvertiser.startAdvertising(settings, data, cb)
            advertiser = leAdvertiser
            callback = cb
            null
        } catch (e: SecurityException) {
            "permission"
        } catch (e: Exception) {
            e.message ?: "advertise_failed"
        }
    }

    private fun stopAdvertising() {
        val cb = callback ?: return
        callback = null
        try {
            advertiser?.stopAdvertising(cb)
        } catch (_: Exception) {
            // Adapter already off; nothing to stop.
        }
    }

    private fun finish(error: String?) {
        BleBridge.advertiseError = error
        BleBridge.advertising = false
        handler.removeCallbacksAndMessages(null)
        stopAdvertising()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
        BleBridge.emitState(this)
    }

    private fun startInForeground(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(ONGOING_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(ONGOING_ID, notification)
        }
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                manager.createNotificationChannel(
                    NotificationChannel(CHANNEL_ID, "Check-in", NotificationManager.IMPORTANCE_LOW),
                )
            }
        }
    }

    private fun notificationBuilder(): Notification.Builder {
        ensureChannel()
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            Notification.Builder(this)
        }
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        if (launch != null) {
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
            builder.setContentIntent(PendingIntent.getActivity(this, 0, launch, flags))
        }
        // Status-bar icons must be a white silhouette, not the full-colour launcher icon.
        return builder
            .setSmallIcon(R.drawable.ic_stat_bluemark)
            .setColor(0xFF1670E8.toInt())
    }

    private fun buildOngoingNotification(title: String, body: String): Notification =
        notificationBuilder()
            .setContentTitle(title)
            .setContentText(body)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()

    private fun postDoneNotification(title: String, body: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notification = notificationBuilder()
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .build()
        runCatching { manager.notify(DONE_ID, notification) }
    }
}
