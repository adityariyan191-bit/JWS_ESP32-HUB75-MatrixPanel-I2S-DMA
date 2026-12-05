import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/prayer_calculator.dart';
import 'common_widgets.dart';

/// Kartu pemilih & pratinjau Multi-Mode Tampilan Panel LED HUB75 (0..9) + Mode Otomatis.
class DisplayModeSelectorCard extends StatefulWidget {
  final JwsController jws;

  const DisplayModeSelectorCard({super.key, required this.jws});

  @override
  State<DisplayModeSelectorCard> createState() => _DisplayModeSelectorCardState();
}

enum _SatuanJeda {
  detik('Detik', 1),
  menit('Menit', 60),
  jam('Jam', 3600);

  final String label;
  final int pengaliDetik;
  const _SatuanJeda(this.label, this.pengaliDetik);
}

class _DisplayModeSelectorCardState extends State<DisplayModeSelectorCard> {
  int _lastManualMode = 0;
  int _lastSyncedAutoSec = 15;
  _SatuanJeda _satuanJeda = _SatuanJeda.detik;
  bool? _overrideStrip16;
  final TextEditingController _jedaController = TextEditingController(text: '15');

  @override
  void initState() {
    super.initState();
    final cur = widget.jws.settings.displayMode.clamp(0, 11);
    if (cur != 5) _lastManualMode = cur;
    _sinkronInputJeda(widget.jws.settings.autoModeCycleSeconds);
  }

  @override
  void didUpdateWidget(covariant DisplayModeSelectorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final cur = widget.jws.settings.displayMode.clamp(0, 11);
    if (cur != 5) _lastManualMode = cur;
    final autoSec = widget.jws.settings.autoModeCycleSeconds;
    if (autoSec != _lastSyncedAutoSec) {
      _sinkronInputJeda(autoSec);
    }
  }

  @override
  void dispose() {
    _jedaController.dispose();
    super.dispose();
  }

  void _sinkronInputJeda(int totalDetik) {
    final sec = totalDetik.clamp(3, 86400);
    _lastSyncedAutoSec = sec;
    if (sec >= 3600 && sec % 3600 == 0) {
      _satuanJeda = _SatuanJeda.jam;
      _jedaController.text = '${sec ~/ 3600}';
    } else if (sec >= 60 && sec % 60 == 0) {
      _satuanJeda = _SatuanJeda.menit;
      _jedaController.text = '${sec ~/ 60}';
    } else {
      _satuanJeda = _SatuanJeda.detik;
      _jedaController.text = '$sec';
    }
  }

  static String _formatJedaAuto(int totalDetik) {
    final sec = totalDetik.clamp(3, 86400);
    final j = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final d = sec % 60;
    final bagian = <String>[
      if (j > 0) '$j jam',
      if (m > 0) '$m menit',
      if (d > 0 || (j == 0 && m == 0)) '$d detik',
    ];
    return bagian.join(' ');
  }

  Future<void> _simpanJedaAuto(BuildContext context, int totalDetik) async {
    final clamped = totalDetik.clamp(3, 86400);
    setState(() => _sinkronInputJeda(clamped));
    try {
      await widget.jws.setAutoModeCycleSeconds(clamped);
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Jeda Mode Otomatis diatur ke ${_formatJedaAuto(clamped)}',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Jeda disimpan lokal; gagal kirim ke panel: $e',
          isError: true,
        );
      }
    }
  }

  void _terapkanInputJeda(BuildContext context) {
    final angka = int.tryParse(_jedaController.text.trim());
    if (angka == null || angka <= 0) {
      showAppSnackBar(context, 'Masukkan angka durasi yang valid', isError: true);
      return;
    }
    final total = angka * _satuanJeda.pengaliDetik;
    if (total < 3 || total > 86400) {
      showAppSnackBar(
        context,
        'Batas jeda Mode Otomatis antara 3 detik hingga 24 jam',
        isError: true,
      );
      return;
    }
    _simpanJedaAuto(context, total);
  }

  Future<void> _pilihMode(BuildContext context, int modeId, String label) async {
    try {
      await widget.jws.setDisplayMode(modeId);
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Mode tampilan diubah ke "$label"',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Mode disimpan lokal; gagal kirim ke panel: $e',
          isError: true,
        );
      }
    }
  }

  static String _formatJamMalam(int hour, int minute) =>
      '${hour.clamp(0, 23).toString().padLeft(2, '0')}:${minute.clamp(0, 59).toString().padLeft(2, '0')}';

  Future<void> _simpanJadwalMalam(
    BuildContext context, {
    required bool enabled,
    required int sh,
    required int sm,
    required int eh,
    required int em,
  }) async {
    try {
      await widget.jws.saveNightSchedule(
        enabled: enabled,
        startHour: sh,
        startMinute: sm,
        endHour: eh,
        endMinute: em,
      );
      if (context.mounted) {
        showAppSnackBar(
          context,
          enabled
              ? 'Jadwal Mode Malam aktif (${_formatJamMalam(sh, sm)} - ${_formatJamMalam(eh, em)})'
              : 'Jadwal Mode Malam dimatikan',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Jadwal Mode Malam disimpan lokal; gagal kirim: $e',
          isError: true,
        );
      }
    }
  }

  Future<void> _aturJamMalam(BuildContext context, {required bool isStart}) async {
    final s = widget.jws.settings;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: isStart ? s.nightStartHour : s.nightEndHour,
        minute: isStart ? s.nightStartMinute : s.nightEndMinute,
      ),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null || !context.mounted) return;
    await _simpanJadwalMalam(
      context,
      enabled: true,
      sh: isStart ? picked.hour : s.nightStartHour,
      sm: isStart ? picked.minute : s.nightStartMinute,
      eh: isStart ? s.nightEndHour : picked.hour,
      em: isStart ? s.nightEndMinute : picked.minute,
    );
  }

  @override
  Widget build(BuildContext context) {
    final jws = widget.jws;
    final activeId = jws.settings.displayMode.clamp(0, 11);
    final isAuto = activeId == 5;
    final activeOpt = JwsDisplayModeOption.presets.where((o) => o.id == activeId).firstOrNull ??
        JwsDisplayModeOption.presets.first;
    final manualPresets = JwsDisplayModeOption.presets.where((o) => o.id != 5);
    final masjidName = jws.settings.messages['n_masjid']?.trim().isNotEmpty == true
        ? jws.settings.messages['n_masjid']!.trim()
        : 'MASJID AL-JANNAH';
    final panelStripOtomatis = jws.settings.totalHeightPx <= 20;
    final pratinjauStrip16 = _overrideStrip16 ?? panelStripOtomatis;

    return SectionCard(
      title: 'Mode Tampilan Panel LED',
      subtitle: 'Ganti tata letak panel LED secara instan tanpa restart',
      trailing: StatusPill(
        label: activeOpt.label,
        color: AppTheme.primaryAmberDark,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                'Panel ${jws.settings.totalWidthPx}×${jws.settings.totalHeightPx} px',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: context.statusColors.textMuted,
                ),
              ),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  pratinjauStrip16 ? Icons.view_stream_rounded : Icons.view_compact_rounded,
                  size: 16,
                ),
                label: Text(
                  pratinjauStrip16
                      ? 'Pratinjau: Strip 16px (H≤20)'
                      : 'Pratinjau: Panel Penuh (H≥32)',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
                onPressed: () => setState(() => _overrideStrip16 = !pratinjauStrip16),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _LedModePreview(
            mode: activeId,
            masjidName: masjidName,
            settings: jws.settings,
            pratinjauStrip16: pratinjauStrip16,
          ),
          const SizedBox(height: 8),
          Text(
            activeOpt.description,
            style: TextStyle(fontSize: 12.5, color: context.statusColors.textMuted),
          ),
          const SizedBox(height: 4),
          Text(
            pratinjauStrip16
                ? 'Panel Strip H≤20px aktif: Mode 0/1/3/6/9 memakai jam rapat 16px di kiri; Mode 2/4/8 memakai jam 6x16 + menit/detik bertumpuk (tanpa kaligrafi sisi).'
                : 'Kaligrafi Allah & Muhammad tampil pada Mode 0, 1, 3 (otomatis berubah ke tata letak Strip 16px saat panel H≤20px seperti 1 baris P10/P8).',
            style: TextStyle(fontSize: 11.5, color: context.statusColors.textMuted),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            value: isAuto,
            title: const Text(
              'Mode Tampilan Otomatis (Putar Mode 0 - Akhir)',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            subtitle: Text(
              isAuto
                  ? 'Aktif: memutar semua mode 0..11 bergantian setiap ${_formatJedaAuto(jws.settings.autoModeCycleSeconds)}; pemilihan mode manual dimatikan.'
                  : 'Centang untuk menggilir seluruh mode 0..11 otomatis (jeda saat ini: ${_formatJedaAuto(jws.settings.autoModeCycleSeconds)}).',
              style: TextStyle(fontSize: 11.5, color: context.statusColors.textMuted),
            ),
            onChanged: jws.isBusy
                ? null
                : (checked) {
                    if (checked == true) {
                      _pilihMode(context, 5, 'Otomatis');
                    } else {
                      final manualId = _lastManualMode == 5 ? 0 : _lastManualMode;
                      final manualOpt = JwsDisplayModeOption.presets[manualId];
                      _pilihMode(context, manualOpt.id, manualOpt.label);
                    }
                  },
          ),
          if (isAuto) ...[
            Container(
              margin: const EdgeInsets.only(top: 4, bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.statusColors.info.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Jeda Perpindahan Antar Mode',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                        ),
                      ),
                      Text(
                        _formatJedaAuto(jws.settings.autoModeCycleSeconds),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryAmberDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: const [
                      (5, '5 dtk'),
                      (15, '15 dtk'),
                      (30, '30 dtk'),
                      (60, '1 mnt'),
                      (300, '5 mnt'),
                      (900, '15 mnt'),
                      (3600, '1 jam'),
                    ].map((preset) {
                      final active = jws.settings.autoModeCycleSeconds == preset.$1;
                      return ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(preset.$2, style: const TextStyle(fontSize: 11.5)),
                        backgroundColor: active
                            ? AppTheme.primaryAmber.withValues(alpha: 0.22)
                            : null,
                        side: BorderSide(
                          color: active
                              ? AppTheme.primaryAmberDark
                              : Theme.of(context).colorScheme.outlineVariant,
                        ),
                        onPressed: jws.isBusy
                            ? null
                            : () => _simpanJedaAuto(context, preset.$1),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 82,
                        child: TextField(
                          key: const ValueKey('auto_cycle_value_field'),
                          controller: _jedaController,
                          enabled: !jws.isBusy,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(
                            labelText: 'Durasi',
                            isDense: true,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 112,
                        child: DropdownButtonFormField<_SatuanJeda>(
                          key: ValueKey('auto_cycle_unit_${_satuanJeda.name}'),
                          initialValue: _satuanJeda,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Satuan',
                            isDense: true,
                          ),
                          items: _SatuanJeda.values
                              .map(
                                (u) => DropdownMenuItem(
                                  value: u,
                                  child: Text(u.label, overflow: TextOverflow.ellipsis),
                                ),
                              )
                              .toList(),
                          onChanged: jws.isBusy
                              ? null
                              : (val) {
                                  if (val != null) setState(() => _satuanJeda = val);
                                },
                        ),
                      ),
                      FilledButton.icon(
                        key: const ValueKey('auto_cycle_save_btn'),
                        onPressed: jws.isBusy ? null : () => _terapkanInputJeda(context),
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text('Simpan'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: manualPresets.map((opt) {
              final selected = !isAuto && opt.id == activeId;
              return ChoiceChip(
                selected: selected,
                label: Text('${opt.id}. ${opt.label}'),
                avatar: Icon(
                  _ikonUntukMode(opt.id),
                  size: 16,
                  color: isAuto
                      ? context.statusColors.textMuted
                      : (selected ? AppTheme.primaryAmberDark : null),
                ),
                // Saat Mode Otomatis dicentang, seluruh pilihan mode manual dimatikan (disabled)
                onSelected: (jws.isBusy || isAuto)
                    ? null
                    : (_) {
                        if (!selected) {
                          _lastManualMode = opt.id;
                          _pilihMode(context, opt.id, opt.label);
                        }
                      },
              );
            }).toList(),
          ),
          const Divider(height: 22),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Jadwal Mode Malam Otomatis',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (jws.deviceInfo.nightModeActive)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: context.statusColors.info.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'AKTIF (Mode 4)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: context.statusColors.info,
                      ),
                    ),
                  ),
              ],
            ),
            subtitle: const Text(
              'Otomatis beralih ke Mode 4 Minimalis Malam sesuai jam, lalu kembali ke mode awal saat pagi',
            ),
            value: jws.settings.nightModeEnabled,
            onChanged: jws.isBusy
                ? null
                : (val) => _simpanJadwalMalam(
                      context,
                      enabled: val,
                      sh: jws.settings.nightStartHour,
                      sm: jws.settings.nightStartMinute,
                      eh: jws.settings.nightEndHour,
                      em: jws.settings.nightEndMinute,
                    ),
          ),
          if (jws.settings.nightModeEnabled) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: jws.isBusy ? null : () => _aturJamMalam(context, isStart: true),
                  icon: const Icon(Icons.bedtime_outlined, size: 18),
                  label: Text(
                    'Mulai: ${_formatJamMalam(jws.settings.nightStartHour, jws.settings.nightStartMinute)}',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: jws.isBusy ? null : () => _aturJamMalam(context, isStart: false),
                  icon: const Icon(Icons.wb_sunny_outlined, size: 18),
                  label: Text(
                    'Selesai: ${_formatJamMalam(jws.settings.nightEndHour, jws.settings.nightEndMinute)}',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static IconData _ikonUntukMode(int id) {
    return switch (id) {
      1 => Icons.timer_rounded,
      2 => Icons.view_column_rounded,
      3 => Icons.mosque_rounded,
      4 => Icons.nightlight_round,
      5 => Icons.autorenew_rounded,
      6 => Icons.access_time_filled_rounded,
      7 => Icons.subtitles_rounded,
      8 => Icons.calendar_month_rounded,
      9 => Icons.account_balance_wallet_rounded,
      10 => Icons.schedule_rounded,
      11 => Icons.av_timer_rounded,
      _ => Icons.view_quilt_rounded,
    };
  }
}

class _LedModePreview extends StatefulWidget {
  final int mode;
  final String masjidName;
  final JwsSettings settings;
  final bool pratinjauStrip16;

  const _LedModePreview({
    required this.mode,
    required this.masjidName,
    required this.settings,
    this.pratinjauStrip16 = false,
  });

  @override
  State<_LedModePreview> createState() => _LedModePreviewState();
}

class _LedModePreviewState extends State<_LedModePreview> {
  static const List<int> _siklusAuto = [0, 1, 2, 3, 4, 6, 7, 8, 9, 10, 11];
  late Timer _animTimer;
  int _tick = 0;
  int _autoIdx = 0;

  @override
  void initState() {
    super.initState();
    _animTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) return;
      setState(() {
        _tick++;
        if (widget.mode == 5 && _tick % 2 == 0) {
          _autoIdx = (_autoIdx + 1) % _siklusAuto.length;
        }
      });
    });
  }

  @override
  void dispose() {
    _animTimer.cancel();
    super.dispose();
  }

  Widget _badgeSisi(bool kiri, int effective) {
    final teks = kiri ? 'محمد' : 'الله';
    final warna = effective == 1
        ? const Color(0xFFFACC15)
        : (effective == 3
            ? Colors.white
            : (effective == 4 ? const Color(0xFF16A34A) : const Color(0xFF4ADE80)));
    final borderClr = effective == 1
        ? const Color(0xFFFACC15)
        : (effective == 3 ? const Color(0xFF22D3EE) : Colors.transparent);
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: effective == 3 ? const Color(0xFF0A1D37) : Colors.transparent,
        borderRadius: BorderRadius.circular(effective == 3 ? 5 : 4),
        border: Border.all(
          color: borderClr,
          width: borderClr == Colors.transparent ? 0 : 1.2,
        ),
      ),
      child: Text(
        teks,
        style: TextStyle(color: warna, fontSize: 9.5, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _kolomJadwal(String label, String jam, {bool sorot = false}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: sorot ? const Color(0xFFFACC15) : const Color(0xFF4ADE80),
            fontSize: 8.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          jam,
          style: TextStyle(
            color: sorot ? Colors.white : const Color(0xFFE879F9),
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (sorot)
          Container(
            width: 18,
            height: 1.5,
            margin: const EdgeInsets.only(top: 1),
            color: const Color(0xFF4ADE80),
          ),
      ],
    );
  }

  Widget _progressBar({double ratio = 0.62, bool shimmer = false}) {
    final fillColor = shimmer
        ? const Color(0xFF22D3EE)
        : ((_tick % 2 == 0) ? const Color(0xFF22D3EE) : const Color(0xFF4ADE80));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth * ratio.clamp(0.15, 0.95);
          return Stack(
            children: [
              Container(height: 2, width: c.maxWidth, color: const Color(0xFF1E3A8A)),
              Container(height: 2, width: w, color: fillColor),
              Positioned(
                left: (w - 2).clamp(0, c.maxWidth - 2),
                top: 0,
                child: Container(width: 2, height: 2, color: Colors.white),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _kolomStrip16({
    required int effective,
    required String masjidName,
    required JwsSettings settings,
    required bool alt,
    required String colon,
    bool paksaAdaptifStrip = false,
  }) {
    final stripTunggal = !paksaAdaptifStrip && settings.totalHeightPx <= 20 && settings.totalWidthPx < 64;
    if (stripTunggal) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '11${colon}52',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFFFF3333),
              fontSize: 14,
              fontWeight: FontWeight.w900,
              height: 1.0,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '<< ${masjidName.toUpperCase()} >>',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF22D3EE), fontSize: 10),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      );
    }

    final jamTumpuk = (effective == 11) ||
        (effective != 10 && (effective == 2 || effective == 4 || effective == 8));
    final widgetJam = jamTumpuk
        ? Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Text(
                '08',
                style: TextStyle(
                  color: Color(0xFFFF2A2A),
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  height: 0.95,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(width: 2),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${alt ? "◇" : " "}52',
                    style: const TextStyle(
                      color: Color(0xFFFF2A2A),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      height: 1.0,
                    ),
                  ),
                  Text(
                    '${alt ? "◇" : " "}31',
                    style: const TextStyle(
                      color: Color(0xFFFF2A2A),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ],
          )
        : RichText(
            text: TextSpan(
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 21,
                fontWeight: FontWeight.w900,
                height: 0.95,
                letterSpacing: -0.6,
              ),
              children: [
                const TextSpan(text: '11', style: TextStyle(color: Color(0xFFFF2A9D))),
                TextSpan(text: colon, style: const TextStyle(color: Color(0xFF22FF44))),
                const TextSpan(text: '52', style: TextStyle(color: Color(0xFFFF2A9D))),
              ],
            ),
          );

    final barisAtasTeks = effective == 8
        ? '03-12-2026'
        : (jamTumpuk ? 'ASHAR 15:05' : 'MGRIB 18:08');
    final barisAtasWarna = effective == 8
        ? const Color(0xFF22D3EE)
        : (jamTumpuk ? const Color(0xFF4ADE80) : const Color(0xFFFB923C));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        widgetJam,
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                barisAtasTeks,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: barisAtasWarna,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '<< ${masjidName.toUpperCase()} >>',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF22D3EE),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final effective = widget.mode == 5 ? _siklusAuto[_autoIdx] : widget.mode;
    final paksaAdaptifStrip = effective == 10 || effective == 11;
    final strip16Aktif = paksaAdaptifStrip || (widget.pratinjauStrip16 && effective != 7);
    final pakaiSisi = !strip16Aktif && (effective == 0 || effective == 1 || effective == 3);
    final masjidName = widget.masjidName;
    final settings = widget.settings;
    final alt = _tick % 2 == 1;
    final tri = _tick % 3;
    final colon = alt ? ':' : ' ';
    return Container(
      padding: EdgeInsets.all(strip16Aktif ? 8 : 10),
      decoration: BoxDecoration(
        color: const Color(0xFF050912),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (effective == 7 && alt) ? const Color(0xFF22D3EE) : const Color(0xFF334155),
          width: 1.5,
        ),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          color: Colors.white,
          height: 1.2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (pakaiSisi) ...[_badgeSisi(true, effective), const SizedBox(width: 6)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (strip16Aktif) ...[
                        _kolomStrip16(
                          effective: effective,
                          masjidName: masjidName,
                          settings: settings,
                          alt: alt,
                          colon: colon,
                          paksaAdaptifStrip: paksaAdaptifStrip,
                        ),
                      ] else if (effective == 0) ...[
                        Row(
                          children: [
                            Text(
                              '14${colon}59',
                              style: const TextStyle(
                                color: Color(0xFFFF4444),
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Row(
                                  children: [
                                    _kolomJadwal('DZUHUR', '12:09'),
                                    const SizedBox(width: 6),
                                    _kolomJadwal('ASHAR', '15:26', sorot: true),
                                    const SizedBox(width: 6),
                                    _kolomJadwal('MAGRIB', '18:20'),
                                    const SizedBox(width: 6),
                                    _kolomJadwal("ISYA'", '19:32'),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        _progressBar(ratio: 0.72),
                        Text(
                          '<< ${masjidName.toUpperCase()} >>',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFF22D3EE), fontSize: 9.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else if (effective == 1) ...[
                        Row(
                          children: [
                            Text(
                              '15${colon}09',
                              style: const TextStyle(
                                color: Color(0xFFFF4444),
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.center,
                                child: Row(
                                  children: [
                                    const Text(
                                      'SUBUH',
                                      style: TextStyle(
                                        color: Color(0xFF4ADE80),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      alt ? '-01:12:44' : '04:35',
                                      style: TextStyle(
                                        color: alt
                                            ? const Color(0xFFFACC15)
                                            : const Color(0xFFE879F9),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        _progressBar(ratio: 0.58),
                        Text(
                          '<< ${masjidName.toUpperCase()} >>',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFF22D3EE), fontSize: 9.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else if (effective == 2) ...[
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            Text(
                              '06${colon}35${colon}23',
                              style: const TextStyle(
                                color: Color(0xFFFACC15),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              alt ? 'DZUHUR -01:15:30' : 'NEXT DZUHUR 11:51',
                              style: TextStyle(
                                color: alt ? const Color(0xFF22D3EE) : const Color(0xFF4ADE80),
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                        const Divider(color: Color(0xFF1D4ED8), height: 6, thickness: 1),
                        const Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            Text('SUBUH 04:28', style: TextStyle(color: Colors.white, fontSize: 10)),
                            Text(
                              'DZUHUR 11:51',
                              style: TextStyle(
                                color: Color(0xFFFACC15),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text('ASHAR 15:14', style: TextStyle(color: Color(0xFF22D3EE), fontSize: 10)),
                          ],
                        ),
                        _progressBar(ratio: 0.65),
                        Text(
                          '<< ${masjidName.toUpperCase()} >>',
                          style: const TextStyle(color: Color(0xFFFACC15), fontSize: 10),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else if (effective == 3) ...[
                        Builder(
                          builder: (context) {
                            final upcoming = PrayerCalculator.nextJumatInfo(
                              DateTime.now(),
                              koreksi: settings.koreksiHijriah,
                            );
                            final raw = settings.resolveJumatSchedule(upcoming.pasaranIndex);
                            final duty = JumatPasaranDuty.fromRaw(raw);
                            final kName = duty.khatib.isNotEmpty ? duty.khatib : 'USTADZ';
                            final iName = duty.imam.isNotEmpty ? duty.imam : 'USTADZ';
                            final header = tri == 0
                                ? upcoming.titleText.toUpperCase()
                                : (tri == 1
                                    ? upcoming.timingLabel.toUpperCase()
                                    : 'KHUTBAH 11:51');
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  header,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: tri == 0
                                        ? const Color(0xFFFACC15)
                                        : (tri == 2
                                            ? const Color(0xFF4ADE80)
                                            : const Color(0xFF22D3EE)),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                _progressBar(ratio: (_tick % 5 + 1) * 0.18, shimmer: true),
                                RichText(
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  text: TextSpan(
                                    style: const TextStyle(fontFamily: 'monospace', fontSize: 9.5),
                                    children: [
                                      const TextSpan(text: 'Khatib : ', style: TextStyle(color: Color(0xFF4ADE80))),
                                      TextSpan(text: kName, style: const TextStyle(color: Color(0xFFE879F9))),
                                    ],
                                  ),
                                ),
                                RichText(
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  text: TextSpan(
                                    style: const TextStyle(fontFamily: 'monospace', fontSize: 9.5),
                                    children: [
                                      const TextSpan(text: 'Imam : ', style: TextStyle(color: Color(0xFF4ADE80))),
                                      TextSpan(text: iName, style: const TextStyle(color: Color(0xFFE879F9))),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ] else if (effective == 6) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            RichText(
                              text: TextSpan(
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900,
                                  height: 1.0,
                                ),
                                children: [
                                  const TextSpan(text: '15', style: TextStyle(color: Color(0xFFFF3333))),
                                  TextSpan(text: colon, style: const TextStyle(color: Color(0xFFFACC15))),
                                  const TextSpan(text: '13', style: TextStyle(color: Color(0xFFFF3333))),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'ASHAR',
                                          style: TextStyle(
                                            color: Color(0xFF4ADE80),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          alt ? '-00:12:40' : '15:14',
                                          style: TextStyle(
                                            color: alt ? const Color(0xFFFACC15) : Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _progressBar(ratio: 0.78),
                                  Text(
                                    masjidName.toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF22D3EE),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ] else if (effective == 7) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: alt ? const Color(0xFFFACC15) : const Color(0xFF22D3EE),
                              width: 1.5,
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: ShaderMask(
                            shaderCallback: (bounds) => LinearGradient(
                              colors: alt
                                  ? const [
                                      Color(0xFF22D3EE),
                                      Color(0xFFE879F9),
                                      Color(0xFFFF3333),
                                      Color(0xFFFACC15),
                                      Color(0xFF4ADE80),
                                    ]
                                  : const [
                                      Color(0xFFFF3333),
                                      Color(0xFFFACC15),
                                      Color(0xFF4ADE80),
                                      Color(0xFF22D3EE),
                                      Color(0xFFE879F9),
                                    ],
                            ).createShader(bounds),
                            child: Text(
                              '<< ${masjidName.toUpperCase()} — TEKS RGB PENUH >>',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ] else if (effective == 8) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            RichText(
                              text: TextSpan(
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  height: 1.0,
                                ),
                                children: [
                                  const TextSpan(text: '15', style: TextStyle(color: Color(0xFFFF3333))),
                                  TextSpan(text: colon, style: const TextStyle(color: Color(0xFFFACC15))),
                                  const TextSpan(text: '13', style: TextStyle(color: Color(0xFFFF3333))),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    tri == 0
                                        ? 'KAMIS WAGE'
                                        : (tri == 1 ? '03-12-2026' : "JUM'AT KLIWON"),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: tri == 0
                                          ? const Color(0xFFFACC15)
                                          : (tri == 1
                                              ? const Color(0xFF22D3EE)
                                              : const Color(0xFFE879F9)),
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  _progressBar(ratio: 0.64),
                                  Text(
                                    masjidName.toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF22D3EE),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ] else if (effective == 9) ...[
                        Builder(
                          builder: (context) {
                            final kasRaw = settings.messages['teks_kas']?.trim().isNotEmpty == true
                                ? settings.messages['teks_kas']!.trim()
                                : 'Saldo : Rp 12.500.000 | Masuk : Rp 1.250.000';
                            final rows = kasRaw
                                .split(RegExp(r'[|;]'))
                                .map((e) => e.trim())
                                .where((e) => e.isNotEmpty)
                                .take(2)
                                .toList();
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  alt ? 'LAPORAN KEUANGAN' : 'KAS & INFAQ MASJID',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: alt ? const Color(0xFFFACC15) : const Color(0xFF22D3EE),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                _progressBar(ratio: (_tick % 5 + 1) * 0.18, shimmer: true),
                                for (final row in rows) _kasRowText(row),
                              ],
                            );
                          },
                        ),
                      ] else ...[
                        // Pratinjau Mode 4 (Minimalis Malam): jam merah terpisah di kiri, jadwal + hitung mundur terpusat di kanan
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              '23${colon}45',
                              style: const TextStyle(
                                color: Color(0xFFDC2626),
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Text(
                                    'SUBUH 04:28',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Color(0xFF16A34A),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '-04:43:15',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Color(0xFFF59E0B),
                                      fontSize: 9,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        _progressBar(ratio: ((_tick % 6) + 1) / 6.5, shimmer: true),
                        Text(
                          alt ? 'Kamis Wage (Mode Malam)' : '22 Jumadil Akhir 1448H (Mode Tenang)',
                          style: const TextStyle(color: Color(0xFF64748B), fontSize: 10),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                if (pakaiSisi) ...[const SizedBox(width: 6), _badgeSisi(false, effective)],
              ],
            ),
            if (widget.mode == 5)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: InkWell(
                  onTap: () => setState(() => _autoIdx = (_autoIdx + 1) % _siklusAuto.length),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Text(
                        'AUTO CYCLE: Slide Mode $effective (${_autoIdx + 1}/${_siklusAuto.length})',
                        style: const TextStyle(color: Color(0xFFFDBA21), fontSize: 9.5),
                      ),
                      Text(
                        'Jeda ${_DisplayModeSelectorCardState._formatJedaAuto(widget.settings.autoModeCycleSeconds)}',
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 9.5),
                      ),
                      const Text(
                        'Ketuk pratinjau >>',
                        style: TextStyle(color: Color(0xFF22D3EE), fontSize: 9.5),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _kasRowText(String row) {
    final idx = row.indexOf(':');
    if (idx <= 0) {
      return Text(
        row,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 10.5),
        overflow: TextOverflow.ellipsis,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: row.substring(0, idx + 1),
            style: const TextStyle(color: Color(0xFFFACC15)),
          ),
          TextSpan(
            text: row.substring(idx + 1),
            style: const TextStyle(color: Color(0xFF4ADE80)),
          ),
        ],
      ),
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 10.5),
      overflow: TextOverflow.ellipsis,
    );
  }
}
