package com.thinhlertc.hung_dong_alarm

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import androidx.core.app.NotificationCompat

class AlarmReceiver : BroadcastReceiver() {
    companion object {
        const val CHANNEL_ID = "hung_dong_wakeup_channel"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val alarmId = intent.getStringExtra("alarm_id") ?: "alarm"
        val label = intent.getStringExtra("label") ?: "Đến giờ khởi động mục tiêu của bạn!"
        val quote = intent.getStringExtra("quote") ?: "Một bước nhỏ ngay lúc này thắng cả ngàn dự định ngày mai."
        val mode = intent.getStringExtra("mode") ?: "morning"
        val timeStr = intent.getStringExtra("time_str") ?: ""

        // Briefly acquire wake lock so notification & tone start reliably
        try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
            val wl = pm?.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
                "hungdong:alarm_wakelock"
            )
            wl?.acquire(15_000L)
        } catch (_: Exception) {
        }

        AlarmPlayer.play(context)

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("from_alarm", true)
            putExtra("alarm_id", alarmId)
            putExtra("label", label)
            putExtra("quote", quote)
            putExtra("mode", mode)
            putExtra("time_str", timeStr)
        }

        val fullScreenPendingIntent = PendingIntent.getActivity(
            context,
            alarmId.hashCode(),
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Báo thức & Động lực Hừng Đông",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Hiển thị lời nhắc và truyền động lực khi đến giờ báo thức"
                setSound(null, null) // Sound handled by AlarmPlayer
                enableVibration(true)
            }
            nm.createNotificationChannel(channel)
        }

        val titlePrefix = if (mode == "morning") "🌅 Động lực ngày mới" else "⚡ Làm ngay lập tức"
        val title = if (timeStr.isNotEmpty()) "$titlePrefix • $timeStr" else titlePrefix

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(label)
            .setStyle(NotificationCompat.BigTextStyle().bigText("$label\n\"$quote\""))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setOngoing(true)
            .setContentIntent(fullScreenPendingIntent)
            .setFullScreenIntent(fullScreenPendingIntent, true)
            .build()

        try {
            nm.notify(AlarmPlayer.NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
        }
    }
}
