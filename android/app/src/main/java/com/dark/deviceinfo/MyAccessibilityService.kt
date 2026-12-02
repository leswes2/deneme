// android/app/src/main/java/com/dark/deviceinfo/MyAccessibilityService.kt
package com.dark.deviceinfo

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent

class MyAccessibilityService : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Erişilebilirlik olayları burada yakalanacak
    }

    override fun onInterrupt() {
        // Kesintiye uğradığında yapılacaklar
    }
}
