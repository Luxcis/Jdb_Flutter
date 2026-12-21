package io.github.luxcis.jade

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PIKPAK_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "openLink") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val link = call.argument<String>("link")
                if (link.isNullOrBlank()) {
                    result.success("failed")
                    return@setMethodCallHandler
                }
                result.success(openWithPikPak(link))
            }
    }

    private fun openWithPikPak(link: String): String {
        if (!isPackageInstalled(PIKPAK_PACKAGE)) {
            return "not_installed"
        }
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, link)
            setPackage(PIKPAK_PACKAGE)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return try {
            startActivity(intent)
            "opened"
        } catch (_: ActivityNotFoundException) {
            "failed"
        } catch (_: SecurityException) {
            "failed"
        }
    }

    @Suppress("DEPRECATION")
    private fun isPackageInstalled(packageName: String): Boolean {
        return try {
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                packageManager.getPackageInfo(packageName, 0)
            }
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    companion object {
        private const val PIKPAK_CHANNEL = "io.github.luxcis.jade/pikpak"
        private const val PIKPAK_PACKAGE = "com.pikcloud.pikpak"
    }
}
