package com.everydaymo.everyday_mo

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews

/// The home-screen widget: open the app, or go straight to adding income, an
/// expense or an investment. It shows no amounts, since anyone who sees the
/// phone sees the home screen.
///
/// The widget picker offers three starting shapes (the classes at the end).
/// They are otherwise the same widget: resized, each one changes its layout
/// to suit its new size.
open class QuickAddWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, views(context, manager.getAppWidgetOptions(id)))
    }

    /// Resized. Android 12+ picks the right shape by itself; older phones
    /// need it sent again.
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) manager.updateAppWidget(id, views(context, options))
    }

    private fun views(context: Context, options: Bundle): RemoteViews {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return RemoteViews(Shape.entries.associate { SizeF(it.minWidth, it.minHeight) to it.views(context) })
        }
        // The launcher gives one size for each way of holding the phone:
        // narrow and tall upright, wide and short on its side.
        fun size(key: String) = options.getInt(key).toFloat()
        val upright = Shape.fitting(
            size(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH), size(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT))
        val sideways = Shape.fitting(
            size(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH), size(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT))
        return RemoteViews(sideways.views(context), upright.views(context))
    }
}

/// How the widget is laid out, and the smallest size (in dp) each one suits.
private enum class Shape(val layout: Int, val minWidth: Float, val minHeight: Float) {
    /// One short row, with no room for words.
    ICONS(R.layout.widget_row, 180f, 40f),
    ROW(R.layout.widget_row, 220f, 60f),
    SQUARE(R.layout.widget_square, 110f, 110f),
    WIDE(R.layout.widget_wide, 220f, 130f),
    TALL(R.layout.widget_tall, 110f, 250f);

    fun views(context: Context) = RemoteViews(context.packageName, layout).apply {
        // The same links as the iPhone widget; the app reads them in
        // lib/core/app_links.dart.
        val open = link(context, "records")
        setOnClickPendingIntent(android.R.id.background, open)
        setOnClickPendingIntent(R.id.widget_open, open)
        setOnClickPendingIntent(R.id.widget_income, link(context, "entry/new?kind=income"))
        setOnClickPendingIntent(R.id.widget_expense, link(context, "entry/new?kind=expense"))
        setOnClickPendingIntent(R.id.widget_invest, link(context, "more/investments?add=1"))
        if (this@Shape == ICONS) {
            for (label in labels) setViewVisibility(label, View.GONE)
        }
    }

    companion object {
        private val labels = listOf(
            R.id.widget_open_label, R.id.widget_income_label, R.id.widget_expense_label, R.id.widget_invest_label)

        /// The closest shape that fits, as Android 12+ chooses.
        fun fitting(width: Float, height: Float) = entries
            .filter { it.minWidth <= width && it.minHeight <= height }
            .minByOrNull { (width - it.minWidth).let { w -> w * w } + (height - it.minHeight).let { h -> h * h } }
            ?: if (height < SQUARE.minHeight) ICONS else SQUARE
    }
}

/// Each link has its own address, which is what keeps Android from treating
/// the buttons as one and the same.
private fun link(context: Context, path: String): PendingIntent {
    val intent = Intent(Intent.ACTION_VIEW, Uri.parse("everydaymo://app/$path"), context, MainActivity::class.java)
        // Use the app that's already open, closing anything (a file picker)
        // it had opened on top, rather than starting a second copy.
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    return PendingIntent.getActivity(
        context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
}

// Android lists one widget per class. Don't rename these: widgets already on
// people's home screens are tied to the names.
class SquareWidget : QuickAddWidget()
class WideWidget : QuickAddWidget()
class RowWidget : QuickAddWidget()
