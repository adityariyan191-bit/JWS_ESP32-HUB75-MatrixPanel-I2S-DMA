import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/prayer_calculator.dart';
import '../widgets/common_widgets.dart';

/// Halaman pengaturan pemutar manual, Qori Jum'at 2 mode, Imsak, dan audio 5 waktu sholat.
class AudioPage extends StatefulWidget {
  final JwsController jws;

  const AudioPage({super.key, required this.jws});

  @override
  State<AudioPage> createState() => _AudioPageState();
}

class _AudioPageState extends State<AudioPage> {
  static String trackLabel(int n) {
    return switch (n) {
      1 => '001 - Qori Al-Quran',
      2 => '002 - Tarkhim',
      3 => '003 - Adzan Makkah',
      4 => '004 - Iqomah / Adzan 2',
      5 => '005 - Pengingat Imsak / Sahur',
      _ => '${n.toString().padLeft(3, '0')} - Track Audio $n',
    };
  }

  static String _audioStateLabel(int state) {
    return switch (state) {
      1 => 'Pemanasan Relay',
      2 => 'Qori Jum\'at Aktif',
      3 => 'Murotal Pra-Adzan',
      4 => 'Tarkhim Pra-Adzan',
      5 => 'Adzan Aktif',
      6 => 'Audio Iqomah',
      7 => 'Peringatan Imsak',
      8 => 'Alarm Harian',
      9 => 'Jadwal Harian',
      10 => 'Pemutar Manual',
      _ => 'Standby',
    };
  }

  static String _fmtJam(int h, int m) =>
      '${h.clamp(0, 23).toString().padLeft(2, '0')}:${m.clamp(0, 59).toString().padLeft(2, '0')}';

  static (int h, int m) _kurangiMenit(int h, int m, int kurangMin) {
    final total = (h * 60 + m - kurangMin).clamp(0, 1439);
    return (total ~/ 60, total % 60);
  }

  int _selectedTrack = 1;
  bool _isPlaying = false;
  double? _pendingVol;
  late JwsAudioSettings _draft;
  JwsAudioSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _draft = widget.jws.audio;
    _lastSynced = widget.jws.audio;
  }

  void _updatePrayer(int idx, PrayerAudioConfig Function(PrayerAudioConfig) fn) {
    final next = List<PrayerAudioConfig>.from(_draft.prayers);
    next[idx] = fn(next[idx]);
    setState(() => _draft = _draft.copyWith(prayers: next));
  }

  Future<void> _saveAudio() async {
    try {
      await widget.jws.saveAudioSettings(_draft);
      if (mounted) {
        showAppSnackBar(
          context,
          'Konfigurasi audio, Imsak & Qori Jum\'at tersimpan ke perangkat',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal menyimpan audio: $e', isError: true);
    }
  }

  Future<void> _pilihJamJumat(BuildContext context, {required bool isStopTime}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: isStopTime ? _draft.jfStopHour : _draft.jfFixHour,
        minute: isStopTime ? _draft.jfStopMinute : _draft.jfFixMinute,
      ),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStopTime) {
        _draft = _draft.copyWith(jfStopHour: picked.hour, jfStopMinute: picked.minute);
      } else {
        final samakanStop =
            _draft.jfStopHour == _draft.jfFixHour && _draft.jfStopMinute == _draft.jfFixMinute;
        _draft = _draft.copyWith(
          jfFixHour: picked.hour,
          jfFixMinute: picked.minute,
          jfStopHour: samakanStop ? picked.hour : _draft.jfStopHour,
          jfStopMinute: samakanStop ? picked.minute : _draft.jfStopMinute,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        if (!identical(_lastSynced, widget.jws.audio)) {
          _lastSynced = widget.jws.audio;
          _draft = widget.jws.audio;
        }
        final vol = _pendingVol ?? _draft.volume.toDouble();
        final info = widget.jws.deviceInfo;
        final s = widget.jws.settings;
        final jumatInfo = PrayerCalculator.nextJumatInfo(DateTime.now(), koreksi: s.koreksiHijriah);
        final jumatList = PrayerCalculator.calculate(
          date: jumatInfo.targetDate,
          latitude: s.latitude,
          longitude: s.longitude,
          altitude: s.altitude,
          timezone: s.timezone,
          ihyati: s.ihyati,
          imsakOffsetMinutes: _draft.imsakOffsetMin,
          kDzuhur: s.kDzuhur,
        );
        final dzuhurJumat = jumatList.firstWhere(
          (e) => e.name == "Jum'at" || e.name == 'Dzuhur',
          orElse: () => jumatList[3],
        );

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SectionCard(
              title: 'Pemutar Audio & Status Amplifier',
              subtitle:
                  'Status: ${_audioStateLabel(info.audioState)} • Relay: ${info.relayOn ? "NYALA" : "MATI"}',
              trailing: StatusPill(
                label: info.audioState > 0 ? 'AKTIF #${info.audioTrack}' : 'STANDBY',
                color: info.audioState > 0
                    ? context.statusColors.success
                    : context.statusColors.textMuted,
              ),
              child: Column(
                children: [
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      IconButton.outlined(
                        onPressed: widget.jws.canSync
                            ? () => setState(
                                  () => _selectedTrack = _selectedTrack <= 1 ? 20 : _selectedTrack - 1,
                                )
                            : null,
                        icon: const Icon(Icons.skip_previous_rounded),
                      ),
                      FilledButton.icon(
                        onPressed: widget.jws.canSync
                            ? () async {
                                try {
                                  if (_isPlaying) {
                                    await widget.jws.stopAudioTrack();
                                    setState(() => _isPlaying = false);
                                  } else {
                                    await widget.jws.playAudioTrack(_selectedTrack);
                                    setState(() => _isPlaying = true);
                                  }
                                } catch (e) {
                                  if (context.mounted) showAppSnackBar(context, 'Gagal: $e', isError: true);
                                }
                              }
                            : null,
                        icon: Icon(_isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded),
                        label: Text(_isPlaying ? 'Stop' : 'Putar'),
                      ),
                      OutlinedButton.icon(
                        onPressed: widget.jws.canSync
                            ? () async {
                                await widget.jws.stopAudioTrack();
                                setState(() => _isPlaying = false);
                              }
                            : null,
                        icon: const Icon(Icons.stop_circle_outlined),
                        label: const Text('Hentikan Semua'),
                      ),
                      IconButton.outlined(
                        onPressed: widget.jws.canSync
                            ? () => setState(
                                  () => _selectedTrack = _selectedTrack >= 20 ? 1 : _selectedTrack + 1,
                                )
                            : null,
                        icon: const Icon(Icons.skip_next_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.volume_up_rounded),
                      Expanded(
                        child: Slider(
                          value: vol.clamp(0, 30),
                          min: 0,
                          max: 30,
                          divisions: 30,
                          onChanged: (v) => setState(() => _pendingVol = v),
                          onChangeEnd: (v) async {
                            final intVol = v.round();
                            setState(() {
                              _pendingVol = null;
                              _draft = _draft.copyWith(volume: intVol);
                            });
                            if (widget.jws.canSync) {
                              await widget.jws.setAudioVolume(intVol);
                            }
                          },
                        ),
                      ),
                      Text('${vol.round()}/30', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    key: ValueKey('manual_trk_$_selectedTrack'),
                    initialValue: _selectedTrack,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Pilih Track SD Card (1-20)'),
                    items: List.generate(
                      20,
                      (i) => DropdownMenuItem(
                        value: i + 1,
                        child: Text(trackLabel(i + 1), overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedTrack = v);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _JumatQoriCard(
              draft: _draft,
              gpsDzuhurHour: dzuhurJumat.hour,
              gpsDzuhurMinute: dzuhurJumat.minute,
              formatJam: _fmtJam,
              kurangiMenit: _kurangiMenit,
              trackLabel: trackLabel,
              onChanged: (next) => setState(() => _draft = next),
              onPickFixTime: () => _pilihJamJumat(context, isStopTime: false),
              onPickStopTime: () => _pilihJamJumat(context, isStopTime: true),
            ),
            const SizedBox(height: 14),
            _ImsakAudioCard(
              draft: _draft,
              trackLabel: trackLabel,
              onChanged: (next) => setState(() => _draft = next),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'Jadwal Audio 5 Waktu Wajib',
              subtitle: 'Murotal Pra-Adzan -> Tarkhim -> Adzan -> Iqomah',
              child: Column(
                children: [
                  for (var i = 0; i < 5; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: context.statusColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            JwsAudioSettings.prayerNames[i],
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryAmberDark,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _PhaseRow(
                            label: 'Murotal',
                            enabled: _draft.prayers[i].qEn,
                            track: _draft.prayers[i].qTrk,
                            leadMin: _draft.prayers[i].qLeadMin,
                            leadOptions: const [0, 5, 10, 15, 20, 30, 45, 60],
                            onToggle: (v) => _updatePrayer(i, (p) => p.copyWith(qEn: v)),
                            onTrack: (t) => _updatePrayer(i, (p) => p.copyWith(qTrk: t)),
                            onLeadChanged: (m) => _updatePrayer(i, (p) => p.copyWith(qLeadMin: m)),
                          ),
                          _PhaseRow(
                            label: 'Tarkhim',
                            enabled: _draft.prayers[i].tEn,
                            track: _draft.prayers[i].tTrk,
                            leadMin: _draft.prayers[i].tLeadMin,
                            leadOptions: const [0, 3, 5, 10, 15, 20],
                            onToggle: (v) => _updatePrayer(i, (p) => p.copyWith(tEn: v)),
                            onTrack: (t) => _updatePrayer(i, (p) => p.copyWith(tTrk: t)),
                            onLeadChanged: (m) => _updatePrayer(i, (p) => p.copyWith(tLeadMin: m)),
                          ),
                          if (_draft.prayers[i].qEn &&
                              _draft.prayers[i].tEn &&
                              _draft.prayers[i].tLeadMin > 0 &&
                              _draft.prayers[i].qLeadMin > 0 &&
                              _draft.prayers[i].tLeadMin >= _draft.prayers[i].qLeadMin)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                'Catatan: Jeda Tarkhim sebaiknya lebih singkat dari Murotal.',
                                style: TextStyle(fontSize: 11, color: context.statusColors.warning),
                              ),
                            ),
                          _PhaseRow(
                            label: 'Adzan',
                            enabled: _draft.prayers[i].aEn,
                            track: _draft.prayers[i].aTrk,
                            onToggle: (v) => _updatePrayer(i, (p) => p.copyWith(aEn: v)),
                            onTrack: (t) => _updatePrayer(i, (p) => p.copyWith(aTrk: t)),
                          ),
                          _PhaseRow(
                            label: 'Iqomah',
                            enabled: _draft.prayers[i].iEn,
                            track: _draft.prayers[i].iTrk,
                            onToggle: (v) => _updatePrayer(i, (p) => p.copyWith(iEn: v)),
                            onTrack: (t) => _updatePrayer(i, (p) => p.copyWith(iTrk: t)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _RelaySafetyCard(
              draft: _draft,
              onChanged: (next) => setState(() => _draft = next),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('save_all_audio_btn'),
                onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _saveAudio : null,
                icon: const Icon(Icons.save_rounded),
                label: const Text('Simpan Konfigurasi Audio'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _JumatQoriCard extends StatelessWidget {
  final JwsAudioSettings draft;
  final int gpsDzuhurHour;
  final int gpsDzuhurMinute;
  final String Function(int h, int m) formatJam;
  final (int h, int m) Function(int h, int m, int kurangMin) kurangiMenit;
  final String Function(int n) trackLabel;
  final ValueChanged<JwsAudioSettings> onChanged;
  final VoidCallback onPickFixTime;
  final VoidCallback onPickStopTime;

  const _JumatQoriCard({
    required this.draft,
    required this.gpsDzuhurHour,
    required this.gpsDzuhurMinute,
    required this.formatJam,
    required this.kurangiMenit,
    required this.trackLabel,
    required this.onChanged,
    required this.onPickFixTime,
    required this.onPickStopTime,
  });

  @override
  Widget build(BuildContext context) {
    final isMode1 = draft.jfMode == 1;
    final isMode2 = draft.jfMode == 2;
    final endGps = formatJam(gpsDzuhurHour, gpsDzuhurMinute);
    final startGps = kurangiMenit(gpsDzuhurHour, gpsDzuhurMinute, draft.jfLeadMin);
    final startPat = kurangiMenit(draft.jfStopHour, draft.jfStopMinute, draft.jfLeadMin);

    return SectionCard(
      title: 'Qori / Qiro Jum\'at Otomatis (2 Mode)',
      subtitle: 'Khusus hari Jum\'at: ikuti jadwal GPS atau waktu paten permanen',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: 0,
                label: Text('Mati', overflow: TextOverflow.ellipsis),
              ),
              ButtonSegment(
                value: 1,
                label: Text('Mode 1: GPS', overflow: TextOverflow.ellipsis),
              ),
              ButtonSegment(
                value: 2,
                label: Text('Mode 2: Paten', overflow: TextOverflow.ellipsis),
              ),
            ],
            selected: {draft.jfMode.clamp(0, 2)},
            onSelectionChanged: (sel) => onChanged(draft.copyWith(jfMode: sel.first)),
          ),
          if (isMode1) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.statusColors.info.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Text(
                'Mode 1 (Ikuti GPS): Dzuhur Jum\'at $endGps -> Qori menyala otomatis ${formatJam(startGps.$1, startGps.$2)} s/d $endGps (${draft.jfLeadMin} menit).',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          if (isMode2) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: const Text('Paten 11:50 (12 Kurang 10)'),
                  onPressed: () => onChanged(
                    draft.copyWith(
                      jfFixHour: 11,
                      jfFixMinute: 50,
                      jfStopHour: 11,
                      jfStopMinute: 50,
                    ),
                  ),
                ),
                ActionChip(
                  label: const Text('Paten 12:00 (12.00 Pas)'),
                  onPressed: () => onChanged(
                    draft.copyWith(
                      jfFixHour: 12,
                      jfFixMinute: 0,
                      jfStopHour: 12,
                      jfStopMinute: 0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onPickFixTime,
                  icon: const Icon(Icons.schedule_rounded, size: 18),
                  label: Text('Jam Masuk Jum\'at: ${formatJam(draft.jfFixHour, draft.jfFixMinute)}'),
                ),
                OutlinedButton.icon(
                  onPressed: onPickStopTime,
                  icon: const Icon(Icons.stop_circle_outlined, size: 18),
                  label: Text('Qori Mati Otomatis: ${formatJam(draft.jfStopHour, draft.jfStopMinute)}'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Ikutkan Adzan & Layar Jum\'at ke Jam Paten'),
              subtitle: const Text('Aktif: countdown & adzan Jum\'at memakai jam paten di atas'),
              value: draft.jfFixAdhan,
              onChanged: (v) => onChanged(draft.copyWith(jfFixAdhan: v)),
            ),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.primaryAmber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Qori otomatis menyala pukul ${formatJam(startPat.$1, startPat.$2)} dan mati otomatis pukul ${formatJam(draft.jfStopHour, draft.jfStopMinute)}.',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
          if (isMode1 || isMode2) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: 170,
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('jf_lead_${draft.jfLeadMin}'),
                    initialValue: const [15, 30, 45, 60, 90, 120].contains(draft.jfLeadMin)
                        ? draft.jfLeadMin
                        : 60,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Durasi Qori', isDense: true),
                    items: const [
                      DropdownMenuItem(value: 15, child: Text('15 Menit Sebelum')),
                      DropdownMenuItem(value: 30, child: Text('30 Menit Sebelum')),
                      DropdownMenuItem(value: 45, child: Text('45 Menit Sebelum')),
                      DropdownMenuItem(value: 60, child: Text('60 Menit (1 Jam)')),
                      DropdownMenuItem(value: 90, child: Text('90 Menit (1.5 Jam)')),
                      DropdownMenuItem(value: 120, child: Text('120 Menit (2 Jam)')),
                    ],
                    onChanged: (v) {
                      if (v != null) onChanged(draft.copyWith(jfLeadMin: v));
                    },
                  ),
                ),
                SizedBox(
                  width: 175,
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('jf_trk_${draft.jfTrk}'),
                    initialValue: draft.jfTrk.clamp(1, 20),
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Track Awal Qori', isDense: true),
                    items: List.generate(
                      20,
                      (i) => DropdownMenuItem(
                        value: i + 1,
                        child: Text(trackLabel(i + 1), overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) onChanged(draft.copyWith(jfTrk: v));
                    },
                  ),
                ),
                SizedBox(
                  width: 175,
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('jf_end_${draft.jfTrkEnd}'),
                    initialValue: draft.jfTrkEnd <= 20 ? draft.jfTrkEnd : 0,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Track Akhir Playlist', isDense: true),
                    items: [
                      const DropdownMenuItem(value: 0, child: Text('Ulang 1 Track Ini Saja')),
                      for (var i = 1; i <= 20; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text('Sampai Track ${i.toString().padLeft(3, '0')}'),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) onChanged(draft.copyWith(jfTrkEnd: v));
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Putar Berkelanjutan (Auto-Loop 1 Jam)'),
              subtitle: const Text('Otomatis mengulang/berganti track bila MP3 habis sebelum waktu selesai'),
              value: draft.jfLoop,
              onChanged: (v) => onChanged(draft.copyWith(jfLoop: v)),
            ),
          ],
        ],
      ),
    );
  }
}

class _ImsakAudioCard extends StatelessWidget {
  final JwsAudioSettings draft;
  final String Function(int n) trackLabel;
  final ValueChanged<JwsAudioSettings> onChanged;

  const _ImsakAudioCard({
    required this.draft,
    required this.trackLabel,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Pengaturan Imsak & Sahur Otomatis',
      subtitle: 'Offset Imsak sebelum Subuh (${draft.imsakOffsetMin} menit) & audio pengingat',
      child: Column(
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<int>(
                  key: ValueKey('imsak_off_${draft.imsakOffsetMin}'),
                  initialValue: const [5, 10, 12, 15, 20, 30].contains(draft.imsakOffsetMin)
                      ? draft.imsakOffsetMin
                      : 10,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Offset Sebelum Subuh', isDense: true),
                  items: const [
                    DropdownMenuItem(value: 5, child: Text('5 Menit')),
                    DropdownMenuItem(value: 10, child: Text('10 Menit (Standar)')),
                    DropdownMenuItem(value: 12, child: Text('12 Menit')),
                    DropdownMenuItem(value: 15, child: Text('15 Menit')),
                    DropdownMenuItem(value: 20, child: Text('20 Menit')),
                    DropdownMenuItem(value: 30, child: Text('30 Menit')),
                  ],
                  onChanged: (v) {
                    if (v != null) onChanged(draft.copyWith(imsakOffsetMin: v));
                  },
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<int>(
                  key: ValueKey('imsak_lead_${draft.imsakLeadMin}'),
                  initialValue: const [0, 5, 10, 15, 20, 30, 45, 60].contains(draft.imsakLeadMin)
                      ? draft.imsakLeadMin
                      : 0,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Murotal Sahur', isDense: true),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('Mati')),
                    DropdownMenuItem(value: 5, child: Text('5 Mnt Sblm Imsak')),
                    DropdownMenuItem(value: 10, child: Text('10 Mnt Sblm Imsak')),
                    DropdownMenuItem(value: 15, child: Text('15 Mnt Sblm Imsak')),
                    DropdownMenuItem(value: 20, child: Text('20 Mnt Sblm Imsak')),
                    DropdownMenuItem(value: 30, child: Text('30 Mnt Sblm Imsak')),
                    DropdownMenuItem(value: 45, child: Text('45 Mnt Sblm Imsak')),
                    DropdownMenuItem(value: 60, child: Text('60 Mnt Sblm Imsak')),
                  ],
                  onChanged: (v) {
                    if (v != null) onChanged(draft.copyWith(imsakLeadMin: v));
                  },
                ),
              ),
              SizedBox(
                width: 185,
                child: DropdownButtonFormField<int>(
                  key: ValueKey('imsak_trk_${draft.imsakTrk}'),
                  initialValue: draft.imsakTrk.clamp(1, 20),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Track Imsak / Sahur', isDense: true),
                  items: List.generate(
                    20,
                    (i) => DropdownMenuItem(
                      value: i + 1,
                      child: Text(trackLabel(i + 1), overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  onChanged: (v) {
                    if (v != null) onChanged(draft.copyWith(imsakTrk: v));
                  },
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Putar Track Audio Saat Tiba Imsak'),
            value: draft.imsakEn,
            onChanged: (v) => onChanged(draft.copyWith(imsakEn: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Bunyikan Buzzer Saat Masuk Imsak'),
            value: draft.imsakBeep,
            onChanged: (v) => onChanged(draft.copyWith(imsakBeep: v)),
          ),
        ],
      ),
    );
  }
}

class _RelaySafetyCard extends StatelessWidget {
  final JwsAudioSettings draft;
  final ValueChanged<JwsAudioSettings> onChanged;

  const _RelaySafetyCard({required this.draft, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Amplifier Relay, Buzzer & Mode Malam Audio',
      subtitle: 'Jeda pemanasan speaker agar kata pertama tidak terpotong',
      child: Column(
        children: [
          DropdownButtonFormField<int>(
            key: ValueKey('warmup_${draft.relayWarmupDs}'),
            initialValue: const [0, 5, 10, 15, 20, 30, 50].contains(draft.relayWarmupDs)
                ? draft.relayWarmupDs
                : 15,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Jeda Warmup Relay Amplifier',
              isDense: true,
            ),
            items: const [
              DropdownMenuItem(value: 0, child: Text('0 ms (Tanpa Jeda)')),
              DropdownMenuItem(value: 5, child: Text('500 ms (0.5 Detik)')),
              DropdownMenuItem(value: 10, child: Text('1000 ms (1 Detik)')),
              DropdownMenuItem(value: 15, child: Text('1500 ms (1.5 Detik • Standar)')),
              DropdownMenuItem(value: 20, child: Text('2000 ms (2 Detik)')),
              DropdownMenuItem(value: 30, child: Text('3000 ms (3 Detik)')),
              DropdownMenuItem(value: 50, child: Text('5000 ms (5 Detik)')),
            ],
            onChanged: (v) {
              if (v != null) onChanged(draft.copyWith(relayWarmupDs: v));
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Senyap Alarm & Jadwal Saat Mode Malam Aktif'),
            subtitle: const Text('Imsak & Subuh tetap berjalan'),
            value: draft.dndNight,
            onChanged: (v) => onChanged(draft.copyWith(dndNight: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Buzzer Notifikasi Saat Adzan'),
            value: draft.aBeep,
            onChanged: (v) => onChanged(draft.copyWith(aBeep: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Buzzer Peringatan Akhir Iqomah'),
            value: draft.iBeep,
            onChanged: (v) => onChanged(draft.copyWith(iBeep: v)),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilterChip(
                label: const Text('Beep Waktu Terbit'),
                selected: (draft.sunnahBeep & 1) != 0,
                onSelected: (v) => onChanged(
                  draft.copyWith(sunnahBeep: v ? (draft.sunnahBeep | 1) : (draft.sunnahBeep & ~1)),
                ),
              ),
              FilterChip(
                label: const Text('Beep Waktu Dhuha'),
                selected: (draft.sunnahBeep & 2) != 0,
                onSelected: (v) => onChanged(
                  draft.copyWith(sunnahBeep: v ? (draft.sunnahBeep | 2) : (draft.sunnahBeep & ~2)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PhaseRow extends StatelessWidget {
  final String label;
  final bool enabled;
  final int track;
  final int? leadMin;
  final List<int>? leadOptions;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int> onTrack;
  final ValueChanged<int>? onLeadChanged;

  const _PhaseRow({
    required this.label,
    required this.enabled,
    required this.track,
    this.leadMin,
    this.leadOptions,
    required this.onToggle,
    required this.onTrack,
    this.onLeadChanged,
  });

  @override
  Widget build(BuildContext context) {
    final opts = leadOptions;
    final hasLead = opts != null && leadMin != null && onLeadChanged != null;
    final curLead = hasLead && opts.contains(leadMin) ? leadMin! : (opts?.first ?? 0);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 68,
                child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              Switch(value: enabled, onChanged: onToggle),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<int>(
                  isExpanded: true,
                  value: track.clamp(1, 20),
                  items: List.generate(
                    20,
                    (idx) => DropdownMenuItem(value: idx + 1, child: Text('Track ${idx + 1}')),
                  ),
                  onChanged: enabled
                      ? (v) {
                          if (v != null) onTrack(v);
                        }
                      : null,
                ),
              ),
            ],
          ),
          if (hasLead && enabled)
            Padding(
              padding: const EdgeInsets.only(left: 68, bottom: 4),
              child: DropdownButtonFormField<int>(
                key: ValueKey('lead_${label}_$curLead'),
                initialValue: curLead,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Mulai Sebelum Adzan',
                  isDense: true,
                ),
                items: opts
                    .map(
                      (m) => DropdownMenuItem(
                        value: m,
                        child: Text(m == 0 ? 'Otomatis Nonaktif (0 menit)' : '$m Menit Sebelum Adzan'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) onLeadChanged!(v);
                },
              ),
            ),
        ],
      ),
    );
  }
}
