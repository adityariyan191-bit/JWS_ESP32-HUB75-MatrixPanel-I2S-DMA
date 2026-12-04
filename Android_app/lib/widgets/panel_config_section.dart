import 'package:flutter/material.dart';
import '../models/jws_models.dart';
import '../theme/app_theme.dart';

/// Bagian reusable untuk mengatur jenis modul LED HUB75, grid 1x1..6x6,
/// wiring chain multi-baris, serta verifikasi batas aman RAM DMA ESP32.
class PanelConfigSection extends StatefulWidget {
  final int panelWidth;
  final int panelHeight;
  final int panelCols;
  final int panelRows;
  final int panelScan;
  final int panelDriver;
  final int panelChain;
  final void Function({
    int? width,
    int? height,
    int? cols,
    int? rows,
    int? scan,
    int? driver,
    int? chain,
  }) onChanged;

  const PanelConfigSection({
    super.key,
    required this.panelWidth,
    required this.panelHeight,
    required this.panelCols,
    required this.panelRows,
    required this.panelScan,
    required this.panelDriver,
    required this.panelChain,
    required this.onChanged,
  });

  @override
  State<PanelConfigSection> createState() => _PanelConfigSectionState();
}

class _PanelConfigSectionState extends State<PanelConfigSection> {
  late final TextEditingController _widthCtrl;
  late final TextEditingController _heightCtrl;

  @override
  void initState() {
    super.initState();
    _widthCtrl = TextEditingController(text: widget.panelWidth.toString());
    _heightCtrl = TextEditingController(text: widget.panelHeight.toString());
  }

  @override
  void didUpdateWidget(covariant PanelConfigSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wStr = widget.panelWidth.toString();
    final hStr = widget.panelHeight.toString();
    if (oldWidget.panelWidth != widget.panelWidth && _widthCtrl.text != wStr) {
      _widthCtrl.text = wStr;
    }
    if (oldWidget.panelHeight != widget.panelHeight && _heightCtrl.text != hStr) {
      _heightCtrl.text = hStr;
    }
  }

  @override
  void dispose() {
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    super.dispose();
  }

  String _detectPresetId() {
    for (final p in JwsSettings.panelModulePresets) {
      if (p.width == widget.panelWidth &&
          p.height == widget.panelHeight &&
          p.scan == widget.panelScan) {
        return p.id;
      }
    }
    return 'custom';
  }

  @override
  Widget build(BuildContext context) {
    final totalW = widget.panelWidth * widget.panelCols;
    final totalH = widget.panelHeight * widget.panelRows;
    final totalPanel = widget.panelCols * widget.panelRows;
    final totalPx = totalW * totalH;
    final melebihiDma = totalPx > 24576;
    final nonAktifDoubleBuff = totalPx > 8192 && !melebihiDma;
    final status = context.statusColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('preset_${_detectPresetId()}'),
          initialValue: _detectPresetId(),
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Preset Modul Panel LED'),
          items: [
            const DropdownMenuItem(
              value: 'custom',
              child: Text('Custom (Ukuran Manual)', overflow: TextOverflow.ellipsis),
            ),
            for (final p in JwsSettings.panelModulePresets)
              DropdownMenuItem(
                value: p.id,
                child: Text(p.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v == null || v == 'custom') return;
            final match = JwsSettings.panelModulePresets.where((p) => p.id == v).firstOrNull;
            if (match == null) return;
            _widthCtrl.text = match.width.toString();
            _heightCtrl.text = match.height.toString();
            widget.onChanged(
              width: match.width,
              height: match.height,
              scan: match.scan,
            );
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _widthCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Lebar/Modul (px)'),
                onChanged: (val) {
                  final parsed = int.tryParse(val.trim());
                  if (parsed != null && parsed >= 8 && parsed <= 255) {
                    widget.onChanged(width: parsed);
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _heightCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Tinggi/Modul (px)'),
                onChanged: (val) {
                  final parsed = int.tryParse(val.trim());
                  if (parsed != null && parsed >= 8 && parsed <= 255) {
                    widget.onChanged(height: parsed);
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey('cols_${widget.panelCols}'),
                initialValue: widget.panelCols.clamp(1, 6),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Panel Horizontal (Kolom)'),
                items: [
                  for (var c = 1; c <= 6; c++)
                    DropdownMenuItem(
                      value: c,
                      child: Text('$c Panel', overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) widget.onChanged(cols: v);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey('rows_${widget.panelRows}'),
                initialValue: widget.panelRows.clamp(1, 6),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Baris Vertikal (Row)'),
                items: [
                  for (var r = 1; r <= 6; r++)
                    DropdownMenuItem(
                      value: r,
                      child: Text('$r Baris', overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) widget.onChanged(rows: v);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey('scan_${widget.panelScan}'),
                initialValue: widget.panelScan.clamp(0, 4),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Scan Mode'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('1/16 Scan', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 1, child: Text('1/8 Scan', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 2, child: Text('1/4 Scan', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 3, child: Text('1/32 Scan', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 4, child: Text('1/20 Scan', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  if (v != null) widget.onChanged(scan: v);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey('driver_${widget.panelDriver}'),
                initialValue: widget.panelDriver.clamp(0, 3),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Driver IC'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('SHIFTREG', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 1, child: Text('FM6126A', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 2, child: Text('ICN2038S', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 3, child: Text('MBI5124', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  if (v != null) widget.onChanged(driver: v);
                },
              ),
            ),
          ],
        ),
        if (widget.panelRows > 1 || widget.panelChain > 0) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<int>(
            key: ValueKey('chain_${widget.panelChain}'),
            initialValue: widget.panelChain.clamp(0, 4),
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Urutan Kabel Multi-Baris (VirtualMatrix)'),
            items: const [
              DropdownMenuItem(
                value: 0,
                child: Text('Otomatis (Sesuai Jumlah Baris)', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: 1,
                child: Text('Serpentine Mulai Atas-Kiri (Zig-Zag)', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: 2,
                child: Text('Serpentine Mulai Bawah-Kiri (Zig-Zag)', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: 3,
                child: Text('Sejajar Baris Atas ke Bawah', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: 4,
                child: Text('Sejajar Baris Bawah ke Atas', overflow: TextOverflow.ellipsis),
              ),
            ],
            onChanged: (v) {
              if (v != null) widget.onChanged(chain: v);
            },
          ),
        ],
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: (melebihiDma
                    ? status.danger
                    : nonAktifDoubleBuff
                        ? status.warning
                        : status.info)
                .withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: (melebihiDma
                      ? status.danger
                      : nonAktifDoubleBuff
                          ? status.warning
                          : status.info)
                  .withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                melebihiDma ? Icons.error_outline_rounded : Icons.aspect_ratio_rounded,
                size: 18,
                color: melebihiDma
                    ? status.danger
                    : nonAktifDoubleBuff
                        ? status.warning
                        : status.info,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  melebihiDma
                      ? 'Total $totalW×$totalH px ($totalPanel panel = $totalPx px) melebihi batas aman DMA ESP32 tanpa PSRAM (maks 24.576 px). ESP32 akan fallback aman ke 1x1.'
                      : nonAktifDoubleBuff
                          ? 'Resolusi aktif: $totalW×$totalH px (${widget.panelCols}×${widget.panelRows} = $totalPanel panel • $totalPx px). Double-buffer DMA dimatikan otomatis demi hemat RAM.'
                          : 'Resolusi aktif: $totalW×$totalH px (${widget.panelCols}×${widget.panelRows} = $totalPanel panel • $totalPx px).',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
