package com.example.xiaomi_budget

import android.app.WallpaperManager
import android.graphics.BitmapFactory
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.example.xiaomi_budget/wallpaper"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "setLockScreenWallpaper") {
                val path = call.argument<String>("path")
                if (path != null) {
                    val success = setLockScreen(path)
                    result.success(success)
                } else {
                    result.error("INVALID_PATH", "Image path is null", null)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    private fun setLockScreen(imagePath: String): Boolean {
        return try {
            val file = File(imagePath)
            if (!file.exists()) return false
            val bitmap = BitmapFactory.decodeFile(file.absolutePath) ?: return false
            val wallpaperManager = WallpaperManager.getInstance(applicationContext)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                wallpaperManager.setBitmap(bitmap, null, true, WallpaperManager.FLAG_LOCK)
            } else {
                wallpaperManager.setBitmap(bitmap)
            }
            true
        } catch (e: Exception) {
            e.printStackTrace()
            false
        }
    }
}
