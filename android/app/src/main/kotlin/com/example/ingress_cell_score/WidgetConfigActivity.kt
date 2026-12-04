package com.example.ingress_cell_score

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.Button
import android.widget.EditText
import android.widget.Toast

class WidgetConfigActivity : Activity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)

        setContentView(R.layout.widget_config_activity)

        appWidgetId = intent?.extras?.getInt(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        val prefs = getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
        val flutterPrefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

        val defaultCell = flutterPrefs.getString("flutter.selected_cell_name", "NR02-GOLF-12") ?: "NR02-GOLF-12"

        val editText = findViewById<EditText>(R.id.widget_config_cell_input)
        editText.setText(defaultCell)

        findViewById<Button>(R.id.widget_config_save_btn).setOnClickListener {
            val cellName = editText.text.toString().trim().uppercase()
            if (cellName.isNotEmpty()) {
                prefs.edit().putString("widget_cell_id_$appWidgetId", cellName).apply()

                val currentSnapshot = prefs.getString("widget_snapshot", null) ?: flutterPrefs.getString("flutter.widget_snapshot", null)
                val currentChart = prefs.getString("widget_chart_path", null) ?: flutterPrefs.getString("flutter.widget_chart_path", null)

                if (currentSnapshot != null) {
                    prefs.edit().putString("widget_snapshot_$appWidgetId", currentSnapshot).apply()
                }
                if (currentChart != null) {
                    prefs.edit().putString("widget_chart_path_$appWidgetId", currentChart).apply()
                }

                val appWidgetManager = AppWidgetManager.getInstance(this)
                CellScoreWidgetProvider.updateAppWidget(this, appWidgetManager, appWidgetId)

                val resultValue = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                setResult(RESULT_OK, resultValue)
                finish()
            } else {
                Toast.makeText(this, "Bitte einen gültigen Zellennamen eingeben", Toast.LENGTH_SHORT).show()
            }
        }
    }
}
