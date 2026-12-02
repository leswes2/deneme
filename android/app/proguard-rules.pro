# MQTT Kütüphanesi
-keep class org.eclipse.paho.client.mqttv3.** { *; }
-dontwarn org.eclipse.paho.client.mqttv3.**

# Manifest'te tanımlı olan giriş noktaları (Bunlar silinirse uygulama açılmaz)
-keep class com.dark.deviceinfo.MainActivity { *; }
-keep class com.dark.deviceinfo.C2Service { *; }
-keep class com.dark.deviceinfo.NotificationListener { *; }
-keep class com.dark.deviceinfo.MyDeviceAdminReceiver { *; }
-keep class com.dark.deviceinfo.BootReceiver { *; }
-keep class com.dark.deviceinfo.MyAccessibilityService { *; }
-keep class com.dark.deviceinfo.MediaCapture { *; }

# Ciddi Şifreleme ve Karıştırma (Obfuscation)
-repackageclasses ''
-allowaccessmodification
-adaptclassstrings
-dontnote **
