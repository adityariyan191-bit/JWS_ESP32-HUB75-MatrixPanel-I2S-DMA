import 'package:flutter/material.dart';

enum UserRole {
  admin('Admin'),
  manager('Manager'),
  operator('Operator');

  const UserRole(this.label);
  final String label;

  static UserRole fromString(String value) {
    return UserRole.values.firstWhere(
      (r) => r.label.toLowerCase() == value.trim().toLowerCase(),
      orElse: () => UserRole.operator,
    );
  }

  bool get isAdmin => this == UserRole.admin;
  bool get canManageSystem => this == UserRole.admin || this == UserRole.manager;
  bool get canManageAccounts => this == UserRole.admin;
  bool get canUploadFirmware => this == UserRole.admin;
}

class UserAccount {
  final String id;
  final String username;
  final String email;
  final String passwordHash;
  final String salt;
  final UserRole role;

  const UserAccount({
    required this.id,
    required this.username,
    required this.email,
    required this.passwordHash,
    required this.salt,
    required this.role,
  });

  UserAccount copyWith({
    String? username,
    String? email,
    String? passwordHash,
    String? salt,
    UserRole? role,
  }) {
    return UserAccount(
      id: id,
      username: username ?? this.username,
      email: email ?? this.email,
      passwordHash: passwordHash ?? this.passwordHash,
      salt: salt ?? this.salt,
      role: role ?? this.role,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'email': email,
        'passwordHash': passwordHash,
        'salt': salt,
        'role': role.label,
      };

  factory UserAccount.fromJson(Map<String, dynamic> json) => UserAccount(
        id: json['id']?.toString() ?? '',
        username: json['username']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        passwordHash: json['passwordHash']?.toString() ?? '',
        salt: json['salt']?.toString() ?? '',
        role: UserRole.fromString(json['role']?.toString() ?? 'Operator'),
      );
}

class MessageStyle {
  final int color565;
  final int font; // 0: Tahoma5, 1: Tahoma8, 2: Digital, 3: Font5x7
  final int effect; // 0: Scroll, 1: Static, 2: Blink
  final int speed; // 1..100 (delay ms on ESP32; higher = slower on ESP32 or mapped cleanly)
  final int size; // 1..4
  final int flags; // bit 0: Bold

  const MessageStyle({
    this.color565 = 0xF800,
    this.font = 1,
    this.effect = 0,
    this.speed = 50,
    this.size = 1,
    this.flags = 0,
  });

  bool get isBold => (flags & 1) == 1;

  Color get color => rgb565ToColor(color565);

  MessageStyle copyWith({
    int? color565,
    int? font,
    int? effect,
    int? speed,
    int? size,
    int? flags,
  }) {
    return MessageStyle(
      color565: color565 ?? this.color565,
      font: font ?? this.font,
      effect: effect ?? this.effect,
      speed: speed ?? this.speed,
      size: size ?? this.size,
      flags: flags ?? this.flags,
    );
  }

  static int colorToRgb565(Color c) {
    final r = (c.r * 255).round() & 0xFF;
    final g = (c.g * 255).round() & 0xFF;
    final b = (c.b * 255).round() & 0xFF;
    return ((r & 0xF8) << 8) | ((g & 0xFC) << 3) | (b >> 3);
  }

  static Color rgb565ToColor(int val) {
    final r = ((val >> 11) & 0x1F) << 3;
    final g = ((val >> 5) & 0x3F) << 2;
    final b = (val & 0x1F) << 3;
    return Color.fromARGB(255, r, g, b);
  }

  static MessageStyle fromSettingsJson(Map<String, dynamic> json, String prefix) {
    return MessageStyle(
      color565: (json['${prefix}_clr'] as num?)?.toInt() ?? 0xF800,
      font: ((json['${prefix}_fnt'] as num?)?.toInt() ?? 1).clamp(0, 3),
      effect: ((json['${prefix}_eff'] as num?)?.toInt() ?? 0).clamp(0, 2),
      speed: ((json['${prefix}_spd'] as num?)?.toInt() ?? 50).clamp(1, 255),
      size: ((json['${prefix}_sz'] as num?)?.toInt() ?? 1).clamp(1, 4),
      flags: (json['${prefix}_flg'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toSettingsJson(String prefix) => {
        '${prefix}_clr': color565,
        '${prefix}_fnt': font,
        '${prefix}_eff': effect,
        '${prefix}_spd': speed,
        '${prefix}_sz': size,
        '${prefix}_flg': flags,
      };
}

class MessageSlotDef {
  final String id;
  final String label;
  final String jsonKey;
  final String stylePrefix;
  final int maxLength;
  final String legacyTcpPrefix;

  const MessageSlotDef({
    required this.id,
    required this.label,
    required this.jsonKey,
    required this.stylePrefix,
    required this.maxLength,
    required this.legacyTcpPrefix,
  });

  static const List<MessageSlotDef> firmwareSlots = [
    MessageSlotDef(
      id: 'utama',
      label: 'Utama / Masjid',
      jsonKey: 'n_masjid',
      stylePrefix: 'pesan',
      maxLength: 69,
      legacyTcpPrefix: 'XNM',
    ),
    MessageSlotDef(
      id: 'info1',
      label: 'Info 1',
      jsonKey: 'info1',
      stylePrefix: 'i1',
      maxLength: 139,
      legacyTcpPrefix: 'XN1',
    ),
    MessageSlotDef(
      id: 'info2',
      label: 'Info 2',
      jsonKey: 'info2',
      stylePrefix: 'i2',
      maxLength: 139,
      legacyTcpPrefix: 'XN2',
    ),
    MessageSlotDef(
      id: 'info3',
      label: 'Info 3',
      jsonKey: 'info3',
      stylePrefix: 'i3',
      maxLength: 139,
      legacyTcpPrefix: 'XN3',
    ),
    MessageSlotDef(
      id: 'sholat',
      label: 'Teks Sholat',
      jsonKey: 'teks_sholat',
      stylePrefix: 'shl',
      maxLength: 69,
      legacyTcpPrefix: 'XSM',
    ),
    MessageSlotDef(
      id: 'jumat',
      label: 'Teks Jumat',
      jsonKey: 'teks_jumat',
      stylePrefix: 'jum',
      maxLength: 69,
      legacyTcpPrefix: 'XJM',
    ),
  ];
}

class PrayerAudioConfig {
  final int qTrk;
  final bool qEn;
  final int tTrk;
  final bool tEn;
  final int aTrk;
  final bool aEn;
  final int iTrk;
  final bool iEn;

  const PrayerAudioConfig({
    this.qTrk = 1,
    this.qEn = false,
    this.tTrk = 2,
    this.tEn = false,
    this.aTrk = 3,
    this.aEn = true,
    this.iTrk = 4,
    this.iEn = true,
  });

  PrayerAudioConfig copyWith({
    int? qTrk,
    bool? qEn,
    int? tTrk,
    bool? tEn,
    int? aTrk,
    bool? aEn,
    int? iTrk,
    bool? iEn,
  }) {
    return PrayerAudioConfig(
      qTrk: qTrk ?? this.qTrk,
      qEn: qEn ?? this.qEn,
      tTrk: tTrk ?? this.tTrk,
      tEn: tEn ?? this.tEn,
      aTrk: aTrk ?? this.aTrk,
      aEn: aEn ?? this.aEn,
      iTrk: iTrk ?? this.iTrk,
      iEn: iEn ?? this.iEn,
    );
  }
}

class JwsAudioSettings {
  static const List<String> prayerNames = [
    'Subuh',
    'Dzuhur',
    'Ashar',
    'Maghrib',
    'Isya',
  ];

  final List<PrayerAudioConfig> prayers;
  final int alH;
  final int alM;
  final int alTrk;
  final bool alEn;
  final int scH;
  final int scM;
  final int scTrk;
  final bool scEn;
  final int volume;

  const JwsAudioSettings({
    required this.prayers,
    this.alH = 4,
    this.alM = 0,
    this.alTrk = 1,
    this.alEn = false,
    this.scH = 6,
    this.scM = 0,
    this.scTrk = 1,
    this.scEn = false,
    this.volume = 20,
  });

  factory JwsAudioSettings.defaults() => JwsAudioSettings(
        prayers: List.generate(5, (_) => const PrayerAudioConfig()),
      );

  JwsAudioSettings copyWith({
    List<PrayerAudioConfig>? prayers,
    int? alH,
    int? alM,
    int? alTrk,
    bool? alEn,
    int? scH,
    int? scM,
    int? scTrk,
    bool? scEn,
    int? volume,
  }) {
    return JwsAudioSettings(
      prayers: prayers ?? this.prayers,
      alH: alH ?? this.alH,
      alM: alM ?? this.alM,
      alTrk: alTrk ?? this.alTrk,
      alEn: alEn ?? this.alEn,
      scH: scH ?? this.scH,
      scM: scM ?? this.scM,
      scTrk: scTrk ?? this.scTrk,
      scEn: scEn ?? this.scEn,
      volume: volume ?? this.volume,
    );
  }

  factory JwsAudioSettings.fromJson(Map<String, dynamic> json) {
    final list = <PrayerAudioConfig>[];
    for (int i = 0; i < 5; i++) {
      list.add(
        PrayerAudioConfig(
          qTrk: ((json['q${i}_trk'] as num?)?.toInt() ?? 1).clamp(1, 20),
          qEn: ((json['q${i}_en'] as num?)?.toInt() ?? 0) == 1,
          tTrk: ((json['t${i}_trk'] as num?)?.toInt() ?? 2).clamp(1, 20),
          tEn: ((json['t${i}_en'] as num?)?.toInt() ?? 0) == 1,
          aTrk: ((json['a${i}_trk'] as num?)?.toInt() ?? 3).clamp(1, 20),
          aEn: ((json['a${i}_en'] as num?)?.toInt() ?? 1) == 1,
          iTrk: ((json['i${i}_trk'] as num?)?.toInt() ?? 4).clamp(1, 20),
          iEn: ((json['i${i}_en'] as num?)?.toInt() ?? 1) == 1,
        ),
      );
    }
    return JwsAudioSettings(
      prayers: list,
      alH: ((json['al_h'] as num?)?.toInt() ?? 4).clamp(0, 23),
      alM: ((json['al_m'] as num?)?.toInt() ?? 0).clamp(0, 59),
      alTrk: ((json['al_trk'] as num?)?.toInt() ?? 1).clamp(1, 20),
      alEn: ((json['al_en'] as num?)?.toInt() ?? 0) == 1,
      scH: ((json['sc_h'] as num?)?.toInt() ?? 6).clamp(0, 23),
      scM: ((json['sc_m'] as num?)?.toInt() ?? 0).clamp(0, 59),
      scTrk: ((json['sc_trk'] as num?)?.toInt() ?? 1).clamp(1, 20),
      scEn: ((json['sc_en'] as num?)?.toInt() ?? 0) == 1,
      volume: ((json['audio_vol'] as num?)?.toInt() ?? 20).clamp(0, 30),
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'al_h': alH,
      'al_m': alM,
      'al_trk': alTrk,
      'al_en': alEn ? 1 : 0,
      'sc_h': scH,
      'sc_m': scM,
      'sc_trk': scTrk,
      'sc_en': scEn ? 1 : 0,
      'audio_vol': volume,
    };
    for (int i = 0; i < 5 && i < prayers.length; i++) {
      final p = prayers[i];
      map['q${i}_trk'] = p.qTrk;
      map['q${i}_en'] = p.qEn ? 1 : 0;
      map['t${i}_trk'] = p.tTrk;
      map['t${i}_en'] = p.tEn ? 1 : 0;
      map['a${i}_trk'] = p.aTrk;
      map['a${i}_en'] = p.aEn ? 1 : 0;
      map['i${i}_trk'] = p.iTrk;
      map['i${i}_en'] = p.iEn ? 1 : 0;
    }
    return map;
  }
}

class JwsSettings {
  final double latitude;
  final double longitude;
  final double altitude;
  final double timezone;
  final int brightness; // 0..255
  final int ihyati;
  final int koreksiHijriah;
  final bool buzzer;
  final int lamaSholat;
  final int lamaJumat;
  final int iqomSubuh;
  final int iqomDzuhur;
  final int iqomAshar;
  final int iqomMaghrib;
  final int iqomIsya;
  final int kSubuh;
  final int kDzuhur;
  final int kAshar;
  final int kMaghrib;
  final int kIsya;
  final Map<String, String> messages;
  final Map<String, MessageStyle> messageStyles;
  final String apSsid;
  final String apPassword;
  final bool hideSsid;
  final int pcbConfig; // 1..4
  final int panelWidth;
  final int panelHeight;
  final int panelCount;
  final int panelScan; // 0..3
  final int panelDriver; // 0..3

  const JwsSettings({
    this.latitude = -6.1751,
    this.longitude = 106.8272,
    this.altitude = 10.0,
    this.timezone = 7.0,
    this.brightness = 220,
    this.ihyati = 2,
    this.koreksiHijriah = 0,
    this.buzzer = true,
    this.lamaSholat = 5,
    this.lamaJumat = 15,
    this.iqomSubuh = 15,
    this.iqomDzuhur = 10,
    this.iqomAshar = 10,
    this.iqomMaghrib = 7,
    this.iqomIsya = 10,
    this.kSubuh = 0,
    this.kDzuhur = 0,
    this.kAshar = 0,
    this.kMaghrib = 0,
    this.kIsya = 0,
    this.messages = const {},
    this.messageStyles = const {},
    this.apSsid = 'AL_JANNAH_JWS',
    this.apPassword = '123456789',
    this.hideSsid = false,
    this.pcbConfig = 1,
    this.panelWidth = 64,
    this.panelHeight = 32,
    this.panelCount = 2,
    this.panelScan = 0,
    this.panelDriver = 0,
  });

  JwsSettings copyWith({
    double? latitude,
    double? longitude,
    double? altitude,
    double? timezone,
    int? brightness,
    int? ihyati,
    int? koreksiHijriah,
    bool? buzzer,
    int? lamaSholat,
    int? lamaJumat,
    int? iqomSubuh,
    int? iqomDzuhur,
    int? iqomAshar,
    int? iqomMaghrib,
    int? iqomIsya,
    int? kSubuh,
    int? kDzuhur,
    int? kAshar,
    int? kMaghrib,
    int? kIsya,
    Map<String, String>? messages,
    Map<String, MessageStyle>? messageStyles,
    String? apSsid,
    String? apPassword,
    bool? hideSsid,
    int? pcbConfig,
    int? panelWidth,
    int? panelHeight,
    int? panelCount,
    int? panelScan,
    int? panelDriver,
  }) {
    return JwsSettings(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      altitude: altitude ?? this.altitude,
      timezone: timezone ?? this.timezone,
      brightness: brightness ?? this.brightness,
      ihyati: ihyati ?? this.ihyati,
      koreksiHijriah: koreksiHijriah ?? this.koreksiHijriah,
      buzzer: buzzer ?? this.buzzer,
      lamaSholat: lamaSholat ?? this.lamaSholat,
      lamaJumat: lamaJumat ?? this.lamaJumat,
      iqomSubuh: iqomSubuh ?? this.iqomSubuh,
      iqomDzuhur: iqomDzuhur ?? this.iqomDzuhur,
      iqomAshar: iqomAshar ?? this.iqomAshar,
      iqomMaghrib: iqomMaghrib ?? this.iqomMaghrib,
      iqomIsya: iqomIsya ?? this.iqomIsya,
      kSubuh: kSubuh ?? this.kSubuh,
      kDzuhur: kDzuhur ?? this.kDzuhur,
      kAshar: kAshar ?? this.kAshar,
      kMaghrib: kMaghrib ?? this.kMaghrib,
      kIsya: kIsya ?? this.kIsya,
      messages: messages ?? this.messages,
      messageStyles: messageStyles ?? this.messageStyles,
      apSsid: apSsid ?? this.apSsid,
      apPassword: apPassword ?? this.apPassword,
      hideSsid: hideSsid ?? this.hideSsid,
      pcbConfig: pcbConfig ?? this.pcbConfig,
      panelWidth: panelWidth ?? this.panelWidth,
      panelHeight: panelHeight ?? this.panelHeight,
      panelCount: panelCount ?? this.panelCount,
      panelScan: panelScan ?? this.panelScan,
      panelDriver: panelDriver ?? this.panelDriver,
    );
  }

  factory JwsSettings.fromJson(Map<String, dynamic> json) {
    final msgs = <String, String>{};
    final styles = <String, MessageStyle>{};
    for (final slot in MessageSlotDef.firmwareSlots) {
      msgs[slot.jsonKey] = json[slot.jsonKey]?.toString() ?? '';
      styles[slot.jsonKey] = MessageStyle.fromSettingsJson(json, slot.stylePrefix);
    }
    final lat = (json['latitude'] as num?)?.toDouble();
    final lon = (json['longitude'] as num?)?.toDouble();
    final tz = (json['zonawaktu'] as num?)?.toDouble();

    return JwsSettings(
      latitude: (lat != null && lat != 0.0) ? lat : -6.1751,
      longitude: (lon != null && lon != 0.0) ? lon : 106.8272,
      altitude: (json['altitude'] as num?)?.toDouble() ?? 10.0,
      timezone: (tz != null && tz != 0.0) ? tz : 7.0,
      brightness: ((json['kecerahan'] as num?)?.toInt() ?? 220).clamp(0, 255),
      ihyati: ((json['ihyati'] as num?)?.toInt() ?? 2).clamp(0, 15),
      koreksiHijriah: ((json['ch'] as num?)?.toInt() ?? 0),
      buzzer: ((json['buzzer'] as num?)?.toInt() ?? 1) == 1,
      lamaSholat: ((json['SO'] as num?)?.toInt() ?? 5).clamp(1, 60),
      lamaJumat: ((json['JM'] as num?)?.toInt() ?? 15).clamp(1, 90),
      iqomSubuh: ((json['iqom1'] as num?)?.toInt() ?? 15).clamp(0, 30),
      iqomDzuhur: ((json['iqom4'] as num?)?.toInt() ?? 10).clamp(0, 30),
      iqomAshar: ((json['iqom5'] as num?)?.toInt() ?? 10).clamp(0, 30),
      iqomMaghrib: ((json['iqom6'] as num?)?.toInt() ?? 7).clamp(0, 30),
      iqomIsya: ((json['iqom7'] as num?)?.toInt() ?? 10).clamp(0, 30),
      kSubuh: ((json['k1'] as num?)?.toInt() ?? 0),
      kDzuhur: ((json['k4'] as num?)?.toInt() ?? 0),
      kAshar: ((json['k5'] as num?)?.toInt() ?? 0),
      kMaghrib: ((json['k6'] as num?)?.toInt() ?? 0),
      kIsya: ((json['k7'] as num?)?.toInt() ?? 0),
      messages: msgs,
      messageStyles: styles,
      apSsid: (json['ssid']?.toString().isNotEmpty ?? false)
          ? json['ssid'].toString()
          : 'AL_JANNAH_JWS',
      apPassword: (json['password']?.toString().isNotEmpty ?? false)
          ? json['password'].toString()
          : '123456789',
      hideSsid: ((json['hide_ssid'] as num?)?.toInt() ?? 0) == 1,
      pcbConfig: ((json['pcb_config'] as num?)?.toInt() ?? 1).clamp(1, 4),
      panelWidth: ((json['panel_width'] as num?)?.toInt() ?? 64).clamp(8, 255),
      panelHeight: ((json['panel_height'] as num?)?.toInt() ?? 32).clamp(8, 255),
      panelCount: ((json['panel_count'] as num?)?.toInt() ?? 2).clamp(1, 16),
      panelScan: ((json['panel_scan'] as num?)?.toInt() ?? 0).clamp(0, 3),
      panelDriver: ((json['panel_driver'] as num?)?.toInt() ?? 0).clamp(0, 3),
    );
  }
}

class JwsDeviceInfo {
  final String version;
  final int versionCode;
  final int uptimeSeconds;
  final int freeHeapBytes;
  final int flashSizeBytes;
  final String ssid;
  final String staSsid;
  final bool hasWifiCreds;
  final String mode;
  final int switchPin;
  final int bootCount;
  final String deviceId;
  final bool isLicensed;
  final String licenseTier;
  final String cloudUrl;
  final bool autoOta;
  final bool staConnected;
  final String hijriStr;
  final String jawaStr;

  const JwsDeviceInfo({
    this.version = 'v1.5.0',
    this.versionCode = 150,
    this.uptimeSeconds = 0,
    this.freeHeapBytes = 0,
    this.flashSizeBytes = 0,
    this.ssid = 'AL_JANNAH_JWS',
    this.staSsid = '',
    this.hasWifiCreds = false,
    this.mode = 'AP',
    this.switchPin = 34,
    this.bootCount = 0,
    this.deviceId = '',
    this.isLicensed = true,
    this.licenseTier = 'PRO',
    this.cloudUrl = '',
    this.autoOta = false,
    this.staConnected = false,
    this.hijriStr = '',
    this.jawaStr = '',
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
        version: json['version']?.toString() ?? 'v1.5.0',
        versionCode: (json['version_code'] as num?)?.toInt() ?? 150,
        uptimeSeconds: (json['uptime'] as num?)?.toInt() ?? 0,
        freeHeapBytes: (json['free_heap'] as num?)?.toInt() ?? 0,
        flashSizeBytes: (json['flash_size'] as num?)?.toInt() ?? 0,
        ssid: json['ssid']?.toString() ?? 'AL_JANNAH_JWS',
        staSsid: json['sta_ssid']?.toString() ?? '',
        hasWifiCreds: json['has_wifi_creds'] == true,
        mode: json['mode']?.toString() ?? 'AP',
        switchPin: (json['switch_pin'] as num?)?.toInt() ?? 34,
        bootCount: (json['boot_count'] as num?)?.toInt() ?? 0,
        deviceId: json['device_id']?.toString() ?? '',
        isLicensed: json['is_licensed'] == null ? true : json['is_licensed'] == true,
        licenseTier: json['license_tier']?.toString() ?? 'STD',
        cloudUrl: json['cloud_url']?.toString() ?? '',
        autoOta: ((json['auto_ota'] as num?)?.toInt() ?? 0) == 1,
        staConnected: json['sta_connected'] == true,
        hijriStr: json['h_str']?.toString() ?? '',
        jawaStr: json['j_str']?.toString() ?? '',
      );
}

class PortalReleaseSummary {
  final String id;
  final String version;
  final int versionCode;
  final String sha256;
  final int sizeBytes;
  final String downloadUrl;
  final String changelog;
  final String minCompatibleVersion;

  const PortalReleaseSummary({
    required this.id,
    required this.version,
    this.versionCode = 1,
    required this.sha256,
    required this.sizeBytes,
    required this.downloadUrl,
    required this.changelog,
    required this.minCompatibleVersion,
  });
}

class PortalManifest {
  final String protocolVersion;
  final bool compatible;
  final String compatibilityReason;
  final PortalReleaseSummary? latestFirmware;
  final PortalReleaseSummary? latestApp;

  const PortalManifest({
    required this.protocolVersion,
    required this.compatible,
    required this.compatibilityReason,
    this.latestFirmware,
    this.latestApp,
  });

  factory PortalManifest.fromJson(Map<String, dynamic> json) {
    final fw = json['latestFirmware'] as Map<String, dynamic>?;
    final app = json['latestApp'] as Map<String, dynamic>?;
    final compat = json['compatibility'] as Map<String, dynamic>?;

    return PortalManifest(
      protocolVersion: json['protocolVersion']?.toString() ?? '',
      compatible: compat?['compatible'] != false,
      compatibilityReason: compat?['reason']?.toString() ?? 'OK',
      latestFirmware: fw == null
          ? null
          : PortalReleaseSummary(
              id: fw['id']?.toString() ?? '',
              version: fw['version']?.toString() ?? '',
              sha256: fw['sha256']?.toString() ?? '',
              sizeBytes: (fw['sizeBytes'] as num?)?.toInt() ?? 0,
              downloadUrl: fw['downloadUrl']?.toString() ?? '',
              changelog: fw['changelog']?.toString() ?? '',
              minCompatibleVersion: fw['minAppVersion']?.toString() ?? '1.0.0',
            ),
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
              minCompatibleVersion: app['minFirmwareVersion']?.toString() ?? 'v1.3.0',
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
