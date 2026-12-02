# MQTT Kütüphanesi Koruması (Crash önleyici)
-keep class org.eclipse.paho.client.mqttv3.** { *; }
-dontwarn org.eclipse.paho.client.mqttv3.**

# RAT Sınıfları Koruması
-keep class com.dark.deviceinfo.** { *; }

# JSON ve Yansıma Koruması
-keepattributes Signature
-keepattributes *Annotation*
