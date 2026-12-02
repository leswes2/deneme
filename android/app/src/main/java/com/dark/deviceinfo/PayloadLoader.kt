// android/app/src/main/java/com/dark/deviceinfo/PayloadLoader.kt
package com.dark.deviceinfo

import android.content.Context
import android.os.Build
import dalvik.system.InMemoryDexClassLoader
import java.nio.ByteBuffer

object PayloadLoader {
    fun load(context: Context) {
        try {
            val inputStream = context.assets.open("payload.dex")
            val bytes = inputStream.readBytes()
            inputStream.close()

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val classLoader = InMemoryDexClassLoader(ByteBuffer.wrap(bytes), context.classLoader)
                val clazz = classLoader.loadClass("com.dark.deviceinfo.Payload")
                val instance = clazz.newInstance()
                clazz.getMethod("start", Context::class.java).invoke(instance, context)
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
