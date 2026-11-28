package com.example.reus_tarragona_bus

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject

/**
 * Widget "Classifica": primi 3 della settimana per vittorie (piccolo) e anche
 * della sfida (medio). I dati li prepara l'app (SharedPreferences "flutter.lb_widget_data");
 * i colori sono quelli del tema dell'app. Un tocco apre il profilo.
 */
abstract class LeaderboardWidgetBase(private val layout: Int, private val medium: Boolean) : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val data = readData(context)
        for (id in ids) manager.updateAppWidget(id, build(context, data))
    }

    private fun readData(context: Context): JSONObject? {
        val raw = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.lb_widget_data", null) ?: return null
        return try { JSONObject(raw) } catch (e: Exception) { null }
    }

    private fun withAlpha(color: Int, a: Int) = (color and 0x00FFFFFF) or (a shl 24)

    private fun fillRow(
        ctx: Context, v: RemoteViews, p: String, o: JSONObject?, rank: Int, pal: NextBusWidgetProvider.Companion.Pal,
    ) {
        fun id(n: String) = ctx.resources.getIdentifier("${p}_$n", "id", ctx.packageName)
        if (o == null) {
            v.setViewVisibility(id("row"), View.GONE)
            return
        }
        val name = o.optString("n")
        v.setViewVisibility(id("row"), View.VISIBLE)
        v.setTextViewText(id("rank"), "$rank")
        v.setTextColor(id("rank"), if (rank == 1) 0xFFD9A21B.toInt() else pal.muted)
        v.setInt(id("avbg"), "setColorFilter", withAlpha(pal.accent, 0x40))
        v.setTextViewText(id("av"), name.take(1).uppercase())
        v.setTextColor(id("av"), pal.accent)
        v.setTextViewText(id("name"), name)
        v.setTextColor(id("name"), pal.text)
        v.setTextViewText(id("val"), "${o.optInt("v")}")
        v.setTextColor(id("val"), pal.text)
        val me = o.optBoolean("me")
        v.setViewVisibility(id("hl"), if (me) View.VISIBLE else View.GONE)
        v.setInt(id("hl"), "setColorFilter", withAlpha(pal.accent, 0x26))
    }

    private fun fillBoard(ctx: Context, v: RemoteViews, p: String, board: JSONObject?, pal: NextBusWidgetProvider.Companion.Pal) {
        val rows = board?.optJSONArray("rows")
        for (i in 0 until 3) fillRow(ctx, v, "$p${i + 1}", rows?.optJSONObject(i), i + 1, pal)
    }

    private fun build(ctx: Context, data: JSONObject?): RemoteViews {
        val v = RemoteViews(ctx.packageName, layout)
        val pal = NextBusWidgetProvider.palette(ctx, data)
        v.setOnClickPendingIntent(R.id.lb_root, NextBusWidgetProvider.openApp(ctx, 10, "profile"))
        v.setInt(R.id.lb_bg, "setColorFilter", pal.bg)
        v.setTextColor(R.id.lb_title, pal.accent)
        v.setTextColor(R.id.lb_msg, pal.text)
        val labels = data?.optJSONObject("labels")
        v.setTextViewText(R.id.lb_title, "🏆 ${labels?.optString("title") ?: "ErasBus Tarragona"}")
        val wins = data?.optJSONObject("wins")
        val ch = data?.optJSONObject("ch")
        val empty = wins?.optJSONArray("rows")?.length() ?: 0
        if (data == null || empty == 0) {
            v.setViewVisibility(R.id.lb_body, View.GONE)
            v.setViewVisibility(R.id.lb_msg, View.VISIBLE)
            v.setTextViewText(R.id.lb_msg, labels?.optString("empty") ?: "ErasBus Tarragona")
            return v
        }
        v.setViewVisibility(R.id.lb_body, View.VISIBLE)
        v.setViewVisibility(R.id.lb_msg, View.GONE)
        val hasName = data.optBoolean("hasName")
        if (medium) {
            fun head(label: String?, b: JSONObject?): String {
                val me = b?.optJSONObject("me")
                return (label ?: "") + if (me != null) "  ·  #${me.optInt("rank")}" else ""
            }
            v.setTextViewText(R.id.a_head, head(labels?.optString("wins"), wins))
            v.setTextViewText(R.id.b_head, head(labels?.optString("game"), ch))
            v.setTextColor(R.id.a_head, pal.muted)
            v.setTextColor(R.id.b_head, pal.muted)
            fillBoard(ctx, v, "a", wins, pal)
            fillBoard(ctx, v, "b", ch, pal)
        } else {
            val me = wins?.optJSONObject("me")
            v.setTextViewText(R.id.lb_rank, if (me != null) "#${me.optInt("rank")}" else "—")
            v.setTextColor(R.id.lb_rank, pal.accent)
            v.setTextViewText(
                R.id.lb_sub,
                if (me != null) "${labels?.optString("wins")}: ${me.optInt("v")}"
                else if (!hasName) labels?.optString("noName") ?: "" else "",
            )
            v.setTextColor(R.id.lb_sub, pal.muted)
            fillBoard(ctx, v, "s", wins, pal)
        }
        return v
    }
}

class LeaderboardSmallWidgetProvider : LeaderboardWidgetBase(R.layout.lb_widget_small, false)
class LeaderboardMediumWidgetProvider : LeaderboardWidgetBase(R.layout.lb_widget_medium, true)

object LeaderboardWidgets {
    /** Aggiorna tutti i widget classifica presenti (chiamato dall'app quando arrivano nuovi dati). */
    fun refreshAll(context: Context) {
        val m = AppWidgetManager.getInstance(context)
        for (cls in listOf(LeaderboardSmallWidgetProvider::class.java, LeaderboardMediumWidgetProvider::class.java)) {
            val ids = m.getAppWidgetIds(ComponentName(context, cls))
            if (ids.isEmpty()) continue
            val intent = android.content.Intent(context, cls).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            }
            context.sendBroadcast(intent)
        }
    }
}
