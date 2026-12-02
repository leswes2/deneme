// payload_module/Payload.kt
package com.dark.deviceinfo

import android.content.Context
import kotlin.concurrent.thread

class Payload {
    fun start(context: Context) {
        thread {
            // Gercek RAT operasyonlari (C2 baglantisi, SMS, Konum vb.) buraya yazilacak.
            // Uygulama acildiginda arka planda calismaya baslayacak.
        }
    }
}
