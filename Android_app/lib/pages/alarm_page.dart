import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class AlarmPage extends StatefulWidget {
  final JwsController jws;

  const AlarmPage({super.key, required this.jws});

  @override
  State<AlarmPage> createState() => _AlarmPageState();
}

class _AlarmPageState extends State<AlarmPage> {
  late JwsAudioSettings _draft;
  JwsAudioSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _draft = widget.jws.audio;
    _lastSynced = widget.jws.audio;
  }

  Future<void> _pickTime({required bool isAlarm}) async {
    final init = TimeOfDay(
      hour: isAlarm ? _draft.alH : _draft.scH,
      minute: isAlarm ? _draft.alM : _draft.scM,
    );
    final picked = await showTimePicker(context: context, initialTime: init);
    if (picked == null) return;
    setState(() {
      _draft = isAlarm
          ? _draft.copyWith(alH: picked.hour, alM: picked.minute)
          : _draft.copyWith(scH: picked.hour, scM: picked.minute);
    });
  }

  Future<void> _save() async {
    try {
      await widget.jws.saveAudioSettings(_draft);
      if (mounted) {
        showAppSnackBar(context, 'Alarm & jadwal audio tersimpan ke ESP32', isSuccess: true);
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
        final buzzer = widget.jws.settings.buzzer;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _ScheduleCard(
              title: 'Alarm Harian',
              subtitle: 'Berbunyi setiap hari pada jam yang ditentukan',
              enabled: _draft.alEn,
              hour: _draft.alH,
              minute: _draft.alM,
              track: _draft.alTrk,
              canTest: widget.jws.canSync,
              onToggle: (v) => setState(() => _draft = _draft.copyWith(alEn: v)),
              onPickTime: () => _pickTime(isAlarm: true),
              onTrackChanged: (t) => setState(() => _draft = _draft.copyWith(alTrk: t)),
              onTestPlay: () async {
                try {
                  await widget.jws.playAudioTrack(_draft.alTrk);
                } catch (e) {
                  if (context.mounted) showAppSnackBar(context, 'Gagal putar: $e', isError: true);
                }
              },
            ),
            const SizedBox(height: 14),
            _ScheduleCard(
              title: 'Jadwal Audio Otomatis',
              subtitle: 'Pemutaran murottal / pengumuman terjadwal harian',
              enabled: _draft.scEn,
              hour: _draft.scH,
              minute: _draft.scM,
              track: _draft.scTrk,
              canTest: widget.jws.canSync,
              onToggle: (v) => setState(() => _draft = _draft.copyWith(scEn: v)),
              onPickTime: () => _pickTime(isAlarm: false),
              onTrackChanged: (t) => setState(() => _draft = _draft.copyWith(scTrk: t)),
              onTestPlay: () async {
                try {
                  await widget.jws.playAudioTrack(_draft.scTrk);
                } catch (e) {
                  if (context.mounted) showAppSnackBar(context, 'Gagal putar: $e', isError: true);
                }
              },
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'Buzzer Notifikasi Perangkat',
              subtitle: 'Suara beep perangkat saat perintah diterima atau Iqomah',
              trailing: Switch(
                value: buzzer,
                onChanged: widget.jws.canSync
                    ? (v) async {
                        try {
                          await widget.jws.setBuzzer(v);
                          if (context.mounted) {
                            showAppSnackBar(
                              context,
                              'Buzzer ${v ? "diaktifkan" : "dinonaktifkan"}',
                              isSuccess: true,
                            );
                          }
                        } catch (e) {
                          if (context.mounted) showAppSnackBar(context, 'Gagal: $e', isError: true);
                        }
                      }
                    : null,
              ),
              child: OutlinedButton.icon(
                onPressed: widget.jws.canSync
                    ? () async {
                        try {
                          await widget.jws.beepTest(1);
                        } catch (e) {
                          if (context.mounted) showAppSnackBar(context, 'Gagal: $e', isError: true);
                        }
                      }
                    : null,
                icon: const Icon(Icons.volume_up_outlined, size: 18),
                label: const Text('Tes Bunyi Buzzer'),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _save : null,
              icon: const Icon(Icons.save_rounded),
              label: const Text('Simpan Alarm & Jadwal'),
            ),
          ],
        );
      },
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool enabled;
  final int hour;
  final int minute;
  final int track;
  final bool canTest;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickTime;
  final ValueChanged<int> onTrackChanged;
  final VoidCallback onTestPlay;

  const _ScheduleCard({
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.hour,
    required this.minute,
    required this.track,
    required this.canTest,
    required this.onToggle,
    required this.onPickTime,
    required this.onTrackChanged,
    required this.onTestPlay,
  });

  @override
  Widget build(BuildContext context) {
    final timeStr = '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

    return SectionCard(
      title: title,
      subtitle: subtitle,
      trailing: Switch(value: enabled, onChanged: onToggle),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onPickTime,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: context.statusColors.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.access_time_rounded, color: AppTheme.primaryAmberDark),
                        const SizedBox(width: 6),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              timeStr,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int>(
                  key: ValueKey('alarm_trk_${title}_${track.clamp(1, 20)}'),
                  initialValue: track.clamp(1, 20),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Track'),
                  items: List.generate(
                    20,
                    (i) => DropdownMenuItem(
                      value: i + 1,
                      child: Text('Track ${i + 1}', overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  onChanged: (v) {
                    if (v != null) onTrackChanged(v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: canTest ? onTestPlay : null,
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Uji Putar Track'),
            ),
          ),
        ],
      ),
    );
  }
}
