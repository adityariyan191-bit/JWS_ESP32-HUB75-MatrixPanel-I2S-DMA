import 'dart:async';

import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../utils/prayer_calculator.dart';

/// Memformat total detik jeda Mode Otomatis menjadi teks ringkas (`1 jam 30 menit`, `15 detik`).
String formatJedaAutoDurasi(int totalDetik) {
  final sec = totalDetik.clamp(3, 86400);
  final j = sec ~/ 3600;
  final m = (sec % 3600) ~/ 60;
  final d = sec % 60;
  final bagian = <String>[
    if (j > 0) '$j jam',
    if (m > 0) '$m menit',
    if (d > 0 || (j == 0 && m == 0)) '$d detik',
  ];
  return bagian.join(' ');
}

/// Pratinjau interaktif simulasi panel LED HUB75 untuk Mode 0..11 dan strip H <= 20.
class LedModePreview extends StatefulWidget {
  final int mode;
  final String masjidName;
  final JwsSettings settings;
  final bool pratinjauStrip16;

  const LedModePreview({
    super.key,
    required this.mode,
    required this.masjidName,
    required this.settings,
    this.pratinjauStrip16 = false,
  });

  @override
  State<LedModePreview> createState() => _LedModePreviewState();
}

class _LedModePreviewState extends State<LedModePreview> {
  static const List<int> _siklusAuto = [0, 1, 2, 3, 4, 6, 7, 8, 9, 10, 11];
  late Timer _animTimer;
  int _tick = 0;
  int _autoIdx = 0;

  @override
  void initState() {
    super.initState();
    _animTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) return;
      setState(() {
        _tick++;
        if (widget.mode == 5 && _tick % 2 == 0) {
          _autoIdx = (_autoIdx + 1) % _siklusAuto.length;
        }
      });
    });
  }

  @override
  void dispose() {
    _animTimer.cancel();
    super.dispose();
  }

  Widget _badgeSisi(bool kiri, int effective) {
    final teks = kiri ? 'محمد' : 'الله';
    final warna = effective == 1
        ? const Color(0xFFFACC15)
        : (effective == 3
            ? Colors.white
            : (effective == 4 ? const Color(0xFF16A34A) : const Color(0xFF4ADE80)));
    final borderClr = effective == 1
        ? const Color(0xFFFACC15)
        : (effective == 3 ? const Color(0xFF22D3EE) : Colors.transparent);
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: effective == 3 ? const Color(0xFF0A1D37) : Colors.transparent,
        borderRadius: BorderRadius.circular(effective == 3 ? 5 : 4),
        border: Border.all(
          color: borderClr,
          width: borderClr == Colors.transparent ? 0 : 1.2,
        ),
      ),
      child: Text(
        teks,
        style: TextStyle(color: warna, fontSize: 9.5, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _kolomJadwal(String label, String jam, {bool sorot = false}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: sorot ? const Color(0xFFFACC15) : const Color(0xFF4ADE80),
            fontSize: 8.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          jam,
          style: TextStyle(
            color: sorot ? Colors.white : const Color(0xFFE879F9),
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (sorot)
          Container(
            width: 18,
            height: 1.5,
            margin: const EdgeInsets.only(top: 1),
            color: const Color(0xFF4ADE80),
          ),
      ],
    );
  }

  Widget _progressBar({double ratio = 0.62, bool shimmer = false}) {
    final fillColor = shimmer
        ? const Color(0xFF22D3EE)
        : ((_tick % 2 == 0) ? const Color(0xFF22D3EE) : const Color(0xFF4ADE80));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth * ratio.clamp(0.15, 0.95);
          return Stack(
            children: [
              Container(height: 2, width: c.maxWidth, color: const Color(0xFF1E3A8A)),
              Container(height: 2, width: w, color: fillColor),
              Positioned(
                left: (w - 2).clamp(0, c.maxWidth - 2),
                top: 0,
                child: Container(width: 2, height: 2, color: Colors.white),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _kolomStrip16({
    required int effective,
    required String masjidName,
    required JwsSettings settings,
    required bool alt,
    required String colon,
    bool paksaAdaptifStrip = false,
  }) {
    final stripTunggal =
        !paksaAdaptifStrip && settings.totalHeightPx <= 20 && settings.totalWidthPx < 64;
    if (stripTunggal) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '11${colon}52',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFFFF3333),
              fontSize: 14,
              fontWeight: FontWeight.w900,
              height: 1.0,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '<< ${masjidName.toUpperCase()} >>',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF22D3EE), fontSize: 10),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      );
    }

    final jamTumpuk = (effective == 11) ||
        (effective != 10 && (effective == 2 || effective == 4 || effective == 8));
    final widgetJam = jamTumpuk
        ? Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Text(
                '08',
                style: TextStyle(
                  color: Color(0xFFFF2A2A),
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  height: 0.95,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(width: 2),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${alt ? "◇" : " "}52',
                    style: const TextStyle(
                      color: Color(0xFFFF2A2A),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      height: 1.0,
                    ),
                  ),
                  Text(
                    '${alt ? "◇" : " "}31',
                    style: const TextStyle(
                      color: Color(0xFFFF2A2A),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ],
          )
        : RichText(
            text: TextSpan(
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 21,
                fontWeight: FontWeight.w900,
                height: 0.95,
                letterSpacing: -0.6,
              ),
              children: [
                const TextSpan(text: '11', style: TextStyle(color: Color(0xFFFF2A9D))),
                TextSpan(text: colon, style: const TextStyle(color: Color(0xFF22FF44))),
                const TextSpan(text: '52', style: TextStyle(color: Color(0xFFFF2A9D))),
              ],
            ),
          );

    final barisAtasTeks = effective == 8
        ? '03-12-2026'
        : (jamTumpuk ? 'ASHAR 15:05' : 'MGRIB 18:08');
    final barisAtasWarna = effective == 8
        ? const Color(0xFF22D3EE)
        : (jamTumpuk ? const Color(0xFF4ADE80) : const Color(0xFFFB923C));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        widgetJam,
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                barisAtasTeks,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: barisAtasWarna,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '<< ${masjidName.toUpperCase()} >>',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF22D3EE),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final effective = widget.mode == 5 ? _siklusAuto[_autoIdx] : widget.mode;
    final paksaAdaptifStrip = effective == 10 || effective == 11;
    final strip16Aktif = paksaAdaptifStrip || (widget.pratinjauStrip16 && effective != 7);
    final pakaiSisi = !strip16Aktif && (effective == 0 || effective == 1 || effective == 3);
    final masjidName = widget.masjidName;
    final settings = widget.settings;
    final alt = _tick % 2 == 1;
    final tri = _tick % 3;
    final colon = alt ? ':' : ' ';
    return Container(
      padding: EdgeInsets.all(strip16Aktif ? 8 : 10),
      decoration: BoxDecoration(
        color: const Color(0xFF050912),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (effective == 7 && alt) ? const Color(0xFF22D3EE) : const Color(0xFF334155),
          width: 1.5,
        ),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          color: Colors.white,
          height: 1.2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (pakaiSisi) ...[_badgeSisi(true, effective), const SizedBox(width: 6)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (strip16Aktif) ...[
                        _kolomStrip16(
                          effective: effective,
                          masjidName: masjidName,
                          settings: settings,
                          alt: alt,
                          colon: colon,
                          paksaAdaptifStrip: paksaAdaptifStrip,
                        ),
                      ] else if (effective == 0) ...[
                        Row(
                          children: [
                            Text(
                              '14${colon}59',
                              style: const TextStyle(
                                color: Color(0xFFFF4444),
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Row(
                                  children: [
                                    _kolomJadwal('DZUHUR', '12:09'),
                                    const SizedBox(width: 6),
                                    _kolomJadwal('ASHAR', '15:26', sorot: true),
                                    const SizedBox(width: 6),
                                    _kolomJadwal('MAGRIB', '18:20'),
                                    const SizedBox(width: 6),
                                    _kolomJadwal("ISYA'", '19:32'),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        _progressBar(ratio: 0.72),
                        Text(
                          '<< ${masjidName.toUpperCase()} >>',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFF22D3EE), fontSize: 9.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else if (effective == 1) ...[
                        Row(
                          children: [
                            Text(
                              '15${colon}09',
                              style: const TextStyle(
                                color: Color(0xFFFF4444),
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.center,
                                child: Row(
                                  children: [
                                    const Text(
                                      'SUBUH',
                                      style: TextStyle(
                                        color: Color(0xFF4ADE80),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      alt ? '-01:12:44' : '04:35',
                                      style: TextStyle(
                                        color: alt
                                            ? const Color(0xFFFACC15)
                                            : const Color(0xFFE879F9),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        _progressBar(ratio: 0.58),
                        Text(
                          '<< ${masjidName.toUpperCase()} >>',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFF22D3EE), fontSize: 9.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else if (effective == 2) ...[
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            Text(
                              '06${colon}35${colon}23',
                              style: const TextStyle(
                                color: Color(0xFFFACC15),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              alt ? 'DZUHUR -01:15:30' : 'NEXT DZUHUR 11:51',
                              style: TextStyle(
                                color: alt ? const Color(0xFF22D3EE) : const Color(0xFF4ADE80),
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                        const Divider(color: Color(0xFF1D4ED8), height: 6, thickness: 1),
                        const Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            Text('SUBUH 04:28', style: TextStyle(color: Colors.white, fontSize: 10)),
                            Text(
                              'DZUHUR 11:51',
                              style: TextStyle(
                                color: Color(0xFFFACC15),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text('ASHAR 15:14', style: TextStyle(color: Color(0xFF22D3EE), fontSize: 10)),
                          ],
                        ),
                        _progressBar(ratio: 0.65),
                        Text(
                          '<< ${masjidName.toUpperCase()} >>',
                          style: const TextStyle(color: Color(0xFFFACC15), fontSize: 10),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else if (effective == 3) ...[
                        Builder(
                          builder: (context) {
                            final upcoming = PrayerCalculator.nextJumatInfo(
                              DateTime.now(),
                              koreksi: settings.koreksiHijriah,
                            );
                            final raw = settings.resolveJumatSchedule(upcoming.pasaranIndex);
                            final duty = JumatPasaranDuty.fromRaw(raw);
                            final kName = duty.khatib.isNotEmpty ? duty.khatib : 'USTADZ';
                            final iName = duty.imam.isNotEmpty ? duty.imam : 'USTADZ';
                            final header = tri == 0
                                ? upcoming.titleText.toUpperCase()
                                : (tri == 1
                                    ? upcoming.timingLabel.toUpperCase()
                                    : 'KHUTBAH 11:51');
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  header,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: tri == 0
                                        ? const Color(0xFFFACC15)
                                        : (tri == 2
                                            ? const Color(0xFF4ADE80)
                                            : const Color(0xFF22D3EE)),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                _progressBar(ratio: (_tick % 5 + 1) * 0.18, shimmer: true),
                                RichText(
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  text: TextSpan(
                                    style: const TextStyle(fontFamily: 'monospace', fontSize: 9.5),
                                    children: [
                                      const TextSpan(text: 'Khatib : ', style: TextStyle(color: Color(0xFF4ADE80))),
                                      TextSpan(text: kName, style: const TextStyle(color: Color(0xFFE879F9))),
                                    ],
                                  ),
                                ),
                                RichText(
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  text: TextSpan(
                                    style: const TextStyle(fontFamily: 'monospace', fontSize: 9.5),
                                    children: [
                                      const TextSpan(text: 'Imam : ', style: TextStyle(color: Color(0xFF4ADE80))),
                                      TextSpan(text: iName, style: const TextStyle(color: Color(0xFFE879F9))),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ] else if (effective == 6) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            RichText(
                              text: TextSpan(
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900,
                                  height: 1.0,
                                ),
                                children: [
                                  const TextSpan(text: '15', style: TextStyle(color: Color(0xFFFF3333))),
                                  TextSpan(text: colon, style: const TextStyle(color: Color(0xFFFACC15))),
                                  const TextSpan(text: '13', style: TextStyle(color: Color(0xFFFF3333))),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'ASHAR',
                                          style: TextStyle(
                                            color: Color(0xFF4ADE80),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          alt ? '-00:12:40' : '15:14',
                                          style: TextStyle(
                                            color: alt ? const Color(0xFFFACC15) : Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _progressBar(ratio: 0.78),
                                  Text(
                                    masjidName.toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF22D3EE),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ] else if (effective == 7) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: alt ? const Color(0xFFFACC15) : const Color(0xFF22D3EE),
                              width: 1.5,
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: ShaderMask(
                            shaderCallback: (bounds) => LinearGradient(
                              colors: alt
                                  ? const [
                                      Color(0xFF22D3EE),
                                      Color(0xFFE879F9),
                                      Color(0xFFFF3333),
                                      Color(0xFFFACC15),
                                      Color(0xFF4ADE80),
                                    ]
                                  : const [
                                      Color(0xFFFF3333),
                                      Color(0xFFFACC15),
                                      Color(0xFF4ADE80),
                                      Color(0xFF22D3EE),
                                      Color(0xFFE879F9),
                                    ],
                            ).createShader(bounds),
                            child: Text(
                              '<< ${masjidName.toUpperCase()} — TEKS RGB PENUH >>',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ] else if (effective == 8) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            RichText(
                              text: TextSpan(
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  height: 1.0,
                                ),
                                children: [
                                  const TextSpan(text: '15', style: TextStyle(color: Color(0xFFFF3333))),
                                  TextSpan(text: colon, style: const TextStyle(color: Color(0xFFFACC15))),
                                  const TextSpan(text: '13', style: TextStyle(color: Color(0xFFFF3333))),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    tri == 0
                                        ? 'KAMIS WAGE'
                                        : (tri == 1 ? '03-12-2026' : "JUM'AT KLIWON"),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: tri == 0
                                          ? const Color(0xFFFACC15)
                                          : (tri == 1
                                              ? const Color(0xFF22D3EE)
                                              : const Color(0xFFE879F9)),
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  _progressBar(ratio: 0.64),
                                  Text(
                                    masjidName.toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF22D3EE),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ] else if (effective == 9) ...[
                        Builder(
                          builder: (context) {
                            final kasRaw = settings.messages['teks_kas']?.trim().isNotEmpty == true
                                ? settings.messages['teks_kas']!.trim()
                                : 'Saldo : Rp 12.500.000 | Masuk : Rp 1.250.000';
                            final rows = kasRaw
                                .split(RegExp(r'[|;]'))
                                .map((e) => e.trim())
                                .where((e) => e.isNotEmpty)
                                .take(2)
                                .toList();
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  alt ? 'LAPORAN KEUANGAN' : 'KAS & INFAQ MASJID',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: alt ? const Color(0xFFFACC15) : const Color(0xFF22D3EE),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                _progressBar(ratio: (_tick % 5 + 1) * 0.18, shimmer: true),
                                for (final row in rows) _kasRowText(row),
                              ],
                            );
                          },
                        ),
                      ] else ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              '23${colon}45',
                              style: const TextStyle(
                                color: Color(0xFFDC2626),
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Text(
                                    'SUBUH 04:28',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Color(0xFF16A34A),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '-04:43:15',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Color(0xFFF59E0B),
                                      fontSize: 9,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        _progressBar(ratio: ((_tick % 6) + 1) / 6.5, shimmer: true),
                        Text(
                          alt ? 'Kamis Wage (Mode Malam)' : '22 Jumadil Akhir 1448H (Mode Tenang)',
                          style: const TextStyle(color: Color(0xFF64748B), fontSize: 10),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                if (pakaiSisi) ...[const SizedBox(width: 6), _badgeSisi(false, effective)],
              ],
            ),
            if (widget.mode == 5)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: InkWell(
                  onTap: () => setState(() => _autoIdx = (_autoIdx + 1) % _siklusAuto.length),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Text(
                        'AUTO CYCLE: Slide Mode $effective (${_autoIdx + 1}/${_siklusAuto.length})',
                        style: const TextStyle(color: Color(0xFFFDBA21), fontSize: 9.5),
                      ),
                      Text(
                        'Jeda ${formatJedaAutoDurasi(widget.settings.autoModeCycleSeconds)}',
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 9.5),
                      ),
                      const Text(
                        'Ketuk pratinjau >>',
                        style: TextStyle(color: Color(0xFF22D3EE), fontSize: 9.5),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _kasRowText(String row) {
    final idx = row.indexOf(':');
    if (idx <= 0) {
      return Text(
        row,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 10.5),
        overflow: TextOverflow.ellipsis,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: row.substring(0, idx + 1),
            style: const TextStyle(color: Color(0xFFFACC15)),
          ),
          TextSpan(
            text: row.substring(idx + 1),
            style: const TextStyle(color: Color(0xFF4ADE80)),
          ),
        ],
      ),
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 10.5),
      overflow: TextOverflow.ellipsis,
    );
  }
}
