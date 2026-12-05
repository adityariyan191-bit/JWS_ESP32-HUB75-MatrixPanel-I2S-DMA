import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/prayer_calculator.dart';
import '../widgets/common_widgets.dart';
import '../widgets/jumat_schedule_card.dart';
import '../widgets/menu_ikon_grid.dart';
import 'pesan_subpages.dart';
import 'tema_warna_page.dart';

/// Halaman editor teks berjalan utama yang ringkas dengan pengaturan gaya & Jum'at di sub-halaman.
class PesanPage extends StatefulWidget {
  final JwsController jws;
  final String? initialSlotKey;
  final int focusSeq;

  const PesanPage({
    super.key,
    required this.jws,
    this.initialSlotKey,
    this.focusSeq = 0,
  });

  @override
  State<PesanPage> createState() => _PesanPageState();
}

class _PesanPageState extends State<PesanPage> {
  int _selectedIdx = 0;
  late final List<TextEditingController> _ctrls;
  late final List<MessageStyle> _styles;
  int _previewReplayKey = 0;
  JwsSettings? _lastSynced;

  int? _indexForSlotKey(String? key) {
    if (key == null || key.isEmpty) return null;
    final idx = MessageSlotDef.firmwareSlots.indexWhere((s) => s.jsonKey == key);
    return idx >= 0 ? idx : null;
  }

  @override
  void initState() {
    super.initState();
    widget.jws.addListener(_onJwsChanged);
    _selectedIdx = _indexForSlotKey(widget.initialSlotKey) ?? 0;
    _ctrls = MessageSlotDef.firmwareSlots
        .map((s) => TextEditingController(text: widget.jws.settings.messages[s.jsonKey] ?? ''))
        .toList();
    _styles = MessageSlotDef.firmwareSlots
        .map((s) => widget.jws.settings.messageStyles[s.jsonKey] ?? const MessageStyle())
        .toList();
    _lastSynced = widget.jws.settings;
  }

  void _onJwsChanged() {
    if (!mounted) return;
    if (!identical(_lastSynced, widget.jws.settings)) {
      _reloadFromController();
    }
  }

  @override
  void didUpdateWidget(covariant PesanPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onJwsChanged);
      widget.jws.addListener(_onJwsChanged);
      _reloadFromController();
    }
    if (widget.focusSeq != oldWidget.focusSeq || widget.initialSlotKey != oldWidget.initialSlotKey) {
      final idx = _indexForSlotKey(widget.initialSlotKey);
      if (idx != null && idx != _selectedIdx) {
        setState(() => _selectedIdx = idx);
      }
    }
  }

  void _reloadFromController() {
    final s = widget.jws.settings;
    _lastSynced = s;
    for (var i = 0; i < MessageSlotDef.firmwareSlots.length; i++) {
      final slot = MessageSlotDef.firmwareSlots[i];
      _ctrls[i].text = s.messages[slot.jsonKey] ?? '';
      _styles[i] = s.messageStyles[slot.jsonKey] ?? const MessageStyle();
    }
    setState(() {});
  }

  @override
  void dispose() {
    widget.jws.removeListener(_onJwsChanged);
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _sendActiveSlot() async {
    final slot = MessageSlotDef.firmwareSlots[_selectedIdx];
    final text = _ctrls[_selectedIdx].text.trim();
    if (text.isEmpty) {
      showAppSnackBar(context, 'Pesan tidak boleh kosong', isError: true);
      return;
    }
    try {
      await widget.jws.saveMessageSlot(slot, text, _styles[_selectedIdx]);
      if (mounted) {
        showAppSnackBar(context, '${slot.label} berhasil dikirim ke panel', isSuccess: true);
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal mengirim pesan: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final slot = MessageSlotDef.firmwareSlots[_selectedIdx];
        final jumatIdx = MessageSlotDef.firmwareSlots.indexWhere((s) => s.jsonKey == 'teks_jumat');
        final upcomingJumat = PrayerCalculator.nextJumatInfo(
          DateTime.now(),
          koreksi: widget.jws.settings.koreksiHijriah,
        );
        final ctrl = _ctrls[_selectedIdx];
        final style = _styles[_selectedIdx];
        final status = context.statusColors;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < MessageSlotDef.firmwareSlots.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(MessageSlotDef.firmwareSlots[i].label),
                              selected: _selectedIdx == i,
                              selectedColor: AppTheme.primaryAmber,
                              onSelected: (_) => setState(() => _selectedIdx = i),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (slot.jsonKey == 'teks_jumat') ...[
                    JumatPasaranEditorCard(jws: widget.jws),
                    const SizedBox(height: 14),
                  ] else if (jumatIdx >= 0) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryAmber.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.primaryAmberDark.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.mosque_rounded,
                            size: 18,
                            color: AppTheme.primaryAmberDark,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Jum\'at mendatang: ${upcomingJumat.titleText} (${upcomingJumat.timingLabel})',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() => _selectedIdx = jumatIdx),
                            child: const Text('Atur 5 Pasaran'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  SectionCard(
                    title: 'Simulasi Panel LED Matrix',
                    trailing: TextButton.icon(
                      onPressed: () => setState(() => _previewReplayKey++),
                      icon: const Icon(Icons.replay_rounded, size: 18),
                      label: const Text('Ulangi'),
                    ),
                    child: PratinjauPanelLedBanner(
                      key: ValueKey(
                        '$_selectedIdx-$_previewReplayKey-${style.font}-${style.effect}-${style.speed}-${style.size}-${style.flags}',
                      ),
                      text: ctrl.text.isEmpty ? 'Pratinjau Teks ${slot.label}' : ctrl.text,
                      style: style,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SectionCard(
                    title: 'Editor ${slot.label}',
                    subtitle: 'Maksimal ${slot.maxLength} karakter • Sinkron via /api/settings',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: ctrl,
                          maxLength: slot.maxLength,
                          maxLines: 3,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: slot.jsonKey == 'teks_jumat'
                                ? 'Khatib : Ust. Fulan | Imam : Ust. Fulan'
                                : (slot.jsonKey == 'teks_kas'
                                    ? 'Saldo : Rp 12.500.000 | Masuk : Rp 1.250.000'
                                    : (slot.jsonKey == 'teks_sholat'
                                        ? 'LURUS DAN RAPATKAN SHAF'
                                        : 'Tulis teks untuk ${slot.label}...')),
                            counterText: '${ctrl.text.length}/${slot.maxLength} karakter',
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () {
                                final cached = widget.jws.settings.messages[slot.jsonKey] ?? '';
                                final cachedStyle =
                                    widget.jws.settings.messageStyles[slot.jsonKey] ??
                                        const MessageStyle();
                                setState(() {
                                  ctrl.text = cached;
                                  _styles[_selectedIdx] = cachedStyle;
                                });
                              },
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Muat Ulang'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => setState(() => ctrl.clear()),
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              label: const Text('Kosongkan'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed:
                              (widget.jws.canSync && !widget.jws.isBusy) ? _sendActiveSlot : null,
                          icon: const Icon(Icons.send_rounded),
                          label: Text('Kirim ${slot.label} ke Panel'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  MenuIkonGrid(
                    items: [
                      MenuIkonItem(
                        ikon: Icons.palette_rounded,
                        judul: 'Warna, Huruf & Animasi',
                        subjudul: 'Atur warna RGB565, font, ukuran & efek gerak',
                        lencana: '${style.size}x • ${style.isRainbow ? "Pelangi" : "Solid"}',
                        warnaAksen: AppTheme.primaryAmberDark,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Gaya & Animasi ${slot.label}',
                          builder: (_) => SubHalamanGayaTeks(
                            jws: widget.jws,
                            slot: slot,
                            teksSaatIni: ctrl.text,
                            gayaAwal: style,
                          ),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.event_note_rounded,
                        judul: 'Petugas Jum\'at 5 Pasaran',
                        subjudul: 'Jadwal Khatib, Imam & Muadzin otomatis',
                        lencana: upcomingJumat.pasaranName,
                        warnaAksen: status.info,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Jadwal Petugas Jum\'at',
                          builder: (_) => SubHalamanPetugasJumat(jws: widget.jws),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.color_lens_rounded,
                        judul: 'Warna Jam & Ikon Bitmap',
                        subjudul: 'Statik RGB565 & Auto RGB seluruh tampilan',
                        lencana: widget.jws.settings.temaWarna.hasAutoRgb
                            ? 'Auto RGB'
                            : (widget.jws.settings.temaWarna.hasCustomColor
                                ? 'Kustom'
                                : 'Bawaan'),
                        warnaAksen: status.success,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Tema Warna & Ikon Bitmap',
                          builder: (_) => SubHalamanTemaWarna(jws: widget.jws),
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
