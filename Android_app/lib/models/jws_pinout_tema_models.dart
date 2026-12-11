part of 'jws_models.dart';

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
