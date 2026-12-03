import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/prayer_calculator.dart';
import 'common_widgets.dart';

/// Kartu pemilih & pratinjau Multi-Mode Tampilan Panel LED HUB75 (0..7).
class DisplayModeSelectorCard extends StatelessWidget {
  final JwsController jws;

  const DisplayModeSelectorCard({super.key, required this.jws});

  Future<void> _pilihMode(BuildContext context, JwsDisplayModeOption opt) async {
    try {
      await jws.setDisplayMode(opt.id);
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Mode tampilan diubah ke "${opt.label}"',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Mode disimpan lokal; gagal kirim ke panel: $e',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeId = jws.settings.displayMode.clamp(0, 9);
    final activeOpt = JwsDisplayModeOption.presets[activeId];
    final masjidName = jws.settings.messages['n_masjid']?.trim().isNotEmpty == true
        ? jws.settings.messages['n_masjid']!.trim()
        : 'MASJID AL-JANNAH';

    return SectionCard(
      title: 'Mode Tampilan Panel LED',
      subtitle: 'Ganti tata letak panel LED secara instan tanpa restart',
      trailing: StatusPill(
        label: activeOpt.label,
        color: AppTheme.primaryAmberDark,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LedModePreview(mode: activeId, masjidName: masjidName, settings: jws.settings),
          const SizedBox(height: 8),
          Text(
            activeOpt.description,
            style: TextStyle(fontSize: 12.5, color: context.statusColors.textMuted),
          ),
          const SizedBox(height: 4),
          Text(
            'Saat masuk waktu: Adzan (Kufi + Muadzin) -> Menuju Iqomah -> "LURUS DAN RAPATKAN SHAF".',
            style: TextStyle(fontSize: 11.5, color: context.statusColors.textMuted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: JwsDisplayModeOption.presets.map((opt) {
              final selected = opt.id == activeId;
              return ChoiceChip(
                selected: selected,
                label: Text('${opt.id}. ${opt.label}'),
                avatar: Icon(
                  _ikonUntukMode(opt.id),
                  size: 16,
                  color: selected ? AppTheme.primaryAmberDark : null,
                ),
                onSelected: jws.isBusy
                    ? null
                    : (_) {
                        if (!selected) {
                          _pilihMode(context, opt);
                        }
                      },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  static IconData _ikonUntukMode(int id) {
    return switch (id) {
      1 => Icons.timer_rounded,
      2 => Icons.view_column_rounded,
      3 => Icons.mosque_rounded,
      4 => Icons.nightlight_round,
      5 => Icons.autorenew_rounded,
      6 => Icons.access_time_filled_rounded,
      7 => Icons.subtitles_rounded,
      8 => Icons.calendar_month_rounded,
      9 => Icons.account_balance_wallet_rounded,
      _ => Icons.view_quilt_rounded,
    };
  }
}

class _LedModePreview extends StatelessWidget {
  final int mode;
  final String masjidName;
  final JwsSettings settings;

  const _LedModePreview({
    required this.mode,
    required this.masjidName,
    required this.settings,
  });

  Widget _badgeSisi(bool kiri, int effective) {
    final teks = kiri ? 'محمد' : 'الله';
    final warna = effective == 1
        ? const Color(0xFFFACC15)
        : (effective == 3 ? Colors.white : const Color(0xFF4ADE80));
    final borderClr = effective == 1
        ? const Color(0xFFFACC15)
        : (effective == 3 ? const Color(0xFF22D3EE) : Colors.transparent);
    return Container(
      width: 26,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: effective == 3 ? const Color(0xFF0A1D37) : Colors.transparent,
        borderRadius: BorderRadius.circular(effective == 3 ? 3 : 2),
        border: Border.all(
          color: borderClr,
          width: borderClr == Colors.transparent ? 0 : 1.2,
        ),
      ),
      child: Text(
        teks,
        style: TextStyle(color: warna, fontSize: 10, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _kolomJadwal(String label, String jam) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 8.5, fontWeight: FontWeight.w700),
        ),
        Text(
          jam,
          style: const TextStyle(color: Color(0xFFE879F9), fontSize: 8.5, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final effective = mode == 5 ? 0 : mode;
    final pakaiSisi = effective == 0 || effective == 1 || effective == 3;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF050912),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155), width: 1.5),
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
                      if (effective == 0) ...[
                        Row(
                          children: [
                            const Text(
                              '14:59',
                              style: TextStyle(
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
                                    _kolomJadwal('DZH', '12:09'),
                                    const SizedBox(width: 6),
                                    _kolomJadwal('ASH', '15:26'),
                                    const SizedBox(width: 6),
                                    _kolomJadwal('MGB', '18:20'),
                                    const SizedBox(width: 6),
                                    _kolomJadwal('ISY', '19:32'),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(color: Color(0xFF1D4ED8), height: 6, thickness: 1),
                        Text(
                          '<< ${masjidName.toUpperCase()} >>',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFF22D3EE), fontSize: 9.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else if (effective == 1) ...[
                        Row(
                          children: [
                            const Text(
                              '15:09',
                              style: TextStyle(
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
                                  children: const [
                                    Text(
                                      'SUBUH',
                                      style: TextStyle(
                                        color: Color(0xFF4ADE80),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      '04:35',
                                      style: TextStyle(
                                        color: Color(0xFFE879F9),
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
                        const Divider(color: Color(0xFF1D4ED8), height: 6, thickness: 1),
                        Text(
                          '<< ${masjidName.toUpperCase()} >>',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFF22D3EE), fontSize: 9.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else if (effective == 2) ...[
                        const Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            Text(
                              '06:35:23',
                              style: TextStyle(color: Color(0xFFFACC15), fontWeight: FontWeight.w700),
                            ),
                            Text('NEXT DZH 11:51', style: TextStyle(color: Color(0xFF4ADE80), fontSize: 10.5)),
                          ],
                        ),
                        const Divider(color: Color(0xFF1D4ED8), height: 6, thickness: 1),
                        const Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            Text('SBH 04:28', style: TextStyle(color: Colors.white, fontSize: 10.5)),
                            Text('DZH 11:51', style: TextStyle(color: Color(0xFF4ADE80), fontSize: 10.5)),
                            Text('ASH 15:14', style: TextStyle(color: Color(0xFF22D3EE), fontSize: 10.5)),
                          ],
                        ),
                        const Divider(color: Color(0xFF1D4ED8), height: 6, thickness: 1),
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
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '${upcoming.titleText.toUpperCase()} • ${upcoming.timingLabel.toUpperCase()}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xFFFACC15),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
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
                              text: const TextSpan(
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900,
                                  height: 1.0,
                                ),
                                children: [
                                  TextSpan(text: '15', style: TextStyle(color: Color(0xFFFF3333))),
                                  TextSpan(text: ':', style: TextStyle(color: Color(0xFFFACC15))),
                                  TextSpan(text: '13', style: TextStyle(color: Color(0xFFFF3333))),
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
                                      children: const [
                                        Text(
                                          'ASHAR',
                                          style: TextStyle(
                                            color: Color(0xFF4ADE80),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        SizedBox(width: 6),
                                        Text(
                                          '15:14',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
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
                            border: Border.all(color: const Color(0xFF22D3EE), width: 1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: ShaderMask(
                            shaderCallback: (bounds) => const LinearGradient(
                              colors: [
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
                              text: const TextSpan(
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  height: 1.0,
                                ),
                                children: [
                                  TextSpan(text: '15', style: TextStyle(color: Color(0xFFFF3333))),
                                  TextSpan(text: ':', style: TextStyle(color: Color(0xFFFACC15))),
                                  TextSpan(text: '13', style: TextStyle(color: Color(0xFFFF3333))),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'Kamis Wage • 22 Jumadil Akhir 1448',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xFFFACC15),
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const Divider(color: Color(0xFF3B82F6), height: 4, thickness: 1),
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
                        const Text(
                          'KAS & INFAQ MASJID',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF22D3EE),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Divider(color: Color(0xFF3B82F6), height: 4, thickness: 1),
                        const Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: 'Saldo : ', style: TextStyle(color: Color(0xFFFACC15))),
                              TextSpan(text: 'Rp 12.500.000', style: TextStyle(color: Color(0xFF4ADE80))),
                            ],
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 10.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: 'Masuk : ', style: TextStyle(color: Color(0xFFFACC15))),
                              TextSpan(text: 'Rp 1.250.000', style: TextStyle(color: Color(0xFF4ADE80))),
                            ],
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 10.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else ...[
                        const Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              '23:45',
                              style: TextStyle(
                                color: Color(0xFFDC2626),
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'SBH 04:28 -04:43:15',
                              style: TextStyle(color: Color(0xFF16A34A), fontSize: 10.5),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          '22 Jumadil Akhir 1448H (Mode Tenang)',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 10),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                if (pakaiSisi) ...[const SizedBox(width: 6), _badgeSisi(false, effective)],
              ],
            ),
            if (mode == 5)
              const Padding(
                padding: EdgeInsets.only(top: 5),
                child: Text(
                  'AUTO CYCLE: Bergantian otomatis Mode 0, 1, 2, 3, 6 tiap 20 detik',
                  style: TextStyle(color: Color(0xFFFDBA21), fontSize: 9.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
