package com.example.smart_rural_emergency

import android.app.Activity
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.telephony.SmsManager
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.*

/**
 * Global Pop-Up Approval Activity for Inbound Peer AI Relays
 * Appears prominently anywhere in the app (or over lock screen) when a MED_RELAY_REQ SMS is intercepted.
 * Provides human-in-the-loop review, Gemini API query, editable preview, and SMS dispatch.
 */
class RelayReviewActivity : Activity() {

    companion object {
        private const val TAG = "RelayReviewActivity"
        const val EXTRA_REQ_ID = "req_id"
        const val EXTRA_PATIENT_PHONE = "patient_phone"
        const val EXTRA_PATIENT_QUERY = "patient_query"
        const val EXTRA_SENDER_NAME = "sender_name"

        const val LOADING_PREVIEW_TEXT = "Querying Gemini API..."

        val INVALID_DISPATCH_STRINGS = setOf(
            LOADING_PREVIEW_TEXT.lowercase(),
            "querying gemini api...",
            "querying gemini ai...",
            "loading...",
            "please wait...",
            "fetching response...",
            "re-query gemini ai",
            "medical advice to send back via sms...",
            "response preview (review or edit before sms relay):",
            "medical response preview (review or edit before sms relay):"
        )
    }

    private var reqId: String = ""
    private var patientPhone: String = ""
    private var patientQuery: String = ""
    private var senderName: String = ""

    private var isLoading: Boolean = false

    private lateinit var statusTextView: TextView
    private lateinit var progressBar: ProgressBar
    private lateinit var adviceEditText: EditText
    private lateinit var approveButton: Button
    private lateinit var declineButton: Button
    private lateinit var regenerateButton: Button

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        reqId = intent.getStringExtra(EXTRA_REQ_ID) ?: "REQ_${System.currentTimeMillis()}"
        patientPhone = intent.getStringExtra(EXTRA_PATIENT_PHONE) ?: ""
        patientQuery = intent.getStringExtra(EXTRA_PATIENT_QUERY) ?: "General emergency consultation"
        senderName = intent.getStringExtra(EXTRA_SENDER_NAME) ?: "Offline Patient"

        title = "Peer AI Gateway Relay Request"
        buildUi()

        // Automatically initiate Gemini API query upon appearance
        fetchAdviceFromGemini()
    }

    private fun buildUi() {
        val rootLayout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.parseColor("#F4F6F9"))
            setPadding(28, 28, 28, 28)
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            )
        }

        val cardBg = GradientDrawable().apply {
            setColor(Color.WHITE)
            cornerRadius = 24f
            setStroke(2, Color.parseColor("#CFD8DC"))
        }

        val innerCard = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = cardBg
            setPadding(32, 32, 32, 32)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        }

        // 1. Header Banner
        val headerLayout = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, 16)
        }

        val iconBadge = TextView(this).apply {
            text = "🌟"
            textSize = 24f
            setPadding(0, 0, 16, 0)
        }

        val titleCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }

        val headerTitle = TextView(this).apply {
            text = "Peer AI Gateway Request"
            textSize = 18f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#0D47A1"))
        }

        val headerSubtitle = TextView(this).apply {
            text = "Offline peer requires your mobile internet to query Gemini"
            textSize = 12f
            setTextColor(Color.parseColor("#546E7A"))
        }

        titleCol.addView(headerTitle)
        titleCol.addView(headerSubtitle)
        headerLayout.addView(iconBadge)
        headerLayout.addView(titleCol)
        innerCard.addView(headerLayout)

        // Divider
        innerCard.addView(View(this).apply {
            setBackgroundColor(Color.parseColor("#E0E0E0"))
            layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 2).apply {
                setMargins(0, 8, 0, 16)
            }
        })

        // 2. Patient Details & Query Box
        val patientInfoText = TextView(this).apply {
            text = "From: $senderName ($patientPhone)"
            textSize = 13f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#263238"))
            setPadding(0, 0, 0, 6)
        }
        innerCard.addView(patientInfoText)

        val queryBox = TextView(this).apply {
            text = "\"$patientQuery\""
            textSize = 15f
            setTypeface(null, Typeface.ITALIC)
            setTextColor(Color.parseColor("#1B5E20"))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#E8F5E9"))
                cornerRadius = 12f
                setStroke(1, Color.parseColor("#A5D6A7"))
            }
            setPadding(20, 16, 20, 16)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                setMargins(0, 4, 0, 16)
            }
        }
        innerCard.addView(queryBox)

        // 3. Status & Progress Indicator
        statusTextView = TextView(this).apply {
            text = "Querying Gemini API..."
            textSize = 13f
            setTextColor(Color.parseColor("#1565C0"))
            setPadding(4, 0, 4, 8)
        }
        innerCard.addView(statusTextView)

        progressBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            isIndeterminate = true
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                setMargins(0, 0, 0, 16)
            }
        }
        innerCard.addView(progressBar)

        // 4. Response Preview (Editable)
        val editLabel = TextView(this).apply {
            text = "Response Preview (Review or edit before SMS relay):"
            textSize = 12f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#37474F"))
            setPadding(0, 0, 0, 6)
        }
        innerCard.addView(editLabel)

        adviceEditText = EditText(this).apply {
            textSize = 14f
            setTextColor(Color.parseColor("#78909C"))
            setText(LOADING_PREVIEW_TEXT)
            isEnabled = false
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#FAFAFA"))
                cornerRadius = 12f
                setStroke(1, Color.parseColor("#CFD8DC"))
            }
            setPadding(20, 16, 20, 16)
            minLines = 3
            maxLines = 6
            gravity = Gravity.TOP or Gravity.START
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                setMargins(0, 0, 0, 16)
            }
            addTextChangedListener(object : android.text.TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
                override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {
                    updateApproveButtonState()
                }
                override fun afterTextChanged(s: android.text.Editable?) {}
            })
        }
        innerCard.addView(adviceEditText)

        // 5. Action Buttons (Regenerate, Decline, Approve)
        regenerateButton = Button(this).apply {
            text = "🔄 Re-query Gemini AI"
            textSize = 12f
            isEnabled = false
            alpha = 0.5f
            setTextColor(Color.parseColor("#0D47A1"))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#E3F2FD"))
                cornerRadius = 10f
            }
            setOnClickListener {
                fetchAdviceFromGemini()
            }
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                setMargins(0, 0, 0, 12)
            }
        }
        innerCard.addView(regenerateButton)

        val btnRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        }

        declineButton = Button(this).apply {
            text = "Decline / Dismiss"
            textSize = 13f
            setTextColor(Color.parseColor("#78909C"))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#ECEFF1"))
                cornerRadius = 12f
            }
            setOnClickListener {
                finish()
            }
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                setMargins(0, 0, 8, 0)
            }
        }

        approveButton = Button(this).apply {
            text = "✓ Approve & Relay via SMS"
            textSize = 13f
            setTypeface(null, Typeface.BOLD)
            isEnabled = false
            alpha = 0.5f
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#2E7D32"))
                cornerRadius = 12f
            }
            setOnClickListener {
                confirmAndDispatchSmsResponse()
            }
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.3f).apply {
                setMargins(8, 0, 0, 0)
            }
        }

        btnRow.addView(declineButton)
        btnRow.addView(approveButton)
        innerCard.addView(btnRow)

        val scroll = ScrollView(this).apply {
            addView(innerCard)
        }
        rootLayout.addView(scroll)

        setContentView(rootLayout)
    }

    private fun isValidResponseText(text: String): Boolean {
        val trimmed = text.trim()
        if (trimmed.length < 2) return false
        val lower = trimmed.lowercase()
        for (invalid in INVALID_DISPATCH_STRINGS) {
            if (lower == invalid || lower.startsWith(invalid)) return false
        }
        return true
    }

    private fun updateApproveButtonState() {
        val currentText = adviceEditText.text?.toString() ?: ""
        val isValid = !isLoading && isValidResponseText(currentText)
        approveButton.isEnabled = isValid
        approveButton.alpha = if (isValid) 1.0f else 0.5f
    }

    private fun fetchAdviceFromGemini() {
        isLoading = true
        progressBar.visibility = View.VISIBLE
        statusTextView.text = "Querying Gemini API..."
        statusTextView.setTextColor(Color.parseColor("#1565C0"))

        adviceEditText.setText(LOADING_PREVIEW_TEXT)
        adviceEditText.setTextColor(Color.parseColor("#78909C"))
        adviceEditText.isEnabled = false

        approveButton.isEnabled = false
        approveButton.alpha = 0.5f
        regenerateButton.isEnabled = false
        regenerateButton.alpha = 0.5f

        try {
            GeminiApiClient.queryGemini(patientQuery, object : GeminiApiClient.Callback {
                override fun onSuccess(clinicalAdvice: String) {
                    isLoading = false
                    progressBar.visibility = View.GONE
                    statusTextView.text = "✓ Response loaded from Gemini API. Review and approve:"
                    statusTextView.setTextColor(Color.parseColor("#2E7D32"))
                    adviceEditText.setText(clinicalAdvice)
                    adviceEditText.setTextColor(Color.parseColor("#212121"))
                    adviceEditText.isEnabled = true
                    regenerateButton.isEnabled = true
                    regenerateButton.alpha = 1.0f
                    updateApproveButtonState()
                }

                override fun onError(errorMessage: String, fallbackAdvice: String) {
                    isLoading = false
                    progressBar.visibility = View.GONE
                    statusTextView.text = "⚠️ Notice: $errorMessage. You can re-query or edit fallback:"
                    statusTextView.setTextColor(Color.parseColor("#E65100"))
                    adviceEditText.setText(fallbackAdvice)
                    adviceEditText.setTextColor(Color.parseColor("#212121"))
                    adviceEditText.isEnabled = true
                    regenerateButton.isEnabled = true
                    regenerateButton.alpha = 1.0f
                    updateApproveButtonState()
                }
            })
        } catch (httpEx: HttpException) {
            Log.e(TAG, "Caught HttpException (${httpEx.statusCode}): ${httpEx.message}", httpEx)
            isLoading = false
            progressBar.visibility = View.GONE
            val fallback = GeminiApiClient.generateIntelligentFallback(patientQuery)
            statusTextView.text = "⚠️ Server notice (${httpEx.statusCode}). You can re-query or edit fallback:"
            statusTextView.setTextColor(Color.parseColor("#E65100"))
            adviceEditText.setText(fallback)
            adviceEditText.setTextColor(Color.parseColor("#212121"))
            adviceEditText.isEnabled = true
            regenerateButton.isEnabled = true
            regenerateButton.alpha = 1.0f
            updateApproveButtonState()
        } catch (e: Exception) {
            Log.e(TAG, "General exception invoking queryGemini: ${e.message}", e)
            isLoading = false
            progressBar.visibility = View.GONE
            val fallback = GeminiApiClient.generateIntelligentFallback(patientQuery)
            statusTextView.text = "⚠️ Network offline. You can re-query or edit fallback:"
            statusTextView.setTextColor(Color.parseColor("#E65100"))
            adviceEditText.setText(fallback)
            adviceEditText.setTextColor(Color.parseColor("#212121"))
            adviceEditText.isEnabled = true
            regenerateButton.isEnabled = true
            regenerateButton.alpha = 1.0f
            updateApproveButtonState()
        }
    }

    private fun confirmAndDispatchSmsResponse() {
        if (isLoading) {
            Toast.makeText(this, "Please wait for Gemini API to complete querying.", Toast.LENGTH_SHORT).show()
            return
        }

        val approvedText = adviceEditText.text.toString().trim()
        if (!isValidResponseText(approvedText)) {
            Toast.makeText(this, "Cannot dispatch empty, loading, or placeholder response.", Toast.LENGTH_SHORT).show()
            return
        }

        if (patientPhone.isBlank()) {
            Toast.makeText(this, "Error: Missing destination phone number.", Toast.LENGTH_SHORT).show()
            return
        }

        // Atomic check: Ensure response is dispatched EXACTLY ONCE for this reqId
        if (!SmsAckReceiver.markRequestResponded(reqId)) {
            Log.w(TAG, "Request ID $reqId has already been responded to. Blocking duplicate SMS dispatch.")
            Toast.makeText(this, "Response for this request was already sent.", Toast.LENGTH_SHORT).show()
            finish()
            return
        }

        // Prevent double-clicking approve button
        approveButton.isEnabled = false
        approveButton.alpha = 0.5f
        approveButton.text = "Dispatching..."

        // Package protocol payload: MED_RELAY_RESP:$reqId:$approvedText
        val payload = "MED_RELAY_RESP:$reqId:$approvedText"

        try {
            val smsManager: SmsManager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                this.getSystemService(SmsManager::class.java)
            } else {
                @Suppress("DEPRECATION")
                SmsManager.getDefault()
            }

            val parts = smsManager.divideMessage(payload)
            if (parts.size > 1) {
                smsManager.sendMultipartTextMessage(patientPhone, null, parts, null, null)
            } else {
                smsManager.sendTextMessage(patientPhone, null, payload, null, null)
            }

            Log.i(TAG, "Dispatched approved peer relay response for $reqId to $patientPhone")
            Toast.makeText(this, "✓ Response dispatched back via SMS!", Toast.LENGTH_LONG).show()
            finish()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to send SMS reply: ${e.message}", e)
            Toast.makeText(this, "SMS dispatch error: ${e.localizedMessage}", Toast.LENGTH_LONG).show()
            approveButton.isEnabled = true
            approveButton.alpha = 1.0f
            approveButton.text = "✓ Approve & Relay via SMS"
        }
    }
}
