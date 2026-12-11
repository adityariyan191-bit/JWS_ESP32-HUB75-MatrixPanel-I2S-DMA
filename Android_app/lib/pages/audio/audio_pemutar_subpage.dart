part of '../audio_subpages.dart';

/// Sub-halaman untuk tes pemutaran manual MP3 & pengaturan volume speaker.
class SubHalamanPemutarManual extends StatefulWidget {
  final JwsController jws;

  const SubHalamanPemutarManual({super.key, required this.jws});

  @override
  State<SubHalamanPemutarManual> createState() => _SubHalamanPemutarManualState();
}

class _SubHalamanPemutarManualState extends State<SubHalamanPemutarManual> {
  int _selectedFolder = 10;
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
                      ? (info.audioPaused
                          ? 'JEDA ${labelFolderDanTrack(info.audioFolder, info.audioTrack)}'
                          : labelFolderDanTrack(info.audioFolder, info.audioTrack))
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
                              ? () {
                                  final maxTrk = batasTrackFolder(_selectedFolder);
                                  setState(
                                    () => _selectedTrack =
                                        _selectedTrack <= 1 ? maxTrk : _selectedTrack - 1,
                                  );
                                }
                              : null,
                          icon: const Icon(Icons.skip_previous_rounded),
                        ),
                        FilledButton.icon(
                          onPressed: widget.jws.canSync
                              ? () async {
                                  try {
                                    await widget.jws.playAudioTrack(
                                      _selectedTrack,
                                      folder: _selectedFolder,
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
                          label: Text(
                            isPlaying
                                ? 'Putar ${infoFolderMp3(_selectedFolder).kodeLabel}#$_selectedTrack'
                                : 'Putar',
                          ),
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
                              ? () {
                                  final maxTrk = batasTrackFolder(_selectedFolder);
                                  setState(
                                    () => _selectedTrack =
                                        _selectedTrack >= maxTrk ? 1 : _selectedTrack + 1,
                                  );
                                }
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
                    PemilihFolderTrackAudio(
                      folder: _selectedFolder,
                      track: _selectedTrack,
                      onFolderChanged: (v) => setState(() => _selectedFolder = v),
                      onTrackChanged: (v) => setState(() => _selectedTrack = v),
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
