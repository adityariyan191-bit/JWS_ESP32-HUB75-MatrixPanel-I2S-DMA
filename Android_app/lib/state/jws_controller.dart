import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/jws_models.dart';
import '../services/jws_client.dart';
import '../services/jws_protocol.dart';
import '../services/platform_bridge.dart';

class JwsController extends ChangeNotifier {
  static const String _ipKey = 'jws_ip_address';
  static const String _portKey = 'jws_tcp_port';
  static const String _wifiPwKey = 'jws_wifi_passwords';
  static const String _portalUrlKey = 'jws_portal_url';
  static const String _portalTokenKey = 'jws_portal_token';
  static const String _portalEmailKey = 'jws_portal_email';
  static const String _cachedFwPathKey = 'jws_cached_fw_path';
  static const String _cachedFwVerKey = 'jws_cached_fw_ver';

  final SharedPreferences _prefs;
  final PlatformBridge platform;
  final JwsClient client;

  String _ipAddress = JwsProtocol.defaultIp;
  int _port = JwsProtocol.defaultPort;
  String _portalUrl = 'https://jws.aljannah.my.id';
  String? _portalToken;
  String? _portalEmail;
  String? _cachedFirmwarePath;
  String? _cachedFirmwareVersion;
  PortalManifest? _portalManifest;
  Map<String, String> _savedWifiPasswords = {};

  bool _isWifiConnected = false;
  String? _connectedSsid;
  bool _isConnected = false;
  bool _isDataLoaded = false;
  bool _isBusy = false;
  String? _lastError;
  DateTime? _lastIqomahSaved;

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
  }

  String get ipAddress => _ipAddress;
  int get port => _port;
  String get portalUrl => _portalUrl;
  String? get portalToken => _portalToken;
  String? get portalEmail => _portalEmail;
  bool get isPortalLoggedIn => _portalToken != null && _portalToken!.isNotEmpty;
  String? get cachedFirmwarePath => _cachedFirmwarePath;
  String? get cachedFirmwareVersion => _cachedFirmwareVersion;
  PortalManifest? get portalManifest => _portalManifest;
  Map<String, String> get savedWifiPasswords => Map.unmodifiable(_savedWifiPasswords);
  bool get isWifiConnected => _isWifiConnected;
  String? get connectedSsid => _connectedSsid;
  bool get isConnected => _isConnected;
  bool get isDataLoaded => _isDataLoaded;
  bool get isBusy => _isBusy;
  String? get lastError => _lastError;
  DateTime? get lastIqomahSaved => _lastIqomahSaved;

  JwsSettings get settings => _settings;
  JwsAudioSettings get audio => _audio;
  JwsDeviceInfo get deviceInfo => _deviceInfo;

  bool get canSync => _isWifiConnected || _isConnected;

  Future<void> init() async {
    _ipAddress = _prefs.getString(_ipKey) ?? JwsProtocol.defaultIp;
    _port = _prefs.getInt(_portKey) ?? JwsProtocol.defaultPort;
    _portalUrl = _prefs.getString(_portalUrlKey) ?? 'https://jws.aljannah.my.id';
    _portalToken = _prefs.getString(_portalTokenKey);
    _portalEmail = _prefs.getString(_portalEmailKey);
    _cachedFirmwarePath = _prefs.getString(_cachedFwPathKey);
    _cachedFirmwareVersion = _prefs.getString(_cachedFwVerKey);
    if (_cachedFirmwarePath != null && !File(_cachedFirmwarePath!).existsSync()) {
      _cachedFirmwarePath = null;
      _cachedFirmwareVersion = null;
    }
    client.ip = _ipAddress;
    client.port = _port;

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
    _isWifiConnected = false;
    _connectedSsid = null;
    _isConnected = false;
    _isDataLoaded = false;
    notifyListeners();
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

  Future<List<WifiNetworkItem>> scanPhoneWifi() async {
    final granted = await platform.requestPermissions();
    if (!granted) {
      throw Exception('Izin lokasi diperlukan untuk memindai WiFi');
    }
    return platform.scanWifi(_savedWifiPasswords.keys.toSet());
  }

  Future<bool> connectToControllerWifi(String ssid, String password) async {
    _setBusy(true);
    try {
      final ok = await platform.connectWifi(ssid, password);
      if (ok) {
        if (password.isNotEmpty) {
          await saveWifiPassword(ssid, password);
        }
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
        await syncAll();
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
        await syncAll();
        return foundIp;
      }
      return null;
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> syncAll() async {
    _lastError = null;
    await platform.bindCurrentWifi();
    var anyOk = false;

    try {
      _settings = await client.fetchSettings();
      _isDataLoaded = true;
      anyOk = true;
    } catch (e) {
      _lastError = e.toString();
    }

    try {
      _deviceInfo = await client.fetchInfo();
      anyOk = true;
    } catch (e) {
      _lastError ??= e.toString();
    }

    try {
      _audio = await client.fetchAudio();
    } catch (_) {
      // Opsional pada firmware versi lama
    }

    // Lewati cek TCP ekstra bila HTTP sudah mengonfirmasi ESP32 aktif
    final tcpOk = anyOk ? true : await client.testConnection();
    _isConnected = tcpOk || anyOk;
    if (_isConnected && !_isWifiConnected) {
      _isWifiConnected = true;
    }
    notifyListeners();
    return _isConnected;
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

  Future<GeoLocationData?> updateGpsCoordinates({bool sendToDevice = true}) async {
    _setBusy(true);
    try {
      final granted = await platform.requestPermissions();
      if (!granted) {
        throw Exception('Izin lokasi ditolak');
      }
      final loc = await platform.getLocation();
      if (loc == null) return null;
      _settings = _settings.copyWith(
        latitude: loc.latitude,
        longitude: loc.longitude,
        altitude: loc.altitude,
      );
      if (sendToDevice && canSync) {
        await client.saveSettings({
          'latitude': loc.latitude,
          'longitude': loc.longitude,
          'altitude': loc.altitude,
        });
      }
      notifyListeners();
      return loc;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> setBrightness(int value) async {
    final clamped = value.clamp(0, 255);
    _settings = _settings.copyWith(brightness: clamped);
    notifyListeners();
    await client.sendCommand(JwsProtocol.setBrightness(clamped));
  }

  Future<void> togglePower() async {
    await client.sendCommand(JwsProtocol.togglePower);
  }

  Future<void> rebootDevice() async {
    await client.sendCommand(JwsProtocol.reboot);
    _isConnected = false;
    notifyListeners();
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
      _settings = _settings.copyWith(
        messages: updatedMsgs,
        messageStyles: updatedStyles,
      );
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> setBuzzer(bool enabled) async {
    _settings = _settings.copyWith(buzzer: enabled);
    notifyListeners();
    await client.sendCommand(JwsProtocol.setBuzzer(enabled));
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
  }) async {
    _setBusy(true);
    try {
      await client.saveSettings({'buzzer': buzzer ? 1 : 0});
      await client.saveSystem({
        'pcb_config': pcbConfig,
        'use_default': useDefaultPcb ? 1 : 0,
        'panel_width': width,
        'panel_height': height,
        'panel_count': count,
        'panel_scan': scan,
        'panel_driver': driver,
      });
      _settings = _settings.copyWith(
        buzzer: buzzer,
        pcbConfig: pcbConfig,
        panelWidth: width,
        panelHeight: height,
        panelCount: count,
        panelScan: scan,
        panelDriver: driver,
      );
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> playAudioTrack(int track) async {
    try {
      await client.sendCommand(JwsProtocol.playTrack(track));
    } catch (_) {
      await client.playTrackHttp(track);
    }
  }

  Future<void> stopAudioTrack() async {
    try {
      await client.sendCommand(JwsProtocol.stopTrack);
    } catch (_) {
      await client.stopTrackHttp();
    }
  }

  Future<void> setAudioVolume(int vol) async {
    final clamped = vol.clamp(0, 30);
    _audio = _audio.copyWith(volume: clamped);
    notifyListeners();
    try {
      await client.sendCommand(JwsProtocol.setVolume(clamped));
    } catch (_) {
      await client.setVolumeHttp(clamped);
    }
  }

  Future<void> saveAudioSettings(JwsAudioSettings updated) async {
    _setBusy(true);
    try {
      await client.saveAudio(updated);
      _audio = updated;
      notifyListeners();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> uploadOtaFirmware(
    String filePath,
    void Function(double progress) onProgress,
  ) async {
    _setBusy(true);
    try {
      await client.uploadOta(binFile: File(filePath), onProgress: onProgress);
    } finally {
      _setBusy(false);
    }
  }

  Future<void> setPortalUrl(String url) async {
    final clean = url.trim();
    if (clean.isEmpty) return;
    _portalUrl = clean;
    await _prefs.setString(_portalUrlKey, clean);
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

  Future<void> downloadPortalFirmwareToCache(
    PortalReleaseSummary fw,
    void Function(double progress) onProgress,
  ) async {
    _setBusy(true);
    try {
      final outPath = '${Directory.systemTemp.path}/jws_portal_${fw.version}.bin';
      final sep = fw.downloadUrl.contains('?') ? '&' : '?';
      final urlWithDevice = _deviceInfo.deviceId.isNotEmpty
          ? '${fw.downloadUrl}${sep}deviceId=${Uri.encodeQueryComponent(_deviceInfo.deviceId)}'
          : fw.downloadUrl;
      final file = await client.downloadPortalBinary(
        url: urlWithDevice,
        savePath: outPath,
        onProgress: onProgress,
        bearerToken: _portalToken,
      );
      if (fw.sha256.isNotEmpty) {
        final digest = sha256.convert(await file.readAsBytes()).toString();
        if (digest.toLowerCase() != fw.sha256.toLowerCase()) {
          await file.delete();
          throw const FormatException('Checksum SHA-256 firmware tidak cocok');
        }
      }
      _cachedFirmwarePath = file.path;
      _cachedFirmwareVersion = fw.version;
      await _prefs.setString(_cachedFwPathKey, file.path);
      await _prefs.setString(_cachedFwVerKey, fw.version);
      notifyListeners();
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
          'appVersion': '1.1.0+2',
          'pcbType': _settings.pcbConfig,
          'ipAddress': _ipAddress,
          'updatedBy': 'android',
          'settingsSnapshot': {
            'kecerahan': _settings.brightness,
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
