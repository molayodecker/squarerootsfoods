package com.squarerootsfoods.kiosk.vend

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DoorSignalsTest {
    @Test
    fun switchStateOneMeansClosedAndLocked() {
        val sample = DoorSignals.fromSwitches(mapOf("door" to "1\n", "lock" to "1\n"))
        assertEquals(true, sample.closed)
        assertEquals(true, sample.locked)
    }

    @Test
    fun switchStateZeroMeansOpenAndUnlocked() {
        val sample = DoorSignals.fromSwitches(mapOf("hall" to "0", "bolt" to "0"))
        assertEquals(false, sample.closed)
        assertEquals(false, sample.locked)
    }

    @Test
    fun doorSwitchWinsOverHall() {
        val sample = DoorSignals.fromSwitches(mapOf("hall" to "0", "door" to "1"))
        assertEquals(true, sample.closed)
    }

    @Test
    fun unrelatedAndMixedNamesAreIgnored() {
        assertNull(DoorSignals.kind("clock"))
        assertNull(DoorSignals.kind("block"))
        assertNull(DoorSignals.kind("door_lock"))
        val sample = DoorSignals.fromSwitches(mapOf("clock" to "1", "door_lock" to "0", "usb" to "1"))
        assertNull(sample.closed)
        assertNull(sample.locked)
    }

    @Test
    fun sensorValuesOnlyCountWhenTheyAreZeroOrOne() {
        assertEquals(false, DoorSignals.engaged(0f))
        assertEquals(true, DoorSignals.engaged(1f))
        assertNull(DoorSignals.engaged(42.5f))
    }
}
