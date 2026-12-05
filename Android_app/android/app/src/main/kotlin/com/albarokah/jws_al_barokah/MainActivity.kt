package com.albarokah.jws_al_barokah

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.Uri
import android.net.wifi.WifiConfiguration
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.net.Inet4Address
import java.net.InetAddress
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.albarokah.jws/platform"
        private const val COMPASS_CHANNEL = "com.albarokah.jws/compass"
        private const val REQ_PERMISSIONS = 1001
        private const val REQ_PICK_BIN = 1002
        private const val REQ_SAVE_JSON = 1003
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()

    private var methodChannel: MethodChannel? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingFileResult: MethodChannel.Result? = null
    private var pendingSaveContent: String? = null
    private var activeNetworkCallback: ConnectivityManager.NetworkCallback? = null
    @Volatile private var specifierNetwork: Network? = null
    @Volatile private var isConnectingWifi: Boolean = false
    private var wifiMonitorCallback: ConnectivityManager.NetworkCallback? = null
    private var activeScanReceiver: BroadcastReceiver? = null
    private var compassListener: SensorEventListener? = null

    private val connectivityManager: ConnectivityManager
        get() = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    private val wifiManager: WifiManager
        get() = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "hasLocationPermission" -> result.success(hasLocationPermission())
                "requestPermissions" -> requestLocationAndWifiPermissions(result)
                "scanWifi" -> scanWifi(result)
                "connectWifi" -> {
                    val ssid = call.argument<String>("ssid") ?: ""
                    val password = call.argument<String>("password") ?: ""
                    connectWifi(ssid, password, result)
                }
                "bindCurrentWifi" -> result.success(bindCurrentWifi())
                "unbindWifi" -> {
                    unbindWifi()
                    result.success(true)
                }
                "getCurrentSsid" -> result.success(getCurrentSsid())
                "discoverJws" -> discoverJws(result)
                "getLocation" -> getCurrentLocation(result)
                "getCityName" -> {
                    val lat = call.argument<Double>("latitude") ?: 0.0
                    val lon = call.argument<Double>("longitude") ?: 0.0
                    resolveCityName(lat, lon, result)
                }
                "pickBinFile" -> pickBinFile(result)
                "saveJsonFile" -> {
                    val fileName = call.argument<String>("fileName") ?: "jws_config.json"
                    val content = call.argument<String>("content") ?: "{}"
                    saveJsonFile(fileName, content, result)
                }
                "getAppVersionInfo" -> result.success(getAppVersionInfo())
                "getUpdateCacheDir" -> {
                    val dir = File(cacheDir, "updates").apply { mkdirs() }
                    result.success(dir.absolutePath)
                }
                "getFirmwareVaultDir" -> {
                    val dir = File(filesDir, "fw_vault").apply { mkdirs() }
                    result.success(dir.absolutePath)
                }
                "installApk" -> {
                    val path = call.argument<String>("path") ?: ""
                    installApk(path, result)
                }
                "openUrl" -> {
                    val url = call.argument<String>("url") ?: ""
                    if (url.isBlank()) {
                        result.error("INVALID_URL", "URL kosong", null)
                    } else {
                        val intent = Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url))
                        startActivity(intent)
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }
        startWifiMonitor()

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, COMPASS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    if (events != null) startCompass(events)
                }

                override fun onCancel(arguments: Any?) {
                    stopCompass()
                }
            })
    }

    private fun hasLocationPermission(): Boolean {
        val fine = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarse = checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    private fun requestLocationAndWifiPermissions(result: MethodChannel.Result) {
        if (hasLocationPermission()) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            result.error("BUSY", "Permintaan izin sedang berlangsung", null)
            return
        }
        val perms = mutableListOf(
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            perms.add(Manifest.permission.NEARBY_WIFI_DEVICES)
        }
        pendingPermissionResult = result
        requestPermissions(perms.toTypedArray(), REQ_PERMISSIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_PERMISSIONS) {
            val res = pendingPermissionResult
            pendingPermissionResult = null
            res?.success(hasLocationPermission())
        }
    }

    @SuppressLint("MissingPermission")
    private fun scanWifi(result: MethodChannel.Result) {
        if (!hasLocationPermission()) {
            result.error("PERMISSION_DENIED", "Izin lokasi diperlukan untuk memindai WiFi", null)
            return
        }
        if (!wifiManager.isWifiEnabled) {
            result.error("WIFI_DISABLED", "WiFi ponsel dalam keadaan nonaktif", null)
            return
        }

        unregisterScanReceiver()
        val replied = AtomicBoolean(false)

        val finishScan = {
            if (replied.compareAndSet(false, true)) {
                unregisterScanReceiver()
                try {
                    val bestBySsid = linkedMapOf<String, Map<String, Any>>()
                    for (sr in wifiManager.scanResults) {
                        val ssid = sr.SSID?.trim() ?: ""
                        if (ssid.isEmpty()) continue
                        val cap = sr.capabilities.uppercase()
                        val secure = cap.contains("WPA") || cap.contains("WEP") ||
                            cap.contains("PSK") || cap.contains("SAE") || cap.contains("EAP")
                        val existing = bestBySsid[ssid]
                        if (existing == null || (existing["rssi"] as Int) < sr.level) {
                            bestBySsid[ssid] = mapOf(
                                "ssid" to ssid,
                                "rssi" to sr.level,
                                "secure" to secure
                            )
                        }
                    }
                    val sorted = bestBySsid.values.sortedByDescending { it["rssi"] as Int }
                    result.success(sorted)
                } catch (e: Exception) {
                    result.error("SCAN_ERROR", e.message, null)
                }
            }
        }

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                finishScan()
            }
        }
        activeScanReceiver = receiver
        val filter = IntentFilter(WifiManager.SCAN_RESULTS_AVAILABLE_ACTION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            registerReceiver(receiver, filter)
        }

        @Suppress("DEPRECATION")
        val started = wifiManager.startScan()
        mainHandler.postDelayed({ finishScan() }, if (started) 3500L else 600L)
    }

    private fun unregisterScanReceiver() {
        val receiver = activeScanReceiver ?: return
        activeScanReceiver = null
        try {
            unregisterReceiver(receiver)
        } catch (_: Exception) {
        }
    }

    private fun connectWifi(ssid: String, password: String, result: MethodChannel.Result) {
        if (ssid.isBlank()) {
            result.error("INVALID_SSID", "SSID tidak boleh kosong", null)
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            isConnectingWifi = true
            unbindWifi()
            val replied = AtomicBoolean(false)

            val specifierBuilder = WifiNetworkSpecifier.Builder().setSsid(ssid)
            if (password.isNotEmpty()) {
                specifierBuilder.setWpa2Passphrase(password)
            }

            val request = NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .setNetworkSpecifier(specifierBuilder.build())
                .build()

            val callback = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    if (activeNetworkCallback !== this) return
                    specifierNetwork = network
                    isConnectingWifi = false
                    connectivityManager.bindProcessToNetwork(network)
                    if (replied.compareAndSet(false, true)) {
                        mainHandler.post { result.success(true) }
                    } else {
                        mainHandler.post {
                            methodChannel?.invokeMethod("onWifiAvailable", getCurrentSsid())
                        }
                    }
                }

                override fun onUnavailable() {
                    if (activeNetworkCallback !== this) return
                    activeNetworkCallback = null
                    specifierNetwork = null
                    isConnectingWifi = false
                    bindCurrentWifi()
                    if (replied.compareAndSet(false, true)) {
                        mainHandler.post { result.success(false) }
                    }
                }

                override fun onLost(network: Network) {
                    if (specifierNetwork == network) specifierNetwork = null
                    if (activeNetworkCallback === this && replied.get()) {
                        // Lepas permintaan specifier agar tidak membajak koneksi WiFi sistem pasca restart controller
                        activeNetworkCallback = null
                        try {
                            connectivityManager.unregisterNetworkCallback(this)
                        } catch (_: Exception) {
                        }
                    }
                    if (isConnectingWifi) return
                    if (!bindCurrentWifi()) {
                        connectivityManager.bindProcessToNetwork(null)
                        mainHandler.post {
                            methodChannel?.invokeMethod("onWifiLost", null)
                        }
                    }
                }
            }

            activeNetworkCallback = callback
            try {
                connectivityManager.requestNetwork(request, callback)
            } catch (e: Exception) {
                if (activeNetworkCallback === callback) {
                    activeNetworkCallback = null
                }
                isConnectingWifi = false
                if (replied.compareAndSet(false, true)) {
                    result.error("WIFI_CONNECT_ERROR", e.message, null)
                }
                return
            }

            mainHandler.postDelayed({
                if (activeNetworkCallback === callback && replied.compareAndSet(false, true)) {
                    isConnectingWifi = false
                    unbindWifi()
                    result.success(false)
                }
            }, 25000L)
        } else {
            connectWifiLegacy(ssid, password, result)
        }
    }

    @Suppress("DEPRECATION")
    @SuppressLint("MissingPermission")
    private fun connectWifiLegacy(ssid: String, password: String, result: MethodChannel.Result) {
        isConnectingWifi = true
        ioExecutor.execute {
            try {
                val quoted = "\"$ssid\""
                var netId = wifiManager.configuredNetworks
                    ?.firstOrNull { it.SSID == quoted }
                    ?.networkId ?: -1

                if (netId == -1) {
                    val conf = WifiConfiguration().apply {
                        SSID = quoted
                        if (password.isEmpty()) {
                            allowedKeyManagement.set(WifiConfiguration.KeyMgmt.NONE)
                        } else {
                            preSharedKey = "\"$password\""
                            allowedKeyManagement.set(WifiConfiguration.KeyMgmt.WPA_PSK)
                        }
                    }
                    netId = wifiManager.addNetwork(conf)
                }

                if (netId == -1) {
                    mainHandler.post { result.success(false) }
                    return@execute
                }

                wifiManager.disconnect()
                val enabled = wifiManager.enableNetwork(netId, true)
                wifiManager.reconnect()
                if (!enabled) {
                    mainHandler.post { result.success(false) }
                    return@execute
                }

                var connected = false
                for (i in 0 until 20) {
                    Thread.sleep(500)
                    val current = getCurrentSsid()
                    if (current == ssid && bindCurrentWifi()) {
                        connected = true
                        break
                    }
                }
                mainHandler.post { result.success(connected) }
            } catch (e: Exception) {
                mainHandler.post { result.error("WIFI_LEGACY_ERROR", e.message, null) }
            } finally {
                isConnectingWifi = false
            }
        }
    }

    private fun networkWifiLayak(net: Network): Boolean {
        val caps = connectivityManager.getNetworkCapabilities(net) ?: return false
        if (!caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
            !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_SUSPENDED)
        ) {
            return false
        }
        return true
    }

    private fun punyaIpv4(net: Network): Boolean {
        val lp = connectivityManager.getLinkProperties(net) ?: return false
        return lp.linkAddresses.any { it.address is Inet4Address }
    }

    private fun findWifiNetwork(): Network? {
        @Suppress("DEPRECATION")
        val all = connectivityManager.allNetworks
        val spec = specifierNetwork
        if (spec != null && all.any { it == spec } && networkWifiLayak(spec)) {
            return spec
        }
        var fallbackIpv4: Network? = null
        var fallbackWifi: Network? = null
        for (net in all) {
            if (!networkWifiLayak(net)) continue
            fallbackWifi = fallbackWifi ?: net
            val lp = connectivityManager.getLinkProperties(net) ?: continue
            val ips = lp.linkAddresses.mapNotNull { it.address as? Inet4Address }
            if (ips.isEmpty()) continue
            if (ips.any { it.hostAddress?.startsWith("11.11.11.") == true }) {
                return net
            }
            fallbackIpv4 = fallbackIpv4 ?: net
        }
        return fallbackIpv4 ?: fallbackWifi
    }

    private fun bindCurrentWifi(): Boolean {
        val wifiNet = findWifiNetwork() ?: return false
        return connectivityManager.bindProcessToNetwork(wifiNet)
    }

    private fun unbindWifi() {
        specifierNetwork = null
        connectivityManager.bindProcessToNetwork(null)
        val cb = activeNetworkCallback ?: return
        activeNetworkCallback = null
        try {
            connectivityManager.unregisterNetworkCallback(cb)
        } catch (_: Exception) {
        }
    }

    private fun startWifiMonitor() {
        stopWifiMonitor()
        // Hapus syarat NET_CAPABILITY_INTERNET agar AP JWS lokal (tanpa internet) ikut terpantau
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .build()
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                if (isConnectingWifi || specifierNetwork != null) return
                if (punyaIpv4(network)) {
                    bindCurrentWifi()
                    mainHandler.post {
                        methodChannel?.invokeMethod("onWifiAvailable", getCurrentSsid())
                    }
                }
            }

            override fun onLinkPropertiesChanged(
                network: Network,
                linkProperties: android.net.LinkProperties
            ) {
                if (isConnectingWifi || specifierNetwork != null) return
                if (linkProperties.linkAddresses.any { it.address is Inet4Address }) {
                    bindCurrentWifi()
                    mainHandler.post {
                        methodChannel?.invokeMethod("onWifiAvailable", getCurrentSsid())
                    }
                }
            }

            override fun onLost(network: Network) {
                if (specifierNetwork == network) specifierNetwork = null
                if (isConnectingWifi) return
                if (!bindCurrentWifi()) {
                    connectivityManager.bindProcessToNetwork(null)
                    mainHandler.post {
                        methodChannel?.invokeMethod("onWifiLost", null)
                    }
                }
            }
        }
        wifiMonitorCallback = cb
        try {
            connectivityManager.registerNetworkCallback(request, cb)
        } catch (_: Exception) {
            wifiMonitorCallback = null
        }
    }

    private fun stopWifiMonitor() {
        val cb = wifiMonitorCallback ?: return
        wifiMonitorCallback = null
        try {
            connectivityManager.unregisterNetworkCallback(cb)
        } catch (_: Exception) {
        }
    }

    override fun onResume() {
        super.onResume()
        if (isConnectingWifi) return
        if (findWifiNetwork() != null) {
            bindCurrentWifi()
        }
        mainHandler.post {
            methodChannel?.invokeMethod("onAppResumed", null)
        }
    }

    @Suppress("DEPRECATION")
    @SuppressLint("MissingPermission")
    private fun getCurrentSsid(): String? {
        val info = wifiManager.connectionInfo ?: return null
        val raw = info.ssid ?: return null
        val cleaned = raw.trim().removePrefix("\"").removeSuffix("\"")
        if (cleaned.isEmpty() || cleaned == "<unknown ssid>") return null
        return cleaned
    }

    private fun discoverJws(result: MethodChannel.Result) {
        ioExecutor.execute {
            try {
                val wifiNet = findWifiNetwork()
                val addr = if (wifiNet != null) {
                    wifiNet.getByName("jws.local")
                } else {
                    InetAddress.getByName("jws.local")
                }
                mainHandler.post { result.success(addr.hostAddress) }
            } catch (_: Exception) {
                mainHandler.post { result.success(null) }
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun getCurrentLocation(result: MethodChannel.Result) {
        if (!hasLocationPermission()) {
            result.error("PERMISSION_DENIED", "Izin lokasi diperlukan untuk mengambil koordinat GPS", null)
            return
        }

        val lm = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val gpsLast = if (lm.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            lm.getLastKnownLocation(LocationManager.GPS_PROVIDER)
        } else null
        val netLast = if (lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) {
            lm.getLastKnownLocation(LocationManager.NETWORK_PROVIDER)
        } else null

        val bestLast = when {
            gpsLast != null && netLast != null -> if (gpsLast.time >= netLast.time) gpsLast else netLast
            gpsLast != null -> gpsLast
            else -> netLast
        }

        if (bestLast != null && (System.currentTimeMillis() - bestLast.time) < 120_000L) {
            result.success(locationToMap(bestLast))
            return
        }

        val provider = when {
            lm.isProviderEnabled(LocationManager.GPS_PROVIDER) -> LocationManager.GPS_PROVIDER
            lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER) -> LocationManager.NETWORK_PROVIDER
            else -> null
        }

        if (provider == null) {
            if (bestLast != null) {
                result.success(locationToMap(bestLast))
            } else {
                result.error("LOCATION_DISABLED", "GPS dan layanan lokasi tidak aktif", null)
            }
            return
        }

        val replied = AtomicBoolean(false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            lm.getCurrentLocation(provider, null, mainExecutor) { loc ->
                if (replied.compareAndSet(false, true)) {
                    val chosen = loc ?: bestLast
                    if (chosen != null) {
                        result.success(locationToMap(chosen))
                    } else {
                        result.error("LOCATION_UNAVAILABLE", "Gagal mendapatkan posisi GPS", null)
                    }
                }
            }
        } else {
            val listener = object : LocationListener {
                override fun onLocationChanged(location: Location) {
                    lm.removeUpdates(this)
                    if (replied.compareAndSet(false, true)) {
                        result.success(locationToMap(location))
                    }
                }
                @Deprecated("Deprecated in API 29")
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                override fun onProviderEnabled(provider: String) {}
                override fun onProviderDisabled(provider: String) {}
            }
            @Suppress("DEPRECATION")
            lm.requestSingleUpdate(provider, listener, Looper.getMainLooper())
            mainHandler.postDelayed({
                if (replied.compareAndSet(false, true)) {
                    lm.removeUpdates(listener)
                    if (bestLast != null) {
                        result.success(locationToMap(bestLast))
                    } else {
                        result.error("LOCATION_TIMEOUT", "Timeout mendapatkan lokasi GPS", null)
                    }
                }
            }, 6000L)
        }
    }

    private fun locationToMap(loc: Location): Map<String, Double> {
        val declination = try {
            GeomagneticField(
                loc.latitude.toFloat(),
                loc.longitude.toFloat(),
                loc.altitude.toFloat(),
                System.currentTimeMillis()
            ).declination.toDouble()
        } catch (_: Exception) {
            0.0
        }
        return mapOf(
            "latitude" to loc.latitude,
            "longitude" to loc.longitude,
            "altitude" to loc.altitude,
            "declinationDeg" to declination,
            "accuracy" to loc.accuracy.toDouble()
        )
    }

    private fun resolveCityName(lat: Double, lon: Double, result: MethodChannel.Result) {
        ioExecutor.execute {
            val city = try {
                if (!Geocoder.isPresent()) ""
                else {
                    val geocoder = Geocoder(this, Locale("id", "ID"))
                    @Suppress("DEPRECATION")
                    val list = geocoder.getFromLocation(lat, lon, 1)
                    val addr = list?.firstOrNull()
                    addr?.subAdminArea ?: addr?.locality ?: addr?.adminArea ?: ""
                }
            } catch (_: Exception) {
                ""
            }
            mainHandler.post { result.success(city) }
        }
    }

    private fun pickBinFile(result: MethodChannel.Result) {
        if (pendingFileResult != null) {
            result.error("BUSY", "Pemilihan file sedang aktif", null)
            return
        }
        pendingFileResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        startActivityForResult(intent, REQ_PICK_BIN)
    }

    private fun saveJsonFile(fileName: String, content: String, result: MethodChannel.Result) {
        if (pendingFileResult != null) {
            result.error("BUSY", "Operasi berkas lain sedang aktif", null)
            return
        }
        pendingFileResult = result
        pendingSaveContent = content
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_TITLE, fileName)
        }
        startActivityForResult(intent, REQ_SAVE_JSON)
    }

    private fun getAppVersionInfo(): Map<String, Any> {
        val pInfo = packageManager.getPackageInfo(packageName, 0)
        return mapOf(
            "versionName" to (pInfo.versionName ?: "1.0.0"),
            "versionCode" to PackageInfoCompat.getLongVersionCode(pInfo).toInt()
        )
    }

    private fun installApk(path: String, result: MethodChannel.Result) {
        val sourceFile = File(path)
        if (path.isBlank() || !sourceFile.exists()) {
            result.error("FILE_NOT_FOUND", "Berkas APK tidak ditemukan di penyimpanan", null)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            val settingsIntent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(settingsIntent)
            result.success("NEEDS_PERMISSION")
            return
        }
        try {
            // Pastikan APK berada di cacheDir/updates agar cocok dengan <cache-path> FileProvider
            val safeCacheRoot = cacheDir.canonicalPath
            val safeUpdatesDir = File(cacheDir, "updates").apply { mkdirs() }
            val targetFile = if (sourceFile.canonicalPath.startsWith("$safeCacheRoot${File.separator}")) {
                sourceFile
            } else {
                val dest = File(safeUpdatesDir, sourceFile.name)
                sourceFile.copyTo(dest, overwrite = true)
                runCatching { sourceFile.delete() }
                dest
            }
            val contentUri = FileProvider.getUriForFile(this, "$packageName.fileprovider", targetFile)
            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(contentUri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(installIntent)
            result.success("STARTED")
        } catch (e: Exception) {
            result.error("INSTALL_FAILED", e.message ?: "Gagal menjalankan installer APK", null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_SAVE_JSON) {
            val res = pendingFileResult
            val content = pendingSaveContent
            pendingFileResult = null
            pendingSaveContent = null
            if (res == null) return
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null || content == null) {
                res.success(false)
                return
            }
            ioExecutor.execute {
                try {
                    contentResolver.openOutputStream(uri)?.use { out ->
                        out.write(content.toByteArray(Charsets.UTF_8))
                    } ?: throw IllegalStateException("Tidak dapat menulis berkas JSON")
                    mainHandler.post { res.success(true) }
                } catch (e: Exception) {
                    mainHandler.post { res.error("FILE_WRITE_ERROR", e.message, null) }
                }
            }
            return
        }
        if (requestCode == REQ_PICK_BIN) {
            val res = pendingFileResult
            pendingFileResult = null
            if (res == null) return

            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                res.success(null)
                return
            }

            ioExecutor.execute {
                try {
                    var fileName = "firmware.bin"
                    contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                        val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (cursor.moveToFirst() && nameIdx >= 0) {
                            fileName = cursor.getString(nameIdx) ?: fileName
                        }
                    }

                    val outFile = File(cacheDir, "ota_upload.bin")
                    contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(outFile).use { output ->
                            input.copyTo(output, 8192)
                        }
                    } ?: throw IllegalStateException("Tidak dapat membuka file")

                    mainHandler.post {
                        res.success(
                            mapOf(
                                "path" to outFile.absolutePath,
                                "name" to fileName,
                                "size" to outFile.length()
                            )
                        )
                    }
                } catch (e: Exception) {
                    mainHandler.post { res.error("FILE_READ_ERROR", e.message, null) }
                }
            }
        }
    }

    private fun startCompass(events: EventChannel.EventSink) {
        stopCompass()
        val sm = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val rotSensor = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        val accSensor = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        val magSensor = sm.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)

        val gravity = FloatArray(3)
        val geomagnetic = FloatArray(3)
        var hasAcc = false
        var hasMag = false

        val listener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                val rMat = FloatArray(9)
                val orientation = FloatArray(3)
                if (event.sensor.type == Sensor.TYPE_ROTATION_VECTOR) {
                    SensorManager.getRotationMatrixFromVector(rMat, event.values)
                    SensorManager.getOrientation(rMat, orientation)
                    val deg = ((Math.toDegrees(orientation[0].toDouble()) + 360.0) % 360.0)
                    events.success(deg)
                } else {
                    if (event.sensor.type == Sensor.TYPE_ACCELEROMETER) {
                        System.arraycopy(event.values, 0, gravity, 0, 3)
                        hasAcc = true
                    } else if (event.sensor.type == Sensor.TYPE_MAGNETIC_FIELD) {
                        System.arraycopy(event.values, 0, geomagnetic, 0, 3)
                        hasMag = true
                    }
                    if (hasAcc && hasMag && SensorManager.getRotationMatrix(rMat, null, gravity, geomagnetic)) {
                        SensorManager.getOrientation(rMat, orientation)
                        val deg = ((Math.toDegrees(orientation[0].toDouble()) + 360.0) % 360.0)
                        events.success(deg)
                    }
                }
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }

        compassListener = listener
        if (rotSensor != null) {
            sm.registerListener(listener, rotSensor, SensorManager.SENSOR_DELAY_UI)
        } else if (accSensor != null && magSensor != null) {
            sm.registerListener(listener, accSensor, SensorManager.SENSOR_DELAY_UI)
            sm.registerListener(listener, magSensor, SensorManager.SENSOR_DELAY_UI)
        }
    }

    private fun stopCompass() {
        val listener = compassListener ?: return
        compassListener = null
        val sm = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        sm.unregisterListener(listener)
    }

    override fun onDestroy() {
        stopWifiMonitor()
        unregisterScanReceiver()
        unbindWifi()
        stopCompass()
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
