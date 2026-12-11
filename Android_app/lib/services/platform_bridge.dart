import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../models/jws_models.dart';

class PickedBinFile {
  final String path;
  final String name;
  final int size;

  const PickedBinFile({
    required this.path,
    required this.name,
    required this.size,
  });
}

class GeoLocationData {
  final double latitude;
  final double longitude;
  final double altitude;
  final double declinationDeg;
  final double accuracyMeters;

  const GeoLocationData({
    required this.latitude,
    required this.longitude,
    this.altitude = 10.0,
    this.declinationDeg = 0.0,
    this.accuracyMeters = 0.0,
  });
}

class PlatformBridge {
  static const MethodChannel _method = MethodChannel('com.albarokah.jws/platform');
  static const EventChannel _compass = EventChannel('com.albarokah.jws/compass');

  VoidCallback? onWifiLost;
  void Function(String? ssid)? onWifiAvailable;
  VoidCallback? onAppResumed;

  PlatformBridge() {
    _method.setMethodCallHandler((call) async {
      if (call.method == 'onWifiLost') {
        onWifiLost?.call();
      } else if (call.method == 'onWifiAvailable') {
        onWifiAvailable?.call(call.arguments?.toString());
      } else if (call.method == 'onAppResumed') {
        onAppResumed?.call();
      }
    });
  }

  Future<bool> hasLocationPermission() async {
    try {
      return await _method.invokeMethod<bool>('hasLocationPermission') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestPermissions() async {
    try {
      return await _method.invokeMethod<bool>('requestPermissions') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<List<WifiNetworkItem>> scanWifi(Set<String> savedSsids) async {
    final raw = await _method.invokeMethod<List<dynamic>>('scanWifi') ?? const [];
    return raw
        .whereType<Map>()
        .map((m) {
          final ssid = m['ssid']?.toString() ?? '';
          return WifiNetworkItem.fromMap(m, isSaved: savedSsids.contains(ssid));
        })
        .where((item) => item.ssid.trim().isNotEmpty)
        .toList();
  }

  Future<bool> connectWifi(String ssid, String password) async {
    return await _method.invokeMethod<bool>('connectWifi', {
          'ssid': ssid,
          'password': password,
        }) ??
        false;
  }

  Future<bool> bindCurrentWifi() async {
    try {
      return await _method.invokeMethod<bool>('bindCurrentWifi') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> unbindWifi() async {
    try {
      await _method.invokeMethod<void>('unbindWifi');
    } on MissingPluginException {
      // Abaikan pada platform selain Android yang tidak mendukung metode ini
    }
  }

  Future<String?> getCurrentSsid() async {
    try {
      return await _method.invokeMethod<String>('getCurrentSsid');
    } on MissingPluginException {
      return null;
    }
  }

  Future<String?> discoverJwsIp() async {
    try {
      return await _method.invokeMethod<String>('discoverJws');
    } on MissingPluginException {
      return null;
    }
  }

  Future<GeoLocationData?> getLocation() async {
    final map = await _method.invokeMethod<Map<dynamic, dynamic>>('getLocation');
    if (map == null) return null;
    return GeoLocationData(
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      altitude: (map['altitude'] as num?)?.toDouble() ?? 10.0,
      declinationDeg: (map['declinationDeg'] as num?)?.toDouble() ?? 0.0,
      accuracyMeters: (map['accuracy'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Mendapatkan nama kota/wilayah dari koordinat via Android Geocoder (kosong bila luring).
  Future<String> getCityName(double latitude, double longitude) async {
    try {
      return await _method.invokeMethod<String>('getCityName', {
            'latitude': latitude,
            'longitude': longitude,
          }) ??
          '';
    } on MissingPluginException {
      return '';
    }
  }

  Future<PickedBinFile?> pickBinFile() async {
    final map = await _method.invokeMethod<Map<dynamic, dynamic>>('pickBinFile');
    if (map == null) return null;
    return PickedBinFile(
      path: map['path']?.toString() ?? '',
      name: map['name']?.toString() ?? 'firmware.bin',
      size: (map['size'] as num?)?.toInt() ?? 0,
    );
  }

  /// Memilih berkas teks konfigurasi (.json) maksimal 256 KB via pemilih dokumen sistem.
  Future<String?> pickConfigJsonString() async {
    final picked = await pickBinFile();
    if (picked == null) return null;
    if (picked.size <= 0 || picked.size > 262144) {
      throw const FormatException('Ukuran berkas config harus antara 1 B hingga 256 KB');
    }
    return File(picked.path).readAsString();
  }

  /// Menyimpan isi JSON konfigurasi JWS ke penyimpanan perangkat via dialog sistem Android.
  Future<bool> saveConfigJson(String fileName, String jsonContent) async {
    try {
      return await _method.invokeMethod<bool>('saveJsonFile', {
            'fileName': fileName,
            'content': jsonContent,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Mengambil versi aplikasi Android terpasang (versionName & versionCode).
  Future<Map<String, dynamic>> getAppVersionInfo() async {
    try {
      final raw = await _method.invokeMethod<Map<dynamic, dynamic>>('getAppVersionInfo');
      if (raw != null) {
        return {
          'versionName': raw['versionName']?.toString() ?? '1.3.40',
          'versionCode': (raw['versionCode'] as num?)?.toInt() ?? 45,
        };
      }
    } on MissingPluginException {
      // Abaikan pada environment tes unit/desktop
    }
    return const {'versionName': '1.3.40', 'versionCode': 45};
  }

  /// Mengambil direktori cache aman untuk menyimpan APK update sesuai FileProvider `<cache-path>`.
  Future<String?> getUpdateCacheDir() async {
    try {
      return await _method.invokeMethod<String>('getUpdateCacheDir');
    } on MissingPluginException {
      return null;
    }
  }

  /// Mengambil brankas internal privat (`filesDir/fw_vault`) khusus kapsul firmware `.jwspkg`.
  Future<String?> getFirmwareVaultDir() async {
    try {
      return await _method.invokeMethod<String>('getFirmwareVaultDir');
    } on MissingPluginException {
      return null;
    }
  }

  /// Meluncurkan installer sistem Android untuk memasang berkas .apk hasil unduhan OTA.
  Future<String> installApkFile(String path) async {
    try {
      return await _method.invokeMethod<String>('installApk', {'path': path}) ?? 'STARTED';
    } on MissingPluginException {
      return 'UNSUPPORTED';
    }
  }

  Future<bool> openUrl(String url) async {
    try {
      return await _method.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Stream<double> compassHeadingStream() {
    return _compass.receiveBroadcastStream().map((e) => (e as num).toDouble());
  }
}
