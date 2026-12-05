import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../services/jws_protocol.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class WifiPage extends StatefulWidget {
  final JwsController jws;
  final VoidCallback? onOpenActivation;
  final VoidCallback? onEnterPortal;

  const WifiPage({
    super.key,
    required this.jws,
    this.onOpenActivation,
    this.onEnterPortal,
  });

  @override
  State<WifiPage> createState() => _WifiPageState();
}

class _WifiPageState extends State<WifiPage> {
  late final TextEditingController _ipCtrl;
  late final TextEditingController _portCtrl;
  String _lastIp = '';
  int _lastPort = 0;
  List<WifiNetworkItem> _networks = [];
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    widget.jws.addListener(_onJwsChanged);
    _lastIp = widget.jws.ipAddress;
    _lastPort = widget.jws.port;
    _ipCtrl = TextEditingController(text: _lastIp);
    _portCtrl = TextEditingController(text: _lastPort.toString());
  }

  void _onJwsChanged() {
    if (!mounted) return;
    if (widget.jws.ipAddress != _lastIp || widget.jws.port != _lastPort) {
      _lastIp = widget.jws.ipAddress;
      _lastPort = widget.jws.port;
      _ipCtrl.text = _lastIp;
      _portCtrl.text = _lastPort.toString();
    }
  }

  @override
  void didUpdateWidget(covariant WifiPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onJwsChanged);
      widget.jws.addListener(_onJwsChanged);
    }
  }

  @override
  void dispose() {
    widget.jws.removeListener(_onJwsChanged);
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

  void _arahkanSetelahSinkron() {
    final jws = widget.jws;
    if (!jws.isConnected) return;
    if (jws.deviceInfo.isLicensed && jws.isDataLoaded) {
      widget.onEnterPortal?.call();
    } else if (!jws.deviceInfo.isLicensed) {
      widget.onOpenActivation?.call();
    }
  }

  Future<void> _onTapNetwork(WifiNetworkItem item) async {
    final savedPw = widget.jws.savedWifiPasswords[item.ssid];
    if (!item.secure) {
      await _connect(item.ssid, '');
      return;
    }
    if (savedPw != null && savedPw.isNotEmpty) {
      final ok = await widget.jws.connectToControllerWifi(item.ssid, savedPw);
      if (!mounted) return;
      if (ok) {
        final lengkap = widget.jws.isConnected && widget.jws.isDataLoaded;
        showAppSnackBar(
          context,
          lengkap
              ? 'Terhubung ke ${item.ssid} & data tersinkron'
              : (widget.jws.lastError ?? 'Terhubung ke WiFi ${item.ssid}, controller belum merespons'),
          isSuccess: lengkap,
          isError: !lengkap,
        );
        _arahkanSetelahSinkron();
        return;
      }
      // Hapus sandi lama yang tersimpan agar dialog input sandi baru otomatis terbuka
      await widget.jws.forgetSavedWifiPassword(item.ssid);
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Sandi tersimpan untuk ${item.ssid} tidak cocok, masukkan sandi baru.',
        isError: true,
      );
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
        final lengkap = widget.jws.isConnected && widget.jws.isDataLoaded;
        showAppSnackBar(
          context,
          lengkap
              ? 'Terhubung otomatis ke ${item.ssid}'
              : (widget.jws.lastError ?? 'Terhubung ke WiFi ${item.ssid}, controller belum merespons'),
          isSuccess: lengkap,
          isError: !lengkap,
        );
        _arahkanSetelahSinkron();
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
    final pw = await showDialog<String>(
      context: context,
      builder: (_) => _WifiPasswordDialog(
        ssid: item.ssid,
        standardFallback: standardFallback,
      ),
    );
    if (pw != null) {
      await _connect(item.ssid, pw);
    }
  }

  Future<void> _connect(String ssid, String password) async {
    final ok = await widget.jws.connectToControllerWifi(ssid, password);
    if (!mounted) return;
    if (ok) {
      final lengkap = widget.jws.isConnected && widget.jws.isDataLoaded;
      showAppSnackBar(
        context,
        lengkap
            ? 'Terhubung ke $ssid & data tersinkron'
            : (widget.jws.lastError ?? 'Terhubung ke WiFi $ssid, controller belum merespons'),
        isSuccess: lengkap,
        isError: !lengkap,
      );
      _arahkanSetelahSinkron();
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
        final teraktivasi = jws.isConnected && jws.isDataLoaded && jws.deviceInfo.isLicensed;
        final butuhAktivasi = jws.isConnected && !jws.deviceInfo.isLicensed;
        final gagalMuatData = jws.isConnected && jws.deviceInfo.isLicensed && !jws.isDataLoaded;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (teraktivasi && widget.onEnterPortal != null) ...[
              SectionCard(
                title: 'Controller Tersambung & Siap Dikelola',
                subtitle: 'ID ${jws.deviceInfo.deviceId.isEmpty ? "-" : jws.deviceInfo.deviceId} • WiFi ${jws.connectedSsid ?? jws.settings.apSsid}',
                trailing: StatusPill(
                  label: 'Berlisensi',
                  color: context.statusColors.success,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: widget.onEnterPortal,
                    icon: const Icon(Icons.dashboard_rounded),
                    label: const Text('Masuk ke Portal Menu'),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ] else if (gagalMuatData) ...[
              SectionCard(
                title: 'Controller Online — Gagal Muat Pengaturan',
                subtitle:
                    'Perangkat ${jws.deviceInfo.deviceId.isEmpty ? "-" : jws.deviceInfo.deviceId} merespons, namun pengaturan (/api/settings) gagal dimuat. '
                    '${jws.lastError ?? ""}',
                trailing: StatusPill(
                  label: 'Perlu Sinkron',
                  color: context.statusColors.warning,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: jws.isBusy
                        ? null
                        : () async {
                            final ok = await jws.syncAll();
                            if (!context.mounted) return;
                            showAppSnackBar(
                              context,
                              ok
                                  ? 'Pengaturan JWS berhasil dimuat ulang'
                                  : (jws.lastError ?? 'Gagal memuat pengaturan JWS'),
                              isSuccess: ok,
                              isError: !ok,
                            );
                            _arahkanSetelahSinkron();
                          },
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Muat Ulang Pengaturan & Masuk Portal'),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ] else if (!teraktivasi) ...[
              SectionCard(
                title: butuhAktivasi
                    ? 'Langkah Berikutnya: Atur Panel & Aktivasi'
                    : 'Langkah 1: Sambungkan WiFi Perangkat JWS',
                subtitle: butuhAktivasi
                    ? 'Controller tersambung (${jws.deviceInfo.deviceId}), wajib atur ukuran panel LED lalu aktivasi lisensi.'
                    : 'Pindai WiFi lalu ketuk SSID JWS (<Masjid>_JWS-XXXXXX-XXXX). Aplikasi otomatis memakai sandi WiFi standar perangkat.',
                trailing: StatusPill(
                  label: butuhAktivasi ? 'Butuh Panel & Lisensi' : 'Terkunci',
                  color: context.statusColors.warning,
                ),
                child: butuhAktivasi && widget.onOpenActivation != null
                    ? SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: widget.onOpenActivation,
                          icon: const Icon(Icons.verified_user_rounded),
                          label: const Text('Atur Panel & Aktivasi Lisensi'),
                        ),
                      )
                    : const Text(
                        'Setelah terhubung, atur ukuran panel LED lalu masukkan kode aktivasi dari Admin untuk membuka seluruh menu JWS.',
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
                                final tersambung = ok && jws.isConnected && jws.isDataLoaded;
                                showAppSnackBar(
                                  context,
                                  ok
                                      ? (tersambung
                                          ? 'WiFi aktif diikat (${jws.connectedSsid ?? "-"})'
                                          : 'WiFi tersambung (${jws.connectedSsid ?? "-"}), controller belum merespons')
                                      : 'Ponsel tidak tersambung ke WiFi',
                                  isSuccess: tersambung,
                                  isError: !tersambung,
                                );
                                if (tersambung) _arahkanSetelahSinkron();
                              },
                        icon: const Icon(Icons.link_rounded, size: 18),
                        label: const Text('Bind WiFi Aktif'),
                      ),
                      FilledButton.icon(
                        onPressed: jws.isBusy
                            ? null
                            : () async {
                                final port = int.tryParse(_portCtrl.text.trim()) ?? JwsProtocol.defaultPort;
                                await jws.setConnectionTarget(_ipCtrl.text, port);
                                final ok = await jws.syncAll();
                                if (!context.mounted) return;
                                showAppSnackBar(
                                  context,
                                  ok
                                      ? 'Cek & sinkronisasi berhasil'
                                      : (jws.lastError ?? 'Controller tidak merespons'),
                                  isSuccess: ok,
                                  isError: !ok,
                                );
                                if (ok) _arahkanSetelahSinkron();
                              },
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
                        final tersimpan = jws.savedWifiPasswords.containsKey(item.ssid);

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
                              '${tersimpan ? " • Sandi tersimpan" : ""}',
                            ),
                            trailing: tersimpan
                                ? IconButton(
                                    tooltip: 'Lupakan sandi tersimpan',
                                    onPressed: jws.isBusy
                                        ? null
                                        : () async {
                                            await jws.forgetSavedWifiPassword(item.ssid);
                                            if (context.mounted) {
                                              showAppSnackBar(
                                                context,
                                                'Sandi tersimpan untuk ${item.ssid} dihapus',
                                              );
                                            }
                                          },
                                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                                  )
                                : Icon(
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

class _WifiPasswordDialog extends StatefulWidget {
  final String ssid;
  final String standardFallback;

  const _WifiPasswordDialog({
    required this.ssid,
    required this.standardFallback,
  });

  @override
  State<_WifiPasswordDialog> createState() => _WifiPasswordDialogState();
}

class _WifiPasswordDialogState extends State<_WifiPasswordDialog> {
  final TextEditingController _pwCtrl = TextEditingController();
  bool _sembunyikan = true;

  @override
  void dispose() {
    _pwCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Sambungkan ke ${widget.ssid}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _pwCtrl,
            obscureText: _sembunyikan,
            decoration: InputDecoration(
              labelText: 'Password WiFi',
              hintText: 'Minimal 8 karakter',
              suffixIcon: IconButton(
                tooltip: _sembunyikan ? 'Lihat sandi' : 'Sembunyikan sandi',
                onPressed: () => setState(() => _sembunyikan = !_sembunyikan),
                icon: Icon(
                  _sembunyikan ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (widget.standardFallback.isNotEmpty)
                ActionChip(
                  label: const Text('Sandi Standar Unit'),
                  onPressed: () => _pwCtrl.text = widget.standardFallback,
                ),
              ActionChip(
                label: const Text('Sandi Lama (123456789)'),
                onPressed: () => _pwCtrl.text = JwsProtocol.defaultPassword,
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _pwCtrl.text),
          child: const Text('Sambungkan'),
        ),
      ],
    );
  }
}
