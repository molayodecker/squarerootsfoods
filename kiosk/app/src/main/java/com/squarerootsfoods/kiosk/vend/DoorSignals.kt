package com.squarerootsfoods.kiosk.vend

data class DoorSample(
    val closed: Boolean?,
    val locked: Boolean?,
)

/**
 * Names and values from the cabinet board's door and lock switches.
 * A reported 1 means the switch is made: the door is shut, or the bolt is thrown.
 */
object DoorSignals {
    enum class Kind { DOOR, LOCK }

    fun kind(name: String): Kind? {
        val tokens = name.lowercase().split(Regex("[^a-z0-9]+")).filter { it.isNotEmpty() }
        val lock = tokens.any { it == "lock" || it == "bolt" || it == "latch" }
        val door = tokens.any { it == "door" || it == "hall" || it == "lid" || it == "cover" }
        return when {
            lock && door -> null
            lock -> Kind.LOCK
            door -> Kind.DOOR
            else -> null
        }
    }

    fun engaged(raw: String): Boolean? = when (raw.trim().lowercase()) {
        "1", "closed", "locked", "true" -> true
        "0", "open", "unlocked", "false" -> false
        else -> null
    }

    fun engaged(value: Float): Boolean? = when {
        value in -0.05f..0.05f -> false
        value in 0.95f..1.05f -> true
        else -> null
    }

    fun fromSwitches(states: Map<String, String>): DoorSample {
        val ranked = states.mapNotNull { (name, raw) ->
            val kind = kind(name) ?: return@mapNotNull null
            val bit = engaged(raw) ?: return@mapNotNull null
            Triple(kind, rank(kind, name), bit)
        }
        return DoorSample(
            closed = ranked.filter { it.first == Kind.DOOR }.minByOrNull { it.second }?.third,
            locked = ranked.filter { it.first == Kind.LOCK }.minByOrNull { it.second }?.third,
        )
    }

    private fun rank(kind: Kind, name: String): Int {
        val tokens = name.lowercase().split(Regex("[^a-z0-9]+"))
        val order = if (kind == Kind.DOOR) listOf("door", "hall", "lid", "cover") else listOf("lock", "bolt", "latch")
        return order.indexOfFirst { it in tokens }.let { if (it < 0) order.size else it }
    }
}
