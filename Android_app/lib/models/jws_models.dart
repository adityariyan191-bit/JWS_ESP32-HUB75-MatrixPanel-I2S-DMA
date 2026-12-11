import 'package:flutter/material.dart';

import '../utils/katalog_mp3_jws.dart';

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
  final bool disabled;
  final bool isSuperAdminPortal;

  const UserAccount({
    required this.id,
    required this.username,
    required this.email,
    required this.passwordHash,
    required this.salt,
    required this.role,
    this.disabled = false,
    this.isSuperAdminPortal = false,
  });

  UserAccount copyWith({
    String? username,
    String? email,
    String? passwordHash,
    String? salt,
    UserRole? role,
    bool? disabled,
    bool? isSuperAdminPortal,
  }) {
    return UserAccount(
      id: id,
      username: username ?? this.username,
      email: email ?? this.email,
      passwordHash: passwordHash ?? this.passwordHash,
      salt: salt ?? this.salt,
      role: role ?? this.role,
      disabled: disabled ?? this.disabled,
      isSuperAdminPortal: isSuperAdminPortal ?? this.isSuperAdminPortal,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'email': email,
        'passwordHash': passwordHash,
        'salt': salt,
        'role': role.label,
        'disabled': disabled,
        'isSuperAdminPortal': isSuperAdminPortal,
      };

  factory UserAccount.fromJson(Map<String, dynamic> json) => UserAccount(
        id: json['id']?.toString() ?? '',
        username: json['username']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        passwordHash: json['passwordHash']?.toString() ?? '',
        salt: json['salt']?.toString() ?? '',
        role: UserRole.fromString(json['role']?.toString() ?? 'Operator'),
        disabled: json['disabled'] == true,
        isSuperAdminPortal: json['isSuperAdminPortal'] == true,
      );
}

class MessageStyle {
  final int color565;
  final int font; // 0: Tahoma5, 1: Tahoma8, 2: Org01, 3: Font5x7, 4: SansTebal, 5: Condensed, 6: Roboto, 7: Serif
  final int effect; // 0: Geser, 1: Diam, 2: Kedip, 3: Bolak-Balik
  final int speed; // 1..100 (jeda ms di ESP32; nilai lebih besar = lebih lambat)
  final int size; // 1..4
  final int flags; // bit 0: Tebal, bit 1: Pelangi RGB, bit 2: Bingkai Panel

  const MessageStyle({
    this.color565 = 0xF800,
    this.font = 1,
    this.effect = 0,
    this.speed = 50,
    this.size = 1,
    this.flags = 0,
  });

  bool get isBold => (flags & 1) == 1;
  bool get isRainbow => (flags & 2) == 2;
  bool get hasBorder => (flags & 4) == 4;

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
      font: ((json['${prefix}_fnt'] as num?)?.toInt() ?? 1).clamp(0, 7),
      effect: ((json['${prefix}_eff'] as num?)?.toInt() ?? 0).clamp(0, 3),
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
    MessageSlotDef(
      id: 'kas',
      label: 'Kas & Infaq',
      jsonKey: 'teks_kas',
      stylePrefix: 'kas',
      maxLength: 139,
      legacyTcpPrefix: '',
    ),
  ];
}

/// Slot pasaran Jawa (siklus 5 pekan) untuk jadwal terstruktur petugas Sholat Jum'at.
class JumatPasaranSlot {
  final int index;
  final String key;
  final String pasaranName;

  const JumatPasaranSlot({
    required this.index,
    required this.key,
    required this.pasaranName,
  });

  String get title => "Jum'at $pasaranName";

  static const List<JumatPasaranSlot> presets = [
    JumatPasaranSlot(index: 0, key: 'jumat_legi', pasaranName: 'Legi'),
    JumatPasaranSlot(index: 1, key: 'jumat_pahing', pasaranName: 'Pahing'),
    JumatPasaranSlot(index: 2, key: 'jumat_pon', pasaranName: 'Pon'),
    JumatPasaranSlot(index: 3, key: 'jumat_wage', pasaranName: 'Wage'),
    JumatPasaranSlot(index: 4, key: 'jumat_kliwon', pasaranName: 'Kliwon'),
  ];
}

/// Data terstruktur petugas Sholat Jum'at (Khatib, Imam, Muadzin, Bilal) per pasaran.
class JumatPasaranDuty {
  final String khatib;
  final String imam;
  final String muadzin;
  final String bilal;

  const JumatPasaranDuty({
    this.khatib = '',
    this.imam = '',
    this.muadzin = '',
    this.bilal = '',
  });

  bool get isEmpty =>
      khatib.trim().isEmpty &&
      imam.trim().isEmpty &&
      muadzin.trim().isEmpty &&
      bilal.trim().isEmpty;

  factory JumatPasaranDuty.fromRaw(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const JumatPasaranDuty();
    var khatib = '';
    var imam = '';
    var muadzin = '';
    var bilal = '';
    for (final seg in trimmed.split(RegExp(r'[|;]'))) {
      final idx = seg.indexOf(':');
      if (idx <= 0) {
        if (seg.trim().isNotEmpty && khatib.isEmpty) khatib = seg.trim();
        continue;
      }
      final label = seg.substring(0, idx).trim().toLowerCase();
      final val = seg.substring(idx + 1).trim();
      if (val.isEmpty) continue;
      if (label.contains('khatib') || label.contains('khotib')) {
        khatib = val;
      } else if (label.contains('imam')) {
        imam = val;
      } else if (label.contains('muadzin') || label.contains('adzan')) {
        muadzin = val;
      } else if (label.contains('bilal')) {
        bilal = val;
      } else if (khatib.isEmpty) {
        khatib = val;
      }
    }
    return JumatPasaranDuty(
      khatib: khatib,
      imam: imam,
      muadzin: muadzin,
      bilal: bilal,
    );
  }

  /// Rakit format "Khatib : ... | Imam : ..." maks 139 karakter untuk panel LED.
  String toRaw() {
    final parts = <String>[];
    void addPart(String label, String value) {
      final clean = value.replaceAll(RegExp(r'[|;]'), ',').trim();
      if (clean.isNotEmpty) parts.add('$label : $clean');
    }

    addPart('Khatib', khatib);
    addPart('Imam', imam);
    addPart('Muadzin', muadzin);
    addPart('Bilal', bilal);
    final joined = parts.join(' | ');
    return joined.length > 139 ? joined.substring(0, 139).trimRight() : joined;
  }
}

class PrayerAudioConfig {
  final int qTrk;
  final int qFld;
  final bool qEn;
  final int qLeadMin;
  final int tTrk;
  final int tFld;
  final bool tEn;
  final int tLeadMin;
  final int aTrk;
  final int aFld;
  final bool aEn;
  final int iTrk;
  final int iFld;
  final bool iEn;
  final int qVol; // Volume Murotal & Tarkhim waktu ini (0 = Ikut Master, 1..30)
  final int aVol; // Volume Adzan & Iqomah waktu ini (0 = Ikut Master, 1..30)

  const PrayerAudioConfig({
    this.qTrk = 1,
    this.qFld = 0,
    this.qEn = false,
    this.qLeadMin = 15,
    this.tTrk = 2,
    this.tFld = 0,
    this.tEn = false,
    this.tLeadMin = 5,
    this.aTrk = 3,
    this.aFld = 0,
    this.aEn = true,
    this.iTrk = 4,
    this.iFld = 0,
    this.iEn = true,
    this.qVol = 0,
    this.aVol = 0,
  });

  PrayerAudioConfig copyWith({
    int? qTrk,
    int? qFld,
    bool? qEn,
    int? qLeadMin,
    int? tTrk,
    int? tFld,
    bool? tEn,
    int? tLeadMin,
    int? aTrk,
    int? aFld,
    bool? aEn,
    int? iTrk,
    int? iFld,
    bool? iEn,
    int? qVol,
    int? aVol,
  }) {
    return PrayerAudioConfig(
      qTrk: (qTrk ?? this.qTrk).clamp(1, 255),
      qFld: (qFld ?? this.qFld).clamp(0, 99),
      qEn: qEn ?? this.qEn,
      qLeadMin: qLeadMin ?? this.qLeadMin,
      tTrk: (tTrk ?? this.tTrk).clamp(1, 255),
      tFld: (tFld ?? this.tFld).clamp(0, 99),
      tEn: tEn ?? this.tEn,
      tLeadMin: tLeadMin ?? this.tLeadMin,
      aTrk: (aTrk ?? this.aTrk).clamp(1, 255),
      aFld: (aFld ?? this.aFld).clamp(0, 99),
      aEn: aEn ?? this.aEn,
      iTrk: (iTrk ?? this.iTrk).clamp(1, 255),
      iFld: (iFld ?? this.iFld).clamp(0, 99),
      iEn: iEn ?? this.iEn,
      qVol: (qVol ?? this.qVol).clamp(0, 30),
      aVol: (aVol ?? this.aVol).clamp(0, 30),
    );
  }
}

/// Satu kartu alarm / jadwal audio kustom yang dapat dinamai, diatur hari aktif, folder, track, volume & mode putar penuh.
class JwsCustomAlarm {
  static const List<String> namaHariSingkat = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];

  final String name;
  final int hour;
  final int minute;
  final int track;
  final int folder; // 0 = Root/Datar, 1..99 = Folder SD (/01../99)
  final bool enabled;
  final int daysMask; // bit0=Min..bit6=Sab (0x7F = setiap hari)
  final int durationMin; // 0 = putar sampai selesai penuh; 1..180 = batas menit opsional
  final int volume; // 0 = Ikut Master; 1..30 = Volume khusus kartu

  const JwsCustomAlarm({
    required this.name,
    this.hour = 4,
    this.minute = 0,
    this.track = 1,
    this.folder = 0,
    this.enabled = true,
    this.daysMask = 0x7F,
    this.durationMin = 0,
    this.volume = 0,
  });

  bool get playUntilFinished => durationMin <= 0;
  String get volumeLabel => volume <= 0 ? 'Ikut Master' : 'Vol $volume/30';
  String get trackLabel => labelFolderDanTrack(folder, track);

  JwsCustomAlarm copyWith({
    String? name,
    int? hour,
    int? minute,
    int? track,
    int? folder,
    bool? enabled,
    int? daysMask,
    int? durationMin,
    int? volume,
  }) {
    return JwsCustomAlarm(
      name: name ?? this.name,
      hour: (hour ?? this.hour).clamp(0, 23),
      minute: (minute ?? this.minute).clamp(0, 59),
      track: (track ?? this.track).clamp(1, 255),
      folder: (folder ?? this.folder).clamp(0, 99),
      enabled: enabled ?? this.enabled,
      daysMask: ((daysMask ?? this.daysMask) & 0x7F) == 0 ? 0x7F : ((daysMask ?? this.daysMask) & 0x7F),
      durationMin: (durationMin ?? this.durationMin).clamp(0, 180),
      volume: (volume ?? this.volume).clamp(0, 30),
    );
  }

  /// Format ringkas untuk disinkronkan ke ESP32 (`nama|jam|menit|track|aktif|hari|durasi|vol[|folder]`).
  String toWireString() {
    final bersih = name.replaceAll('|', ' ').trim();
    final safeName = bersih.isEmpty ? 'Alarm' : (bersih.length > 27 ? bersih.substring(0, 27) : bersih);
    final mask = (daysMask & 0x7F) == 0 ? 0x7F : (daysMask & 0x7F);
    final dasar = '$safeName|${hour.clamp(0, 23)}|${minute.clamp(0, 59)}|${track.clamp(1, 255)}|${enabled ? 1 : 0}|$mask|${durationMin.clamp(0, 180)}|${volume.clamp(0, 30)}';
    return folder > 0 ? '$dasar|${folder.clamp(0, 99)}' : dasar;
  }

  factory JwsCustomAlarm.fromWireString(String raw) {
    final parts = raw.split('|');
    final nm = parts.isNotEmpty && parts[0].trim().isNotEmpty ? parts[0].trim() : 'Alarm';
    final h = (parts.length > 1 ? int.tryParse(parts[1]) : null) ?? 4;
    final m = (parts.length > 2 ? int.tryParse(parts[2]) : null) ?? 0;
    final t = (parts.length > 3 ? int.tryParse(parts[3]) : null) ?? 1;
    final e = (parts.length > 4 ? int.tryParse(parts[4]) : null) ?? 0;
    final d = (parts.length > 5 ? int.tryParse(parts[5]) : null) ?? 0x7F;
    final u = (parts.length > 6 ? int.tryParse(parts[6]) : null) ?? 0;
    final v = (parts.length > 7 ? int.tryParse(parts[7]) : null) ?? 0;
    final f = (parts.length > 8 ? int.tryParse(parts[8]) : null) ?? 0;
    return JwsCustomAlarm(
      name: nm,
      hour: h.clamp(0, 23),
      minute: m.clamp(0, 59),
      track: t.clamp(1, 255),
      folder: f.clamp(0, 99),
      enabled: e != 0,
      daysMask: (d & 0x7F) == 0 ? 0x7F : (d & 0x7F),
      durationMin: u.clamp(0, 180),
      volume: v.clamp(0, 30),
    );
  }

  String get jamLabel =>
      '${hour.clamp(0, 23).toString().padLeft(2, '0')}:${minute.clamp(0, 59).toString().padLeft(2, '0')}';

  String get durasiLabel => playUntilFinished ? 'Sampai Selesai' : 'Maks $durationMin Mnt';

  String get hariLabel {
    final m = (daysMask & 0x7F) == 0 ? 0x7F : (daysMask & 0x7F);
    if (m == 0x7F) return 'Setiap Hari';
    if (m == 0x3E) return 'Sen–Jum';
    if (m == 0x41) return 'Akhir Pekan';
    if (m == 0x20) return 'Khusus Jum\'at';
    final aktif = <String>[];
    for (int i = 0; i < 7; i++) {
      if ((m & (1 << i)) != 0) aktif.add(namaHariSingkat[i]);
    }
    return aktif.join(', ');
  }
}

class JwsAudioSettings {
  static const int maxCustomAlarms = 8;
  static const List<String> eqNames = ['Normal', 'Pop', 'Rock', 'Jazz', 'Classic', 'Bass'];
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
  final List<JwsCustomAlarm> alarms;
  final int volume;
  // Ekstensi: Imsak/Sahur interaktif, Qori Jumat 2 Mode, Pengaman Relay & DND Malam
  final int imsakOffsetMin;
  final bool imsakEn;
  final int imsakTrk;
  final int imsakFld;
  final int imsakLeadMin;
  final bool imsakBeep;
  final bool sahurEn;
  final int sahurTrk;
  final int sahurFld;
  final int imsakDispSec;
  final int sahurFlags; // bit0=Khusus Ramadhan, bit1=Biarkan Sahur selesai, bit2=Buzzer Sahur
  final int imsakPreMin;
  final int imsakPreTrk;
  final int imsakPreFld;
  final int jfMode; // 0=Mati, 1=Ikuti Jadwal GPS, 2=Paten/Permanen
  final int jfTrk;
  final int jfTrkEnd;
  final int jfFld;
  final int jfLeadMin;
  final int jfFixHour;
  final int jfFixMinute;
  final int jfStopHour;
  final int jfStopMinute;
  final bool jfFixAdhan;
  final bool jfLoop;
  final int relayWarmupDs; // x100ms (0..50, bawaan 15 = 1500ms)
  final bool dndNight;
  final bool aBeep;
  final bool iBeep;
  final int sunnahBeep; // bit0=Terbit, bit1=Dhuha
  final int adzanDurMin; // Lama tampilan Adzan sebelum Iqomah (1..15 menit, bawaan 3)
  final int adzanBeepSec; // Lama bunyi buzzer alarm Adzan (5..180 detik, bawaan 20)
  final int eq; // Equalizer DFPlayer (0=Normal..5=Bass)
  final int jfVol; // Volume khusus Qori Jum'at (0=Ikut Master, 1..30)
  final int sahurVol; // Volume khusus Murotal Sahur (0=Ikut Master, 1..30)
  final int imsakVol; // Volume khusus Pra-Imsak & Imsak (0=Ikut Master, 1..30)
  final int nightVol; // Batas/Volume Mode Malam Audio (0=Ikut Normal, 1..30)
  final int audioFlags; // bit0=Soft-start fade-in, bit1=Adzan tetap penuh saat malam, bit2=Paksa nightVol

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
    this.alarms = const [
      JwsCustomAlarm(name: 'Alarm Harian', hour: 4, minute: 0, track: 1, enabled: false),
      JwsCustomAlarm(name: 'Jadwal Audio', hour: 6, minute: 0, track: 1, enabled: false),
    ],
    this.volume = 20,
    this.imsakOffsetMin = 10,
    this.imsakEn = false,
    this.imsakTrk = 5,
    this.imsakFld = 0,
    this.imsakLeadMin = 30,
    this.imsakBeep = true,
    this.sahurEn = false,
    this.sahurTrk = 1,
    this.sahurFld = 0,
    this.imsakDispSec = 60,
    this.sahurFlags = 2,
    this.imsakPreMin = 0,
    this.imsakPreTrk = 0,
    this.imsakPreFld = 0,
    this.jfMode = 1,
    this.jfTrk = 1,
    this.jfTrkEnd = 0,
    this.jfFld = 0,
    this.jfLeadMin = 60,
    this.jfFixHour = 11,
    this.jfFixMinute = 50,
    this.jfStopHour = 11,
    this.jfStopMinute = 50,
    this.jfFixAdhan = true,
    this.jfLoop = true,
    this.relayWarmupDs = 15,
    this.dndNight = false,
    this.aBeep = true,
    this.iBeep = true,
    this.sunnahBeep = 0,
    this.adzanDurMin = 3,
    this.adzanBeepSec = 20,
    this.eq = 0,
    this.jfVol = 0,
    this.sahurVol = 0,
    this.imsakVol = 0,
    this.nightVol = 0,
    this.audioFlags = 0,
  });

  bool get sahurRamadhanOnly => (sahurFlags & 1) != 0;
  bool get sahurLetFinish => (sahurFlags & 2) != 0;
  bool get sahurBeep => (sahurFlags & 4) != 0;
  bool get softStart => (audioFlags & 1) != 0;
  bool get nightAdzanFull => (audioFlags & 2) != 0;
  bool get nightForceVol => (audioFlags & 4) != 0;
  String get eqLabel => eqNames[eq.clamp(0, eqNames.length - 1)];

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
    List<JwsCustomAlarm>? alarms,
    int? volume,
    int? imsakOffsetMin,
    bool? imsakEn,
    int? imsakTrk,
    int? imsakFld,
    int? imsakLeadMin,
    bool? imsakBeep,
    bool? sahurEn,
    int? sahurTrk,
    int? sahurFld,
    int? imsakDispSec,
    int? sahurFlags,
    int? imsakPreMin,
    int? imsakPreTrk,
    int? imsakPreFld,
    int? jfMode,
    int? jfTrk,
    int? jfTrkEnd,
    int? jfFld,
    int? jfLeadMin,
    int? jfFixHour,
    int? jfFixMinute,
    int? jfStopHour,
    int? jfStopMinute,
    bool? jfFixAdhan,
    bool? jfLoop,
    int? relayWarmupDs,
    bool? dndNight,
    bool? aBeep,
    bool? iBeep,
    int? sunnahBeep,
    int? adzanDurMin,
    int? adzanBeepSec,
    int? eq,
    int? jfVol,
    int? sahurVol,
    int? imsakVol,
    int? nightVol,
    int? audioFlags,
  }) {
    List<JwsCustomAlarm> nextAlarms = alarms ?? List<JwsCustomAlarm>.from(this.alarms);
    if (alarms == null && (alH != null || alM != null || alTrk != null || alEn != null)) {
      if (nextAlarms.isEmpty) {
        nextAlarms = [
          JwsCustomAlarm(
            name: 'Alarm Harian',
            hour: alH ?? this.alH,
            minute: alM ?? this.alM,
            track: alTrk ?? this.alTrk,
            enabled: alEn ?? this.alEn,
          ),
        ];
      } else {
        nextAlarms[0] = nextAlarms[0].copyWith(hour: alH, minute: alM, track: alTrk, enabled: alEn);
      }
    }
    if (alarms == null && (scH != null || scM != null || scTrk != null || scEn != null)) {
      while (nextAlarms.length < 2) {
        nextAlarms.add(const JwsCustomAlarm(name: 'Jadwal Audio', hour: 6, minute: 0, track: 1, enabled: false));
      }
      nextAlarms[1] = nextAlarms[1].copyWith(hour: scH, minute: scM, track: scTrk, enabled: scEn);
    }
    return JwsAudioSettings(
      prayers: prayers ?? this.prayers,
      alH: alH ?? (nextAlarms.isNotEmpty ? nextAlarms[0].hour : this.alH),
      alM: alM ?? (nextAlarms.isNotEmpty ? nextAlarms[0].minute : this.alM),
      alTrk: alTrk ?? (nextAlarms.isNotEmpty ? nextAlarms[0].track : this.alTrk),
      alEn: alEn ?? (nextAlarms.isNotEmpty ? nextAlarms[0].enabled : this.alEn),
      scH: scH ?? (nextAlarms.length > 1 ? nextAlarms[1].hour : this.scH),
      scM: scM ?? (nextAlarms.length > 1 ? nextAlarms[1].minute : this.scM),
      scTrk: scTrk ?? (nextAlarms.length > 1 ? nextAlarms[1].track : this.scTrk),
      scEn: scEn ?? (nextAlarms.length > 1 ? nextAlarms[1].enabled : this.scEn),
      alarms: nextAlarms,
      volume: volume ?? this.volume,
      imsakOffsetMin: imsakOffsetMin ?? this.imsakOffsetMin,
      imsakEn: imsakEn ?? this.imsakEn,
      imsakTrk: (imsakTrk ?? this.imsakTrk).clamp(1, 255),
      imsakFld: (imsakFld ?? this.imsakFld).clamp(0, 99),
      imsakLeadMin: imsakLeadMin ?? this.imsakLeadMin,
      imsakBeep: imsakBeep ?? this.imsakBeep,
      sahurEn: sahurEn ?? this.sahurEn,
      sahurTrk: (sahurTrk ?? this.sahurTrk).clamp(1, 255),
      sahurFld: (sahurFld ?? this.sahurFld).clamp(0, 99),
      imsakDispSec: imsakDispSec ?? this.imsakDispSec,
      sahurFlags: sahurFlags ?? this.sahurFlags,
      imsakPreMin: imsakPreMin ?? this.imsakPreMin,
      imsakPreTrk: (imsakPreTrk ?? this.imsakPreTrk).clamp(0, 255),
      imsakPreFld: (imsakPreFld ?? this.imsakPreFld).clamp(0, 99),
      jfMode: jfMode ?? this.jfMode,
      jfTrk: (jfTrk ?? this.jfTrk).clamp(1, 255),
      jfTrkEnd: (jfTrkEnd ?? this.jfTrkEnd).clamp(0, 255),
      jfFld: (jfFld ?? this.jfFld).clamp(0, 99),
      jfLeadMin: jfLeadMin ?? this.jfLeadMin,
      jfFixHour: jfFixHour ?? this.jfFixHour,
      jfFixMinute: jfFixMinute ?? this.jfFixMinute,
      jfStopHour: jfStopHour ?? this.jfStopHour,
      jfStopMinute: jfStopMinute ?? this.jfStopMinute,
      jfFixAdhan: jfFixAdhan ?? this.jfFixAdhan,
      jfLoop: jfLoop ?? this.jfLoop,
      relayWarmupDs: relayWarmupDs ?? this.relayWarmupDs,
      dndNight: dndNight ?? this.dndNight,
      aBeep: aBeep ?? this.aBeep,
      iBeep: iBeep ?? this.iBeep,
      sunnahBeep: sunnahBeep ?? this.sunnahBeep,
      adzanDurMin: (adzanDurMin ?? this.adzanDurMin).clamp(1, 15),
      adzanBeepSec: (adzanBeepSec ?? this.adzanBeepSec).clamp(5, 180),
      eq: (eq ?? this.eq).clamp(0, 5),
      jfVol: (jfVol ?? this.jfVol).clamp(0, 30),
      sahurVol: (sahurVol ?? this.sahurVol).clamp(0, 30),
      imsakVol: (imsakVol ?? this.imsakVol).clamp(0, 30),
      nightVol: (nightVol ?? this.nightVol).clamp(0, 30),
      audioFlags: (audioFlags ?? this.audioFlags).clamp(0, 7),
    );
  }

  factory JwsAudioSettings.fromJson(Map<String, dynamic> json) {
    final list = <PrayerAudioConfig>[];
    for (int i = 0; i < 5; i++) {
      list.add(
        PrayerAudioConfig(
          qTrk: ((json['q${i}_trk'] as num?)?.toInt() ?? 1).clamp(1, 255),
          qFld: ((json['q${i}_fld'] as num?)?.toInt() ?? 0).clamp(0, 99),
          qEn: ((json['q${i}_en'] as num?)?.toInt() ?? 0) == 1,
          qLeadMin: ((json['q${i}_lead'] as num?)?.toInt() ?? 0).clamp(0, 60),
          tTrk: ((json['t${i}_trk'] as num?)?.toInt() ?? 2).clamp(1, 255),
          tFld: ((json['t${i}_fld'] as num?)?.toInt() ?? 0).clamp(0, 99),
          tEn: ((json['t${i}_en'] as num?)?.toInt() ?? 0) == 1,
          tLeadMin: ((json['t${i}_lead'] as num?)?.toInt() ?? 0).clamp(0, 30),
          aTrk: ((json['a${i}_trk'] as num?)?.toInt() ?? 3).clamp(1, 255),
          aFld: ((json['a${i}_fld'] as num?)?.toInt() ?? 0).clamp(0, 99),
          aEn: ((json['a${i}_en'] as num?)?.toInt() ?? 1) == 1,
          iTrk: ((json['i${i}_trk'] as num?)?.toInt() ?? 4).clamp(1, 255),
          iFld: ((json['i${i}_fld'] as num?)?.toInt() ?? 0).clamp(0, 99),
          iEn: ((json['i${i}_en'] as num?)?.toInt() ?? 1) == 1,
          qVol: ((json['q${i}_vol'] as num?)?.toInt() ?? 0).clamp(0, 30),
          aVol: ((json['a${i}_vol'] as num?)?.toInt() ?? 0).clamp(0, 30),
        ),
      );
    }
    final alH = ((json['al_h'] as num?)?.toInt() ?? 4).clamp(0, 23);
    final alM = ((json['al_m'] as num?)?.toInt() ?? 0).clamp(0, 59);
    final alTrk = ((json['al_trk'] as num?)?.toInt() ?? 1).clamp(1, 255);
    final alEn = ((json['al_en'] as num?)?.toInt() ?? 0) == 1;
    final scH = ((json['sc_h'] as num?)?.toInt() ?? 6).clamp(0, 23);
    final scM = ((json['sc_m'] as num?)?.toInt() ?? 0).clamp(0, 59);
    final scTrk = ((json['sc_trk'] as num?)?.toInt() ?? 1).clamp(1, 255);
    final scEn = ((json['sc_en'] as num?)?.toInt() ?? 0) == 1;

    final alarms = <JwsCustomAlarm>[];
    if (json.containsKey('al_cnt')) {
      final cnt = ((json['al_cnt'] as num?)?.toInt() ?? 0).clamp(0, maxCustomAlarms);
      for (int i = 0; i < cnt; i++) {
        final raw = json['al$i']?.toString() ?? '';
        if (raw.isNotEmpty) {
          alarms.add(JwsCustomAlarm.fromWireString(raw));
        }
      }
    } else {
      alarms.add(JwsCustomAlarm(name: 'Alarm Harian', hour: alH, minute: alM, track: alTrk, enabled: alEn));
      alarms.add(JwsCustomAlarm(name: 'Jadwal Audio', hour: scH, minute: scM, track: scTrk, enabled: scEn));
    }

    final imsakLead = ((json['imsak_lead'] as num?)?.toInt() ?? 0).clamp(0, 60);
    final imsakTrk = ((json['imsak_trk'] as num?)?.toInt() ?? 5).clamp(1, 255);
    final hasSahurEn = json.containsKey('sahur_en');

    return JwsAudioSettings(
      prayers: list,
      alH: alarms.isNotEmpty ? alarms[0].hour : alH,
      alM: alarms.isNotEmpty ? alarms[0].minute : alM,
      alTrk: alarms.isNotEmpty ? alarms[0].track : alTrk,
      alEn: alarms.isNotEmpty ? alarms[0].enabled : alEn,
      scH: alarms.length > 1 ? alarms[1].hour : scH,
      scM: alarms.length > 1 ? alarms[1].minute : scM,
      scTrk: alarms.length > 1 ? alarms[1].track : scTrk,
      scEn: alarms.length > 1 ? alarms[1].enabled : scEn,
      alarms: alarms,
      volume: ((json['audio_vol'] as num?)?.toInt() ?? 20).clamp(0, 30),
      imsakOffsetMin: ((json['imsak_off'] as num?)?.toInt() ?? 10).clamp(5, 30),
      imsakEn: ((json['imsak_en'] as num?)?.toInt() ?? 0) == 1,
      imsakTrk: imsakTrk,
      imsakFld: ((json['imsak_fld'] as num?)?.toInt() ?? 0).clamp(0, 99),
      imsakLeadMin: imsakLead,
      imsakBeep: ((json['imsak_beep'] as num?)?.toInt() ?? 1) == 1,
      sahurEn: hasSahurEn ? ((json['sahur_en'] as num?)?.toInt() ?? 0) == 1 : imsakLead > 0,
      sahurTrk: ((json['sahur_trk'] as num?)?.toInt() ?? imsakTrk).clamp(1, 255),
      sahurFld: ((json['sahur_fld'] as num?)?.toInt() ?? 0).clamp(0, 99),
      imsakDispSec: ((json['imsak_disp_sec'] as num?)?.toInt() ?? 60).clamp(15, 240),
      sahurFlags: ((json['sahur_flags'] as num?)?.toInt() ?? 2).clamp(0, 7),
      imsakPreMin: ((json['imsak_pre_min'] as num?)?.toInt() ?? 0).clamp(0, 15),
      imsakPreTrk: ((json['imsak_pre_trk'] as num?)?.toInt() ?? 0).clamp(0, 255),
      imsakPreFld: ((json['imsak_pre_fld'] as num?)?.toInt() ?? 0).clamp(0, 99),
      jfMode: ((json['jf_mode'] as num?)?.toInt() ?? 1).clamp(0, 2),
      jfTrk: ((json['jf_trk'] as num?)?.toInt() ?? 1).clamp(1, 255),
      jfTrkEnd: ((json['jf_trk_end'] as num?)?.toInt() ?? 0).clamp(0, 255),
      jfFld: ((json['jf_fld'] as num?)?.toInt() ?? 0).clamp(0, 99),
      jfLeadMin: ((json['jf_lead'] as num?)?.toInt() ?? 60).clamp(1, 120),
      jfFixHour: ((json['jf_fix_h'] as num?)?.toInt() ?? 11).clamp(0, 23),
      jfFixMinute: ((json['jf_fix_m'] as num?)?.toInt() ?? 50).clamp(0, 59),
      jfStopHour: ((json['jf_stop_h'] as num?)?.toInt() ?? 11).clamp(0, 23),
      jfStopMinute: ((json['jf_stop_m'] as num?)?.toInt() ?? 50).clamp(0, 59),
      jfFixAdhan: ((json['jf_fix_adhan'] as num?)?.toInt() ?? 1) == 1,
      jfLoop: ((json['jf_loop'] as num?)?.toInt() ?? 1) == 1,
      relayWarmupDs: ((json['relay_warmup_ds'] as num?)?.toInt() ?? 15).clamp(0, 50),
      dndNight: ((json['dnd_night'] as num?)?.toInt() ?? 0) == 1,
      aBeep: ((json['a_beep'] as num?)?.toInt() ?? 1) == 1,
      iBeep: ((json['i_beep'] as num?)?.toInt() ?? 1) == 1,
      sunnahBeep: ((json['sunnah_beep'] as num?)?.toInt() ?? 0).clamp(0, 3),
      adzanDurMin: () {
        final v = (json['adzan_dur'] as num?)?.toInt() ?? 3;
        return v <= 0 ? 3 : v.clamp(1, 15);
      }(),
      adzanBeepSec: () {
        final v = (json['adzan_beep'] as num?)?.toInt() ?? 20;
        return v <= 0 ? 20 : v.clamp(5, 180);
      }(),
      eq: ((json['audio_eq'] as num?)?.toInt() ?? 0).clamp(0, 5),
      jfVol: ((json['jf_vol'] as num?)?.toInt() ?? 0).clamp(0, 30),
      sahurVol: ((json['sahur_vol'] as num?)?.toInt() ?? 0).clamp(0, 30),
      imsakVol: ((json['imsak_vol'] as num?)?.toInt() ?? 0).clamp(0, 30),
      nightVol: ((json['night_vol'] as num?)?.toInt() ?? 0).clamp(0, 30),
      audioFlags: ((json['audio_flags'] as num?)?.toInt() ?? 0).clamp(0, 7),
    );
  }

  Map<String, dynamic> toJson() {
    final bounded = alarms.take(maxCustomAlarms).toList();
    final map = <String, dynamic>{
      'al_h': bounded.isNotEmpty ? bounded[0].hour : alH,
      'al_m': bounded.isNotEmpty ? bounded[0].minute : alM,
      'al_trk': bounded.isNotEmpty ? bounded[0].track : alTrk,
      'al_en': (bounded.isNotEmpty ? bounded[0].enabled : alEn) ? 1 : 0,
      'sc_h': bounded.length > 1 ? bounded[1].hour : scH,
      'sc_m': bounded.length > 1 ? bounded[1].minute : scM,
      'sc_trk': bounded.length > 1 ? bounded[1].track : scTrk,
      'sc_en': (bounded.length > 1 ? bounded[1].enabled : scEn) ? 1 : 0,
      'al_cnt': bounded.length,
      'audio_vol': volume,
      'imsak_off': imsakOffsetMin,
      'imsak_en': imsakEn ? 1 : 0,
      'imsak_trk': imsakTrk,
      'imsak_fld': imsakFld,
      'imsak_lead': imsakLeadMin,
      'imsak_beep': imsakBeep ? 1 : 0,
      'sahur_en': sahurEn ? 1 : 0,
      'sahur_trk': sahurTrk,
      'sahur_fld': sahurFld,
      'imsak_disp_sec': imsakDispSec,
      'sahur_flags': sahurFlags,
      'imsak_pre_min': imsakPreMin,
      'imsak_pre_trk': imsakPreTrk,
      'imsak_pre_fld': imsakPreFld,
      'jf_mode': jfMode,
      'jf_trk': jfTrk,
      'jf_trk_end': jfTrkEnd,
      'jf_fld': jfFld,
      'jf_lead': jfLeadMin,
      'jf_fix_h': jfFixHour,
      'jf_fix_m': jfFixMinute,
      'jf_stop_h': jfStopHour,
      'jf_stop_m': jfStopMinute,
      'jf_fix_adhan': jfFixAdhan ? 1 : 0,
      'jf_loop': jfLoop ? 1 : 0,
      'relay_warmup_ds': relayWarmupDs,
      'dnd_night': dndNight ? 1 : 0,
      'a_beep': aBeep ? 1 : 0,
      'i_beep': iBeep ? 1 : 0,
      'sunnah_beep': sunnahBeep,
      'adzan_dur': adzanDurMin,
      'adzan_beep': adzanBeepSec,
      'audio_eq': eq,
      'jf_vol': jfVol,
      'sahur_vol': sahurVol,
      'imsak_vol': imsakVol,
      'night_vol': nightVol,
      'audio_flags': audioFlags,
    };
    for (int i = 0; i < bounded.length; i++) {
      map['al$i'] = bounded[i].toWireString();
    }
    for (int i = 0; i < 5 && i < prayers.length; i++) {
      final p = prayers[i];
      map['q${i}_trk'] = p.qTrk;
      map['q${i}_fld'] = p.qFld;
      map['q${i}_en'] = p.qEn ? 1 : 0;
      map['q${i}_lead'] = p.qLeadMin;
      map['t${i}_trk'] = p.tTrk;
      map['t${i}_fld'] = p.tFld;
      map['t${i}_en'] = p.tEn ? 1 : 0;
      map['t${i}_lead'] = p.tLeadMin;
      map['a${i}_trk'] = p.aTrk;
      map['a${i}_fld'] = p.aFld;
      map['a${i}_en'] = p.aEn ? 1 : 0;
      map['i${i}_trk'] = p.iTrk;
      map['i${i}_fld'] = p.iFld;
      map['i${i}_en'] = p.iEn ? 1 : 0;
      map['q${i}_vol'] = p.qVol;
      map['a${i}_vol'] = p.aVol;
    }
    return map;
  }
}

/// Pemetaan pinout GPIO ESP32 untuk panel HUB75, I2C RTC, DFPlayer, buzzer, relay, dan saklar mode.
class JwsPinoutConfig {
  final int r1;
  final int g1;
  final int b1;
  final int r2;
  final int g2;
  final int b2;
  final int a;
  final int b;
  final int c;
  final int d;
  final int e;
  final int lat;
  final int oe;
  final int clk;
  final int buzz;
  final int buzzOn;
  final int buzzOff;
  final int sda;
  final int scl;
  final int rxd2;
  final int txd2;
  final int relay;
  final int switchPin;

  const JwsPinoutConfig({
    this.r1 = 2,
    this.g1 = 15,
    this.b1 = 4,
    this.r2 = 16,
    this.g2 = 27,
    this.b2 = 17,
    this.a = 5,
    this.b = 18,
    this.c = 19,
    this.d = 21,
    this.e = -1,
    this.lat = 26,
    this.oe = 25,
    this.clk = 22,
    this.buzz = 23,
    this.buzzOn = 1,
    this.buzzOff = 0,
    this.sda = 33,
    this.scl = 32,
    this.rxd2 = 13,
    this.txd2 = 14,
    this.relay = 12,
    this.switchPin = 34,
  });

  factory JwsPinoutConfig.preset(int pcbType) {
    return switch (pcbType) {
      1 => const JwsPinoutConfig(
          e: 13,
          buzz: 12,
          buzzOn: 1,
          buzzOff: 0,
          sda: 32,
          scl: 33,
          rxd2: 35,
          txd2: 23,
          relay: -1,
        ),
      3 => const JwsPinoutConfig(
          buzz: 12,
          buzzOn: 1,
          buzzOff: 0,
          sda: 23,
          scl: 13,
          rxd2: 14,
          txd2: 27,
          relay: -1,
        ),
      4 => const JwsPinoutConfig(
          buzz: 23,
          buzzOn: 1,
          buzzOff: 0,
          sda: 32,
          scl: 33,
          rxd2: 1,
          txd2: -1,
          relay: -1,
        ),
      _ => const JwsPinoutConfig(), // Default: PCB Tipe B (PCB Hijau)
    };
  }

  JwsPinoutConfig copyWith({
    int? r1,
    int? g1,
    int? b1,
    int? r2,
    int? g2,
    int? b2,
    int? a,
    int? b,
    int? c,
    int? d,
    int? e,
    int? lat,
    int? oe,
    int? clk,
    int? buzz,
    int? buzzOn,
    int? buzzOff,
    int? sda,
    int? scl,
    int? rxd2,
    int? txd2,
    int? relay,
    int? switchPin,
  }) {
    return JwsPinoutConfig(
      r1: r1 ?? this.r1,
      g1: g1 ?? this.g1,
      b1: b1 ?? this.b1,
      r2: r2 ?? this.r2,
      g2: g2 ?? this.g2,
      b2: b2 ?? this.b2,
      a: a ?? this.a,
      b: b ?? this.b,
      c: c ?? this.c,
      d: d ?? this.d,
      e: e ?? this.e,
      lat: lat ?? this.lat,
      oe: oe ?? this.oe,
      clk: clk ?? this.clk,
      buzz: buzz ?? this.buzz,
      buzzOn: buzzOn ?? this.buzzOn,
      buzzOff: buzzOff ?? this.buzzOff,
      sda: sda ?? this.sda,
      scl: scl ?? this.scl,
      rxd2: rxd2 ?? this.rxd2,
      txd2: txd2 ?? this.txd2,
      relay: relay ?? this.relay,
      switchPin: switchPin ?? this.switchPin,
    );
  }

  factory JwsPinoutConfig.fromJson(Map<String, dynamic>? json, {int fallbackPcb = 2}) {
    final base = JwsPinoutConfig.preset(fallbackPcb);
    if (json == null) return base;
    int p(String key, int def) => (json[key] as num?)?.toInt() ?? def;
    return JwsPinoutConfig(
      r1: p('r1', base.r1),
      g1: p('g1', base.g1),
      b1: p('b1', base.b1),
      r2: p('r2', base.r2),
      g2: p('g2', base.g2),
      b2: p('b2', base.b2),
      a: p('a', base.a),
      b: p('b', base.b),
      c: p('c', base.c),
      d: p('d', base.d),
      e: p('e', base.e),
      lat: p('lat', base.lat),
      oe: p('oe', base.oe),
      clk: p('clk', base.clk),
      buzz: p('buzz', base.buzz),
      buzzOn: p('buzz_on', base.buzzOn),
      buzzOff: p('buzz_off', base.buzzOff),
      sda: p('sda', base.sda),
      scl: p('scl', base.scl),
      rxd2: p('rxd2', base.rxd2),
      txd2: p('txd2', base.txd2),
      relay: p('relay', base.relay),
      switchPin: p('switch_pin', base.switchPin),
    );
  }

  Map<String, dynamic> toJson() => {
        'r1': r1,
        'g1': g1,
        'b1': b1,
        'r2': r2,
        'g2': g2,
        'b2': b2,
        'a': a,
        'b': b,
        'c': c,
        'd': d,
        'e': e,
        'lat': lat,
        'oe': oe,
        'clk': clk,
        'buzz': buzz,
        'buzz_on': buzzOn,
        'buzz_off': buzzOff,
        'sda': sda,
        'scl': scl,
        'rxd2': rxd2,
        'txd2': txd2,
        'relay': relay,
        'switch_pin': switchPin,
      };

  static bool _isValidEspGpio(int pin) {
    if (pin < 0 || pin > 39) return false;
    if (pin >= 6 && pin <= 11) return false;
    return pin != 20 && pin != 24 && (pin < 28 || pin > 31);
  }

  /// Validasi anti-brick pinout GPIO ESP32 (sinkron dengan validasiPinoutJws di firmware).
  String? validate({bool strictConflict = true}) {
    final checks = <({String nama, int pin, bool wajib, bool inputOnlyOk})>[
      (nama: 'R1', pin: r1, wajib: true, inputOnlyOk: false),
      (nama: 'G1', pin: g1, wajib: true, inputOnlyOk: false),
      (nama: 'B1', pin: b1, wajib: true, inputOnlyOk: false),
      (nama: 'R2', pin: r2, wajib: true, inputOnlyOk: false),
      (nama: 'G2', pin: g2, wajib: true, inputOnlyOk: false),
      (nama: 'B2', pin: b2, wajib: true, inputOnlyOk: false),
      (nama: 'A', pin: a, wajib: true, inputOnlyOk: false),
      (nama: 'B', pin: b, wajib: true, inputOnlyOk: false),
      (nama: 'C', pin: c, wajib: true, inputOnlyOk: false),
      (nama: 'D', pin: d, wajib: false, inputOnlyOk: false),
      (nama: 'E', pin: e, wajib: false, inputOnlyOk: false),
      (nama: 'LAT', pin: lat, wajib: true, inputOnlyOk: false),
      (nama: 'OE', pin: oe, wajib: true, inputOnlyOk: false),
      (nama: 'CLK', pin: clk, wajib: true, inputOnlyOk: false),
      (nama: 'BUZZ', pin: buzz, wajib: false, inputOnlyOk: false),
      (nama: 'SDA', pin: sda, wajib: false, inputOnlyOk: false),
      (nama: 'SCL', pin: scl, wajib: false, inputOnlyOk: false),
      (nama: 'RXD2', pin: rxd2, wajib: false, inputOnlyOk: true),
      (nama: 'TXD2', pin: txd2, wajib: false, inputOnlyOk: false),
      (nama: 'RELAY', pin: relay, wajib: false, inputOnlyOk: false),
      (nama: 'SWITCH', pin: switchPin, wajib: false, inputOnlyOk: true),
    ];

    final used = <int, String>{};
    for (final c in checks) {
      if (c.pin == -1) {
        if (c.wajib) return 'Pin wajib ${c.nama} tidak boleh -1';
        continue;
      }
      if (c.pin >= 6 && c.pin <= 11) {
        return 'Pin ${c.nama} (GPIO ${c.pin}) terpakai Flash SPI ESP32';
      }
      if (!_isValidEspGpio(c.pin)) {
        return 'Pin ${c.nama} (GPIO ${c.pin}) tidak tersedia di ESP32';
      }
      if (!c.inputOnlyOk && c.pin >= 34 && c.pin <= 39) {
        return 'Pin output ${c.nama} (GPIO ${c.pin}) khusus input-only';
      }
      if (strictConflict) {
        final prev = used[c.pin];
        if (prev != null) {
          return 'Bentrok GPIO ${c.pin} antara $prev dan ${c.nama}';
        }
        used[c.pin] = c.nama;
      }
    }
    if (buzz != -1 && (buzzOn == buzzOff || (buzzOn != 0 && buzzOn != 1) || (buzzOff != 0 && buzzOff != 1))) {
      return 'Logika BUZZ_ON dan BUZZ_OFF harus 0/1 berbeda';
    }
    return null;
  }
}

class JwsDisplayModeOption {
  final int id;
  final String label;
  final String description;

  const JwsDisplayModeOption({
    required this.id,
    required this.label,
    required this.description,
  });

  static const List<JwsDisplayModeOption> presets = [
    JwsDisplayModeOption(
      id: 0,
      label: 'Kaligrafi & Jadwal',
      description: 'Kaligrafi Muhammad/Allah hijau, jam merah, kolom jadwal & teks berjalan',
    ),
    JwsDisplayModeOption(
      id: 1,
      label: 'Bingkai Emas',
      description: 'Kaligrafi bingkai emas kuning, jam merah & jadwal sholat berikutnya',
    ),
    JwsDisplayModeOption(
      id: 2,
      label: 'Multi-Jadwal Lengkap',
      description: 'Tampilkan jam, penanda NEXT & daftar jadwal fardhu lengkap',
    ),
    JwsDisplayModeOption(
      id: 3,
      label: 'Kufi & Petugas Jum\'at',
      description: 'Kaligrafi Kufi biru-putih, Khatib/Imam (pisahkan dengan "|")',
    ),
    JwsDisplayModeOption(
      id: 4,
      label: 'Minimalis Malam',
      description: 'Tampilan tenang minim cahaya saat malam hari',
    ),
    JwsDisplayModeOption(
      id: 5,
      label: 'Otomatis',
      description: 'Berganti otomatis seluruh mode dari 0 sampai terakhir tiap 15 detik',
    ),
    JwsDisplayModeOption(
      id: 6,
      label: 'Jam Besar & Info',
      description: 'Jam merah tinggi penuh, jadwal berikutnya & info masjid layar penuh (tanpa kaligrafi)',
    ),
    JwsDisplayModeOption(
      id: 7,
      label: 'Running Text Penuh',
      description: 'Teks berjalan layar penuh tanpa kaligrafi dengan setelan warna RGB, ukuran, pelangi & bingkai',
    ),
    JwsDisplayModeOption(
      id: 8,
      label: 'Hijriah & Jawa',
      description: 'Jam merah penuh, hari Pasaran Jawa / Masehi, tanggal Hijriah & info berjalan',
    ),
    JwsDisplayModeOption(
      id: 9,
      label: 'Kas & Infaq Masjid',
      description: 'Papan laporan keuangan kas & infaq masjid berlabel otomatis (pemisah "|")',
    ),
    JwsDisplayModeOption(
      id: 10,
      label: 'Jam Penuh & Jadwal',
      description: 'Jam rapat setinggi layar di kiri, jadwal sholat & teks di kanan (adaptif P10/P5/P4/P2)',
    ),
    JwsDisplayModeOption(
      id: 11,
      label: 'Jam Tumpuk Detik',
      description: 'Jam besar + menit/detik bertumpuk di kiri, jadwal sholat & teks di kanan (adaptif P10/P5/P4/P2)',
    ),
  ];
}

class ElemenWarnaDef {
  final int id;
  final String key;
  final String label;
  final String subtitle;
  final int defaultColor565;
  final bool isBitmap;

  const ElemenWarnaDef({
    required this.id,
    required this.key,
    required this.label,
    required this.subtitle,
    required this.defaultColor565,
    required this.isBitmap,
  });

  ElemenWarnaConfig get defaultConfig => ElemenWarnaConfig(
        mode: 0,
        color565: defaultColor565,
        delayMs: 40,
      );
}

class ElemenWarnaConfig {
  /// 0 = Bawaan Mode, 1 = Statik RGB565, 2 = Auto RGB berdasar delayMs.
  final int mode;
  final int color565;
  final int delayMs;

  const ElemenWarnaConfig({
    this.mode = 0,
    this.color565 = 0xFFE0,
    this.delayMs = 40,
  });

  Color get color => MessageStyle.rgb565ToColor(color565);

  String get modeLabel {
    switch (mode) {
      case 1:
        return 'Statik';
      case 2:
        return 'Auto RGB';
      default:
        return 'Bawaan Mode';
    }
  }

  ElemenWarnaConfig copyWith({
    int? mode,
    int? color565,
    int? delayMs,
  }) {
    return ElemenWarnaConfig(
      mode: (mode ?? this.mode).clamp(0, 2),
      color565: (color565 ?? this.color565) & 0xFFFF,
      delayMs: (delayMs ?? this.delayMs).clamp(10, 10000),
    );
  }

  factory ElemenWarnaConfig.fromJson(
    Map<String, dynamic>? json, {
    required int fallbackColor565,
  }) {
    if (json == null) {
      return ElemenWarnaConfig(color565: fallbackColor565);
    }
    return ElemenWarnaConfig(
      mode: ((json['m'] as num?)?.toInt() ?? 0).clamp(0, 2),
      color565: ((json['c'] as num?)?.toInt() ?? fallbackColor565) & 0xFFFF,
      delayMs: ((json['d'] as num?)?.toInt() ?? 40).clamp(10, 10000),
    );
  }

  Map<String, dynamic> toJson() => {
        'm': mode.clamp(0, 2),
        'c': color565 & 0xFFFF,
        'd': delayMs.clamp(10, 10000),
      };
}

class TemaWarnaPanel {
  final Map<String, ElemenWarnaConfig> items;

  const TemaWarnaPanel({this.items = const {}});

  static const List<ElemenWarnaDef> presets = [
    ElemenWarnaDef(
      id: 0,
      key: 'jam',
      label: 'Jam Utama',
      subtitle: 'Angka jam besar, titik dua berkedip & detik',
      defaultColor565: 0xF800,
      isBitmap: false,
    ),
    ElemenWarnaDef(
      id: 1,
      key: 'lbl',
      label: 'Label Sholat & Judul',
      subtitle: 'Nama waktu sholat (Subuh..Isya) & judul daftar',
      defaultColor565: 0x07FF,
      isBitmap: false,
    ),
    ElemenWarnaDef(
      id: 2,
      key: 'jdw',
      label: 'Jam Sholat & Daftar',
      subtitle: 'Angka jadwal 5 waktu & isi laporan masjid',
      defaultColor565: 0xFFFF,
      isBitmap: false,
    ),
    ElemenWarnaDef(
      id: 3,
      key: 'tgl',
      label: 'Tanggal & Garis Progres',
      subtitle: 'Tanggal Masehi/Hijriah, Pasaran Jawa & progres waktu',
      defaultColor565: 0x07E0,
      isBitmap: false,
    ),
    ElemenWarnaDef(
      id: 4,
      key: 'srt',
      label: 'Penanda & Sorot Aktif',
      subtitle: 'Waktu sholat berikutnya, hitungan mundur & aksen aktif',
      defaultColor565: 0xFFE0,
      isBitmap: false,
    ),
    ElemenWarnaDef(
      id: 5,
      key: 'tks',
      label: 'Teks Berjalan & Pengumuman',
      subtitle: 'Running text, teks sholat/Jum\'at & efek Pelangi',
      defaultColor565: 0xFFE0,
      isBitmap: false,
    ),
    ElemenWarnaDef(
      id: 6,
      key: 'b_kiri',
      label: 'Ikon Kaligrafi Kiri',
      subtitle: 'Bitmap Muhammad SAW (Organik, Kufi Emas & Kufi Murabba)',
      defaultColor565: 0x07E0,
      isBitmap: true,
    ),
    ElemenWarnaDef(
      id: 7,
      key: 'b_knan',
      label: 'Ikon Kaligrafi Kanan',
      subtitle: 'Bitmap Lafadz Allah (Organik, Kufi Emas & Kufi Murabba)',
      defaultColor565: 0x07E0,
      isBitmap: true,
    ),
    ElemenWarnaDef(
      id: 8,
      key: 'b_frm',
      label: 'Ornamen Bingkai Bitmap',
      subtitle: 'Bingkai sisi kaligrafi & bingkai Mode 7',
      defaultColor565: 0x07FF,
      isBitmap: true,
    ),
    ElemenWarnaDef(
      id: 9,
      key: 'b_ikn',
      label: 'Ikon Bitmap Muadzin',
      subtitle: 'Ikon Muadzin 32x32 saat tampil layar Adzan, Iqomah & Imsak',
      defaultColor565: 0x07E0,
      isBitmap: true,
    ),
  ];

  static ElemenWarnaDef presetForKey(String key) => presets.firstWhere(
        (p) => p.key == key,
        orElse: () => presets.first,
      );

  ElemenWarnaConfig element(String key) =>
      items[key] ?? presetForKey(key).defaultConfig;

  bool get hasAutoRgb => presets.any((p) => element(p.key).mode == 2);
  bool get hasCustomColor => presets.any((p) => element(p.key).mode != 0);

  TemaWarnaPanel copyWithElement(String key, ElemenWarnaConfig config) {
    final next = <String, ElemenWarnaConfig>{
      for (final p in presets) p.key: element(p.key),
    };
    next[key] = config;
    return TemaWarnaPanel(items: Map.unmodifiable(next));
  }

  TemaWarnaPanel applyBatch({
    required bool bitmapOnly,
    required int mode,
    int? color565,
    int? delayMs,
  }) {
    final next = <String, ElemenWarnaConfig>{};
    for (final p in presets) {
      final cur = element(p.key);
      if (bitmapOnly && !p.isBitmap) {
        next[p.key] = cur;
      } else {
        next[p.key] = cur.copyWith(
          mode: mode,
          color565: color565 ?? cur.color565,
          delayMs: delayMs ?? cur.delayMs,
        );
      }
    }
    return TemaWarnaPanel(items: Map.unmodifiable(next));
  }

  TemaWarnaPanel resetDefaults() => const TemaWarnaPanel();

  factory TemaWarnaPanel.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) return const TemaWarnaPanel();
    final map = <String, ElemenWarnaConfig>{};
    for (final p in presets) {
      final raw = json[p.key];
      map[p.key] = ElemenWarnaConfig.fromJson(
        raw is Map ? raw.cast<String, dynamic>() : null,
        fallbackColor565: p.defaultColor565,
      );
    }
    return TemaWarnaPanel(items: Map.unmodifiable(map));
  }

  Map<String, dynamic> toJson() => {
        for (final p in presets) p.key: element(p.key).toJson(),
      };
}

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
