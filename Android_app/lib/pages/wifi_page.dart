import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../services/jws_protocol.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class WifiPage extends StatefulWidget {
  final JwsController jws;
  final VoidCallback? onOpenActivation;

  const WifiPage({
    super.key,
    required this.jws,
    this.onOpenActivation,
  });

  @override
  State<WifiPage> createState() => _WifiPageState();
}

class _WifiPageState extends State<WifiPage> {
  late final TextEditingController _ipCtrl;
  late final TextEditingController _portCtrl;
  List<WifiNetworkItem> _networks = [];
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _ipCtrl = TextEditingController(text: widget.jws.ipAddress);
    _portCtrl = TextEditingController(text: widget.jws.port.toString());
  }

  @override
  void dispose() {
    _ipCtrl.dispose();
    _portCtrl.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() => _scanning = true);
    try {
      final results = await widget.jws.scanPhoneWifi();
      if (!mounted) return;
      setState(() => _networks = results);
      if (results.isEmpty) {
        showAppSnackBar(context, 'Tidak ada jaringan WiFi ditemukan');
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _onTapNetwork(WifiNetworkItem item) async {
    final savedPw = widget.jws.savedWifiPasswords[item.ssid];
    if (!item.secure) {
      await _connect(item.ssid, '');
      return;
    }
    if (savedPw != null && savedPw.isNotEmpty) {
      await _connect(item.ssid, savedPw);
      return;
    }
    final tagDevId = JwsProtocol.extractDeviceIdFromSsid(item.ssid);
    final isLegacyDefault = item.ssid == JwsProtocol.defaultSsid;
    if (tagDevId != null || isLegacyDefault) {
      final standardPw = tagDevId != null
          ? JwsProtocol.deriveDefaultApPassword(tagDevId)
          : JwsProtocol.defaultPassword;
      final ok = await widget.jws.connectToControllerWifi(item.ssid, standardPw);
      if (!mounted) return;
      if (ok) {
        showAppSnackBar(context, 'Terhubung otomatis ke ${item.ssid}', isSuccess: true);
        return;
      }
      showAppSnackBar(
        context,
        'Sandi standar belum cocok. Masukkan sandi WiFi ${item.ssid} secara manual.',
        isError: true,
      );
    }

    final standardFallback = tagDevId != null
        ? JwsProtocol.deriveDefaultApPassword(tagDevId)
        : '';
    final pwCtrl = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sambungkan ke ${item.ssid}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: pwCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password WiFi',
                hintText: 'Minimal 8 karakter',
              ),
            ),
            if (tagDevId != null || isLegacyDefault) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (standardFallback.isNotEmpty)
                    ActionChip(
                      label: const Text('Sandi Standar Unit'),
                      onPressed: () => pwCtrl.text = standardFallback,
                    ),
                  ActionChip(
                    label: const Text('Sandi Lama (123456789)'),
                    onPressed: () => pwCtrl.text = JwsProtocol.defaultPassword,
                  ),
                ],
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, pwCtrl.text),
            child: const Text('Sambungkan'),
          ),
        ],
      ),
    );
    pwCtrl.dispose();
    if (pw != null) {
      await _connect(item.ssid, pw);
    }
  }

  Future<void> _connect(String ssid, String password) async {
    final ok = await widget.jws.connectToControllerWifi(ssid, password);
    if (!mounted) return;
    if (ok) {
      showAppSnackBar(context, 'Terhubung ke $ssid & data tersinkron', isSuccess: true);
    } else {
      showAppSnackBar(context, 'Gagal tersambung ke $ssid', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final jws = widget.jws;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!jws.isConnected || !jws.deviceInfo.isLicensed) ...[
              SectionCard(
                title: jws.isConnected
                    ? 'Langkah Berikutnya: Aktivasi Lisensi'
                    : 'Langkah 1: Sambungkan WiFi Perangkat JWS',
                subtitle: jws.isConnected
                    ? 'Controller tersambung (${jws.deviceInfo.deviceId}), tetapi lisensi belum aktif.'
                    : 'Pindai WiFi lalu ketuk SSID JWS (<Masjid>_JWS-XXXXXX-XXXX). Aplikasi otomatis memakai sandi WiFi standar perangkat.',
                trailing: StatusPill(
                  label: jws.isConnected ? 'Butuh Aktivasi' : 'Terkunci',
                  color: context.statusColors.warning,
                ),
                child: widget.onOpenActivation != null
                    ? SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: widget.onOpenActivation,
                          icon: const Icon(Icons.verified_user_rounded),
                          label: const Text('Buka Halaman Aktivasi Lisensi'),
                        ),
                      )
                    : const Text(
                        'Setelah terhubung & kode aktivasi dari Admin dimasukkan, seluruh menu pengaturan JWS otomatis terbuka.',
                        style: TextStyle(fontSize: 12.5),
                      ),
              ),
              const SizedBox(height: 14),
            ],
            SectionCard(
              title: 'Target Koneksi Controller',
              subtitle: 'IP default AP ESP32: 11.11.11.11 • Port TCP: 137',
              trailing: StatusPill(
                label: jws.isConnected
                    ? 'Online'
                    : (jws.isWifiConnected ? 'WiFi Aktif' : 'Terputus'),
                color: jws.isConnected
                    ? context.statusColors.success
                    : (jws.isWifiConnected
                        ? context.statusColors.warning
                        : context.statusColors.danger),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _ipCtrl,
                          decoration: const InputDecoration(labelText: 'Alamat IP'),
                          keyboardType: TextInputType.url,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _portCtrl,
                          decoration: const InputDecoration(labelText: 'Port TCP'),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final port = int.tryParse(_portCtrl.text.trim()) ?? JwsProtocol.defaultPort;
                          await jws.setConnectionTarget(_ipCtrl.text, port);
                          if (context.mounted) {
                            showAppSnackBar(context, 'Target IP disimpan', isSuccess: true);
                          }
                        },
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('Simpan IP'),
                      ),
                      OutlinedButton.icon(
                        onPressed: jws.isBusy
                            ? null
                            : () async {
                                final found = await jws.discoverDevice();
                                if (!context.mounted) return;
                                if (found != null) {
                                  _ipCtrl.text = found;
                                  showAppSnackBar(context, 'jws.local ditemukan: $found', isSuccess: true);
                                } else {
                                  showAppSnackBar(context, 'jws.local tidak ditemukan', isError: true);
                                }
                              },
                        icon: const Icon(Icons.radar_rounded, size: 18),
                        label: const Text('Cari jws.local'),
                      ),
                      OutlinedButton.icon(
                        onPressed: jws.isBusy
                            ? null
                            : () async {
                                final ok = await jws.bindExistingWifiAndSync();
                                if (!context.mounted) return;
                                showAppSnackBar(
                                  context,
                                  ok
                                      ? 'WiFi aktif diikat (${jws.connectedSsid ?? "-"})'
                                      : 'Ponsel tidak tersambung ke WiFi',
                                  isSuccess: ok,
                                  isError: !ok,
                                );
                              },
                        icon: const Icon(Icons.link_rounded, size: 18),
                        label: const Text('Bind WiFi Aktif'),
                      ),
                      FilledButton.icon(
                        onPressed: (jws.isWifiConnected && !jws.isBusy)
                            ? () async {
                                final port = int.tryParse(_portCtrl.text.trim()) ?? JwsProtocol.defaultPort;
                                await jws.setConnectionTarget(_ipCtrl.text, port);
                                final ok = await jws.syncAll();
                                if (!context.mounted) return;
                                showAppSnackBar(
                                  context,
                                  ok ? 'Cek & sinkronisasi berhasil' : 'Controller tidak merespons',
                                  isSuccess: ok,
                                  isError: !ok,
                                );
                              }
                            : null,
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: const Text('Cek & Sinkronkan'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'Pemindaian WiFi Sekitar',
              subtitle: 'Pilih SSID controller (<Nama Masjid>_JWS-XXXXXX-XXXX atau AL_JANNAH_JWS)',
              trailing: FilledButton.icon(
                onPressed: _scanning ? null : _scan,
                icon: _scanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.wifi_find_rounded, size: 18),
                label: Text(_scanning ? 'Memindai...' : 'Pindai WiFi'),
              ),
              child: _networks.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Tekan "Pindai WiFi" untuk melihat daftar SSID di sekitar ponsel.',
                        style: TextStyle(color: context.statusColors.textMuted),
                      ),
                    )
                  : Column(
                      children: _networks.map((item) {
                        final isTarget = JwsProtocol.isJwsApSsid(
                          item.ssid,
                          knownSsid: jws.settings.apSsid,
                        );
                        final tagDevId = JwsProtocol.extractDeviceIdFromSsid(item.ssid);
                        final isCurrent = item.ssid == jws.connectedSsid;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isCurrent
                                  ? context.statusColors.success
                                  : (isTarget
                                      ? AppTheme.primaryAmber
                                      : context.statusColors.border),
                            ),
                          ),
                          child: ListTile(
                            onTap: jws.isBusy ? null : () => _onTapNetwork(item),
                            leading: Icon(
                              item.signalLevel == 3
                                  ? Icons.wifi_rounded
                                  : (item.signalLevel == 2
                                      ? Icons.wifi_2_bar_rounded
                                      : Icons.wifi_1_bar_rounded),
                              color: isCurrent ? context.statusColors.success : AppTheme.primaryAmberDark,
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.ssid,
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                if (isTarget)
                                  const StatusPill(label: 'JWS', color: AppTheme.primaryAmberDark),
                              ],
                            ),
                            subtitle: Text(
                              '${item.signalLabel} (${item.rssi} dBm) • ${item.secure ? "Terproteksi" : "Terbuka"}'
                              '${tagDevId != null ? " • ID: $tagDevId" : ""}'
                              '${item.isSaved ? " • Sandi tersimpan" : ""}',
                            ),
                            trailing: Icon(
                              item.secure ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
                              size: 18,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
            ),
          ],
        );
      },
    );
  }
}
