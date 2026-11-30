import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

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
  JwsSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _loadFromSettings(widget.jws.settings);
  }

  void _loadFromSettings(JwsSettings s) {
    _lastSynced = s;
    final vals = [s.iqomSubuh, s.iqomDzuhur, s.iqomAshar, s.iqomMaghrib, s.iqomIsya];
    _enabled = List.generate(5, (i) => vals[i] > 0);
    _minutes = List.generate(5, (i) => vals[i] > 0 ? vals[i].clamp(1, 30) : _defaults[i].$2);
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
      if (mounted) {
        showAppSnackBar(context, 'Durasi Iqomah berhasil dikirim (batch TCP)', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal mengirim Iqomah: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        if (!identical(_lastSynced, widget.jws.settings) && widget.jws.isDataLoaded) {
          _loadFromSettings(widget.jws.settings);
        }

        final lastSaved = widget.jws.lastIqomahSaved;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (lastSaved != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: StatusPill(
                  label:
                      'Terakhir dikirim pukul ${lastSaved.hour.toString().padLeft(2, '0')}:${lastSaved.minute.toString().padLeft(2, '0')}',
                  color: context.statusColors.success,
                  icon: Icons.check_circle_outline_rounded,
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
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                _enabled[i]
                                    ? 'Hitung mundur ${_minutes[i]} menit'
                                    : 'Nonaktif (kirim 0)',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.statusColors.textMuted,
                                ),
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
                                  : context.statusColors.textMuted,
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
              label: const Text('Simpan Semua Durasi Iqomah'),
            ),
          ],
        );
      },
    );
  }
}
