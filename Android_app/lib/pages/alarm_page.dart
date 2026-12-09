import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/audio_controls_widgets.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';
import 'audio_subpages.dart';

/// Daftar preset alarm/jadwal masjid siap-pakai untuk fitur Generate Cepat.
const List<JwsCustomAlarm> _kPresetAlarmMasjid = [
  JwsCustomAlarm(name: 'Bangun Tahajud', hour: 3, minute: 0, track: 1, enabled: true, daysMask: 0x7F, durationMin: 0),
  JwsCustomAlarm(name: 'Murotal Pagi', hour: 6, minute: 0, track: 1, enabled: true, daysMask: 0x7F, durationMin: 0),
  JwsCustomAlarm(name: 'Pengingat Dhuha', hour: 7, minute: 30, track: 2, enabled: true, daysMask: 0x7F, durationMin: 0),
  JwsCustomAlarm(name: 'Persiapan Jum\'at', hour: 11, minute: 0, track: 1, enabled: true, daysMask: 0x20, durationMin: 0),
  JwsCustomAlarm(name: 'Pengajian Ba\'da Maghrib', hour: 18, minute: 30, track: 1, enabled: true, daysMask: 0x7F, durationMin: 0),
  JwsCustomAlarm(name: 'Sholawat Malam Jum\'at', hour: 19, minute: 30, track: 2, enabled: true, daysMask: 0x10, durationMin: 0),
];

/// Halaman Alarm & Jadwal Audio Dinamis (tambah, namai, edit, hapus, generate preset, & putar penuh).
class AlarmPage extends StatefulWidget {
  final JwsController jws;

  const AlarmPage({super.key, required this.jws});

  @override
  State<AlarmPage> createState() => _AlarmPageState();
}

class _AlarmPageState extends State<AlarmPage> {
  late List<JwsCustomAlarm> _alarms;
  JwsAudioSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _alarms = List<JwsCustomAlarm>.from(widget.jws.audio.alarms);
    _lastSynced = widget.jws.audio;
  }

  Future<void> _simpanKePerangkat() async {
    final terbaru = widget.jws.audio.copyWith(alarms: List<JwsCustomAlarm>.from(_alarms));
    try {
      await widget.jws.saveAudioSettings(terbaru);
      if (mounted) {
        showAppSnackBar(
          context,
          '${_alarms.length} kartu alarm & jadwal tersimpan ke ESP32',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal menyimpan: $e', isError: true);
    }
  }

  Future<void> _pilihJamKartu(int index) async {
    final cur = _alarms[index];
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: cur.hour, minute: cur.minute),
    );
    if (picked == null) return;
    setState(() {
      _alarms[index] = cur.copyWith(hour: picked.hour, minute: picked.minute);
    });
  }

  Future<void> _bukaEditorKartu({int? editIndex}) async {
    final isBaru = editIndex == null;
    if (isBaru && _alarms.length >= JwsAudioSettings.maxCustomAlarms) {
      showAppSnackBar(
        context,
        'Maksimal ${JwsAudioSettings.maxCustomAlarms} kartu alarm tercapai. Hapus salah satu dulu.',
        isError: true,
      );
      return;
    }
    final awal = isBaru
        ? JwsCustomAlarm(
            name: 'Alarm ${_alarms.length + 1}',
            hour: 6,
            minute: 0,
            track: 1,
            enabled: true,
            daysMask: 0x7F,
            durationMin: 0,
          )
        : _alarms[editIndex];

    final hasil = await showModalBottomSheet<JwsCustomAlarm>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _EditorKartuAlarmSheet(
        awal: awal,
        judulSheet: isBaru ? 'Tambah Kartu Alarm / Jadwal' : 'Edit Kartu Alarm / Jadwal',
        canTest: widget.jws.canSync,
        masterVolume: widget.jws.audio.volume,
        onLivePreviewVol: (vol) async {
          if (!widget.jws.canSync) return;
          try {
            await widget.jws.setAudioVolume(vol, temporary: true);
          } catch (_) {}
        },
        onTestPlay: (trk, vol) async {
          try {
            await widget.jws.playAudioTrack(trk, volume: vol);
          } catch (_) {}
        },
      ),
    );
    if (hasil == null || !mounted) return;
    setState(() {
      if (isBaru) {
        _alarms.add(hasil);
      } else {
        _alarms[editIndex] = hasil;
      }
    });
  }

  Future<void> _bukaGeneratorPreset() async {
    final sisaSlot = JwsAudioSettings.maxCustomAlarms - _alarms.length;
    if (sisaSlot <= 0) {
      showAppSnackBar(
        context,
        'Slot alarm sudah penuh (${JwsAudioSettings.maxCustomAlarms}/${JwsAudioSettings.maxCustomAlarms}). Hapus kartu dulu untuk generate baru.',
        isError: true,
      );
      return;
    }
    final terpilih = await showModalBottomSheet<List<JwsCustomAlarm>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _GeneratorPresetSheet(sisaSlot: sisaSlot),
    );
    if (terpilih == null || terpilih.isEmpty || !mounted) return;
    setState(() {
      final muat = JwsAudioSettings.maxCustomAlarms - _alarms.length;
      _alarms.addAll(terpilih.take(muat));
    });
    showAppSnackBar(
      context,
      '${terpilih.length} kartu alarm berhasil di-generate. Tekan Simpan untuk kirim ke ESP32.',
      isSuccess: true,
    );
  }

  void _hapusKartu(int index) {
    final terhapus = _alarms[index];
    setState(() => _alarms.removeAt(index));
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Kartu "${terhapus.name}" dihapus'),
        action: SnackBarAction(
          label: 'Urungkan',
          onPressed: () {
            if (!mounted) return;
            setState(() {
              final pos = index.clamp(0, _alarms.length);
              _alarms.insert(pos, terhapus);
            });
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        if (!identical(_lastSynced, widget.jws.audio)) {
          _lastSynced = widget.jws.audio;
          _alarms = List<JwsCustomAlarm>.from(widget.jws.audio.alarms);
        }
        final buzzer = widget.jws.settings.buzzer;
        final status = context.statusColors;
        final aktifCount = _alarms.where((a) => a.enabled).length;
        final canSync = widget.jws.canSync;
        final sedangPutar = widget.jws.deviceInfo.audioState > 0;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header ringkas + tombol Tambah & Generate Preset
                  SectionCard(
                    title: 'Daftar Kartu Alarm & Jadwal Audio',
                    subtitle:
                        '$aktifCount dari ${_alarms.length} kartu aktif (maks ${JwsAudioSettings.maxCustomAlarms}) • Default memutar MP3 penuh sampai selesai',
                    trailing: StatusPill(
                      label: '${_alarms.length}/${JwsAudioSettings.maxCustomAlarms}',
                      color: aktifCount > 0 ? status.success : status.textMuted,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _alarms.length < JwsAudioSettings.maxCustomAlarms
                              ? () => _bukaEditorKartu()
                              : null,
                          icon: const Icon(Icons.add_alarm_rounded, size: 18),
                          label: const Text('Tambah Kartu'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: _alarms.length < JwsAudioSettings.maxCustomAlarms
                              ? _bukaGeneratorPreset
                              : null,
                          icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                          label: const Text('Generate Preset'),
                        ),
                        if (canSync && sedangPutar)
                          OutlinedButton.icon(
                            onPressed: () async {
                              try {
                                await widget.jws.stopAudioTrack();
                              } catch (e) {
                                if (context.mounted) {
                                  showAppSnackBar(context, 'Gagal hentikan: $e', isError: true);
                                }
                              }
                            },
                            icon: const Icon(Icons.stop_circle_outlined, size: 18),
                            label: const Text('Hentikan Audio'),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (_alarms.isEmpty)
                    SectionCard(
                      title: 'Belum Ada Kartu Alarm',
                      subtitle: 'Tambah kartu manual atau generate preset kegiatan masjid di atas.',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: () => _bukaEditorKartu(),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Buat Alarm Pertama'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _bukaGeneratorPreset,
                            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                            label: const Text('Generate Preset Masjid'),
                          ),
                        ],
                      ),
                    )
                  else
                    for (int i = 0; i < _alarms.length; i++) ...[
                      _KartuAlarmDinamis(
                        key: ValueKey('alarm_card_${i}_${_alarms[i].name}_${_alarms[i].track}'),
                        alarm: _alarms[i],
                        canTest: canSync,
                        onToggle: (v) => setState(() => _alarms[i] = _alarms[i].copyWith(enabled: v)),
                        onPickTime: () => _pilihJamKartu(i),
                        onTrackChanged: (t) => setState(() => _alarms[i] = _alarms[i].copyWith(track: t)),
                        onEdit: () => _bukaEditorKartu(editIndex: i),
                        onDelete: () => _hapusKartu(i),
                        onTestPlay: () async {
                          try {
                            await widget.jws.playAudioTrack(
                              _alarms[i].track,
                              volume: _alarms[i].volume,
                            );
                            if (context.mounted) {
                              showAppSnackBar(
                                context,
                                'Memutar ${_alarms[i].name} (${labelTrackAudio(_alarms[i].track)})',
                                isSuccess: true,
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              showAppSnackBar(context, 'Gagal putar: $e', isError: true);
                            }
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                    ],

                  SectionCard(
                    title: 'Buzzer Notifikasi Perangkat',
                    subtitle: 'Suara beep perangkat saat perintah diterima atau Iqomah',
                    trailing: Switch(
                      value: buzzer,
                      onChanged: canSync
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
                      onPressed: canSync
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
                    onPressed: (canSync && !widget.jws.isBusy) ? _simpanKePerangkat : null,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Simpan Semua Alarm & Jadwal ke ESP32'),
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

class _KartuAlarmDinamis extends StatelessWidget {
  final JwsCustomAlarm alarm;
  final bool canTest;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickTime;
  final ValueChanged<int> onTrackChanged;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onTestPlay;

  const _KartuAlarmDinamis({
    super.key,
    required this.alarm,
    required this.canTest,
    required this.onToggle,
    required this.onPickTime,
    required this.onTrackChanged,
    required this.onEdit,
    required this.onDelete,
    required this.onTestPlay,
  });

  @override
  Widget build(BuildContext context) {
    final status = context.statusColors;
    return SectionCard(
      title: alarm.name,
      subtitle: '${alarm.hariLabel} • ${alarm.durasiLabel}',
      trailing: Switch(value: alarm.enabled, onChanged: onToggle),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusPill(
                label: alarm.hariLabel,
                color: alarm.enabled ? status.info : status.textMuted,
              ),
              StatusPill(
                label: alarm.durasiLabel,
                color: alarm.playUntilFinished ? status.success : status.warning,
              ),
              StatusPill(
                label: alarm.volumeLabel,
                color: alarm.volume > 0 ? AppTheme.primaryAmberDark : status.textMuted,
              ),
            ],
          ),
          const SizedBox(height: 10),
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
                      border: Border.all(color: status.border),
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
                              alarm.jamLabel,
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
                  key: ValueKey('al_trk_${alarm.name}_${alarm.track}'),
                  initialValue: alarm.track.clamp(1, 99),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Track MP3', isDense: true),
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
                    if (v != null) onTrackChanged(v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: canTest ? onTestPlay : null,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('Uji Putar'),
              ),
              OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
              OutlinedButton.icon(
                onPressed: onDelete,
                style: OutlinedButton.styleFrom(foregroundColor: status.danger),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Hapus'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EditorKartuAlarmSheet extends StatefulWidget {
  final JwsCustomAlarm awal;
  final String judulSheet;
  final bool canTest;
  final int masterVolume;
  final Future<void> Function(int volume) onLivePreviewVol;
  final Future<void> Function(int track, int volume) onTestPlay;

  const _EditorKartuAlarmSheet({
    required this.awal,
    required this.judulSheet,
    required this.canTest,
    required this.masterVolume,
    required this.onLivePreviewVol,
    required this.onTestPlay,
  });

  @override
  State<_EditorKartuAlarmSheet> createState() => _EditorKartuAlarmSheetState();
}

class _EditorKartuAlarmSheetState extends State<_EditorKartuAlarmSheet> {
  late final TextEditingController _namaCtrl;
  late int _hour;
  late int _minute;
  late int _track;
  late bool _enabled;
  late int _daysMask;
  late bool _putarPenuh;
  late int _durMin;
  late int _volume;

  @override
  void initState() {
    super.initState();
    _namaCtrl = TextEditingController(text: widget.awal.name);
    _hour = widget.awal.hour;
    _minute = widget.awal.minute;
    _track = widget.awal.track;
    _enabled = widget.awal.enabled;
    _daysMask = widget.awal.daysMask;
    _putarPenuh = widget.awal.playUntilFinished;
    _durMin = widget.awal.durationMin > 0 ? widget.awal.durationMin : 15;
    _volume = widget.awal.volume.clamp(0, 30);
  }

  @override
  void dispose() {
    _namaCtrl.dispose();
    super.dispose();
  }

  void _toggleHari(int bitIdx) {
    final next = _daysMask ^ (1 << bitIdx);
    if ((next & 0x7F) == 0) return; // Minimal 1 hari tetap dipilih
    setState(() => _daysMask = next & 0x7F);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final jamStr =
        '${_hour.toString().padLeft(2, '0')}:${_minute.toString().padLeft(2, '0')}';

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.judulSheet,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _namaCtrl,
            maxLength: 27,
            decoration: const InputDecoration(
              labelText: 'Nama / Keperluan Alarm',
              hintText: 'Mis. Pengajian Ibu-ibu, Tahajud, Murotal Pagi',
              prefixIcon: Icon(Icons.label_outline_rounded),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final p = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: _hour, minute: _minute),
                    );
                    if (p != null) setState(() { _hour = p.hour; _minute = p.minute; });
                  },
                  icon: const Icon(Icons.access_time_rounded),
                  label: Text('Jam $jamStr'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int>(
                  key: ValueKey('ed_trk_$_track'),
                  initialValue: _track.clamp(1, 99),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Track MP3', isDense: true),
                  items: List.generate(
                    99,
                    (i) => DropdownMenuItem(
                      value: i + 1,
                      child: Text(labelTrackAudio(i + 1), overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  onChanged: (v) {
                    if (v != null) setState(() => _track = v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SelectorVolumeAudio(
            label: 'Volume Kartu Alarm',
            volume: _volume,
            masterVolume: widget.masterVolume,
            onChanged: (v) => setState(() => _volume = v),
            onLivePreview: widget.canTest ? widget.onLivePreviewVol : null,
            onTestPlay: widget.canTest ? () => widget.onTestPlay(_track, _volume) : null,
            testPlayLabel: 'Uji #$_track',
          ),
          const SizedBox(height: 8),
          Text(
            'Hari Aktif',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (int i = 0; i < 7; i++)
                FilterChip(
                  label: Text(JwsCustomAlarm.namaHariSingkat[i]),
                  selected: (_daysMask & (1 << i)) != 0,
                  onSelected: (_) => _toggleHari(i),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ActionChip(
                label: const Text('Setiap Hari'),
                onPressed: () => setState(() => _daysMask = 0x7F),
              ),
              ActionChip(
                label: const Text('Sen–Jum'),
                onPressed: () => setState(() => _daysMask = 0x3E),
              ),
              ActionChip(
                label: const Text('Khusus Jum\'at'),
                onPressed: () => setState(() => _daysMask = 0x20),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Putar Audio Sampai Selesai Penuh'),
            subtitle: Text(
              _putarPenuh
                  ? 'MP3 berputar utuh dari awal hingga habis tanpa dipotong waktu'
                  : 'Audio dihentikan otomatis setelah $_durMin menit',
            ),
            value: _putarPenuh,
            onChanged: (v) => setState(() => _putarPenuh = v),
          ),
          if (!_putarPenuh) ...[
            Row(
              children: [
                const Expanded(child: Text('Batas Durasi Maksimal')),
                const SizedBox(width: 8),
                Text('$_durMin menit', style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
            Slider(
              value: _durMin.clamp(1, 180).toDouble(),
              min: 1,
              max: 180,
              divisions: 35,
              label: '$_durMin menit',
              onChanged: (v) => setState(() => _durMin = v.round()),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              final bersih = _namaCtrl.text.replaceAll('|', ' ').trim();
              Navigator.of(context).pop(
                JwsCustomAlarm(
                  name: bersih.isEmpty ? 'Alarm' : bersih,
                  hour: _hour,
                  minute: _minute,
                  track: _track,
                  enabled: _enabled,
                  daysMask: _daysMask,
                  durationMin: _putarPenuh ? 0 : _durMin,
                  volume: _volume,
                ),
              );
            },
            icon: const Icon(Icons.check_rounded),
            label: const Text('Terapkan Kartu Alarm'),
          ),
        ],
      ),
    );
  }
}

class _GeneratorPresetSheet extends StatefulWidget {
  final int sisaSlot;

  const _GeneratorPresetSheet({required this.sisaSlot});

  @override
  State<_GeneratorPresetSheet> createState() => _GeneratorPresetSheetState();
}

class _GeneratorPresetSheetState extends State<_GeneratorPresetSheet> {
  final Set<int> _terpilih = {0, 1};

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Generate Preset Alarm Masjid',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Pilih maksimal ${widget.sisaSlot} preset. Semua preset memakai mode Putar Sampai Selesai.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < _kPresetAlarmMasjid.length; i++)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _terpilih.contains(i),
              title: Text(_kPresetAlarmMasjid[i].name),
              subtitle: Text(
                '${_kPresetAlarmMasjid[i].jamLabel} • ${_kPresetAlarmMasjid[i].hariLabel} • Track #${_kPresetAlarmMasjid[i].track} • ${_kPresetAlarmMasjid[i].durasiLabel}',
              ),
              onChanged: (v) {
                setState(() {
                  if (v == true) {
                    if (_terpilih.length < widget.sisaSlot) _terpilih.add(i);
                  } else {
                    _terpilih.remove(i);
                  }
                });
              },
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _terpilih.isEmpty
                ? null
                : () {
                    final hasil = [
                      for (final idx in _terpilih.toList()..sort()) _kPresetAlarmMasjid[idx],
                    ];
                    Navigator.of(context).pop(hasil);
                  },
            icon: const Icon(Icons.auto_awesome_rounded),
            label: Text('Generate ${_terpilih.length} Kartu Terpilih'),
          ),
        ],
      ),
    );
  }
}
