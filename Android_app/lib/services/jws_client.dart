import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/jws_models.dart';
import 'jws_protocol.dart';

class JwsClient {
  String ip;
  int port;

  // Gunakan ulang satu HttpClient yang dapat direset saat jaringan WiFi berubah/rebind
  HttpClient _http = _buatHttpClient();

  static HttpClient _buatHttpClient() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 6)
    ..idleTimeout = const Duration(seconds: 10);

  JwsClient({
    this.ip = JwsProtocol.defaultIp,
    this.port = JwsProtocol.defaultPort,
  });

  /// Memutus soket idle/nyangkut pasca restart controller atau perpindahan binding jaringan.
  void resetConnectionPool() {
    _http.close(force: true);
    _http = _buatHttpClient();
  }

  void dispose() {
    _http.close(force: true);
  }

  Uri _uri(String path) => Uri.parse('http://$ip$path');

  Future<bool> testConnection() async {
    Socket? socket;
    try {
      socket = await Socket.connect(
        ip,
        port,
        timeout: const Duration(milliseconds: JwsProtocol.tcpConnectTimeoutMs),
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      await socket?.close();
    }
  }

  Future<String?> sendCommand(String cmd) async {
    Socket? socket;
    try {
      socket = await Socket.connect(
        ip,
        port,
        timeout: const Duration(milliseconds: JwsProtocol.tcpConnectTimeoutMs),
      );
      socket.write('$cmd\n');
      await socket.flush();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final completer = Completer<String?>();
      late StreamSubscription<List<int>> sub;
      sub = socket.listen(
        (data) {
          if (!completer.isCompleted) {
            completer.complete(utf8.decode(data, allowMalformed: true).trim());
          }
          sub.cancel();
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete(null);
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete(null);
        },
      );
      return await completer.future.timeout(
        const Duration(milliseconds: JwsProtocol.tcpReadTimeoutMs),
        onTimeout: () {
          sub.cancel();
          return 'OK';
        },
      );
    } catch (_) {
      rethrow;
    } finally {
      try {
        await socket?.close();
      } catch (_) {}
    }
  }

  Future<void> sendBatch(List<String> commands) async {
    if (commands.isEmpty) return;
    Socket? socket;
    try {
      socket = await Socket.connect(
        ip,
        port,
        timeout: const Duration(milliseconds: JwsProtocol.tcpConnectTimeoutMs),
      );
      for (final cmd in commands) {
        socket.write('$cmd\n');
        await socket.flush();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    } finally {
      try {
        await socket?.close();
      } catch (_) {}
    }
  }

  Future<Map<String, dynamic>> _getJson(String path, {int timeoutMs = 5000}) async {
    final req = await _http.getUrl(_uri(path)).timeout(Duration(milliseconds: timeoutMs));
    // Nonaktifkan keep-alive untuk WebServer ESP32 agar soket langsung ditutup
    req.persistentConnection = false;
    final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
    final body = await resp
        .transform(const Utf8Decoder(allowMalformed: true))
        .join()
        .timeout(Duration(milliseconds: timeoutMs));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw HttpException('HTTP ${resp.statusCode}: $body');
    }
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) return decoded;
    throw const FormatException('Respons JSON tidak valid');
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> payload, {
    int timeoutMs = 5000,
  }) async {
    final req = await _http.postUrl(_uri(path)).timeout(Duration(milliseconds: timeoutMs));
    req.persistentConnection = false;
    req.headers.contentType = ContentType.json;
    final bytes = utf8.encode(jsonEncode(payload));
    req.contentLength = bytes.length;
    req.add(bytes);
    final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
    final body = await resp
        .transform(const Utf8Decoder(allowMalformed: true))
        .join()
        .timeout(Duration(milliseconds: timeoutMs));
    Map<String, dynamic>? decoded;
    if (body.trim().isNotEmpty) {
      try {
        final raw = jsonDecode(body);
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw HttpException(decoded?['error']?.toString() ?? 'HTTP ${resp.statusCode}: $body');
    }
    return decoded ?? {'status': 'ok'};
  }

  Future<JwsDeviceInfo> fetchInfo() async {
    final json = await _getJson('/api/info', timeoutMs: 3000);
    return JwsDeviceInfo.fromJson(json);
  }

  Future<JwsSettings> fetchSettings() async {
    final json = await _getJson('/api/settings', timeoutMs: 6000);
    return JwsSettings.fromJson(json);
  }

  /// Mengambil berkas JSON konfigurasi lengkap (/api/config) untuk ekspor atau kloning.
  Future<Map<String, dynamic>> fetchRawConfig() {
    return _getJson('/api/config', timeoutMs: 5000);
  }

  /// Mengirim paket konfigurasi lengkap (Setup Awal / File Config) ke POST /api/config/import.
  Future<Map<String, dynamic>> importConfigJson(Map<String, dynamic> config) {
    return _postJson('/api/config/import', config, timeoutMs: 10000);
  }

  Future<void> saveSettings(Map<String, dynamic> payload) async {
    await _postJson('/api/settings', payload, timeoutMs: 5000);
  }

  Future<void> saveSystem(Map<String, dynamic> payload) async {
    await _postJson('/api/system', payload, timeoutMs: 5000);
  }

  Future<List<WifiNetworkItem>> scanDeviceWifi() async {
    final json = await _getJson('/api/wifi/scan', timeoutMs: 8000);
    final raw = json['networks'];
    if (raw is! List) return [];
    final items = raw
        .whereType<Map>()
        .map((m) => WifiNetworkItem.fromMap(m))
        .where((w) => w.ssid.trim().isNotEmpty)
        .toList();
    items.sort((a, b) => b.rssi.compareTo(a.rssi));
    return items;
  }

  Future<Map<String, dynamic>> activateDevice(String code) async {
    return _postJson('/api/activate', {'code': code.trim()}, timeoutMs: 5000);
  }

  Future<Map<String, dynamic>> saveWifiConfig({
    required String apSsid,
    required String apPassword,
    String? staSsid,
    String? staPassword,
    bool restartNow = false,
    bool? apSsidAuto,
    bool? apPwAuto,
  }) async {
    final payload = <String, dynamic>{
      'ap_ssid': apSsid,
      'ap_pw': apPassword,
    };
    if (apSsidAuto != null) {
      payload['ap_ssid_auto'] = apSsidAuto ? 1 : 0;
    }
    if (apPwAuto != null) {
      payload['ap_pw_auto'] = apPwAuto ? 1 : 0;
    }
    if (staSsid != null && staSsid.trim().isNotEmpty) {
      payload['sta_ssid'] = staSsid.trim();
      payload['sta_pw'] = staPassword ?? '';
    }
    if (restartNow) {
      payload['restart_now'] = 1;
    }
    return _postJson('/api/wifi/config', payload, timeoutMs: 5000);
  }

  Future<Map<String, dynamic>> switchWifiMode(
    String mode, {
    bool restart = true,
  }) async {
    return _postJson(
      '/api/wifi/mode',
      {'mode': mode.toUpperCase(), 'restart': restart},
      timeoutMs: 5000,
    );
  }

  Future<JwsAudioSettings> fetchAudio() async {
    final json = await _getJson('/api/audio', timeoutMs: 5000);
    return JwsAudioSettings.fromJson(json);
  }

  Future<void> saveAudio(JwsAudioSettings audio) async {
    await _postJson('/api/audio', audio.toJson(), timeoutMs: 5000);
  }

  Future<void> playTrackHttp(int track, {int folder = 0, int vol = 0, bool loop = false, int? eq}) async {
    await _postJson(
      '/api/play',
      {
        if (folder > 0) 'folder': folder.clamp(0, 99),
        'track': track.clamp(1, 255),
        if (vol > 0) 'vol': vol.clamp(0, 30),
        if (loop) 'loop': 1,
        if (eq != null) 'eq': eq.clamp(0, 5),
      },
      timeoutMs: 3000,
    );
  }

  Future<void> playbackCmdHttp(String cmd) async {
    await _postJson('/api/play', {'cmd': cmd}, timeoutMs: 3000);
  }

  Future<void> stopTrackHttp() async {
    await _postJson('/api/stop', {}, timeoutMs: 3000);
  }

  Future<void> setVolumeHttp(int vol, {bool temporary = false, int? eq, int? audioFlags}) async {
    await _postJson(
      '/api/volume',
      {
        'vol': vol.clamp(0, 30),
        if (temporary) 'temp': 1,
        if (eq != null) 'eq': eq.clamp(0, 5),
        if (audioFlags != null) 'audio_flags': audioFlags.clamp(0, 7),
      },
      timeoutMs: 3000,
    );
  }

  Future<void> setRelayHttp(bool on) async {
    await _postJson('/api/relay', {'on': on}, timeoutMs: 3000);
  }

  /// Mengalirkan berkas biner firmware sebagai multipart/form-data ke POST /api/ota dengan progres byte akurat.
  Future<void> uploadOta({
    required File binFile,
    required void Function(double progress) onProgress,
  }) async {
    final fileLength = await binFile.length();
    if (fileLength <= 0) {
      throw const FormatException('File firmware kosong');
    }

    final boundary = '----JwsOtaBoundary${DateTime.now().millisecondsSinceEpoch}';
    final partHeader = utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="update"; filename="firmware.bin"\r\n'
      'Content-Type: application/octet-stream\r\n\r\n',
    );
    final partFooter = utf8.encode('\r\n--$boundary--\r\n');
    final totalBytes = partHeader.length + fileLength + partFooter.length;

    final req = await _http.postUrl(_uri('/api/ota')).timeout(const Duration(seconds: 10));
    req.persistentConnection = false;
    req.headers.set(
      HttpHeaders.contentTypeHeader,
      'multipart/form-data; boundary=$boundary',
    );
    req.contentLength = totalBytes;
    req.add(partHeader);

    var sent = 0;
    var sinceLastFlush = 0;
    final raf = await binFile.open();
    try {
      while (true) {
        final chunk = await raf.read(32768);
        if (chunk.isEmpty) break;
        req.add(chunk);
        sent += chunk.length;
        sinceLastFlush += chunk.length;
        if (sinceLastFlush >= 65536) {
          await req.flush();
          sinceLastFlush = 0;
        }
        onProgress((sent / fileLength).clamp(0.0, 1.0));
      }
    } finally {
      await raf.close();
    }

    req.add(partFooter);
    await req.flush();

    final resp = await req.close().timeout(const Duration(seconds: 45));
    final body = await resp.transform(utf8.decoder).join();
    if (resp.statusCode != 200) {
      throw HttpException('OTA gagal (${resp.statusCode}): $body');
    }
  }

  Future<void> saveCloudConfig({
    required String cloudUrl,
    required bool autoOta,
  }) async {
    await _postJson('/api/cloud', {'cloud_url': cloudUrl, 'auto_ota': autoOta ? 1 : 0}, timeoutMs: 5000);
  }

  Future<String> triggerCloudOta() async {
    final json = await _postJson('/api/cloud/ota', {}, timeoutMs: 45000);
    return json['message']?.toString() ?? 'OK';
  }

  Future<String> triggerCloudSync() async {
    final json = await _postJson('/api/cloud/sync', {}, timeoutMs: 12000);
    return json['message']?.toString() ?? 'Tersinkron';
  }

  static String _normalizeBaseUrl(String baseUrl) {
    var clean = baseUrl.trim();
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (!clean.startsWith('http://') && !clean.startsWith('https://')) {
      clean = 'https://$clean';
    }
    return clean;
  }

  Future<PortalManifest> fetchPortalManifest(String portalUrl) async {
    final uri = Uri.parse('${_normalizeBaseUrl(portalUrl)}/api/public/manifest');
    final req = await _http.getUrl(uri).timeout(const Duration(seconds: 10));
    final resp = await req.close().timeout(const Duration(seconds: 10));
    final body = await resp.transform(utf8.decoder).join();
    if (resp.statusCode != 200) {
      throw HttpException('Portal HTTP ${resp.statusCode}: $body');
    }
    return PortalManifest.fromJson(jsonDecode(body) as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> loginPortal({
    required String portalUrl,
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse('${_normalizeBaseUrl(portalUrl)}/api/auth/login');
    final req = await _http.postUrl(uri).timeout(const Duration(seconds: 10));
    req.headers.contentType = ContentType.json;
    final bytes = utf8.encode(jsonEncode({'email': email.trim(), 'password': password}));
    req.contentLength = bytes.length;
    req.add(bytes);
    final resp = await req.close().timeout(const Duration(seconds: 10));
    final body = await resp.transform(utf8.decoder).join();
    final decoded = jsonDecode(body) as Map<String, dynamic>;
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw HttpException(decoded['error']?.toString() ?? 'Login portal HTTP ${resp.statusCode}');
    }
    return decoded;
  }

  Future<File> downloadPortalBinary({
    required String url,
    required String savePath,
    required void Function(double progress) onProgress,
    String? bearerToken,
  }) async {
    final req = await _http.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 15));
    if (bearerToken != null && bearerToken.isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearerToken');
    }
    final resp = await req.close().timeout(const Duration(seconds: 60));
    if (resp.statusCode != 200) {
      throw HttpException('Download gagal (HTTP ${resp.statusCode})');
    }
    final total = resp.contentLength;
    final outFile = File(savePath);
    final sink = outFile.openWrite();
    var received = 0;
    await for (final chunk in resp) {
      sink.add(chunk);
      received += chunk.length;
      if (total > 0) onProgress((received / total).clamp(0.0, 1.0));
    }
    await sink.close();
    return outFile;
  }

  Future<Map<String, dynamic>> syncDeviceWithPortal({
    required String portalUrl,
    required Map<String, dynamic> payload,
  }) async {
    final uri = Uri.parse('${_normalizeBaseUrl(portalUrl)}/api/public/device/sync');
    final req = await _http.postUrl(uri).timeout(const Duration(seconds: 10));
    req.headers.contentType = ContentType.json;
    final bytes = utf8.encode(jsonEncode(payload));
    req.contentLength = bytes.length;
    req.add(bytes);
    final resp = await req.close().timeout(const Duration(seconds: 10));
    final body = await resp.transform(utf8.decoder).join();
    if (resp.statusCode != 200) {
      throw HttpException('Sync gagal (${resp.statusCode}): $body');
    }
    return jsonDecode(body) as Map<String, dynamic>;
  }
}
