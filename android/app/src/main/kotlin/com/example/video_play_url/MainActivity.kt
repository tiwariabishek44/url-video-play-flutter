package com.example.video_play_url

import android.app.ActivityManager
import android.content.Context
import android.os.Debug
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "video_play_url/gpu_memory"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getGpuMemory" -> {
                    val gpuMemory = getGpuMemoryBytes()
                    result.success(gpuMemory)
                }
                "getTextureMemory" -> {
                    // On Android, texture memory is part of graphics memory
                    // We can estimate it from native heap usage
                    val textureMemory = getNativeHeapBytes()
                    result.success(textureMemory)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    /**
     * Get GPU memory usage in bytes.
     * Uses Debug.MemoryInfo to get graphics memory allocation.
     */
    private fun getGpuMemoryBytes(): Long {
        return try {
            val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val memInfo = Debug.MemoryInfo()
            Debug.getMemoryInfo(memInfo)
            
            // Get graphics memory (includes GL textures, etc.)
            // This is available on Android 6.0+ (API 23)
            val graphicsMemory = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.M) {
                memInfo.getMemoryStat("summary.graphics")?.toLongOrNull() ?: 0L
            } else {
                0L
            }
            
            graphicsMemory * 1024 // Convert KB to bytes
        } catch (e: Exception) {
            0L
        }
    }

    /**
     * Get native heap usage (includes texture allocations).
     */
    private fun getNativeHeapBytes(): Long {
        return try {
            Debug.getNativeHeapAllocatedSize()
        } catch (e: Exception) {
            0L
        }
    }
}

