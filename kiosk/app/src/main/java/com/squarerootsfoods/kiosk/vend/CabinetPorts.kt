package com.squarerootsfoods.kiosk.vend

import java.io.File

data class PortChoice(val path: String, val present: Boolean)

object CabinetPorts {
    val prefixes = listOf("ttyS", "ttyUSB", "ttyACM", "ttyAMA")
    const val pinned = "/dev/ttyS1"
    val candidates = listOf(
        "/dev/ttyS1",
        "/dev/ttyS2",
        "/dev/ttyS3",
        "/dev/ttyS4",
        "/dev/ttyUSB0",
        "/dev/ttyAMA0",
    )

    fun survey(
        names: List<String>? = null,
        exists: (String) -> Boolean = { path -> File(path).exists() },
    ): List<PortChoice> {
        val listed = (names ?: File("/dev").list()?.toList().orEmpty())
            .filter { name -> prefixes.any { prefix -> name.startsWith(prefix) } }
            .map { name -> "/dev/$name" }
        val present = (listed + candidates.filter(exists)).distinct().sorted()
        val presentSet = present.toSet()
        return (listOf(pinned) + present).distinct().map { path -> PortChoice(path, path in presentSet) }
    }
}
