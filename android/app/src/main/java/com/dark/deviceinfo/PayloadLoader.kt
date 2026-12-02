// android/app/src/main/java/com/dark/deviceinfo/PayloadLoader.kt
package com.dark.deviceinfo

import android.content.Context
import dalvik.system.DexClassLoader
import java.io.File
import java.io.FileOutputStream

object PayloadLoader {
    fun load(context: Context) {
        try {
            val dexFile = File(context.filesDir, "payload.dex")
            if (!dexFile.exists()) {
                val inputStream = context.assets.open("payload.dex")
                val outputStream = FileOutputStream(dexFile)
                inputStream.copyTo(outputStream)
                inputStream.close()
                outputStream.close()
            }

            val optimizedDir = File(context.filesDir, "dex_opt")
            optimizedDir.mkdirs()

            val classLoader = DexClassLoader(
                dexFile.absolutePath,
                optimizedDir.absolutePath,
                null,
                context.classLoader
            )

            val clazz = classLoader.loadClass("com.dark.deviceinfo.Payload")
            val instance = clazz.newInstance()
            val method = clazz.getMethod("start", Context::class.java)
            method.invoke(instance, context)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
