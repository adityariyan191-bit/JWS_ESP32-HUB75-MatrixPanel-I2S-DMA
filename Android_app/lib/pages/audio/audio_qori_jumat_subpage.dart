part of '../audio_subpages.dart';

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
      jfFld: _draft.jfFld,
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
                          DropdownButtonFormField<int>(
                            key: ValueKey('jf_fld_${_draft.jfFld}'),
                            initialValue: _draft.jfFld.clamp(0, 99),
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Folder SD Qori Jum\'at (contoh: 08 / 07 / 01..06)',
                              isDense: true,
                            ),
                            items: [
                              for (final f in daftarFolderMp3Jws)
                                DropdownMenuItem(
                                  value: f.kode,
                                  child: Text(f.labelPilihan, overflow: TextOverflow.ellipsis),
                                ),
                              if (!daftarFolderMp3Jws.any((f) => f.kode == _draft.jfFld))
                                DropdownMenuItem(
                                  value: _draft.jfFld,
                                  child: Text(
                                    infoFolderMp3(_draft.jfFld).labelPilihan,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (nextFld) {
                              if (nextFld == null) return;
                              final batas = batasTrackFolder(nextFld);
                              setState(
                                () => _draft = _draft.copyWith(
                                  jfFld: nextFld,
                                  jfTrk: _draft.jfTrk > batas ? 1 : _draft.jfTrk,
                                  jfTrkEnd: _draft.jfTrkEnd > batas ? 0 : _draft.jfTrkEnd,
                                ),
                              );
                            },
                          ),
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
                                width: 210,
                                child: DropdownButtonFormField<int>(
                                  key: ValueKey('jf_trk_${_draft.jfFld}_${_draft.jfTrk}'),
                                  initialValue: _draft.jfTrk.clamp(
                                    1,
                                    batasTrackFolder(_draft.jfFld, currentTrack: _draft.jfTrk),
                                  ),
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Track Awal Qori',
                                    isDense: true,
                                  ),
                                  items: List.generate(
                                    batasTrackFolder(_draft.jfFld, currentTrack: _draft.jfTrk),
                                    (i) => DropdownMenuItem(
                                      value: i + 1,
                                      child: Text(
                                        labelTrackAudio(i + 1, folder: _draft.jfFld),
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
                                width: 210,
                                child: DropdownButtonFormField<int>(
                                  key: ValueKey('jf_end_${_draft.jfFld}_${_draft.jfTrkEnd}'),
                                  initialValue: _draft.jfTrkEnd <=
                                          batasTrackFolder(_draft.jfFld, currentTrack: _draft.jfTrkEnd)
                                      ? _draft.jfTrkEnd
                                      : 0,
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
                                    for (var i = 1;
                                        i <= batasTrackFolder(_draft.jfFld, currentTrack: _draft.jfTrkEnd);
                                        i++)
                                      DropdownMenuItem(
                                        value: i,
                                        child: Text(
                                          'Sampai ${labelTrackAudio(i, folder: _draft.jfFld)}',
                                          overflow: TextOverflow.ellipsis,
                                        ),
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
                                        folder: _draft.jfFld,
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
