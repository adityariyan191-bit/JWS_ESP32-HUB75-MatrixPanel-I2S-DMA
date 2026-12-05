import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';
import 'led_mode_preview.dart';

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
    widget.jws.addListener(_onJwsChanged);
    final cur = widget.jws.settings.displayMode.clamp(0, 11);
    if (cur != 5) _lastManualMode = cur;
    _sinkronInputJeda(widget.jws.settings.autoModeCycleSeconds);
  }

  void _onJwsChanged() {
    if (!mounted) return;
    final cur = widget.jws.settings.displayMode.clamp(0, 11);
    if (cur != 5) _lastManualMode = cur;
    final autoSec = widget.jws.settings.autoModeCycleSeconds;
    if (autoSec != _lastSyncedAutoSec) {
      setState(() => _sinkronInputJeda(autoSec));
    }
  }

  @override
  void didUpdateWidget(covariant DisplayModeSelectorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onJwsChanged);
      widget.jws.addListener(_onJwsChanged);
    }
    final cur = widget.jws.settings.displayMode.clamp(0, 11);
    if (cur != 5) _lastManualMode = cur;
    final autoSec = widget.jws.settings.autoModeCycleSeconds;
    if (autoSec != _lastSyncedAutoSec) {
      _sinkronInputJeda(autoSec);
    }
  }

  @override
  void dispose() {
    widget.jws.removeListener(_onJwsChanged);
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

  static String _formatJedaAuto(int totalDetik) => formatJedaAutoDurasi(totalDetik);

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
    // Bungkus dengan ListenableBuilder agar kartu selalu reaktif meski dibuka lewat bukaSubHalaman
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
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
          LedModePreview(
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
      },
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
