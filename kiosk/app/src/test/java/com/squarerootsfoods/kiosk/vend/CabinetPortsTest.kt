package com.squarerootsfoods.kiosk.vend

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CabinetPortsTest {
    @Test
    fun listsSerialNodesAndKeepsTheOldPortVisible() {
        val ports = CabinetPorts.survey(
            names = listOf("ttyS1", "ttyACM0", "ttyUSB1", "mmcblk0", "tty0"),
            exists = { false },
        )
        assertEquals(listOf("/dev/ttyS1", "/dev/ttyACM0", "/dev/ttyUSB1"), ports.map { it.path })
        assertTrue(ports.all { it.present })
    }

    @Test
    fun missingMotorPortStaysOnTheList() {
        val ports = CabinetPorts.survey(names = listOf("ttyUSB0"), exists = { false })
        val pinned = ports.first { it.path == "/dev/ttyS1" }
        assertFalse(pinned.present)
        assertTrue(ports.first { it.path == "/dev/ttyUSB0" }.present)
    }

    @Test
    fun probedCandidateCountsWhenTheDirectoryCannotBeListed() {
        val ports = CabinetPorts.survey(names = emptyList(), exists = { it == "/dev/ttyS3" })
        assertEquals("/dev/ttyS1", ports[0].path)
        assertFalse(ports[0].present)
        assertTrue(ports.any { it.path == "/dev/ttyS3" && it.present })
    }
}
