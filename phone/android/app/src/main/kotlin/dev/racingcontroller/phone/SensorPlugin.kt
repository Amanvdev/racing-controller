package dev.racingcontroller.phone

import android.app.Activity
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.net.wifi.WifiManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Streams the world "up" direction in device coordinates (third row of the
 * rotation matrix from TYPE_GAME_ROTATION_VECTOR) plus the display rotation,
 * and holds a low-latency Wi-Fi lock while driving.
 */
class SensorPlugin(private val activity: Activity, messenger: BinaryMessenger) :
    EventChannel.StreamHandler, SensorEventListener {

    private val sensorManager =
        activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var sink: EventChannel.EventSink? = null
    private var wifiLock: WifiManager.WifiLock? = null
    private val matrix = FloatArray(9)

    init {
        EventChannel(messenger, "racing/up_vector").setStreamHandler(this)
        MethodChannel(messenger, "racing/driving").setMethodCallHandler { call, result ->
            if (call.method == "set") {
                setDriving(call.arguments as Boolean)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        val sensor = sensorManager.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)
        if (sensor == null) {
            events?.error("NO_SENSOR", "Game rotation vector sensor missing", null)
            return
        }
        sensorManager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_FASTEST)
    }

    override fun onCancel(arguments: Any?) {
        sensorManager.unregisterListener(this)
        sink = null
    }

    override fun onSensorChanged(event: SensorEvent) {
        SensorManager.getRotationMatrixFromVector(matrix, event.values)
        @Suppress("DEPRECATION")
        val rotation = activity.windowManager.defaultDisplay.rotation
        sink?.success(
            listOf(
                matrix[6].toDouble(), matrix[7].toDouble(), matrix[8].toDouble(),
                rotation.toDouble()
            )
        )
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun setDriving(on: Boolean) {
        activity.runOnUiThread {
            val flag = android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            if (on) activity.window.addFlags(flag) else activity.window.clearFlags(flag)
        }
        if (on) {
            if (wifiLock?.isHeld == true) return
            val wm = activity.applicationContext
                .getSystemService(Context.WIFI_SERVICE) as WifiManager
            val mode = if (Build.VERSION.SDK_INT >= 29) {
                WifiManager.WIFI_MODE_FULL_LOW_LATENCY
            } else {
                @Suppress("DEPRECATION")
                WifiManager.WIFI_MODE_FULL_HIGH_PERF
            }
            wifiLock = wm.createWifiLock(mode, "racing-controller").also {
                it.setReferenceCounted(false)
                it.acquire()
            }
        } else {
            wifiLock?.takeIf { it.isHeld }?.release()
            wifiLock = null
        }
    }

    fun dispose() {
        onCancel(null)
        setDriving(false)
    }
}
