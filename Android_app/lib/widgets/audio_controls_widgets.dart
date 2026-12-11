import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../theme/app_theme.dart';
import '../utils/katalog_mp3_jws.dart';

/// Pemilih pasangan Folder SD (`00..13+`) dan Track MP3 (`001..255`) sesuai struktur `MP3 JWS`.
class PemilihFolderTrackAudio extends StatelessWidget {
  final int folder;
  final int track;
  final ValueChanged<int> onFolderChanged;
  final ValueChanged<int> onTrackChanged;
  final String folderLabel;
  final String trackLabel;
  final String? zeroTrackLabel;
  final bool enabled;
  final bool compact;
  final VoidCallback? onTestPlay;
  final String testPlayLabel;

  const PemilihFolderTrackAudio({
    super.key,
    required this.folder,
    required this.track,
    required this.onFolderChanged,
    required this.onTrackChanged,
    this.folderLabel = 'Folder SD',
    this.trackLabel = 'Track MP3',
    this.zeroTrackLabel,
    this.enabled = true,
    this.compact = false,
    this.onTestPlay,
    this.testPlayLabel = 'Uji',
  });

  @override
  Widget build(BuildContext context) {
    final safeFolder = folder.clamp(0, 99);
    final allowZero = zeroTrackLabel != null;
    final maxTrk = batasTrackFolder(safeFolder, currentTrack: allowZero && track == 0 ? 1 : track);
    final safeTrack = allowZero ? track.clamp(0, maxTrk) : track.clamp(1, maxTrk);

    final folderItems = <DropdownMenuItem<int>>[
      for (final f in daftarFolderMp3Jws)
        DropdownMenuItem(
          value: f.kode,
          child: Text(f.labelPilihan, overflow: TextOverflow.ellipsis),
        ),
      if (!daftarFolderMp3Jws.any((f) => f.kode == safeFolder))
        DropdownMenuItem(
          value: safeFolder,
          child: Text(infoFolderMp3(safeFolder).labelPilihan, overflow: TextOverflow.ellipsis),
        ),
    ];

    final trackItems = <DropdownMenuItem<int>>[
      if (allowZero)
        DropdownMenuItem(
          value: 0,
          child: Text(zeroTrackLabel!, overflow: TextOverflow.ellipsis),
        ),
      for (var i = 1; i <= maxTrk; i++)
        DropdownMenuItem(
          value: i,
          child: Text(labelTrackDiFolder(safeFolder, i), overflow: TextOverflow.ellipsis),
        ),
    ];

    final folderField = DropdownButtonFormField<int>(
      key: ValueKey('fld_${folderLabel}_$safeFolder'),
      initialValue: safeFolder,
      isExpanded: true,
      decoration: InputDecoration(labelText: folderLabel, isDense: true),
      items: folderItems,
      onChanged: enabled
          ? (nextFld) {
              if (nextFld == null) return;
              onFolderChanged(nextFld);
              final batasBaru = batasTrackFolder(nextFld);
              if (safeTrack > batasBaru) {
                onTrackChanged(1);
              }
            }
          : null,
    );

    final trackField = DropdownButtonFormField<int>(
      key: ValueKey('trk_${trackLabel}_${safeFolder}_$safeTrack'),
      initialValue: safeTrack,
      isExpanded: true,
      decoration: InputDecoration(labelText: trackLabel, isDense: true),
      items: trackItems,
      onChanged: enabled
          ? (nextTrk) {
              if (nextTrk != null) onTrackChanged(nextTrk);
            }
          : null,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final sempit = constraints.maxWidth < 430;
        final barisInput = sempit
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  folderField,
                  SizedBox(height: compact ? 6 : 8),
                  trackField,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: folderField),
                  const SizedBox(width: 8),
                  Expanded(flex: 6, child: trackField),
                ],
              );

        if (onTestPlay == null) return barisInput;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            barisInput,
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: enabled ? onTestPlay : null,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: Text(testPlayLabel),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Pemilih volume per modul audio (`0` = ikut master/normal, `1..30` = volume khusus) dengan pratinjau real-time.
class SelectorVolumeAudio extends StatelessWidget {
  final String label;
  final int volume;
  final int masterVolume;
  final String zeroLabel;
  final ValueChanged<int> onChanged;
  final ValueChanged<int>? onLivePreview;
  final VoidCallback? onTestPlay;
  final String testPlayLabel;

  const SelectorVolumeAudio({
    super.key,
    required this.label,
    required this.volume,
    required this.masterVolume,
    this.zeroLabel = 'Ikut Master',
    required this.onChanged,
    this.onLivePreview,
    this.onTestPlay,
    this.testPlayLabel = 'Uji',
  });

  @override
  Widget build(BuildContext context) {
    final status = context.statusColors;
    final kustom = volume > 0;
    final efektif = kustom ? volume.clamp(1, 30) : masterVolume.clamp(1, 30);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: kustom
            ? AppTheme.primaryAmber.withValues(alpha: 0.08)
            : status.border.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: kustom
              ? AppTheme.primaryAmber.withValues(alpha: 0.55)
              : status.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.volume_up_rounded, size: 18),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        Text(
                          kustom
                              ? 'Kustom $efektif/30'
                              : '$zeroLabel (${masterVolume.clamp(0, 30)}/30)',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: kustom ? status.warning : status.textMuted,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (onTestPlay != null)
                    OutlinedButton.icon(
                      onPressed: onTestPlay,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      label: Text(testPlayLabel),
                    ),
                  FilterChip(
                    label: Text(kustom ? 'Kustom' : zeroLabel),
                    selected: kustom,
                    visualDensity: VisualDensity.compact,
                    onSelected: (aktif) {
                      final nilaiBaru = aktif ? masterVolume.clamp(1, 30) : 0;
                      onChanged(nilaiBaru);
                      if (aktif) onLivePreview?.call(nilaiBaru);
                    },
                  ),
                ],
              ),
            ],
          ),
          if (kustom) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    min: 1,
                    max: 30,
                    divisions: 29,
                    value: efektif.toDouble(),
                    label: '$efektif',
                    onChanged: (v) => onChanged(v.round()),
                    onChangeEnd: (v) => onLivePreview?.call(v.round()),
                  ),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    '$efektif/30',
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in const <(int, String)>[
                  (8, 'Pelan (8)'),
                  (15, 'Sedang (15)'),
                  (22, 'Lantang (22)'),
                  (30, 'Maks (30)'),
                ])
                  ChoiceChip(
                    label: Text(preset.$2),
                    selected: efektif == preset.$1,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      onChanged(preset.$1);
                      onLivePreview?.call(preset.$1);
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Pemilih Equalizer DFPlayer real-time (`0 = Normal .. 5 = Bass`).
class SelectorEqualizerAudio extends StatelessWidget {
  final int eq;
  final ValueChanged<int> onSelected;
  final String title;

  const SelectorEqualizerAudio({
    super.key,
    required this.eq,
    required this.onSelected,
    this.title = 'Equalizer Audio (Real-Time)',
  });

  @override
  Widget build(BuildContext context) {
    final safeEq = eq.clamp(0, JwsAudioSettings.eqNames.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.equalizer_rounded, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            Text(
              JwsAudioSettings.eqNames[safeEq],
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: context.statusColors.info,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (int i = 0; i < JwsAudioSettings.eqNames.length; i++)
              ChoiceChip(
                label: Text(JwsAudioSettings.eqNames[i]),
                selected: safeEq == i,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onSelected(i),
              ),
          ],
        ),
      ],
    );
  }
}
