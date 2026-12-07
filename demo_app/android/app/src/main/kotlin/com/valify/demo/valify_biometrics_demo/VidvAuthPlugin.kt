package com.valify.demo.valify_biometrics_demo

import android.app.Activity
import android.graphics.Color
import com.vidv.dockit.generated.VIDVDocKitDocType
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import me.vidv.vidvauthsdk.global.VIDVAuthConfig
import me.vidv.vidvauthsdk.global.VIDVAuthData
import me.vidv.vidvauthsdk.global.VIDVAuthListener
import me.vidv.vidvauthsdk.global.VIDVAuthResponse
import me.vidv.vidvauthsdk.global.VIDVRecoveryType
import me.vidv.vidvauthsdk.global.VIDVSecurityType
import org.json.JSONObject
import java.util.UUID

/**
 * VIDV Auth SDK 4.1.x — Scenario A (non-SSO password / passcode).
 * @see https://valify.gitbook.io/auth-sdk/android-sdk/implementation-guide
 */
class VidvAuthPlugin(private val activity: Activity) : MethodChannel.MethodCallHandler {

    private var channel: MethodChannel? = null
    private var pendingResult: MethodChannel.Result? = null

    fun attach(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
        pendingResult = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startAuth" -> startAuth(call, result)
            else -> result.notImplemented()
        }
    }

    private fun startAuth(call: MethodCall, result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("busy", "Auth session already in progress", null)
            return
        }

        val baseUrl = call.argument<String>("base_url")?.trim().orEmpty()
        val bundleKey = call.argument<String>("bundle_key")?.trim().orEmpty()
        val clientAssertion = call.argument<String>("client_assertion")?.trim().orEmpty()
        val language = call.argument<String>("language")?.trim().orEmpty().ifEmpty { "en" }
        val userReferenceId = call.argument<String>("user_reference_id")?.trim().orEmpty()
        val primaryColor = call.argument<String>("primary_color")
        val securityType = call.argument<String>("security_type") ?: "password"
        val recoveryType = call.argument<String>("recovery_type") ?: "security_question"
        val docType = call.argument<String>("doc_type") ?: "egy_nid"
        val traceId = call.argument<String>("trace_id")?.trim().orEmpty()

        if (baseUrl.isEmpty() || bundleKey.isEmpty() || clientAssertion.isEmpty()) {
            result.error(
                "invalid_args",
                "base_url, bundle_key, and client_assertion are required",
                null,
            )
            return
        }
        if (language != "en" && language != "ar") {
            result.error("invalid_args", "language must be en or ar", null)
            return
        }
        if (userReferenceId.isEmpty()) {
            result.error(
                "invalid_args",
                "user_reference_id is required for non-SSO (password) launches",
                null,
            )
            return
        }

        pendingResult = result

        val builder = VIDVAuthConfig.Builder()
            .setBaseUrl(baseUrl)
            .setBundleKey(bundleKey)
            .setLanguage(language)
            .setClientAssertion(clientAssertion)
            .setUserReferenceId(userReferenceId)
            .setSecurityType(parseSecurityType(securityType))
            .setRecoveryType(parseRecoveryType(recoveryType))
            .setDocType(parseDocType(docType))
            .enablePostAuthAction(false)
            .useValifyBackground(true)

        val color = parseColor(primaryColor) ?: Color.parseColor("#1A7F7A")
        builder.setPrimaryColor(color)

        val headers = hashMapOf<String, String>()
        val sessionTrace = traceId.ifEmpty { UUID.randomUUID().toString() }
        headers["X-Trace-Id"] = sessionTrace
        headers["X-Valify-reference-userid"] = userReferenceId
        builder.setHeaders(headers)

        builder.start(activity, AuthListener())
    }

    private inner class AuthListener : VIDVAuthListener {
        override fun onAuthResult(result: VIDVAuthResponse) {
            val flutterResult = pendingResult ?: return
            pendingResult = null
            flutterResult.success(authResponseToJson(result))
        }
    }

    private fun parseSecurityType(raw: String): VIDVSecurityType = when (raw.lowercase()) {
        "passcode" -> VIDVSecurityType.PASSCODE
        else -> VIDVSecurityType.PASSWORD
    }

    private fun parseRecoveryType(raw: String): VIDVRecoveryType = when (raw.lowercase()) {
        "national_id", "nid" -> VIDVRecoveryType.NATIONAL_ID
        else -> VIDVRecoveryType.SECURITY_QUESTION
    }

    private fun parseDocType(raw: String): VIDVDocKitDocType = when (raw.lowercase()) {
        "passport" -> VIDVDocKitDocType.passport()
        "epassport" -> VIDVDocKitDocType.ePassport()
        "dza_nid", "dzanid", "dza" -> VIDVDocKitDocType.dzaNID()
        "tun_nid", "tunnid", "tun" -> VIDVDocKitDocType.tunNID()
        else -> VIDVDocKitDocType.egyNID()
    }

    private fun authResponseToJson(result: VIDVAuthResponse): String {
        val root = JSONObject()
        when (result) {
            is VIDVAuthResponse.Success -> {
                root.put("type", "success")
                root.put("data", authDataToJson(result.data))
            }

            is VIDVAuthResponse.BuilderError -> {
                root.put("type", "builderError")
                root.put("code", result.code)
                root.put("message", result.message)
            }

            is VIDVAuthResponse.ServiceFailure -> {
                root.put("type", "serviceFailure")
                root.put("code", result.code)
                root.put("message", result.message)
                result.data?.let { root.put("data", authDataToJson(it)) }
            }

            is VIDVAuthResponse.Exit -> {
                root.put("type", "exit")
                root.put("step", result.step)
                result.data?.let { root.put("data", authDataToJson(it)) }
            }
        }
        return root.toString()
    }

    private fun authDataToJson(data: VIDVAuthData): JSONObject {
        val json = JSONObject()
        json.put("deviceID", data.deviceID)
        json.put("accessToken", data.accessToken)
        json.put("refreshToken", data.refreshToken)
        json.put("idToken", data.idToken)
        json.put("tokenType", data.tokenType)
        if (data.expiresIn != null) {
            json.put("expiresIn", data.expiresIn)
        }
        val sessions = data.orchestratorData
        if (sessions != null) {
            json.put("orchestratorSessionCount", sessions.filterNotNull().size)
        }
        return json
    }

    private fun parseColor(hex: String?): Int? {
        if (hex.isNullOrBlank()) return null
        return try {
            Color.parseColor(if (hex.startsWith("#")) hex else "#$hex")
        } catch (_: IllegalArgumentException) {
            null
        }
    }

    companion object {
        const val CHANNEL = "com.valify.demo/vidv_auth"

        fun register(activity: Activity, messenger: BinaryMessenger): VidvAuthPlugin {
            return VidvAuthPlugin(activity).also { it.attach(messenger) }
        }
    }
}