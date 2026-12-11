import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/jws_models.dart';
import '../services/jws_client.dart';
import '../services/jws_protocol.dart';
import '../services/platform_bridge.dart';
import '../utils/prayer_calculator.dart';

class JwsController extends ChangeNotifier {
  static const String _ipKey = 'jws_ip_address';
  static const String _portKey = 'jws_tcp_port';
  static const String _wifiPwKey = 'jws_wifi_passwords';
  static const String _portalUrlKey = 'jws_portal_url';
  static const String _portalUrlHistoryKey = 'jws_portal_url_history';
  static const String _portalTokenKey = 'jws_portal_token';
  static const String _portalEmailKey = 'jws_portal_email';
  static const String _cachedFwPathKey = 'jws_cached_fw_path';
  static const String _cachedFwVerKey = 'jws_cached_fw_ver';
  static const String _cachedFwCodeKey = 'jws_cached_fw_code';
  static const String _cachedFwPcbKey = 'jws_cached_fw_pcb';
  static const String _cachedFwShaKey = 'jws_cached_fw_sha';
  static const String _lastDevPcbKey = 'jws_last_device_pcb';
  static const String _lastDevVerKey = 'jws_last_device_ver';
  static const String _lastDevCodeKey = 'jws_last_device_ver_code';
  static const String _panelVerifiedKey = 'panel_verified_sig_v1';

  final SharedPreferences _prefs;
  final PlatformBridge platform;
  final JwsClient client;

  String _ipAddress = JwsProtocol.defaultIp;
  int _port = JwsProtocol.defaultPort;
  String _portalUrl = 'https://jws.aljannah.my.id';
  List<String> _portalUrlHistory = [];
  String? _portalToken;
  String? _portalEmail;
  String? _cachedFirmwarePath;
  String? _cachedFirmwareVersion;
  int? _cachedFirmwareVersionCode;
  int _cachedFirmwarePcbMask = 0;
  String? _cachedFirmwareSha256;
  String _panelVerifiedSig = '';
  int _lastDevicePcb = 0;
  String _lastDeviceVersion = '';
  int _lastDeviceVersionCode = 0;
  PortalManifest? _portalManifest;
  String _appVersion = '1.3.41';
  int _appVersionCode = 46;
  Map<String, String> _savedWifiPasswords = {};

  bool _isWifiConnected = false;
  String? _connectedSsid;
  bool _isConnected = false;
  bool _isDataLoaded = false;
  bool _isBusy = false;
  bool _isConnectingWifi = false;
  bool _bgProbeInFlight = false;
  bool _manualSyncInFlight = false;
  int _syncGen = 0;
  String? _lastError;
  DateTime? _lastIqomahSaved;
  double _lastDeclinationDeg = 0.0;
  String _detectedCity = '';
  double? _movedDistanceKm;

  JwsSettings _settings = const JwsSettings();
  JwsAudioSettings _audio = JwsAudioSettings.defaults();
  JwsDeviceInfo _deviceInfo = const JwsDeviceInfo();

  JwsController(
    this._prefs, {
    PlatformBridge? platformBridge,
    JwsClient? jwsClient,
  })  : platform = platformBridge ?? PlatformBridge(),
        client = jwsClient ?? JwsClient() {
    platform.onWifiLost = _handleWifiLost;
    platform.onWifiAvailable = _handleWifiAvailable;
    platform.onAppResumed = refreshConnectionOnResume;
  }

  String get ipAddress => _ipAddress;
  int get port => _port;
  String get portalUrl => _portalUrl;
  List<String> get portalUrlHistory => List.unmodifiable(_portalUrlHistory);
  String? get portalToken => _portalToken;
  String? get portalEmail => _portalEmail;
  bool get isPortalLoggedIn => _portalToken != null && _portalToken!.isNotEmpty;
  String? get cachedFirmwarePath => _cachedFirmwarePath;
  String? get cachedFirmwareVersion => _cachedFirmwareVersion;
  int? get cachedFirmwareVersionCode => _cachedFirmwareVersionCode;
  int get cachedFirmwarePcbMask => _cachedFirmwarePcbMask;
  String? get cachedFirmwareSha256 => _cachedFirmwareSha256;
  bool get hasValidFirmwareCapsule =>
      _cachedFirmwarePath != null && _cachedFirmwareVersion != null;
  PortalManifest? get portalManifest => _portalManifest;

  bool isCachedFirmwareCompatibleWithDevice() =>
      _cachedFirmwarePcbMask == 0 ||
      _deviceInfo.pcbConfig <= 0 ||
      _cachedFirmwarePcbMask == _deviceInfo.pcbConfig;
  int get lastKnownDevicePcb =>
      (_isConnected && _deviceInfo.pcbConfig >= 1 && _deviceInfo.pcbConfig <= 4)
          ? _deviceInfo.pcbConfig
          : _lastDevicePcb;
  String get lastKnownDeviceVersion =>
      (_isConnected && _deviceInfo.version.isNotEmpty)
          ? _deviceInfo.version
          : _lastDeviceVersion;
  int get lastKnownDeviceVersionCode =>
      (_isConnected && _deviceInfo.versionCode > 0)
          ? _deviceInfo.versionCode
          : _lastDeviceVersionCode;
  String get appVersion => _appVersion;
  int get appVersionCode => _appVersionCode;
  bool get hasAppUpdateAvailable {
    final latest = _portalManifest?.latestApp;
    if (latest == null) return false;
    return isRemoteAppNewer(
      localVersion: _appVersion,
      localCode: _appVersionCode,
      remote: latest,
    );
  }
  Map<String, String> get savedWifiPasswords => Map.unmodifiable(_savedWifiPasswords);
  bool get isWifiConnected => _isWifiConnected;
  String? get connectedSsid => _connectedSsid;
  bool get isConnected => _isConnected;
  bool get isDataLoaded => _isDataLoaded;
  bool get isBusy => _isBusy;
  String? get lastError => _lastError;
  DateTime? get lastIqomahSaved => _lastIqomahSaved;
  double get lastDeclinationDeg => _lastDeclinationDeg;
  String get detectedCity => _detectedCity;
  double? get movedDistanceKm => _movedDistanceKm;

  JwsSettings get settings => _settings;
  JwsAudioSettings get audio => _audio;
  JwsDeviceInfo get deviceInfo => _deviceInfo;

  String get currentPanelSignature {
    final w = _deviceInfo.deviceId.isNotEmpty ? _deviceInfo.panelWidth : _settings.panelWidth;
    final h = _deviceInfo.deviceId.isNotEmpty ? _deviceInfo.panelHeight : _settings.panelHeight;
    final c = _deviceInfo.deviceId.isNotEmpty ? _deviceInfo.panelCols : _settings.panelCols;
    final r = _deviceInfo.deviceId.isNotEmpty ? _deviceInfo.panelRows : _settings.panelRows;
    final id = _deviceInfo.deviceId.isNotEmpty ? _deviceInfo.deviceId : 'OFFLINE';
    return '$id|${w}x$h|${c}x$r|${_deviceInfo.licEpoch}';
  }

  bool get isPanelVerifiedForActivation =>
      _panelVerifiedSig.isNotEmpty && _panelVerifiedSig == currentPanelSignature;

  Future<void> confirmPanelVerified() async {
    _panelVerifiedSig = currentPanelSignature;
    await _prefs.setString(_panelVerifiedKey, _panelVerifiedSig);
    notifyListeners();
  }

  Future<void> resetPanelVerification() async {
    _panelVerifiedSig = '';
    await _prefs.remove(_panelVerifiedKey);
    notifyListeners();
  }

  bool get canSync => _isWifiConnected || _isConnected;

  Future<void> init() async {
    _ipAddress = _prefs.getString(_ipKey) ?? JwsProtocol.defaultIp;
    _port = _prefs.getInt(_portKey) ?? JwsProtocol.defaultPort;
    _portalUrl = _prefs.getString(_portalUrlKey) ?? 'https://jws.aljannah.my.id';
    _portalUrlHistory = List<String>.from(_prefs.getStringList(_portalUrlHistoryKey) ?? const []);
    _portalToken = _prefs.getString(_portalTokenKey);
    _portalEmail = _prefs.getString(_portalEmailKey);
    _cachedFirmwarePath = _prefs.getString(_cachedFwPathKey);
    _cachedFirmwareVersion = _prefs.getString(_cachedFwVerKey);
    _cachedFirmwareVersionCode = _prefs.getInt(_cachedFwCodeKey);
    _cachedFirmwarePcbMask = _prefs.getInt(_cachedFwPcbKey) ?? 0;
    _cachedFirmwareSha256 = _prefs.getString(_cachedFwShaKey);
    _lastDevicePcb = _prefs.getInt(_lastDevPcbKey) ?? 0;
    _lastDeviceVersion = _prefs.getString(_lastDevVerKey) ?? '';
    _lastDeviceVersionCode = _prefs.getInt(_lastDevCodeKey) ?? 0;
    _panelVerifiedSig = _prefs.getString(_panelVerifiedKey) ?? '';
    if (_cachedFirmwarePath != null) {
      final f = File(_cachedFirmwarePath!);
      if (!_cachedFirmwarePath!.endsWith('.jwspkg') || !f.existsSync()) {
        _cachedFirmwarePath = null;
        _cachedFirmwareVersion = null;
        _cachedFirmwareVersionCode = null;
        _cachedFirmwarePcbMask = 0;
        _cachedFirmwareSha256 = null;
      }
    }
    client.ip = _ipAddress;
    client.port = _port;

    final appInfo = await platform.getAppVersionInfo();
    _appVersion = appInfo['versionName']?.toString() ?? '1.3.41';
    _appVersionCode = (appInfo['versionCode'] as num?)?.toInt() ?? 46;

    final rawWifi = _prefs.getString(_wifiPwKey);
    if (rawWifi != null && rawWifi.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawWifi) as Map<String, dynamic>;
        _savedWifiPasswords = decoded.map((k, v) => MapEntry(k, v.toString()));
      } catch (_) {
        _savedWifiPasswords = {};
      }
    }

    final currentSsid = await platform.getCurrentSsid();
    if (currentSsid != null && currentSsid.isNotEmpty) {
      _connectedSsid = currentSsid;
      _isWifiConnected = true;
      await platform.bindCurrentWifi();
    }
    notifyListeners();
  }

  void _handleWifiLost() {
    client.resetConnectionPool();
    _isWifiConnected = false;
    _connectedSsid = null;
    _isConnected = false;
    _isDataLoaded = false;
    notifyListeners();
  }

  void _handleWifiAvailable(String? ssid) {
    final clean = ssid?.trim();
    if (_isConnectingWifi) return;
    _isWifiConnected = true;
    if (clean != null && clean.isNotEmpty) {
      _connectedSsid = clean;
    }
    if (!_isConnected) {
      client.resetConnectionPool();
    }
    notifyListeners();
    if (!_isBusy && !_manualSyncInFlight && !_bgProbeInFlight && (!_isConnected || !_isDataLoaded)) {
      unawaited(syncAll(latarBelakang: true));
    }
  }

  /// Memeriksa ulang binding WiFi OS saat aplikasi kembali ke foreground & sinkronkan bila belum terhubung.
  Future<void> refreshConnectionOnResume() async {
    if (_isConnectingWifi) return;
    final bound = await platform.bindCurrentWifi();
    final ssid = await platform.getCurrentSsid();
    final wifiAktif = bound || (ssid != null && ssid.isNotEmpty);
    if (!wifiAktif) {
      if (_isWifiConnected || _isConnected) {
        _handleWifiLost();
      }
      return;
    }
    _isWifiConnected = true;
    if (ssid != null && ssid.isNotEmpty) {
      _connectedSsid = ssid;
    }
    notifyListeners();
    if ((!_isConnected || !_isDataLoaded) && !_isBusy && !_manualSyncInFlight && !_bgProbeInFlight) {
      await syncAll(latarBelakang: true);
    }
  }

  Future<void> setConnectionTarget(String ip, int port) async {
    final cleanIp = ip.trim().isEmpty ? JwsProtocol.defaultIp : ip.trim();
    final validPort = port <= 0 ? JwsProtocol.defaultPort : port;
    _ipAddress = cleanIp;
    _port = validPort;
    client.ip = cleanIp;
    client.port = validPort;
    await _prefs.setString(_ipKey, cleanIp);
    await _prefs.setInt(_portKey, validPort);
    notifyListeners();
  }

  Future<void> saveWifiPassword(String ssid, String password) async {
    _savedWifiPasswords[ssid] = password;
    await _prefs.setString(_wifiPwKey, jsonEncode(_savedWifiPasswords));
    notifyListeners();
  }

  Future<void> forgetSavedWifiPassword(String ssid) async {
    if (_savedWifiPasswords.remove(ssid) != null) {
      await _prefs.setString(_wifiPwKey, jsonEncode(_savedWifiPasswords));
      notifyListeners();
    }
  }

  Future<List<WifiNetworkItem>> scanPhoneWifi() async {
    final granted = await platform.requestPermissions();
    if (!granted) {
      throw Exception('Izin lokasi diperlukan untuk memindai WiFi');
    }
    return platform.scanWifi(_savedWifiPasswords.keys.toSet());
  }

  Future<bool> connectToControllerWifi(String ssid, String password) async {
    _isConnectingWifi = true;
    _syncGen++;
    _setBusy(true);
    try {
      final ok = await platform.connectWifi(ssid, password);
      if (ok) {
        if (password.isNotEmpty) {
          await saveWifiPassword(ssid, password);
        }
        client.resetConnectionPool();
        _isWifiConnected = true;
        _connectedSsid = ssid;
        await syncAll();
      } else {
        _isWifiConnected = false;
        _lastError = 'Gagal tersambung ke WiFi $ssid';
      }
      return ok;
    } catch (e) {
      _lastError = e.toString();
      return false;
    } finally {
      _isConnectingWifi = false;
      _setBusy(false);
    }
  }

  Future<bool> bindExistingWifiAndSync() async {
    _setBusy(true);
    try {
      final bound = await platform.bindCurrentWifi();
      final ssid = await platform.getCurrentSsid();
      _connectedSsid = ssid;
      _isWifiConnected = bound || (ssid != null && ssid.isNotEmpty);
      if (_isWifiConnected) {
        client.resetConnectionPool();
        await syncAll();
      } else {
        _isConnected = false;
        _isDataLoaded = false;
        notifyListeners();
      }
      return _isWifiConnected;
    } finally {
      _setBusy(false);
    }
  }

  Future<String?> discoverDevice() async {
    _setBusy(true);
    try {
      await platform.bindCurrentWifi();
      final foundIp = await platform.discoverJwsIp();
      if (foundIp != null && foundIp.isNotEmpty) {
        await setConnectionTarget(foundIp, _port);
        client.resetConnectionPool();
        await syncAll();
        return foundIp;
      }
      return null;
    } finally {
      _setBusy(false);
    }
  }

  Future<T> _cobaHttpDenganUlang<T>(Future<T> Function() task) async {
    try {
      return await task();
    } catch (_) {
      // Soket idle pasca restart ESP32/rebind OS sering putus sekali; reset pool lalu coba ulang sekali
      client.resetConnectionPool();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      return await task();
    }
  }

  Future<bool> syncAll({bool latarBelakang = false}) async {
    if (latarBelakang) {
      if (_isConnectingWifi || _isBusy || _manualSyncInFlight || _bgProbeInFlight) {
        return _isConnected && _isDataLoaded;
      }
      _bgProbeInFlight = true;
    } else {
      if (_manualSyncInFlight) return _isConnected && _isDataLoaded;
      _manualSyncInFlight = true;
      _syncGen++;
    }
    final myGen = _syncGen;
    final manageBusy = !latarBelakang && !_isBusy;
    if (manageBusy) _setBusy(true);
    try {
      if (!latarBelakang) _lastError = null;
      final bound = await platform.bindCurrentWifi();
      final curSsid = await platform.getCurrentSsid();
      if (myGen != _syncGen) return false;
      if (curSsid != null && curSsid.isNotEmpty) {
        _connectedSsid = curSsid;
        _isWifiConnected = true;
      } else if (bound) {
        _isWifiConnected = true;
      }
      if (!_isConnected || !_isDataLoaded) {
        client.resetConnectionPool();
      }

      // Probe latar belakang cek port TCP cepat dahulu agar WiFi non-JWS tidak menahan UI
      if (latarBelakang) {
        final tcpReachable = await client.testConnection();
        if (myGen != _syncGen || !tcpReachable) return false;
      }

      var settingsOk = false;
      var infoOk = false;
      String? settingsErr;

      try {
        _settings = latarBelakang
            ? await client.fetchSettings()
            : await _cobaHttpDenganUlang(client.fetchSettings);
        if (myGen != _syncGen) return false;
        _isDataLoaded = true;
        settingsOk = true;
      } catch (e) {
        settingsErr = e.toString();
        if (!latarBelakang) _lastError = settingsErr;
      }

      try {
        _deviceInfo = latarBelakang
            ? await client.fetchInfo()
            : await _cobaHttpDenganUlang(client.fetchInfo);
        if (myGen != _syncGen) return false;
        infoOk = true;
      } catch (e) {
        if (!latarBelakang) _lastError ??= e.toString();
      }

      // Bila /api/info sudah merespons namun /api/settings gagal pada percobaan awal, beri jeda singkat lalu ulangi
      if (infoOk && !settingsOk) {
        try {
          if (!latarBelakang) {
            await Future<void>.delayed(const Duration(milliseconds: 300));
          }
          if (myGen != _syncGen) return false;
          _settings = latarBelakang
              ? await client.fetchSettings()
              : await _cobaHttpDenganUlang(client.fetchSettings);
          if (myGen != _syncGen) return false;
          _isDataLoaded = true;
          settingsOk = true;
          _lastError = null;
        } catch (e) {
          settingsErr = e.toString();
          _lastError =
              'Controller Online (/api/info), namun gagal memuat pengaturan (/api/settings): $settingsErr';
        }
      }

      if (settingsOk || infoOk) {
        try {
          _audio = await client.fetchAudio();
        } catch (_) {
          // Opsional pada firmware versi lama
        }
      }

      final httpAnyOk = settingsOk || infoOk;
      if (!httpAnyOk) {
        final tcpOk = latarBelakang ? true : await client.testConnection();
        if (myGen != _syncGen) return false;
        _isConnected = false;
        _isDataLoaded = false;
        if (!latarBelakang && tcpOk) {
          _lastError =
              'Port TCP 137 merespons, namun server HTTP (:80) belum siap. Coba tekan Cek & Sinkronkan.';
        }
        notifyListeners();
        return false;
      }

      _isConnected = true;
      if (infoOk) {
        if (_deviceInfo.pcbConfig >= 1 && _deviceInfo.pcbConfig <= 4) {
          _lastDevicePcb = _deviceInfo.pcbConfig;
          await _prefs.setInt(_lastDevPcbKey, _lastDevicePcb);
        }
        if (_deviceInfo.versionCode > 0) {
          _lastDeviceVersionCode = _deviceInfo.versionCode;
          _lastDeviceVersion = _deviceInfo.version;
          await _prefs.setInt(_lastDevCodeKey, _lastDeviceVersionCode);
          await _prefs.setString(_lastDevVerKey, _lastDeviceVersion);
        }
      }
      if (!settingsOk) {
        _isDataLoaded = false;
        if (!_deviceInfo.isLicensed) {
          _settings = _settings.copyWith(
            pcbConfig: _deviceInfo.pcbConfig,
            panelWidth: _deviceInfo.panelWidth,
            panelHeight: _deviceInfo.panelHeight,
            panelCols: _deviceInfo.panelCols,
            panelRows: _deviceInfo.panelRows,
            panelCount: _deviceInfo.panelCount,
            panelScan: _deviceInfo.panelScan,
            panelDriver: _deviceInfo.panelDriver,
            panelChain: _deviceInfo.panelChain,
          );
        }
        _lastError ??=
            'Controller Online, namun gagal memuat pengaturan (/api/settings): ${settingsErr ?? "Coba muat ulang"}';
      } else {
        _lastError = null;
      }
      if (!_isWifiConnected) {
        _isWifiConnected = true;
      }
      if (settingsOk && await platform.hasLocationPermission()) {
        try {
          final loc = await platform.getLocation();
          if (loc != null && myGen == _syncGen) {
            _lastDeclinationDeg = loc.declinationDeg;
            final km = PrayerCalculator.distanceKm(
              loc.latitude,
              loc.longitude,
              _settings.latitude,
              _settings.longitude,
            );
            _movedDistanceKm = km > 5.0 ? km : 0.0;
          }
        } catch (_) {
          // Deteksi perpindahan opsional; abaikan bila GPS mati
        }
      }
      if (myGen != _syncGen) return false;
      notifyListeners();
      return settingsOk;
    } finally {
      if (latarBelakang) {
        _bgProbeInFlight = false;
      } else {
        _manualSyncInFlight = false;
      }
      if (manageBusy) _setBusy(false);
    }
  }

  Future<void> quickSync({bool includeGps = true}) async {
    _setBusy(true);
    try {
      var lat = _settings.latitude;
      var lon = _settings.longitude;
      var alt = _settings.altitude;
      final tz = DateTime.now().timeZoneOffset.inMinutes / 60.0;

      if (includeGps) {
        final granted = await platform.requestPermissions();
        if (granted) {
          try {
            final loc = await platform.getLocation();
            if (loc != null) {
              lat = loc.latitude;
              lon = loc.longitude;
              alt = loc.altitude;
            }
          } catch (_) {
            // Pertahankan koordinat sebelumnya sebagai cadangan
          }
        }
      }

      await client.sendBatch([
        JwsProtocol.setLatitude(lat),
        JwsProtocol.setLongitude(lon),
        JwsProtocol.setAltitude(alt),
        JwsProtocol.setTimezone(tz),
        JwsProtocol.setDateTime(DateTime.now()),
      ]);
      await syncAll();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> syncRtcTime() async {
    _setBusy(true);
    try {
      await client.sendCommand(JwsProtocol.setDateTime(DateTime.now()));
    } finally {
      _setBusy(false);
    }
  }

  Future<GeoLocationData?> updateGpsCoordinates({
    bool sendToDevice = true,
    bool autoTimezone = false,
  }) async {
    _setBusy(true);
    try {
      final granted = await platform.requestPermissions();
      if (!granted) {
        throw Exception('Izin lokasi ditolak');
      }
      final loc = await platform.getLocation();
      if (loc == null) return null;
      _lastDeclinationDeg = loc.declinationDeg;
      _movedDistanceKm = 0.0;
      final city = await platform.getCityName(loc.latitude, loc.longitude);
      _detectedCity = city.trim().isNotEmpty
          ? city.trim()
          : PrayerCalculator.nearestIndonesianCity(loc.latitude, loc.longitude);
      final tzInfo = PrayerCalculator.detectIndonesiaTimezone(loc.longitude, loc.latitude);
      final nextTz = autoTimezone ? tzInfo.offset : _settings.timezone;
      _settings = _settings.copyWith(
        latitude: loc.latitude,
        longitude: loc.longitude,
        altitude: loc.altitude,
        timezone: nextTz,
      );
      if (sendToDevice && canSync) {
        await client.saveSettings({
          'latitude': loc.latitude,
          'longitude': loc.longitude,
          'altitude': loc.altitude,
          if (autoTimezone) 'zonawaktu': nextTz,
        });
      }
      notifyListeners();
      return loc;
    } finally {
      _setBusy(false);
    }
  }

  /// GPS Multifungsi 1-ketuk: koordinat presisi, auto WIB/WITA/WIT, nama wilayah, deklinasi Kiblat & RTC.
  Future<({GeoLocationData location, String city, String timezoneLabel})?> syncGpsMultifungsi({
    bool autoTimezone = true,
    bool syncRtc = true,
  }) async {
    final loc = await updateGpsCoordinates(
      sendToDevice: true,
      autoTimezone: autoTimezone,
    );
    if (loc == null) return null;
    if (syncRtc && canSync) {
      await client.sendCommand(JwsProtocol.setDateTime(DateTime.now()));
    }
    final tzInfo = PrayerCalculator.detectIndonesiaTimezone(loc.longitude, loc.latitude);
    final label = autoTimezone ? tzInfo.label : 'UTC+${_settings.timezone.toStringAsFixed(0)}';
    return (location: loc, city: _detectedCity, timezoneLabel: label);
  }

  Future<void> setBrightness(int value) async {
    final prev = _settings;
    final clamped = value.clamp(0, 255);
    _settings = _settings.copyWith(brightness: clamped);
    notifyListeners();
    try {
      await client.sendCommand(JwsProtocol.setBrightness(clamped));
    } catch (_) {
      _settings = prev;
      notifyListeners();
      rethrow;
    }
  }

  /// Mengubah mode tata letak panel LED (0..11) secara instan lewat TCP:137 atau HTTP:80.
  Future<void> setDisplayMode(int mode) async {
    final prev = _settings;
    final clamped = mode.clamp(0, 11);
    _settings = _settings.copyWith(displayMode: clamped);
    notifyListeners();
    try {
      await client.sendCommand(JwsProtocol.setDisplayMode(clamped));
    } catch (_) {
      try {
        await client.saveSettings({'display_mode': clamped});
      } catch (_) {
        _settings = prev;
        notifyListeners();
        rethrow;
      }
    }
  }

  /// Mengatur durasi jeda perpindahan antar mode saat Mode Tampilan Otomatis aktif (3..86400 detik).
  Future<void> setAutoModeCycleSeconds(int seconds) async {
    final prev = _settings;
    final clamped = seconds.clamp(3, 86400);
    _settings = _settings.copyWith(autoModeCycleSeconds: clamped);
    notifyListeners();
    try {
      await client.saveSettings({'auto_mode_sec': clamped});
    } catch (_) {
      try {
        await client.sendCommand(JwsProtocol.setAutoModeCycleSeconds(clamped));
      } catch (_) {
        _settings = prev;
        notifyListeners();
        rethrow;
      }
    }
  }

  /// Menyimpan jadwal Mode Malam Otomatis (Mode 4) ke ESP32 via HTTP:80 atau fallback TCP:137.
  Future<void> saveNightSchedule({
    required bool enabled,
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
  }) async {
    final prev = _settings;
    final sh = startHour.clamp(0, 23);
    final sm = startMinute.clamp(0, 59);
    final eh = endHour.clamp(0, 23);
    final em = endMinute.clamp(0, 59);
    _settings = _settings.copyWith(
      nightModeEnabled: enabled,
      nightStartHour: sh,
      nightStartMinute: sm,
      nightEndHour: eh,
      nightEndMinute: em,
    );
    notifyListeners();
    try {
      await client.saveSettings({
        'night_en': enabled ? 1 : 0,
        'night_sh': sh,
        'night_sm': sm,
        'night_eh': eh,
        'night_em': em,
      });
    } catch (_) {
      try {
        await client.sendCommand(
          JwsProtocol.setNightSchedule(
            enabled: enabled,
            startHour: sh,
            startMinute: sm,
            endHour: eh,
            endMinute: em,
          ),
        );
      } catch (_) {
        _settings = prev;
        notifyListeners();
        rethrow;
      }
    }
    try {
      _deviceInfo = await client.fetchInfo();
      notifyListeners();
    } catch (_) {
      // Abaikan bila panel tidak mengembalikan /api/info saat perintah TCP
    }
  }

  /// Menyimpan konfigurasi tema warna panel & ikon bitmap ke ESP32 (HTTP, fallback TCP YTW).
  Future<void> saveTemaWarna(TemaWarnaPanel updated) async {
    _settings = _settings.copyWith(temaWarna: updated);
    notifyListeners();
    try {
      await client.saveSettings({'tema_warna': updated.toJson()});
    } catch (_) {
      for (final preset in TemaWarnaPanel.presets) {
        final cfg = updated.element(preset.key);
        await client.sendCommand(
          JwsProtocol.setTemaWarnaElement(
            target: '${preset.id}',
            mode: cfg.mode,
            color565: cfg.color565,
            delayMs: cfg.delayMs,
          ),
        );
      }
    }
    try {
      _deviceInfo = await client.fetchInfo();
      notifyListeners();
    } catch (_) {
      // Abaikan bila panel tidak mengembalikan /api/info saat perintah TCP
    }
  }

  /// Mengembalikan seluruh warna teks & ikon bitmap ke warna bawaan tiap mode tampilan.
  Future<void> resetTemaWarna() async {
    const def = TemaWarnaPanel();
    _settings = _settings.copyWith(temaWarna: def);
    notifyListeners();
    try {
      await client.saveSettings({'tema_warna': def.toJson()});
    } catch (_) {
      await client.sendCommand(JwsProtocol.resetTemaWarna);
    }
    try {
      _deviceInfo = await client.fetchInfo();
      notifyListeners();
    } catch (_) {
      // Abaikan bila /api/info tidak tersedia setelah TCP reset
    }
  }

  Future<void> togglePower() async {
    await client.sendCommand(JwsProtocol.togglePower);
  }

  Future<void> rebootDevice() async {
    await client.sendCommand(JwsProtocol.reboot);
    client.resetConnectionPool();
    _isConnected = false;
    _isDataLoaded = false;
    notifyListeners();
  }

  /// Mengubah mode boot WiFi ('AP' atau 'STA') pada NVS ESP32 lalu merestart perangkat bila diminta.
  Future<Map<String, dynamic>> switchWifiMode(
    String mode, {
    bool restart = true,
  }) async {
    _setBusy(true);
    try {
      final res = await client.switchWifiMode(mode, restart: restart);
      if (restart) {
        client.resetConnectionPool();
        _isConnected = false;
        _isDataLoaded = false;
        notifyListeners();
      } else {
        await syncAll();
      }
      return res;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> beepTest([int count = 2]) async {
    await client.sendCommand(JwsProtocol.beepTest(count));
  }

  Future<void> savePrayerParams({
    required double timezone,
    required double altitude,
    required int ihyati,
    required int koreksiHijriah,
    required int lamaSholat,
    required int lamaJumat,
    required int kSubuh,
    required int kDzuhur,
    required int kAshar,
    required int kMaghrib,
    required int kIsya,
  }) async {
    _setBusy(true);
    try {
      await client.saveSettings({
        'zonawaktu': timezone,
        'altitude': altitude,
        'ihyati': ihyati,
        'ch': koreksiHijriah,
        'SO': lamaSholat,
        'JM': lamaJumat,
        'k1': kSubuh,
        'k4': kDzuhur,
        'k5': kAshar,
        'k6': kMaghrib,
        'k7': kIsya,
      });
      _settings = _settings.copyWith(
        timezone: timezone,
        altitude: altitude,
        ihyati: ihyati,
        koreksiHijriah: koreksiHijriah,
        lamaSholat: lamaSholat,
        lamaJumat: lamaJumat,
        kSubuh: kSubuh,
        kDzuhur: kDzuhur,
        kAshar: kAshar,
        kMaghrib: kMaghrib,
        kIsya: kIsya,
      );
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  /// Menyimpan seluruh jadwal petugas Jum'at 5 pasaran (Legi..Kliwon) ke controller ESP32.
  Future<void> saveJumatPasaranSchedules(
    Map<String, String> schedules, {
    String? activePasaranRaw,
  }) async {
    _setBusy(true);
    try {
      final payload = <String, dynamic>{
        for (final slot in JumatPasaranSlot.presets)
          slot.key: (schedules[slot.key] ?? '').trim(),
      };
      if (activePasaranRaw != null && activePasaranRaw.trim().isNotEmpty) {
        payload['teks_jumat'] = activePasaranRaw.trim().length > 69
            ? activePasaranRaw.trim().substring(0, 69)
            : activePasaranRaw.trim();
      }
      await client.saveSettings(payload);

      final updatedJumat = Map<String, String>.from(_settings.jumatPasaranSchedules);
      for (final slot in JumatPasaranSlot.presets) {
        updatedJumat[slot.key] = payload[slot.key] as String;
      }
      final updatedMsgs = Map<String, String>.from(_settings.messages);
      if (payload.containsKey('teks_jumat')) {
        updatedMsgs['teks_jumat'] = payload['teks_jumat'] as String;
      }
      _settings = _settings.copyWith(
        messages: updatedMsgs,
        jumatPasaranSchedules: updatedJumat,
      );
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> saveIqomah({
    required int subuh,
    required int dzuhur,
    required int ashar,
    required int maghrib,
    required int isya,
  }) async {
    _setBusy(true);
    try {
      await client.sendBatch([
        JwsProtocol.setIqomahSubuh(subuh),
        JwsProtocol.setIqomahDzuhur(dzuhur),
        JwsProtocol.setIqomahAshar(ashar),
        JwsProtocol.setIqomahMaghrib(maghrib),
        JwsProtocol.setIqomahIsya(isya),
      ]);
      _settings = _settings.copyWith(
        iqomSubuh: subuh,
        iqomDzuhur: dzuhur,
        iqomAshar: ashar,
        iqomMaghrib: maghrib,
        iqomIsya: isya,
      );
      _lastIqomahSaved = DateTime.now();
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> saveMessageSlot(
    MessageSlotDef slot,
    String text,
    MessageStyle style,
  ) async {
    _setBusy(true);
    try {
      final payload = <String, dynamic>{
        slot.jsonKey: text,
        ...style.toSettingsJson(slot.stylePrefix),
      };
      await client.saveSettings(payload);

      final updatedMsgs = Map<String, String>.from(_settings.messages);
      final updatedStyles = Map<String, MessageStyle>.from(_settings.messageStyles);
      updatedMsgs[slot.jsonKey] = text;
      updatedStyles[slot.jsonKey] = style;
      String? nextApSsid;
      if (slot.jsonKey == 'n_masjid' &&
          !_settings.apCustom &&
          _deviceInfo.deviceId.isNotEmpty) {
        nextApSsid = JwsProtocol.buildDefaultApSsid(text, deviceId: _deviceInfo.deviceId);
      }
      _settings = _settings.copyWith(
        messages: updatedMsgs,
        messageStyles: updatedStyles,
        apSsid: nextApSsid,
      );
      if (nextApSsid != null) {
        _deviceInfo = _deviceInfo.copyWith(
          ssid: nextApSsid,
          defaultApSsid: nextApSsid,
        );
      }
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> setBuzzer(bool enabled) async {
    final prev = _settings;
    _settings = _settings.copyWith(buzzer: enabled);
    notifyListeners();
    try {
      await client.sendCommand(JwsProtocol.setBuzzer(enabled));
    } catch (_) {
      _settings = prev;
      notifyListeners();
      rethrow;
    }
  }

  /// Menyimpan konfigurasi Hotspot AP & Router STA lewat controller agar UI & status langsung sinkron.
  Future<Map<String, dynamic>> saveWifiConfiguration({
    required String apSsid,
    required String apPassword,
    required bool hideSsid,
    String? staSsid,
    String? staPassword,
    bool restartNow = false,
    bool apSsidAuto = false,
    bool apPwAuto = false,
  }) async {
    _setBusy(true);
    try {
      final res = await client.saveWifiConfig(
        apSsid: apSsid,
        apPassword: apPassword,
        staSsid: staSsid,
        staPassword: staPassword,
        restartNow: restartNow,
        apSsidAuto: apSsidAuto,
        apPwAuto: apPwAuto,
      );
      if (hideSsid != _settings.hideSsid && !restartNow) {
        await client.saveSystem({'hide_ssid': hideSsid ? 1 : 0});
      }
      final nextMode = res['next_boot_mode']?.toString() ??
          ((staSsid != null && staSsid.trim().isNotEmpty) ? 'STA' : _deviceInfo.nextBootMode);
      _settings = _settings.copyWith(
        apSsid: apSsid,
        apPassword: apPassword,
        hideSsid: hideSsid,
        apCustom: !apSsidAuto,
        apPwCustom: !apPwAuto,
      );
      _deviceInfo = _deviceInfo.copyWith(
        ssid: apSsid,
        apCustom: !apSsidAuto,
        apPwCustom: !apPwAuto,
        staSsid: (staSsid != null && staSsid.trim().isNotEmpty) ? staSsid.trim() : null,
        nextBootMode: nextMode,
      );
      if (restartNow) {
        client.resetConnectionPool();
        _isConnected = false;
        _isDataLoaded = false;
        notifyListeners();
      } else {
        await syncAll();
      }
      return res;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> saveHardwarePanel({
    required bool buzzer,
    required int pcbConfig,
    required bool useDefaultPcb,
    required int width,
    required int height,
    required int count,
    required int scan,
    required int driver,
    int? cols,
    int? rows,
    int chain = 0,
    JwsPinoutConfig? pins,
  }) async {
    if (pcbConfig == 5 && pins != null) {
      final err = pins.validate(strictConflict: true);
      if (err != null) {
        throw FormatException(err);
      }
    }
    final effCols = (cols ?? count).clamp(1, 6);
    final effRows = (rows ?? 1).clamp(1, 6);
    final effCount = (effCols * effRows).clamp(1, 36);
    final effChain = chain.clamp(0, 8);
    final geomBerubah = width != _settings.panelWidth ||
        height != _settings.panelHeight ||
        effCols != _settings.panelCols ||
        effRows != _settings.panelRows ||
        scan != _settings.panelScan ||
        driver != _settings.panelDriver ||
        effChain != _settings.panelChain ||
        (_deviceInfo.deviceId.isNotEmpty &&
            (width != _deviceInfo.panelWidth ||
                height != _deviceInfo.panelHeight ||
                effCols != _deviceInfo.panelCols ||
                effRows != _deviceInfo.panelRows ||
                scan != _deviceInfo.panelScan ||
                driver != _deviceInfo.panelDriver ||
                effChain != _deviceInfo.panelChain));

    final curPcb = _deviceInfo.deviceId.isNotEmpty
        ? _deviceInfo.pcbConfig
        : _settings.pcbConfig;
    final pcbBerubah = pcbConfig != curPcb ||
        (pcbConfig == 5 &&
            pins != null &&
            jsonEncode(pins.toJson()) != jsonEncode(_settings.pins.toJson()));

    _setBusy(true);
    try {
      // Hanya kirim /api/settings bila lisensi aktif; endpoint sistem mengizinkan setel panel pra-aktivasi
      if (_deviceInfo.isLicensed) {
        await client.saveSettings({'buzzer': buzzer ? 1 : 0});
      }
      final sysPayload = <String, dynamic>{
        'pcb_config': pcbConfig,
        'use_default': useDefaultPcb ? 1 : 0,
        'panel_width': width,
        'panel_height': height,
        'panel_cols': effCols,
        'panel_rows': effRows,
        'panel_count': effCount,
        'panel_scan': scan,
        'panel_driver': driver,
        'panel_chain': effChain,
      };
      if (pcbConfig == 5 && pins != null) {
        sysPayload['pins'] = pins.toJson();
      }
      await client.saveSystem(sysPayload);
      if (geomBerubah || pcbBerubah) {
        _panelVerifiedSig = '';
        await _prefs.remove(_panelVerifiedKey);
      }
      _settings = _settings.copyWith(
        buzzer: buzzer,
        pcbConfig: pcbConfig,
        pins: pcbConfig == 5 && pins != null
            ? pins
            : JwsPinoutConfig.preset(pcbConfig),
        panelWidth: width,
        panelHeight: height,
        panelCols: effCols,
        panelRows: effRows,
        panelCount: effCount,
        panelScan: scan,
        panelDriver: driver,
        panelChain: effChain,
      );
      final resetLisensi = (geomBerubah || pcbBerubah) && _deviceInfo.isLicensed;
      _deviceInfo = _deviceInfo.copyWith(
        pcbConfig: pcbConfig,
        panelWidth: width,
        panelHeight: height,
        panelCols: effCols,
        panelRows: effRows,
        panelCount: effCount,
        panelScan: scan,
        panelDriver: driver,
        panelChain: effChain,
        isLicensed: resetLisensi ? false : _deviceInfo.isLicensed,
        licenseTier: resetLisensi ? 'NONE' : _deviceInfo.licenseTier,
        licEpoch: resetLisensi ? (_deviceInfo.licEpoch + 1) : _deviceInfo.licEpoch,
      );
      // POST /api/system selalu merestart ESP32 (600ms); bersihkan sesi koneksi agar rekoneksi sinkron ulang
      client.resetConnectionPool();
      _isConnected = false;
      _isDataLoaded = false;
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  /// Mengekspor konfigurasi JWS ke JSON string (ambil langsung dari ESP32 jika tersambung).
  Future<String> exportConfigJsonString() async {
    Map<String, dynamic> map;
    if (canSync) {
      try {
        map = await client.fetchRawConfig();
      } catch (_) {
        map = _settings.toConfigJson(
          audio: _audio,
          staSsid: _deviceInfo.staSsid,
          cloudUrl: _deviceInfo.cloudUrl.isNotEmpty ? _deviceInfo.cloudUrl : _portalUrl,
          autoOta: _deviceInfo.autoOta,
        );
      }
    } else {
      map = _settings.toConfigJson(
        audio: _audio,
        staSsid: _deviceInfo.staSsid,
        cloudUrl: _deviceInfo.cloudUrl.isNotEmpty ? _deviceInfo.cloudUrl : _portalUrl,
        autoOta: _deviceInfo.autoOta,
      );
    }
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  /// Menyimpan berkas JSON konfigurasi ke penyimpanan HP via Android Storage Access Framework.
  Future<bool> saveConfigToPhoneFile(String fileName, String jsonContent) {
    return platform.saveConfigJson(fileName, jsonContent);
  }

  /// Membaca berkas JSON konfigurasi dari penyimpanan HP melalui PlatformBridge.
  Future<Map<String, dynamic>?> pickConfigFromPhoneFile() async {
    final raw = await platform.pickConfigJsonString();
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Berkas JSON harus berupa objek konfigurasi JWS');
    }
    return decoded;
  }

  /// Mengirim paket konfigurasi (impor File Config atau Setup Awal 1-Langkah) ke ESP32.
  Future<bool> importConfigBundle(Map<String, dynamic> config) async {
    final pcb = (config['pcb_config'] as num?)?.toInt();
    if (config['pins'] is Map) {
      final parsedPins = JwsPinoutConfig.fromJson(
        (config['pins'] as Map).cast<String, dynamic>(),
        fallbackPcb: (pcb != null && pcb <= 4) ? pcb : 1,
      );
      final err = parsedPins.validate(strictConflict: pcb == null || pcb == 5);
      if (err != null) {
        throw FormatException(err);
      }
    }
    _setBusy(true);
    try {
      final res = await client.importConfigJson(config);
      final restarting = res['restart'] == true;
      if (!restarting) {
        await syncAll();
      }
      return restarting;
    } finally {
      _setBusy(false);
    }
  }

  /// Menerapkan seluruh konfigurasi Setup Awal dalam satu permintaan transaksi.
  Future<bool> applyInitialSetupBundle({
    required String masjidName,
    required String apSsid,
    required String apPassword,
    required bool hideSsid,
    String? staSsid,
    String? staPassword,
    required bool buzzer,
    required int pcbConfig,
    required bool useDefaultPcb,
    required JwsPinoutConfig pins,
    required int panelWidth,
    required int panelHeight,
    required int panelCount,
    required int panelScan,
    required int panelDriver,
    int panelCols = 2,
    int panelRows = 1,
    int panelChain = 0,
    String? cloudUrl,
    bool? apSsidAuto,
  }) {
    final effCols = panelCols.clamp(1, 6);
    final effRows = panelRows.clamp(1, 6);
    final payload = <String, dynamic>{
      if (masjidName.trim().isNotEmpty) 'n_masjid': masjidName.trim(),
      'ssid': apSsid.trim(),
      'password': apPassword,
      if (apSsidAuto != null) 'ap_ssid_auto': apSsidAuto ? 1 : 0,
      'hide_ssid': hideSsid ? 1 : 0,
      if (staSsid != null && staSsid.trim().isNotEmpty) 'sta_ssid': staSsid.trim(),
      if (staSsid != null && staSsid.trim().isNotEmpty) 'sta_pw': staPassword ?? '',
      'buzzer': buzzer ? 1 : 0,
      'pcb_config': pcbConfig,
      'use_default': useDefaultPcb ? 1 : 0,
      if (pcbConfig == 5) 'pins': pins.toJson(),
      'panel_width': panelWidth.clamp(8, 255),
      'panel_height': panelHeight.clamp(8, 255),
      'panel_cols': effCols,
      'panel_rows': effRows,
      'panel_count': (effCols * effRows).clamp(1, 36),
      'panel_scan': panelScan.clamp(0, 4),
      'panel_driver': panelDriver.clamp(0, 3),
      'panel_chain': panelChain.clamp(0, 8),
      if (cloudUrl != null && cloudUrl.trim().isNotEmpty) 'cloud_url': cloudUrl.trim(),
    };
    return importConfigBundle(payload);
  }

  Future<void> playAudioTrack(
    int track, {
    int folder = 0,
    int volume = 0,
    bool loop = false,
  }) async {
    final prevInfo = _deviceInfo;
    final clampedTrk = track.clamp(1, 255);
    final clampedFld = folder.clamp(0, 99);
    final clampedVol = volume.clamp(0, 30);
    _deviceInfo = _deviceInfo.copyWith(
      audioState: 10,
      audioFolder: clampedFld,
      audioTrack: clampedTrk,
      relayOn: true,
      audioLoop: loop,
      audioPaused: false,
      audioVol: clampedVol > 0 ? clampedVol : _audio.volume,
    );
    notifyListeners();
    try {
      await client.sendCommand(
        JwsProtocol.playTrack(clampedTrk, folder: clampedFld, vol: clampedVol, loop: loop),
      );
    } catch (_) {
      try {
        await client.playTrackHttp(clampedTrk, folder: clampedFld, vol: clampedVol, loop: loop);
      } catch (_) {
        _deviceInfo = prevInfo;
        notifyListeners();
        rethrow;
      }
    }
  }

  Future<void> stopAudioTrack() async {
    final prevInfo = _deviceInfo;
    _deviceInfo = _deviceInfo.copyWith(audioState: 0, audioTrack: 0, relayOn: false);
    notifyListeners();
    try {
      await client.sendCommand(JwsProtocol.stopTrack);
    } catch (_) {
      try {
        await client.stopTrackHttp();
      } catch (_) {
        _deviceInfo = prevInfo;
        notifyListeners();
        rethrow;
      }
    }
  }

  /// Mengendalikan uji Relay amplifier (langsung via GPIO relay atau via play/stop BUSY DFPlayer pada PCB A).
  Future<void> setRelayTest(bool on) async {
    final prevInfo = _deviceInfo;
    final viaBusy = _settings.pins.relay == -1;
    _deviceInfo = _deviceInfo.copyWith(
      relayOn: on,
      audioState: viaBusy ? (on ? 10 : 0) : _deviceInfo.audioState,
      audioTrack: viaBusy ? (on ? 1 : 0) : _deviceInfo.audioTrack,
    );
    notifyListeners();
    try {
      await client.sendCommand(JwsProtocol.setRelay(on));
    } catch (_) {
      try {
        await client.setRelayHttp(on);
      } catch (_) {
        _deviceInfo = prevInfo;
        notifyListeners();
        rethrow;
      }
    }
  }

  Future<void> setAudioVolume(int vol, {bool temporary = false}) async {
    final prevAudio = _audio;
    final prevInfo = _deviceInfo;
    final clamped = vol.clamp(0, 30);
    if (!temporary) {
      _audio = _audio.copyWith(volume: clamped);
    }
    _deviceInfo = _deviceInfo.copyWith(audioVol: clamped);
    notifyListeners();
    try {
      await client.sendCommand(
        JwsProtocol.setVolume(clamped, temporary: temporary),
      );
    } catch (_) {
      try {
        await client.setVolumeHttp(clamped, temporary: temporary);
      } catch (_) {
        _audio = prevAudio;
        _deviceInfo = prevInfo;
        notifyListeners();
        rethrow;
      }
    }
  }

  /// Mengubah Equalizer DFPlayer secara real-time (0=Normal..5=Bass).
  Future<void> setAudioEq(int eq) async {
    final prevAudio = _audio;
    final prevInfo = _deviceInfo;
    final clamped = eq.clamp(0, 5);
    _audio = _audio.copyWith(eq: clamped);
    _deviceInfo = _deviceInfo.copyWith(audioEq: clamped);
    notifyListeners();
    try {
      await client.sendCommand(JwsProtocol.setEqualizer(clamped));
    } catch (_) {
      try {
        await client.setVolumeHttp(_audio.volume, eq: clamped);
      } catch (_) {
        _audio = prevAudio;
        _deviceInfo = prevInfo;
        notifyListeners();
        rethrow;
      }
    }
  }

  /// Mengirim kendali pemutaran DFPlayer real-time (jeda, lanjut, berikutnya, sebelumnya, ulang, bisu).
  Future<void> controlAudioPlayback({
    required int cmd,
    required String httpCmd,
    int param = 0,
  }) async {
    final prevInfo = _deviceInfo;
    if (cmd == 0) {
      _deviceInfo = _deviceInfo.copyWith(audioPaused: false);
    } else if (cmd == 1) {
      _deviceInfo = _deviceInfo.copyWith(audioPaused: true);
    } else if (cmd == 4) {
      _deviceInfo = _deviceInfo.copyWith(audioLoop: param != 0);
    } else if (cmd == 5) {
      _deviceInfo = _deviceInfo.copyWith(
        audioVol: param != 0 ? 0 : _audio.volume,
      );
    }
    notifyListeners();
    try {
      await client.sendCommand(JwsProtocol.controlPlayback(cmd, param));
    } catch (_) {
      try {
        await client.playbackCmdHttp(httpCmd);
      } catch (_) {
        _deviceInfo = prevInfo;
        notifyListeners();
        rethrow;
      }
    }
  }

  /// Menyimpan flag perilaku audio (Soft-Start & mode malam) langsung ke ESP32.
  Future<void> saveAudioFlagsLive(int audioFlags) async {
    final prevAudio = _audio;
    final clamped = audioFlags.clamp(0, 7);
    _audio = _audio.copyWith(audioFlags: clamped);
    notifyListeners();
    try {
      await client.setVolumeHttp(_audio.volume, audioFlags: clamped);
    } catch (_) {
      _audio = prevAudio;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> saveAudioSettings(JwsAudioSettings updated) async {
    _setBusy(true);
    try {
      try {
        await client.saveAudio(updated);
      } catch (_) {
        await client.sendCommand(
          JwsProtocol.setJumatQoriSchedule(
            mode: updated.jfMode,
            trackStart: updated.jfTrk,
            trackEnd: updated.jfTrkEnd,
            leadMinutes: updated.jfLeadMin,
            fixedHour: updated.jfFixHour,
            fixedMinute: updated.jfFixMinute,
            stopHour: updated.jfStopHour,
            stopMinute: updated.jfStopMinute,
            fixedAdhan: updated.jfFixAdhan,
            loopPlayback: updated.jfLoop,
            jfVol: updated.jfVol,
          ),
        );
      }
      _audio = updated;
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> setPortalUrl(String url) async {
    final clean = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (clean.isEmpty) return;
    _portalUrl = clean;
    await _prefs.setString(_portalUrlKey, clean);
    _portalUrlHistory = [
      clean,
      ..._portalUrlHistory.where((u) => u != clean),
    ].take(4).toList();
    await _prefs.setStringList(_portalUrlHistoryKey, _portalUrlHistory);
    notifyListeners();
  }

  Future<PortalManifest> checkPortalUpdates() async {
    _setBusy(true);
    try {
      await platform.unbindWifi();
      final manifest = await client.fetchPortalManifest(_portalUrl);
      _portalManifest = manifest;
      notifyListeners();
      return manifest;
    } finally {
      _setBusy(false);
    }
  }

  /// Mengautentikasi akun Portal Web (Cloudflare) dan mengembalikan payload respons server.
  Future<Map<String, dynamic>> loginPortalAccount(
    String email,
    String password,
  ) async {
    _setBusy(true);
    try {
      await platform.unbindWifi();
      final res = await client.loginPortal(
        portalUrl: _portalUrl,
        email: email,
        password: password,
      );
      _portalToken = res['token']?.toString();
      final userMap = res['user'] as Map?;
      _portalEmail =
          userMap?['email']?.toString() ?? res['email']?.toString() ?? email.trim();
      if (_portalToken != null) {
        await _prefs.setString(_portalTokenKey, _portalToken!);
        await _prefs.setString(_portalEmailKey, _portalEmail!);
      }
      notifyListeners();
      return res;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> logoutPortalAccount() async {
    _portalToken = null;
    _portalEmail = null;
    await _prefs.remove(_portalTokenKey);
    await _prefs.remove(_portalEmailKey);
    notifyListeners();
  }

  /// Membandingkan versi APK remote Portal Web dengan aplikasi yang sedang terpasang.
  static bool isRemoteAppNewer({
    required String localVersion,
    required int localCode,
    required PortalReleaseSummary remote,
  }) {
    if (remote.versionCode > localCode) return true;
    List<int> parseSemver(String raw) {
      final clean = raw.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
      return clean.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    }

    final a = parseSemver(localVersion);
    final b = parseSemver(remote.version);
    for (int i = 0; i < 3; i++) {
      final va = i < a.length ? a[i] : 0;
      final vb = i < b.length ? b[i] : 0;
      if (vb != va) return vb > va;
    }
    return false;
  }

  /// Menyelesaikan URL unduhan Portal (APK/Firmware) agar mengikuti host konfigurasi user.
  String resolvePortalDownloadUrl(String rawUrl, String fallbackPath) {
    var base = _portalUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (!base.startsWith('http://') && !base.startsWith('https://')) {
      base = 'https://$base';
    }
    final raw = rawUrl.trim();
    if (raw.isEmpty || raw.startsWith('/')) {
      return '$base${raw.isEmpty ? fallbackPath : raw}';
    }
    final uri = Uri.tryParse(raw);
    final baseUri = Uri.tryParse(base);
    if (uri != null &&
        baseUri != null &&
        (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
        baseUri.host != uri.host) {
      return uri
          .replace(scheme: baseUri.scheme, host: baseUri.host, port: baseUri.port)
          .toString();
    }
    return raw;
  }

  /// Menyelesaikan URL unduhan APK agar selalu mengikuti host Portal Web yang dikonfigurasi user.
  String resolvePortalAppDownloadUrl(PortalReleaseSummary app) =>
      resolvePortalDownloadUrl(app.downloadUrl, '/api/public/download/app/${app.id}');

  /// Mengunduh APK terbaru langsung dari server Portal Web, cek SHA-256, lalu pasang via Android Installer.
  Future<String> downloadAndInstallAppUpdate(
    void Function(double progress) onProgress,
  ) async {
    _setBusy(true);
    try {
      await platform.unbindWifi();
      final manifest = _portalManifest ?? await client.fetchPortalManifest(_portalUrl);
      _portalManifest = manifest;
      final latestApp = manifest.latestApp;
      if (latestApp == null) {
        throw const FormatException('Belum ada rilis APK tersedia di server Portal');
      }

      final nativeCacheDir = await platform.getUpdateCacheDir();
      final updateDir = Directory(
        (nativeCacheDir != null && nativeCacheDir.isNotEmpty)
            ? nativeCacheDir
            : '${Directory.systemTemp.path}/updates',
      );
      if (!updateDir.existsSync()) {
        await updateDir.create(recursive: true);
      } else {
        // Bersihkan paket APK lama agar penyimpanan tetap lega
        for (final entry in updateDir.listSync()) {
          if (entry is File && entry.path.endsWith('.apk')) {
            try {
              await entry.delete();
            } catch (_) {}
          }
        }
      }
      final safeVer = latestApp.version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      final outPath = '${updateDir.path}/jws_update_$safeVer.apk';
      final url = resolvePortalAppDownloadUrl(latestApp);

      final file = await client.downloadPortalBinary(
        url: url,
        savePath: outPath,
        onProgress: onProgress,
      );
      if (latestApp.sha256.isNotEmpty) {
        final digest = (await sha256.bind(file.openRead()).first).toString();
        if (digest.toLowerCase() != latestApp.sha256.toLowerCase()) {
          await file.delete();
          throw const FormatException('Checksum SHA-256 berkas APK tidak cocok');
        }
      }
      return await platform.installApkFile(file.path);
    } finally {
      _setBusy(false);
    }
  }

  /// Mengunduh kapsul firmware terenkripsi (.jwspkg) via internet ke brankas internal privat aplikasi.
  Future<void> downloadPortalFirmwareToCache(
    PortalReleaseSummary fw,
    void Function(double progress) onProgress,
  ) async {
    _setBusy(true);
    try {
      await platform.unbindWifi();
      final vaultRoot = await platform.getFirmwareVaultDir();
      final vaultDir = Directory(
        (vaultRoot != null && vaultRoot.isNotEmpty)
            ? vaultRoot
            : '${Directory.systemTemp.path}/fw_vault',
      );
      if (!vaultDir.existsSync()) {
        await vaultDir.create(recursive: true);
      } else {
        for (final entry in vaultDir.listSync()) {
          if (entry is File &&
              (entry.path.endsWith('.bin') || entry.path.endsWith('.tmp'))) {
            try {
              await entry.delete();
            } catch (_) {}
          }
        }
      }

      final baseUrl = resolvePortalDownloadUrl(
        fw.downloadUrl,
        '/api/public/download/firmware/${fw.id}',
      );
      final sep = baseUrl.contains('?') ? '&' : '?';
      final urlWithDevice = _deviceInfo.deviceId.isNotEmpty
          ? '$baseUrl${sep}deviceId=${Uri.encodeQueryComponent(_deviceInfo.deviceId)}'
          : baseUrl;

      final tmpPath = '${vaultDir.path}/ota_capsule.jwspkg.tmp';
      final finalPath = '${vaultDir.path}/ota_capsule.jwspkg';
      final tmpFile = await client.downloadPortalBinary(
        url: urlWithDevice,
        savePath: tmpPath,
        onProgress: onProgress,
        bearerToken: _portalToken,
      );

      final bytes = await tmpFile.readAsBytes();
      try {
        if (fw.sha256.isNotEmpty) {
          final digest = sha256.convert(bytes).toString();
          if (digest.toLowerCase() != fw.sha256.toLowerCase()) {
            throw const FormatException('Checksum SHA-256 kapsul firmware tidak cocok');
          }
        }
        final capsuleInfo = JwsProtocol.verifyFirmwareCapsule(bytes);
        final dstFile = File(finalPath);
        if (dstFile.existsSync()) {
          await dstFile.delete();
        }
        await tmpFile.rename(finalPath);

        _cachedFirmwarePath = finalPath;
        _cachedFirmwareVersion = capsuleInfo.version.isNotEmpty ? capsuleInfo.version : fw.version;
        _cachedFirmwareVersionCode = capsuleInfo.versionCode;
        _cachedFirmwarePcbMask = capsuleInfo.pcbMask;
        _cachedFirmwareSha256 = capsuleInfo.capsuleSha256;

        await _prefs.setString(_cachedFwPathKey, finalPath);
        await _prefs.setString(_cachedFwVerKey, _cachedFirmwareVersion!);
        await _prefs.setInt(_cachedFwCodeKey, capsuleInfo.versionCode);
        await _prefs.setInt(_cachedFwPcbKey, capsuleInfo.pcbMask);
        await _prefs.setString(_cachedFwShaKey, capsuleInfo.capsuleSha256);
        notifyListeners();
      } catch (e) {
        if (tmpFile.existsSync()) {
          await tmpFile.delete();
        }
        rethrow;
      }
    } finally {
      _setBusy(false);
    }
  }

  /// Menghapus kapsul firmware tersimpan dari brankas privat aplikasi.
  Future<void> clearCachedFirmwareVault() async {
    if (_cachedFirmwarePath != null) {
      final f = File(_cachedFirmwarePath!);
      if (f.existsSync()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    _cachedFirmwarePath = null;
    _cachedFirmwareVersion = null;
    _cachedFirmwareVersionCode = null;
    _cachedFirmwarePcbMask = 0;
    _cachedFirmwareSha256 = null;
    await _prefs.remove(_cachedFwPathKey);
    await _prefs.remove(_cachedFwVerKey);
    await _prefs.remove(_cachedFwCodeKey);
    await _prefs.remove(_cachedFwPcbKey);
    await _prefs.remove(_cachedFwShaKey);
    notifyListeners();
  }

  /// Memvalidasi brankas kapsul .jwspkg dan mengalirkan ke ESP32 setelah tersambung & teraktivasi.
  Future<void> uploadCachedFirmwareOta(
    void Function(double progress) onProgress,
  ) async {
    final path = _cachedFirmwarePath;
    if (path == null) {
      throw const FormatException('Belum ada kapsul firmware di brankas aplikasi');
    }
    final file = File(path);
    if (!file.existsSync()) {
      await clearCachedFirmwareVault();
      throw const FormatException('Kapsul firmware di brankas tidak ditemukan');
    }
    if (!_isConnected || !_isDataLoaded || !_deviceInfo.isLicensed) {
      throw const FormatException(
        'Perangkat JWS harus tersambung dan memiliki lisensi aktif sebelum flash',
      );
    }
    final bytes = await file.readAsBytes();
    final capsule = JwsProtocol.verifyFirmwareCapsule(bytes);
    if (!capsule.compatibleWithPcb(_deviceInfo.pcbConfig)) {
      throw FormatException(
        'Kapsul firmware untuk PCB Tipe ${capsule.pcbMask} tidak cocok dengan perangkat (PCB ${_deviceInfo.pcbConfig})',
      );
    }

    _setBusy(true);
    try {
      await client.uploadOta(binFile: file, onProgress: onProgress);
    } finally {
      _setBusy(false);
    }
  }

  Future<void> saveEspCloudConfig({
    required String cloudUrl,
    required bool autoOta,
  }) async {
    _setBusy(true);
    try {
      await client.saveCloudConfig(cloudUrl: cloudUrl, autoOta: autoOta);
      await syncAll();
    } finally {
      _setBusy(false);
    }
  }

  Future<String> triggerEspCloudOta() async {
    _setBusy(true);
    try {
      return await client.triggerCloudOta();
    } finally {
      _setBusy(false);
    }
  }

  Future<Map<String, dynamic>> activateDeviceLicense(String code) async {
    _setBusy(true);
    try {
      final res = await client.activateDevice(code);
      await syncAll();
      return res;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> pushSnapshotToPortal() async {
    _setBusy(true);
    try {
      await client.syncDeviceWithPortal(
        portalUrl: _portalUrl,
        payload: {
          'deviceId': _deviceInfo.deviceId.isNotEmpty ? _deviceInfo.deviceId : 'JWS-ANDROID',
          'name': _settings.messages['n_masjid']?.isNotEmpty == true
              ? _settings.messages['n_masjid']
              : 'JWS Al-JANNAH',
          'firmwareVersion': _deviceInfo.version,
          'appVersion': '$_appVersion+$_appVersionCode',
          'pcbType': _settings.pcbConfig,
          'panelWidth': _settings.panelWidth,
          'panelHeight': _settings.panelHeight,
          'panelCols': _settings.panelCols,
          'panelRows': _settings.panelRows,
          'licenseEpoch': _deviceInfo.licEpoch,
          'ipAddress': _ipAddress,
          'updatedBy': 'android',
          'settingsSnapshot': {
            'kecerahan': _settings.brightness,
            'display_mode': _settings.displayMode,
            'iqom1': _settings.iqomSubuh,
            'iqom4': _settings.iqomDzuhur,
            'iqom5': _settings.iqomAshar,
            'iqom6': _settings.iqomMaghrib,
            'iqom7': _settings.iqomIsya,
          },
        },
      );
    } finally {
      _setBusy(false);
    }
  }

  void _setBusy(bool value) {
    _isBusy = value;
    notifyListeners();
  }

  @override
  void dispose() {
    client.dispose();
    super.dispose();
  }
}
