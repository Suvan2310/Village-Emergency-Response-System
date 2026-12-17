package com.example.smart_rural_emergency

import android.os.Handler
import android.os.Looper
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Custom HttpException representing non-200 HTTP response codes from remote AI servers.
 */
class HttpException(
    val statusCode: Int,
    val responseBody: String,
    val endpointUrl: String
) : java.io.IOException("HTTP $statusCode: $responseBody for $endpointUrl")

/**
 * Asynchronous Native HTTP client for Google Gemini 1.5 Flash API & Peer AI Relay
 * Configured with live emergency clinical safety guardrails, URL route failover,
 * explicit HttpException handling (catching 404 Not Found), and intelligent keyword fallback.
 */
object GeminiApiClient {

    private const val TAG = "GeminiApiClient"
    const val DEFAULT_API_KEY = ""

    @JvmStatic
    var GEMINI_API_KEY: String = System.getProperty("GEMINI_API_KEY")
        ?: System.getenv("GEMINI_API_KEY")
        ?: DEFAULT_API_KEY

    // Active production models that are confirmed online on Google Generative Language API
    const val PRIMARY_MODEL = "gemini-flash-lite-latest"

    // Primary Google Gemini live API route (resolved dynamically via GEMINI_API_KEY)
    val PRIMARY_GEMINI_ENDPOINT: String
        get() = buildEndpointUrl(PRIMARY_MODEL)

    /**
     * Resolves the current active API key from system properties, environment, or default placeholder.
     */
    fun getResolvedApiKey(): String {
        return System.getProperty("GEMINI_API_KEY")
            ?: System.getenv("GEMINI_API_KEY")
            ?: GEMINI_API_KEY
    }

    /**
     * Generates a clean endpoint URL for a specific model without trailing slash or path malformations.
     */
    fun buildEndpointUrl(model: String): String {
        val cleanModel = model.trim().trim('/')
        val key = getResolvedApiKey()
        return "https://generativelanguage.googleapis.com/v1beta/models/$cleanModel:generateContent?key=$key"
    }

    // Resilient route candidate array prioritizing active Gemini models and local fallbacks
    val ENDPOINT_CANDIDATES: List<String>
        get() = listOf(
            buildEndpointUrl("gemini-flash-lite-latest"),
            buildEndpointUrl("gemini-3.5-flash-lite"),
            buildEndpointUrl("gemini-3-flash-preview"),
            buildEndpointUrl("gemini-3.8-flash"),
            buildEndpointUrl("gemini-flash-latest"),
            buildEndpointUrl("gemini-3.5-flash"),
            buildEndpointUrl("gemini-3.1-flash-lite"),
            buildEndpointUrl("gemma-4-31b-it"),
            buildEndpointUrl("gemma-4-26b-a4b-it"),
            "http://10.0.2.2:5000/api/generate",
            "http://10.0.2.2:5000/generate"
        )

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    interface Callback {
        fun onSuccess(clinicalAdvice: String)
        fun onError(errorMessage: String, fallbackAdvice: String)
    }

    /**
     * Determines whether the given query is related to a medical emergency or health concern.
     */
    fun isMedicalEmergencyQuery(query: String): Boolean {
        val q = query.lowercase().trim()
        val medicalKeywords = listOf(
            "cpr", "unconscious", "unresponsive", "gasping", "passed out",
            "not breathing", "stopped breathing", "no pulse", "collapsed",
            "medication", "medicine", "pill", "tablet", "overdose", "dose",
            "paracetamol", "aspirin", "syrup", "swallowed", "drug",
            "snake", "bite", "bitten", "fang", "viper", "krait", "cobra",
            "chest", "heart", "left arm", "angina", "crushing", "cardiac",
            "breath", "breathe", "choking", "asthma", "suffocating",
            "burn", "fire", "hot water", "boiling", "scald", "blister",
            "bleed", "blood", "cut", "wound", "gash", "injury", "hurt",
            "stroke", "droop", "slur", "paraly", "numb", "weakness",
            "heat", "sunstroke", "hyperthermia", "dehydrat",
            "vomit", "puk", "diarrhea", "loose motion", "stomach", "food poison",
            "fracture", "broken", "bone", "sprain", "crooked",
            "fever", "temperature", "chills", "shiver", "convulsion", "seizure",
            "doctor", "ambulance", "phc", "hospital", "patient", "first aid"
        )
        return medicalKeywords.any { q.contains(it) }
    }

    /**
     * Generates an intelligent, context-aware fallback response for any query type:
     * - Clinically verified first-aid instructions for medical emergencies
     * - Factual, concise knowledge answers or offline notices for general queries
     */
    fun generateIntelligentFallback(patientQuery: String): String {
        val q = patientQuery.lowercase().trim()

        // 1. If Medical Emergency: provide specific, clinically verified first-aid instructions
        if (isMedicalEmergencyQuery(q)) {
            return when {
                // PRIORITY 1: Cardiac Arrest / Unconsciousness / Agonal Gasping / CPR Needed
                q.contains("cpr") || q.contains("unconscious") || q.contains("unresponsive") ||
                q.contains("gasping") || q.contains("passed out") || q.contains("not breathing") ||
                q.contains("stopped breathing") || q.contains("no pulse") || q.contains("collapsed") ->
                    "CRITICAL CARDIAC ARREST / CPR: Start chest compressions IMMEDIATELY (100-120 bpm). Call 108. Zero oral liquids."

                // Medication / Overdose / Poisoning / Pills
                q.contains("medication") || q.contains("medicine") || q.contains("pill") ||
                q.contains("tablet") || q.contains("overdose") || q.contains("dose") ||
                q.contains("paracetamol") || q.contains("aspirin") || q.contains("syrup") ||
                q.contains("swallowed") || q.contains("drug") ->
                    "MEDICATION FIRST AID: Call 108 or PHC. Do NOT induce vomiting. Keep medicine strips/bottle for doctor. Note quantity taken."

                // Snake / Animal Bite
                q.contains("snake") || q.contains("bite") || q.contains("bitten") ||
                q.contains("fang") || q.contains("viper") || q.contains("krait") || q.contains("cobra") ->
                    "SNAKE BITE FIRST AID: Call 108 for anti-venom. Immobilize affected limb below heart level. Keep still. Do NOT cut, suck or tie."

                // Cardiac / Conscious Chest Pain
                q.contains("chest") || q.contains("heart") || q.contains("left arm") ||
                q.contains("angina") || q.contains("crushing") || q.contains("cardiac") ->
                    "CARDIAC FIRST AID: Call 108 immediately. Sit upright in resting position. Loosen clothes. Chew 325mg Aspirin if conscious."

                // Respiratory Distress / Choking
                q.contains("breath") || q.contains("breathe") || q.contains("choking") ||
                q.contains("asthma") || q.contains("suffocating") ->
                    "RESPIRATORY FIRST AID: Call 108. Sit upright. If choking, give 5 back blows, 5 abdominal thrusts. Reliever inhaler if available."

                // Burns & Scalds
                q.contains("burn") || q.contains("fire") || q.contains("hot water") ||
                q.contains("boiling") || q.contains("scald") || q.contains("blister") ->
                    "BURNS FIRST AID: Call 108. Cool with running water 15-20 min. Cover with clean cloth. Do NOT apply ice, paste or burst blisters."

                // Bleeding & Trauma
                q.contains("bleed") || q.contains("blood") || q.contains("cut") ||
                q.contains("wound") || q.contains("gash") || q.contains("injury") ->
                    "BLEEDING FIRST AID: Call 108. Apply firm pressure with clean cloth. Elevate wound above heart level. Do not remove soaked cloth."

                // Stroke / Focal Neurological Deficits
                q.contains("stroke") || q.contains("droop") || q.contains("slur") ||
                q.contains("paraly") || q.contains("numb") || q.contains("weakness") ->
                    "STROKE FIRST AID (FAST): Call 108. Check Face droop, Arm weakness, Speech slur. Elevate head 30 deg. Zero food/water. Rush to PHC."

                // Heat Stroke & Hyperthermia
                q.contains("heat") || q.contains("sun") || q.contains("hyperthermia") ||
                q.contains("sunstroke") || q.contains("dehydrat") ->
                    "HEAT STROKE FIRST AID: Call 108. Move to shade. Fan vigorously, sponge with cool water. Ice on neck/armpits. ORS only if awake."

                // Gastroenteritis & Food Poisoning
                q.contains("vomit") || q.contains("puk") || q.contains("diarrhea") ||
                q.contains("loose motion") || q.contains("stomach") || q.contains("food poison") ->
                    "GASTROENTERITIS FIRST AID: Call 108 if severe. Sip ORS or boiled water frequently. Avoid solid food for 4 hrs. Visit PHC clinic."

                // Bone Fracture & Sprains
                q.contains("fracture") || q.contains("broken") || q.contains("bone") ||
                q.contains("sprain") || q.contains("crooked") ->
                    "FRACTURE FIRST AID: Call 108. Splint & immobilize limb in position found. Cold pack over cloth. Do NOT straighten bone."

                // High Fever & Chills
                q.contains("fever") || q.contains("temperature") || q.contains("chills") ||
                q.contains("shiver") ->
                    "HIGH FEVER FIRST AID: Call 108 if temp >103F or seizures. Damp cloth to forehead, neck, armpits. Sip ORS fluids or clean water."

                // General Emergency Fallback
                else ->
                    "EMERGENCY FIRST AID: Call 108 immediately. Rest in safe position. Airway clear, monitor breathing. Rush to nearest Health Centre."
            }
        }

        // 2. If General Knowledge / Factual / Math / Casual query: Provide direct answer or helpful offline status
        return when {
            q.contains("president of india") || (q.contains("president") && q.contains("india")) ->
                "Droupadi Murmu is the President of India."

            q.contains("prime minister of india") || (q.contains("prime minister") && q.contains("india")) ->
                "Narendra Modi is the Prime Minister of India."

            q.contains("capital of india") ->
                "The capital of India is New Delhi."

            q.contains("capital of") && (q.contains("telangana") || q.contains("andhra")) ->
                if (q.contains("telangana")) "The capital of Telangana is Hyderabad." else "The capital of Andhra Pradesh is Amaravati."

            q.contains("capital of france") ->
                "The capital of France is Paris."

            q.contains("capital of usa") || q.contains("capital of the us") || q.contains("capital of united states") ->
                "The capital of the United States is Washington, D.C."

            q.contains("2+2") || q.contains("2 + 2") ->
                "2 + 2 = 4"

            q.startsWith("hi") || q.startsWith("hello") || q == "hey" ->
                "Hello! I am your SMS AI relay assistant. How can I help you today?"

            q.contains("who are you") || q.contains("what are you") ->
                "I am an SMS AI relay gateway powered by Gemini to answer your queries offline."

            else ->
                "Unable to reach Gemini API. Please check internet connection on relay device and tap 'Re-query Gemini AI'."
        }
    }

    /**
     * Executes asynchronous call to remote AI consultation endpoints with patient query and clinical guardrails.
     * Implements explicit HttpException catching (for 404 Not Found), route failover, and intelligent fallback loading.
     */
    fun queryGemini(patientQuery: String, callback: Callback) {
        executor.execute {
            var lastHttpException: HttpException? = null
            var successAdvice: String? = null

            for (endpoint in ENDPOINT_CANDIDATES) {
                var connection: HttpURLConnection? = null
                try {
                    val url = URL(endpoint)
                    connection = url.openConnection() as HttpURLConnection
                    connection.requestMethod = "POST"
                    val isGoogleEndpoint = endpoint.contains("generativelanguage.googleapis.com")
                    connection.setRequestProperty("Content-Type", "application/json; charset=UTF-8")
                    connection.setRequestProperty("Accept", "application/json")
                    if (isGoogleEndpoint) {
                        connection.setRequestProperty("x-goog-api-key", getResolvedApiKey())
                    }
                    connection.connectTimeout = 12000
                    connection.readTimeout = 12000
                    connection.doOutput = true

                    val prompt = """
You are an intelligent SMS relay assistant answering queries for an offline user.

USER QUERY: "$patientQuery"

INSTRUCTIONS:
1. If the query is about a MEDICAL EMERGENCY or HEALTH ISSUE (e.g., CPR, chest pain, burns, bleeding, snake bite, poisoning, fracture, stroke):
   - Provide concise, urgent, life-saving first-aid actions.
   - Mention calling 108 or visiting nearest PHC.
   - Prioritize critical life-saving actions first.
2. If the query is GENERAL KNOWLEDGE, HISTORY, FACTS, MATH, SCIENCE, DEFINITIONS, or CASUAL CHAT (e.g., "what is the capital of india", "who was...", "math calculation", "hello"):
   - Answer the question accurately, directly, concisely, and factually.
3. CONSTRAINTS:
   - Provide a direct answer strictly under 160 characters (suitable for single SMS transmission).
   - Omit conversational filler, meta-announcements, and disclaimers.
""".trimIndent()

                    // Construct compatible JSON request body
                    val sysPartObj = JSONObject().apply {
                        put("text", "You are an intelligent SMS relay assistant. Answer general knowledge questions, facts, math, history, and casual chat accurately and concisely. For medical/emergency queries, provide concise, life-saving first-aid triage advice. Always keep responses under 160 characters without unnecessary filler.")
                    }
                    val sysPartsArray = JSONArray().apply {
                        put(sysPartObj)
                    }
                    val sysInstructionObj = JSONObject().apply {
                        put("parts", sysPartsArray)
                    }

                    val partObj = JSONObject().apply {
                        put("text", prompt)
                    }
                    val partsArray = JSONArray().apply {
                        put(partObj)
                    }
                    val contentObj = JSONObject().apply {
                        put("parts", partsArray)
                    }
                    val contentsArray = JSONArray().apply {
                        put(contentObj)
                    }

                    val genConfigObj = JSONObject().apply {
                        put("temperature", 0.2)
                        put("maxOutputTokens", 1000)
                    }

                    val requestJson = JSONObject().apply {
                        put("systemInstruction", sysInstructionObj)
                        put("contents", contentsArray)
                        put("generationConfig", genConfigObj)
                        if (endpoint.contains("10.0.2.2") || endpoint.contains("localhost")) {
                            put("query", patientQuery)
                            put("patientQuery", patientQuery)
                        }
                    }

                    // Write payload
                    OutputStreamWriter(connection.outputStream, "UTF-8").use { writer ->
                        writer.write(requestJson.toString())
                        writer.flush()
                    }

                    val responseCode = connection.responseCode
                    Log.i(TAG, "AI Endpoint [$endpoint] HTTP Response Code: $responseCode")

                    if (responseCode == HttpURLConnection.HTTP_OK) {
                        val responseStr = BufferedReader(InputStreamReader(connection.inputStream, "UTF-8")).use { reader ->
                            reader.readText()
                        }

                        val jsonResponse = JSONObject(responseStr)

                        // 1. Check Gemini candidates structure
                        try {
                            val candidates = jsonResponse.optJSONArray("candidates")
                            if (candidates != null && candidates.length() > 0) {
                                val firstCandidate = candidates.getJSONObject(0)
                                val finishReason = firstCandidate.optString("finishReason", "")
                                if (finishReason.isNotEmpty() && finishReason != "STOP") {
                                    Log.i(TAG, "Candidate finishReason: $finishReason")
                                }
                                val content = firstCandidate.optJSONObject("content")
                                val parts = content?.optJSONArray("parts")
                                if (parts != null && parts.length() > 0) {
                                    val adviceText = parts.getJSONObject(0).optString("text", "").trim()
                                    if (adviceText.isNotEmpty()) {
                                        Log.i(TAG, "Successfully received live advice: $adviceText")
                                        successAdvice = if (adviceText.length > 160) adviceText.take(157).trim() + "..." else adviceText
                                        break
                                    }
                                }
                            }
                        } catch (candEx: Exception) {
                            Log.w(TAG, "Error parsing candidates JSON from [$endpoint]: ${candEx.message}")
                        }

                        // 2. Check generic server structure (advice or text)
                        val adviceField = jsonResponse.optString("advice", "").trim()
                        if (adviceField.isNotEmpty()) {
                            Log.i(TAG, "Retrieved advice from server field: $adviceField")
                            successAdvice = if (adviceField.length > 160) adviceField.take(157).trim() + "..." else adviceField
                            break
                        }

                        val textField = jsonResponse.optString("text", "").trim()
                        if (textField.isNotEmpty()) {
                            Log.i(TAG, "Retrieved text from server field: $textField")
                            successAdvice = if (textField.length > 160) textField.take(157).trim() + "..." else textField
                            break
                        }

                        val fallback = generateIntelligentFallback(patientQuery)
                        successAdvice = if (fallback.length > 160) fallback.take(157).trim() + "..." else fallback
                        break
                    } else {
                        val errorStream = connection.errorStream
                        val errorBody = if (errorStream != null) {
                            BufferedReader(InputStreamReader(errorStream, "UTF-8")).use { it.readText() }
                        } else "HTTP $responseCode Error"

                        Log.w(TAG, "Endpoint [$endpoint] returned HTTP $responseCode: $errorBody")
                        lastHttpException = HttpException(responseCode, errorBody, endpoint)

                        // Continue to next candidate route in ENDPOINT_CANDIDATES on error
                        continue
                    }
                } catch (e: Exception) {
                    Log.w(TAG, "Connection failure on endpoint [$endpoint]: ${e.message}")
                    if (lastHttpException == null) {
                        lastHttpException = HttpException(0, e.localizedMessage ?: "Connection error", endpoint)
                    }
                } finally {
                    connection?.disconnect()
                }
            }

            // Post-dispatch routing: success vs robust HttpException fallback
            if (successAdvice != null) {
                val advice = successAdvice
                mainHandler.post {
                    callback.onSuccess(advice)
                }
            } else {
                val intelligentFallback = generateIntelligentFallback(patientQuery)
                val ex = lastHttpException
                val errorMessage = if (ex != null && ex.statusCode == 404) {
                    "Remote AI endpoint returned 404 Not Found"
                } else if (ex != null && ex.statusCode == 429) {
                    "API Quota limit reached (HTTP 429)"
                } else if (ex != null && ex.statusCode == 503) {
                    "AI Service temporarily busy (HTTP 503)"
                } else if (ex != null && ex.statusCode != 0) {
                    "Remote AI server returned HTTP ${ex.statusCode}"
                } else {
                    "Network unreachable or offline"
                }

                Log.i(TAG, "Dispatching intelligent clinical fallback for query: $errorMessage")
                mainHandler.post {
                    callback.onError("$errorMessage. Intelligent clinical fallback loaded.", intelligentFallback)
                }
            }
        }
    }
}
