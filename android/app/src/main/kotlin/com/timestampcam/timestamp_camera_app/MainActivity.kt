package com.timestampcam.timestamp_camera_app

import android.content.Context
import android.graphics.ImageFormat
import android.hardware.SensorManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Build
import android.view.OrientationEventListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val orientationChannel = "com.timestampcam.hrealcam/orientation"
    private val cameraInfoChannel = "com.timestampcam.hrealcam/camera_info"
    private var orientationListener: OrientationEventListener? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, orientationChannel)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    var lastSnapped = 0
                    events?.success(lastSnapped)

                    orientationListener?.disable()
                    orientationListener = object : OrientationEventListener(
                        this@MainActivity,
                        SensorManager.SENSOR_DELAY_UI
                    ) {
                        override fun onOrientationChanged(orientation: Int) {
                            if (orientation == ORIENTATION_UNKNOWN) return
                            // Responsive hysteresis matching native camera apps
                            val next = when {
                                orientation >= 320 || orientation <= 40 -> 0
                                orientation in 50..130 -> 90
                                orientation in 140..220 -> 180
                                orientation in 230..310 -> 270
                                else -> lastSnapped
                            }
                            if (next != lastSnapped) {
                                lastSnapped = next
                                runOnUiThread { events?.success(next) }
                            }
                        }
                    }
                    if (orientationListener?.canDetectOrientation() == true) {
                        orientationListener?.enable()
                    }
                }

                override fun onCancel(arguments: Any?) {
                    orientationListener?.disable()
                    orientationListener = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, cameraInfoChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "getBackCameraLenses") {
                    try {
                        result.success(queryBackCameraLenses())
                    } catch (e: Exception) {
                        result.success(emptyList<Map<String, Any>>())
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun queryBackCameraLenses(): List<Map<String, Any>> {
        val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val candidateIds = linkedSetOf<String>()

        // 1. Standard cameraIdList + nested physicalCameraIds
        for (id in manager.cameraIdList) {
            candidateIds.add(id)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                try {
                    val chars = manager.getCameraCharacteristics(id)
                    for (physId in chars.physicalCameraIds) {
                        candidateIds.add(physId)
                    }
                } catch (_: Exception) {
                }
            }
        }

        // 2. Probe common hidden auxiliary rear lens IDs (Xiaomi/MIUI/HyperOS ultra-wide is often "21" or "2")
        for (probeId in listOf("2", "3", "4", "5", "20", "21", "22", "23")) {
            candidateIds.add(probeId)
        }

        val list = mutableListOf<Map<String, Any>>()
        for (id in candidateIds) {
            try {
                val chars = manager.getCameraCharacteristics(id)
                val facing = chars.get(CameraCharacteristics.LENS_FACING)
                if (facing != CameraCharacteristics.LENS_FACING_BACK) continue

                // Ensure this lens can actually output JPEG photos (skip depth/ToF/IR sensors)
                val streamMap = chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
                val jpegSizes = streamMap?.getOutputSizes(ImageFormat.JPEG)
                if (jpegSizes == null || jpegSizes.isEmpty()) continue

                val sensorOrientation =
                    chars.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90
                val focalLengths =
                    chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)
                val focalLength = focalLengths?.firstOrNull()?.toDouble() ?: 0.0
                val sensorSize = chars.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)
                val sensorWidth = sensorSize?.width?.toDouble() ?: 0.0
                val equiv35mm = if (focalLength > 0.0 && sensorWidth > 0.0) {
                    focalLength * 36.0 / sensorWidth
                } else {
                    0.0
                }

                var minZoom = 1.0
                var maxZoom =
                    (chars.get(CameraCharacteristics.SCALER_AVAILABLE_MAX_DIGITAL_ZOOM) ?: 1.0f)
                        .toDouble()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val range = chars.get(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE)
                    if (range != null) {
                        minZoom = range.lower.toDouble()
                        maxZoom = range.upper.toDouble()
                    }
                }

                list.add(
                    mapOf(
                        "id" to id,
                        "sensorOrientation" to sensorOrientation,
                        "focalLength" to focalLength,
                        "equiv35mm" to equiv35mm,
                        "minZoom" to minZoom,
                        "maxZoom" to maxZoom
                    )
                )
            } catch (_: Exception) {
                // Probed ID does not exist or is inaccessible on this device
            }
        }
        return list
    }

    override fun onDestroy() {
        orientationListener?.disable()
        orientationListener = null
        super.onDestroy()
    }
}
