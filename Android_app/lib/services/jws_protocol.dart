import 'dart:convert';

import 'package:crypto/crypto.dart';

class JwsProtocol {
  static const String defaultSsid = 'AL_JANNAH_JWS';
  static const String defaultMasjidName = 'MASJID AL-JANNAH';
  static const String defaultPassword = '123456789';
  static const String licenseSecret = 'JWS-ALJANNAH-2026-HMAC-SECRET';
  static const String defaultIp = '11.11.11.11';

  /// Menurunkan sandi WiFi AP standar unik per chip menggunakan HMAC-SHA256.
  static String deriveDefaultApPassword(String deviceId) {
    final cleanId = deviceId.trim().toUpperCase();
    final id = cleanId.isNotEmpty ? cleanId : 'JWS-000000-0000';
    final hmac = Hmac(sha256, utf8.encode(licenseSecret));
    final digest = hmac.convert(utf8.encode('wifi-ap:$id')).bytes;
    final hex8 = digest
        .take(4)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
    return 'JWS@$hex8';
  }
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
  static String setDisplayMode(int mode) => 'YMD${mode.clamp(0, 5)}';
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

  static String playTrack(int track) => 'YMP${track.clamp(1, 20)}';
  static const String stopTrack = 'YMS';
  static String setVolume(int vol) => 'VOL|${vol.clamp(0, 30)}';
}
