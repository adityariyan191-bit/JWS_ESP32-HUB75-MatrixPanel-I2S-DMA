import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/prayer_calculator.dart';
import 'common_widgets.dart';

/// Kartu informasi ringkas Jum'at mendatang (lengkap dengan pasaran Jawa dan petugas terjadwal).
class UpcomingJumatBanner extends StatelessWidget {
  final JwsController jws;
  final DateTime now;
  final VoidCallback? onEditSchedule;

  const UpcomingJumatBanner({
    super.key,
    required this.jws,
    required this.now,
    this.onEditSchedule,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: jws,
      builder: (context, _) {
        final info = PrayerCalculator.nextJumatInfo(
          now,
          koreksi: jws.settings.koreksiHijriah,
        );
        final rawSchedule = jws.settings.resolveJumatSchedule(info.pasaranIndex);
        final duty = JumatPasaranDuty.fromRaw(rawSchedule);

        return SectionCard(
      title: 'Info Jum\'at Mendatang',
      subtitle: '${info.formattedDate} • ${info.hijri.formatted}',
      trailing: StatusPill(
        label: info.titleText,
        color: AppTheme.primaryAmberDark,
        icon: Icons.event_available_rounded,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(
                label: info.timingLabel,
                color: info.daysUntil <= 1
                    ? context.statusColors.success
                    : context.statusColors.info,
              ),
              Text(
                'Giliran Pasaran: ${info.titleText}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (duty.isEmpty)
            Text(
              'Petugas untuk ${info.titleText} belum diatur. Ketuk Atur Jadwal untuk mengisi Khatib, Imam, Muadzin & Bilal.',
              style: TextStyle(fontSize: 12.5, color: context.statusColors.textMuted),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 6,
              children: [
                if (duty.khatib.isNotEmpty) _dutyChip(context, 'Khatib', duty.khatib),
                if (duty.imam.isNotEmpty) _dutyChip(context, 'Imam', duty.imam),
                if (duty.muadzin.isNotEmpty) _dutyChip(context, 'Muadzin', duty.muadzin),
                if (duty.bilal.isNotEmpty) _dutyChip(context, 'Bilal', duty.bilal),
              ],
            ),
          if (onEditSchedule != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: onEditSchedule,
                icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                label: const Text('Atur Jadwal 5 Pasaran'),
              ),
            ),
          ],
        ],
      ),
    );
      },
    );
  }

  Widget _dutyChip(BuildContext context, String role, String name) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.primaryAmber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.primaryAmberDark.withValues(alpha: 0.35)),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 12.5, height: 1.2),
          children: [
            TextSpan(
              text: '$role: ',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryAmberDark,
              ),
            ),
            TextSpan(
              text: name,
              style: TextStyle(fontWeight: FontWeight.w600, color: onSurface),
            ),
          ],
        ),
      ),
    );
  }
}

/// Editor terstruktur jadwal petugas Sholat Jum'at untuk seluruh siklus 5 pasaran Jawa.
class JumatPasaranEditorCard extends StatefulWidget {
  final JwsController jws;

  const JumatPasaranEditorCard({super.key, required this.jws});

  @override
  State<JumatPasaranEditorCard> createState() => _JumatPasaranEditorCardState();
}

class _JumatPasaranEditorCardState extends State<JumatPasaranEditorCard> {
  late int _selectedPasaranIdx;
  late final List<TextEditingController> _khatibCtrls;
  late final List<TextEditingController> _imamCtrls;
  late final List<TextEditingController> _muadzinCtrls;
  late final List<TextEditingController> _bilalCtrls;
  JwsSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    widget.jws.addListener(_onJwsChanged);
    final upcoming = PrayerCalculator.nextJumatInfo(
      DateTime.now(),
      koreksi: widget.jws.settings.koreksiHijriah,
    );
    _selectedPasaranIdx = upcoming.pasaranIndex;
    _khatibCtrls = List.generate(5, (_) => TextEditingController());
    _imamCtrls = List.generate(5, (_) => TextEditingController());
    _muadzinCtrls = List.generate(5, (_) => TextEditingController());
    _bilalCtrls = List.generate(5, (_) => TextEditingController());
    _syncFromSettings();
  }

  void _onJwsChanged() {
    if (!mounted) return;
    if (!identical(_lastSynced, widget.jws.settings)) {
      _syncFromSettings();
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant JumatPasaranEditorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onJwsChanged);
      widget.jws.addListener(_onJwsChanged);
      if (!identical(_lastSynced, widget.jws.settings)) {
        _syncFromSettings();
      }
    }
  }

  void _syncFromSettings() {
    final s = widget.jws.settings;
    _lastSynced = s;
    for (var i = 0; i < 5; i++) {
      final slot = JumatPasaranSlot.presets[i];
      final duty = JumatPasaranDuty.fromRaw(s.jumatPasaranSchedules[slot.key] ?? '');
      _khatibCtrls[i].text = duty.khatib;
      _imamCtrls[i].text = duty.imam;
      _muadzinCtrls[i].text = duty.muadzin;
      _bilalCtrls[i].text = duty.bilal;
    }
  }

  @override
  void dispose() {
    widget.jws.removeListener(_onJwsChanged);
    for (var i = 0; i < 5; i++) {
      _khatibCtrls[i].dispose();
      _imamCtrls[i].dispose();
      _muadzinCtrls[i].dispose();
      _bilalCtrls[i].dispose();
    }
    super.dispose();
  }

  String _composeForIndex(int idx) {
    return JumatPasaranDuty(
      khatib: _khatibCtrls[idx].text,
      imam: _imamCtrls[idx].text,
      muadzin: _muadzinCtrls[idx].text,
      bilal: _bilalCtrls[idx].text,
    ).toRaw();
  }

  Future<void> _saveAll() async {
    final map = <String, String>{};
    for (var i = 0; i < 5; i++) {
      map[JumatPasaranSlot.presets[i].key] = _composeForIndex(i);
    }
    final upcoming = PrayerCalculator.nextJumatInfo(
      DateTime.now(),
      koreksi: widget.jws.settings.koreksiHijriah,
    );
    final upcomingRaw = map[upcoming.jsonKey] ?? '';
    try {
      await widget.jws.saveJumatPasaranSchedules(
        map,
        activePasaranRaw: upcomingRaw.isNotEmpty ? upcomingRaw : null,
      );
      if (mounted) {
        showAppSnackBar(
          context,
          'Jadwal petugas Jum\'at 5 pasaran berhasil disimpan ke panel',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Gagal menyimpan jadwal Jum\'at: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final upcoming = PrayerCalculator.nextJumatInfo(
          DateTime.now(),
          koreksi: widget.jws.settings.koreksiHijriah,
        );
        final slot = JumatPasaranSlot.presets[_selectedPasaranIdx];
        final previewRaw = _composeForIndex(_selectedPasaranIdx);

        return SectionCard(
      title: 'Jadwal Petugas Jum\'at (5 Pasaran)',
      subtitle: 'Otomatis berganti tiap pekan mengikuti kalender pasaran Jawa',
      trailing: StatusPill(
        label: upcoming.titleText,
        color: AppTheme.primaryAmberDark,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.primaryAmber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.primaryAmberDark.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.mosque_rounded, color: AppTheme.primaryAmberDark, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Jum\'at yang akan datang: ${upcoming.titleText} (${upcoming.timingLabel} • ${upcoming.formattedDate})',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in JumatPasaranSlot.presets)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      selected: _selectedPasaranIdx == item.index,
                      selectedColor: AppTheme.primaryAmber,
                      label: Text(
                        item.index == upcoming.pasaranIndex
                            ? '${item.title} ★'
                            : item.title,
                      ),
                      onSelected: (_) => setState(() => _selectedPasaranIdx = item.index),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Susunan Petugas ${slot.title}'
            '${slot.index == upcoming.pasaranIndex ? ' (${upcoming.timingLabel})' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _khatibCtrls[_selectedPasaranIdx],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Khatib',
              hintText: 'Contoh: Ust. H. Ahmad Fauzi',
              prefixIcon: Icon(Icons.record_voice_over_rounded),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _imamCtrls[_selectedPasaranIdx],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Imam',
              hintText: 'Contoh: Ust. Muhammad Ridwan',
              prefixIcon: Icon(Icons.person_rounded),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _muadzinCtrls[_selectedPasaranIdx],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Muadzin (opsional)',
              hintText: 'Contoh: Sdr. Hasanudin',
              prefixIcon: Icon(Icons.campaign_rounded),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _bilalCtrls[_selectedPasaranIdx],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Bilal / Protokol (opsional)',
              hintText: 'Contoh: Sdr. Hendra',
              prefixIcon: Icon(Icons.mic_rounded),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Format panel LED (${previewRaw.length}/139 karakter): ${previewRaw.isEmpty ? "(Kosong — pakai Teks Jumat umum)" : previewRaw}',
            style: TextStyle(fontSize: 11.5, color: context.statusColors.textMuted),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 10),
          const Text(
            'Ringkasan Jadwal 5 Pasaran',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 6),
          for (final item in JumatPasaranSlot.presets)
            Builder(
              builder: (context) {
                final text = _composeForIndex(item.index);
                final isNext = item.index == upcoming.pasaranIndex;
                return InkWell(
                  onTap: () => setState(() => _selectedPasaranIdx = item.index),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: isNext ? AppTheme.primaryAmber.withValues(alpha: 0.1) : null,
                      border: Border.all(
                        color: isNext ? AppTheme.primaryAmberDark : context.statusColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isNext ? '${item.title} (${upcoming.timingLabel})' : item.title,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                              ),
                              Text(
                                text.isEmpty ? 'Belum diisi (fallback Teks Jumat umum)' : text,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: context.statusColors.textMuted,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, size: 18),
                      ],
                    ),
                  ),
                );
              },
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _saveAll : null,
            icon: const Icon(Icons.save_rounded),
            label: const Text('Simpan Jadwal 5 Pasaran ke Panel'),
          ),
        ],
      ),
    );
      },
    );
  }
}
