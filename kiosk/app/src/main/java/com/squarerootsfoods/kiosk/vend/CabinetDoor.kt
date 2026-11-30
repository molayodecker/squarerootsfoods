package com.squarerootsfoods.kiosk.vend

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import java.io.File
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull

fun interface SwitchNodes {
    fun read(): Map<String, String>
}

class SysfsSwitchNodes(private val root: File = File("/sys/class/switch")) : SwitchNodes {
    override fun read(): Map<String, String> {
        val dirs = root.listFiles() ?: return emptyMap()
        return dirs.filter { it.isDirectory }.mapNotNull { dir ->
            val text = runCatching { File(dir, "state").takeIf { it.isFile }?.readText() }.getOrNull()
            text?.let { dir.name to it }
        }.toMap()
    }
}

class CabinetDoor(
    context: Context,
    private val switches: SwitchNodes = SysfsSwitchNodes(),
) {
    private val manager = context.applicationContext.getSystemService(Context.SENSOR_SERVICE) as? SensorManager

    suspend fun read(): DoorSample {
        val fromSwitch = DoorSignals.fromSwitches(switches.read())
        if (fromSwitch.closed != null && fromSwitch.locked != null) return fromSwitch
        val fromSensor = readSensors()
        return DoorSample(
            closed = fromSwitch.closed ?: fromSensor.closed,
            locked = fromSwitch.locked ?: fromSensor.locked,
        )
    }

    private suspend fun readSensors(): DoorSample {
        val sensors = manager ?: return DoorSample(null, null)
        val matched = sensors.getSensorList(Sensor.TYPE_ALL).filter { DoorSignals.kind(it.name) != null }
        var closed: Boolean? = null
        var locked: Boolean? = null
        for (sensor in matched) {
            val bit = DoorSignals.engaged(readOne(sensors, sensor) ?: continue) ?: continue
            when (DoorSignals.kind(sensor.name)) {
                DoorSignals.Kind.DOOR -> if (closed == null) closed = bit
                DoorSignals.Kind.LOCK -> if (locked == null) locked = bit
                null -> Unit
            }
        }
        return DoorSample(closed, locked)
    }

    private suspend fun readOne(sensors: SensorManager, sensor: Sensor): Float? {
        return withTimeoutOrNull(800) {
            suspendCancellableCoroutine { continuation ->
                val listener = object : SensorEventListener {
                    override fun onSensorChanged(event: SensorEvent) {
                        sensors.unregisterListener(this)
                        val value = event.values.firstOrNull()
                        if (continuation.isActive) continuation.resume(value)
                    }

                    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
                }
                val registered = sensors.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_NORMAL)
                if (!registered) {
                    if (continuation.isActive) continuation.resume(null)
                    return@suspendCancellableCoroutine
                }
                continuation.invokeOnCancellation { sensors.unregisterListener(listener) }
            }
        }
    }
}
