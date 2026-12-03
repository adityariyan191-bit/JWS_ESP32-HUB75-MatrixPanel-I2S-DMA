import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../services/jws_protocol.dart';
import '../state/auth_controller.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';
import '../widgets/pinout_config_section.dart';

Widget _pesanTolakAksesSistem(BuildContext context) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.admin_panel_settings_outlined,
            size: 52,
            color: context.statusColors.warning,
          ),
          const SizedBox(height: 12),
          const Text(
            'Pengaturan sistem & hardware hanya dapat diubah oleh Admin atau Manager.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

/// Sub-halaman Identitas Masjid & Alamat Portal Cloud (Mode STA).
class SubHalamanIdentitasCloud extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;

  const SubHalamanIdentitasCloud({super.key, required this.jws, required this.auth});

  @override
  State<SubHalamanIdentitasCloud> createState() => _SubHalamanIdentitasCloudState();
}

class _SubHalamanIdentitasCloudState extends State<SubHalamanIdentitasCloud> {
  late final TextEditingController _masjidCtrl;
  late final TextEditingController _cloudUrlCtrl;
  JwsSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _masjidCtrl = TextEditingController();
    _cloudUrlCtrl = TextEditingController(text: widget.jws.portalUrl);
    _isiDariPengaturan(widget.jws.settings);
  }

  void _isiDariPengaturan(JwsSettings s) {
    _lastSynced = s;
    _masjidCtrl.text = s.messages['n_masjid'] ?? '';
    if (widget.jws.deviceInfo.cloudUrl.isNotEmpty) {
      _cloudUrlCtrl.text = widget.jws.deviceInfo.cloudUrl;
    }
  }

  @override
  void dispose() {
    _masjidCtrl.dispose();
    _cloudUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _simpanIdentitasCloud() async {
    final nama = _masjidCtrl.text.trim();
    final cloudUrl = _cloudUrlCtrl.text.trim();
    if (nama.isEmpty) {
      showAppSnackBar(context, 'Nama masjid / mushola tidak boleh kosong', isError: true);
      return;
    }
    try {
      final slotMasjid = MessageSlotDef.firmwareSlots.firstWhere(
        (s) => s.jsonKey == 'n_masjid',
        orElse: () => MessageSlotDef.firmwareSlots.first,
      );
      final gaya = widget.jws.settings.messageStyles['n_masjid'] ?? const MessageStyle();
      await widget.jws.saveMessageSlot(slotMasjid, nama, gaya);
      await widget.jws.saveEspCloudConfig(
        cloudUrl: cloudUrl,
        autoOta: widget.jws.deviceInfo.autoOta,
      );
      if (mounted) {
        showAppSnackBar(context, 'Identitas masjid & URL Cloud tersimpan', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal menyimpan: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.auth.canManageSystem) return _pesanTolakAksesSistem(context);

    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        if (!identical(_lastSynced, widget.jws.settings) && widget.jws.isDataLoaded) {
          _isiDariPengaturan(widget.jws.settings);
        }
        final devId = widget.jws.deviceInfo.deviceId;
        final previewSsid = devId.isNotEmpty
            ? JwsProtocol.buildDefaultApSsid(
                _masjidCtrl.text.trim().isNotEmpty
                    ? _masjidCtrl.text.trim()
                    : JwsProtocol.defaultMasjidName,
                deviceId: devId,
              )
            : '';

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: 'Identitas Masjid & Cloud Portal',
                    subtitle: 'Nama tampil di panel LED & alamat server sinkronisasi Mode STA',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _masjidCtrl,
                          maxLength: 69,
                          decoration: const InputDecoration(labelText: 'Nama Masjid / Mushola'),
                        ),
                        if (previewSsid.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Contoh nama Hotspot default: $previewSsid',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: context.statusColors.textMuted,
                                ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        TextField(
                          controller: _cloudUrlCtrl,
                          decoration: const InputDecoration(
                            labelText: 'URL Portal Cloud (Mode STA)',
                            hintText: 'https://jws.aljannah.my.id',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed:
                        (widget.jws.canSync && !widget.jws.isBusy) ? _simpanIdentitasCloud : null,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Simpan Identitas & Cloud'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Sub-halaman pengaturan Hotspot AP ESP32 & Router WiFi masjid (Single-Mode NVS).
class SubHalamanWifiHotspotRouter extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;

  const SubHalamanWifiHotspotRouter({super.key, required this.jws, required this.auth});

  @override
  State<SubHalamanWifiHotspotRouter> createState() => _SubHalamanWifiHotspotRouterState();
}

class _SubHalamanWifiHotspotRouterState extends State<SubHalamanWifiHotspotRouter> {
  late final TextEditingController _apSsidCtrl;
  late final TextEditingController _apPwCtrl;
  late final TextEditingController _staSsidCtrl;
  late final TextEditingController _staPwCtrl;

  bool _hideSsid = false;
  bool _apCustomManual = false;
  bool _apPwCustomManual = false;
  List<WifiNetworkItem> _espNetworks = [];
  bool _scanningEsp = false;
  JwsSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _apSsidCtrl = TextEditingController();
    _apPwCtrl = TextEditingController();
    _staSsidCtrl = TextEditingController();
    _staPwCtrl = TextEditingController();
    _isiDariPengaturan(widget.jws.settings);
  }

  void _isiDariPengaturan(JwsSettings s) {
    _lastSynced = s;
    _apCustomManual = s.apCustom;
    _apPwCustomManual = s.apPwCustom;
    _apSsidCtrl.text = s.apSsid;
    _apPwCtrl.text = s.apPassword;
    if (widget.jws.deviceInfo.staSsid.isNotEmpty) {
      _staSsidCtrl.text = widget.jws.deviceInfo.staSsid;
    }
    _hideSsid = s.hideSsid;
  }

  @override
  void dispose() {
    _apSsidCtrl.dispose();
    _apPwCtrl.dispose();
    _staSsidCtrl.dispose();
    _staPwCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanEspWifi() async {
    setState(() => _scanningEsp = true);
    try {
      final nets = await widget.jws.client.scanDeviceWifi();
      if (!mounted) return;
      setState(() {
        _espNetworks = nets;
        if (nets.isNotEmpty && _staSsidCtrl.text.trim().isEmpty) {
          _staSsidCtrl.text = nets.first.ssid;
        }
      });
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Scan WiFi ESP32 gagal: $e', isError: true);
    } finally {
      if (mounted) setState(() => _scanningEsp = false);
    }
  }

  Future<void> _saveWifiConfig({bool restartNow = false}) async {
    final apSsid = _apSsidCtrl.text.trim();
    final apPw = _apPwCtrl.text;
    final staSsid = _staSsidCtrl.text.trim();
    if (apSsid.isEmpty) {
      showAppSnackBar(context, 'SSID Hotspot AP wajib diisi', isError: true);
      return;
    }
    if (apPw.length < 8) {
      showAppSnackBar(context, 'Password Hotspot AP minimal 8 karakter', isError: true);
      return;
    }
    if (restartNow && staSsid.isEmpty) {
      showAppSnackBar(
        context,
        'Pilih atau ketik SSID WiFi router dulu sebelum ke Mode STA',
        isError: true,
      );
      return;
    }
    try {
      final res = await widget.jws.client.saveWifiConfig(
        apSsid: apSsid,
        apPassword: apPw,
        staSsid: staSsid.isNotEmpty ? staSsid : null,
        staPassword: _staPwCtrl.text,
        restartNow: restartNow,
        apSsidAuto: !_apCustomManual,
        apPwAuto: !_apPwCustomManual,
      );
      if (_hideSsid != widget.jws.settings.hideSsid && !restartNow) {
        await widget.jws.client.saveSystem({'hide_ssid': _hideSsid ? 1 : 0});
      }
      if (mounted) {
        final nextMode = res['next_boot_mode']?.toString() ?? (staSsid.isNotEmpty ? 'STA' : 'AP');
        showAppSnackBar(
          context,
          restartNow
              ? 'WiFi disimpan! ESP32 restart menuju Mode $nextMode...'
              : 'WiFi disimpan. Saat ESP32 direstart otomatis masuk Mode $nextMode.',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal simpan WiFi: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.auth.canManageSystem) return _pesanTolakAksesSistem(context);

    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        if (!identical(_lastSynced, widget.jws.settings) && widget.jws.isDataLoaded) {
          _isiDariPengaturan(widget.jws.settings);
        }
        final devId = widget.jws.deviceInfo.deviceId;
        final namaRef = widget.jws.settings.messages['n_masjid'] ?? JwsProtocol.defaultMasjidName;
        final autoSsidPreview = devId.isNotEmpty
            ? JwsProtocol.buildDefaultApSsid(namaRef, deviceId: devId)
            : '';

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: SectionCard(
                title: 'Hotspot AP & Router STA (Single-Mode NVS)',
                subtitle:
                    'Mode aktif: ${widget.jws.deviceInfo.mode} • Boot berikut: ${widget.jws.deviceInfo.nextBootMode}',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _apSsidCtrl,
                      maxLength: 31,
                      decoration: InputDecoration(
                        labelText: 'SSID Hotspot AP Controller',
                        helperMaxLines: 2,
                        helperText: autoSsidPreview.isNotEmpty
                            ? 'Default Masjid+ID: $autoSsidPreview'
                            : 'Format default: <Nama Masjid>_JWS-XXXXXX-XXXX',
                      ),
                      onChanged: (v) {
                        final trimmed = v.trim();
                        final isCustom = autoSsidPreview.isEmpty || trimmed != autoSsidPreview;
                        if (isCustom != _apCustomManual) {
                          setState(() => _apCustomManual = isCustom);
                        }
                      },
                    ),
                    if (autoSsidPreview.isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _apCustomManual = false;
                              _apSsidCtrl.text = autoSsidPreview;
                            });
                          },
                          icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                          label: const Text('Pakai Nama Masjid + ID Aktivasi'),
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _apPwCtrl,
                      maxLength: 63,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Password AP (min. 8 karakter)',
                        helperMaxLines: 2,
                        helperText: devId.isNotEmpty
                            ? 'Sandi standar unit: ${JwsProtocol.deriveDefaultApPassword(devId)}'
                            : 'Bawaan pabrik memakai sandi standar unik per unit',
                      ),
                      onChanged: (v) {
                        final stdPw =
                            devId.isNotEmpty ? JwsProtocol.deriveDefaultApPassword(devId) : '';
                        final isCustom = stdPw.isEmpty || v != stdPw;
                        if (isCustom != _apPwCustomManual) {
                          setState(() => _apPwCustomManual = isCustom);
                        }
                      },
                    ),
                    if (devId.isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _apPwCustomManual = false;
                              _apPwCtrl.text = JwsProtocol.deriveDefaultApPassword(devId);
                            });
                          },
                          icon: const Icon(Icons.key_rounded, size: 16),
                          label: const Text('Pakai Sandi Standar Unit'),
                        ),
                      ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Sembunyikan SSID AP'),
                      value: _hideSsid,
                      onChanged: (v) => setState(() => _hideSsid = v),
                    ),
                    const Divider(height: 20),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Router WiFi (Mode STA)',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: (widget.jws.canSync && !_scanningEsp) ? _scanEspWifi : null,
                          icon: _scanningEsp
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Scan dari ESP32'),
                        ),
                      ],
                    ),
                    if (widget.jws.deviceInfo.staSsid.isNotEmpty) ...[
                      Text(
                        'Router tersimpan: ${widget.jws.deviceInfo.staSsid} (${widget.jws.deviceInfo.staVerified ? 'Terverifikasi' : 'Belum terverifikasi'})',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (_espNetworks.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        initialValue:
                            _espNetworks.where((n) => n.ssid == _staSsidCtrl.text).length == 1
                                ? _staSsidCtrl.text
                                : null,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Pilih dari Hasil Scan ESP32'),
                        items: _espNetworks
                            .map(
                              (n) => DropdownMenuItem(
                                value: n.ssid,
                                child: Text(
                                  '${n.ssid} (${n.rssi} dBm)',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _staSsidCtrl.text = v);
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: _staSsidCtrl,
                      maxLength: 32,
                      decoration: const InputDecoration(labelText: 'SSID Router WiFi (Mode STA)'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _staPwCtrl,
                      maxLength: 63,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Password Router WiFi (Mode STA)'),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: (widget.jws.canSync && !widget.jws.isBusy)
                              ? () => _saveWifiConfig(restartNow: false)
                              : null,
                          icon: const Icon(Icons.save_rounded),
                          label: const Text('Simpan WiFi'),
                        ),
                        FilledButton.icon(
                          onPressed: (widget.jws.canSync && !widget.jws.isBusy)
                              ? () => _saveWifiConfig(restartNow: true)
                              : null,
                          icon: const Icon(Icons.restart_alt_rounded),
                          label: const Text('Simpan & Restart -> Mode STA'),
                        ),
                        if (widget.jws.deviceInfo.mode == 'STA' ||
                            widget.jws.deviceInfo.nextBootMode == 'STA')
                          OutlinedButton.icon(
                            onPressed: (widget.jws.canSync && !widget.jws.isBusy)
                                ? () async {
                                    final messenger = ScaffoldMessenger.of(context);
                                    try {
                                      final res =
                                          await widget.jws.switchWifiMode('AP', restart: true);
                                      if (!mounted) return;
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            res['message']?.toString() ??
                                                'Perintah pindah ke Mode AP dikirim. ESP32 restart.',
                                          ),
                                        ),
                                      );
                                    } catch (e) {
                                      if (!mounted) return;
                                      messenger.showSnackBar(
                                        SnackBar(content: Text('Gagal pindah ke Mode AP: $e')),
                                      );
                                    }
                                  }
                                : null,
                            icon: const Icon(Icons.wifi_tethering_rounded),
                            label: const Text('Kembali ke Mode AP'),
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

/// Sub-halaman Auto-Discovery jws.local serta Ekspor/Impor & Setup Awal JSON.
class SubHalamanCariCadangkan extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;

  const SubHalamanCariCadangkan({super.key, required this.jws, required this.auth});

  @override
  State<SubHalamanCariCadangkan> createState() => _SubHalamanCariCadangkanState();
}

class _SubHalamanCariCadangkanState extends State<SubHalamanCariCadangkan> {
  Future<void> _applyInitialSetup() async {
    final s = widget.jws.settings;
    final info = widget.jws.deviceInfo;
    final apSsid = s.apSsid.trim();
    final apPw = s.apPassword;
    if (apSsid.isEmpty || apPw.length < 8) {
      showAppSnackBar(
        context,
        'SSID AP & sandi AP (min 8 karakter) harus valid di menu WiFi Hotspot',
        isError: true,
      );
      return;
    }
    try {
      final restart = await widget.jws.applyInitialSetupBundle(
        masjidName: s.messages['n_masjid'] ?? JwsProtocol.defaultMasjidName,
        apSsid: apSsid,
        apPassword: apPw,
        hideSsid: s.hideSsid,
        staSsid: info.staSsid.trim().isNotEmpty ? info.staSsid.trim() : null,
        staPassword: '',
        buzzer: s.buzzer,
        pcbConfig: s.pcbConfig,
        useDefaultPcb: false,
        pins: s.pins,
        panelWidth: s.panelWidth,
        panelHeight: s.panelHeight,
        panelCount: s.panelCount,
        panelScan: s.panelScan,
        panelDriver: s.panelDriver,
        cloudUrl: info.cloudUrl.isNotEmpty ? info.cloudUrl : widget.jws.portalUrl,
        apSsidAuto: !s.apCustom,
      );
      if (mounted) {
        showAppSnackBar(
          context,
          restart
              ? 'Setup Awal diterapkan dalam 1 langkah, ESP32 restart...'
              : 'Setup Awal berhasil diterapkan.',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Setup Awal gagal: $e', isError: true);
    }
  }

  Future<void> _exportConfig() async {
    try {
      final jsonStr = await widget.jws.exportConfigJsonString();
      final saved = await widget.jws.saveConfigToPhoneFile('jws_config.json', jsonStr);
      if (mounted) {
        showAppSnackBar(
          context,
          saved ? 'File jws_config.json berhasil diekspor' : 'Ekspor config dibatalkan',
          isSuccess: saved,
        );
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal ekspor config: $e', isError: true);
    }
  }

  Future<void> _importConfig() async {
    try {
      final decoded = await widget.jws.pickConfigFromPhoneFile();
      if (decoded == null) return;
      final restarting = await widget.jws.importConfigBundle(decoded);
      if (mounted) {
        showAppSnackBar(
          context,
          restarting
              ? 'File Config diunggah & diterapkan, ESP32 restart...'
              : 'File Config berhasil diterapkan ke ESP32',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Impor config gagal: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.auth.canManageSystem) return _pesanTolakAksesSistem(context);

    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: 'Auto-Discovery Controller',
                    subtitle: 'IP aktif: ${widget.jws.ipAddress} • Port ${widget.jws.port}',
                    child: OutlinedButton.icon(
                      onPressed: widget.jws.isBusy
                          ? null
                          : () async {
                              final ip = await widget.jws.discoverDevice();
                              if (!context.mounted) return;
                              showAppSnackBar(
                                context,
                                ip != null
                                    ? 'Ditemukan di $ip'
                                    : 'Perangkat jws.local tidak ditemukan',
                                isSuccess: ip != null,
                                isError: ip == null,
                              );
                            },
                      icon: const Icon(Icons.radar_rounded),
                      label: const Text('Cari Otomatis (jws.local)'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SetupFileConfigCard(
                    canSync: widget.jws.canSync,
                    isBusy: widget.jws.isBusy,
                    onApplyInitialSetup: _applyInitialSetup,
                    onExportConfig: _exportConfig,
                    onImportConfig: _importConfig,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Sub-halaman teknis PCB, Pinout GPIO & Konfigurasi Panel LED HUB75.
class SubHalamanHardwarePanel extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;

  const SubHalamanHardwarePanel({super.key, required this.jws, required this.auth});

  @override
  State<SubHalamanHardwarePanel> createState() => _SubHalamanHardwarePanelState();
}

class _SubHalamanHardwarePanelState extends State<SubHalamanHardwarePanel> {
  late final TextEditingController _widthCtrl;
  late final TextEditingController _heightCtrl;
  late final TextEditingController _countCtrl;

  bool _buzzer = true;
  int _pcbType = 2;
  JwsPinoutConfig _customPins = const JwsPinoutConfig();
  bool _useDefaultPcb = false;
  int _panelScan = 0;
  int _panelDriver = 0;
  String _preset = 'custom';
  JwsSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _widthCtrl = TextEditingController();
    _heightCtrl = TextEditingController();
    _countCtrl = TextEditingController();
    _isiDariPengaturan(widget.jws.settings);
  }

  void _isiDariPengaturan(JwsSettings s) {
    _lastSynced = s;
    _buzzer = s.buzzer;
    _pcbType = s.pcbConfig;
    _customPins = s.pins;
    _widthCtrl.text = s.panelWidth.toString();
    _heightCtrl.text = s.panelHeight.toString();
    _countCtrl.text = s.panelCount.toString();
    _panelScan = s.panelScan;
    _panelDriver = s.panelDriver;
    _preset = _detectPreset(s.panelWidth, s.panelHeight, s.panelScan);
  }

  String _detectPreset(int w, int h, int scan) {
    if (w == 32 && h == 16 && scan == 2) return 'p10_14';
    if (w == 64 && h == 32 && scan == 0) return 'p5_116';
    if (w == 32 && h == 16 && scan == 1) return 'p10_18';
    return 'custom';
  }

  void _applyPreset(String preset) {
    setState(() {
      _preset = preset;
      if (preset == 'p10_14') {
        _widthCtrl.text = '32';
        _heightCtrl.text = '16';
        _panelScan = 2;
      } else if (preset == 'p5_116') {
        _widthCtrl.text = '64';
        _heightCtrl.text = '32';
        _panelScan = 0;
      } else if (preset == 'p10_18') {
        _widthCtrl.text = '32';
        _heightCtrl.text = '16';
        _panelScan = 1;
      }
    });
  }

  @override
  void dispose() {
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    _countCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveHardware() async {
    final w = int.tryParse(_widthCtrl.text.trim()) ?? 64;
    final h = int.tryParse(_heightCtrl.text.trim()) ?? 32;
    final c = int.tryParse(_countCtrl.text.trim()) ?? 2;
    try {
      await widget.jws.saveHardwarePanel(
        buzzer: _buzzer,
        pcbConfig: _pcbType,
        useDefaultPcb: _useDefaultPcb,
        width: w.clamp(8, 255),
        height: h.clamp(8, 255),
        count: c.clamp(1, 16),
        scan: _panelScan,
        driver: _panelDriver,
        pins: _pcbType == 5 ? _customPins : null,
      );
      if (mounted) {
        showAppSnackBar(
          context,
          'Konfigurasi panel & pinout disimpan, ESP32 restart...',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal simpan hardware: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.auth.canManageSystem) return _pesanTolakAksesSistem(context);

    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        if (!identical(_lastSynced, widget.jws.settings) && widget.jws.isDataLoaded) {
          _isiDariPengaturan(widget.jws.settings);
        }
        final warning = context.statusColors.warning;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: warning.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.engineering_rounded, color: warning),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Bagian khusus teknisi/perakit: salah memilih PCB atau dimensi panel dapat membuat layar LED tidak menyala normal.',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SectionCard(
                    title: 'Konfigurasi Hardware & Panel LED',
                    subtitle: 'Pilih tipe PCB, dimensi panel HUB75, scan mode, dan driver IC',
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Buzzer Notifikasi'),
                          value: _buzzer,
                          onChanged: (v) => setState(() => _buzzer = v),
                        ),
                        DropdownButtonFormField<int>(
                          initialValue: _pcbType,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Tipe PCB & Pinout GPIO'),
                          items: const [
                            DropdownMenuItem(value: 1, child: Text('PCB Tipe A (Microten)')),
                            DropdownMenuItem(
                              value: 2,
                              child: Text('PCB Tipe B (PCB Hijau - Default)'),
                            ),
                            DropdownMenuItem(value: 3, child: Text('PCB Tipe C')),
                            DropdownMenuItem(value: 4, child: Text('PCB Tipe D')),
                            DropdownMenuItem(value: 5, child: Text('Custom Pinout GPIO')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() {
                                _pcbType = v;
                                if (v <= 4) {
                                  _customPins = JwsPinoutConfig.preset(v);
                                }
                              });
                            }
                          },
                        ),
                        if (_pcbType == 5)
                          PinoutEditorSection(
                            pins: _customPins,
                            onChanged: (next) => setState(() => _customPins = next),
                          ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Jadikan Tipe PCB ini sebagai default fallback'),
                          value: _useDefaultPcb,
                          onChanged: (v) => setState(() => _useDefaultPcb = v ?? false),
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: _preset,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Preset Panel LED'),
                          items: const [
                            DropdownMenuItem(value: 'custom', child: Text('Custom (Manual)')),
                            DropdownMenuItem(
                              value: 'p10_14',
                              child: Text('P10 (32x16) - 1/4 Scan'),
                            ),
                            DropdownMenuItem(
                              value: 'p5_116',
                              child: Text('P5 (64x32) - 1/16 Scan'),
                            ),
                            DropdownMenuItem(
                              value: 'p10_18',
                              child: Text('P10 (32x16) - 1/8 Scan'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) _applyPreset(v);
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _widthCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Lebar (px)'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _heightCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Tinggi (px)'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _countCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Jumlah Panel'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: _panelScan,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: 'Scan Mode'),
                                items: const [
                                  DropdownMenuItem(
                                    value: 0,
                                    child: Text('1/16 Scan', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 1,
                                    child: Text('1/8 Scan', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 2,
                                    child: Text('1/4 Scan', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 3,
                                    child: Text('1/32 Scan', overflow: TextOverflow.ellipsis),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _panelScan = v);
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: _panelDriver,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: 'Driver IC'),
                                items: const [
                                  DropdownMenuItem(
                                    value: 0,
                                    child: Text('SHIFTREG', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 1,
                                    child: Text('FM6126A', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 2,
                                    child: Text('ICN2038S', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 3,
                                    child: Text('MBI5124', overflow: TextOverflow.ellipsis),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _panelDriver = v);
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: (widget.jws.canSync && !widget.jws.isBusy)
                                ? _saveHardware
                                : null,
                            icon: const Icon(Icons.save_rounded),
                            label: const Text('Simpan Panel & Restart'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
