import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Metadata hasil verifikasi kapsul OTA terenkripsi format `JWSPKG01`.
class JwsFirmwareCapsuleInfo {
  final int versionCode;
  final int pcbMask;
  final int payloadSize;
  final int totalBytes;
  final String version;
  final String capsuleSha256;

  const JwsFirmwareCapsuleInfo({
    required this.versionCode,
    required this.pcbMask,
    required this.payloadSize,
    required this.totalBytes,
    required this.version,
    required this.capsuleSha256,
  });

  bool compatibleWithPcb(int pcbConfig) =>
      pcbMask == 0 || pcbConfig <= 0 || pcbMask == pcbConfig;
}

class JwsProtocol {
  static const String defaultSsid = 'AL_JANNAH_JWS';
  static const String defaultMasjidName = 'MASJID AL-JANNAH';
  static const String defaultPassword = '123456789';

  /// Kunci publik ECDSA P-256 (secp256r1 uncompressed 65B) hanya untuk VERIFIKASI tanda tangan resmi.
  /// Kunci privat HANYA ada di server Portal Web — mustahil membuat keygen/OTA palsu dari APK.
  static const String authPublicKeyHex =
      '04878CE7178D18F97475F0E8AE6658E3BE0438A227D2C019E835BB2A99C12690'
      'AE2BECA207028F12EB8BE655184983D268C57701F54149692DD0B6865A49746BE0';

  /// Kunci terpisah khusus WiFi pairing awal pabrik (tidak terkait lisensi maupun enkripsi OTA).
  static const String factoryWifiSecret = 'JWS-ALJANNAH-WIFI-AP-PROV-2026';
  static const String defaultIp = '11.11.11.11';

  /// Menurunkan sandi WiFi AP standar unik per chip menggunakan HMAC-SHA256.
  static String deriveDefaultApPassword(String deviceId) {
    final cleanId = deviceId.trim().toUpperCase();
    final id = cleanId.isNotEmpty ? cleanId : 'JWS-000000-0000';
    final hmac = Hmac(sha256, utf8.encode(factoryWifiSecret));
    final digest = hmac.convert(utf8.encode('wifi-ap:$id')).bytes;
    final hex8 = digest
        .take(4)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
    return 'JWS@$hex8';
  }

  /// Menormalisasi kode aktivasi resmi `JWS2.<P|S>.<W>x<H>.<C>x<R>.<EPOCH>.<86-char-base64url>`.
  static String normalizeLicenseCode(String rawCode) {
    final clean = rawCode.replaceAll(RegExp(r'\s+'), '');
    final m = RegExp(
      r'^jws2\.([ps])\.(\d+)x(\d+)\.(\d+)x(\d+)\.(\d+)\.([A-Za-z0-9_-]{86})$',
      caseSensitive: false,
    ).firstMatch(clean);
    if (m == null) return '';
    return 'JWS2.${m.group(1)!.toUpperCase()}.${m.group(2)!}x${m.group(3)!}.${m.group(4)!}x${m.group(5)!}.${m.group(6)!}.${m.group(7)!}';
  }

  /// Mengurai metadata panel dan sesi dari kode aktivasi JWS2 untuk validasi dini sebelum kirim.
  static ({String tierTag, int width, int height, int cols, int rows, int epoch})?
      parseLicenseCodeMeta(String rawCode) {
    final norm = normalizeLicenseCode(rawCode);
    if (norm.isEmpty) return null;
    final parts = norm.split('.');
    final dim = parts[2].split('x');
    final grid = parts[3].split('x');
    return (
      tierTag: parts[1],
      width: int.parse(dim[0]),
      height: int.parse(dim[1]),
      cols: int.parse(grid[0]),
      rows: int.parse(grid[1]),
      epoch: int.parse(parts[4]),
    );
  }

  /// Membentuk ringkasan permintaan aktivasi agar mudah ditempel di Portal Web Admin/Customer.
  static String buildLicenseRequestString({
    required String deviceId,
    required int panelWidth,
    required int panelHeight,
    required int panelCols,
    required int panelRows,
    required int licenseEpoch,
  }) =>
      '${deviceId.trim().toUpperCase()}|${panelWidth}x$panelHeight|${panelCols}x$panelRows|E$licenseEpoch';
  static const int defaultPort = 137;
  static const int tcpConnectTimeoutMs = 5000;
  static const int tcpReadTimeoutMs = 3000;

  static final RegExp deviceIdPattern = RegExp(
    r'JWS-[0-9A-F]{6}-[0-9A-F]{4}',
    caseSensitive: false,
  );

  static String? extractDeviceIdFromSsid(String ssid) {
    final m = deviceIdPattern.firstMatch(ssid);
    return m?.group(0)?.toUpperCase();
  }

  static bool isJwsApSsid(String ssid, {String? knownSsid}) {
    final clean = ssid.trim();
    if (clean.isEmpty) return false;
    if (clean == defaultSsid) return true;
    if (knownSsid != null && knownSsid.isNotEmpty && clean == knownSsid) return true;
    return deviceIdPattern.hasMatch(clean);
  }

  static String _bersihkanNamaSsid(String raw) {
    return raw
        .replaceAll(RegExp(r'[^\x20-\x7E]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[ \-_]+'), '')
        .replaceAll(RegExp(r"[ \-_.']+$"), '');
  }

  /// Membentuk SSID AP default `<Nama Masjid/Mushola>_<Device_ID>` maks 31 karakter.
  static String buildDefaultApSsid(String masjidName, {String? deviceId}) {
    final rawId = (deviceId ?? '').trim().toUpperCase();
    final cleanId = rawId.isNotEmpty ? rawId : 'JWS-000000-0000';
    final suffix = '_$cleanId';
    const maxTotal = 31;
    final maxPrefix = (maxTotal - suffix.length) < 4 ? 4 : (maxTotal - suffix.length);

    var prefix = _bersihkanNamaSsid(masjidName);
    if (prefix.isEmpty) {
      prefix = defaultMasjidName;
    }
    if (prefix.length > maxPrefix) {
      final upper = prefix.toUpperCase();
      final semuaKapital =
          prefix.length > 1 && prefix.codeUnitAt(1) >= 65 && prefix.codeUnitAt(1) <= 90;
      const peta = <List<String>>[
        ["MASJID JAMI' ", 'MSJ ', 'Msj '],
        ['MASJID JAMI ', 'MSJ ', 'Msj '],
        ['MASJID AGUNG ', 'MSJ ', 'Msj '],
        ['MASJID RAYA ', 'MSJ ', 'Msj '],
        ['MASJID ', 'MSJ ', 'Msj '],
        ['MUSHOLLA ', 'MSH ', 'Msh '],
        ['MUSHOLA ', 'MSH ', 'Msh '],
        ['MUSALA ', 'MSH ', 'Msh '],
        ['SURAU ', 'SR ', 'Sr '],
        ['LANGGAR ', 'LG ', 'Lg '],
      ];
      for (final row in peta) {
        if (upper.startsWith(row[0])) {
          prefix = '${semuaKapital ? row[1] : row[2]}${prefix.substring(row[0].length)}';
          break;
        }
      }
      prefix = _bersihkanNamaSsid(prefix);
    }
    if (prefix.length > maxPrefix) {
      prefix = _bersihkanNamaSsid(prefix.substring(0, maxPrefix));
    }
    if (prefix.isEmpty) {
      prefix = 'JWS';
    }
    final combined = '$prefix$suffix';
    return combined.length > maxTotal ? combined.substring(0, maxTotal) : combined;
  }

  static String setLatitude(double lat) => 'YLA${lat.toStringAsFixed(6)}';
  static String setLongitude(double lon) => 'YLO${lon.toStringAsFixed(6)}';
  static String setAltitude(double alt) => 'YAL${alt.toStringAsFixed(1)}';
  static String setTimezone(double tz) => 'YTZ${tz.toStringAsFixed(1)}';

  /// Sesuai Bagian_Remot_Wifi.cpp OpenCon(): ZDTddMMyyHHmmss (tahun 2 digit).
  static String setDateTime(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yy = (dt.year % 100).toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return 'ZDT$dd$mm$yy$hh$min$ss';
  }

  static String setBrightness(int val) => 'YBL${val.clamp(0, 255)}';
  static String setDisplayMode(int mode) => 'YMD${mode.clamp(0, 11)}';
  static String setAutoModeCycleSeconds(int seconds) => 'YAD|${seconds.clamp(3, 86400)}';
  static String setJumatQoriSchedule({
    required int mode,
    required int trackStart,
    required int trackEnd,
    required int leadMinutes,
    required int fixedHour,
    required int fixedMinute,
    required int stopHour,
    required int stopMinute,
    required bool fixedAdhan,
    required bool loopPlayback,
    int jfVol = 0,
    int jfFolder = 0,
  }) {
    final base =
        'YJQ|${mode.clamp(0, 2)}|${trackStart.clamp(1, 255)}|${trackEnd.clamp(0, 255)}|${leadMinutes.clamp(1, 120)}|${fixedHour.clamp(0, 23)}|${fixedMinute.clamp(0, 59)}|${stopHour.clamp(0, 23)}|${stopMinute.clamp(0, 59)}|${fixedAdhan ? 1 : 0}|${loopPlayback ? 1 : 0}|${jfVol.clamp(0, 30)}';
    return jfFolder > 0 ? '$base|${jfFolder.clamp(0, 99)}' : base;
  }
  static String setNightSchedule({
    required bool enabled,
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
  }) =>
      'YNM|${enabled ? 1 : 0}|${startHour.clamp(0, 23)}|${startMinute.clamp(0, 59)}|${endHour.clamp(0, 23)}|${endMinute.clamp(0, 59)}';

  /// Mengatur tema warna panel: idx `0..9` (`'ALL'` semua, `'ICN'` khusus bitmap).
  static String setTemaWarnaElement({
    required String target,
    required int mode,
    required int color565,
    required int delayMs,
  }) =>
      'YTW|$target|${mode.clamp(0, 2)}|${color565.clamp(0, 0xFFFF)}|${delayMs.clamp(10, 10000)}';

  static const String resetTemaWarna = 'YTW|RST';
  static String setBuzzer(bool enabled) => 'YBZ${enabled ? 1 : 0}';
  static String beepTest([int count = 1]) => 'ZBB${count.clamp(1, 9)}';
  static const String togglePower = 'ZPO';
  static const String reboot = 'ZRB';
  static const String switchToApMode = 'ZAP';
  static const String switchToStaMode = 'ZST';

  static String setPcbType(int type) => 'YPT${type.clamp(1, 4)}';
  static String setPanelWidth(int width) => 'YPW$width';
  static String setPanelHeight(int height) => 'YPH$height';
  static String setPanelCount(int count) => 'YPC$count';
  static String setPanelScan(int scan) => 'YPS${scan.clamp(0, 3)}';
  static String setPanelDriver(int driver) => 'YPD${driver.clamp(0, 3)}';

  static String setIqomahSubuh(int min) => 'YI1${min.clamp(0, 30)}';
  static String setIqomahDzuhur(int min) => 'YI4${min.clamp(0, 30)}';
  static String setIqomahAshar(int min) => 'YI5${min.clamp(0, 30)}';
  static String setIqomahMaghrib(int min) => 'YI6${min.clamp(0, 30)}';
  static String setIqomahIsya(int min) => 'YI7${min.clamp(0, 30)}';

  static String setIhyati(int min) => 'YIH${min.clamp(0, 15)}';
  static String setKoreksiHijriah(int val) => 'YCH$val';
  static String setLamaSholat(int min) => 'YSO${min.clamp(1, 60)}';
  static String setLamaJumat(int min) => 'YSM${min.clamp(1, 90)}';

  static String playTrack(int track, {int folder = 0, int vol = 0, bool loop = false}) {
    final t = track.clamp(1, 255);
    final f = folder.clamp(0, 99);
    if (f <= 0 && vol <= 0 && !loop) return 'YMP$t';
    if (f <= 0) return 'YMP|$t|${vol.clamp(0, 30)}|${loop ? 1 : 0}';
    return 'YMP|$t|${vol.clamp(0, 30)}|${loop ? 1 : 0}|$f';
  }
  static const String stopTrack = 'YMS';
  static String setVolume(int vol, {bool temporary = false}) =>
      temporary ? 'VOL|${vol.clamp(0, 30)}|TMP' : 'VOL|${vol.clamp(0, 30)}';
  static String setEqualizer(int eq) => 'YEQ|${eq.clamp(0, 5)}';
  static String controlPlayback(int cmd, [int param = 0]) => 'YPA|${cmd.clamp(0, 5)}|$param';
  static String setRelay(bool on) => 'YRL${on ? 1 : 0}';

  /// Memverifikasi tanda tangan ECDSA P-256 (64 byte raw r||s) atas message menggunakan Public Key saja.
  static bool verifyEcdsaP256(
    Uint8List messageBytes,
    Uint8List sig64, {
    String? publicKeyHex,
  }) {
    final digest = Uint8List.fromList(sha256.convert(messageBytes).bytes);
    return _Secp256r1Verifier.verifyHash(
      digest,
      sig64,
      publicKeyHex ?? authPublicKeyHex,
    );
  }

  /// Memverifikasi integritas & tanda tangan asimetris ECDSA P-256 kapsul firmware OTA `JWSPKG02`.
  static JwsFirmwareCapsuleInfo verifyFirmwareCapsule(
    Uint8List bytes, {
    String? publicKeyHex,
  }) {
    if (bytes.length < 192) {
      throw const FormatException('Ukuran kapsul firmware tidak valid (< 192 byte)');
    }
    final magic = ascii.decode(bytes.sublist(0, 8), allowInvalid: true);
    if (magic != 'JWSPKG02') {
      throw const FormatException(
        'Format berkas bukan kapsul OTA terenkripsi JWSPKG02 bertanda tangan resmi',
      );
    }

    final bd = ByteData.sublistView(bytes);
    final versionCode = bd.getUint32(8, Endian.little);
    final pcbMask = bytes[12];
    final payloadSize = bd.getUint32(16, Endian.little);
    if (payloadSize < 32 || bytes.length != 64 + payloadSize + 96) {
      throw const FormatException('Panjang isi kapsul OTA korup atau terpotong');
    }

    final rawVer = bytes.sublist(36, 64);
    final zeroIdx = rawVer.indexOf(0);
    final verEnd = zeroIdx >= 0 ? zeroIdx : rawVer.length;
    final version = ascii.decode(rawVer.sublist(0, verEnd), allowInvalid: true).trim();

    final sigOffset = 64 + payloadSize + 32;
    final bodyForSign = Uint8List.sublistView(bytes, 0, sigOffset);
    final sigBytes = Uint8List.sublistView(bytes, sigOffset, sigOffset + 64);
    if (!verifyEcdsaP256(bodyForSign, sigBytes, publicKeyHex: publicKeyHex)) {
      throw const FormatException('Tanda tangan ECDSA kapsul OTA tidak sah (ditolak)');
    }

    return JwsFirmwareCapsuleInfo(
      versionCode: versionCode,
      pcbMask: pcbMask,
      payloadSize: payloadSize,
      totalBytes: bytes.length,
      version: version,
      capsuleSha256: sha256.convert(bytes).toString(),
    );
  }
}

class _JPoint {
  final BigInt x;
  final BigInt y;
  final BigInt z;
  const _JPoint(this.x, this.y, this.z);
  bool get isInfinity => z == BigInt.zero;
}

class _Secp256r1Verifier {
  static final BigInt _p = BigInt.parse(
    'FFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF',
    radix: 16,
  );
  static final BigInt _b = BigInt.parse(
    '5AC635D8AA3A93E7B3EBBD55769886BC651D06B0CC53B0F63BCE3C3E27D2604B',
    radix: 16,
  );
  static final BigInt _n = BigInt.parse(
    'FFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551',
    radix: 16,
  );
  static final _JPoint _g = _JPoint(
    BigInt.parse(
      '6B17D1F2E12C4247F8BCE6E563A440F277037D812DEB33A0F4A13945D898C296',
      radix: 16,
    ),
    BigInt.parse(
      '4FE342E2FE1A7F9B8EE7EB4A7C0F9E162BCE33576B315ECECBB6406837BF51F5',
      radix: 16,
    ),
    BigInt.one,
  );

  static BigInt _bytesToBigInt(Uint8List bytes, int start, int end) {
    var v = BigInt.zero;
    for (var i = start; i < end; i++) {
      v = (v << 8) | BigInt.from(bytes[i]);
    }
    return v;
  }

  static _JPoint _double(_JPoint pt) {
    if (pt.isInfinity || pt.y == BigInt.zero) {
      return _JPoint(BigInt.zero, BigInt.one, BigInt.zero);
    }
    final y2 = (pt.y * pt.y) % _p;
    final s = (BigInt.from(4) * pt.x * y2) % _p;
    final z2 = (pt.z * pt.z) % _p;
    final m = (BigInt.from(3) * (pt.x - z2) * (pt.x + z2)) % _p;
    final x3 = (m * m - BigInt.two * s) % _p;
    final y4 = (y2 * y2) % _p;
    final y3 = (m * (s - x3) - BigInt.from(8) * y4) % _p;
    final z3 = (BigInt.two * pt.y * pt.z) % _p;
    return _JPoint(x3, y3, z3);
  }

  static _JPoint _add(_JPoint a, _JPoint b) {
    if (a.isInfinity) return b;
    if (b.isInfinity) return a;
    final z1Sq = (a.z * a.z) % _p;
    final z2Sq = (b.z * b.z) % _p;
    final u1 = (a.x * z2Sq) % _p;
    final u2 = (b.x * z1Sq) % _p;
    final s1 = (a.y * ((z2Sq * b.z) % _p)) % _p;
    final s2 = (b.y * ((z1Sq * a.z) % _p)) % _p;
    if (u1 == u2) {
      if (s1 == s2) return _double(a);
      return _JPoint(BigInt.zero, BigInt.one, BigInt.zero);
    }
    final h = (u2 - u1) % _p;
    final r = (s2 - s1) % _p;
    final h2 = (h * h) % _p;
    final h3 = (h * h2) % _p;
    final u1h2 = (u1 * h2) % _p;
    final x3 = (r * r - h3 - BigInt.two * u1h2) % _p;
    final y3 = (r * (u1h2 - x3) - s1 * h3) % _p;
    final z3 = (((h * a.z) % _p) * b.z) % _p;
    return _JPoint(x3, y3, z3);
  }

  static bool verifyHash(Uint8List hash32, Uint8List sig64, String pubHex) {
    if (hash32.length != 32 || sig64.length != 64) return false;
    final hexClean = pubHex.trim();
    if (hexClean.length != 130 || !hexClean.startsWith('04')) return false;
    final qx = BigInt.tryParse(hexClean.substring(2, 66), radix: 16);
    final qy = BigInt.tryParse(hexClean.substring(66, 130), radix: 16);
    if (qx == null || qy == null || qx >= _p || qy >= _p) return false;
    // Pastikan titik kunci publik berada di kurva secp256r1
    if ((qy * qy) % _p != (qx * qx * qx - BigInt.from(3) * qx + _b) % _p) {
      return false;
    }

    final r = _bytesToBigInt(sig64, 0, 32);
    final s = _bytesToBigInt(sig64, 32, 64);
    if (r <= BigInt.zero || r >= _n || s <= BigInt.zero || s >= _n) {
      return false;
    }

    final z = _bytesToBigInt(hash32, 0, 32);
    final w = s.modInverse(_n);
    final u1 = (z * w) % _n;
    final u2 = (r * w) % _n;
    final q = _JPoint(qx, qy, BigInt.one);

    var res = _JPoint(BigInt.zero, BigInt.one, BigInt.zero);
    for (var i = 255; i >= 0; i--) {
      res = _double(res);
      final b1 = ((u1 >> i) & BigInt.one) == BigInt.one;
      final b2 = ((u2 >> i) & BigInt.one) == BigInt.one;
      if (b1 && b2) {
        res = _add(_add(res, _g), q);
      } else if (b1) {
        res = _add(res, _g);
      } else if (b2) {
        res = _add(res, q);
      }
    }
    if (res.isInfinity) return false;
    final zInv = res.z.modInverse(_p);
    final zInv2 = (zInv * zInv) % _p;
    final rx = (res.x * zInv2) % _p;
    return (rx % _n) == r;
  }
}
