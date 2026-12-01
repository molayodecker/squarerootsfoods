package com.squarerootsfoods.kiosk.vend

import android.content.Context
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import org.json.JSONArray
import org.json.JSONObject

data class UsbChoice(
    val name: String,
    val vendorId: String,
    val productId: String,
    val product: String,
    val manufacturer: String,
)

data class LinkChoice(
    val transport: String,
    val up: Boolean,
    val name: String,
)

data class SwitchReading(
    val name: String,
    val state: String,
)

data class CabinetInventory(
    val ports: List<PortChoice> = emptyList(),
    val usb: List<UsbChoice> = emptyList(),
    val links: List<LinkChoice> = emptyList(),
    val doorClosed: Boolean? = null,
    val doorLocked: Boolean? = null,
    val switches: List<SwitchReading> = emptyList(),
    val ready: Boolean = false,
) {
    fun toJson(): JSONObject {
        val portsJson = JSONArray()
        ports.forEach { port ->
            portsJson.put(JSONObject().put("path", port.path).put("present", port.present))
        }
        val usbJson = JSONArray()
        usb.forEach { device ->
            usbJson.put(
                JSONObject()
                    .put("name", device.name)
                    .put("vendor_id", device.vendorId)
                    .put("product_id", device.productId)
                    .put("product", device.product)
                    .put("manufacturer", device.manufacturer),
            )
        }
        val linksJson = JSONArray()
        links.forEach { link ->
            linksJson.put(
                JSONObject()
                    .put("transport", link.transport)
                    .put("up", link.up)
                    .put("name", link.name),
            )
        }
        val switchesJson = JSONArray()
        switches.forEach { reading ->
            switchesJson.put(JSONObject().put("name", reading.name).put("state", reading.state))
        }
        return JSONObject()
            .put("ports", portsJson)
            .put("usb", usbJson)
            .put("links", linksJson)
            .put("door_closed", doorClosed ?: JSONObject.NULL)
            .put("door_locked", doorLocked ?: JSONObject.NULL)
            .put("switches", switchesJson)
    }
}

fun assembleInventory(
    ports: List<PortChoice>,
    usb: List<UsbChoice>,
    links: List<LinkChoice>,
    switches: Map<String, String>,
    door: DoorSample,
): CabinetInventory {
    val switchReadings = switches.entries
        .map { (name, state) -> SwitchReading(name.trim().take(40), state.trim().lineSequence().first().take(16)) }
        .filter { it.name.isNotEmpty() }
        .sortedBy { it.name }
        .take(40)
    return CabinetInventory(
        ports = ports.take(64),
        usb = usb.take(32),
        links = links.take(8),
        doorClosed = door.closed,
        doorLocked = door.locked,
        switches = switchReadings,
        ready = true,
    )
}

class CabinetHardware(
    private val context: Context,
    private val door: CabinetDoor,
    private val switches: SwitchNodes = SysfsSwitchNodes(),
) {
    suspend fun read(): CabinetInventory {
        val sample = runCatching { door.read() }.getOrDefault(DoorSample(null, null))
        val nodes = runCatching { switches.read() }.getOrDefault(emptyMap())
        return assembleInventory(
            ports = CabinetPorts.survey(),
            usb = runCatching { usbDevices(context) }.getOrDefault(emptyList()),
            links = runCatching { networkLinks(context) }.getOrDefault(emptyList()),
            switches = nodes,
            door = sample,
        )
    }
}

internal fun usbDevices(context: Context): List<UsbChoice> {
    val manager = context.applicationContext.getSystemService(Context.USB_SERVICE) as? UsbManager ?: return emptyList()
    return manager.deviceList.values.map { device -> device.toChoice() }
}

@Suppress("DEPRECATION")
internal fun networkLinks(context: Context): List<LinkChoice> {
    val manager = context.applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        ?: return emptyList()
    return manager.allNetworks.mapNotNull { network ->
        val caps = manager.getNetworkCapabilities(network) ?: return@mapNotNull null
        val transport = when {
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
            else -> null
        } ?: return@mapNotNull null
        LinkChoice(
            transport = transport,
            up = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET),
            name = manager.getLinkProperties(network)?.interfaceName.orEmpty(),
        )
    }
}

private fun UsbDevice.toChoice(): UsbChoice {
    val product = runCatching { productName }.getOrNull().orEmpty()
    val manufacturer = runCatching { manufacturerName }.getOrNull().orEmpty()
    return UsbChoice(
        name = deviceName,
        vendorId = "%04x".format(vendorId),
        productId = "%04x".format(productId),
        product = product,
        manufacturer = manufacturer,
    )
}
