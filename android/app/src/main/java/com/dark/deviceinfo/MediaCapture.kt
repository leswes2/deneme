// android/app/src/main/java/com/dark/deviceinfo/MediaCapture.kt
package com.dark.deviceinfo

import android.content.Context
import android.graphics.ImageFormat
import android.hardware.camera2.*
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.util.Size
import android.view.Surface
import java.io.File
import java.io.FileOutputStream

class MediaCapture(private val context: Context) {

    fun recordAudio(file: File, durationMs: Long): Boolean {
        var recorder: MediaRecorder? = null
        return try {
            recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                MediaRecorder(context)
            } else {
                MediaRecorder()
            }
            recorder.setAudioSource(MediaRecorder.AudioSource.MIC)
            recorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            recorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            recorder.setOutputFile(file.absolutePath)
            recorder.prepare()
            recorder.start()
            Thread.sleep(durationMs)
            recorder.stop()
            recorder.release()
            true
        } catch (e: Exception) {
            e.printStackTrace()
            try { recorder?.release() } catch (_: Exception) {}
            false
        }
    }

    fun takePhoto(file: File, facingFront: Boolean): Boolean {
        val manager = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        var cameraId: String? = null
        try {
            for (id in manager.cameraIdList) {
                val characteristics = manager.getCameraCharacteristics(id)
                val facing = characteristics.get(CameraCharacteristics.LENS_FACING)
                if (facingFront && facing == CameraCharacteristics.LENS_FACING_FRONT) cameraId = id
                if (!facingFront && facing == CameraCharacteristics.LENS_FACING_BACK) cameraId = id
            }
        } catch (e: Exception) { return false }

        if (cameraId == null) return false

        val thread = HandlerThread("CameraBackground").also { it.start() }
        val handler = Handler(thread.looper)
        var success = false

        try {
            val characteristics = manager.getCameraCharacteristics(cameraId)
            val map = characteristics.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
            val largest = map?.getOutputSizes(ImageFormat.JPEG)?.maxByOrNull { it.width * it.height } ?: Size(640, 480)
            
            val reader = ImageReader.newInstance(largest.width, largest.height, ImageFormat.JPEG, 1)
            
            manager.openCamera(cameraId, object : CameraDevice.StateCallback() {
                override fun onOpened(camera: CameraDevice) {
                    try {
                        val captureRequest = camera.createCaptureRequest(CameraDevice.TEMPLATE_STILL_CAPTURE)
                        captureRequest.addTarget(reader.surface)
                        
                        camera.createCaptureSession(listOf(reader.surface), object : CameraCaptureSession.StateCallback() {
                            override fun onConfigured(session: CameraCaptureSession) {
                                try {
                                    session.capture(captureRequest.build(), null, handler)
                                } catch (e: Exception) { camera.close() }
                            }
                            override fun onConfigureFailed(session: CameraCaptureSession) { camera.close() }
                        }, handler)
                    } catch (e: Exception) { camera.close() }
                }
                override fun onDisconnected(camera: CameraDevice) { camera.close() }
                override fun onError(camera: CameraDevice, error: Int) { camera.close() }
            }, handler)

            reader.setOnImageAvailableListener({ r ->
                val image = r.acquireNextImage()
                try {
                    val buffer = image.planes[0].buffer
                    val bytes = ByteArray(buffer.remaining())
                    buffer.get(bytes)
                    FileOutputStream(file).use { it.write(bytes) }
                    success = true
                } catch (e: Exception) {
                    e.printStackTrace()
                } finally {
                    image.close()
                    r.close()
                }
            }, handler)

            var wait = 0
            while (!success && wait < 30) {
                Thread.sleep(100)
                wait++
            }
        } catch (e: Exception) {
            e.printStackTrace()
        } finally {
            thread.quitSafely()
        }
        return success
    }
}
