import 'dart:async';

import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../services/jws_protocol.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/prayer_calculator.dart';
import '../widgets/common_widgets.dart';
import '../widgets/display_mode_card.dart';
import '../widgets/jumat_schedule_card.dart';
import '../widgets/menu_ikon_grid.dart';
import 'tema_warna_page.dart';

/// Halaman Beranda ringkas: status koneksi, jam sholat berikutnya, kontrol cepat & hub ikon.
class DashboardPage extends StatefulWidget {
  final JwsController jws;
  final void Function(int tabIndex) onNavigate;
  final VoidCallback? onEditJumatSchedule;

  const DashboardPage({
    super.key,
    required this.jws,
    required this.onNavigate,
    this.onEditJumatSchedule,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late final TextEditingController _licenseCtrl;
  double? _pendingBrightness;

  @override
  void initState() {
    super.initState();
    _licenseCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _licenseCtrl.dispose();
    super.dispose();
  }

  Future<void> _quickSync() async {
    try {
      await widget.jws.quickSync(includeGps: true);
      if (mounted) {
        showAppSnackBar(context, 'Lokasi, RTC, dan pengaturan tersinkron', isSuccess: true);
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Sinkronisasi gagal: $e', isError: true);
      }
    }
  }

  Future<void> _togglePower() async {
    try {
      await widget.jws.togglePower();
      if (mounted) {
        showAppSnackBar(context, 'Perintah daya panel dikirim (ZPO)', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal: $e', isError: true);
    }
  }

  Future<void> _reboot() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reboot Controller?'),
        content: const Text('Perangkat ESP32 akan restart selama beberapa detik.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reboot')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.jws.rebootDevice();
      if (mounted) showAppSnackBar(context, 'Perintah reboot dikirim', isSuccess: true);
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal reboot: $e', isError: true);
    }
  }

  String _ringkasanModeTampilan(JwsSettings s) {
    final opt = JwsDisplayModeOption.presets[s.displayMode.clamp(0, 9)];
    final malam = s.nightModeEnabled
        ? ' • Malam ${s.nightStartHour.toString().padLeft(2, '0')}:${s.nightStartMinute.toString().padLeft(2, '0')}-${s.nightEndHour.toString().padLeft(2, '0')}:${s.nightEndMinute.toString().padLeft(2, '0')}'
        : '';
    return 'Aktif: Mode ${opt.id} (${opt.label})$malam';
  }

  String _ringkasanTemaWarna(TemaWarnaPanel tema) {
    final jmlAuto = TemaWarnaPanel.presets.where((p) => tema.element(p.key).mode == 2).length;
    final jmlStatik = TemaWarnaPanel.presets.where((p) => tema.element(p.key).mode == 1).length;
    if (jmlAuto == 0 && jmlStatik == 0) {
      return 'Atur warna statik atau Auto RGB semua tulisan & ikon bitmap';
    }
    return 'Aktif: $jmlAuto Auto RGB • $jmlStatik Statik (teks & ikon bitmap)';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final s = widget.jws.settings;
        final status = context.statusColors;
        final brightnessVal = _pendingBrightness ?? (s.brightness / 255.0 * 100.0);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConnectionStatusBanner(
                    jws: widget.jws,
                    onOpenWifi: () => widget.onNavigate(1),
                    onSync: _quickSync,
                  ),
                  if (widget.jws.isConnected && !widget.jws.deviceInfo.isLicensed) ...[
                    const SizedBox(height: 14),
                    SectionCard(
                      title: 'Aktivasi Lisensi Diperlukan',
                      subtitle:
                          'Device_ID: ${widget.jws.deviceInfo.deviceId.isNotEmpty ? widget.jws.deviceInfo.deviceId : "-"}',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _licenseCtrl,
                            textCapitalization: TextCapitalization.none,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: const InputDecoration(
                              labelText: 'Kode Aktivasi Resmi (JWS1.P / JWS1.S)',
                              hintText: 'JWS1.P....',
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: widget.jws.isBusy
                                ? null
                                : () async {
                                    try {
                                      await widget.jws.activateDeviceLicense(
                                        JwsProtocol.normalizeLicenseCode(_licenseCtrl.text),
                                      );
                                      if (context.mounted) {
                                        _licenseCtrl.clear();
                                        showAppSnackBar(
                                          context,
                                          'Lisensi aktif! JWS terbuka penuh.',
                                          isSuccess: true,
                                        );
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        showAppSnackBar(
                                          context,
                                          'Aktivasi gagal: $e',
                                          isError: true,
                                        );
                                      }
                                    }
                                  },
                            icon: const Icon(Icons.verified_user_rounded),
                            label: const Text('Aktifkan Perangkat Sekarang'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _LiveClockCard(jws: widget.jws),
                  const SizedBox(height: 14),
                  SectionCard(
                    title: 'Kontrol Cepat Panel',
                    subtitle: 'Kontrol langsung daya, kecerahan, dan perangkat ESP32',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              const Text('Kecerahan LED'),
                              Text(
                                (widget.jws.deviceInfo.nightModeActive || s.displayMode == 4)
                                    ? 'Mode Malam: Auto 2% (tersimpan ${brightnessVal.round()}%)'
                                    : '${brightnessVal.round()}% (${(brightnessVal * 2.55).round()})',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                        Slider(
                          value: brightnessVal.clamp(0, 100),
                          min: 0,
                          max: 100,
                          divisions: 100,
                          onChanged: (v) => setState(() => _pendingBrightness = v),
                          onChangeEnd: (v) async {
                            final raw255 = (v / 100.0 * 255.0).round().clamp(0, 255);
                            setState(() => _pendingBrightness = null);
                            try {
                              await widget.jws.setBrightness(raw255);
                              if (context.mounted) {
                                showAppSnackBar(
                                  context,
                                  'Kecerahan diatur ke ${v.round()}%',
                                  isSuccess: true,
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                showAppSnackBar(
                                  context,
                                  'Gagal atur kecerahan: $e',
                                  isError: true,
                                );
                              }
                            }
                          },
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: widget.jws.canSync ? _togglePower : null,
                              icon: const Icon(Icons.power_settings_new_rounded),
                              label: const Text('Daya Panel'),
                            ),
                            OutlinedButton.icon(
                              onPressed: widget.jws.canSync
                                  ? () async {
                                      try {
                                        await widget.jws.beepTest(2);
                                      } catch (e) {
                                        if (context.mounted) {
                                          showAppSnackBar(context, 'Gagal: $e', isError: true);
                                        }
                                      }
                                    }
                                  : null,
                              icon: const Icon(Icons.notifications_active_outlined),
                              label: const Text('Tes Beep'),
                            ),
                            OutlinedButton.icon(
                              onPressed: widget.jws.canSync ? _reboot : null,
                              icon: Icon(Icons.restart_alt_rounded, color: status.danger),
                              label: Text('Reboot', style: TextStyle(color: status.danger)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  UpcomingJumatBanner(
                    jws: widget.jws,
                    now: DateTime.now(),
                    onEditSchedule: widget.onEditJumatSchedule ?? () => widget.onNavigate(4),
                  ),
                  const SizedBox(height: 14),
                  KartuPintasanSubHalaman(
                    ikon: Icons.display_settings_rounded,
                    judul: 'Mode Tampilan & Mode Malam',
                    keterangan: _ringkasanModeTampilan(s),
                    warnaAksen: AppTheme.primaryAmberDark,
                    akhiran: StatusPill(
                      label: 'Mode ${s.displayMode}',
                      color: AppTheme.primaryAmberDark,
                    ),
                    onTap: () => bukaSubHalaman(
                      context,
                      judul: 'Mode Tampilan & Mode Malam',
                      builder: (_) => ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          wadahKontenResponsif(
                            child: DisplayModeSelectorCard(jws: widget.jws),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  KartuPintasanSubHalaman(
                    ikon: Icons.color_lens_rounded,
                    judul: 'Warna Jam, Teks & Ikon Bitmap',
                    keterangan: _ringkasanTemaWarna(s.temaWarna),
                    warnaAksen: status.info,
                    akhiran: StatusPill(
                      label: s.temaWarna.hasAutoRgb
                          ? 'Auto RGB'
                          : (s.temaWarna.hasCustomColor ? 'Kustom' : 'Bawaan'),
                      color: s.temaWarna.hasCustomColor ? status.info : AppTheme.primaryAmberDark,
                    ),
                    onTap: () => bukaSubHalaman(
                      context,
                      judul: 'Tema Warna & Ikon Bitmap',
                      builder: (_) => SubHalamanTemaWarna(jws: widget.jws),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Menu Pengaturan Utama',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  MenuIkonGrid(
                    items: [
                      MenuIkonItem(
                        ikon: Icons.schedule_rounded,
                        judul: 'Jadwal Shalat',
                        subjudul: 'Waktu sholat, GPS, Kiblat & koreksi',
                        warnaAksen: status.success,
                        onTap: () => widget.onNavigate(2),
                      ),
                      MenuIkonItem(
                        ikon: Icons.campaign_rounded,
                        judul: 'Pesan Berjalan',
                        subjudul: 'Nama masjid, running text & warna',
                        warnaAksen: AppTheme.primaryAmberDark,
                        onTap: () => widget.onNavigate(4),
                      ),
                      MenuIkonItem(
                        ikon: Icons.music_note_rounded,
                        judul: 'Audio & MP3',
                        subjudul: 'Murotal, Qori Jum\'at, Imsak & Relay',
                        warnaAksen: status.info,
                        onTap: () => widget.onNavigate(5),
                      ),
                      MenuIkonItem(
                        ikon: Icons.wifi_rounded,
                        judul: 'Koneksi WiFi',
                        subjudul: 'Sambungkan ponsel ke WiFi panel JWS',
                        warnaAksen: status.textMuted,
                        onTap: () => widget.onNavigate(1),
                      ),
                    ],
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

/// Kartu jam & countdown sholat terisolasi agar timer 1 detik tidak me-rebuild seluruh Dashboard.
class _LiveClockCard extends StatefulWidget {
  final JwsController jws;

  const _LiveClockCard({required this.jws});

  @override
  State<_LiveClockCard> createState() => _LiveClockCardState();
}

class _LiveClockCardState extends State<_LiveClockCard> {
  late Timer _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.jws.settings;
    final nextPrayer = PrayerCalculator.getNextPrayer(
      now: _now,
      latitude: s.latitude,
      longitude: s.longitude,
      altitude: s.altitude,
      timezone: s.timezone,
      ihyati: s.ihyati,
      kSubuh: s.kSubuh,
      kDzuhur: s.kDzuhur,
      kAshar: s.kAshar,
      kMaghrib: s.kMaghrib,
      kIsya: s.kIsya,
    );
    final hijri = PrayerCalculator.gregorianToHijri(_now, koreksi: s.koreksiHijriah);
    final clockStr =
        '${_now.hour.toString().padLeft(2, '0')}:'
        '${_now.minute.toString().padLeft(2, '0')}:'
        '${_now.second.toString().padLeft(2, '0')}';

    return Card(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            colors: [
              AppTheme.primaryAmber.withValues(alpha: 0.2),
              AppTheme.primaryAmber.withValues(alpha: 0.04),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    clockStr,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                  StatusPill(
                    label: 'UTC+${s.timezone.toStringAsFixed(s.timezone % 1 == 0 ? 0 : 1)}',
                    color: AppTheme.primaryAmberDark,
                    icon: Icons.public_rounded,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              PrayerCalculator.formatIndonesianDate(_now),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            Text(
              widget.jws.deviceInfo.hijriStr.isNotEmpty
                  ? '${widget.jws.deviceInfo.hijriStr} • ${widget.jws.deviceInfo.jawaStr}'
                  : '${hijri.formatted} • ${hijri.pasaran}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.statusColors.textMuted,
                  ),
            ),
            const Divider(height: 22),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SHOLAT BERIKUTNYA',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              letterSpacing: 0.8,
                              color: context.statusColors.textMuted,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${nextPrayer.name} • ${nextPrayer.formattedTime}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ],
                  ),
                ),
                Text(
                  nextPrayer.formattedCountdown,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryAmberDark,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
