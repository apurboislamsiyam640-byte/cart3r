package com.cart3r.cart3r

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Handles the `cart3r/app_icon` channel: switching the launcher icon.
///
/// Each ready-made icon (see lib/icons/app_icons.dart) has an
/// `activity-alias` in AndroidManifest.xml pointing at MainActivity with
/// that icon. Switching enables exactly one launcher component — the
/// alias, or MainActivity itself for the `default` icon — and disables
/// the rest with DONT_KILL_APP, so the running app is not killed.
/// Some launchers only refresh the icon after leaving the home screen
/// (rarely a reboot); the app itself keeps working either way.
class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "cart3r/app_icon"
        private const val LIVE_CHANNEL = "cart3r/live_fgs"
        private const val PACKAGE = "com.cart3r.cart3r"

        // Must stay in sync with AppIcons.all aliases in
        // lib/icons/app_icons.dart (alias = ".Icon_<id>").
        private val ALIASES = listOf(
            "Icon_u_worksmart",
            "Icon_u_socialpen",
            "Icon_u_phonesocial",
            "Icon_u_goldend",
            "Icon_u_robotposter",
            "Icon_u_premiumgold",
            "Icon_u_bluepro",
            "Icon_u_varsitypro",
            "Icon_u_phonepro",
            "Icon_u_crownphone",
            "Icon_u_robotphone",
            "Icon_m_crownd",
            "Icon_m_socialring",
            "Icon_m_robot",
            "Icon_m_laptopd",
            "Icon_m_violetroyal",
            "Icon_m_emerald",
            "Icon_m_sunsetred",
            "Icon_m_pinkcandy",
            "Icon_m_goldcoins",
            "Icon_m_homeworkbook",
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "setIcon") {
                    // Dart sends the alias as declared in app_icons.dart,
                    // WITH a leading dot (".Icon_u_worksmart"); the
                    // ALIASES list and the manifest component names use
                    // the dot-less form. Normalize before comparing —
                    // without this, every non-default icon was rejected.
                    val alias = (call.argument<String>("alias") ?: "default")
                        .removePrefix(".")
                    result.success(setIcon(alias))
                } else {
                    result.notImplemented()
                }
            }

        // Live-session foreground service channel (see
        // LiveForegroundService.kt). Dart starts it only while the app is
        // in the foreground, after the user started a live session (and,
        // for screen share, after the system consent dialog). The
        // notification's End button calls back into Dart as
        // `onEndRequested`, so the session is ended on the server too.
        val liveChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, LIVE_CHANNEL,
        )
        LiveForegroundService.endCallback = {
            runOnUiThread { liveChannel.invokeMethod("onEndRequested", null) }
        }
        liveChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    try {
                        val intent = Intent(this, LiveForegroundService::class.java).apply {
                            action = LiveForegroundService.ACTION_START
                            putExtra(
                                LiveForegroundService.EXTRA_TITLE,
                                call.argument<String>("title"),
                            )
                            putExtra(
                                LiveForegroundService.EXTRA_BODY,
                                call.argument<String>("body"),
                            )
                            putExtra(
                                LiveForegroundService.EXTRA_END_LABEL,
                                call.argument<String>("endLabel"),
                            )
                            putExtra(
                                LiveForegroundService.EXTRA_TYPES,
                                call.argument<String>("types"),
                            )
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "stop" -> {
                    try {
                        stopService(Intent(this, LiveForegroundService::class.java))
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun setIcon(alias: String): Boolean {
        return try {
            val pm = packageManager
            val main = ComponentName(PACKAGE, "$PACKAGE.MainActivity")
            // Default icon = MainActivity itself enabled, all aliases off.
            // Any other icon = its alias enabled, MainActivity + rest off.
            val targetAlias = if (alias == "default") null else alias
            if (targetAlias != null && !ALIASES.contains(targetAlias)) return false
            for (name in ALIASES) {
                val state = if (name == targetAlias) {
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                } else {
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                }
                pm.setComponentEnabledSetting(
                    ComponentName(PACKAGE, "$PACKAGE.$name"),
                    state,
                    PackageManager.DONT_KILL_APP,
                )
            }
            pm.setComponentEnabledSetting(
                main,
                if (targetAlias == null) {
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                } else {
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                },
                PackageManager.DONT_KILL_APP,
            )
            true
        } catch (_: Exception) {
            false
        }
    }
}
