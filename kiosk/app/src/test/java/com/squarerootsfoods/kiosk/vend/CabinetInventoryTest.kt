package com.squarerootsfoods.kiosk.vend

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CabinetInventoryTest {
    @Test
    fun readingKeepsDoorLinkUsbAndSwitchState() {
        val inventory = assembleInventory(
            ports = listOf(PortChoice("/dev/ttyS1", true)),
            usb = listOf(UsbChoice("1-1", "1a86", "7523", "USB Serial", "QinHeng")),
            links = listOf(LinkChoice("ethernet", true, "eth0")),
            switches = mapOf("door" to "1\n", "lock" to "0"),
            door = DoorSample(closed = true, locked = false),
        )
        assertTrue(inventory.ready)
        assertEquals(true, inventory.ports.single().present)
        assertEquals("USB Serial", inventory.usb.single().product)
        assertEquals("eth0", inventory.links.single().name)
        assertEquals(true, inventory.doorClosed)
        assertEquals(false, inventory.doorLocked)
        assertEquals("1", inventory.switches.first().state)
    }
}
