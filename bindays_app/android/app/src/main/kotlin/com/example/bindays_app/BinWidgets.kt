package com.bindays.app.release

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.TextStyle
import java.time.temporal.TemporalAdjusters
import java.util.Locale
import org.json.JSONObject

/** Key the Flutter side (HomeWidgetManager) stores the payload JSON under. */
private const val DATA_KEY = "bindays_widget_data"

/** Rows shown per week before collapsing the rest into "+N more". */
private const val MAX_ROWS = 4

/** A single bin collected on a given date. */
private data class WidgetBin(val date: LocalDate, val name: String, val colour: Int)

/** Parsed widget payload. [location] is null when no address is set up. */
private class WidgetData(val location: String?, val bins: List<WidgetBin>) {
    companion object {
        fun from(prefs: SharedPreferences): WidgetData {
            val json = prefs.getString(DATA_KEY, null) ?: return WidgetData(null, emptyList())
            return try {
                val root = JSONObject(json)
                val location =
                    if (root.isNull("location")) null else root.optString("location")
                val bins = mutableListOf<WidgetBin>()
                val collections = root.optJSONArray("collections")
                if (collections != null) {
                    for (i in 0 until collections.length()) {
                        val collection = collections.getJSONObject(i)
                        val date = LocalDate.parse(collection.getString("date"))
                        val binsJson = collection.optJSONArray("bins") ?: continue
                        for (j in 0 until binsJson.length()) {
                            val bin = binsJson.getJSONObject(j)
                            bins.add(
                                WidgetBin(
                                    date,
                                    bin.optString("name"),
                                    bin.optLong("colour", 0xFF9E9E9E).toInt(),
                                ),
                            )
                        }
                    }
                }
                WidgetData(location, bins.sortedBy { it.date })
            } catch (e: Exception) {
                WidgetData(null, emptyList())
            }
        }
    }

    /** Bins collected between [start] and [end] inclusive. */
    fun between(start: LocalDate, end: LocalDate): List<WidgetBin> =
        bins.filter { !it.date.isBefore(start) && !it.date.isAfter(end) }
}

/** Weeks run Monday to Sunday. "This week" starts from today. */
private fun endOfWeek(today: LocalDate): LocalDate =
    today.with(TemporalAdjusters.nextOrSame(DayOfWeek.SUNDAY))

private fun dayLabel(context: Context, date: LocalDate, today: LocalDate): String =
    when (date) {
        today -> context.getString(R.string.widget_today)
        today.plusDays(1) -> context.getString(R.string.widget_tomorrow)
        else -> date.dayOfWeek.getDisplayName(TextStyle.SHORT, Locale.getDefault())
    }

/** Fills a week section (rows container + empty label) with [bins]. */
private fun fillSection(
    context: Context,
    views: RemoteViews,
    rowsId: Int,
    emptyId: Int,
    bins: List<WidgetBin>,
    today: LocalDate,
) {
    views.removeAllViews(rowsId)
    views.setViewVisibility(emptyId, if (bins.isEmpty()) View.VISIBLE else View.GONE)

    val shown = if (bins.size > MAX_ROWS) bins.take(MAX_ROWS - 1) else bins
    for (bin in shown) {
        val row = RemoteViews(context.packageName, R.layout.widget_bin_row)
        row.setInt(R.id.widget_bin_dot, "setColorFilter", bin.colour)
        row.setTextViewText(R.id.widget_bin_name, bin.name)
        row.setTextViewText(R.id.widget_bin_day, dayLabel(context, bin.date, today))
        views.addView(rowsId, row)
    }

    if (shown.size < bins.size) {
        val row = RemoteViews(context.packageName, R.layout.widget_bin_row)
        row.setViewVisibility(R.id.widget_bin_dot, View.INVISIBLE)
        row.setTextViewText(
            R.id.widget_bin_name,
            context.getString(R.string.widget_more, bins.size - shown.size),
        )
        row.setTextViewText(R.id.widget_bin_day, "")
        views.addView(rowsId, row)
    }
}

/** Builds the shared chrome: location header, set-up state and tap-to-open. */
private fun baseViews(context: Context, layoutId: Int, data: WidgetData): RemoteViews {
    val views = RemoteViews(context.packageName, layoutId)

    val intent =
        Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
    val pendingIntent =
        PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

    val setUp = data.location != null
    views.setTextViewText(R.id.widget_location, data.location ?: "BinDays")
    views.setViewVisibility(R.id.widget_setup, if (setUp) View.GONE else View.VISIBLE)
    views.setViewVisibility(R.id.widget_content, if (setUp) View.VISIBLE else View.GONE)
    return views
}

/** Home screen widget showing the bins collected for the rest of this week. */
class ThisWeekWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val data = WidgetData.from(widgetData)
        val today = LocalDate.now()
        val views = baseViews(context, R.layout.widget_this_week, data)
        fillSection(
            context,
            views,
            R.id.this_week_rows,
            R.id.this_week_empty,
            data.between(today, endOfWeek(today)),
            today,
        )
        appWidgetIds.forEach { appWidgetManager.updateAppWidget(it, views) }
    }
}

/** Home screen widget showing the bins collected this week and next week. */
class TwoWeekWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val data = WidgetData.from(widgetData)
        val today = LocalDate.now()
        val thisWeekEnd = endOfWeek(today)
        val views = baseViews(context, R.layout.widget_two_week, data)
        fillSection(
            context,
            views,
            R.id.this_week_rows,
            R.id.this_week_empty,
            data.between(today, thisWeekEnd),
            today,
        )
        fillSection(
            context,
            views,
            R.id.next_week_rows,
            R.id.next_week_empty,
            data.between(thisWeekEnd.plusDays(1), thisWeekEnd.plusDays(7)),
            today,
        )
        appWidgetIds.forEach { appWidgetManager.updateAppWidget(it, views) }
    }
}
