import 'dart:async';

import 'package:flutter/material.dart';

import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/prayer_calculator.dart';
import '../widgets/common_widgets.dart';
import '../widgets/jumat_schedule_card.dart';
import '../widgets/menu_ikon_grid.dart';
import 'waktu_subpages.dart';

/// Halaman utama jadwal sholat hari ini yang ringkas beserta Hub 3 Ikon pengaturan waktu.
class WaktuPage extends StatefulWidget {
  final JwsController jws;

  const WaktuPage({super.key, required this.jws});

  @override
  State<WaktuPage> createState() => _WaktuPageState();
}

class _WaktuPageState extends State<WaktuPage> {
  late Timer _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final s = widget.jws.settings;
        final audio = widget.jws.audio;
        final status = context.statusColors;

        final hijri = PrayerCalculator.gregorianToHijri(
          _now,
          koreksi: s.koreksiHijriah,
        );
        final useFixedJumat = audio.jfMode == 2 && audio.jfFixAdhan;
        final prayers = PrayerCalculator.calculate(
          date: _now,
          latitude: s.latitude,
          longitude: s.longitude,
          altitude: s.altitude,
          timezone: s.timezone,
          ihyati: s.ihyati,
          imsakOffsetMinutes: audio.imsakOffsetMin,
          useFixedJumat: useFixedJumat,
          fixedJumatHour: audio.jfFixHour,
          fixedJumatMinute: audio.jfFixMinute,
          kSubuh: s.kSubuh,
          kDzuhur: s.kDzuhur,
          kAshar: s.kAshar,
          kMaghrib: s.kMaghrib,
          kIsya: s.kIsya,
          nowOverride: _now,
        );
        final nextPrayer = PrayerCalculator.getNextPrayer(
          now: _now,
          latitude: s.latitude,
          longitude: s.longitude,
          altitude: s.altitude,
          timezone: s.timezone,
          ihyati: s.ihyati,
          imsakOffsetMinutes: audio.imsakOffsetMin,
          useFixedJumat: useFixedJumat,
          fixedJumatHour: audio.jfFixHour,
          fixedJumatMinute: audio.jfFixMinute,
          kSubuh: s.kSubuh,
          kDzuhur: s.kDzuhur,
          kAshar: s.kAshar,
          kMaghrib: s.kMaghrib,
          kIsya: s.kIsya,
        );
        final tzDetect = PrayerCalculator.detectIndonesiaTimezone(s.longitude, s.latitude);
        final kotaTampil = widget.jws.detectedCity.isNotEmpty
            ? widget.jws.detectedCity
            : PrayerCalculator.nearestIndonesianCity(s.latitude, s.longitude);
        final pindahKm = widget.jws.movedDistanceKm ?? 0.0;
        final arahKiblat = PrayerCalculator.calculateQiblaBearing(s.latitude, s.longitude);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: PrayerCalculator.formatIndonesianDate(_now),
                    subtitle: '${hijri.formatted} • Pasaran ${hijri.pasaran}',
                    trailing: StatusPill(
                      label: 'Hari Ini',
                      color: AppTheme.primaryAmberDark,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text('Menuju ${nextPrayer.name} (${nextPrayer.formattedTime})'),
                          Text(
                            nextPrayer.formattedCountdown,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryAmberDark,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  UpcomingJumatBanner(jws: widget.jws, now: _now),
                  const SizedBox(height: 14),
                  SectionCard(
                    title: 'Jadwal Sholat (Kemenag RI)',
                    subtitle: '$kotaTampil (${tzDetect.label}) • Lat ${s.latitude.toStringAsFixed(3)}',
                    child: Column(
                      children: prayers.map((p) {
                        final (label, color) = switch (p.status) {
                          PrayerStatus.sedangMasuk => ('Sedang masuk', status.success),
                          PrayerStatus.sudahLewat => ('Sudah lewat', status.textMuted),
                          PrayerStatus.belumTiba => ('Belum tiba', status.info),
                        };
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            color: p.status == PrayerStatus.sedangMasuk
                                ? status.success.withValues(alpha: 0.08)
                                : null,
                            border: Border.all(color: status.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                              ),
                              StatusPill(label: label, color: color),
                              const SizedBox(width: 12),
                              Text(
                                p.formattedTime,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  MenuIkonGrid(
                    items: [
                      MenuIkonItem(
                        ikon: Icons.explore_rounded,
                        judul: 'GPS & Arah Kiblat',
                        subjudul: pindahKm > 5.0
                            ? 'GPS bergeser ${pindahKm.toStringAsFixed(1)} km dari panel'
                            : 'Sinkron lokasi, RTC & kompas Kiblat',
                        lencana: 'Kiblat ${arahKiblat.toStringAsFixed(1)}°',
                        warnaAksen: pindahKm > 5.0 ? status.warning : status.success,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'GPS & Arah Kiblat',
                          builder: (_) => SubHalamanGpsKiblat(jws: widget.jws),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.calendar_month_rounded,
                        judul: 'Kalender Jadwal',
                        subjudul: 'Cek jadwal H-30 s/d H+30 & Hijriah',
                        lencana: hijri.pasaran,
                        warnaAksen: status.info,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Kalender Jadwal H-30..H+30',
                          builder: (_) => SubHalamanKalenderJadwal(jws: widget.jws),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.tune_rounded,
                        judul: 'Hisab & Koreksi',
                        subjudul: 'Zona waktu, ikhtiyati & koreksi menit',
                        lencana: '${tzDetect.label} • +${s.ihyati}m',
                        warnaAksen: AppTheme.primaryAmberDark,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Parameter Hisab & Koreksi',
                          builder: (_) => SubHalamanParameterHisab(jws: widget.jws),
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
