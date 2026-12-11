import 'package:flutter/material.dart';

import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/katalog_mp3_jws.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';
import 'alarm_page.dart';
import 'audio_subpages.dart';

/// Halaman hub ikon pengaturan audio, pemutar manual, Qori Jum'at, Imsak & 5 waktu sholat.
class AudioPage extends StatelessWidget {
  final JwsController jws;

  const AudioPage({super.key, required this.jws});

  static String trackLabel(int n) => labelTrackAudio(n);

  static String _fmtJam(int h, int m) =>
      '${h.clamp(0, 23).toString().padLeft(2, '0')}:${m.clamp(0, 59).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: jws,
      builder: (context, _) {
        final audio = jws.audio;
        final info = jws.deviceInfo;
        final status = context.statusColors;

        final waktuAktifCount = audio.prayers
            .where((p) => p.qEn || p.tEn || p.aEn || p.iEn)
            .length;
        final qoriBadge = switch (audio.jfMode) {
          1 => 'Mode 1 GPS',
          2 => 'Paten ${_fmtJam(audio.jfStopHour, audio.jfStopMinute)}',
          _ => 'Nonaktif',
        };
        final alarmAktifCount = audio.alarms.where((a) => a.enabled).length;
        final imsakAktif = audio.imsakEn || audio.sahurEn || audio.imsakPreMin > 0;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: 'Status Audio & Amplifier',
                    subtitle:
                        '${labelStatusAudioEsp(info.audioState)} • EQ ${audio.eqLabel} • Relay: ${info.relayOn ? "NYALA" : "MATI"} • Vol ${audio.volume}/30',
                    trailing: StatusPill(
                      label: info.audioState > 0
                          ? labelFolderDanTrack(info.audioFolder, info.audioTrack)
                          : 'STANDBY',
                      color: info.audioState > 0 ? status.success : status.textMuted,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () => bukaSubHalaman(
                            context,
                            judul: 'Pemutar Manual & Volume',
                            builder: (_) => SubHalamanPemutarManual(jws: jws),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: const Text('Buka Pemutar MP3'),
                        ),
                        if (jws.canSync)
                          OutlinedButton.icon(
                            onPressed: () async {
                              try {
                                await jws.setRelayTest(!info.relayOn);
                              } catch (e) {
                                if (context.mounted) {
                                  showAppSnackBar(context, 'Gagal kontrol relay: $e', isError: true);
                                }
                              }
                            },
                            icon: Icon(
                              info.relayOn ? Icons.power_off_rounded : Icons.power_rounded,
                              size: 18,
                            ),
                            label: Text(info.relayOn ? 'Matikan Relay' : 'Tes Relay'),
                          ),
                        if (jws.canSync && info.audioState > 0)
                          OutlinedButton.icon(
                            onPressed: () async {
                              try {
                                await jws.stopAudioTrack();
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
                  MenuIkonGrid(
                    items: [
                      MenuIkonItem(
                        ikon: Icons.graphic_eq_rounded,
                        judul: 'Pemutar Manual',
                        subjudul: 'Kontrol live play, pause, EQ, looping & volume master',
                        lencana: 'Vol ${audio.volume}/30 • ${audio.eqLabel}',
                        warnaAksen: AppTheme.primaryAmberDark,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Pemutar Manual & Volume',
                          builder: (_) => SubHalamanPemutarManual(jws: jws),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.mosque_rounded,
                        judul: 'Qori / Qiro Jum\'at',
                        subjudul: 'Mode GPS, jadwal paten & volume khusus Jum\'at',
                        lencana: audio.jfVol > 0 ? '$qoriBadge • V${audio.jfVol}' : qoriBadge,
                        warnaAksen: audio.jfMode > 0 ? status.success : status.info,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Qori / Qiro Jum\'at',
                          builder: (_) => SubHalamanQoriJumat(jws: jws),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.nights_stay_rounded,
                        judul: 'Imsak & Sahur',
                        subjudul: 'Timeline sahur, pra-imsak, mode Ramadhan & buzzer',
                        lencana: imsakAktif
                            ? '${audio.sahurRamadhanOnly ? "Ramadhan • " : ""}${audio.imsakOffsetMin} mnt'
                            : '${audio.imsakOffsetMin} mnt sblm Subuh',
                        warnaAksen: imsakAktif ? status.success : status.info,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Audio Imsak & Sahur',
                          builder: (_) => SubHalamanImsakSahur(jws: jws),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.schedule_rounded,
                        judul: 'Audio 5 Waktu',
                        subjudul: 'Murotal, Tarkhim, Adzan & Iqomah tiap sholat',
                        lencana: '$waktuAktifCount/5 waktu aktif',
                        warnaAksen: AppTheme.primaryAmberDark,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Jadwal Audio 5 Waktu',
                          builder: (_) => SubHalamanAudioLimaWaktu(jws: jws),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.alarm_rounded,
                        judul: 'Alarm & Jadwal',
                        subjudul: 'Tambah, namai, generate & putar penuh hingga selesai',
                        lencana: alarmAktifCount > 0
                            ? '$alarmAktifCount/${audio.alarms.length} aktif'
                            : '${audio.alarms.length} kartu',
                        warnaAksen: alarmAktifCount > 0 ? status.success : status.textMuted,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Alarm & Jadwal Audio',
                          builder: (_) => AlarmPage(jws: jws),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.speaker_rounded,
                        judul: 'Amplifier & Malam',
                        subjudul: 'Warmup relay, EQ, soft-start & volume malam',
                        lencana: audio.nightVol > 0
                            ? 'Vol Malam ${audio.nightVol}/30'
                            : (audio.dndNight ? 'Senyap Malam Aktif' : 'Warmup ${(audio.relayWarmupDs / 10).toStringAsFixed(1)}s'),
                        warnaAksen: status.info,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Amplifier Relay & Mode Malam',
                          builder: (_) => SubHalamanRelayMalam(jws: jws),
                        ),
                      ),
                    ],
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
