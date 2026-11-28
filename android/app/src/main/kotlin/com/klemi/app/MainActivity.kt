package com.klemi.app

import android.annotation.SuppressLint
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "klemi/config_google")
            .setMethodCallHandler { call, result ->
                if (call.method != "lire") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val serverClientId = clientWebId()
                result.success(
                    mapOf(
                        "gidClientId" to "",
                        "schemesUrl" to emptyList<String>(),
                        "clientWebPresent" to serverClientId.isNotEmpty(),
                        "serverClientId" to serverClientId,
                    ),
                )
            }
    }

    /// Client OAuth Web (`default_web_client_id`), ou chaîne vide s'il manque.
    /// Identifiant public, lu tel quel : rien n'est inventé.
    @SuppressLint("DiscouragedApi")
    private fun clientWebId(): String {
        val id = resources.getIdentifier("default_web_client_id", "string", packageName)
        if (id == 0) return ""
        return getString(id).trim()
    }
}
