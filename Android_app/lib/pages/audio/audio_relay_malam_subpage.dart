part of '../audio_subpages.dart';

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
