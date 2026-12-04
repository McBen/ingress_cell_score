package com.example.ingress_cell_score

import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val COOKIE_CHANNEL = "com.example.ingress_cell_score/cookies"
    private val WIDGET_CHANNEL = "com.example.ingress_cell_score/widget_config"
    private var pendingWidgetId: Int = -1

    override fun onCreate(savedInstanceState: Bundle?) {
        handleIntent(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent?.action == "com.example.ingress_cell_score.CONFIG_WIDGET") {
            pendingWidgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, COOKIE_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "getCookies") {
                val url = call.argument<String>("url") ?: "https://intel.ingress.com"
                val cookieManager = CookieManager.getInstance()
                val cookies = cookieManager.getCookie(url)
                result.success(cookies ?: "")
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getWidgetId" -> {
                    result.success(pendingWidgetId)
                    pendingWidgetId = -1
                }
                "finishConfig" -> {
                    val widgetId = call.argument<Int>("appWidgetId") ?: -1
                    val intent = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                    setResult(RESULT_OK, intent)
                    finish()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
