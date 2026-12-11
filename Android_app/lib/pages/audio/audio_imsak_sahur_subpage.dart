part of '../audio_subpages.dart';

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

  Future<void> _ujiPutar(int track, {int folder = 0, int volume = 0}) async {
    try {
      await widget.jws.playAudioTrack(track, folder: folder, volume: volume);
      if (mounted) {
        showAppSnackBar(
          context,
          'Memutar ${labelFolderDanTrack(folder, track)}',
          isSuccess: true,
        );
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
      imsakFld: _draft.imsakFld,
      imsakEn: _draft.imsakEn,
      imsakBeep: _draft.imsakBeep,
      sahurEn: _draft.sahurEn,
      sahurTrk: _draft.sahurTrk,
      sahurFld: _draft.sahurFld,
      imsakDispSec: _draft.imsakDispSec,
      sahurFlags: _draft.sahurFlags,
      imsakPreMin: _draft.imsakPreMin,
      imsakPreTrk: _draft.imsakPreTrk,
      imsakPreFld: _draft.imsakPreFld,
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
                                  ? '${infoFolderMp3(_draft.sahurFld).kodeLabel}#${_draft.sahurTrk}'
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
                                      ? '${infoFolderMp3(_draft.imsakPreFld).kodeLabel}#${_draft.imsakPreTrk}'
                                      : 'Beep 2x')
                                  : 'Nonaktif',
                              aktif: _draft.imsakPreMin > 0,
                              warna: status.warning,
                            ),
                            _KartuTahapImsak(
                              judul: 'Masuk Imsak',
                              jam: _formatJamMenit(jamImsak.$1, jamImsak.$2),
                              detail: _draft.imsakEn
                                  ? '${infoFolderMp3(_draft.imsakFld).kodeLabel}#${_draft.imsakTrk} • ${_draft.imsakDispSec}s'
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
                        PemilihFolderTrackAudio(
                          folder: _draft.sahurFld,
                          track: _draft.sahurTrk,
                          trackLabel: 'Track Khusus Sahur',
                          onFolderChanged: (v) => setState(() => _draft = _draft.copyWith(sahurFld: v)),
                          onTrackChanged: (v) => setState(() => _draft = _draft.copyWith(sahurTrk: v)),
                          onTestPlay: canSync
                              ? () => _ujiPutar(_draft.sahurTrk, folder: _draft.sahurFld, volume: _draft.sahurVol)
                              : null,
                          testPlayLabel: 'Uji Sahur',
                        ),
                        if (canSync && sedangPutar) ...[
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: OutlinedButton.icon(
                              onPressed: _hentikan,
                              icon: const Icon(Icons.stop_rounded, size: 18),
                              label: const Text('Stop Audio'),
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        SelectorVolumeAudio(
                          label: 'Volume Audio Sahur',
                          volume: _draft.sahurVol,
                          masterVolume: widget.jws.audio.volume,
                          onChanged: (v) => setState(() => _draft = _draft.copyWith(sahurVol: v)),
                          onLivePreview: canSync ? _pratinjauVol : null,
                          onTestPlay: canSync
                              ? () => _ujiPutar(_draft.sahurTrk, folder: _draft.sahurFld, volume: _draft.sahurVol)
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
                          PemilihFolderTrackAudio(
                            folder: _draft.imsakPreFld,
                            track: _draft.imsakPreTrk,
                            trackLabel: 'Audio Pra-Imsak',
                            zeroTrackLabel: 'Hanya Beep Buzzer (2x)',
                            onFolderChanged: (v) =>
                                setState(() => _draft = _draft.copyWith(imsakPreFld: v)),
                            onTrackChanged: (v) =>
                                setState(() => _draft = _draft.copyWith(imsakPreTrk: v)),
                            onTestPlay: canSync && _draft.imsakPreTrk > 0
                                ? () => _ujiPutar(
                                      _draft.imsakPreTrk,
                                      folder: _draft.imsakPreFld,
                                      volume: _draft.imsakVol,
                                    )
                                : null,
                            testPlayLabel: 'Uji Pra-Imsak',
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
                          PemilihFolderTrackAudio(
                            folder: _draft.imsakFld,
                            track: _draft.imsakTrk,
                            trackLabel: 'Track Tiba Imsak',
                            onFolderChanged: (v) =>
                                setState(() => _draft = _draft.copyWith(imsakFld: v)),
                            onTrackChanged: (v) =>
                                setState(() => _draft = _draft.copyWith(imsakTrk: v)),
                            onTestPlay: canSync
                                ? () => _ujiPutar(
                                      _draft.imsakTrk,
                                      folder: _draft.imsakFld,
                                      volume: _draft.imsakVol,
                                    )
                                : null,
                            testPlayLabel: 'Uji Imsak',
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
                              ? () => _ujiPutar(
                                    _draft.imsakTrk,
                                    folder: _draft.imsakFld,
                                    volume: _draft.imsakVol,
                                  )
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
