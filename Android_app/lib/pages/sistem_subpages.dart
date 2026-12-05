import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../services/jws_protocol.dart';
import '../state/auth_controller.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';
import '../widgets/panel_config_section.dart';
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
    widget.jws.addListener(_onJwsChanged);
    _masjidCtrl = TextEditingController();
    _cloudUrlCtrl = TextEditingController(text: widget.jws.portalUrl);
    _isiDariPengaturan(widget.jws.settings);
  }

  void _onJwsChanged() {
    if (!mounted) return;
    if (!identical(_lastSynced, widget.jws.settings)) {
      _isiDariPengaturan(widget.jws.settings);
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant SubHalamanIdentitasCloud oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onJwsChanged);
      widget.jws.addListener(_onJwsChanged);
      _isiDariPengaturan(widget.jws.settings);
    }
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
    widget.jws.removeListener(_onJwsChanged);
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
                          onChanged: (_) => setState(() {}),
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
    widget.jws.addListener(_onWifiJwsChanged);
    _apSsidCtrl = TextEditingController();
    _apPwCtrl = TextEditingController();
    _staSsidCtrl = TextEditingController();
    _staPwCtrl = TextEditingController();
    _isiDariPengaturan(widget.jws.settings);
  }

  void _onWifiJwsChanged() {
    if (!mounted) return;
    if (!identical(_lastSynced, widget.jws.settings)) {
      _isiDariPengaturan(widget.jws.settings);
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant SubHalamanWifiHotspotRouter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onWifiJwsChanged);
      widget.jws.addListener(_onWifiJwsChanged);
      _isiDariPengaturan(widget.jws.settings);
    }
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
    widget.jws.removeListener(_onWifiJwsChanged);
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
      final res = await widget.jws.saveWifiConfiguration(
        apSsid: apSsid,
        apPassword: apPw,
        hideSsid: _hideSsid,
        staSsid: staSsid.isNotEmpty ? staSsid : null,
        staPassword: _staPwCtrl.text,
        restartNow: restartNow,
        apSsidAuto: !_apCustomManual,
        apPwAuto: !_apPwCustomManual,
      );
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
                        key: ValueKey('esp_sta_${_staSsidCtrl.text}_${_espNetworks.length}'),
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
                      onChanged: (_) => setState(() {}),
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
  bool _buzzer = true;
  int _pcbType = 2;
  JwsPinoutConfig _customPins = const JwsPinoutConfig();
  bool _useDefaultPcb = false;
  int _panelWidth = 64;
  int _panelHeight = 32;
  int _panelCols = 2;
  int _panelRows = 1;
  int _panelScan = 0;
  int _panelDriver = 0;
  int _panelChain = 0;
  JwsSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _isiDariPengaturan(widget.jws.settings);
  }

  void _isiDariPengaturan(JwsSettings s) {
    _lastSynced = s;
    _buzzer = s.buzzer;
    _pcbType = s.pcbConfig;
    _customPins = s.pins;
    _panelWidth = s.panelWidth;
    _panelHeight = s.panelHeight;
    _panelCols = s.panelCols;
    _panelRows = s.panelRows;
    _panelScan = s.panelScan;
    _panelDriver = s.panelDriver;
    _panelChain = s.panelChain;
  }

  bool _adaPerubahanHardwareKritis(JwsDeviceInfo info) =>
      _pcbType != info.pcbConfig ||
      (_pcbType == 5 &&
          _customPins.toJson().toString() !=
              widget.jws.settings.pins.toJson().toString()) ||
      _panelWidth != info.panelWidth ||
      _panelHeight != info.panelHeight ||
      _panelCols != info.panelCols ||
      _panelRows != info.panelRows ||
      _panelScan != info.panelScan ||
      _panelDriver != info.panelDriver ||
      _panelChain != info.panelChain;

  Future<bool> _konfirmasiGantiPanel() async {
    final info = widget.jws.deviceInfo;
    if (!info.isLicensed || !_adaPerubahanHardwareKritis(info)) {
      return true;
    }
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Peringatan Cabut Lisensi'),
        content: Text(
          'Mengganti tipe PCB (${info.pcbConfig} → $_pcbType) atau konfigurasi panel '
          '(${info.panelWidth}×${info.panelHeight} ${info.panelCols}×${info.panelRows} → '
          '$_panelWidth×$_panelHeight $_panelCols×$_panelRows) akan OTOMATIS mencabut lisensi aktif saat ini '
          'dan menaikkan sesi ke #${info.licEpoch + 1}.\n\n'
          'Kode aktivasi lama tidak akan pernah bisa dipakai lagi meskipun kembali ke konfigurasi semula.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Tetap Ubah & Cabut Lisensi'),
          ),
        ],
      ),
    );
    return res == true;
  }

  Future<void> _saveHardware() async {
    final prevInfo = widget.jws.deviceInfo;
    final kritisDiubah = _adaPerubahanHardwareKritis(prevInfo);
    final okLanjut = await _konfirmasiGantiPanel();
    if (!okLanjut || !mounted) return;
    try {
      await widget.jws.saveHardwarePanel(
        buzzer: _buzzer,
        pcbConfig: _pcbType,
        useDefaultPcb: _useDefaultPcb,
        width: _panelWidth.clamp(8, 255),
        height: _panelHeight.clamp(8, 255),
        cols: _panelCols.clamp(1, 6),
        rows: _panelRows.clamp(1, 6),
        count: (_panelCols * _panelRows).clamp(1, 36),
        scan: _panelScan,
        driver: _panelDriver,
        chain: _panelChain,
        pins: _pcbType == 5 ? _customPins : null,
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        kritisDiubah
            ? 'Hardware/panel disimpan & ESP32 restart terkunci (TES PANEL). Sambung ulang WiFi lalu aktivasi lisensi baru.'
            : 'Pengaturan disimpan & ESP32 sedang restart. Sambung ulang WiFi lalu ketuk Cek & Sinkronkan.',
        isSuccess: true,
      );
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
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
        if (!identical(_lastSynced, widget.jws.settings)) {
          _isiDariPengaturan(widget.jws.settings);
        }
        final status = context.statusColors;
        final info = widget.jws.deviceInfo;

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
                      color: (info.isLicensed ? status.danger : status.warning)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (info.isLicensed ? status.danger : status.warning)
                            .withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          info.isLicensed
                              ? Icons.warning_amber_rounded
                              : Icons.engineering_rounded,
                          color: info.isLicensed ? status.danger : status.warning,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            info.isLicensed
                                ? 'PERINGATAN LISENSI: Mengganti tipe PCB atau ukuran/jumlah/scan panel akan otomatis mencabut lisensi aktif (Sesi #${info.licEpoch}). Lisensi lama tidak berlaku lagi walau kembali ke setelan semula.'
                                : 'Bagian teknisi/perakit: atur modul panel & jumlah kolom×baris (1×1 s.d. 6×6) lalu simpan agar LED menampilkan batas TES PANEL.',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SectionCard(
                    title: 'Konfigurasi Hardware & Panel LED',
                    subtitle: 'Pilih tipe PCB, modul HUB75, grid 1×1..6×6, scan mode, dan driver IC',
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Buzzer Notifikasi'),
                          value: _buzzer,
                          onChanged: (v) => setState(() => _buzzer = v),
                        ),
                        DropdownButtonFormField<int>(
                          key: ValueKey('hw_pcb_$_pcbType'),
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
                        const SizedBox(height: 6),
                        PanelConfigSection(
                          panelWidth: _panelWidth,
                          panelHeight: _panelHeight,
                          panelCols: _panelCols,
                          panelRows: _panelRows,
                          panelScan: _panelScan,
                          panelDriver: _panelDriver,
                          panelChain: _panelChain,
                          onChanged: ({width, height, cols, rows, scan, driver, chain}) {
                            setState(() {
                              if (width != null) _panelWidth = width;
                              if (height != null) _panelHeight = height;
                              if (cols != null) _panelCols = cols;
                              if (rows != null) _panelRows = rows;
                              if (scan != null) _panelScan = scan;
                              if (driver != null) _panelDriver = driver;
                              if (chain != null) _panelChain = chain;
                            });
                          },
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
