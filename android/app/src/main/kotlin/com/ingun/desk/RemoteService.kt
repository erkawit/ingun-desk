package com.ingun.desk

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat

/** The notice that lets Android keep the app reachable, and share the screen. */
class RemoteService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val sharing = who != null
        val n = Notices.state(this, id, who)
        try {
            when {
                Build.VERSION.SDK_INT >= 34 -> startForeground(1, n,
                    if (sharing) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION else ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
                Build.VERSION.SDK_INT >= 29 && sharing -> startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
                else -> startForeground(1, n)
            }
        } catch (e: Exception) {
            // Android refuses this from the background; the window will try again.
            Log.w("IngUnDesk", "service: $e")
            stopSelf()
        }
        ready.toList().forEach { it() }
        ready.clear()
        // Without its Dart side the service would be an empty promise.
        return START_NOT_STICKY
    }

    companion object {
        private var id: String? = null
        private var who: String? = null
        private val ready = mutableListOf<() -> Unit>()

        private fun update(c: Context, then: (() -> Unit)? = null) {
            val i = Intent(c, RemoteService::class.java)
            if (id == null && who == null) {
                c.stopService(i)
                then?.invoke()
                return
            }
            then?.let { ready.add(it) }
            try {
                if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(i) else c.startService(i)
            } catch (e: Exception) {
                Log.w("IngUnDesk", "service: $e")
                then?.let { ready.remove(it); it() }
            }
        }

        fun listen(c: Context, id: String?) {
            this.id = id
            update(c)
        }

        /** [then] runs once Android has seen the notice; only then may the capture start. */
        fun share(c: Context, who: String?, then: () -> Unit) {
            this.who = who
            update(c, then)
        }
    }
}

object Notices {
    private fun manager(c: Context) = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun open(c: Context): PendingIntent = PendingIntent.getActivity(c, 0,
        Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    private fun base(c: Context, channel: String, name: Int, level: Int): NotificationCompat.Builder {
        if (Build.VERSION.SDK_INT >= 26) manager(c).createNotificationChannel(NotificationChannel(channel, c.getString(name), level))
        return NotificationCompat.Builder(c, channel).setSmallIcon(R.drawable.ic_stat).setColor(0xFF08804F.toInt()).setContentIntent(open(c))
    }

    fun state(c: Context, id: String?, who: String?): Notification {
        val b = base(c, "ready", R.string.channel_ready, NotificationManager.IMPORTANCE_LOW).setOngoing(true).setSilent(true)
        if (who != null) b.setContentTitle(c.getString(R.string.sharing, who)).setContentText(c.getString(R.string.sharing_hint))
        else b.setContentTitle(c.getString(R.string.ready)).setContentText(c.getString(R.string.ready_id, id ?: ""))
        return b.build()
    }

    fun knock(c: Context, who: String) {
        if (MainActivity.front != null) return
        manager(c).notify(2, base(c, "knock", R.string.channel_knock, NotificationManager.IMPORTANCE_HIGH)
            .setContentTitle(c.getString(R.string.knock, who)).setContentText(c.getString(R.string.knock_hint))
            .setPriority(NotificationCompat.PRIORITY_HIGH).setCategory(NotificationCompat.CATEGORY_CALL)
            .setAutoCancel(true).setTimeoutAfter(90_000).build())
    }

    fun clearKnock(c: Context) = manager(c).cancel(2)
}
