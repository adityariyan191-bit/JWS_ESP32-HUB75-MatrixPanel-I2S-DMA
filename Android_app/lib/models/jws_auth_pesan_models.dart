part of 'jws_models.dart';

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
