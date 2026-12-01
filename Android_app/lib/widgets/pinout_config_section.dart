import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Editor grid pinout GPIO ESP32 (khusus Custom GPIO atau isi cepat dari preset PCB A–D).
class PinoutEditorSection extends StatelessWidget {
  final JwsPinoutConfig pins;
  final ValueChanged<JwsPinoutConfig> onChanged;

  const PinoutEditorSection({
    super.key,
    required this.pins,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final err = pins.validate(strictConflict: true);
    final entries = <({String label, int val, JwsPinoutConfig Function(int) set})>[
      (label: 'R1', val: pins.r1, set: (v) => pins.copyWith(r1: v)),
      (label: 'G1', val: pins.g1, set: (v) => pins.copyWith(g1: v)),
      (label: 'B1', val: pins.b1, set: (v) => pins.copyWith(b1: v)),
      (label: 'R2', val: pins.r2, set: (v) => pins.copyWith(r2: v)),
      (label: 'G2', val: pins.g2, set: (v) => pins.copyWith(g2: v)),
      (label: 'B2', val: pins.b2, set: (v) => pins.copyWith(b2: v)),
      (label: 'Baris A', val: pins.a, set: (v) => pins.copyWith(a: v)),
      (label: 'Baris B', val: pins.b, set: (v) => pins.copyWith(b: v)),
      (label: 'Baris C', val: pins.c, set: (v) => pins.copyWith(c: v)),
      (label: 'Baris D', val: pins.d, set: (v) => pins.copyWith(d: v)),
      (label: 'Baris E', val: pins.e, set: (v) => pins.copyWith(e: v)),
      (label: 'LAT', val: pins.lat, set: (v) => pins.copyWith(lat: v)),
      (label: 'OE', val: pins.oe, set: (v) => pins.copyWith(oe: v)),
      (label: 'CLK', val: pins.clk, set: (v) => pins.copyWith(clk: v)),
      (label: 'I2C SDA', val: pins.sda, set: (v) => pins.copyWith(sda: v)),
      (label: 'I2C SCL', val: pins.scl, set: (v) => pins.copyWith(scl: v)),
      (label: 'DF RXD2', val: pins.rxd2, set: (v) => pins.copyWith(rxd2: v)),
      (label: 'DF TXD2', val: pins.txd2, set: (v) => pins.copyWith(txd2: v)),
      (label: 'Buzzer', val: pins.buzz, set: (v) => pins.copyWith(buzz: v)),
      (label: 'Relay', val: pins.relay, set: (v) => pins.copyWith(relay: v)),
      (label: 'Switch', val: pins.switchPin, set: (v) => pins.copyWith(switchPin: v)),
    ];

    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.primaryAmber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primaryAmber.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Isi Cepat dari PCB:',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              for (int p = 1; p <= 4; p++)
                ActionChip(
                  label: Text('PCB ${String.fromCharCode(64 + p)}'),
                  onPressed: () => onChanged(JwsPinoutConfig.preset(p)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Isi -1 untuk nonaktif. Pin 6–11 (Flash) dilarang; 34–39 hanya input (Switch/RXD2).',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.statusColors.textMuted,
                ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 560 ? 4 : 3;
              const spacing = 8.0;
              final itemW = (constraints.maxWidth - (cols - 1) * spacing) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: 8,
                children: entries.map((e) {
                  return SizedBox(
                    width: itemW,
                    child: TextFormField(
                      key: ValueKey('pin-${e.label}-${e.val}'),
                      initialValue: e.val.toString(),
                      keyboardType: const TextInputType.numberWithOptions(signed: true),
                      decoration: InputDecoration(
                        labelText: e.label,
                        isDense: true,
                      ),
                      onChanged: (txt) {
                        final parsed = int.tryParse(txt.trim());
                        if (parsed != null) onChanged(e.set(parsed));
                      },
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Buzzer Active High (1=Nyala, 0=Mati)'),
            value: pins.buzzOn == 1,
            onChanged: (v) => onChanged(
              pins.copyWith(buzzOn: v ? 1 : 0, buzzOff: v ? 0 : 1),
            ),
          ),
          if (err != null)
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: context.statusColors.danger.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                err,
                style: TextStyle(
                  color: context.statusColors.danger,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kartu Setup Awal 1-Langkah serta Ekspor/Impor File Config (.json).
class SetupFileConfigCard extends StatelessWidget {
  final bool canSync;
  final bool isBusy;
  final VoidCallback onApplyInitialSetup;
  final VoidCallback onExportConfig;
  final VoidCallback onImportConfig;

  const SetupFileConfigCard({
    super.key,
    required this.canSync,
    required this.isBusy,
    required this.onApplyInitialSetup,
    required this.onExportConfig,
    required this.onImportConfig,
  });

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Setup Awal 1-Langkah & File Config (.json)',
      subtitle:
          'Terapkan WiFi, Panel LED, Pinout GPIO, & Cloud sekaligus, atau cadangkan/unggah templat jws_config.json',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: (canSync && !isBusy) ? onApplyInitialSetup : null,
            icon: const Icon(Icons.rocket_launch_rounded),
            label: const Text('Terapkan Semua Setup Awal (1 Langkah)'),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: isBusy ? null : onExportConfig,
                icon: const Icon(Icons.download_rounded),
                label: const Text('Ekspor Config (.json)'),
              ),
              OutlinedButton.icon(
                onPressed: (canSync && !isBusy) ? onImportConfig : null,
                icon: const Icon(Icons.upload_file_rounded),
                label: const Text('Unggah Config (.json)'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
