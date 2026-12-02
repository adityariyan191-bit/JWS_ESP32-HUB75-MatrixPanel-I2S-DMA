class JwsProtocol {
  static const String defaultSsid = 'AL_JANNAH_JWS';
  static const String defaultPassword = '123456789';
  static const String defaultIp = '11.11.11.11';
  static const int defaultPort = 137;
  static const int tcpConnectTimeoutMs = 5000;
  static const int tcpReadTimeoutMs = 3000;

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
