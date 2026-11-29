package com.remotecoder.remote_coder

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppQosSettings
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class HidBridgePlugin(
    private val appContext: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        private const val PREF_NAME = "remote_coder_native"
        private const val KEY_SPOOFED_NAME = "spoofed_name"
        private const val CONNECT_TIMEOUT_MS = 12_000L
    }

    private val methodChannel = MethodChannel(messenger, "remote_coder/hid")
    private val eventChannel = EventChannel(messenger, "remote_coder/hid_events")
    private val mainHandler = Handler(Looper.getMainLooper())
    private val hidExecutor = Executors.newSingleThreadExecutor()
    private val prefs = appContext.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)

    private val btManager = appContext.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
    private val btAdapter: BluetoothAdapter? = btManager.adapter
    private var currentActivity: Activity? = null

    private var eventSink: EventChannel.EventSink? = null
    private var hidDevice: BluetoothHidDevice? = null
    private var isRegistered = false
    private var isConnecting = false
    private var connectedDevice: BluetoothDevice? = null
    private var pendingConnectAddress: String? = null
    private var currentSpoofedName: String =
        (prefs.getString(KEY_SPOOFED_NAME, "Koder") ?: "Koder").ifBlank { "Koder" }
    private var capsLockOn = false
    private var receiverRegistered = false

    private val connectTimeoutRunnable = Runnable {
        if (isConnecting) {
            isConnecting = false
            pendingConnectAddress = null
            reconcileConnectionState()
            emitStatus()
        }
    }

    private val btStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                BluetoothAdapter.ACTION_STATE_CHANGED -> {
                    val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)
                    if (state == BluetoothAdapter.STATE_OFF) {
                        connectedDevice = null
                        isRegistered = false
                        isConnecting = false
                        pendingConnectAddress = null
                        capsLockOn = false
                        mainHandler.removeCallbacks(connectTimeoutRunnable)
                    }
                    emitStatus()
                }
                BluetoothDevice.ACTION_ACL_DISCONNECTED -> {
                    @Suppress("DEPRECATION")
                    val dev = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                    } else {
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                    }
                    if (dev != null && dev.address == connectedDevice?.address) {
                        connectedDevice = null
                        isConnecting = false
                        capsLockOn = false
                        mainHandler.removeCallbacks(connectTimeoutRunnable)
                        emitStatus()
                    }
                }
                BluetoothDevice.ACTION_BOND_STATE_CHANGED -> {
                    @Suppress("DEPRECATION")
                    val dev = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                    } else {
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                    }
                    val bondState = intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, BluetoothDevice.ERROR)
                    if (bondState == BluetoothDevice.BOND_NONE && dev != null && dev.address == connectedDevice?.address) {
                        connectedDevice = null
                        isConnecting = false
                        capsLockOn = false
                        mainHandler.removeCallbacks(connectTimeoutRunnable)
                    }
                    if (bondState == BluetoothDevice.BOND_BONDED || bondState == BluetoothDevice.BOND_NONE) {
                        emitStatus()
                    }
                }
            }
        }
    }

    private val hidCallback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) {
            isRegistered = registered
            if (!registered) {
                connectedDevice = null
                isConnecting = false
                capsLockOn = false
                mainHandler.removeCallbacks(connectTimeoutRunnable)
            } else {
                reconcileConnectionState()
                val queued = pendingConnectAddress
                if (queued != null && connectedDevice == null) {
                    pendingConnectAddress = null
                    mainHandler.postDelayed({ connectToAddressInternal(queued) }, 250L)
                }
            }
            emitStatus()
        }

        override fun onConnectionStateChanged(device: BluetoothDevice?, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    connectedDevice = device
                    isConnecting = false
                    pendingConnectAddress = null
                    mainHandler.removeCallbacks(connectTimeoutRunnable)
                }
                BluetoothProfile.STATE_CONNECTING -> {
                    isConnecting = true
                }
                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (connectedDevice?.address == device?.address) {
                        connectedDevice = null
                    }
                    isConnecting = false
                    capsLockOn = false
                    mainHandler.removeCallbacks(connectTimeoutRunnable)
                }
            }
            emitStatus()
        }

        @SuppressLint("MissingPermission")
        override fun onGetReport(device: BluetoothDevice?, type: Byte, id: Byte, bufferSize: Int) {
            if (!hasBtPermissions()) return
            hidDevice?.replyReport(device, type, id, ByteArray(8))
        }

        @SuppressLint("MissingPermission")
        override fun onSetReport(device: BluetoothDevice?, type: Byte, id: Byte, data: ByteArray?) {
            if (data != null && data.isNotEmpty()) {
                capsLockOn = (data[0].toInt() and 0x02) != 0
                emitStatus()
            }
            if (hasBtPermissions()) {
                hidDevice?.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS)
            }
        }

        override fun onInterruptData(device: BluetoothDevice?, reportId: Byte, data: ByteArray?) {
            if (data != null && data.isNotEmpty()) {
                capsLockOn = (data[0].toInt() and 0x02) != 0
                emitStatus()
            }
        }
    }

    private val profileListener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile?) {
            if (profile == BluetoothProfile.HID_DEVICE && proxy is BluetoothHidDevice) {
                hidDevice = proxy
                registerHidApp()
            }
        }

        override fun onServiceDisconnected(profile: Int) {
            if (profile == BluetoothProfile.HID_DEVICE) {
                hidDevice = null
                isRegistered = false
                connectedDevice = null
                isConnecting = false
                pendingConnectAddress = null
                capsLockOn = false
                mainHandler.removeCallbacks(connectTimeoutRunnable)
                emitStatus()
            }
        }
    }

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
        val filter = IntentFilter().apply {
            addAction(BluetoothAdapter.ACTION_STATE_CHANGED)
            addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED)
            addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
        }
        appContext.registerReceiver(btStateReceiver, filter)
        receiverRegistered = true
    }

    fun attachActivity(activity: Activity) {
        currentActivity = activity
        if (hidDevice == null || !isRegistered) {
            ensureProxyAndRegister()
        } else {
            emitStatus()
        }
    }

    fun detachActivity(activity: Activity) {
        if (currentActivity === activity) {
            currentActivity = null
        }
    }

    /** Cleanly disconnects and unregisters HID when the user closes an idle app. */
    fun releaseWhenIdle() {
        mainHandler.removeCallbacks(connectTimeoutRunnable)
        pendingConnectAddress = null
        isConnecting = false
        disconnectCurrent()
        unregisterHidApp()
        val dev = hidDevice
        if (dev != null) {
            btAdapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, dev)
            hidDevice = null
        }
        connectedDevice = null
        capsLockOn = false
        emitStatus()
    }

    fun dispose() {
        mainHandler.removeCallbacks(connectTimeoutRunnable)
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        if (receiverRegistered) {
            appContext.unregisterReceiver(btStateReceiver)
            receiverRegistered = false
        }
        releaseWhenIdle()
        hidExecutor.shutdownNow()
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        emitStatus()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getStatus" -> result.success(buildStatusMap())
            "requestPermissions" -> {
                requestNeededPermissions()
                result.success(null)
            }
            "requestNotificationPermission" -> {
                val act = currentActivity
                if (act != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !hasNotificationPermission()) {
                    ActivityCompat.requestPermissions(
                        act,
                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                        9002,
                    )
                }
                result.success(null)
            }
            "requestEnableBluetooth" -> {
                if (hasBtPermissions()) {
                    startActivitySafe(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE))
                }
                result.success(null)
            }
            "requestDiscoverable" -> {
                val secs = call.argument<Int>("seconds") ?: 120
                if (hasBtPermissions()) {
                    val intent = Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE)
                        .putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, secs)
                    startActivitySafe(intent)
                }
                result.success(null)
            }
            "openAppSettings" -> {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", appContext.packageName, null)
                }
                startActivitySafe(intent)
                result.success(null)
            }
            "openBluetoothSettings" -> {
                startActivitySafe(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                result.success(null)
            }
            "requestBatteryOptimizationExemption" -> {
                requestBatteryExemption()
                result.success(null)
            }
            "registerHid" -> {
                val name = (call.argument<String>("spoofedName") ?: currentSpoofedName)
                    .trim()
                    .ifEmpty { "Koder" }
                saveSpoofedName(name)
                ensureProxyAndRegister()
                result.success(null)
            }
            "setSpoofedName" -> {
                val name = (call.argument<String>("name") ?: "Koder").trim().ifEmpty { "Koder" }
                val changed = name != currentSpoofedName
                saveSpoofedName(name)
                val adapterMismatch = applyAdapterName(name)
                if (hidDevice != null && (changed || adapterMismatch || !isRegistered)) {
                    unregisterHidApp()
                    registerHidApp()
                } else if (hidDevice == null) {
                    ensureProxyAndRegister()
                }
                emitStatus()
                result.success(null)
            }
            "getBondedDevices" -> result.success(listBondedDevices())
            "connect" -> {
                val addr = call.argument<String>("address")
                result.success(connectToAddress(addr))
            }
            "disconnect" -> {
                disconnectCurrent()
                result.success(null)
            }
            "unpair" -> {
                val addr = call.argument<String>("address")
                result.success(unpairDevice(addr))
            }
            "sendKeyTap" -> {
                val usage = call.argument<Int>("usage") ?: 0
                val modifiers = call.argument<Int>("modifiers") ?: 0
                val dwellMs = (call.argument<Int>("dwellMs") ?: 12).toLong()
                sendKeyTapAsync(usage, modifiers, dwellMs, result)
            }
            "sendKeyReport" -> {
                val usage = call.argument<Int>("usage") ?: 0
                val modifiers = call.argument<Int>("modifiers") ?: 0
                sendSingleReportAsync(usage, modifiers, result)
            }
            "startKeepAlive" -> {
                val intent = buildKeepAliveIntent(call)
                try {
                    ContextCompat.startForegroundService(appContext, intent)
                } catch (_: Exception) {
                    // Fallback silently if Android background FGS start limit blocks promotion.
                }
                result.success(null)
            }
            "updateKeepAlive" -> {
                val intent = buildKeepAliveIntent(call).apply {
                    action = HidKeepAliveService.ACTION_UPDATE
                }
                try {
                    appContext.startService(intent)
                } catch (_: Exception) {
                    // Ignore if keepalive service is not running yet.
                }
                result.success(null)
            }
            "stopKeepAlive" -> {
                appContext.stopService(Intent(appContext, HidKeepAliveService::class.java))
                result.success(null)
            }
            "playAlertSound" -> {
                try {
                    val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                    RingtoneManager.getRingtone(appContext, uri)?.play()
                } catch (_: Exception) {
                    // Ignore audio playback errors on muted/restricted devices.
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun startActivitySafe(intent: Intent) {
        val act = currentActivity
        if (act != null) {
            act.startActivity(intent)
        } else {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            appContext.startActivity(intent)
        }
    }

    private fun saveSpoofedName(name: String) {
        currentSpoofedName = name
        prefs.edit().putString(KEY_SPOOFED_NAME, name).apply()
    }

    private fun buildKeepAliveIntent(call: MethodCall): Intent {
        val title = call.argument<String>("title") ?: "Remote Coder active"
        val body = call.argument<String>("body") ?: "Bluetooth HID automation running"
        val progress = call.argument<Int>("progress") ?: -1
        val max = call.argument<Int>("max") ?: 0
        val indeterminate = call.argument<Boolean>("indeterminate") ?: false
        return Intent(appContext, HidKeepAliveService::class.java)
            .putExtra(HidKeepAliveService.EXTRA_TITLE, title)
            .putExtra(HidKeepAliveService.EXTRA_BODY, body)
            .putExtra(HidKeepAliveService.EXTRA_PROGRESS, progress)
            .putExtra(HidKeepAliveService.EXTRA_MAX, max)
            .putExtra(HidKeepAliveService.EXTRA_INDETERMINATE, indeterminate)
    }

    private fun hasBtPermissions(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return ContextCompat.checkSelfPermission(appContext, Manifest.permission.BLUETOOTH_CONNECT) ==
            PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(appContext, Manifest.permission.BLUETOOTH_ADVERTISE) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(appContext, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun isBatteryOptimizationExempt(): Boolean {
        val pm = appContext.getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(appContext.packageName)
    }

    private fun requestNeededPermissions() {
        val act = currentActivity ?: return
        val perms = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            perms += Manifest.permission.BLUETOOTH_CONNECT
            perms += Manifest.permission.BLUETOOTH_SCAN
            perms += Manifest.permission.BLUETOOTH_ADVERTISE
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            perms += Manifest.permission.POST_NOTIFICATIONS
        }
        if (perms.isNotEmpty()) {
            ActivityCompat.requestPermissions(act, perms.toTypedArray(), 9001)
        }
    }

    @SuppressLint("BatteryLife")
    private fun requestBatteryExemption() {
        try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:${appContext.packageName}")
            }
            startActivitySafe(intent)
        } catch (_: Exception) {
            startActivitySafe(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    /** Returns true if the Bluetooth adapter name actually had to be updated. */
    @SuppressLint("MissingPermission")
    private fun applyAdapterName(name: String): Boolean {
        val adapter = btAdapter ?: return false
        if (!hasBtPermissions()) return false
        if (adapter.name == name) return false
        adapter.name = name
        return true
    }

    private fun ensureProxyAndRegister() {
        val adapter = btAdapter ?: return
        if (!adapter.isEnabled || !hasBtPermissions()) {
            emitStatus()
            return
        }
        if (hidDevice != null) {
            val adapterUpdated = applyAdapterName(currentSpoofedName)
            if (!isRegistered || adapterUpdated) {
                if (adapterUpdated && isRegistered) {
                    unregisterHidApp()
                }
                registerHidApp()
            } else {
                emitStatus()
            }
            return
        }
        adapter.getProfileProxy(appContext, profileListener, BluetoothProfile.HID_DEVICE)
    }

    @SuppressLint("MissingPermission")
    private fun registerHidApp() {
        val dev = hidDevice ?: return
        if (!hasBtPermissions()) return
        applyAdapterName(currentSpoofedName)
        val sdp = BluetoothHidDeviceAppSdpSettings(
            currentSpoofedName,
            "Wireless HID Keyboard",
            "Generic",
            BluetoothHidDevice.SUBCLASS1_COMBO,
            HidDescriptor.KEYBOARD_REPORT_DESCRIPTOR,
        )
        val qos = BluetoothHidDeviceAppQosSettings(
            BluetoothHidDeviceAppQosSettings.SERVICE_BEST_EFFORT,
            800,
            9,
            0,
            11250,
            BluetoothHidDeviceAppQosSettings.MAX,
        )
        dev.registerApp(sdp, null, qos, hidExecutor, hidCallback)
    }

    @SuppressLint("MissingPermission")
    private fun unregisterHidApp() {
        if (hasBtPermissions()) {
            hidDevice?.unregisterApp()
        }
        isRegistered = false
    }

    @SuppressLint("MissingPermission")
    private fun reconcileConnectionState() {
        val dev = hidDevice
        val btOn = btAdapter?.isEnabled == true
        if (dev == null || !btOn || !hasBtPermissions() || !isRegistered) {
            connectedDevice = null
            capsLockOn = false
            return
        }
        val current = connectedDevice
        if (current != null) {
            val state = try {
                dev.getConnectionState(current)
            } catch (_: Exception) {
                BluetoothProfile.STATE_DISCONNECTED
            }
            if (state != BluetoothProfile.STATE_CONNECTED) {
                connectedDevice = try {
                    dev.connectedDevices.firstOrNull()
                } catch (_: Exception) {
                    null
                }
                if (connectedDevice == null) {
                    capsLockOn = false
                }
            }
        } else {
            connectedDevice = try {
                dev.connectedDevices.firstOrNull()
            } catch (_: Exception) {
                null
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun listBondedDevices(): List<Map<String, Any?>> {
        val adapter = btAdapter ?: return emptyList()
        if (!hasBtPermissions()) return emptyList()
        return adapter.bondedDevices.map { d ->
            mapOf(
                "name" to (d.name ?: d.address),
                "address" to d.address,
                "majorClass" to (d.bluetoothClass?.majorDeviceClass ?: 0),
            )
        }.sortedBy { (it["name"] as String).lowercase() }
    }

    @SuppressLint("MissingPermission")
    private fun connectToAddress(address: String?): Boolean {
        val adapter = btAdapter ?: return false
        if (!hasBtPermissions() || !adapter.isEnabled || address.isNullOrBlank()) return false

        val adapterUpdated = applyAdapterName(currentSpoofedName)
        if (hidDevice == null || !isRegistered || adapterUpdated) {
            pendingConnectAddress = address
            isConnecting = true
            mainHandler.removeCallbacks(connectTimeoutRunnable)
            mainHandler.postDelayed(connectTimeoutRunnable, CONNECT_TIMEOUT_MS)
            emitStatus()
            if (adapterUpdated && isRegistered) {
                unregisterHidApp()
                registerHidApp()
            } else {
                ensureProxyAndRegister()
            }
            return true
        }

        return connectToAddressInternal(address)
    }

    @SuppressLint("MissingPermission")
    private fun connectToAddressInternal(address: String): Boolean {
        val dev = hidDevice ?: return false
        val adapter = btAdapter ?: return false
        if (!hasBtPermissions() || !adapter.isEnabled) return false
        val target = adapter.bondedDevices.firstOrNull { it.address == address }
        if (target == null) {
            isConnecting = false
            emitStatus()
            return false
        }
        isConnecting = true
        mainHandler.removeCallbacks(connectTimeoutRunnable)
        mainHandler.postDelayed(connectTimeoutRunnable, CONNECT_TIMEOUT_MS)
        emitStatus()
        val started = dev.connect(target)
        if (!started) {
            isConnecting = false
            mainHandler.removeCallbacks(connectTimeoutRunnable)
            reconcileConnectionState()
            emitStatus()
        }
        return started
    }

    @SuppressLint("MissingPermission")
    private fun disconnectCurrent() {
        pendingConnectAddress = null
        isConnecting = false
        mainHandler.removeCallbacks(connectTimeoutRunnable)
        val dev = hidDevice ?: return
        val target = connectedDevice ?: return
        if (hasBtPermissions()) {
            dev.disconnect(target)
        }
    }

    @SuppressLint("MissingPermission")
    private fun unpairDevice(address: String?): Boolean {
        val adapter = btAdapter ?: return false
        if (!hasBtPermissions() || address.isNullOrBlank()) return false
        val target = adapter.bondedDevices.firstOrNull { it.address == address } ?: return false
        if (connectedDevice?.address == address) {
            disconnectCurrent()
            connectedDevice = null
            capsLockOn = false
        }
        val ok = try {
            val method = target.javaClass.getMethod("removeBond")
            (method.invoke(target) as? Boolean) ?: false
        } catch (_: Exception) {
            false
        }
        emitStatus()
        return ok
    }

    @SuppressLint("MissingPermission")
    private fun sendKeyTapAsync(
        usage: Int,
        modifiers: Int,
        dwellMs: Long,
        result: MethodChannel.Result,
    ) {
        hidExecutor.execute {
            val dev = hidDevice
            val target = connectedDevice
            if (dev == null || target == null || !hasBtPermissions()) {
                mainHandler.post {
                    reconcileConnectionState()
                    emitStatus()
                    result.success(false)
                }
                return@execute
            }
            val down = byteArrayOf(modifiers.toByte(), 0, usage.toByte(), 0, 0, 0, 0, 0)
            val up = ByteArray(8)
            val okDown = dev.sendReport(target, 0, down)
            if (!okDown) {
                mainHandler.post {
                    reconcileConnectionState()
                    emitStatus()
                    result.success(false)
                }
                return@execute
            }
            if (dwellMs > 0) {
                try {
                    Thread.sleep(dwellMs)
                } catch (_: InterruptedException) {
                    // ignore
                }
            }
            val okUp = dev.sendReport(target, 0, up)
            if (!okUp) {
                mainHandler.post {
                    reconcileConnectionState()
                    emitStatus()
                }
            }
            mainHandler.post { result.success(okDown && okUp) }
        }
    }

    @SuppressLint("MissingPermission")
    private fun sendSingleReportAsync(
        usage: Int,
        modifiers: Int,
        result: MethodChannel.Result,
    ) {
        hidExecutor.execute {
            val dev = hidDevice
            val target = connectedDevice
            if (dev == null || target == null || !hasBtPermissions()) {
                mainHandler.post {
                    reconcileConnectionState()
                    emitStatus()
                    result.success(false)
                }
                return@execute
            }
            val report = if (usage == 0 && modifiers == 0) {
                ByteArray(8)
            } else {
                byteArrayOf(modifiers.toByte(), 0, usage.toByte(), 0, 0, 0, 0, 0)
            }
            val ok = dev.sendReport(target, 0, report)
            if (!ok) {
                mainHandler.post {
                    reconcileConnectionState()
                    emitStatus()
                }
            }
            mainHandler.post { result.success(ok) }
        }
    }

    @SuppressLint("MissingPermission")
    private fun buildStatusMap(): Map<String, Any?> {
        reconcileConnectionState()
        val btOn = btAdapter?.isEnabled == true
        val btPerms = hasBtPermissions()
        val state = when {
            !btPerms -> "missingPermissions"
            !btOn -> "bluetoothOff"
            connectedDevice != null -> "connected"
            isConnecting -> "connecting"
            !isRegistered -> "unregistered"
            else -> "disconnected"
        }
        val devName = if (btPerms) connectedDevice?.name else null
        val adapterName = if (btPerms) btAdapter?.name else null
        return mapOf(
            "state" to state,
            "deviceName" to devName,
            "deviceAddress" to connectedDevice?.address,
            "adapterName" to adapterName,
            "spoofedName" to currentSpoofedName,
            "bluetoothEnabled" to btOn,
            "hasBtPermissions" to btPerms,
            "hasNotificationPermission" to hasNotificationPermission(),
            "batteryExempt" to isBatteryOptimizationExempt(),
            "capsLockOn" to capsLockOn,
        )
    }

    private fun emitStatus() {
        mainHandler.post {
            eventSink?.success(buildStatusMap())
        }
    }
}
