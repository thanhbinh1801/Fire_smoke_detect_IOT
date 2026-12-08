package com.iot.fire_smoke_iot_flutter

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.iot.fire_smoke_iot_flutter/vibration"
        ).setMethodCallHandler { call, result ->
            if (call.method != "fireAlert") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            if (vibrator == null || !vibrator.hasVibrator()) {
                result.success(false)
                return@setMethodCallHandler
            }

            val timings = longArrayOf(0, 500, 180, 500, 180, 700)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val amplitudes = intArrayOf(0, 255, 0, 255, 0, 255)
                vibrator.vibrate(
                    VibrationEffect.createWaveform(timings, amplitudes, -1)
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(timings, -1)
            }
            result.success(true)
        }
    }
}
