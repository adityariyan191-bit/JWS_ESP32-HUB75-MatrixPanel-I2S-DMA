import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';

class IqomahPage extends StatefulWidget {
  final JwsController jws;

  const IqomahPage({super.key, required this.jws});

  @override
  State<IqomahPage> createState() => _IqomahPageState();
}

class _IqomahPageState extends State<IqomahPage> {
  static const List<(String, int)> _defaults = [
    ('Subuh', 15),
    ('Dzuhur', 10),
    ('Ashar', 10),
    ('Maghrib', 7),
    ('Isya', 10),
  ];

  late List<bool> _enabled;
  late List<int> _minutes;
  late int _adzanDurMin;
  late int _adzanBeepSec;
  late bool _adzanBeepEn;
  JwsSettings? _lastSynced;
  JwsAudioSettings? _lastSyncedAudio;

  @override
  void initState() {
    super.initState();
    _loadFromSettings(widget.jws.settings);
    _loadFromAudio(widget.jws.audio);
  }

  void _loadFromSettings(JwsSettings s) {
    _lastSynced = s;
    final vals = [s.iqomSubuh, s.iqomDzuhur, s.iqomAshar, s.iqomMaghrib, s.iqomIsya];
    _enabled = List.generate(5, (i) => vals[i] > 0);
    _minutes = List.generate(5, (i) => vals[i] > 0 ? vals[i].clamp(1, 30) : _defaults[i].$2);
  }

  void _loadFromAudio(JwsAudioSettings a) {
    _lastSyncedAudio = a;
    _adzanDurMin = a.adzanDurMin.clamp(1, 15);
    _adzanBeepSec = a.adzanBeepSec.clamp(5, 180);
    _adzanBeepEn = a.aBeep;
  }

  Future<void> _save() async {
    try {
      await widget.jws.saveIqomah(
        subuh: _enabled[0] ? _minutes[0] : 0,
        dzuhur: _enabled[1] ? _minutes[1] : 0,
        ashar: _enabled[2] ? _minutes[2] : 0,
        maghrib: _enabled[3] ? _minutes[3] : 0,
        isya: _enabled[4] ? _minutes[4] : 0,
      );
      await widget.jws.saveAudioSettings(
        widget.jws.audio.copyWith(
          adzanDurMin: _adzanDurMin,
          adzanBeepSec: _adzanBeepSec,
          aBeep: _adzanBeepEn,
        ),
      );
      if (mounted) {
        showAppSnackBar(context, 'Durasi Adzan & Iqomah berhasil disimpan', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal menyimpan durasi: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        if (!identical(_lastSynced, widget.jws.settings)) {
          _loadFromSettings(widget.jws.settings);
        }
        if (!identical(_lastSyncedAudio, widget.jws.audio)) {
          _loadFromAudio(widget.jws.audio);
        }

        final lastSaved = widget.jws.lastIqomahSaved;
        final status = context.statusColors;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (lastSaved != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: StatusPill(
                        label:
                            'Terakhir dikirim pukul ${lastSaved.hour.toString().padLeft(2, '0')}:${lastSaved.minute.toString().padLeft(2, '0')}',
                        color: status.success,
                        icon: Icons.check_circle_outline_rounded,
                      ),
                    ),
                  SectionCard(
                    title: 'Lama Alarm & Tampilan Adzan',
                    subtitle: 'Durasi layar ADZAN & alarm buzzer sebelum masuk hitung mundur Iqomah',
                    trailing: StatusPill(
                      label: '${_adzanDurMin}m • ${_adzanBeepEn ? '${_adzanBeepSec}d' : 'Senyap'}',
                      color: AppTheme.primaryAmberDark,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Lama Tampilan Adzan',
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    'Tampil $_adzanDurMin menit sebelum Iqomah',
                                    style: TextStyle(fontSize: 12, color: status.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            IconButton.outlined(
                              style: IconButton.styleFrom(
                                minimumSize: const Size(36, 36),
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: _adzanDurMin > 1
                                  ? () => setState(() => _adzanDurMin--)
                                  : null,
                              icon: const Icon(Icons.remove_rounded, size: 18),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                '${_adzanDurMin}m',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryAmberDark,
                                ),
                              ),
                            ),
                            IconButton.outlined(
                              style: IconButton.styleFrom(
                                minimumSize: const Size(36, 36),
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: _adzanDurMin < 15
                                  ? () => setState(() => _adzanDurMin++)
                                  : null,
                              icon: const Icon(Icons.add_rounded, size: 18),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final m in const [1, 2, 3, 4, 5])
                              ChoiceChip(
                                label: Text('$m mnt'),
                                selected: _adzanDurMin == m,
                                onSelected: (_) => setState(() => _adzanDurMin = m),
                              ),
                          ],
                        ),
                        const Divider(height: 22),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text(
                            'Alarm Buzzer Saat Adzan',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            _adzanBeepEn
                                ? 'Buzzer berbunyi berkala selama $_adzanBeepSec detik saat Adzan masuk'
                                : 'Buzzer dimatikan saat Adzan masuk',
                          ),
                          value: _adzanBeepEn,
                          onChanged: (v) => setState(() => _adzanBeepEn = v),
                        ),
                        if (_adzanBeepEn) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Lama Alarm Buzzer Adzan',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                ),
                              ),
                              Text(
                                '$_adzanBeepSec detik',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryAmberDark,
                                ),
                              ),
                            ],
                          ),
                          Slider(
                            value: _adzanBeepSec.toDouble(),
                            min: 5,
                            max: 180,
                            divisions: 35,
                            label: '$_adzanBeepSec dtk',
                            onChanged: (v) => setState(() => _adzanBeepSec = (v / 5).round() * 5),
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final s in const [10, 20, 30, 60, 120])
                                ChoiceChip(
                                  label: Text('$s dtk'),
                                  selected: _adzanBeepSec == s,
                                  onSelected: (_) => setState(() => _adzanBeepSec = s),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text(
                      'Waktu Tunggu Iqomah per Sholat',
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  for (var i = 0; i < 5; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _defaults[i].$1,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      _enabled[i]
                                          ? 'Hitung mundur ${_minutes[i]} menit'
                                          : 'Nonaktif (kirim 0)',
                                      style: TextStyle(fontSize: 12, color: status.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton.outlined(
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(36, 36),
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: (_enabled[i] && _minutes[i] > 1)
                                    ? () => setState(() => _minutes[i]--)
                                    : null,
                                icon: const Icon(Icons.remove_rounded, size: 18),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: Text(
                                  '${_minutes[i]}m',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: _enabled[i]
                                        ? AppTheme.primaryAmberDark
                                        : status.textMuted,
                                  ),
                                ),
                              ),
                              IconButton.outlined(
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(36, 36),
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: (_enabled[i] && _minutes[i] < 30)
                                    ? () => setState(() => _minutes[i]++)
                                    : null,
                                icon: const Icon(Icons.add_rounded, size: 18),
                              ),
                              const SizedBox(width: 4),
                              Switch(
                                value: _enabled[i],
                                onChanged: (v) => setState(() => _enabled[i] = v),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _save : null,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Simpan Durasi Adzan & Iqomah'),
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
