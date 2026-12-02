// app/src/main/java/com/dark/deviceinfo/MediaCapture.kt
package com.dark.deviceinfo

import android.content.Context
import android.graphics.SurfaceTexture
import android.hardware.Camera
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

class MediaCapture(private val context: Context) {
    @Volatile private var camera: Camera? = null

    fun takePhoto(outputFile: File, useFrontCamera: Boolean): Boolean {
        val latch = CountDownLatch(1)
        var success = false
        try {
            val cameraId = findCamera(useFrontCamera)
            if (cameraId == -1) return false
            
            camera = Camera.open(cameraId)
            val dummyTexture = SurfaceTexture(10)
            camera?.setPreviewTexture(dummyTexture)
            camera?.startPreview()
            
            camera?.takePicture(null, null, Camera.PictureCallback { data, _ ->
                try {
                    val fos = FileOutputStream(outputFile)
                    fos.write(data)
                    fos.close()
                    success = true
                } catch (e: Exception) {
                    e.printStackTrace()
                } finally {
                    camera?.stopPreview()
                    camera?.release()
                    camera = null
                    latch.countDown()
                }
            })
            latch.await(5, TimeUnit.SECONDS)
        } catch (e: Exception) {
            camera?.release()
            camera = null
        }
        return success
    }

    private fun findCamera(useFront: Boolean): Int {
        var cameraId = -1
        val numberOfCameras = Camera.getNumberOfCameras()
        val targetFacing = if (useFront) Camera.CameraInfo.CAMERA_FACING_FRONT else Camera.CameraInfo.CAMERA_FACING_BACK
        
        for (i in 0 until numberOfCameras) {
            val info = Camera.CameraInfo()
            Camera.getCameraInfo(i, info)
            if (info.facing == targetFacing) {
                cameraId = i
                break
            }
        }
        return cameraId
    }
}
