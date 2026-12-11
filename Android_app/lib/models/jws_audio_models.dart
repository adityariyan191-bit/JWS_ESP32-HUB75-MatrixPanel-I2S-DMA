part of 'jws_models.dart';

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
