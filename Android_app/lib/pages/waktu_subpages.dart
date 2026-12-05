import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/prayer_calculator.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';

/// Sub-halaman GPS Multifungsi, sinkronisasi RTC & kompas Arah Kiblat.
class SubHalamanGpsKiblat extends StatefulWidget {
  final JwsController jws;

  const SubHalamanGpsKiblat({super.key, required this.jws});

  @override
  State<SubHalamanGpsKiblat> createState() => _SubHalamanGpsKiblatState();
}

class _SubHalamanGpsKiblatState extends State<SubHalamanGpsKiblat> {
  bool _autoTimezone = true;

  void _openQiblaSheet(JwsSettings s, double declinationDeg) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => _QiblaBottomSheet(
        latitude: s.latitude,
        longitude: s.longitude,
        magneticDeclination: declinationDeg,
        compassStream: widget.jws.platform.compassHeadingStream(),
      ),
    );
  }

  Future<void> _syncGpsMultifungsi(BuildContext context) async {
    try {
      final res = await widget.jws.syncGpsMultifungsi(
        autoTimezone: _autoTimezone,
        syncRtc: true,
      );
      if (!context.mounted) return;
      if (res != null) {
        final bearing = PrayerCalculator.calculateQiblaBearing(
          res.location.latitude,
          res.location.longitude,
        );
        showAppSnackBar(
          context,
          'GPS sinkron (${res.city}, ${res.timezoneLabel}, Kiblat ${bearing.toStringAsFixed(1)}°)',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (context.mounted) showAppSnackBar(context, '$e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final s = widget.jws.settings;
        final tzDetect = PrayerCalculator.detectIndonesiaTimezone(s.longitude, s.latitude);
        final kotaTampil = widget.jws.detectedCity.isNotEmpty
            ? widget.jws.detectedCity
            : PrayerCalculator.nearestIndonesianCity(s.latitude, s.longitude);
        final pindahKm = widget.jws.movedDistanceKm ?? 0.0;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: SectionCard(
                title: 'GPS Multifungsi & Arah Kiblat',
                subtitle:
                    '$kotaTampil • ${tzDetect.label} • Deklinasi ${widget.jws.lastDeclinationDeg.toStringAsFixed(1)}°',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (pindahKm > 5.0)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: context.statusColors.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: context.statusColors.warning),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.wrong_location_outlined, color: context.statusColors.warning),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Lokasi GPS bergeser ${pindahKm.toStringAsFixed(1)} km dari panel. Ketuk Sinkron GPS Penuh.',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Lat: ${s.latitude.toStringAsFixed(4)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          'Lon: ${s.longitude.toStringAsFixed(4)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          'Alt: ${s.altitude.toStringAsFixed(0)} m',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          'Kiblat: ${PrayerCalculator.calculateQiblaBearing(s.latitude, s.longitude).toStringAsFixed(1)}°',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'Deteksi Otomatis Zona Waktu Indonesia',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('Otomatis set ke ${tzDetect.label} saat sinkron GPS'),
                      value: _autoTimezone,
                      onChanged: (v) => setState(() => _autoTimezone = v),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed:
                              widget.jws.isBusy ? null : () => _syncGpsMultifungsi(context),
                          icon: const Icon(Icons.my_location_rounded, size: 18),
                          label: const Text('Sinkron GPS Penuh'),
                        ),
                        OutlinedButton.icon(
                          onPressed: (widget.jws.canSync && !widget.jws.isBusy)
                              ? () async {
                                  try {
                                    await widget.jws.syncRtcTime();
                                    if (context.mounted) {
                                      showAppSnackBar(
                                        context,
                                        'Waktu RTC berhasil disinkronkan',
                                        isSuccess: true,
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      showAppSnackBar(context, 'Gagal: $e', isError: true);
                                    }
                                  }
                                }
                              : null,
                          icon: const Icon(Icons.access_time_filled_rounded, size: 18),
                          label: const Text('Sinkronkan Waktu RTC'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _openQiblaSheet(s, widget.jws.lastDeclinationDeg),
                          icon: const Icon(Icons.explore_rounded, size: 18),
                          label: const Text('Arah Kiblat'),
                        ),
                      ],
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

/// Sub-halaman jelajah kalender jadwal sholat H-30 s/d H+30 serta Hijriah/Pasaran.
class SubHalamanKalenderJadwal extends StatefulWidget {
  final JwsController jws;

  const SubHalamanKalenderJadwal({super.key, required this.jws});

  @override
  State<SubHalamanKalenderJadwal> createState() => _SubHalamanKalenderJadwalState();
}

class _SubHalamanKalenderJadwalState extends State<SubHalamanKalenderJadwal> {
  static const int _minOffset = -30;
  static const int _maxOffset = 30;

  int _dayOffset = 0;
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerDateStrip());
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _centerDateStrip() {
    if (!_scrollCtrl.hasClients) return;
    final idx = _dayOffset - _minOffset;
    const itemExtent = 68.0;
    final target = (idx * itemExtent) - (MediaQuery.of(context).size.width / 2) + 34;
    _scrollCtrl.animateTo(
      target.clamp(0.0, _scrollCtrl.position.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _setOffset(int nextOffset) {
    if (nextOffset < _minOffset || nextOffset > _maxOffset) {
      showAppSnackBar(
        context,
        'Batas penjelajahan jadwal adalah H-30 hingga H+30',
        isError: true,
      );
      return;
    }
    setState(() => _dayOffset = nextOffset);
    _centerDateStrip();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final now = DateTime.now();
        final s = widget.jws.settings;
        final audio = widget.jws.audio;
        final targetDate = now.add(Duration(days: _dayOffset));
        final hijri = PrayerCalculator.gregorianToHijri(
          targetDate,
          koreksi: s.koreksiHijriah,
        );
        final prayers = PrayerCalculator.calculate(
          date: targetDate,
          latitude: s.latitude,
          longitude: s.longitude,
          altitude: s.altitude,
          timezone: s.timezone,
          ihyati: s.ihyati,
          imsakOffsetMinutes: audio.imsakOffsetMin,
          useFixedJumat: audio.jfMode == 2 && audio.jfFixAdhan,
          fixedJumatHour: audio.jfFixHour,
          fixedJumatMinute: audio.jfFixMinute,
          kSubuh: s.kSubuh,
          kDzuhur: s.kDzuhur,
          kAshar: s.kAshar,
          kMaghrib: s.kMaghrib,
          kIsya: s.kIsya,
          nowOverride: now,
        );

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: PrayerCalculator.formatIndonesianDate(targetDate),
                    subtitle: '${hijri.formatted} • Pasaran ${hijri.pasaran}',
                    trailing: StatusPill(
                      label: _dayOffset == 0
                          ? 'Hari Ini'
                          : (_dayOffset > 0 ? 'H+$_dayOffset' : 'H$_dayOffset'),
                      color: AppTheme.primaryAmberDark,
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 62,
                          child: ListView.builder(
                            controller: _scrollCtrl,
                            scrollDirection: Axis.horizontal,
                            itemCount: 61,
                            itemBuilder: (context, idx) {
                              final offset = _minOffset + idx;
                              final d = now.add(Duration(days: offset));
                              final selected = offset == _dayOffset;
                              return GestureDetector(
                                onTap: () => _setOffset(offset),
                                child: Container(
                                  width: 60,
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? AppTheme.primaryAmber
                                        : Theme.of(context).scaffoldBackgroundColor,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: selected
                                          ? AppTheme.primaryAmberDark
                                          : context.statusColors.border,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        PrayerCalculator.indonesianDays[d.weekday - 1]
                                            .substring(0, 3),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: selected
                                              ? const Color(0xFF0F172A)
                                              : context.statusColors.textMuted,
                                        ),
                                      ),
                                      Text(
                                        '${d.day}/${d.month}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: selected ? const Color(0xFF0F172A) : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          alignment: WrapAlignment.center,
                          children: [
                            OutlinedButton(
                              onPressed: () => _setOffset(_dayOffset - 30),
                              child: const Text('-30 Hari'),
                            ),
                            OutlinedButton(
                              onPressed: () => _setOffset(_dayOffset - 1),
                              child: const Text('-1'),
                            ),
                            FilledButton.tonal(
                              onPressed: () => _setOffset(0),
                              child: const Text('Hari Ini'),
                            ),
                            OutlinedButton(
                              onPressed: () => _setOffset(_dayOffset + 1),
                              child: const Text('+1'),
                            ),
                            OutlinedButton(
                              onPressed: () => _setOffset(_dayOffset + 30),
                              child: const Text('+30 Hari'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SectionCard(
                    title: 'Jadwal Tanggal Terpilih',
                    subtitle: '${prayers.length} waktu sholat & penanda matahari',
                    child: Column(
                      children: [
                        for (final p in prayers)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: context.statusColors.border),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    p.name,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                  ),
                                ),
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
                          ),
                      ],
                    ),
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

/// Sub-halaman Parameter Hisab, Koreksi Menit & Lama Sholat/Jumat.
class SubHalamanParameterHisab extends StatefulWidget {
  final JwsController jws;

  const SubHalamanParameterHisab({super.key, required this.jws});

  @override
  State<SubHalamanParameterHisab> createState() => _SubHalamanParameterHisabState();
}

class _SubHalamanParameterHisabState extends State<SubHalamanParameterHisab> {
  late double _timezone;
  late TextEditingController _altCtrl;
  late TextEditingController _ihyatiCtrl;
  late TextEditingController _chCtrl;
  late TextEditingController _soCtrl;
  late TextEditingController _jmCtrl;
  late List<TextEditingController> _kCtrls;
  JwsSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    widget.jws.addListener(_onJwsChanged);
    _initFromSettings(widget.jws.settings);
  }

  void _onJwsChanged() {
    if (!mounted) return;
    if (!identical(_lastSynced, widget.jws.settings)) {
      _syncControllersIfChanged(widget.jws.settings);
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant SubHalamanParameterHisab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onJwsChanged);
      widget.jws.addListener(_onJwsChanged);
      _syncControllersIfChanged(widget.jws.settings);
    }
  }

  void _initFromSettings(JwsSettings s) {
    _lastSynced = s;
    _timezone = s.timezone;
    _altCtrl = TextEditingController(text: s.altitude.toStringAsFixed(0));
    _ihyatiCtrl = TextEditingController(text: s.ihyati.toString());
    _chCtrl = TextEditingController(text: s.koreksiHijriah.toString());
    _soCtrl = TextEditingController(text: s.lamaSholat.toString());
    _jmCtrl = TextEditingController(text: s.lamaJumat.toString());
    _kCtrls = [
      TextEditingController(text: s.kSubuh.toString()),
      TextEditingController(text: s.kDzuhur.toString()),
      TextEditingController(text: s.kAshar.toString()),
      TextEditingController(text: s.kMaghrib.toString()),
      TextEditingController(text: s.kIsya.toString()),
    ];
  }

  void _syncControllersIfChanged(JwsSettings s) {
    if (identical(_lastSynced, s)) return;
    _lastSynced = s;
    _timezone = s.timezone;
    _altCtrl.text = s.altitude.toStringAsFixed(0);
    _ihyatiCtrl.text = s.ihyati.toString();
    _chCtrl.text = s.koreksiHijriah.toString();
    _soCtrl.text = s.lamaSholat.toString();
    _jmCtrl.text = s.lamaJumat.toString();
    _kCtrls[0].text = s.kSubuh.toString();
    _kCtrls[1].text = s.kDzuhur.toString();
    _kCtrls[2].text = s.kAshar.toString();
    _kCtrls[3].text = s.kMaghrib.toString();
    _kCtrls[4].text = s.kIsya.toString();
  }

  @override
  void dispose() {
    widget.jws.removeListener(_onJwsChanged);
    _altCtrl.dispose();
    _ihyatiCtrl.dispose();
    _chCtrl.dispose();
    _soCtrl.dispose();
    _jmCtrl.dispose();
    for (final c in _kCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveParams() async {
    try {
      await widget.jws.savePrayerParams(
        timezone: _timezone,
        altitude: double.tryParse(_altCtrl.text.trim()) ?? 10.0,
        ihyati: int.tryParse(_ihyatiCtrl.text.trim()) ?? 2,
        koreksiHijriah: int.tryParse(_chCtrl.text.trim()) ?? 0,
        lamaSholat: int.tryParse(_soCtrl.text.trim()) ?? 5,
        lamaJumat: int.tryParse(_jmCtrl.text.trim()) ?? 15,
        kSubuh: int.tryParse(_kCtrls[0].text.trim()) ?? 0,
        kDzuhur: int.tryParse(_kCtrls[1].text.trim()) ?? 0,
        kAshar: int.tryParse(_kCtrls[2].text.trim()) ?? 0,
        kMaghrib: int.tryParse(_kCtrls[3].text.trim()) ?? 0,
        kIsya: int.tryParse(_kCtrls[4].text.trim()) ?? 0,
      );
      if (mounted) {
        showAppSnackBar(context, 'Parameter jadwal sholat tersimpan', isSuccess: true);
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
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: 'Parameter Hisab, Koreksi & Durasi',
                    subtitle: 'Disinkronkan ke EEPROM perangkat via /api/settings',
                    child: Column(
                      children: [
                        DropdownButtonFormField<double>(
                          key: ValueKey('hisab_tz_$_timezone'),
                          initialValue: [7.0, 8.0, 9.0].contains(_timezone) ? _timezone : 7.0,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Zona Waktu'),
                          items: const [
                            DropdownMenuItem(value: 7.0, child: Text('WIB (UTC+7)')),
                            DropdownMenuItem(value: 8.0, child: Text('WITA (UTC+8)')),
                            DropdownMenuItem(value: 9.0, child: Text('WIT (UTC+9)')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _timezone = v);
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _altCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Ketinggian (m)'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _ihyatiCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Ikhtiyati (mnt)'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _chCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Koreksi Hijriah'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _soCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Lama Sholat (mnt)'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _jmCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Lama Jumat (mnt)'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Koreksi Menit per Waktu Sholat',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ),
                        const SizedBox(height: 8),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = constraints.maxWidth < 460 ? 3 : 5;
                            const gap = 8.0;
                            final itemWidth = (constraints.maxWidth - gap * (cols - 1)) / cols;
                            return Wrap(
                              spacing: gap,
                              runSpacing: 10,
                              children: [
                                for (var i = 0; i < 5; i++)
                                  SizedBox(
                                    width: itemWidth,
                                    child: TextField(
                                      controller: _kCtrls[i],
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        labelText: const [
                                          'Subuh',
                                          'Dzuhur',
                                          'Ashar',
                                          'Maghrib',
                                          'Isya',
                                        ][i],
                                        contentPadding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 10,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _saveParams : null,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Simpan Parameter Sholat'),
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

class _QiblaBottomSheet extends StatelessWidget {
  final double latitude;
  final double longitude;
  final double magneticDeclination;
  final Stream<double> compassStream;

  const _QiblaBottomSheet({
    required this.latitude,
    required this.longitude,
    required this.magneticDeclination,
    required this.compassStream,
  });

  @override
  Widget build(BuildContext context) {
    final qiblaBearing = PrayerCalculator.calculateQiblaBearing(latitude, longitude);
    final distanceKm = PrayerCalculator.calculateDistanceToKaabaKm(latitude, longitude);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
      child: StreamBuilder<double>(
        stream: compassStream,
        builder: (context, snapshot) {
          final magHeading = snapshot.data ?? 0.0;
          final trueHeading = (magHeading + magneticDeclination + 360.0) % 360.0;
          final relativeAngleRad = ((qiblaBearing - trueHeading) * math.pi) / 180.0;
          final aligned = ((qiblaBearing - trueHeading + 540) % 360 - 180).abs() < 6;

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Kompas Arah Kiblat (True North)',
                style:
                    Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Sudut Kiblat: ${qiblaBearing.toStringAsFixed(1)}° • Jarak Ka\'bah: ${distanceKm.toStringAsFixed(0)} km • Deklinasi: ${magneticDeclination >= 0 ? '+' : ''}${magneticDeclination.toStringAsFixed(1)}°',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.statusColors.textMuted),
              ),
              const SizedBox(height: 20),
              Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: aligned ? context.statusColors.success : AppTheme.primaryAmber,
                    width: 4,
                  ),
                  color: (aligned ? context.statusColors.success : AppTheme.primaryAmber)
                      .withValues(alpha: 0.08),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Positioned(
                      top: 8,
                      child: Text('U', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const Positioned(
                      bottom: 8,
                      child: Text('S', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const Positioned(
                      right: 10,
                      child: Text('T', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const Positioned(
                      left: 10,
                      child: Text('B', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    Transform.rotate(
                      angle: relativeAngleRad,
                      child: Icon(
                        Icons.navigation_rounded,
                        size: 76,
                        color: aligned ? context.statusColors.success : AppTheme.primaryAmberDark,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                snapshot.hasData
                    ? (aligned
                        ? 'Arah Kiblat tepat di depan (${trueHeading.toStringAsFixed(0)}° sejati)'
                        : 'Arah HP: ${trueHeading.toStringAsFixed(0)}° sejati • Putar ponsel hingga panah mengarah ke atas')
                    : 'Sensor kompas belum terbaca — arah Kiblat berada di ${qiblaBearing.toStringAsFixed(1)}° dari Utara sejati.',
                textAlign: TextAlign.center,
              ),
            ],
          );
        },
      ),
    );
  }
}
