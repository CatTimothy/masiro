package com.qingnovel.masiro

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import kotlin.math.ceil
import kotlin.math.max

/**
 * 桌面小组件的三种数据来源。
 *
 * `key` 与 Dart 侧 `HomeWidgetService` 传到 MethodChannel 的 kind 保持一致。
 * 标题/图标用于快照缺失时的兜底，route 是点击标题后打开的 deep link。
 */
enum class HomeWidgetKind(
    val key: String,
    val titleResource: Int,
    val iconResource: Int,
    val headerUri: Uri,
) {
    FAVORITES(
        "favorites",
        R.string.home_widget_favorites_title,
        R.drawable.home_widget_icon_favorites,
        Uri.parse("masiro://favorites"),
    ),
    UPDATES(
        "updates",
        R.string.home_widget_updates_title,
        R.drawable.home_widget_icon_updates,
        Uri.parse("masiro://home"),
    ),
    READING(
        "reading",
        R.string.home_widget_reading_title,
        R.drawable.home_widget_icon_reading,
        Uri.parse("masiro://history"),
    ),
    FORUM_FAVORITES(
        "forumFavorites",
        R.string.home_widget_forum_favorites_title,
        R.drawable.home_widget_icon_forum,
        Uri.parse("masiro://favorites?page=1"),
    ),
    POST_FAVORITES(
        "postFavorites",
        R.string.home_widget_post_favorites_title,
        R.drawable.home_widget_icon_post,
        Uri.parse("masiro://favorites?page=2"),
    );

    fun itemUri(item: HomeWidgetItem): Uri = when (this) {
        FAVORITES, UPDATES -> Uri.Builder()
            .scheme("masiro")
            .authority("novel")
            .appendQueryParameter("novel_id", item.id)
            .build()

        READING -> Uri.Builder()
            .scheme("masiro")
            .authority("reader")
            .appendQueryParameter("novel_id", item.id)
            .appendQueryParameter("chapter_id", item.type.toString())
            .build()

        FORUM_FAVORITES -> Uri.Builder()
            .scheme("masiro")
            .authority("forum")
            .appendQueryParameter("forum_id", item.id)
            .build()

        POST_FAVORITES -> Uri.Builder()
            .scheme("masiro")
            .authority("post")
            .appendQueryParameter("post_id", item.id)
            .build()
    }
}

data class HomeWidgetItem(
    val id: String,
    val type: Long,
    val title: String,
    val progress: String,
    val coverPath: String,
    val compactProgress: String = "",
    val sourceName: String = "",
    val badge: String = "",
    val pageProgress: Int = -1,
)

data class HomeWidgetSnapshot(
    val title: String,
    val emptyText: String,
    val items: List<HomeWidgetItem>,
    val kind: HomeWidgetKind,
    val subtitle: String = "",
    val locked: Boolean = false,
)

class FavoritesCoverWidget : HomeWidgetProvider(HomeWidgetKind.FAVORITES, true)
class FavoritesListWidget : HomeWidgetProvider(HomeWidgetKind.FAVORITES, false)
class UpdatesCoverWidget : HomeWidgetProvider(HomeWidgetKind.UPDATES, true)
class UpdatesListWidget : HomeWidgetProvider(HomeWidgetKind.UPDATES, false)
class ReadingCoverWidget : HomeWidgetProvider(HomeWidgetKind.READING, true)
class ReadingListWidget : HomeWidgetProvider(HomeWidgetKind.READING, false)
class ForumFavoritesCoverWidget : HomeWidgetProvider(HomeWidgetKind.FORUM_FAVORITES, true)
class ForumFavoritesListWidget : HomeWidgetProvider(HomeWidgetKind.FORUM_FAVORITES, false)
class PostFavoritesCoverWidget : HomeWidgetProvider(HomeWidgetKind.POST_FAVORITES, true)
class PostFavoritesListWidget : HomeWidgetProvider(HomeWidgetKind.POST_FAVORITES, false)

open class HomeWidgetProvider(
    private val kind: HomeWidgetKind,
    private val covers: Boolean,
) : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val snapshot = HomeWidgets.load(context, kind)
        appWidgetIds.forEach {
            HomeWidgets.render(context, appWidgetManager, it, covers, snapshot)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        HomeWidgets.render(
            context,
            appWidgetManager,
            appWidgetId,
            covers,
            HomeWidgets.load(context, kind),
        )
    }
}

object HomeWidgets {
    private const val PREFERENCES = "home_widgets"
    private const val SNAPSHOT_PREFIX = "snapshot_"
    private const val MAX_ITEMS = 6
    private const val MAX_IMAGE_SIZE = 256
    private const val MAX_IMAGE_DIMENSION = 32768
    private const val MAX_COVER_BYTES = 4L * 1024L * 1024L

    fun register(context: Context, messenger: BinaryMessenger) {
        val appContext = context.applicationContext
        MethodChannel(
            messenger,
            "com.qingnovel.masiro/widgets",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasWidgets" -> {
                    val storedKind = call.arguments as? String
                    val kind = HomeWidgetKind.values().firstOrNull { it.key == storedKind }
                    result.success(
                        kind != null &&
                            providers(appContext).any { (providerKind, _, ids) ->
                                providerKind == kind && ids.isNotEmpty()
                            },
                    )
                }

                "update" -> {
                    val json = call.arguments as? String
                    if (json == null) {
                        result.error(
                            "INVALID_SNAPSHOT",
                            "Widget data must be a JSON string.",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    try {
                        val snapshot = parse(appContext, json)
                        val editor = preferences(appContext).edit()
                        if (snapshot.locked) {
                            // 锁定状态下不保留任何卡片内容，避免下次渲染读回旧数据。
                            HomeWidgetKind.values().forEach { editor.remove(snapshotKey(it)) }
                        } else {
                            editor.putString(snapshotKey(snapshot.kind), json)
                        }
                        if (!editor.commit()) {
                            result.error(
                                "WIDGET_STORAGE_FAILED",
                                "Unable to save widget data.",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        val manager = AppWidgetManager.getInstance(appContext)
                        for ((kind, covers, ids) in providers(appContext)) {
                            if (!snapshot.locked && kind != snapshot.kind) {
                                continue
                            }
                            val data = if (snapshot.locked) {
                                emptySnapshot(appContext, kind)
                            } else {
                                snapshot
                            }
                            ids.forEach {
                                render(appContext, manager, it, covers, data)
                            }
                        }
                        result.success(null)
                    } catch (error: Exception) {
                        result.error(
                            "WIDGET_UPDATE_FAILED",
                            "Unable to update widgets.",
                            null,
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun preferences(context: Context) =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    private fun snapshotKey(kind: HomeWidgetKind) = "$SNAPSHOT_PREFIX${kind.key}"

    private fun providers(context: Context): List<Triple<HomeWidgetKind, Boolean, IntArray>> {
        val manager = AppWidgetManager.getInstance(context)
        return listOf(
            Triple(HomeWidgetKind.FAVORITES, true, FavoritesCoverWidget::class.java),
            Triple(HomeWidgetKind.FAVORITES, false, FavoritesListWidget::class.java),
            Triple(HomeWidgetKind.UPDATES, true, UpdatesCoverWidget::class.java),
            Triple(HomeWidgetKind.UPDATES, false, UpdatesListWidget::class.java),
            Triple(HomeWidgetKind.READING, true, ReadingCoverWidget::class.java),
            Triple(HomeWidgetKind.READING, false, ReadingListWidget::class.java),
            Triple(HomeWidgetKind.FORUM_FAVORITES, true, ForumFavoritesCoverWidget::class.java),
            Triple(HomeWidgetKind.FORUM_FAVORITES, false, ForumFavoritesListWidget::class.java),
            Triple(HomeWidgetKind.POST_FAVORITES, true, PostFavoritesCoverWidget::class.java),
            Triple(HomeWidgetKind.POST_FAVORITES, false, PostFavoritesListWidget::class.java),
        ).map { (kind, covers, type) ->
            Triple(kind, covers, manager.getAppWidgetIds(ComponentName(context, type)))
        }
    }

    private fun parse(context: Context, json: String): HomeWidgetSnapshot {
        val objectValue = JSONObject(json)
        val kindKey = objectValue.optString("kind")
        val kind = HomeWidgetKind.values().firstOrNull { it.key == kindKey }
            ?: throw IllegalArgumentException("Unknown widget kind: $kindKey")
        val array = objectValue.optJSONArray("items") ?: JSONArray()
        val items = ArrayList<HomeWidgetItem>()
        for (index in 0 until minOf(array.length(), MAX_ITEMS)) {
            val item = array.optJSONObject(index) ?: continue
            val id = item.optString("id").trim()
            if (id.isEmpty()) {
                continue
            }
            items.add(
                HomeWidgetItem(
                    id = id,
                    type = item.optLong("type", 0L),
                    title = item.optString("title"),
                    progress = item.optString("progress"),
                    compactProgress = item.optString("compactProgress"),
                    coverPath = item.optString("coverPath"),
                    sourceName = item.optString("sourceName"),
                    badge = item.optString("badge"),
                    pageProgress = item.optInt("pageProgress", -1)
                        .takeIf { it in 0..100 } ?: -1,
                ),
            )
            if (items.size >= MAX_ITEMS) {
                break
            }
        }
        return HomeWidgetSnapshot(
            title = objectValue.optString("title").trim()
                .ifEmpty { context.getString(kind.titleResource) },
            emptyText = objectValue.optString("emptyText").trim()
                .ifEmpty { context.getString(R.string.home_widget_empty) },
            items = items,
            kind = kind,
            subtitle = objectValue.optString("subtitle"),
            locked = objectValue.optBoolean("locked", false),
        )
    }

    private fun emptySnapshot(context: Context, kind: HomeWidgetKind) = HomeWidgetSnapshot(
        title = context.getString(kind.titleResource),
        emptyText = context.getString(R.string.home_widget_empty),
        items = emptyList(),
        kind = kind,
    )

    fun load(context: Context, kind: HomeWidgetKind): HomeWidgetSnapshot {
        val json = preferences(context).getString(snapshotKey(kind), null)
        if (json != null) {
            runCatching { parse(context, json) }
                .getOrNull()
                ?.takeIf { it.kind == kind }
                ?.let { return it }
        }
        return emptySnapshot(context, kind)
    }

    fun render(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        covers: Boolean,
        snapshot: HomeWidgetSnapshot,
    ) {
        // 快照带锁定标记时只展示入口，不渲染标题和封面。
        val visible = if (snapshot.locked) {
            emptySnapshot(context, snapshot.kind)
        } else {
            snapshot
        }
        val layout = if (covers) R.layout.home_widget_cover else R.layout.home_widget_list
        val views = RemoteViews(context.packageName, layout)
        val openWidget = pendingIntent(context, visible.kind.headerUri)
        views.setOnClickPendingIntent(android.R.id.background, openWidget)
        views.setOnClickPendingIntent(R.id.home_widget_header, openWidget)
        views.setImageViewResource(R.id.home_widget_kind_icon, visible.kind.iconResource)
        views.setTextViewText(R.id.home_widget_title, visible.title)
        views.setTextViewText(R.id.home_widget_empty, visible.emptyText)
        views.setTextViewText(R.id.home_widget_subtitle, visible.subtitle)
        views.removeAllViews(R.id.home_widget_items)

        val options = manager.getAppWidgetOptions(id)
        val landscape =
            context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val width = options.getInt(
            if (landscape) {
                AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH
            } else {
                AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH
            },
            if (covers) 180 else 250,
        ).takeIf { it > 0 } ?: 180
        val height = options.getInt(
            if (landscape) {
                AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT
            } else {
                AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT
            },
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 180),
        ).takeIf { it > 0 } ?: 180
        val fontScale = context.resources.configuration.fontScale
        val showSubtitle = visible.subtitle.isNotEmpty() && height >= 200
        val showSource = width >= 240 && height >= 260
        // 最近阅读优先保留进度行；标题只占 1 行，其他卡片维持原规则。
        val titleLines = if (visible.kind == HomeWidgetKind.READING ||
            !covers || height < 240 || width < 220
        ) 1 else 2
        val headerHeight = max(32, ceil(18 * fontScale + 4).toInt()) +
            if (showSubtitle) ceil(14 * fontScale + 2).toInt() else 0
        val hasMetadata = showSource || visible.items.any { it.badge.isNotEmpty() }
        val rowHeight = max(
            66,
            ceil(
                (17 * titleLines + 14 + if (hasMetadata) 14 else 0) * fontScale + 21,
            ).toInt(),
        )
        val count = if (covers) {
            when {
                width >= 300 -> 3
                width >= 160 -> 2
                else -> 1
            }
        } else {
            ((height - 32 - headerHeight) / rowHeight).coerceIn(1, MAX_ITEMS)
        }
        val coverTextHeight = ceil(
            (16 * titleLines + 13 + if (showSource) 12 else 0) * fontScale + 20,
        ).toInt()
        val coverHeight = minOf(
            180,
            ((width - 24 - count * 8) / count.toFloat() / 0.72f).toInt(),
            height - 32 - headerHeight - coverTextHeight,
        ).coerceAtLeast(28)

        views.setViewVisibility(
            R.id.home_widget_subtitle,
            if (showSubtitle) View.VISIBLE else View.GONE,
        )

        visible.items.take(count).forEach { item ->
            val child = RemoteViews(
                context.packageName,
                if (covers) R.layout.home_widget_book else R.layout.home_widget_row,
            )
            child.setTextViewText(R.id.home_widget_item_title, item.title)
            child.setInt(R.id.home_widget_item_title, "setMaxLines", titleLines)
            val progressText = if (visible.kind == HomeWidgetKind.READING &&
                covers && item.compactProgress.isNotEmpty()
            ) {
                item.compactProgress
            } else {
                item.progress
            }
            child.setTextViewText(
                R.id.home_widget_item_progress,
                progressText.ifEmpty { context.getString(R.string.home_widget_continue) },
            )
            child.setTextViewText(R.id.home_widget_item_source, item.sourceName)
            child.setViewVisibility(
                R.id.home_widget_item_source,
                if (showSource && item.sourceName.isNotEmpty()) View.VISIBLE else View.GONE,
            )
            child.setTextViewText(R.id.home_widget_item_badge, item.badge)
            child.setViewVisibility(
                R.id.home_widget_item_badge,
                if (item.badge.isEmpty()) View.GONE else View.VISIBLE,
            )
            child.setViewVisibility(
                R.id.home_widget_item_bar,
                if (item.pageProgress >= 0) View.VISIBLE else View.GONE,
            )
            child.setProgressBar(
                R.id.home_widget_item_bar,
                100,
                item.pageProgress.coerceAtLeast(0),
                false,
            )
            if (covers) {
                // 独立限制封面高度，避免被桌面卡片的高画布拉扯。
                child.setInt(
                    R.id.home_widget_image,
                    "setMaxHeight",
                    (coverHeight * context.resources.displayMetrics.density).toInt(),
                )
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    child.setViewLayoutWidth(
                        R.id.home_widget_cover_frame,
                        coverHeight * 0.72f,
                        TypedValue.COMPLEX_UNIT_DIP,
                    )
                    child.setViewLayoutHeight(
                        R.id.home_widget_image,
                        coverHeight.toFloat(),
                        TypedValue.COMPLEX_UNIT_DIP,
                    )
                }
            }
            child.setContentDescription(
                R.id.home_widget_item,
                listOf(
                    item.title,
                    item.progress,
                    item.sourceName,
                    item.badge,
                    if (item.pageProgress >= 0) {
                        context.getString(R.string.home_widget_chapter_progress, item.pageProgress)
                    } else {
                        ""
                    },
                ).filter { it.isNotEmpty() }.joinToString(", "),
            )
            child.setOnClickPendingIntent(
                R.id.home_widget_item,
                pendingIntent(context, visible.kind.itemUri(item)),
            )
            val image = loadCover(context, item.coverPath)
            if (image == null) {
                child.setImageViewResource(
                    R.id.home_widget_image,
                    R.drawable.home_widget_placeholder,
                )
            } else {
                child.setImageViewBitmap(R.id.home_widget_image, image)
            }
            views.addView(R.id.home_widget_items, child)
        }
        if (covers && visible.items.isNotEmpty()) {
            // Keep every cover slot the same width even when there are fewer
            // items than slots; otherwise one book stretches across the whole
            // row and its cover loses the normal portrait proportions.
            repeat(count - minOf(visible.items.size, count)) {
                views.addView(
                    R.id.home_widget_items,
                    RemoteViews(context.packageName, R.layout.home_widget_spacer),
                )
            }
        }
        views.setViewVisibility(
            R.id.home_widget_items,
            if (visible.items.isEmpty()) View.GONE else View.VISIBLE,
        )
        views.setViewVisibility(
            R.id.home_widget_empty,
            if (visible.items.isEmpty()) View.VISIBLE else View.GONE,
        )
        manager.updateAppWidget(id, views)
    }

    private fun pendingIntent(context: Context, uri: Uri): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, uri, context, MainActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP,
            )
        }
        // Uri 本身参与 PendingIntent 的身份判定；requestCode 也按 Uri 区分，
        // 保证同一张卡片里的不同小说不会复用同一个点击目标。
        return PendingIntent.getActivity(
            context,
            uri.toString().hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun loadCover(context: Context, path: String): Bitmap? {
        if (path.isEmpty()) {
            return null
        }
        return try {
            val file = File(path).canonicalFile
            val allowedRoots = listOf(
                context.filesDir,
                context.cacheDir,
                File(context.applicationInfo.dataDir, "app_flutter"),
            ).map { it.canonicalFile }
            if (allowedRoots.none { file.path.startsWith(it.path + File.separator) }) {
                return null
            }
            if (!file.isFile || file.length() > MAX_COVER_BYTES) {
                return null
            }
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, bounds)
            if (bounds.outWidth <= 0 ||
                bounds.outHeight <= 0 ||
                bounds.outWidth > MAX_IMAGE_DIMENSION ||
                bounds.outHeight > MAX_IMAGE_DIMENSION
            ) {
                return null
            }
            var sampleSize = 1
            while (max(bounds.outWidth, bounds.outHeight) / sampleSize > MAX_IMAGE_SIZE) {
                sampleSize *= 2
            }
            val options = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inJustDecodeBounds = false
            }
            BitmapFactory.decodeFile(file.path, options)
        } catch (_: Exception) {
            null
        } catch (_: OutOfMemoryError) {
            null
        }
    }
}
