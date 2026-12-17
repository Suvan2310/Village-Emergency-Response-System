package com.example.smart_rural_emergency

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telephony.SmsManager
import android.util.Log
import androidx.annotation.NonNull
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {

    companion object {
        private const val TAG = "MainActivity"
        private const val CHANNEL = "com.smart_rural.emergency/sms"
        private const val SMS_PERMISSION_CODE = 101

        private var methodChannel: MethodChannel? = null
        private var cachedPendingAck: Map<String, Any>? = null
        private var cachedPendingSos: Map<String, Any>? = null

        private var cachedPendingRelayReq: Map<String, Any>? = null
        private var cachedPendingRelayResp: Map<String, Any>? = null

        /**
         * Invoked when an ACK SMS is received
         */
        fun broadcastAckToFlutter(ackData: Map<String, Any>) {
            Log.i(TAG, "Broadcasting ACK payload to Flutter runtime: $ackData")
            val channel = methodChannel
            if (channel != null) {
                Handler(Looper.getMainLooper()).post {
                    channel.invokeMethod("onSmsAckReceived", ackData)
                }
            } else {
                Log.w(TAG, "FlutterEngine not yet attached. Caching ACK payload for startup delivery.")
                cachedPendingAck = ackData
            }
        }

        /**
         * Invoked when an incoming SOS triage packet is received
         */
        fun broadcastTriageSosToFlutter(sosData: Map<String, Any>) {
            Log.i(TAG, "Broadcasting SOS triage payload to Flutter runtime: $sosData")
            val channel = methodChannel
            if (channel != null) {
                Handler(Looper.getMainLooper()).post {
                    channel.invokeMethod("onSmsTriageReceived", sosData)
                }
            } else {
                Log.w(TAG, "FlutterEngine not yet attached. Caching SOS triage payload for startup delivery.")
                cachedPendingSos = sosData
            }
        }

        /**
         * Invoked when an incoming peer AI relay request is received
         */
        fun broadcastRelayRequestToFlutter(relayReqData: Map<String, Any>) {
            Log.i(TAG, "Broadcasting Relay Request to Flutter: $relayReqData")
            val channel = methodChannel
            if (channel != null) {
                Handler(Looper.getMainLooper()).post {
                    channel.invokeMethod("onSmsRelayRequestReceived", relayReqData)
                }
            } else {
                cachedPendingRelayReq = relayReqData
            }
        }

        /**
         * Invoked when an incoming peer AI relay response is received
         */
        fun broadcastRelayResponseToFlutter(relayRespData: Map<String, Any>) {
            Log.i(TAG, "Broadcasting Relay Response to Flutter: $relayRespData")
            val channel = methodChannel
            if (channel != null) {
                Handler(Looper.getMainLooper()).post {
                    channel.invokeMethod("onSmsRelayResponseReceived", relayRespData)
                }
            } else {
                cachedPendingRelayResp = relayRespData
            }
        }
    }

    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Initialize high-priority emergency SOS notification channel
        createEmergencyNotificationChannel(this)

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkSmsPermission" -> {
                    val sendGranted = ContextCompat.checkSelfPermission(
                        this, Manifest.permission.SEND_SMS
                    ) == PackageManager.PERMISSION_GRANTED
                    
                    val receiveGranted = ContextCompat.checkSelfPermission(
                        this, Manifest.permission.RECEIVE_SMS
                    ) == PackageManager.PERMISSION_GRANTED

                    val readGranted = ContextCompat.checkSelfPermission(
                        this, Manifest.permission.READ_SMS
                    ) == PackageManager.PERMISSION_GRANTED

                    result.success(sendGranted && receiveGranted && readGranted)
                }

                "requestSmsPermission" -> {
                    val permissions = arrayOf(
                        Manifest.permission.SEND_SMS,
                        Manifest.permission.RECEIVE_SMS,
                        Manifest.permission.READ_SMS
                    )
                    pendingPermissionResult = result
                    ActivityCompat.requestPermissions(this, permissions, SMS_PERMISSION_CODE)
                }

                "sendSMS" -> {
                    val phone = call.argument<String>("phone")
                    val message = call.argument<String>("message")

                    if (phone.isNullOrBlank() || message.isNullOrBlank()) {
                        result.error("INVALID_ARGUMENTS", "Phone and message must not be empty", null)
                        return@setMethodCallHandler
                    }

                    // Atomic guard: If dispatching a peer relay response, ensure non-empty and exactly-once dispatch
                    if (message.startsWith("MED_RELAY_RESP:")) {
                        val afterTag = message.removePrefix("MED_RELAY_RESP:")
                        val colonIdx = afterTag.indexOf(':')
                        val reqId = if (colonIdx != -1) afterTag.substring(0, colonIdx).trim() else ""
                        val advice = if (colonIdx != -1) afterTag.substring(colonIdx + 1).trim() else ""

                        if (advice.isBlank() || RelayReviewActivity.INVALID_DISPATCH_STRINGS.any { advice.lowercase() == it || advice.lowercase().startsWith(it) }) {
                            Log.w(TAG, "Blocking Flutter dispatch of empty or invalid relay response: $message")
                            result.error("INVALID_PAYLOAD", "Cannot dispatch empty or placeholder response", null)
                            return@setMethodCallHandler
                        }

                        if (reqId.isNotEmpty() && !SmsAckReceiver.markRequestResponded(reqId)) {
                            Log.w(TAG, "Request ID $reqId has already been responded to. Suppressing duplicate Flutter SMS dispatch.")
                            result.success(true)
                            return@setMethodCallHandler
                        }
                    }

                    try {
                        val smsManager: SmsManager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            getSystemService(SmsManager::class.java)
                        } else {
                            @Suppress("DEPRECATION")
                            SmsManager.getDefault()
                        }

                        val parts = smsManager.divideMessage(message)
                        if (parts.size > 1) {
                            smsManager.sendMultipartTextMessage(phone, null, parts, null, null)
                        } else {
                            smsManager.sendTextMessage(phone, null, message, null, null)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "Native SMS dispatch failed: ${e.message}", e)
                        result.error("SMS_SEND_FAILED", e.message, null)
                    }
                }

                else -> {
                    result.notImplemented()
                }
            }
        }

        // Deliver any cached ACK payload that arrived prior to engine init
        cachedPendingAck?.let { ack ->
            Handler(Looper.getMainLooper()).postDelayed({
                channel.invokeMethod("onSmsAckReceived", ack)
                cachedPendingAck = null
            }, 500)
        }

        // Deliver any cached SOS triage payload that arrived prior to engine init
        cachedPendingSos?.let { sos ->
            Handler(Looper.getMainLooper()).postDelayed({
                channel.invokeMethod("onSmsTriageReceived", sos)
                cachedPendingSos = null
            }, 500)
        }

        // Deliver any cached Relay Request that arrived prior to engine init
        cachedPendingRelayReq?.let { req ->
            Handler(Looper.getMainLooper()).postDelayed({
                channel.invokeMethod("onSmsRelayRequestReceived", req)
                cachedPendingRelayReq = null
            }, 500)
        }

        // Deliver any cached Relay Response that arrived prior to engine init
        cachedPendingRelayResp?.let { resp ->
            Handler(Looper.getMainLooper()).postDelayed({
                channel.invokeMethod("onSmsRelayResponseReceived", resp)
                cachedPendingRelayResp = null
            }, 500)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SMS_PERMISSION_CODE) {
            val allGranted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermissionResult?.success(allGranted)
            pendingPermissionResult = null
        }
    }

    override fun onDestroy() {
        if (methodChannel != null) {
            methodChannel = null
        }
        super.onDestroy()
    }
}

/**
 * Creates system notification channel for emergency notifications
 */
fun createEmergencyNotificationChannel(context: Context) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        val channelId = "emergency_sos_channel"
        val channelName = "Emergency SOS Alerts"
        val importance = NotificationManager.IMPORTANCE_HIGH
        val channel = NotificationChannel(channelId, channelName, importance).apply {
            description = "High-priority emergency triage notifications"
            enableLights(true)
            enableVibration(true)
        }
        val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        notificationManager?.createNotificationChannel(channel)
    }
}
