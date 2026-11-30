import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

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
      _ => '${n.toString().padLeft(3, '0')} - Track Audio $n',
    };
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
        showAppSnackBar(context, 'Jadwal audio & volume tersimpan ke EEPROM', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal menyimpan audio: $e', isError: true);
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
        final vol = _pendingVol ?? _draft.volume.toDouble();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SectionCard(
              title: 'Pemutar Audio Manual (DFPlayer Mini)',
              subtitle: trackLabel(_selectedTrack),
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
                            ? () {
                                setState(() {
                                  _selectedTrack = _selectedTrack <= 1 ? 20 : _selectedTrack - 1;
                                });
                              }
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
                        label: const Text('Stop'),
                      ),
                      IconButton.outlined(
                        onPressed: widget.jws.canSync
                            ? () {
                                setState(() {
                                  _selectedTrack = _selectedTrack >= 20 ? 1 : _selectedTrack + 1;
                                });
                              }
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
            SectionCard(
              title: 'Jadwal Audio Otomatis per Waktu Sholat',
              subtitle: 'Qori -> Tarkhim -> Adzan -> Iqomah (tersimpan ke /api/audio)',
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
                            label: 'Qori',
                            enabled: _draft.prayers[i].qEn,
                            track: _draft.prayers[i].qTrk,
                            onToggle: (v) => _updatePrayer(i, (p) => p.copyWith(qEn: v)),
                            onTrack: (t) => _updatePrayer(i, (p) => p.copyWith(qTrk: t)),
                          ),
                          _PhaseRow(
                            label: 'Tarkhim',
                            enabled: _draft.prayers[i].tEn,
                            track: _draft.prayers[i].tTrk,
                            onToggle: (v) => _updatePrayer(i, (p) => p.copyWith(tEn: v)),
                            onTrack: (t) => _updatePrayer(i, (p) => p.copyWith(tTrk: t)),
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
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _saveAudio : null,
                      icon: const Icon(Icons.save_rounded),
                      label: const Text('Simpan Konfigurasi Audio'),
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

class _PhaseRow extends StatelessWidget {
  final String label;
  final bool enabled;
  final int track;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int> onTrack;

  const _PhaseRow({
    required this.label,
    required this.enabled,
    required this.track,
    required this.onToggle,
    required this.onTrack,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 68, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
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
            onChanged: enabled ? (v) { if (v != null) onTrack(v); } : null,
          ),
        ),
      ],
    );
  }
}
