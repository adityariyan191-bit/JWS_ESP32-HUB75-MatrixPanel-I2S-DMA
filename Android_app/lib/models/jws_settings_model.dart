part of 'jws_models.dart';

class JwsSettings {
  final double latitude;
  final double longitude;
  final double altitude;
  final double timezone;
  final int brightness; // 0..255
  final int displayMode; // 0..9 mode tampilan panel LED
  final int autoModeCycleSeconds; // jeda perpindahan Mode Otomatis (3..86400 detik)
  final bool nightModeEnabled;
  final int nightStartHour;
  final int nightStartMinute;
  final int nightEndHour;
  final int nightEndMinute;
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
  final Map<String, String> jumatPasaranSchedules;
  final String apSsid;
  final String apPassword;
  final bool hideSsid;
  final bool apCustom;
  final bool apPwCustom;
  final int pcbConfig; // 1..4 preset, 5 = custom GPIO
  final JwsPinoutConfig pins;
  final int panelWidth;
  final int panelHeight;
  final int panelCount;
  final int panelCols;
  final int panelRows;
  final int panelScan; // 0..4
  final int panelDriver; // 0..3
  final int panelChain; // 0..8
  final TemaWarnaPanel temaWarna;

  static const List<({String id, String label, int width, int height, int scan})>
      panelModulePresets = [
    (id: 'p10_14', label: 'P10 (32x16 • 1/4 Scan)', width: 32, height: 16, scan: 2),
    (id: 'p10_18', label: 'P10 / P8 (32x16 • 1/8 Scan)', width: 32, height: 16, scan: 1),
    (id: 'p5_116', label: 'P5 / P4 (64x32 • 1/16 Scan)', width: 64, height: 32, scan: 0),
    (id: 'p4_80', label: 'P4 Lebar (80x40 • 1/20 Scan)', width: 80, height: 40, scan: 4),
    (id: 'p2_64', label: 'P2.5 / P2 (64x64 • 1/32 Scan)', width: 64, height: 64, scan: 3),
    (id: 'p2_128', label: 'P2 Lebar (128x64 • 1/32 Scan)', width: 128, height: 64, scan: 3),
  ];

  int get totalWidthPx => panelWidth * panelCols;
  int get totalHeightPx => panelHeight * panelRows;
  int get totalPixels => totalWidthPx * totalHeightPx;
  bool get melebihiBatasDmaAman => totalPixels > 24576;

  const JwsSettings({
    this.latitude = -6.1751,
    this.longitude = 106.8272,
    this.altitude = 10.0,
    this.timezone = 7.0,
    this.brightness = 220,
    this.displayMode = 0,
    this.autoModeCycleSeconds = 15,
    this.nightModeEnabled = false,
    this.nightStartHour = 22,
    this.nightStartMinute = 0,
    this.nightEndHour = 4,
    this.nightEndMinute = 0,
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
    this.jumatPasaranSchedules = const {},
    this.apSsid = 'AL_JANNAH_JWS',
    this.apPassword = '123456789',
    this.hideSsid = false,
    this.apCustom = false,
    this.apPwCustom = false,
    this.pcbConfig = 2,
    this.pins = const JwsPinoutConfig(),
    this.panelWidth = 64,
    this.panelHeight = 32,
    this.panelCount = 2,
    this.panelCols = 2,
    this.panelRows = 1,
    this.panelScan = 0,
    this.panelDriver = 0,
    this.panelChain = 0,
    this.temaWarna = const TemaWarnaPanel(),
  });

  JwsSettings copyWith({
    double? latitude,
    double? longitude,
    double? altitude,
    double? timezone,
    int? brightness,
    int? displayMode,
    int? autoModeCycleSeconds,
    bool? nightModeEnabled,
    int? nightStartHour,
    int? nightStartMinute,
    int? nightEndHour,
    int? nightEndMinute,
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
    Map<String, String>? jumatPasaranSchedules,
    String? apSsid,
    String? apPassword,
    bool? hideSsid,
    bool? apCustom,
    bool? apPwCustom,
    int? pcbConfig,
    JwsPinoutConfig? pins,
    int? panelWidth,
    int? panelHeight,
    int? panelCount,
    int? panelCols,
    int? panelRows,
    int? panelScan,
    int? panelDriver,
    int? panelChain,
    TemaWarnaPanel? temaWarna,
  }) {
    return JwsSettings(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      altitude: altitude ?? this.altitude,
      timezone: timezone ?? this.timezone,
      brightness: brightness ?? this.brightness,
      displayMode: displayMode ?? this.displayMode,
      autoModeCycleSeconds: autoModeCycleSeconds ?? this.autoModeCycleSeconds,
      nightModeEnabled: nightModeEnabled ?? this.nightModeEnabled,
      nightStartHour: nightStartHour ?? this.nightStartHour,
      nightStartMinute: nightStartMinute ?? this.nightStartMinute,
      nightEndHour: nightEndHour ?? this.nightEndHour,
      nightEndMinute: nightEndMinute ?? this.nightEndMinute,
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
      jumatPasaranSchedules: jumatPasaranSchedules ?? this.jumatPasaranSchedules,
      apSsid: apSsid ?? this.apSsid,
      apPassword: apPassword ?? this.apPassword,
      hideSsid: hideSsid ?? this.hideSsid,
      apCustom: apCustom ?? this.apCustom,
      apPwCustom: apPwCustom ?? this.apPwCustom,
      pcbConfig: pcbConfig ?? this.pcbConfig,
      pins: pins ?? this.pins,
      panelWidth: panelWidth ?? this.panelWidth,
      panelHeight: panelHeight ?? this.panelHeight,
      panelCount: panelCount ?? this.panelCount,
      panelCols: panelCols ?? this.panelCols,
      panelRows: panelRows ?? this.panelRows,
      panelScan: panelScan ?? this.panelScan,
      panelDriver: panelDriver ?? this.panelDriver,
      panelChain: panelChain ?? this.panelChain,
      temaWarna: temaWarna ?? this.temaWarna,
    );
  }

  factory JwsSettings.fromJson(Map<String, dynamic> json) {
    final msgs = <String, String>{};
    final styles = <String, MessageStyle>{};
    for (final slot in MessageSlotDef.firmwareSlots) {
      msgs[slot.jsonKey] = json[slot.jsonKey]?.toString() ?? '';
      styles[slot.jsonKey] = MessageStyle.fromSettingsJson(json, slot.stylePrefix);
    }
    final jumatSchedules = <String, String>{};
    for (final jSlot in JumatPasaranSlot.presets) {
      jumatSchedules[jSlot.key] = json[jSlot.key]?.toString().trim() ?? '';
    }
    final lat = (json['latitude'] as num?)?.toDouble();
    final lon = (json['longitude'] as num?)?.toDouble();
    final tz = (json['zonawaktu'] as num?)?.toDouble();
    final pcb = ((json['pcb_config'] as num?)?.toInt() ?? 2).clamp(1, 5);

    return JwsSettings(
      latitude: (lat != null && lat != 0.0) ? lat : -6.1751,
      longitude: (lon != null && lon != 0.0) ? lon : 106.8272,
      altitude: (json['altitude'] as num?)?.toDouble() ?? 10.0,
      timezone: (tz != null && tz != 0.0) ? tz : 7.0,
      brightness: ((json['kecerahan'] as num?)?.toInt() ?? 220).clamp(0, 255),
      displayMode: ((json['display_mode'] as num?)?.toInt() ?? 0).clamp(0, 11),
      autoModeCycleSeconds: ((json['auto_mode_sec'] as num?)?.toInt() ?? 15).clamp(3, 86400),
      nightModeEnabled: json['night_en'] == true ||
          ((json['night_en'] as num?)?.toInt() ?? 0) == 1,
      nightStartHour: ((json['night_sh'] as num?)?.toInt() ?? 22).clamp(0, 23),
      nightStartMinute: ((json['night_sm'] as num?)?.toInt() ?? 0).clamp(0, 59),
      nightEndHour: ((json['night_eh'] as num?)?.toInt() ?? 4).clamp(0, 23),
      nightEndMinute: ((json['night_em'] as num?)?.toInt() ?? 0).clamp(0, 59),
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
      jumatPasaranSchedules: jumatSchedules,
      apSsid: (json['ssid']?.toString().isNotEmpty ?? false)
          ? json['ssid'].toString()
          : 'AL_JANNAH_JWS',
      apPassword: (json['password']?.toString().isNotEmpty ?? false)
          ? json['password'].toString()
          : '123456789',
      hideSsid: ((json['hide_ssid'] as num?)?.toInt() ?? 0) == 1,
      apCustom: json['ap_custom'] == true ||
          (json['ap_custom'] is num && (json['ap_custom'] as num).toInt() == 1),
      apPwCustom: json['ap_pw_custom'] == true ||
          (json['ap_pw_custom'] is num && (json['ap_pw_custom'] as num).toInt() == 1),
      pcbConfig: pcb,
      pins: JwsPinoutConfig.fromJson(
        (json['pins'] as Map?)?.cast<String, dynamic>(),
        fallbackPcb: pcb <= 4 ? pcb : 1,
      ),
      panelWidth: ((json['panel_width'] as num?)?.toInt() ?? 64).clamp(8, 255),
      panelHeight: ((json['panel_height'] as num?)?.toInt() ?? 32).clamp(8, 255),
      panelCount: ((json['panel_count'] as num?)?.toInt() ?? 2).clamp(1, 36),
      panelCols: ((json['panel_cols'] as num?)?.toInt() ??
              (((json['panel_count'] as num?)?.toInt() ?? 2) ~/
                  ((json['panel_rows'] as num?)?.toInt() ?? 1).clamp(1, 6)))
          .clamp(1, 6),
      panelRows: ((json['panel_rows'] as num?)?.toInt() ?? 1).clamp(1, 6),
      panelScan: ((json['panel_scan'] as num?)?.toInt() ?? 0).clamp(0, 4),
      panelDriver: ((json['panel_driver'] as num?)?.toInt() ?? 0).clamp(0, 3),
      panelChain: ((json['panel_chain'] as num?)?.toInt() ?? 0).clamp(0, 8),
      temaWarna: TemaWarnaPanel.fromJson(
        (json['tema_warna'] as Map?)?.cast<String, dynamic>(),
      ),
    );
  }

  /// Menghasilkan peta JSON konfigurasi lengkap setara /jws_config.json pada ESP32.
  Map<String, dynamic> toConfigJson({
    JwsAudioSettings? audio,
    String? staSsid,
    String? staPassword,
    String? cloudUrl,
    bool? autoOta,
  }) {
    final map = <String, dynamic>{
      'latitude': latitude,
      'longitude': longitude,
      'altitude': altitude,
      'zonawaktu': timezone,
      'kecerahan': brightness,
      'display_mode': displayMode,
      'auto_mode_sec': autoModeCycleSeconds,
      'night_en': nightModeEnabled ? 1 : 0,
      'night_sh': nightStartHour,
      'night_sm': nightStartMinute,
      'night_eh': nightEndHour,
      'night_em': nightEndMinute,
      'ihyati': ihyati,
      'ch': koreksiHijriah,
      'buzzer': buzzer ? 1 : 0,
      'SO': lamaSholat,
      'JM': lamaJumat,
      'iqom1': iqomSubuh,
      'iqom4': iqomDzuhur,
      'iqom5': iqomAshar,
      'iqom6': iqomMaghrib,
      'iqom7': iqomIsya,
      'k1': kSubuh,
      'k4': kDzuhur,
      'k5': kAshar,
      'k6': kMaghrib,
      'k7': kIsya,
      'ssid': apSsid,
      'password': apPassword,
      'hide_ssid': hideSsid ? 1 : 0,
      'pcb_config': pcbConfig,
      'panel_width': panelWidth,
      'panel_height': panelHeight,
      'panel_cols': panelCols,
      'panel_rows': panelRows,
      'panel_count': panelCols * panelRows,
      'panel_scan': panelScan,
      'panel_driver': panelDriver,
      'panel_chain': panelChain,
      'pins': pins.toJson(),
    };
    for (final slot in MessageSlotDef.firmwareSlots) {
      map[slot.jsonKey] = messages[slot.jsonKey] ?? '';
      final style = messageStyles[slot.jsonKey] ?? const MessageStyle();
      map.addAll(style.toSettingsJson(slot.stylePrefix));
    }
    for (final jSlot in JumatPasaranSlot.presets) {
      map[jSlot.key] = jumatPasaranSchedules[jSlot.key] ?? '';
    }
    map['tema_warna'] = temaWarna.toJson();
    if (audio != null) map['audio'] = audio.toJson();
    if (staSsid != null && staSsid.trim().isNotEmpty) {
      map['sta_ssid'] = staSsid.trim();
      map['sta_pw'] = staPassword ?? '';
    }
    if (cloudUrl != null && cloudUrl.trim().isNotEmpty) {
      map['cloud_url'] = cloudUrl.trim();
    }
    if (autoOta != null) {
      map['auto_ota'] = autoOta ? 1 : 0;
    }
    return map;
  }

  /// Mengambil jadwal petugas sesuai indeks pasaran Jum'at (0..4) dengan fallback teks_jumat.
  String resolveJumatSchedule(int pasaranIndex) {
    final slot = JumatPasaranSlot.presets[pasaranIndex.clamp(0, 4)];
    final specific = jumatPasaranSchedules[slot.key]?.trim() ?? '';
    if (specific.isNotEmpty) return specific;
    return messages['teks_jumat']?.trim() ?? '';
  }
}
