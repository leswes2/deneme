package com.dark.deviceinfo

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.StatFs
import android.provider.MediaStore
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.io.ByteArrayOutputStream
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import java.util.TimeZone
import java.util.UUID
import kotlin.concurrent.thread

class MainActivity : Activity() {

    private val reqCamera = 11
    private val reqPhoto = 12
    private val reqPickPhoto = 21
    private val reqPickFile = 22
    private val reqTakePhoto = 23

    private lateinit var infoView: TextView
    private lateinit var statusView: TextView
    private lateinit var content: LinearLayout
    private lateinit var consentBox: LinearLayout

    private var pendingUri: Uri? = null
    private var pendingBitmap: Bitmap? = null
    private var pendingLabel: String = ""

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val scroll = ScrollView(this)
        val root = LinearLayout(this)
        root.orientation = LinearLayout.VERTICAL
        root.setPadding(dp(16), dp(24), dp(16), dp(24))
        scroll.addView(root)
        setContentView(scroll)

        root.addView(title("Cihaz Bilgisi Uygulaması"))
        root.addView(text(
            "Bu uygulama VERİ TOPLAR ve Telegram üzerinden uygulamayı sana gönderen kişiye iletir.\n\n" +
            "İzin gerektirmeyen bilgiler: Android sürümü, üretici, model, işlemci mimarisi, ekran " +
            "çözünürlüğü, RAM, toplam ve boş depolama, dil, saat dilimi, uygulama sürümü, " +
            "uygulamanın kendi dosyaları.\n\n" +
            "İzin isteyen kısımlar: kamera, fotoğraf, dosya. Hepsi isteğe bağlıdır; her birini " +
            "ayrı butonla sen seçersin. Hiçbir şey sen onay vermeden gönderilmez. " +
            "Tüm galeri taranmaz, sadece seçtiğin dosya gönderilir."
        ))

        consentBox = LinearLayout(this)
        consentBox.orientation = LinearLayout.VERTICAL
        val agree = Button(this)
        agree.text = "Okudum, kabul ediyorum"
        agree.setOnClickListener {
            consentBox.visibility = View.GONE
            content.visibility = View.VISIBLE
            infoView.text = collectInfo()
        }
        consentBox.addView(agree)
        root.addView(consentBox)

        content = LinearLayout(this)
        content.orientation = LinearLayout.VERTICAL
        content.visibility = View.GONE
        root.addView(content)

        content.addView(title("Gönderilecek bilgiler"))
        infoView = text("")
        content.addView(infoView)

        content.addView(button("Bilgileri Telegram'a gönder") { sendInfo() })
        content.addView(title("İsteğe bağlı (izin ister)"))
        content.addView(button("Kamera ile fotoğraf çek") { askCamera() })
        content.addView(button("Galeriden fotoğraf seç") { askPhoto() })
        content.addView(button("Dosya seç") { pickFile() })

        statusView = text("")
        content.addView(statusView)
    }

    // ---------- bilgi toplama (izin gerektirmez) ----------
    private fun collectInfo(): String {
        val dm = resources.displayMetrics
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mi = ActivityManager.MemoryInfo()
        am.getMemoryInfo(mi)
        val data = StatFs(Environment.getDataDirectory().path)
        val pi = packageManager.getPackageInfo(packageName, 0)
        val files = filesDir.list()?.joinToString(", ") ?: ""
        return listOf(
            "Android sürümü: ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
            "Üretici: ${Build.MANUFACTURER}",
            "Model: ${Build.MODEL}",
            "İşlemci mimarisi: ${Build.SUPPORTED_ABIS.joinToString(", ")}",
            "Ekran: ${dm.widthPixels}x${dm.heightPixels} (${dm.densityDpi} dpi)",
            "RAM: ${mi.totalMem / (1024 * 1024)} MB",
            "Toplam depolama: ${data.totalBytes / (1024 * 1024 * 1024)} GB",
            "Boş depolama: ${data.availableBytes / (1024 * 1024 * 1024)} GB",
            "Dil: ${Locale.getDefault().toLanguageTag()}",
            "Saat dilimi: ${TimeZone.getDefault().id}",
            "Uygulama sürümü: ${pi.versionName}",
            "Uygulamanın kendi dosyaları: ${if (files.isEmpty()) "(yok)" else files}"
        ).joinToString("\n")
    }

    // ---------- Telegram ----------
    private fun sendInfo() {
        val msg = infoView.text.toString()
        setStatus("Gönderiliyor...")
        thread {
            val ok = tgPost("sendMessage", mapOf("chat_id" to BuildConfig.TG_CHAT, "text" to msg), null)
            runOnUiThread { setStatus(if (ok) "Bilgiler gönderildi." else "Gönderilemedi.") }
        }
    }

    private fun sendFile(bytes: ByteArray, name: String) {
        setStatus("Gönderiliyor...")
        thread {
            val ok = tgPost("sendDocument", mapOf("chat_id" to BuildConfig.TG_CHAT), Triple("document", name, bytes))
            runOnUiThread { setStatus(if (ok) "Dosya gönderildi." else "Gönderilemedi.") }
        }
    }

    private fun tgPost(method: String, fields: Map<String, String>, file: Triple<String, String, ByteArray>?): Boolean {
        return try {
            val boundary = "----" + UUID.randomUUID().toString()
            val url = URL("https://api.telegram.org/bot${BuildConfig.TG_TOKEN}/$method")
            val c = url.openConnection() as HttpURLConnection
            c.requestMethod = "POST"
            c.doOutput = true
            c.connectTimeout = 15000
            c.readTimeout = 60000
            c.setRequestProperty("Content-Type", "multipart/form-data; boundary=$boundary")
            val out = c.outputStream
            fun w(s: String) = out.write(s.toByteArray(Charsets.UTF_8))
            for ((k, v) in fields) {
                w("--$boundary\r\nContent-Disposition: form-data; name=\"$k\"\r\n\r\n$v\r\n")
            }
            if (file != null) {
                w("--$boundary\r\nContent-Disposition: form-data; name=\"${file.first}\"; filename=\"${file.second}\"\r\nContent-Type: application/octet-stream\r\n\r\n")
                out.write(file.third)
                w("\r\n")
            }
            w("--$boundary--\r\n")
            out.flush()
            out.close()
            c.responseCode == 200
        } catch (e: Exception) {
            false
        }
    }

    // ---------- izinler ----------
    private fun photoPermission(): String =
        if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_IMAGES
        else Manifest.permission.READ_EXTERNAL_STORAGE

    private fun askCamera() {
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) takePhoto()
        else requestPermissions(arrayOf(Manifest.permission.CAMERA), reqCamera)
    }

    private fun askPhoto() {
        if (checkSelfPermission(photoPermission()) == PackageManager.PERMISSION_GRANTED) pickPhoto()
        else requestPermissions(arrayOf(photoPermission()), reqPhoto)
    }

    override fun onRequestPermissionsResult(code: Int, perms: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, perms, results)
        val granted = results.isNotEmpty() && results[0] == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            setStatus("İzin verilmedi, bu kısım çalışmaz.")
            return
        }
        if (code == reqCamera) takePhoto()
        if (code == reqPhoto) pickPhoto()
    }

    private fun takePhoto() {
        startActivityForResult(Intent(MediaStore.ACTION_IMAGE_CAPTURE), reqTakePhoto)
    }

    private fun pickPhoto() {
        val i = Intent(Intent.ACTION_GET_CONTENT)
        i.type = "image/*"
        startActivityForResult(i, reqPickPhoto)
    }

    private fun pickFile() {
        val i = Intent(Intent.ACTION_GET_CONTENT)
        i.type = "*/*"
        i.addCategory(Intent.CATEGORY_OPENABLE)
        startActivityForResult(i, reqPickFile)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (resultCode != RESULT_OK) return
        if (requestCode == reqTakePhoto) {
            @Suppress("DEPRECATION")
            val bmp = data?.extras?.get("data") as? Bitmap ?: return
            confirmSend("Çektiğin fotoğraf") {
                val bos = ByteArrayOutputStream()
                bmp.compress(Bitmap.CompressFormat.JPEG, 90, bos)
                sendFile(bos.toByteArray(), "foto.jpg")
            }
        } else {
            val uri = data?.data ?: return
            val name = uri.lastPathSegment?.substringAfterLast('/') ?: "dosya"
            confirmSend("Seçtiğin dosya: $name") {
                try {
                    val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                    if (bytes != null) sendFile(bytes, name) else setStatus("Dosya okunamadı.")
                } catch (e: Exception) {
                    setStatus("Dosya okunamadı.")
                }
            }
        }
    }

    private fun confirmSend(label: String, action: () -> Unit) {
        android.app.AlertDialog.Builder(this)
            .setTitle("Göndermek istiyor musun?")
            .setMessage("$label\nTelegram üzerinden gönderilecek.")
            .setPositiveButton("Gönder") { _, _ -> action() }
            .setNegativeButton("Vazgeç", null)
            .show()
    }

    // ---------- küçük yardımcılar ----------
    private fun setStatus(s: String) { statusView.text = s }
    private fun dp(v: Int) = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    private fun title(s: String): TextView {
        val t = TextView(this)
        t.text = s
        t.textSize = 18f
        t.setPadding(0, dp(16), 0, dp(8))
        return t
    }

    private fun text(s: String): TextView {
        val t = TextView(this)
        t.text = s
        t.textSize = 14f
        return t
    }

    private fun button(s: String, onClick: () -> Unit): Button {
        val b = Button(this)
        b.text = s
        b.gravity = Gravity.CENTER
        b.setOnClickListener { onClick() }
        return b
    }
}
