import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/prayer_calculator.dart';
import '../widgets/audio_controls_widgets.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';

/// Label nama trek standar SD card DFPlayer (001-020).
String labelTrackAudio(int n) {
  return switch (n) {
    1 => '001 - Qori Al-Quran',
    2 => '002 - Tarkhim',
    3 => '003 - Adzan Makkah',
    4 => '004 - Iqomah / Adzan 2',
    5 => '005 - Pengingat Imsak / Sahur',
    _ => '${n.toString().padLeft(3, '0')} - Track Audio $n',
  };
}

/// Terjemahan status mesin audio ESP32 menjadi label ramah pengguna.
String labelStatusAudioEsp(int state) {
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

String _formatJamMenit(int h, int m) =>
    '${h.clamp(0, 23).toString().padLeft(2, '0')}:${m.clamp(0, 59).toString().padLeft(2, '0')}';

(int h, int m) _kurangiMenitJam(int h, int m, int kurangMin) {
  final total = (h * 60 + m - kurangMin).clamp(0, 1439);
  return (total ~/ 60, total % 60);
}

/// Sub-halaman untuk tes pemutaran manual MP3 & pengaturan volume speaker.
class SubHalamanPemutarManual extends StatefulWidget {
  final JwsController jws;

  const SubHalamanPemutarManual({super.key, required this.jws});

  @override
  State<SubHalamanPemutarManual> createState() => _SubHalamanPemutarManualState();
}

class _SubHalamanPemutarManualState extends State<SubHalamanPemutarManual> {
  int _selectedTrack = 1;
  double? _pendingVol;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final info = widget.jws.deviceInfo;
        final audio = widget.jws.audio;
        final isPlaying = info.audioState > 0;
        final viaBusy = widget.jws.settings.pins.relay == -1;
        final vol = _pendingVol ?? audio.volume.toDouble();
        final isMuted = isPlaying && info.audioVol == 0 && audio.volume > 0;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: SectionCard(
                title: 'Pemutar Audio & Status Amplifier',
                subtitle:
                    'Status: ${labelStatusAudioEsp(info.audioState)} • EQ: ${JwsAudioSettings.eqNames[audio.eq.clamp(0, 5)]} • '
                    'Relay: ${info.relayOn ? "NYALA" : "MATI"} '
                    '(${viaBusy ? "via BUSY DFPlayer" : "GPIO ${widget.jws.settings.pins.relay}"})',
                trailing: StatusPill(
                  label: isPlaying
                      ? (info.audioPaused ? 'JEDA #${info.audioTrack}' : 'AKTIF #${info.audioTrack}')
                      : 'STANDBY',
                  color: isPlaying
                      ? (info.audioPaused ? context.statusColors.warning : context.statusColors.success)
                      : context.statusColors.textMuted,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                    () => _selectedTrack =
                                        _selectedTrack <= 1 ? 99 : _selectedTrack - 1,
                                  )
                              : null,
                          icon: const Icon(Icons.skip_previous_rounded),
                        ),
                        FilledButton.icon(
                          onPressed: widget.jws.canSync
                              ? () async {
                                  try {
                                    await widget.jws.playAudioTrack(
                                      _selectedTrack,
                                      loop: info.audioLoop,
                                    );
                                  } catch (e) {
                                    if (context.mounted) {
                                      showAppSnackBar(context, 'Gagal putar: $e', isError: true);
                                    }
                                  }
                                }
                              : null,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(isPlaying ? 'Putar #$_selectedTrack' : 'Putar'),
                        ),
                        if (isPlaying)
                          FilledButton.tonalIcon(
                            onPressed: widget.jws.canSync
                                ? () async {
                                    try {
                                      await widget.jws.controlAudioPlayback(
                                        cmd: info.audioPaused ? 0 : 1,
                                        httpCmd: info.audioPaused ? 'resume' : 'pause',
                                      );
                                    } catch (e) {
                                      if (context.mounted) {
                                        showAppSnackBar(context, 'Gagal kendali: $e', isError: true);
                                      }
                                    }
                                  }
                                : null,
                            icon: Icon(
                              info.audioPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                            ),
                            label: Text(info.audioPaused ? 'Lanjut' : 'Jeda'),
                          ),
                        OutlinedButton.icon(
                          onPressed: widget.jws.canSync
                              ? () async {
                                  try {
                                    await widget.jws.stopAudioTrack();
                                  } catch (e) {
                                    if (context.mounted) {
                                      showAppSnackBar(context, 'Gagal hentikan: $e', isError: true);
                                    }
                                  }
                                }
                              : null,
                          icon: const Icon(Icons.stop_circle_outlined),
                          label: const Text('Stop Audio'),
                        ),
                        OutlinedButton.icon(
                          onPressed: widget.jws.canSync
                              ? () async {
                                  try {
                                    await widget.jws.setRelayTest(!info.relayOn);
                                  } catch (e) {
                                    if (context.mounted) {
                                      showAppSnackBar(context, 'Gagal kontrol relay: $e', isError: true);
                                    }
                                  }
                                }
                              : null,
                          icon: Icon(info.relayOn ? Icons.power_off_rounded : Icons.power_rounded),
                          label: Text(info.relayOn ? 'Matikan Relay' : 'Tes Relay'),
                        ),
                        IconButton.outlined(
                          onPressed: widget.jws.canSync
                              ? () => setState(
                                    () => _selectedTrack =
                                        _selectedTrack >= 99 ? 1 : _selectedTrack + 1,
                                  )
                              : null,
                          icon: const Icon(Icons.skip_next_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        FilterChip(
                          avatar: const Icon(Icons.repeat_one_rounded, size: 16),
                          label: const Text('Ulang 1 Track'),
                          selected: info.audioLoop,
                          visualDensity: VisualDensity.compact,
                          onSelected: widget.jws.canSync
                              ? (v) async {
                                  try {
                                    await widget.jws.controlAudioPlayback(
                                      cmd: 4,
                                      httpCmd: v ? 'loop_on' : 'loop_off',
                                      param: v ? 1 : 0,
                                    );
                                  } catch (_) {}
                                }
                              : null,
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.fast_rewind_rounded, size: 16),
                          label: const Text('Prev SD'),
                          visualDensity: VisualDensity.compact,
                          onPressed: widget.jws.canSync
                              ? () async {
                                  try {
                                    await widget.jws.controlAudioPlayback(cmd: 3, httpCmd: 'prev');
                                  } catch (_) {}
                                }
                              : null,
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.fast_forward_rounded, size: 16),
                          label: const Text('Next SD'),
                          visualDensity: VisualDensity.compact,
                          onPressed: widget.jws.canSync
                              ? () async {
                                  try {
                                    await widget.jws.controlAudioPlayback(cmd: 2, httpCmd: 'next');
                                  } catch (_) {}
                                }
                              : null,
                        ),
                        FilterChip(
                          avatar: Icon(
                            isMuted ? Icons.volume_off_rounded : Icons.volume_mute_rounded,
                            size: 16,
                          ),
                          label: Text(isMuted ? 'Bunyikan' : 'Bisu Cepat'),
                          selected: isMuted,
                          visualDensity: VisualDensity.compact,
                          onSelected: widget.jws.canSync
                              ? (mute) async {
                                  try {
                                    await widget.jws.controlAudioPlayback(
                                      cmd: 5,
                                      httpCmd: mute ? 'mute' : 'unmute',
                                      param: mute ? 1 : 0,
                                    );
                                  } catch (_) {}
                                }
                              : null,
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
                              setState(() => _pendingVol = null);
                              if (widget.jws.canSync) {
                                await widget.jws.setAudioVolume(intVol);
                              }
                            },
                          ),
                        ),
                        Text('${vol.round()}/30', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const Divider(height: 20),
                    SelectorEqualizerAudio(
                      eq: audio.eq,
                      onSelected: (nextEq) async {
                        if (!widget.jws.canSync) return;
                        try {
                          await widget.jws.setAudioEq(nextEq);
                        } catch (e) {
                          if (context.mounted) {
                            showAppSnackBar(context, 'Gagal ubah EQ: $e', isError: true);
                          }
                        }
                      },
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('Soft-Start Fade-In (Suara Halus Saat Mulai)'),
                      subtitle: const Text('Menaikkan volume bertahap saat amplifier baru menyala'),
                      value: audio.softStart,
                      onChanged: widget.jws.canSync
                          ? (v) async {
                              final nextFlags = v
                                  ? (audio.audioFlags | 1)
                                  : (audio.audioFlags & ~1);
                              try {
                                await widget.jws.saveAudioFlagsLive(nextFlags);
                              } catch (e) {
                                if (context.mounted) {
                                  showAppSnackBar(context, 'Gagal simpan Soft-Start: $e', isError: true);
                                }
                              }
                            }
                          : null,
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      key: ValueKey('manual_trk_$_selectedTrack'),
                      initialValue: _selectedTrack.clamp(1, 99),
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Pilih Track SD Card (1-99)'),
                      items: List.generate(
                        99,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text(labelTrackAudio(i + 1), overflow: TextOverflow.ellipsis),
                        ),
                      ),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedTrack = v);
                      },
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

/// Sub-halaman pengaturan Qori / Qiro Jum'at otomatis (Mode 1 GPS atau Mode 2 Paten).
class SubHalamanQoriJumat extends StatefulWidget {
  final JwsController jws;

  const SubHalamanQoriJumat({super.key, required this.jws});

  @override
  State<SubHalamanQoriJumat> createState() => _SubHalamanQoriJumatState();
}

class _SubHalamanQoriJumatState extends State<SubHalamanQoriJumat> {
  late JwsAudioSettings _draft;
  JwsAudioSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _draft = widget.jws.audio;
    _lastSynced = widget.jws.audio;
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

  Future<void> _simpan() async {
    final terbaru = widget.jws.audio.copyWith(
      jfMode: _draft.jfMode,
      jfFixHour: _draft.jfFixHour,
      jfFixMinute: _draft.jfFixMinute,
      jfStopHour: _draft.jfStopHour,
      jfStopMinute: _draft.jfStopMinute,
      jfLeadMin: _draft.jfLeadMin,
      jfTrk: _draft.jfTrk,
      jfTrkEnd: _draft.jfTrkEnd,
      jfLoop: _draft.jfLoop,
      jfFixAdhan: _draft.jfFixAdhan,
      jfVol: _draft.jfVol,
    );
    try {
      await widget.jws.saveAudioSettings(terbaru);
      if (mounted) {
        showAppSnackBar(context, 'Pengaturan Qori Jum\'at tersimpan ke perangkat', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal menyimpan: $e', isError: true);
    }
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
        final isMode1 = _draft.jfMode == 1;
        final isMode2 = _draft.jfMode == 2;
        final endGps = _formatJamMenit(dzuhurJumat.hour, dzuhurJumat.minute);
        final startGps = _kurangiMenitJam(dzuhurJumat.hour, dzuhurJumat.minute, _draft.jfLeadMin);
        final startPat = _kurangiMenitJam(_draft.jfStopHour, _draft.jfStopMinute, _draft.jfLeadMin);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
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
                          selected: {_draft.jfMode.clamp(0, 2)},
                          onSelectionChanged: (sel) =>
                              setState(() => _draft = _draft.copyWith(jfMode: sel.first)),
                        ),
                        if (isMode1) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: context.statusColors.info.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.outlineVariant,
                              ),
                            ),
                            child: Text(
                              'Mode 1 (Ikuti GPS): Dzuhur Jum\'at $endGps -> Qori menyala otomatis ${_formatJamMenit(startGps.$1, startGps.$2)} s/d $endGps (${_draft.jfLeadMin} menit).',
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
                                onPressed: () => setState(() {
                                  _draft = _draft.copyWith(
                                    jfFixHour: 11,
                                    jfFixMinute: 50,
                                    jfStopHour: 11,
                                    jfStopMinute: 50,
                                  );
                                }),
                              ),
                              ActionChip(
                                label: const Text('Paten 12:00 (12.00 Pas)'),
                                onPressed: () => setState(() {
                                  _draft = _draft.copyWith(
                                    jfFixHour: 12,
                                    jfFixMinute: 0,
                                    jfStopHour: 12,
                                    jfStopMinute: 0,
                                  );
                                }),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _pilihJamJumat(context, isStopTime: false),
                                icon: const Icon(Icons.schedule_rounded, size: 18),
                                label: Text(
                                  'Jam Masuk Jum\'at: ${_formatJamMenit(_draft.jfFixHour, _draft.jfFixMinute)}',
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _pilihJamJumat(context, isStopTime: true),
                                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                                label: Text(
                                  'Qori Mati Otomatis: ${_formatJamMenit(_draft.jfStopHour, _draft.jfStopMinute)}',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text('Ikutkan Adzan & Layar Jum\'at ke Jam Paten'),
                            subtitle: const Text(
                              'Aktif: countdown & adzan Jum\'at memakai jam paten di atas',
                            ),
                            value: _draft.jfFixAdhan,
                            onChanged: (v) => setState(() => _draft = _draft.copyWith(jfFixAdhan: v)),
                          ),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryAmber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Qori otomatis menyala pukul ${_formatJamMenit(startPat.$1, startPat.$2)} dan mati otomatis pukul ${_formatJamMenit(_draft.jfStopHour, _draft.jfStopMinute)}.',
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
                                  key: ValueKey('jf_lead_${_draft.jfLeadMin}'),
                                  initialValue: const [15, 30, 45, 60, 90, 120]
                                          .contains(_draft.jfLeadMin)
                                      ? _draft.jfLeadMin
                                      : 60,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Durasi Qori',
                                    isDense: true,
                                  ),
                                  items: const [
                                    DropdownMenuItem(value: 15, child: Text('15 Menit Sebelum')),
                                    DropdownMenuItem(value: 30, child: Text('30 Menit Sebelum')),
                                    DropdownMenuItem(value: 45, child: Text('45 Menit Sebelum')),
                                    DropdownMenuItem(value: 60, child: Text('60 Menit (1 Jam)')),
                                    DropdownMenuItem(value: 90, child: Text('90 Menit (1.5 Jam)')),
                                    DropdownMenuItem(value: 120, child: Text('120 Menit (2 Jam)')),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _draft = _draft.copyWith(jfLeadMin: v));
                                    }
                                  },
                                ),
                              ),
                              SizedBox(
                                width: 175,
                                child: DropdownButtonFormField<int>(
                                  key: ValueKey('jf_trk_${_draft.jfTrk}'),
                                  initialValue: _draft.jfTrk.clamp(1, 99),
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Track Awal Qori',
                                    isDense: true,
                                  ),
                                  items: List.generate(
                                    99,
                                    (i) => DropdownMenuItem(
                                      value: i + 1,
                                      child: Text(
                                        labelTrackAudio(i + 1),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _draft = _draft.copyWith(jfTrk: v));
                                    }
                                  },
                                ),
                              ),
                              SizedBox(
                                width: 175,
                                child: DropdownButtonFormField<int>(
                                  key: ValueKey('jf_end_${_draft.jfTrkEnd}'),
                                  initialValue: _draft.jfTrkEnd <= 99 ? _draft.jfTrkEnd : 0,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Track Akhir Playlist',
                                    isDense: true,
                                  ),
                                  items: [
                                    const DropdownMenuItem(
                                      value: 0,
                                      child: Text('Ulang 1 Track Ini Saja'),
                                    ),
                                    for (var i = 1; i <= 99; i++)
                                      DropdownMenuItem(
                                        value: i,
                                        child: Text('Sampai Track ${i.toString().padLeft(3, '0')}'),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _draft = _draft.copyWith(jfTrkEnd: v));
                                    }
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
                            subtitle: const Text(
                              'Otomatis mengulang/berganti track bila MP3 habis sebelum waktu selesai',
                            ),
                            value: _draft.jfLoop,
                            onChanged: (v) => setState(() => _draft = _draft.copyWith(jfLoop: v)),
                          ),
                          const SizedBox(height: 8),
                          SelectorVolumeAudio(
                            label: 'Volume Qori / Qiro\'at Jum\'at',
                            volume: _draft.jfVol,
                            masterVolume: widget.jws.audio.volume,
                            onChanged: (v) => setState(() => _draft = _draft.copyWith(jfVol: v)),
                            onLivePreview: widget.jws.canSync
                                ? (v) async {
                                    try {
                                      await widget.jws.setAudioVolume(v, temporary: true);
                                    } catch (_) {}
                                  }
                                : null,
                            onTestPlay: widget.jws.canSync
                                ? () async {
                                    try {
                                      await widget.jws.playAudioTrack(
                                        _draft.jfTrk,
                                        volume: _draft.jfVol,
                                      );
                                    } catch (_) {}
                                  }
                                : null,
                            testPlayLabel: 'Uji Qori',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SectionCard(
                    title: 'Equalizer Audio Real-Time',
                    subtitle: 'Sesuaikan karakter suara Qori secara langsung',
                    child: SelectorEqualizerAudio(
                      title: 'Preset Equalizer DFPlayer',
                      eq: widget.jws.audio.eq,
                      onSelected: (nextEq) async {
                        if (!widget.jws.canSync) return;
                        try {
                          await widget.jws.setAudioEq(nextEq);
                        } catch (_) {}
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _simpan : null,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Simpan Pengaturan Qori Jum\'at'),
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

/// Sub-halaman interaktif pengaturan Imsak, Pra-Imsak & Sahur otomatis lengkap dengan timeline live.
class SubHalamanImsakSahur extends StatefulWidget {
  final JwsController jws;

  const SubHalamanImsakSahur({super.key, required this.jws});

  @override
  State<SubHalamanImsakSahur> createState() => _SubHalamanImsakSahurState();
}

class _SubHalamanImsakSahurState extends State<SubHalamanImsakSahur> {
  late JwsAudioSettings _draft;
  JwsAudioSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _draft = widget.jws.audio;
    _lastSynced = widget.jws.audio;
  }

  void _ubahFlag(int bit, bool aktif) {
    final next = aktif ? (_draft.sahurFlags | bit) : (_draft.sahurFlags & ~bit);
    setState(() => _draft = _draft.copyWith(sahurFlags: next));
  }

  Future<void> _ujiPutar(int track, {int volume = 0}) async {
    try {
      await widget.jws.playAudioTrack(track, volume: volume);
      if (mounted) {
        showAppSnackBar(context, 'Memutar ${labelTrackAudio(track)}', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal memutar track: $e', isError: true);
    }
  }

  Future<void> _pratinjauVol(int vol) async {
    if (!widget.jws.canSync) return;
    try {
      await widget.jws.setAudioVolume(vol, temporary: true);
    } catch (_) {}
  }

  Future<void> _hentikan() async {
    try {
      await widget.jws.stopAudioTrack();
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal menghentikan: $e', isError: true);
    }
  }

  Future<void> _simpan() async {
    final terbaru = widget.jws.audio.copyWith(
      imsakOffsetMin: _draft.imsakOffsetMin,
      imsakLeadMin: _draft.imsakLeadMin,
      imsakTrk: _draft.imsakTrk,
      imsakEn: _draft.imsakEn,
      imsakBeep: _draft.imsakBeep,
      sahurEn: _draft.sahurEn,
      sahurTrk: _draft.sahurTrk,
      imsakDispSec: _draft.imsakDispSec,
      sahurFlags: _draft.sahurFlags,
      imsakPreMin: _draft.imsakPreMin,
      imsakPreTrk: _draft.imsakPreTrk,
      sahurVol: _draft.sahurVol,
      imsakVol: _draft.imsakVol,
    );
    try {
      await widget.jws.saveAudioSettings(terbaru);
      if (mounted) {
        showAppSnackBar(context, 'Pengaturan Imsak & Sahur tersimpan ke ESP32', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal menyimpan: $e', isError: true);
    }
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
        final status = context.statusColors;
        final s = widget.jws.settings;
        final jadwalHariIni = PrayerCalculator.calculate(
          date: DateTime.now(),
          latitude: s.latitude,
          longitude: s.longitude,
          altitude: s.altitude,
          timezone: s.timezone,
          ihyati: s.ihyati,
          imsakOffsetMinutes: _draft.imsakOffsetMin,
          kSubuh: s.kSubuh,
        );
        final subuh = jadwalHariIni.firstWhere(
          (e) => e.name == 'Subuh',
          orElse: () => jadwalHariIni[1],
        );
        final jamImsak = _kurangiMenitJam(subuh.hour, subuh.minute, _draft.imsakOffsetMin);
        final jamPraImsak = _kurangiMenitJam(jamImsak.$1, jamImsak.$2, _draft.imsakPreMin);
        final jamSahur = _kurangiMenitJam(jamImsak.$1, jamImsak.$2, _draft.imsakLeadMin);
        final canSync = widget.jws.canSync;
        final sedangPutar = widget.jws.deviceInfo.audioState > 0;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Kartu Timeline Simulasi Waktu Nyata + Preset Cepat
                  SectionCard(
                    title: 'Simulasi Timeline Sahur → Subuh',
                    subtitle: _draft.sahurRamadhanOnly
                        ? 'Mode Khusus Bulan Ramadhan (Hijriah bulan 9)'
                        : 'Aktif setiap hari mengikuti jadwal Subuh (${_formatJamMenit(subuh.hour, subuh.minute)})',
                    trailing: StatusPill(
                      label: _draft.sahurRamadhanOnly ? 'RAMADHAN' : 'HARIAN',
                      color: _draft.sahurRamadhanOnly ? status.warning : status.success,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _KartuTahapImsak(
                              judul: 'Mulai Sahur',
                              jam: _draft.sahurEn && _draft.imsakLeadMin > 0
                                  ? _formatJamMenit(jamSahur.$1, jamSahur.$2)
                                  : 'Mati',
                              detail: _draft.sahurEn && _draft.imsakLeadMin > 0
                                  ? 'Track #${_draft.sahurTrk}'
                                  : 'Nonaktif',
                              aktif: _draft.sahurEn && _draft.imsakLeadMin > 0,
                              warna: status.info,
                            ),
                            _KartuTahapImsak(
                              judul: 'Pra-Imsak',
                              jam: _draft.imsakPreMin > 0
                                  ? _formatJamMenit(jamPraImsak.$1, jamPraImsak.$2)
                                  : 'Mati',
                              detail: _draft.imsakPreMin > 0
                                  ? (_draft.imsakPreTrk > 0
                                      ? 'Track #${_draft.imsakPreTrk}'
                                      : 'Beep 2x')
                                  : 'Nonaktif',
                              aktif: _draft.imsakPreMin > 0,
                              warna: status.warning,
                            ),
                            _KartuTahapImsak(
                              judul: 'Masuk Imsak',
                              jam: _formatJamMenit(jamImsak.$1, jamImsak.$2),
                              detail: _draft.imsakEn
                                  ? 'Track #${_draft.imsakTrk} • ${_draft.imsakDispSec}s'
                                  : 'Layar ${_draft.imsakDispSec}s',
                              aktif: _draft.imsakEn || _draft.imsakBeep,
                              warna: AppTheme.primaryAmberDark,
                            ),
                            _KartuTahapImsak(
                              judul: 'Adzan Subuh',
                              jam: _formatJamMenit(subuh.hour, subuh.minute),
                              detail: '+${_draft.imsakOffsetMin} mnt',
                              aktif: true,
                              warna: status.success,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Preset Cepat (1-Ketuk)',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ActionChip(
                              avatar: const Icon(Icons.auto_awesome_rounded, size: 16),
                              label: const Text('Ramadhan Lengkap'),
                              onPressed: () => setState(() {
                                _draft = _draft.copyWith(
                                  imsakOffsetMin: 10,
                                  sahurEn: true,
                                  imsakLeadMin: 45,
                                  sahurTrk: 1,
                                  imsakPreMin: 5,
                                  imsakPreTrk: 0,
                                  imsakEn: true,
                                  imsakTrk: 5,
                                  imsakBeep: true,
                                  imsakDispSec: 90,
                                  sahurFlags: 1 | 4, // Khusus Ramadhan + Buzzer Sahur
                                );
                              }),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.nights_stay_rounded, size: 16),
                              label: const Text('Sahur 30 Mnt (Harian)'),
                              onPressed: () => setState(() {
                                _draft = _draft.copyWith(
                                  imsakOffsetMin: 10,
                                  sahurEn: true,
                                  imsakLeadMin: 30,
                                  sahurTrk: 1,
                                  imsakPreMin: 5,
                                  imsakEn: true,
                                  imsakTrk: 5,
                                  imsakBeep: true,
                                  sahurFlags: 2 | 4, // Harian + Biarkan selesai + Buzzer
                                );
                              }),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.notifications_active_rounded, size: 16),
                              label: const Text('Imsak Saja'),
                              onPressed: () => setState(() {
                                _draft = _draft.copyWith(
                                  imsakOffsetMin: 10,
                                  sahurEn: false,
                                  imsakPreMin: 0,
                                  imsakEn: true,
                                  imsakBeep: true,
                                );
                              }),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.volume_off_rounded, size: 16),
                              label: const Text('Matikan Semua'),
                              onPressed: () => setState(() {
                                _draft = _draft.copyWith(
                                  sahurEn: false,
                                  imsakPreMin: 0,
                                  imsakEn: false,
                                  imsakBeep: false,
                                );
                              }),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. Kartu Offset Imsak, Durasi Layar & Filter Bulan Ramadhan
                  SectionCard(
                    title: 'Jadwal Imsak & Mode Ramadhan',
                    subtitle:
                        'Imsak jatuh ${_draft.imsakOffsetMin} menit sebelum Subuh • Layar notifikasi ${_draft.imsakDispSec} detik',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(child: Text('Offset Sebelum Subuh')),
                            const SizedBox(width: 8),
                            Text(
                              '${_draft.imsakOffsetMin} menit',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                        Slider(
                          value: _draft.imsakOffsetMin.clamp(5, 30).toDouble(),
                          min: 5,
                          max: 30,
                          divisions: 25,
                          label: '${_draft.imsakOffsetMin} menit',
                          onChanged: (v) =>
                              setState(() => _draft = _draft.copyWith(imsakOffsetMin: v.round())),
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final m in const [5, 10, 12, 15, 20, 30])
                              ChoiceChip(
                                label: Text('$m mnt'),
                                selected: _draft.imsakOffsetMin == m,
                                onSelected: (_) =>
                                    setState(() => _draft = _draft.copyWith(imsakOffsetMin: m)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            const Expanded(child: Text('Durasi Layar "WAKTU IMSAK"')),
                            const SizedBox(width: 8),
                            Text(
                              '${_draft.imsakDispSec} detik',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                        Slider(
                          value: _draft.imsakDispSec.clamp(15, 240).toDouble(),
                          min: 15,
                          max: 240,
                          divisions: 15,
                          label: '${_draft.imsakDispSec} detik',
                          onChanged: (v) =>
                              setState(() => _draft = _draft.copyWith(imsakDispSec: v.round())),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Aktif Khusus Bulan Ramadhan Saja'),
                          subtitle: const Text(
                            'Otomatis hanya berbunyi saat kalender Hijriah memasuki bulan Ramadhan (bulan ke-9)',
                          ),
                          value: _draft.sahurRamadhanOnly,
                          onChanged: (v) => _ubahFlag(1, v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Kartu Murotal / Bangunkan Sahur Terpisah
                  SectionCard(
                    title: 'Audio Murotal & Bangunkan Sahur',
                    subtitle: _draft.sahurEn && _draft.imsakLeadMin > 0
                        ? 'Mulai ${_draft.imsakLeadMin} mnt sebelum Imsak (${_formatJamMenit(jamSahur.$1, jamSahur.$2)})'
                        : 'Saat ini nonaktif',
                    trailing: Switch(
                      value: _draft.sahurEn,
                      onChanged: (v) => setState(() {
                        _draft = _draft.copyWith(
                          sahurEn: v,
                          imsakLeadMin: (v && _draft.imsakLeadMin == 0) ? 30 : _draft.imsakLeadMin,
                        );
                      }),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(child: Text('Mulai Sebelum Imsak')),
                            const SizedBox(width: 8),
                            Text(
                              '${_draft.imsakLeadMin} menit',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                        Slider(
                          value: _draft.imsakLeadMin.clamp(0, 60).toDouble(),
                          min: 0,
                          max: 60,
                          divisions: 12,
                          label: '${_draft.imsakLeadMin} mnt',
                          onChanged: _draft.sahurEn
                              ? (v) => setState(() => _draft = _draft.copyWith(imsakLeadMin: v.round()))
                              : null,
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final m in const [10, 15, 20, 30, 45, 60])
                              ChoiceChip(
                                label: Text('$m mnt'),
                                selected: _draft.imsakLeadMin == m,
                                onSelected: _draft.sahurEn
                                    ? (_) => setState(() => _draft = _draft.copyWith(imsakLeadMin: m))
                                    : null,
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SizedBox(
                              width: 210,
                              child: DropdownButtonFormField<int>(
                                key: ValueKey('sahur_trk_${_draft.sahurTrk}'),
                                initialValue: _draft.sahurTrk.clamp(1, 99),
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Track Khusus Sahur',
                                  isDense: true,
                                ),
                                items: List.generate(
                                  99,
                                  (i) => DropdownMenuItem(
                                    value: i + 1,
                                    child: Text(
                                      labelTrackAudio(i + 1),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _draft = _draft.copyWith(sahurTrk: v));
                                  }
                                },
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: canSync
                                  ? () => _ujiPutar(_draft.sahurTrk, volume: _draft.sahurVol)
                                  : null,
                              icon: const Icon(Icons.play_arrow_rounded, size: 18),
                              label: const Text('Uji Sahur'),
                            ),
                            if (canSync && sedangPutar)
                              OutlinedButton.icon(
                                onPressed: _hentikan,
                                icon: const Icon(Icons.stop_rounded, size: 18),
                                label: const Text('Stop'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SelectorVolumeAudio(
                          label: 'Volume Audio Sahur',
                          volume: _draft.sahurVol,
                          masterVolume: widget.jws.audio.volume,
                          onChanged: (v) => setState(() => _draft = _draft.copyWith(sahurVol: v)),
                          onLivePreview: canSync ? _pratinjauVol : null,
                          onTestPlay: canSync
                              ? () => _ujiPutar(_draft.sahurTrk, volume: _draft.sahurVol)
                              : null,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Bunyikan Buzzer 2x Saat Mulai Sahur'),
                          value: _draft.sahurBeep,
                          onChanged: (v) => _ubahFlag(4, v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Biarkan Audio Sahur Selesai Penuh'),
                          subtitle: const Text(
                            'Tidak memotong audio sahur saat masuk Imsak bila audio khusus Imsak tidak aktif',
                          ),
                          value: _draft.sahurLetFinish,
                          onChanged: (v) => _ubahFlag(2, v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 4. Kartu Peringatan Pra-Imsak & Tiba Waktu Imsak
                  SectionCard(
                    title: 'Peringatan Pra-Imsak & Saat Tiba Imsak',
                    subtitle: 'Pengingat menjelang Imsak dan sirine/audio tepat waktu Imsak',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Peringatan Menjelang Imsak (Pra-Imsak)',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final m in const [0, 3, 5, 10, 15])
                              ChoiceChip(
                                label: Text(m == 0 ? 'Mati' : '$m mnt sblm'),
                                selected: _draft.imsakPreMin == m,
                                onSelected: (_) =>
                                    setState(() => _draft = _draft.copyWith(imsakPreMin: m)),
                              ),
                          ],
                        ),
                        if (_draft.imsakPreMin > 0) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                width: 210,
                                child: DropdownButtonFormField<int>(
                                  key: ValueKey('imsak_pre_trk_${_draft.imsakPreTrk}'),
                                  initialValue: _draft.imsakPreTrk <= 99 ? _draft.imsakPreTrk : 0,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Audio Pra-Imsak',
                                    isDense: true,
                                  ),
                                  items: [
                                    const DropdownMenuItem(
                                      value: 0,
                                      child: Text('Hanya Beep Buzzer (2x)'),
                                    ),
                                    for (var i = 1; i <= 99; i++)
                                      DropdownMenuItem(
                                        value: i,
                                        child: Text(
                                          labelTrackAudio(i),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _draft = _draft.copyWith(imsakPreTrk: v));
                                    }
                                  },
                                ),
                              ),
                              if (_draft.imsakPreTrk > 0)
                                OutlinedButton.icon(
                                  onPressed: canSync
                                      ? () => _ujiPutar(
                                            _draft.imsakPreTrk,
                                            volume: _draft.imsakVol,
                                          )
                                      : null,
                                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                                  label: const Text('Uji'),
                                ),
                            ],
                          ),
                        ],
                        const Divider(height: 24),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Putar Audio Saat Tiba Waktu Imsak'),
                          subtitle: const Text('Memutar trek Imsak penuh sampai selesai'),
                          value: _draft.imsakEn,
                          onChanged: (v) => setState(() => _draft = _draft.copyWith(imsakEn: v)),
                        ),
                        if (_draft.imsakEn) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                width: 210,
                                child: DropdownButtonFormField<int>(
                                  key: ValueKey('imsak_trk_${_draft.imsakTrk}'),
                                  initialValue: _draft.imsakTrk.clamp(1, 99),
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Track Tiba Imsak',
                                    isDense: true,
                                  ),
                                  items: List.generate(
                                    99,
                                    (i) => DropdownMenuItem(
                                      value: i + 1,
                                      child: Text(
                                        labelTrackAudio(i + 1),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _draft = _draft.copyWith(imsakTrk: v));
                                    }
                                  },
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: canSync
                                    ? () => _ujiPutar(_draft.imsakTrk, volume: _draft.imsakVol)
                                    : null,
                                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                                label: const Text('Uji Imsak'),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        SelectorVolumeAudio(
                          label: 'Volume Pra-Imsak & Tiba Imsak',
                          volume: _draft.imsakVol,
                          masterVolume: widget.jws.audio.volume,
                          onChanged: (v) => setState(() => _draft = _draft.copyWith(imsakVol: v)),
                          onLivePreview: canSync ? _pratinjauVol : null,
                          onTestPlay: canSync
                              ? () => _ujiPutar(_draft.imsakTrk, volume: _draft.imsakVol)
                              : null,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Bunyikan Buzzer 3x Saat Masuk Imsak'),
                          value: _draft.imsakBeep,
                          onChanged: (v) => setState(() => _draft = _draft.copyWith(imsakBeep: v)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: (canSync && !widget.jws.isBusy) ? _simpan : null,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Simpan Pengaturan Imsak & Sahur'),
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

class _KartuTahapImsak extends StatelessWidget {
  final String judul;
  final String jam;
  final String detail;
  final bool aktif;
  final Color warna;

  const _KartuTahapImsak({
    required this.judul,
    required this.jam,
    required this.detail,
    required this.aktif,
    required this.warna,
  });

  @override
  Widget build(BuildContext context) {
    final status = context.statusColors;
    final aksen = aktif ? warna : status.textMuted;
    return Container(
      constraints: const BoxConstraints(minWidth: 118),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: aksen.withValues(alpha: aktif ? 0.12 : 0.05),
        border: Border.all(color: aksen.withValues(alpha: aktif ? 0.45 : 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            judul,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: aksen),
          ),
          const SizedBox(height: 2),
          Text(
            jam,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: aktif ? null : status.textMuted,
            ),
          ),
          Text(
            detail,
            style: TextStyle(fontSize: 11, color: status.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Sub-halaman Jadwal Audio 5 Waktu Wajib dengan pemilih tab/chip per waktu agar ringkas.
class SubHalamanAudioLimaWaktu extends StatefulWidget {
  final JwsController jws;

  const SubHalamanAudioLimaWaktu({super.key, required this.jws});

  @override
  State<SubHalamanAudioLimaWaktu> createState() => _SubHalamanAudioLimaWaktuState();
}

class _SubHalamanAudioLimaWaktuState extends State<SubHalamanAudioLimaWaktu> {
  int _sholatIdx = 0;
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

  Future<void> _simpan() async {
    final terbaru = widget.jws.audio.copyWith(prayers: _draft.prayers);
    try {
      await widget.jws.saveAudioSettings(terbaru);
      if (mounted) {
        showAppSnackBar(context, 'Jadwal audio 5 waktu sholat tersimpan', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal menyimpan: $e', isError: true);
    }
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
        final aktif = _draft.prayers[_sholatIdx];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < 5; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(JwsAudioSettings.prayerNames[i]),
                              selected: _sholatIdx == i,
                              selectedColor: AppTheme.primaryAmber,
                              onSelected: (_) => setState(() => _sholatIdx = i),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SectionCard(
                    title: 'Jadwal Audio ${JwsAudioSettings.prayerNames[_sholatIdx]}',
                    subtitle: 'Murotal Pra-Adzan -> Tarkhim -> Adzan -> Iqomah',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _BarisFaseAudio(
                          label: 'Murotal',
                          enabled: aktif.qEn,
                          track: aktif.qTrk,
                          leadMin: aktif.qLeadMin,
                          leadOptions: const [0, 5, 10, 15, 20, 30, 45, 60],
                          onToggle: (v) => _updatePrayer(
                            _sholatIdx,
                            (p) => p.copyWith(
                              qEn: v,
                              qLeadMin: (v && p.qLeadMin == 0) ? 15 : p.qLeadMin,
                            ),
                          ),
                          onTrack: (t) => _updatePrayer(_sholatIdx, (p) => p.copyWith(qTrk: t)),
                          onLeadChanged: (m) =>
                              _updatePrayer(_sholatIdx, (p) => p.copyWith(qLeadMin: m)),
                        ),
                        _BarisFaseAudio(
                          label: 'Tarkhim',
                          enabled: aktif.tEn,
                          track: aktif.tTrk,
                          leadMin: aktif.tLeadMin,
                          leadOptions: const [0, 3, 5, 10, 15, 20],
                          onToggle: (v) => _updatePrayer(
                            _sholatIdx,
                            (p) => p.copyWith(
                              tEn: v,
                              tLeadMin: (v && p.tLeadMin == 0) ? 5 : p.tLeadMin,
                            ),
                          ),
                          onTrack: (t) => _updatePrayer(_sholatIdx, (p) => p.copyWith(tTrk: t)),
                          onLeadChanged: (m) =>
                              _updatePrayer(_sholatIdx, (p) => p.copyWith(tLeadMin: m)),
                        ),
                        if (aktif.qEn &&
                            aktif.tEn &&
                            aktif.tLeadMin > 0 &&
                            aktif.qLeadMin > 0 &&
                            aktif.tLeadMin >= aktif.qLeadMin)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              'Catatan: Jeda Tarkhim sebaiknya lebih singkat dari Murotal.',
                              style: TextStyle(fontSize: 11, color: context.statusColors.warning),
                            ),
                          ),
                        _BarisFaseAudio(
                          label: 'Adzan',
                          enabled: aktif.aEn,
                          track: aktif.aTrk,
                          onToggle: (v) => _updatePrayer(_sholatIdx, (p) => p.copyWith(aEn: v)),
                          onTrack: (t) => _updatePrayer(_sholatIdx, (p) => p.copyWith(aTrk: t)),
                        ),
                        _BarisFaseAudio(
                          label: 'Iqomah',
                          enabled: aktif.iEn,
                          track: aktif.iTrk,
                          onToggle: (v) => _updatePrayer(_sholatIdx, (p) => p.copyWith(iEn: v)),
                          onTrack: (t) => _updatePrayer(_sholatIdx, (p) => p.copyWith(iTrk: t)),
                        ),
                        const Divider(height: 20),
                        SelectorVolumeAudio(
                          label: 'Volume Murotal & Tarkhim ${JwsAudioSettings.prayerNames[_sholatIdx]}',
                          volume: aktif.qVol,
                          masterVolume: widget.jws.audio.volume,
                          onChanged: (v) =>
                              _updatePrayer(_sholatIdx, (p) => p.copyWith(qVol: v)),
                          onLivePreview: widget.jws.canSync
                              ? (v) async {
                                  try {
                                    await widget.jws.setAudioVolume(v, temporary: true);
                                  } catch (_) {}
                                }
                              : null,
                          onTestPlay: widget.jws.canSync
                              ? () async {
                                  try {
                                    await widget.jws.playAudioTrack(
                                      aktif.qEn ? aktif.qTrk : aktif.tTrk,
                                      volume: aktif.qVol,
                                    );
                                  } catch (_) {}
                                }
                              : null,
                          testPlayLabel: 'Uji Qori',
                        ),
                        const SizedBox(height: 8),
                        SelectorVolumeAudio(
                          label: 'Volume Adzan & Iqomah ${JwsAudioSettings.prayerNames[_sholatIdx]}',
                          volume: aktif.aVol,
                          masterVolume: widget.jws.audio.volume,
                          onChanged: (v) =>
                              _updatePrayer(_sholatIdx, (p) => p.copyWith(aVol: v)),
                          onLivePreview: widget.jws.canSync
                              ? (v) async {
                                  try {
                                    await widget.jws.setAudioVolume(v, temporary: true);
                                  } catch (_) {}
                                }
                              : null,
                          onTestPlay: widget.jws.canSync
                              ? () async {
                                  try {
                                    await widget.jws.playAudioTrack(
                                      aktif.aTrk,
                                      volume: aktif.aVol,
                                    );
                                  } catch (_) {}
                                }
                              : null,
                          testPlayLabel: 'Uji Adzan',
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () {
                              setState(() {
                                _draft = _draft.copyWith(
                                  prayers: _draft.prayers
                                      .map((p) => p.copyWith(qVol: aktif.qVol, aVol: aktif.aVol))
                                      .toList(),
                                );
                              });
                              showAppSnackBar(
                                context,
                                'Volume ${JwsAudioSettings.prayerNames[_sholatIdx]} diterapkan ke seluruh 5 waktu',
                                isSuccess: true,
                              );
                            },
                            icon: const Icon(Icons.copy_all_rounded, size: 18),
                            label: const Text('Samakan Volume ke Semua 5 Waktu'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const ValueKey('save_all_audio_btn'),
                    onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _simpan : null,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Simpan Audio 5 Waktu'),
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

/// Sub-halaman pengaturan Amplifier Relay, Buzzer & Mode Malam Audio.
class SubHalamanRelayMalam extends StatefulWidget {
  final JwsController jws;

  const SubHalamanRelayMalam({super.key, required this.jws});

  @override
  State<SubHalamanRelayMalam> createState() => _SubHalamanRelayMalamState();
}

class _SubHalamanRelayMalamState extends State<SubHalamanRelayMalam> {
  late JwsAudioSettings _draft;
  JwsAudioSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _draft = widget.jws.audio;
    _lastSynced = widget.jws.audio;
  }

  Future<void> _simpan() async {
    final terbaru = widget.jws.audio.copyWith(
      relayWarmupDs: _draft.relayWarmupDs,
      dndNight: _draft.dndNight,
      aBeep: _draft.aBeep,
      iBeep: _draft.iBeep,
      sunnahBeep: _draft.sunnahBeep,
      nightVol: _draft.nightVol,
      audioFlags: _draft.audioFlags,
      eq: _draft.eq,
    );
    try {
      await widget.jws.saveAudioSettings(terbaru);
      if (mounted) {
        showAppSnackBar(context, 'Pengaturan Amplifier & Mode Malam tersimpan', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal menyimpan: $e', isError: true);
    }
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
        final info = widget.jws.deviceInfo;
        final relayPin = widget.jws.settings.pins.relay;
        final relayModeLabel = relayPin == -1
            ? 'Otomatis lewat pin BUSY DFPlayer (nyala saat MP3 aktif)'
            : 'Dikendalikan langsung lewat GPIO $relayPin + otomatis saat MP3';
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: 'Amplifier Relay, Buzzer & Mode Malam Audio',
                    subtitle: 'Jeda pemanasan speaker agar kata pertama tidak terpotong',
                    trailing: StatusPill(
                      label: info.relayOn ? 'Relay NYALA' : 'Relay MATI',
                      color: info.relayOn ? context.statusColors.success : context.statusColors.textMuted,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: context.statusColors.border),
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Text(relayModeLabel, style: const TextStyle(fontSize: 12.5)),
                              FilledButton.tonalIcon(
                                onPressed: widget.jws.canSync
                                    ? () async {
                                        try {
                                          await widget.jws.setRelayTest(!info.relayOn);
                                        } catch (e) {
                                          if (context.mounted) {
                                            showAppSnackBar(
                                              context,
                                              'Gagal uji relay: $e',
                                              isError: true,
                                            );
                                          }
                                        }
                                      }
                                    : null,
                                icon: Icon(
                                  info.relayOn ? Icons.power_off_rounded : Icons.power_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  info.relayOn
                                      ? 'Matikan Relay'
                                      : (relayPin == -1
                                          ? 'Tes Relay (Putar MP3 #1)'
                                          : 'Tes Relay Nyala'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        DropdownButtonFormField<int>(
                          key: ValueKey('warmup_${_draft.relayWarmupDs}'),
                          initialValue: const [0, 5, 10, 15, 20, 30, 50]
                                  .contains(_draft.relayWarmupDs)
                              ? _draft.relayWarmupDs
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
                            DropdownMenuItem(
                              value: 15,
                              child: Text('1500 ms (1.5 Detik • Standar)'),
                            ),
                            DropdownMenuItem(value: 20, child: Text('2000 ms (2 Detik)')),
                            DropdownMenuItem(value: 30, child: Text('3000 ms (3 Detik)')),
                            DropdownMenuItem(value: 50, child: Text('5000 ms (5 Detik)')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _draft = _draft.copyWith(relayWarmupDs: v));
                            }
                          },
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Senyap Alarm & Jadwal Saat Mode Malam Aktif'),
                          subtitle: const Text('Imsak & Subuh tetap berjalan'),
                          value: _draft.dndNight,
                          onChanged: (v) => setState(() => _draft = _draft.copyWith(dndNight: v)),
                        ),
                        const SizedBox(height: 8),
                        SelectorVolumeAudio(
                          label: 'Volume Audio Saat Mode Malam',
                          volume: _draft.nightVol,
                          masterVolume: widget.jws.audio.volume,
                          zeroLabel: 'Ikut Normal',
                          onChanged: (v) => setState(() => _draft = _draft.copyWith(nightVol: v)),
                          onLivePreview: widget.jws.canSync
                              ? (v) async {
                                  try {
                                    await widget.jws.setAudioVolume(v, temporary: true);
                                  } catch (_) {}
                                }
                              : null,
                        ),
                        if (_draft.nightVol > 0) ...[
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text('Paksa Pakai Volume Malam'),
                            subtitle: const Text(
                              'Mati: hanya membatasi batas atas • Nyala: paksa volume ini selama malam',
                            ),
                            value: _draft.nightForceVol,
                            onChanged: (v) => setState(() {
                              _draft = _draft.copyWith(
                                audioFlags: v ? (_draft.audioFlags | 4) : (_draft.audioFlags & ~4),
                              );
                            }),
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text('Adzan Malam Tetap Volume Normal/Penuh'),
                            value: _draft.nightAdzanFull,
                            onChanged: (v) => setState(() {
                              _draft = _draft.copyWith(
                                audioFlags: v ? (_draft.audioFlags | 2) : (_draft.audioFlags & ~2),
                              );
                            }),
                          ),
                        ],
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Soft-Start Fade-In Saat Memutar'),
                          subtitle: const Text('Naikkan volume bertahap 3 langkah agar tidak mengejutkan'),
                          value: _draft.softStart,
                          onChanged: (v) => setState(() {
                            _draft = _draft.copyWith(
                              audioFlags: v ? (_draft.audioFlags | 1) : (_draft.audioFlags & ~1),
                            );
                          }),
                        ),
                        const SizedBox(height: 6),
                        SelectorEqualizerAudio(
                          eq: _draft.eq,
                          onSelected: (nextEq) async {
                            setState(() => _draft = _draft.copyWith(eq: nextEq));
                            if (widget.jws.canSync) {
                              try {
                                await widget.jws.setAudioEq(nextEq);
                              } catch (_) {}
                            }
                          },
                        ),
                        const Divider(height: 20),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Buzzer Notifikasi Saat Adzan'),
                          subtitle: Text(
                            'Lama tampilan ${_draft.adzanDurMin} mnt • Alarm beep ${_draft.adzanBeepSec} dtk (ubah di Durasi Adzan & Iqomah)',
                          ),
                          value: _draft.aBeep,
                          onChanged: (v) => setState(() => _draft = _draft.copyWith(aBeep: v)),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Buzzer Peringatan Akhir Iqomah'),
                          value: _draft.iBeep,
                          onChanged: (v) => setState(() => _draft = _draft.copyWith(iBeep: v)),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            FilterChip(
                              label: const Text('Beep Waktu Terbit'),
                              selected: (_draft.sunnahBeep & 1) != 0,
                              onSelected: (v) => setState(() {
                                _draft = _draft.copyWith(
                                  sunnahBeep:
                                      v ? (_draft.sunnahBeep | 1) : (_draft.sunnahBeep & ~1),
                                );
                              }),
                            ),
                            FilterChip(
                              label: const Text('Beep Waktu Dhuha'),
                              selected: (_draft.sunnahBeep & 2) != 0,
                              onSelected: (v) => setState(() {
                                _draft = _draft.copyWith(
                                  sunnahBeep:
                                      v ? (_draft.sunnahBeep | 2) : (_draft.sunnahBeep & ~2),
                                );
                              }),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _simpan : null,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Simpan Amplifier & Mode Malam'),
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

class _BarisFaseAudio extends StatelessWidget {
  final String label;
  final bool enabled;
  final int track;
  final int? leadMin;
  final List<int>? leadOptions;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int> onTrack;
  final ValueChanged<int>? onLeadChanged;

  const _BarisFaseAudio({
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
                  value: track.clamp(1, 99),
                  items: List.generate(
                    99,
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
                        child: Text(
                          m == 0 ? 'Otomatis Nonaktif (0 menit)' : '$m Menit Sebelum Adzan',
                        ),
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
