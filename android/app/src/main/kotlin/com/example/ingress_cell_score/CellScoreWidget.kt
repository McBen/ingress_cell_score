package com.example.ingress_cell_score

import android.content.ComponentName
import android.content.Context
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.color.ColorProvider
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import org.json.JSONObject

class CellScoreWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val snapshotJson = prefs.getString("flutter.widget_snapshot", null)

        var cellName = "Ingress Cell Score"
        var enlScore = "-"
        var resScore = "-"
        var diffStr = "Differenz: -"
        var isDemo = false

        if (snapshotJson != null) {
            try {
                val json = JSONObject(snapshotJson)
                cellName = json.optString("cellName", "Ingress Cell Score")
                val enl = json.optInt("enlightened", -1)
                val res = json.optInt("resistance", -1)
                val diff = json.optInt("difference", 0)
                if (enl >= 0) enlScore = enl.toString()
                if (res >= 0) resScore = res.toString()
                diffStr = if (diff > 0) "ENL +$diff" else if (diff < 0) "RES +${-diff}" else "Gleichstand"
                isDemo = json.optBoolean("isDemo", false)
            } catch (e: Exception) {
                cellName = "Fehler beim Laden"
            }
        }

        provideContent {
            GlanceTheme {
                Column(
                    modifier = GlanceModifier
                        .fillMaxSize()
                        .background(ColorProvider(day = Color(0xFF121212), night = Color(0xFF121212)))
                        .padding(12.dp)
                        .clickable(actionStartActivity(ComponentName(context, MainActivity::class.java))),
                    verticalAlignment = Alignment.Vertical.CenterVertically,
                    horizontalAlignment = Alignment.Horizontal.CenterHorizontally
                ) {
                    Row(
                        modifier = GlanceModifier.fillMaxWidth(),
                        horizontalAlignment = Alignment.Horizontal.Start,
                        verticalAlignment = Alignment.Vertical.CenterVertically
                    ) {
                        Text(
                            text = cellName,
                            style = TextStyle(
                                color = ColorProvider(day = Color(0xFFFFD700), night = Color(0xFFFFD700)),
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Bold
                            )
                        )
                        if (isDemo) {
                            Spacer(modifier = GlanceModifier.width(6.dp))
                            Text(
                                text = "DEMO",
                                style = TextStyle(
                                    color = ColorProvider(day = Color(0xFFFF9800), night = Color(0xFFFF9800)),
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            )
                        }
                    }
                    Spacer(modifier = GlanceModifier.height(8.dp))
                    Row(
                        modifier = GlanceModifier.fillMaxWidth(),
                        horizontalAlignment = Alignment.Horizontal.CenterHorizontally
                    ) {
                        Column(modifier = GlanceModifier.defaultWeight()) {
                            Text(
                                text = "ENL",
                                style = TextStyle(color = ColorProvider(day = Color(0xFF00FF66), night = Color(0xFF00FF66)), fontSize = 11.sp)
                            )
                            Text(
                                text = enlScore,
                                style = TextStyle(
                                    color = ColorProvider(day = Color(0xFFFFFFFF), night = Color(0xFFFFFFFF)),
                                    fontSize = 16.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            )
                        }
                        Spacer(modifier = GlanceModifier.width(16.dp))
                        Column(
                            modifier = GlanceModifier.defaultWeight(),
                            horizontalAlignment = Alignment.Horizontal.End
                        ) {
                            Text(
                                text = "RES",
                                style = TextStyle(color = ColorProvider(day = Color(0xFF00CCFF), night = Color(0xFF00CCFF)), fontSize = 11.sp)
                            )
                            Text(
                                text = resScore,
                                style = TextStyle(
                                    color = ColorProvider(day = Color(0xFFFFFFFF), night = Color(0xFFFFFFFF)),
                                    fontSize = 16.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            )
                        }
                    }
                    Spacer(modifier = GlanceModifier.height(6.dp))
                    Text(
                        text = diffStr,
                        style = TextStyle(
                            color = ColorProvider(day = Color(0xFFAAAAAA), night = Color(0xFFAAAAAA)),
                            fontSize = 11.sp
                        )
                    )
                }
            }
        }
    }
}

class CellScoreWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = CellScoreWidget()
}
