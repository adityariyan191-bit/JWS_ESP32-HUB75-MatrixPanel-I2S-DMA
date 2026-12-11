part of '../audio_subpages.dart';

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
                          folder: aktif.qFld,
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
                          onFolder: (f) => _updatePrayer(_sholatIdx, (p) => p.copyWith(qFld: f)),
                          onTrack: (t) => _updatePrayer(_sholatIdx, (p) => p.copyWith(qTrk: t)),
                          onLeadChanged: (m) =>
                              _updatePrayer(_sholatIdx, (p) => p.copyWith(qLeadMin: m)),
                        ),
                        _BarisFaseAudio(
                          label: 'Tarkhim',
                          enabled: aktif.tEn,
                          folder: aktif.tFld,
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
                          onFolder: (f) => _updatePrayer(_sholatIdx, (p) => p.copyWith(tFld: f)),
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
                          folder: aktif.aFld,
                          track: aktif.aTrk,
                          onToggle: (v) => _updatePrayer(_sholatIdx, (p) => p.copyWith(aEn: v)),
                          onFolder: (f) => _updatePrayer(_sholatIdx, (p) => p.copyWith(aFld: f)),
                          onTrack: (t) => _updatePrayer(_sholatIdx, (p) => p.copyWith(aTrk: t)),
                        ),
                        _BarisFaseAudio(
                          label: 'Iqomah',
                          enabled: aktif.iEn,
                          folder: aktif.iFld,
                          track: aktif.iTrk,
                          onToggle: (v) => _updatePrayer(_sholatIdx, (p) => p.copyWith(iEn: v)),
                          onFolder: (f) => _updatePrayer(_sholatIdx, (p) => p.copyWith(iFld: f)),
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
                                      folder: aktif.qEn ? aktif.qFld : aktif.tFld,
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
                                      folder: aktif.aFld,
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

class _BarisFaseAudio extends StatelessWidget {
  final String label;
  final bool enabled;
  final int folder;
  final int track;
  final int? leadMin;
  final List<int>? leadOptions;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int> onFolder;
  final ValueChanged<int> onTrack;
  final ValueChanged<int>? onLeadChanged;

  const _BarisFaseAudio({
    required this.label,
    required this.enabled,
    required this.folder,
    required this.track,
    this.leadMin,
    this.leadOptions,
    required this.onToggle,
    required this.onFolder,
    required this.onTrack,
    this.onLeadChanged,
  });

  @override
  Widget build(BuildContext context) {
    final opts = leadOptions;
    final hasLead = opts != null && leadMin != null && onLeadChanged != null;
    final curLead = hasLead && opts.contains(leadMin) ? leadMin! : (opts?.first ?? 0);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      labelFolderDanTrack(folder, track),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(value: enabled, onChanged: onToggle),
            ],
          ),
          if (enabled) ...[
            PemilihFolderTrackAudio(
              folder: folder,
              track: track,
              compact: true,
              folderLabel: 'Folder $label',
              trackLabel: 'Track $label',
              onFolderChanged: onFolder,
              onTrackChanged: onTrack,
            ),
            if (hasLead)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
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
          const Divider(height: 12),
        ],
      ),
    );
  }
}
