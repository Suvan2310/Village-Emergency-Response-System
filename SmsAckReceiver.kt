package com.example.smart_rural_emergency

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.telephony.SmsManager
import android.telephony.SmsMessage
import android.util.Log

/**
 * High-priority BroadcastReceiver that intercepts:
 * 1. Reverse ACK packets ("ACK|...")
 * 2. Peer AI SMS Relay Requests ("MED_RELAY_REQ:...") -> queries Gemini & auto-replies via SmsManager
 * 3. Peer AI SMS Relay Responses ("MED_RELAY_RESP:...") -> forwards to Flutter chat interface
 * 4. SOS Triage Packets ("EMERG|...")
 */
class SmsAckReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "SmsAckReceiver"

        // Atomic tracking cache for intercepted request IDs to prevent duplicate processing
        val processedRequestIds: MutableSet<String> = java.util.concurrent.ConcurrentHashMap.newKeySet()

        // Atomic tracking cache for responded request IDs to ensure exactly-once response dispatch
        val respondedRequestIds: MutableSet<String> = java.util.concurrent.ConcurrentHashMap.newKeySet()

        /**
         * Atomically marks a request ID as intercepted/processed.
         * Returns true if newly added (first time), false if already processed.
         */
        @Synchronized
        fun markRequestProcessed(reqId: String): Boolean {
            if (reqId.isBlank()) return false
            return processedRequestIds.add(reqId.trim())
        }

        fun isRequestProcessed(reqId: String): Boolean {
            return processedRequestIds.contains(reqId.trim())
        }

        /**
         * Atomically marks a request ID as responded.
         * Returns true if this is the FIRST time a response is dispatched for reqId.
         * Returns false if this reqId has already been responded to.
         */
        @Synchronized
        fun markRequestResponded(reqId: String): Boolean {
            if (reqId.isBlank()) return false
            return respondedRequestIds.add(reqId.trim())
        }

        fun isRequestResponded(reqId: String): Boolean {
            return respondedRequestIds.contains(reqId.trim())
        }

        /**
         * Reset tracking caches (for unit testing or state refresh)
         */
        fun resetTracking() {
            processedRequestIds.clear()
            respondedRequestIds.clear()
        }
    }

    override fun onReceive(context: Context?, intent: Intent?) {
        if (intent == null || intent.action != "android.provider.Telephony.SMS_RECEIVED") {
            return
        }

        val bundle = intent.extras ?: return

        try {
            val pdus = bundle.get("pdus") as? Array<*> ?: return
            val format = bundle.getString("format")

            val fullMessageBuilder = StringBuilder()
            var senderPhone = ""

            for (pdu in pdus) {
                if (pdu !is ByteArray) continue
                val message: SmsMessage = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    SmsMessage.createFromPdu(pdu, format)
                } else {
                    @Suppress("DEPRECATION")
                    SmsMessage.createFromPdu(pdu)
                }

                senderPhone = message.originatingAddress ?: ""
                fullMessageBuilder.append(message.messageBody)
            }

            val rawBody = fullMessageBuilder.toString().trim()
            Log.d(TAG, "Incoming SMS from: $senderPhone, Content: $rawBody")

            // Case 1: SMS-Bridge AI Relay Response returning back to the patient
            // Format: MED_RELAY_RESP:[ID]:[APPROVED_TEXT]
            if (rawBody.contains("MED_RELAY_RESP:", ignoreCase = true)) {
                Log.i(TAG, "🌟 Intercepted peer AI relay response: $rawBody")

                val parsedRelayResp = parseRelayResponsePayload(rawBody, senderPhone)

                if (isOrderedBroadcast) {
                    abortBroadcast()
                    Log.i(TAG, "Successfully aborted SMS broadcast for peer AI relay response.")
                }

                MainActivity.broadcastRelayResponseToFlutter(parsedRelayResp)
                return
            }

            // Case 2: SMS-Bridge AI Relay Request on gateway device
            // Format: MED_RELAY_REQ:{"id":"REQ_xxx","q":"patient query","t":12345678,"s":"Patient"}
            if (rawBody.contains("MED_RELAY_REQ:", ignoreCase = true)) {
                Log.i(TAG, "🌟 Intercepted peer AI relay request: $rawBody")

                val parsedRelayReq = parseRelayRequestPayload(rawBody, senderPhone)
                val reqId = parsedRelayReq["id"]?.toString()?.trim() ?: "REQ_${System.currentTimeMillis()}"
                val query = parsedRelayReq["query"]?.toString() ?: ""
                val senderName = parsedRelayReq["senderName"]?.toString() ?: "Offline Peer"

                if (isOrderedBroadcast) {
                    abortBroadcast()
                    Log.i(TAG, "Successfully aborted SMS broadcast for peer AI relay request.")
                }

                // Atomic duplicate check: Ensure each unique incoming request ID is processed EXACTLY ONCE
                if (!markRequestProcessed(reqId)) {
                    Log.w(TAG, "Duplicate incoming MED_RELAY_REQ detected for reqId: $reqId. Dropping to prevent duplicate processing.")
                    return
                }

                // Global Pop-Up Review Activity & Actionable Heads-Up Notification across the OS
                if (context != null) {
                    launchRelayReviewActivity(context, reqId, senderPhone, query, senderName)
                    showRelayNotification(context, reqId, senderPhone, query, senderName)
                }

                MainActivity.broadcastRelayRequestToFlutter(parsedRelayReq)
                return
            }

            // Case 3: Reverse Emergency ACK (Handles both pipe-delimited and standardized generalized template)
            if (rawBody.startsWith("ACK|", ignoreCase = true) ||
                rawBody.startsWith("ACK:", ignoreCase = true) ||
                (rawBody.contains("|ID:", ignoreCase = true) && rawBody.contains("|ETA:", ignoreCase = true))) {
                Log.i(TAG, "⚡ Intercepted reverse emergency ACK payload: $rawBody")
                val parsedAck = parseAckPayload(rawBody, senderPhone)

                if (isOrderedBroadcast) {
                    abortBroadcast()
                    Log.i(TAG, "Successfully aborted SMS broadcast for ACK.")
                }

                MainActivity.broadcastAckToFlutter(parsedAck)
                return
            }

            // Case 4: Emergency SOS Packet or Standalone Medical Report
            if (rawBody.startsWith("EMERG|", ignoreCase = true) ||
                rawBody.startsWith("MED_REPORT", ignoreCase = true) ||
                rawBody.startsWith("REPORT|", ignoreCase = true) ||
                rawBody.contains(";")) {
                Log.i(TAG, "🚨 Intercepted emergency SOS / medical report payload: $rawBody")
                val parsedSos = mapOf(
                    "rawPayload" to rawBody,
                    "senderPhone" to senderPhone,
                    "timestamp" to System.currentTimeMillis()
                )

                if (isOrderedBroadcast) {
                    abortBroadcast()
                }

                MainActivity.broadcastTriageSosToFlutter(parsedSos)
                return
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error processing incoming SMS: ${e.message}", e)
        }
    }

    /**
     * Queries Gemini API on background thread and dispatches MED_RELAY_RESP back via SmsManager.
     * Enforces atomic exactly-once response dispatch per reqId.
     */
    fun queryGeminiAndReply(reqId: String, query: String, senderPhone: String) {
        if (!markRequestResponded(reqId)) {
            Log.w(TAG, "Request ID $reqId has already been responded to. Aborting queryGeminiAndReply.")
            return
        }

        GeminiApiClient.queryGemini(query, object : GeminiApiClient.Callback {
            override fun onSuccess(clinicalAdvice: String) {
                dispatchSmsReply(reqId, clinicalAdvice, senderPhone)
            }

            override fun onError(errorMessage: String, fallbackAdvice: String) {
                Log.w(TAG, "GeminiApiClient query error for $reqId ($errorMessage). Dispatching intelligent fallback.")
                dispatchSmsReply(reqId, fallbackAdvice, senderPhone)
            }
        })
    }

    private fun dispatchSmsReply(reqId: String, rawAdvice: String, senderPhone: String) {
        try {
            var advice = rawAdvice.trim()
            if (advice.length > 160) {
                advice = advice.take(157).trim() + "..."
            }

            val replyPayload = "MED_RELAY_RESP:$reqId:$advice"
            val smsManager: SmsManager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                SmsManager.getDefault()
            } else {
                @Suppress("DEPRECATION")
                SmsManager.getDefault()
            }

            val partsList = smsManager.divideMessage(replyPayload)
            if (partsList.size > 1) {
                smsManager.sendMultipartTextMessage(senderPhone, null, partsList, null, null)
            } else {
                smsManager.sendTextMessage(senderPhone, null, replyPayload, null, null)
            }
            Log.i(TAG, "Sent automated MED_RELAY_RESP to $senderPhone for $reqId")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to send SMS reply to $senderPhone for $reqId: ${e.message}", e)
        }
    }

    /**
     * Instantly brings up the RelayReviewActivity dialog anywhere the user is on the device.
     */
    private fun launchRelayReviewActivity(
        context: Context,
        reqId: String,
        senderPhone: String,
        query: String,
        senderName: String
    ) {
        try {
            val intent = Intent(context, RelayReviewActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(RelayReviewActivity.EXTRA_REQ_ID, reqId)
                putExtra(RelayReviewActivity.EXTRA_PATIENT_PHONE, senderPhone)
                putExtra(RelayReviewActivity.EXTRA_PATIENT_QUERY, query)
                putExtra(RelayReviewActivity.EXTRA_SENDER_NAME, senderName)
            }
            context.startActivity(intent)
            Log.i(TAG, "Successfully launched RelayReviewActivity for $reqId")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to directly launch RelayReviewActivity: ${e.message}", e)
        }
    }

    /**
     * Posts a high-priority heads-up system notification with fullScreenIntent so the dialog
     * also pops up if the app was in the background or the screen was locked.
     */
    private fun showRelayNotification(
        context: Context,
        reqId: String,
        senderPhone: String,
        query: String,
        senderName: String
    ) {
        try {
            val channelId = "emergency_sos_channel"
            val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                createEmergencyNotificationChannel(context)
            }

            val intent = Intent(context, RelayReviewActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(RelayReviewActivity.EXTRA_REQ_ID, reqId)
                putExtra(RelayReviewActivity.EXTRA_PATIENT_PHONE, senderPhone)
                putExtra(RelayReviewActivity.EXTRA_PATIENT_QUERY, query)
                putExtra(RelayReviewActivity.EXTRA_SENDER_NAME, senderName)
            }

            val pendingIntentFlag = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }

            val pendingIntent = PendingIntent.getActivity(
                context,
                reqId.hashCode(),
                intent,
                pendingIntentFlag
            )

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, channelId)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }

            val snippet = if (query.length > 50) query.substring(0, 47) + "..." else query

            builder.setContentTitle("🚨 Peer AI Query: $senderName")
                .setContentText(snippet)
                .setSmallIcon(android.R.drawable.ic_dialog_alert)
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .setFullScreenIntent(pendingIntent, true)
                .setPriority(Notification.PRIORITY_MAX)

            notificationManager.notify(reqId.hashCode(), builder.build())
            Log.i(TAG, "Posted high-priority heads-up notification for $reqId")
        } catch (e: Exception) {
            Log.e(TAG, "Error posting relay review notification: ${e.message}", e)
        }
    }

    private fun parseRelayRequestPayload(raw: String, sender: String): Map<String, Any> {
        val tag = "MED_RELAY_REQ:"
        val tagIdx = raw.indexOf(tag, ignoreCase = true)
        val payloadStr = if (tagIdx != -1) raw.substring(tagIdx + tag.length).trim() else raw.trim()

        var reqId = "REQ_${System.currentTimeMillis()}"
        var query = payloadStr
        var timestamp = System.currentTimeMillis()
        var senderName = "Patient"

        try {
            val json = org.json.JSONObject(payloadStr)
            reqId = json.optString("id", reqId)
            query = json.optString("q", query)
            timestamp = json.optLong("t", timestamp)
            senderName = json.optString("s", senderName)
        } catch (ignored: Exception) {
            val tokens = payloadStr.split(":")
            if (tokens.isNotEmpty()) {
                reqId = tokens[0].trim()
                if (tokens.size > 1) query = tokens[1].trim()
                if (tokens.size > 2) senderName = tokens[2].trim()
            }
        }

        return mapOf(
            "id" to reqId,
            "query" to query,
            "timestamp" to timestamp,
            "senderName" to senderName,
            "senderPhone" to sender,
            "rawPayload" to raw
        )
    }

    private fun parseRelayResponsePayload(raw: String, sender: String): Map<String, Any> {
        val tag = "MED_RELAY_RESP:"
        val tagIdx = raw.indexOf(tag, ignoreCase = true)
        val content = if (tagIdx != -1) raw.substring(tagIdx + tag.length).trim() else raw.trim()

        val firstColon = content.indexOf(':')
        var reqId = ""
        var approvedText = content

        if (firstColon != -1) {
            reqId = content.substring(0, firstColon).trim()
            approvedText = content.substring(firstColon + 1).trim()
        }

        return mapOf(
            "id" to reqId,
            "approvedText" to approvedText,
            "senderPhone" to sender,
            "timestamp" to System.currentTimeMillis(),
            "rawPayload" to raw
        )
    }

    private fun parseAckPayload(raw: String, sender: String): Map<String, Any> {
        val tokens = raw.split("|").map { it.trim() }
        var msgId = ""
        var unit = "AMB-01"
        var eta = "10M"

        for (i in 1 until tokens.size) {
            val token = tokens[i]
            val colonIdx = token.indexOf(':')
            if (colonIdx != -1) {
                val key = token.substring(0, colonIdx).trim().uppercase()
                val value = token.substring(colonIdx + 1).trim()
                when (key) {
                    "ID", "CASEID" -> msgId = value
                    "UNIT", "AMB", "AMBULANCE" -> unit = value
                    "RESPONDER" -> {
                        if (unit == "AMB-01" || unit.isEmpty()) unit = value
                    }
                    "ETA", "TIME" -> eta = value
                }
            }
        }

        val readableEta = if (eta.uppercase().endsWith("M")) {
            "${eta.substring(0, eta.length - 1)} mins"
        } else {
            eta
        }

        return mapOf(
            "msgId" to msgId,
            "unit" to unit,
            "eta" to readableEta,
            "rawPayload" to raw,
            "sender" to sender,
            "timestamp" to System.currentTimeMillis()
        )
    }
}
