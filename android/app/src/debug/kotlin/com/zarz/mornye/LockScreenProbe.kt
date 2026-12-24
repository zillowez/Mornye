package com.zarz.mornye

import android.app.Activity
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.database.Cursor
import android.graphics.Color
import android.graphics.RenderEffect
import android.graphics.Shader
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextClock
import android.widget.TextView
import androidx.core.view.WindowCompat
import java.lang.ref.WeakReference
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Throwaway, debug builds only: does this phone let Mornye open a player over
 * the lock screen? It keeps a short log that the setup screen shows.
 */
internal object LockScreenProbe {
    var shown = WeakReference<LockScreenProbeActivity>(null)

    private fun prefs(context: Context) = context.getSharedPreferences("lock_screen_probe", Context.MODE_PRIVATE)

    fun log(context: Context): String = prefs(context).getString("log", "").orEmpty()

    fun note(context: Context, line: String) {
        val at = SimpleDateFormat("HH:mm:ss", Locale.ROOT).format(Date())
        val lines = (listOf("$at  $line") + log(context).lines().filter { it.isNotEmpty() }).take(40)
        prefs(context).edit().putString("log", lines.joinToString("\n")).apply()
    }

    fun locked(context: Context) = context.getSystemService(KeyguardManager::class.java).isKeyguardLocked

    fun open(context: Context, moment: String) {
        val playing = PlayerWidgetBridge.live && PlayerWidgetBridge.latestState(context).optBoolean("playing")
        val allowed = Settings.canDrawOverlays(context)
        if (!playing || !allowed) {
            note(context, "$moment: not opened (playing=$playing, allowed=$allowed)")
            return
        }
        runCatching {
            context.startActivity(
                Intent(context, LockScreenProbeActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION),
            )
        }.fold({ note(context, "$moment: asked to open") }, { note(context, "$moment: failed, $it") })
    }

    fun register(context: Context) {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(receiverContext: Context, intent: Intent) {
                val visible = shown.get()
                when (intent.action) {
                    Intent.ACTION_SCREEN_OFF -> if (visible == null) open(context, "Screen off")
                    Intent.ACTION_SCREEN_ON -> when {
                        !locked(context) -> visible?.finish()
                        visible == null -> open(context, "Screen on")
                    }
                    Intent.ACTION_USER_PRESENT -> visible?.finish()
                }
            }
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        if (Build.VERSION.SDK_INT >= 33) {
            context.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            context.registerReceiver(receiver, filter)
        }
    }
}

/** Starts the probe with the process, so nothing outside debug builds changes. */
class LockScreenProbeInit : ContentProvider() {
    override fun onCreate(): Boolean {
        context?.let { LockScreenProbe.register(it.applicationContext ?: it) }
        return true
    }

    override fun query(
        uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?,
    ): Cursor? = null

    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int = 0
}

private fun Activity.dp(value: Int) = (value * resources.displayMetrics.density).toInt()

/** The bare player. It is its own activity, so none of the app is behind it. */
class LockScreenProbeActivity : Activity() {
    private val main = Handler(Looper.getMainLooper())
    private lateinit var backdrop: ImageView
    private lateinit var cover: ImageView
    private lateinit var title: TextView
    private lateinit var artist: TextView
    private lateinit var play: ImageView
    private var artworkKey: String? = null
    private var touchedAt = 0f
    private val refresh = object : Runnable {
        override fun run() {
            draw()
            main.postDelayed(this, 400)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        LockScreenProbe.shown = WeakReference(this)
        WindowCompat.setDecorFitsSystemWindows(window, false)

        backdrop = ImageView(this).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
            alpha = 0.6f
            if (Build.VERSION.SDK_INT >= 31) setRenderEffect(RenderEffect.createBlurEffect(90f, 90f, Shader.TileMode.CLAMP))
        }
        cover = ImageView(this)
        title = label(22f, Color.WHITE)
        artist = label(16f, 0xc4ffffff.toInt())
        val clock = TextClock(this).apply {
            textSize = 56f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        }
        val buttons = LinearLayout(this).apply { gravity = Gravity.CENTER }
        fun button(icon: Int, command: String) = ImageView(this).apply {
            setImageResource(icon)
            setPadding(dp(20), dp(20), dp(20), dp(20))
            contentDescription = command
            setOnClickListener { PlayerWidgetBridge.command(command) {} }
            buttons.addView(this, LinearLayout.LayoutParams(dp(80), dp(80)))
        }
        button(R.drawable.ic_mornye_previous, "previous")
        play = button(R.drawable.ic_mornye_play, "toggle")
        button(R.drawable.ic_mornye_next, "next")

        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(32), dp(72), dp(32), dp(48))
            addView(clock, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(cover, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f).apply { setMargins(0, dp(24), 0, dp(24)) })
            addView(title, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(artist, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(buttons, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(16) })
            addView(label(13f, 0xa0ffffff.toInt()).apply { text = "Swipe up to unlock" },
                LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(24) })
        }
        setContentView(FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            addView(backdrop, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            addView(column, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        })
    }

    private fun label(size: Float, color: Int) = TextView(this).apply {
        textSize = size
        setTextColor(color)
        gravity = Gravity.CENTER
        maxLines = 1
        ellipsize = android.text.TextUtils.TruncateAt.END
    }

    private fun draw() {
        val state = PlayerWidgetBridge.latestState(this)
        title.text = state.optString("title")
        artist.text = state.optString("artist")
        play.setImageResource(if (state.optBoolean("playing")) R.drawable.ic_mornye_pause else R.drawable.ic_mornye_play)
        val key = state.optString("artworkKey")
        if (key == artworkKey) return
        artworkKey = key
        val image = PlayerWidgetProvider.cover(this, state)
        cover.setImageBitmap(image)
        backdrop.setImageBitmap(image)
    }

    override fun onResume() {
        super.onResume()
        LockScreenProbe.note(this, "Player on screen (locked=${LockScreenProbe.locked(this)})")
        main.post(refresh)
    }

    override fun onPause() {
        main.removeCallbacks(refresh)
        super.onPause()
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        if (event.action == MotionEvent.ACTION_DOWN) touchedAt = event.y
        if (event.action == MotionEvent.ACTION_UP && touchedAt - event.y > dp(120)) {
            getSystemService(KeyguardManager::class.java).requestDismissKeyguard(this, null)
        }
        return super.dispatchTouchEvent(event)
    }

    override fun onDestroy() {
        if (LockScreenProbe.shown.get() === this) LockScreenProbe.shown.clear()
        super.onDestroy()
    }
}

/** Asks for the permission and shows what happened at the last locks. */
class LockScreenProbeSetupActivity : Activity() {
    private lateinit var status: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        status = TextView(this).apply { textSize = 15f; setTextIsSelectable(true) }
        val allow = Button(this).apply {
            text = "Allow display over other apps"
            setOnClickListener {
                startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
            }
        }
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(72), dp(24), dp(48))
            addView(allow)
            addView(status)
        }
        setContentView(android.widget.ScrollView(this).apply { addView(column) })
    }

    override fun onResume() {
        super.onResume()
        val allowed = if (Settings.canDrawOverlays(this)) "allowed" else "NOT allowed"
        status.text = "Display over other apps: $allowed\n\n" +
            "Play a song in this test copy of Mornye, lock the phone, then wake it.\n\n" + LockScreenProbe.log(this)
    }
}
