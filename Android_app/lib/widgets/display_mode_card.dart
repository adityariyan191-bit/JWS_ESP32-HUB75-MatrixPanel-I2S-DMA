import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';

/// Kartu pemilih & pratinjau Multi-Mode Tampilan Panel LED HUB75 (0..5).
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
    final activeId = jws.settings.displayMode.clamp(0, 5);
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
          _LedModePreview(mode: activeId, masjidName: masjidName),
          const SizedBox(height: 10),
          Text(
            activeOpt.description,
            style: TextStyle(fontSize: 12.5, color: context.statusColors.textMuted),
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
      _ => Icons.view_quilt_rounded,
    };
  }
}

class _LedModePreview extends StatelessWidget {
  final int mode;
  final String masjidName;

  const _LedModePreview({required this.mode, required this.masjidName});

  @override
  Widget build(BuildContext context) {
    final effective = mode == 5 ? 1 : mode;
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
          height: 1.25,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (effective == 0) ...[
              const Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    '06:35',
                    style: TextStyle(color: Color(0xFFFF4444), fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'SUBUH 04:28',
                    style: TextStyle(color: Color(0xFF4ADE80), fontSize: 10.5, fontWeight: FontWeight.w700),
                  ),
                  Text('JUM KLIWON', style: TextStyle(color: Color(0xFF22D3EE), fontSize: 10)),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                '<< SELAMAT DATANG DI MASJID AL-JANNAH >>',
                style: TextStyle(color: Color(0xFFFACC15), fontSize: 10.5),
                overflow: TextOverflow.ellipsis,
              ),
            ] else if (effective == 1) ...[
              const Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    '06:35:23',
                    style: TextStyle(color: Color(0xFFFACC15), fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('SBH 04:28', style: TextStyle(color: Color(0xFF4ADE80), fontSize: 10.5)),
                      Text('-01:24:10', style: TextStyle(color: Color(0xFF22D3EE), fontSize: 11)),
                    ],
                  ),
                ],
              ),
              const Divider(color: Color(0xFF1D4ED8), height: 8, thickness: 1),
              Text(
                '<< ${masjidName.toUpperCase()} >>',
                style: const TextStyle(color: Color(0xFFFACC15), fontSize: 10.5),
                overflow: TextOverflow.ellipsis,
              ),
            ] else if (effective == 2) ...[
              const Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 2,
                children: [
                  Text('06:35:23', style: TextStyle(color: Color(0xFFFACC15), fontWeight: FontWeight.w700)),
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
              const Text(
                '<< INFO KAJIAN RUTIN BA\'DA MAGHRIB >>',
                style: TextStyle(color: Color(0xFFFACC15), fontSize: 10),
                overflow: TextOverflow.ellipsis,
              ),
            ] else if (effective == 3) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      masjidName.toUpperCase(),
                      style: const TextStyle(color: Color(0xFFFACC15), fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text('06:35', style: TextStyle(color: Color(0xFF4ADE80))),
                ],
              ),
              const Divider(color: Color(0xFF1D4ED8), height: 6, thickness: 1),
              const Text('22 J.AKIR 1448H • JUMAT PAHING', style: TextStyle(color: Color(0xFF22D3EE))),
              const Divider(color: Color(0xFF1D4ED8), height: 6, thickness: 1),
              const Text(
                '<< LURUSKAN DAN RAPATKAN SHAF >>',
                style: TextStyle(color: Colors.white, fontSize: 10),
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
                    style: TextStyle(color: Color(0xFFDC2626), fontSize: 16, fontWeight: FontWeight.w800),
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
              ),
            ],
            if (mode == 5)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'AUTO CYCLE: Bergantian otomatis Mode 0 -> 1 -> 2 -> 3 tiap 20 detik',
                  style: TextStyle(color: Color(0xFFFDBA21), fontSize: 9.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
