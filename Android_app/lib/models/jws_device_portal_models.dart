part of 'jws_models.dart';

class JwsDeviceInfo {
  final String version;
  final int versionCode;
  final int uptimeSeconds;
  final int freeHeapBytes;
  final int flashSizeBytes;
  final String ssid;
  final bool apCustom;
  final bool apPwCustom;
  final String defaultApSsid;
  final String staSsid;
  final bool hasWifiCreds;
  final String mode;
  final String nextBootMode;
  final bool staVerified;
  final int switchPin;
  final int pcbConfig;
  final int bootCount;
  final String deviceId;
  final bool isLicensed;
  final String licenseTier;
  final int licEpoch;
  final int panelWidth;
  final int panelHeight;
  final int panelCols;
  final int panelRows;
  final int panelCount;
  final int panelScan;
  final int panelDriver;
  final int panelChain;
  final bool panelDmaFallback;
  final String cloudUrl;
  final bool autoOta;
  final bool staConnected;
  final String hijriStr;
  final String jawaStr;
  final bool nightModeActive;
  final int audioState; // 0=IDLE..10=MANUAL
  final int audioFolder;
  final int audioTrack;
  final int audioVol;
  final int audioEq;
  final bool audioPaused;
  final bool audioLoop;
  final bool relayOn;
  final bool jfActive;

  const JwsDeviceInfo({
    this.version = 'v1.6.0',
    this.versionCode = 160,
    this.uptimeSeconds = 0,
    this.freeHeapBytes = 0,
    this.flashSizeBytes = 0,
    this.ssid = 'AL_JANNAH_JWS',
    this.apCustom = false,
    this.apPwCustom = false,
    this.defaultApSsid = '',
    this.staSsid = '',
    this.hasWifiCreds = false,
    this.mode = 'AP',
    this.nextBootMode = 'AP',
    this.staVerified = false,
    this.switchPin = 34,
    this.pcbConfig = 2,
    this.bootCount = 0,
    this.deviceId = '',
    this.isLicensed = true,
    this.licenseTier = 'PRO',
    this.licEpoch = 1,
    this.panelWidth = 64,
    this.panelHeight = 32,
    this.panelCols = 2,
    this.panelRows = 1,
    this.panelCount = 2,
    this.panelScan = 0,
    this.panelDriver = 0,
    this.panelChain = 0,
    this.panelDmaFallback = false,
    this.cloudUrl = '',
    this.autoOta = false,
    this.staConnected = false,
    this.hijriStr = '',
    this.jawaStr = '',
    this.nightModeActive = false,
    this.audioState = 0,
    this.audioFolder = 0,
    this.audioTrack = 0,
    this.audioVol = 20,
    this.audioEq = 0,
    this.audioPaused = false,
    this.audioLoop = false,
    this.relayOn = false,
    this.jfActive = false,
  });

  String get formattedUptime {
    final h = uptimeSeconds ~/ 3600;
    final m = (uptimeSeconds % 3600) ~/ 60;
    final s = uptimeSeconds % 60;
    return '${h.toString().padLeft(2, '0')}:'
        '${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')}';
  }

  factory JwsDeviceInfo.fromJson(Map<String, dynamic> json) => JwsDeviceInfo(
        version: json['version']?.toString() ?? 'v1.6.0',
        versionCode: (json['version_code'] as num?)?.toInt() ?? 160,
        uptimeSeconds: (json['uptime'] as num?)?.toInt() ?? 0,
        freeHeapBytes: (json['free_heap'] as num?)?.toInt() ?? 0,
        flashSizeBytes: (json['flash_size'] as num?)?.toInt() ?? 0,
        ssid: json['ssid']?.toString() ?? 'AL_JANNAH_JWS',
        apCustom: json['ap_custom'] == true ||
            (json['ap_custom'] is num && (json['ap_custom'] as num).toInt() == 1),
        apPwCustom: json['ap_pw_custom'] == true ||
            (json['ap_pw_custom'] is num && (json['ap_pw_custom'] as num).toInt() == 1),
        defaultApSsid: json['default_ap_ssid']?.toString() ?? '',
        staSsid: json['sta_ssid']?.toString() ?? '',
        hasWifiCreds: json['has_wifi_creds'] == true,
        mode: json['mode']?.toString() ?? 'AP',
        nextBootMode: json['next_boot_mode']?.toString() ??
            ((json['has_wifi_creds'] == true) ? 'STA' : 'AP'),
        staVerified: json['sta_verified'] == true,
        switchPin: (json['switch_pin'] as num?)?.toInt() ?? 34,
        pcbConfig: ((json['pcb_config'] as num?)?.toInt() ?? 2).clamp(1, 5),
        bootCount: (json['boot_count'] as num?)?.toInt() ?? 0,
        deviceId: json['device_id']?.toString() ?? '',
        isLicensed: json['is_licensed'] == null ? true : json['is_licensed'] == true,
        licenseTier: json['license_tier']?.toString() ?? 'STD',
        licEpoch: ((json['lic_epoch'] as num?)?.toInt() ?? 1).clamp(1, 0x7FFFFFFF),
        panelWidth: ((json['panel_width'] as num?)?.toInt() ?? 64).clamp(8, 255),
        panelHeight: ((json['panel_height'] as num?)?.toInt() ?? 32).clamp(8, 255),
        panelCols: ((json['panel_cols'] as num?)?.toInt() ?? 2).clamp(1, 6),
        panelRows: ((json['panel_rows'] as num?)?.toInt() ?? 1).clamp(1, 6),
        panelCount: ((json['panel_count'] as num?)?.toInt() ?? 2).clamp(1, 36),
        panelScan: ((json['panel_scan'] as num?)?.toInt() ?? 0).clamp(0, 4),
        panelDriver: ((json['panel_driver'] as num?)?.toInt() ?? 0).clamp(0, 3),
        panelChain: ((json['panel_chain'] as num?)?.toInt() ?? 0).clamp(0, 8),
        panelDmaFallback: json['panel_dma_fallback'] == true,
        cloudUrl: json['cloud_url']?.toString() ?? '',
        autoOta: ((json['auto_ota'] as num?)?.toInt() ?? 0) == 1,
        staConnected: json['sta_connected'] == true,
        hijriStr: json['h_str']?.toString() ?? '',
        jawaStr: json['j_str']?.toString() ?? '',
        nightModeActive: json['night_active'] == true ||
            ((json['night_active'] as num?)?.toInt() ?? 0) == 1,
        audioState: (json['audio_state'] as num?)?.toInt() ?? 0,
        audioFolder: (json['audio_fld'] as num?)?.toInt() ?? 0,
        audioTrack: (json['audio_trk'] as num?)?.toInt() ?? 0,
        audioVol: ((json['audio_vol'] as num?)?.toInt() ?? 20).clamp(0, 30),
        audioEq: ((json['audio_eq'] as num?)?.toInt() ?? 0).clamp(0, 5),
        audioPaused: json['audio_paused'] == true ||
            ((json['audio_paused'] as num?)?.toInt() ?? 0) == 1,
        audioLoop: json['audio_loop'] == true ||
            ((json['audio_loop'] as num?)?.toInt() ?? 0) == 1,
        relayOn: json['relay_on'] == true ||
            ((json['relay_on'] as num?)?.toInt() ?? 0) == 1,
        jfActive: json['jf_active'] == true ||
            ((json['jf_active'] as num?)?.toInt() ?? 0) == 1,
      );

  JwsDeviceInfo copyWith({
    String? ssid,
    bool? apCustom,
    bool? apPwCustom,
    String? defaultApSsid,
    String? staSsid,
    String? nextBootMode,
    int? pcbConfig,
    bool? isLicensed,
    String? licenseTier,
    int? licEpoch,
    int? panelWidth,
    int? panelHeight,
    int? panelCols,
    int? panelRows,
    int? panelCount,
    int? panelScan,
    int? panelDriver,
    int? panelChain,
    int? audioState,
    int? audioFolder,
    int? audioTrack,
    int? audioVol,
    int? audioEq,
    bool? audioPaused,
    bool? audioLoop,
    bool? relayOn,
  }) =>
      JwsDeviceInfo(
        version: version,
        versionCode: versionCode,
        uptimeSeconds: uptimeSeconds,
        freeHeapBytes: freeHeapBytes,
        flashSizeBytes: flashSizeBytes,
        ssid: ssid ?? this.ssid,
        apCustom: apCustom ?? this.apCustom,
        apPwCustom: apPwCustom ?? this.apPwCustom,
        defaultApSsid: defaultApSsid ?? this.defaultApSsid,
        staSsid: staSsid ?? this.staSsid,
        hasWifiCreds: hasWifiCreds,
        mode: mode,
        nextBootMode: nextBootMode ?? this.nextBootMode,
        staVerified: staVerified,
        switchPin: switchPin,
        pcbConfig: pcbConfig ?? this.pcbConfig,
        bootCount: bootCount,
        deviceId: deviceId,
        isLicensed: isLicensed ?? this.isLicensed,
        licenseTier: licenseTier ?? this.licenseTier,
        licEpoch: licEpoch ?? this.licEpoch,
        panelWidth: panelWidth ?? this.panelWidth,
        panelHeight: panelHeight ?? this.panelHeight,
        panelCols: panelCols ?? this.panelCols,
        panelRows: panelRows ?? this.panelRows,
        panelCount: panelCount ?? this.panelCount,
        panelScan: panelScan ?? this.panelScan,
        panelDriver: panelDriver ?? this.panelDriver,
        panelChain: panelChain ?? this.panelChain,
        panelDmaFallback: panelDmaFallback,
        cloudUrl: cloudUrl,
        autoOta: autoOta,
        staConnected: staConnected,
        hijriStr: hijriStr,
        jawaStr: jawaStr,
        nightModeActive: nightModeActive,
        audioState: audioState ?? this.audioState,
        audioFolder: audioFolder ?? this.audioFolder,
        audioTrack: audioTrack ?? this.audioTrack,
        audioVol: audioVol ?? this.audioVol,
        audioEq: audioEq ?? this.audioEq,
        audioPaused: audioPaused ?? this.audioPaused,
        audioLoop: audioLoop ?? this.audioLoop,
        relayOn: relayOn ?? this.relayOn,
        jfActive: jfActive,
      );
}

class PortalReleaseSummary {
  final String id;
  final String version;
  final int versionCode;
  final String pcbType;
  final String sha256;
  final int sizeBytes;
  final String downloadUrl;
  final String changelog;
  final String minCompatibleVersion;
  final String createdAt;

  const PortalReleaseSummary({
    required this.id,
    required this.version,
    this.versionCode = 1,
    this.pcbType = 'all',
    required this.sha256,
    required this.sizeBytes,
    required this.downloadUrl,
    required this.changelog,
    required this.minCompatibleVersion,
    this.createdAt = '',
  });

  /// Format ISO 8601 rilis menjadi waktu lokal ringkas `DD/MM/YYYY HH:mm`.
  String get waktuRilisLokal {
    if (createdAt.isEmpty) return '';
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return createdAt;
    String p(int v) => v.toString().padLeft(2, '0');
    return '${p(dt.day)}/${p(dt.month)}/${dt.year} ${p(dt.hour)}:${p(dt.minute)}';
  }
}

String deskripsiTargetPcb(String pcbType) => switch (pcbType.trim().toLowerCase()) {
  '1' => 'PCB A (Merah Microten)',
  '2' => 'PCB B (PCB Hijau)',
  '3' => 'PCB C',
  '4' => 'PCB D',
  _ => 'Semua Tipe PCB (Universal)',
};

PortalReleaseSummary? _parseFirmwareSummary(Map<String, dynamic>? fw) {
  if (fw == null) return null;
  return PortalReleaseSummary(
    id: fw['id']?.toString() ?? '',
    version: fw['version']?.toString() ?? '',
    versionCode: (fw['versionCode'] as num?)?.toInt() ?? 1,
    pcbType: fw['pcbType']?.toString() ?? 'all',
    sha256: fw['sha256']?.toString() ?? '',
    sizeBytes: (fw['sizeBytes'] as num?)?.toInt() ?? 0,
    downloadUrl: fw['downloadUrl']?.toString() ?? '',
    changelog: fw['changelog']?.toString() ?? '',
    minCompatibleVersion: fw['minAppVersion']?.toString() ?? '1.0.0',
    createdAt: (fw['publishedAt'] ?? fw['createdAt'])?.toString() ?? '',
  );
}

class PortalManifest {
  final String protocolVersion;
  final bool compatible;
  final String compatibilityReason;
  final PortalReleaseSummary? latestFirmware;
  final Map<String, PortalReleaseSummary> latestFirmwareByPcb;
  final PortalReleaseSummary? latestApp;

  const PortalManifest({
    required this.protocolVersion,
    required this.compatible,
    required this.compatibilityReason,
    this.latestFirmware,
    this.latestFirmwareByPcb = const {},
    this.latestApp,
  });

  /// Menandakan paket Universal ('all') di server tertinggal daripada rilis terbaru PCB spesifik.
  bool get isAllPcbStaleThanSpecific =>
      latestFirmware != null &&
      latestFirmwareByPcb['all'] != null &&
      latestFirmware!.versionCode > latestFirmwareByPcb['all']!.versionCode;

  /// Pilih firmware paling sesuai dengan tipe PCB target tanpa fallback silang antar PCB 1..4.
  PortalReleaseSummary? firmwareUntukPcb(int pcbType) {
    final key = (pcbType >= 1 && pcbType <= 4) ? '$pcbType' : 'all';
    final universal = latestFirmwareByPcb['all'];
    if (key == 'all') {
      return universal ?? latestFirmware;
    }
    final tepat = latestFirmwareByPcb[key];
    if (tepat != null && universal != null) {
      return universal.versionCode > tepat.versionCode ? universal : tepat;
    }
    if (tepat != null) return tepat;
    if (universal != null) return universal;
    final fw = latestFirmware;
    if (fw == null) return null;
    if (fw.pcbType == key || fw.pcbType == 'all') return fw;
    return null;
  }

  factory PortalManifest.fromJson(Map<String, dynamic> json) {
    final fw = json['latestFirmware'] as Map<String, dynamic>?;
    final rawByPcb = json['latestFirmwareByPcb'] as Map<String, dynamic>?;
    final parsedByPcb = <String, PortalReleaseSummary>{};
    if (rawByPcb != null) {
      for (final entry in rawByPcb.entries) {
        final rawMap = entry.value;
        if (rawMap is Map<String, dynamic>) {
          final parsed = _parseFirmwareSummary(rawMap);
          if (parsed != null) parsedByPcb[entry.key] = parsed;
        }
      }
    }
    final app = json['latestApp'] as Map<String, dynamic>?;
    final compat = json['compatibility'] as Map<String, dynamic>?;

    return PortalManifest(
      protocolVersion: json['protocolVersion']?.toString() ?? '',
      compatible: compat?['compatible'] != false,
      compatibilityReason: compat?['reason']?.toString() ?? 'OK',
      latestFirmware: _parseFirmwareSummary(fw),
      latestFirmwareByPcb: parsedByPcb,
      latestApp: app == null
          ? null
          : PortalReleaseSummary(
              id: app['id']?.toString() ?? '',
              version: app['versionName']?.toString() ?? '',
              versionCode: (app['versionCode'] as num?)?.toInt() ?? 1,
              sha256: app['sha256']?.toString() ?? '',
              sizeBytes: (app['sizeBytes'] as num?)?.toInt() ?? 0,
              downloadUrl: app['downloadUrl']?.toString() ?? '',
              changelog: app['changelog']?.toString() ?? '',
              minCompatibleVersion:
                  app['minFirmwareVersion']?.toString() ?? 'v1.3.0',
              createdAt: app['createdAt']?.toString() ?? '',
            ),
    );
  }
}

class WifiNetworkItem {
  final String ssid;
  final int rssi;
  final bool secure;
  final bool isSaved;

  const WifiNetworkItem({
    required this.ssid,
    required this.rssi,
    required this.secure,
    this.isSaved = false,
  });

  String get signalLabel {
    if (rssi >= -50) return 'Sinyal Kuat';
    if (rssi >= -70) return 'Sinyal Sedang';
    return 'Sinyal Lemah';
  }

  int get signalLevel {
    if (rssi >= -50) return 3;
    if (rssi >= -70) return 2;
    return 1;
  }

  factory WifiNetworkItem.fromMap(Map<dynamic, dynamic> map, {bool isSaved = false}) {
    return WifiNetworkItem(
      ssid: map['ssid']?.toString() ?? '',
      rssi: (map['rssi'] as num?)?.toInt() ?? -90,
      secure: map['secure'] == true,
      isSaved: isSaved,
    );
  }
}
