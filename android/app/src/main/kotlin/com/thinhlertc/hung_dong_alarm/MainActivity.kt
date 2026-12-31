package com.thinhlertc.hung_dong_alarm

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.thinhlertc.hungdong/alarm"
        private const val PREFS_NAME = "hung_dong_prefs"
        private const val KEY_STATE_JSON = "state_json"
    }

    private var methodChannel: MethodChannel? = null
    private var pendingAlarmPayload: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractAlarmIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        extractAlarmIntent(intent)
        pendingAlarmPayload?.let { payload ->
            methodChannel?.invokeMethod("onAlarmFired", payload)
            pendingAlarmPayload = null
        }
    }

    private fun extractAlarmIntent(intent: Intent?) {
        if (intent?.getBooleanExtra("from_alarm", false) == true) {
            pendingAlarmPayload = mapOf(
                "id" to (intent.getStringExtra("alarm_id") ?: "alarm"),
                "label" to (intent.getStringExtra("label") ?: ""),
                "quote" to (intent.getStringExtra("quote") ?: ""),
                "mode" to (intent.getStringExtra("mode") ?: "morning"),
                "timeStr" to (intent.getStringExtra("time_str") ?: "")
            )
            intent.removeExtra("from_alarm")
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "loadState" -> {
                    val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    result.success(prefs.getString(KEY_STATE_JSON, null))
                }
                "saveState" -> {
                    val json = call.argument<String>("json") ?: ""
                    val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    prefs.edit().putString(KEY_STATE_JSON, json).apply()
                    result.success(true)
                }
                "playAlarmTone" -> {
                    AlarmPlayer.play(applicationContext)
                    result.success(true)
                }
                "stopAlarmTone" -> {
                    AlarmPlayer.stop(applicationContext)
                    result.success(true)
                }
                "requestPermissions" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                            != PackageManager.PERMISSION_GRANTED
                        ) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                1001
                            )
                        }
                    }
                    result.success(true)
                }
                "consumeLaunchAlarm" -> {
                    val payload = pendingAlarmPayload
                    pendingAlarmPayload = null
                    result.success(payload)
                }
                "scheduleAlarm" -> {
                    val id = call.argument<String>("id") ?: "alarm"
                    val epochMillis = call.argument<Number>("epochMillis")?.toLong() ?: 0L
                    val label = call.argument<String>("label") ?: ""
                    val quote = call.argument<String>("quote") ?: ""
                    val mode = call.argument<String>("mode") ?: "morning"
                    val timeStr = call.argument<String>("timeStr") ?: ""

                    scheduleNativeAlarm(id, epochMillis, label, quote, mode, timeStr)
                    result.success(true)
                }
                "cancelAlarm" -> {
                    val id = call.argument<String>("id") ?: "alarm"
                    cancelNativeAlarm(id)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun scheduleNativeAlarm(
        id: String,
        epochMillis: Long,
        label: String,
        quote: String,
        mode: String,
        timeStr: String
    ) {
        if (epochMillis <= System.currentTimeMillis() - 1000L) return
        val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val receiverIntent = Intent(applicationContext, AlarmReceiver::class.java).apply {
            putExtra("alarm_id", id)
            putExtra("label", label)
            putExtra("quote", quote)
            putExtra("mode", mode)
            putExtra("time_str", timeStr)
        }
        val pi = PendingIntent.getBroadcast(
            applicationContext,
            id.hashCode(),
            receiverIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val showIntent = Intent(applicationContext, MainActivity::class.java)
        val showPi = PendingIntent.getActivity(
            applicationContext,
            id.hashCode() + 1,
            showIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        try {
            val info = AlarmManager.AlarmClockInfo(epochMillis, showPi)
            am.setAlarmClock(info, pi)
        } catch (_: SecurityException) {
            try {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, epochMillis, pi)
            } catch (_: Exception) {
            }
        }
    }

    private fun cancelNativeAlarm(id: String) {
        val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val receiverIntent = Intent(applicationContext, AlarmReceiver::class.java)
        val pi = PendingIntent.getBroadcast(
            applicationContext,
            id.hashCode(),
            receiverIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        am.cancel(pi)
    }
}
