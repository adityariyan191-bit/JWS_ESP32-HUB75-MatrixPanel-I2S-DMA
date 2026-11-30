import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/jws_models.dart';
import 'jws_protocol.dart';

class JwsClient {
  String ip;
  int port;

  JwsClient({
    this.ip = JwsProtocol.defaultIp,
    this.port = JwsProtocol.defaultPort,
  });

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
    final client = HttpClient()
      ..connectionTimeout = Duration(milliseconds: timeoutMs);
    try {
      final req = await client.getUrl(_uri(path)).timeout(Duration(milliseconds: timeoutMs));
      final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
      final body = await resp.transform(utf8.decoder).join().timeout(Duration(milliseconds: timeoutMs));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('HTTP ${resp.statusCode}: $body');
      }
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      throw const FormatException('Respons JSON tidak valid');
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> payload, {
    int timeoutMs = 5000,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = Duration(milliseconds: timeoutMs);
    try {
      final req = await client.postUrl(_uri(path)).timeout(Duration(milliseconds: timeoutMs));
      req.headers.contentType = ContentType.json;
      final bytes = utf8.encode(jsonEncode(payload));
      req.contentLength = bytes.length;
      req.add(bytes);
      final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
      final body = await resp.transform(utf8.decoder).join().timeout(Duration(milliseconds: timeoutMs));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('HTTP ${resp.statusCode}: $body');
      }
      if (body.trim().isEmpty) return {'status': 'ok'};
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : {'status': 'ok'};
    } finally {
      client.close(force: true);
    }
  }

  Future<JwsDeviceInfo> fetchInfo() async {
    final json = await _getJson('/api/info', timeoutMs: 3000);
    return JwsDeviceInfo.fromJson(json);
  }

  Future<JwsSettings> fetchSettings() async {
    final json = await _getJson('/api/settings', timeoutMs: 5000);
    return JwsSettings.fromJson(json);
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
  }) async {
    final payload = <String, dynamic>{
      'ap_ssid': apSsid,
      'ap_pw': apPassword,
    };
    if (staSsid != null && staSsid.trim().isNotEmpty) {
      payload['sta_ssid'] = staSsid.trim();
      payload['sta_pw'] = staPassword ?? '';
    }
    return _postJson('/api/wifi/config', payload, timeoutMs: 5000);
  }

  Future<JwsAudioSettings> fetchAudio() async {
    final json = await _getJson('/api/audio', timeoutMs: 5000);
    return JwsAudioSettings.fromJson(json);
  }

  Future<void> saveAudio(JwsAudioSettings audio) async {
    await _postJson('/api/audio', audio.toJson(), timeoutMs: 5000);
  }

  Future<void> playTrackHttp(int track) async {
    await _postJson('/api/play', {'track': track}, timeoutMs: 3000);
  }

  Future<void> stopTrackHttp() async {
    await _postJson('/api/stop', {}, timeoutMs: 3000);
  }

  Future<void> setVolumeHttp(int vol) async {
    await _postJson('/api/volume', {'vol': vol}, timeoutMs: 3000);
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

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.postUrl(_uri('/api/ota')).timeout(const Duration(seconds: 10));
      req.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      req.contentLength = totalBytes;
      req.add(partHeader);

      var sent = 0;
      final raf = await binFile.open();
      try {
        while (true) {
          final chunk = await raf.read(4096);
          if (chunk.isEmpty) break;
          req.add(chunk);
          await req.flush();
          sent += chunk.length;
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
    } finally {
      client.close(force: true);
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
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) {
        throw HttpException('Portal HTTP ${resp.statusCode}: $body');
      }
      return PortalManifest.fromJson(jsonDecode(body) as Map<String, dynamic>);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> loginPortal({
    required String portalUrl,
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse('${_normalizeBaseUrl(portalUrl)}/api/auth/login');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.postUrl(uri).timeout(const Duration(seconds: 10));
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
    } finally {
      client.close(force: true);
    }
  }

  Future<File> downloadPortalBinary({
    required String url,
    required String savePath,
    required void Function(double progress) onProgress,
    String? bearerToken,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 15));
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
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> syncDeviceWithPortal({
    required String portalUrl,
    required Map<String, dynamic> payload,
  }) async {
    final uri = Uri.parse('${_normalizeBaseUrl(portalUrl)}/api/public/device/sync');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.postUrl(uri).timeout(const Duration(seconds: 10));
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
    } finally {
      client.close(force: true);
    }
  }
}
