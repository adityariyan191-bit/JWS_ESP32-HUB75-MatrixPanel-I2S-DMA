import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/auth_controller.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';
import 'app_update_page.dart';

Widget pesanTolakAksesFirmware(BuildContext context) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.security_rounded, size: 52, color: context.statusColors.danger),
          const SizedBox(height: 12),
          const Text(
            'Akses ditolak. Update Firmware JWS hanya untuk Admin atau Manager.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class _BarisInfoFirmware extends StatelessWidget {
  final String label;
  final String value;

  const _BarisInfoFirmware(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Text(label, style: TextStyle(color: context.statusColors.textMuted)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sub-halaman Langkah 1: Masuk Portal & unduh kapsul terenkripsi ke brankas aplikasi.
class SubHalamanLangkah1Unduh extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;
  final VoidCallback? onOpenAppUpdatePage;

  const SubHalamanLangkah1Unduh({
    super.key,
    required this.jws,
    required this.auth,
    this.onOpenAppUpdatePage,
  });

  @override
  State<SubHalamanLangkah1Unduh> createState() => _SubHalamanLangkah1UnduhState();
}

class _SubHalamanLangkah1UnduhState extends State<SubHalamanLangkah1Unduh> {
  late final TextEditingController _portalUrlCtrl;
  late final TextEditingController _portalEmailCtrl;
  late final TextEditingController _portalPwCtrl;

  bool _downloading = false;
  double _progress = 0.0;
  String _statusText = '';
  bool _urlSynced = false;
  bool _pcbSynced = false;
  int _selectedPcb = 0; // 0=Universal, 1=PCB A, 2=PCB B, 3=PCB C, 4=PCB D

  @override
  void initState() {
    super.initState();
    widget.jws.addListener(_onLangkah1Changed);
    _portalUrlCtrl = TextEditingController(text: widget.jws.portalUrl);
    _portalEmailCtrl = TextEditingController(text: widget.jws.portalEmail ?? '');
    _portalPwCtrl = TextEditingController();
    _sinkronAwalDariPerangkat();
  }

  void _sinkronAwalDariPerangkat() {
    final jws = widget.jws;
    if (!_urlSynced && jws.isDataLoaded && jws.deviceInfo.cloudUrl.isNotEmpty) {
      _portalUrlCtrl.text = jws.deviceInfo.cloudUrl;
      _urlSynced = true;
    }
    final pcb = jws.lastKnownDevicePcb;
    if (!_pcbSynced && pcb >= 1 && pcb <= 4) {
      _selectedPcb = pcb;
      _pcbSynced = true;
    }
  }

  void _onLangkah1Changed() {
    if (!mounted) return;
    final prevPcb = _selectedPcb;
    _sinkronAwalDariPerangkat();
    if (_selectedPcb != prevPcb) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant SubHalamanLangkah1Unduh oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onLangkah1Changed);
      widget.jws.addListener(_onLangkah1Changed);
      _sinkronAwalDariPerangkat();
    }
  }

  @override
  void dispose() {
    widget.jws.removeListener(_onLangkah1Changed);
    _portalUrlCtrl.dispose();
    _portalEmailCtrl.dispose();
    _portalPwCtrl.dispose();
    super.dispose();
  }

  Future<void> _downloadFirmware(PortalReleaseSummary fw) async {
    await widget.jws.setPortalUrl(_portalUrlCtrl.text);
    setState(() {
      _downloading = true;
      _progress = 0.0;
      _statusText = 'Mengunduh kapsul terenkripsi ${fw.version}...';
    });
    try {
      await widget.jws.downloadPortalFirmwareToCache(fw, (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = 1.0;
        _statusText = 'Kapsul ${fw.version} tersimpan aman di brankas privat aplikasi.';
      });
      showAppSnackBar(
        context,
        'Kapsul ${fw.version} terverifikasi dan siap dipasang (Langkah 2 -> 3).',
        isSuccess: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _statusText = 'Gagal mengunduh kapsul: $e';
      });
      showAppSnackBar(context, 'Gagal mengunduh firmware: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.auth.canManageSystem) return pesanTolakAksesFirmware(context);

    return ListenableBuilder(
      listenable: widget.jws,
      builder: (builderCtx, _) {
        final jws = widget.jws;
        final manifest = jws.portalManifest;
        final latestFw = manifest?.firmwareUntukPcb(_selectedPcb);
        final step1Done = jws.hasValidFirmwareCapsule;
        final isAlreadyInVault = latestFw != null &&
            step1Done &&
            jws.cachedFirmwareSha256 == latestFw.sha256 &&
            jws.cachedFirmwareVersionCode == latestFw.versionCode;
        final knownDevCode = jws.lastKnownDeviceVersionCode;
        final serverOlderThanDevice =
            latestFw != null && knownDevCode > 0 && latestFw.versionCode < knownDevCode;
        final vaultOutdatedVsServer = step1Done &&
            latestFw != null &&
            jws.cachedFirmwareVersionCode != null &&
            latestFw.versionCode > jws.cachedFirmwareVersionCode!;
        final allStaleWarning = _selectedPcb == 0 && (manifest?.isAllPcbStaleThanSpecific ?? false);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: SectionCard(
                title: 'Langkah 1 — Unduh Firmware dari Portal (Online Internet)',
                subtitle:
                    'Pastikan HP terhubung internet/WiFi rumah. Berkas disimpan terenkripsi & tidak dapat dibuka manual.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _portalUrlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'URL Web Portal',
                        hintText: 'https://jws.aljannah.my.id',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      key: ValueKey('fw_target_pcb_$_selectedPcb'),
                      initialValue: _selectedPcb,
                      decoration: const InputDecoration(
                        labelText: 'Target PCB ESP32 (agar kapsul OTA tidak salah pin)',
                      ),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('PCB A (Merah Microten)')),
                        DropdownMenuItem(value: 2, child: Text('PCB B (PCB Hijau)')),
                        DropdownMenuItem(value: 3, child: Text('PCB C')),
                        DropdownMenuItem(value: 4, child: Text('PCB D')),
                        DropdownMenuItem(value: 0, child: Text('Semua PCB (Universal / Custom)')),
                      ],
                      onChanged: _downloading
                          ? null
                          : (val) => setState(() => _selectedPcb = val ?? 0),
                    ),
                    const SizedBox(height: 10),
                    if (jws.isPortalLoggedIn)
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Text(
                            'Akun Portal aktif: ${jws.portalEmail ?? '-'}',
                            style: TextStyle(
                              color: builderCtx.statusColors.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextButton(
                            onPressed: jws.isBusy ? null : () => jws.logoutPortalAccount(),
                            child: const Text('Keluar Portal'),
                          ),
                        ],
                      )
                    else ...[
                      TextField(
                        controller: _portalEmailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email Portal Web (untuk autentikasi unduhan)',
                          hintText: 'customer@masjid.id',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _portalPwCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Password Portal Web'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: jws.isBusy
                            ? null
                            : () async {
                                await jws.setPortalUrl(_portalUrlCtrl.text);
                                try {
                                  await jws.loginPortalAccount(
                                    _portalEmailCtrl.text,
                                    _portalPwCtrl.text,
                                  );
                                  _portalPwCtrl.clear();
                                  if (builderCtx.mounted) {
                                    showAppSnackBar(
                                      builderCtx,
                                      'Login Portal Web berhasil',
                                      isSuccess: true,
                                    );
                                  }
                                } catch (e) {
                                  if (builderCtx.mounted) {
                                    showAppSnackBar(
                                      builderCtx,
                                      'Login Portal gagal: $e',
                                      isError: true,
                                    );
                                  }
                                }
                              },
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text('Masuk Akun Portal'),
                      ),
                    ],
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      onPressed: (jws.isBusy || _downloading)
                          ? null
                          : () async {
                              await jws.setPortalUrl(_portalUrlCtrl.text);
                              try {
                                await jws.checkPortalUpdates();
                                if (builderCtx.mounted) {
                                  showAppSnackBar(
                                    builderCtx,
                                    'Daftar rilis Portal berhasil dimuat',
                                    isSuccess: true,
                                  );
                                }
                              } catch (e) {
                                if (builderCtx.mounted) {
                                  showAppSnackBar(
                                    builderCtx,
                                    'Gagal mengecek Portal (pastikan HP online): $e',
                                    isError: true,
                                  );
                                }
                              }
                            },
                      icon: const Icon(Icons.cloud_sync_rounded, size: 18),
                      label: const Text('Cek Rilis Firmware Terbaru'),
                    ),
                    if (manifest != null && latestFw == null) ...[
                      const Divider(height: 22),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: builderCtx.statusColors.danger.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Belum ada rilis firmware untuk ${deskripsiTargetPcb(_selectedPcb == 0 ? 'all' : '$_selectedPcb')} di Portal ini.',
                          style: TextStyle(color: builderCtx.statusColors.danger),
                        ),
                      ),
                    ],
                    if (latestFw != null) ...[
                      const Divider(height: 22),
                      if (knownDevCode > 0)
                        _BarisInfoFirmware(
                          'Perangkat Terakhir',
                          '${jws.lastKnownDeviceVersion.isEmpty ? "-" : jws.lastKnownDeviceVersion} '
                              '(kode $knownDevCode • ${deskripsiTargetPcb(jws.lastKnownDevicePcb > 0 ? "${jws.lastKnownDevicePcb}" : "all")})',
                        ),
                      _BarisInfoFirmware(
                        'Rilis Server',
                        '${latestFw.version} (kode ${latestFw.versionCode})',
                      ),
                      _BarisInfoFirmware(
                        'Target PCB',
                        deskripsiTargetPcb(latestFw.pcbType),
                      ),
                      _BarisInfoFirmware(
                        'Ukuran Kapsul',
                        '${(latestFw.sizeBytes / 1024).toStringAsFixed(1)} KB',
                      ),
                      if (latestFw.waktuRilisLokal.isNotEmpty)
                        _BarisInfoFirmware('Waktu Rilis', latestFw.waktuRilisLokal),
                      if (allStaleWarning) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: builderCtx.statusColors.warning.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: builderCtx.statusColors.warning.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            'Perhatian: Rilis Universal (${latestFw.version}) di server tertinggal dari rilis PCB spesifik '
                            '(${manifest?.latestFirmware?.version ?? "-"}). Pilih Target PCB A/B/C/D sesuai board Anda!',
                            style: TextStyle(
                              fontSize: 12,
                              color: builderCtx.statusColors.warning,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      if (serverOlderThanDevice) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: builderCtx.statusColors.danger.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: builderCtx.statusColors.danger.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            'Peringatan Versi: Rilis server ${latestFw.version} (kode ${latestFw.versionCode}) '
                            'lebih lama daripada perangkat Anda (${jws.lastKnownDeviceVersion}, kode $knownDevCode). '
                            'Pastikan Target PCB & URL Server Portal benar sebelum mengunduh.',
                            style: TextStyle(
                              fontSize: 12,
                              color: builderCtx.statusColors.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        latestFw.changelog,
                        style: Theme.of(builderCtx).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: (jws.isBusy || _downloading || isAlreadyInVault)
                            ? null
                            : () => _downloadFirmware(latestFw),
                        icon: Icon(
                          isAlreadyInVault ? Icons.verified_rounded : Icons.downloading_rounded,
                        ),
                        label: Text(
                          isAlreadyInVault
                              ? 'Sudah Diunduh di Brankas'
                              : (vaultOutdatedVsServer
                                  ? 'Perbarui Brankas (${jws.cachedFirmwareVersion ?? "-"} -> ${latestFw.version})'
                                  : 'Unduh Kapsul Firmware ke Brankas'),
                        ),
                      ),
                    ],
                    if (manifest?.latestApp != null && jws.hasAppUpdateAvailable) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          if (widget.onOpenAppUpdatePage != null) {
                            Navigator.of(builderCtx).pop();
                            widget.onOpenAppUpdatePage!();
                          } else {
                            Navigator.of(builderCtx).push(
                              MaterialPageRoute<void>(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(title: const Text('Update Aplikasi OTA')),
                                  body: AppUpdatePage(jws: jws),
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.android_rounded, size: 18),
                        label: Text('Update Aplikasi v${manifest!.latestApp!.version} Tersedia'),
                      ),
                    ],
                    if (_downloading || _statusText.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      LinearProgressIndicator(
                        value: _downloading ? _progress : (_progress == 1 ? 1 : 0),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _statusText,
                        textAlign: TextAlign.center,
                        style: Theme.of(builderCtx).textTheme.bodySmall,
                      ),
                    ],
                    if (step1Done) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: builderCtx.statusColors.success.withValues(alpha: 0.12),
                          border: Border.all(
                            color: builderCtx.statusColors.success.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.lock_rounded, color: builderCtx.statusColors.success),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Brankas Terisi: ${jws.cachedFirmwareVersion} (kode ${jws.cachedFirmwareVersionCode ?? '-'})'
                                '\nKapsul terenkripsi siap dikirim offline.',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                            TextButton(
                              onPressed:
                                  _downloading ? null : () => jws.clearCachedFirmwareVault(),
                              child: const Text('Hapus'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Sub-halaman Langkah 2: Verifikasi sambungan WiFi JWS & status lisensi.
class SubHalamanLangkah2Koneksi extends StatelessWidget {
  final JwsController jws;
  final AuthController auth;
  final VoidCallback? onOpenWifiPage;
  final VoidCallback? onOpenActivationPage;

  const SubHalamanLangkah2Koneksi({
    super.key,
    required this.jws,
    required this.auth,
    this.onOpenWifiPage,
    this.onOpenActivationPage,
  });

  @override
  Widget build(BuildContext context) {
    if (!auth.canManageSystem) return pesanTolakAksesFirmware(context);

    return ListenableBuilder(
      listenable: jws,
      builder: (builderCtx, _) {
        final info = jws.deviceInfo;
        final terhubung = jws.isConnected && jws.isDataLoaded;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: SectionCard(
                title: 'Langkah 2 — Pindah ke WiFi Perangkat & Verifikasi Lisensi',
                subtitle:
                    'Setelah paket berada di brankas, sambungkan HP ke WiFi AP perangkat JWS.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _BarisInfoFirmware(
                      'WiFi Tersambung',
                      jws.connectedSsid ?? 'Belum tersambung ke WiFi JWS',
                    ),
                    _BarisInfoFirmware(
                      'Koneksi Perangkat',
                      terhubung ? 'Terhubung (${jws.ipAddress})' : 'Belum tersambung ke ESP32',
                    ),
                    _BarisInfoFirmware(
                      'Status Lisensi',
                      !terhubung
                          ? 'Menunggu koneksi ESP32'
                          : (info.isLicensed
                              ? 'Aktif (${info.licenseTier})'
                              : 'Terkunci (Butuh Aktivasi)'),
                    ),
                    if (terhubung) ...[
                      _BarisInfoFirmware('Device ID', info.deviceId.isNotEmpty ? info.deviceId : '-'),
                      _BarisInfoFirmware('Versi Aktif', '${info.version} (kode ${info.versionCode})'),
                      _BarisInfoFirmware('Tipe PCB', 'PCB Tipe ${info.pcbConfig}'),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: onOpenWifiPage == null
                              ? null
                              : () {
                                  Navigator.of(builderCtx).pop();
                                  onOpenWifiPage!();
                                },
                          icon: const Icon(Icons.wifi_rounded, size: 18),
                          label: Text(terhubung ? 'Ganti WiFi' : 'Sambungkan WiFi JWS'),
                        ),
                        if (jws.canSync)
                          FilledButton.tonalIcon(
                            onPressed: jws.isBusy
                                ? null
                                : () async {
                                    try {
                                      await jws.syncAll();
                                    } catch (e) {
                                      if (builderCtx.mounted) {
                                        showAppSnackBar(
                                          builderCtx,
                                          'Gagal membaca perangkat: $e',
                                          isError: true,
                                        );
                                      }
                                    }
                                  },
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Cek Ulang Perangkat'),
                          ),
                        if (terhubung && !info.isLicensed && onOpenActivationPage != null)
                          FilledButton.icon(
                            onPressed: () {
                              Navigator.of(builderCtx).pop();
                              onOpenActivationPage!();
                            },
                            icon: const Icon(Icons.key_rounded, size: 18),
                            label: const Text('Aktivasi Lisensi'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Sub-halaman Langkah 3: Pemasangan kapsul terenkripsi JWSPKG01 ke ESP32.
class SubHalamanLangkah3Pasang extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;

  const SubHalamanLangkah3Pasang({super.key, required this.jws, required this.auth});

  @override
  State<SubHalamanLangkah3Pasang> createState() => _SubHalamanLangkah3PasangState();
}

class _SubHalamanLangkah3PasangState extends State<SubHalamanLangkah3Pasang> {
  bool _uploading = false;
  double _progress = 0.0;
  String _statusText = '';

  Future<void> _flashVaultCapsule() async {
    final ver = widget.jws.cachedFirmwareVersion ?? 'Baru';
    final verCode = widget.jws.cachedFirmwareVersionCode ?? 0;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mulai Update Firmware JWS?'),
        content: Text(
          'Kapsul Terenkripsi: $ver (kode $verCode)\n'
          'Target Perangkat: ${widget.jws.deviceInfo.deviceId.isNotEmpty ? widget.jws.deviceInfo.deviceId : widget.jws.ipAddress}\n\n'
          'Pastikan daya listrik ESP32 stabil hingga perangkat selesai restart.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Pasang')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() {
      _uploading = true;
      _progress = 0.0;
      _statusText = 'Mengirim kapsul terenkripsi ke ${widget.jws.ipAddress}...';
    });
    try {
      await widget.jws.uploadCachedFirmwareOta((p) {
        if (!mounted) return;
        setState(() {
          _progress = p;
          _statusText = p >= 0.99
              ? 'ESP32 memverifikasi HMAC, mendekripsi & menulis flash...'
              : 'Mengirim ${(p * 100).toStringAsFixed(0)}%';
        });
      });
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _progress = 1.0;
        _statusText = 'Pembaruan berhasil! ESP32 sedang restart otomatis.';
      });
      showAppSnackBar(
        context,
        'Firmware berhasil diperbarui. ESP32 restart...',
        isSuccess: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _statusText = 'Gagal memperbarui firmware: $e';
      });
      showAppSnackBar(context, 'Update OTA gagal: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.auth.canManageSystem) return pesanTolakAksesFirmware(context);

    return ListenableBuilder(
      listenable: widget.jws,
      builder: (builderCtx, _) {
        final jws = widget.jws;
        final info = jws.deviceInfo;
        final terhubung = jws.isConnected && jws.isDataLoaded;
        final teraktivasi = terhubung && info.isLicensed;
        final step1Done = jws.hasValidFirmwareCapsule;
        final step2Done = teraktivasi;
        final pcbSesuai = !step1Done || !step2Done || jws.isCachedFirmwareCompatibleWithDevice();

        final cachedCode = jws.cachedFirmwareVersionCode;
        final isSameVersion =
            step1Done && step2Done && cachedCode != null && cachedCode == info.versionCode;
        final isOlderVersion =
            step1Done && step2Done && cachedCode != null && cachedCode < info.versionCode;
        final canFlashNow =
            !_uploading && step1Done && step2Done && pcbSesuai && !isSameVersion && !isOlderVersion;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: SectionCard(
                title: 'Langkah 3 — Pasang Kapsul Firmware ke ESP32',
                subtitle:
                    'Pembaruan hanya berasal dari brankas terenkripsi terverifikasi (tidak ada pemilihan .bin bebas).',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!step1Done)
                      Text(
                        '• Lengkapi Langkah 1 terlebih dahulu untuk mengunduh kapsul terenkripsi.',
                        style: TextStyle(color: builderCtx.statusColors.textMuted),
                      )
                    else if (!step2Done)
                      Text(
                        '• Lengkapi Langkah 2: sambungkan HP ke WiFi perangkat JWS & pastikan lisensi aktif.',
                        style: TextStyle(color: builderCtx.statusColors.warning),
                      )
                    else if (!pcbSesuai)
                      Text(
                        '• Kapsul untuk PCB Tipe ${jws.cachedFirmwarePcbMask} tidak cocok dengan perangkat (PCB ${info.pcbConfig}).',
                        style: TextStyle(
                          color: builderCtx.statusColors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else if (isSameVersion)
                      Text(
                        '✓ Perangkat JWS sudah menjalankan firmware versi ${info.version} (kode ${info.versionCode}).',
                        style: TextStyle(
                          color: builderCtx.statusColors.success,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    else if (isOlderVersion)
                      Text(
                        '• Versi kapsul (${jws.cachedFirmwareVersion}, kode $cachedCode) lebih lama daripada firmware perangkat '
                        '(${info.version}, kode ${info.versionCode}). Kembali ke Langkah 1 -> pastikan Target PCB (${info.pcbConfig}) '
                        '& URL Portal benar lalu unduh rilis terbaru.',
                        style: TextStyle(color: builderCtx.statusColors.warning),
                      )
                    else
                      Text(
                        'Siap dipasang: ${jws.cachedFirmwareVersion} (kode ${jws.cachedFirmwareVersionCode}) -> menggantikan ${info.version}.',
                        style: TextStyle(
                          color: builderCtx.statusColors.success,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: canFlashNow ? _flashVaultCapsule : null,
                      icon: const Icon(Icons.system_update_rounded),
                      label: Text(
                        isSameVersion ? 'Firmware Sudah Terbaru' : 'Mulai Update Firmware JWS',
                      ),
                    ),
                    if (_uploading || _statusText.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      LinearProgressIndicator(
                        value: _uploading ? _progress : (_progress == 1 ? 1 : 0),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _statusText,
                        textAlign: TextAlign.center,
                        style: Theme.of(builderCtx).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Sub-halaman Diagnostik Perangkat & Cloud OTA langsung lewat WiFi router (Mode STA).
class SubHalamanDiagnostikCloudOta extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;

  const SubHalamanDiagnostikCloudOta({super.key, required this.jws, required this.auth});

  @override
  State<SubHalamanDiagnostikCloudOta> createState() => _SubHalamanDiagnostikCloudOtaState();
}

class _SubHalamanDiagnostikCloudOtaState extends State<SubHalamanDiagnostikCloudOta> {
  late final TextEditingController _portalUrlCtrl;
  bool _autoOta = false;
  JwsDeviceInfo? _lastSyncedInfo;

  @override
  void initState() {
    super.initState();
    widget.jws.addListener(_onDiagChanged);
    _portalUrlCtrl = TextEditingController(text: widget.jws.portalUrl);
    _sinkronInfo();
  }

  void _sinkronInfo() {
    final info = widget.jws.deviceInfo;
    if (identical(_lastSyncedInfo, info)) return;
    _lastSyncedInfo = info;
    _autoOta = info.autoOta;
    if (info.cloudUrl.isNotEmpty) {
      _portalUrlCtrl.text = info.cloudUrl;
    }
  }

  void _onDiagChanged() {
    if (!mounted) return;
    if (!identical(_lastSyncedInfo, widget.jws.deviceInfo)) {
      _sinkronInfo();
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant SubHalamanDiagnostikCloudOta oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onDiagChanged);
      widget.jws.addListener(_onDiagChanged);
      _sinkronInfo();
    }
  }

  @override
  void dispose() {
    widget.jws.removeListener(_onDiagChanged);
    _portalUrlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.auth.canManageSystem) return pesanTolakAksesFirmware(context);

    return ListenableBuilder(
      listenable: widget.jws,
      builder: (builderCtx, _) {
        final jws = widget.jws;
        final info = jws.deviceInfo;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: SectionCard(
                title: 'Diagnostik & Cloud OTA Langsung (Mode STA)',
                subtitle:
                    'Aktif jika ESP32 sudah tersambung ke WiFi router masjid yang memiliki internet.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _BarisInfoFirmware('Uptime', info.formattedUptime),
                    _BarisInfoFirmware(
                      'Free Heap',
                      '${(info.freeHeapBytes / 1024).toStringAsFixed(1)} KB',
                    ),
                    _BarisInfoFirmware(
                      'Flash Size',
                      '${(info.flashSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
                    ),
                    _BarisInfoFirmware(
                      'WiFi Router (STA)',
                      info.staConnected ? 'Terhubung' : 'Offline (Mode AP)',
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _portalUrlCtrl,
                      decoration: const InputDecoration(labelText: 'URL Cloud Portal ESP32'),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Auto-OTA di ESP32 saat Mode STA online'),
                      value: _autoOta,
                      onChanged: (v) => setState(() => _autoOta = v),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: jws.isBusy
                              ? null
                              : () async {
                                  try {
                                    await jws.saveEspCloudConfig(
                                      cloudUrl: _portalUrlCtrl.text.trim(),
                                      autoOta: _autoOta,
                                    );
                                    if (builderCtx.mounted) {
                                      showAppSnackBar(
                                        builderCtx,
                                        'Pengaturan Cloud OTA disimpan ke ESP32',
                                        isSuccess: true,
                                      );
                                    }
                                  } catch (e) {
                                    if (builderCtx.mounted) {
                                      showAppSnackBar(
                                        builderCtx,
                                        'Gagal menyimpan: $e',
                                        isError: true,
                                      );
                                    }
                                  }
                                },
                          icon: const Icon(Icons.save_outlined, size: 18),
                          label: const Text('Simpan URL Cloud ke ESP32'),
                        ),
                        if (info.staConnected)
                          FilledButton.tonalIcon(
                            onPressed: jws.isBusy
                                ? null
                                : () async {
                                    try {
                                      final msg = await jws.triggerEspCloudOta();
                                      if (builderCtx.mounted) {
                                        showAppSnackBar(builderCtx, msg, isSuccess: true);
                                      }
                                    } catch (e) {
                                      if (builderCtx.mounted) {
                                        showAppSnackBar(
                                          builderCtx,
                                          'Cloud OTA gagal: $e',
                                          isError: true,
                                        );
                                      }
                                    }
                                  },
                            icon: const Icon(Icons.cloud_download_rounded, size: 18),
                            label: const Text('Jalankan Cloud OTA di ESP32'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
