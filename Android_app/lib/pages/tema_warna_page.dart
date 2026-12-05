import 'dart:async';

import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';

/// Sub-halaman pengaturan tema warna seluruh teks, jam, jadwal & ikon bitmap panel LED.
class SubHalamanTemaWarna extends StatefulWidget {
  final JwsController jws;

  const SubHalamanTemaWarna({super.key, required this.jws});

  @override
  State<SubHalamanTemaWarna> createState() => _SubHalamanTemaWarnaState();
}

class _SubHalamanTemaWarnaState extends State<SubHalamanTemaWarna> {
  static const List<Color> _paletCepat = [
    Color(0xFFFF0000), // Merah
    Color(0xFF00FF00), // Hijau
    Color(0xFFFFFF00), // Kuning
    Color(0xFF00FFFF), // Sian
    Color(0xFFFFFFFF), // Putih
    Color(0xFFFF8800), // Oranye
    Color(0xFFFF00FF), // Magenta
    Color(0xFF3B82F6), // Biru
    Color(0xFFFDBA21), // Emas Al-Jannah
  ];

  static const List<int> _presetJedaMs = [30, 60, 150, 500, 1000, 2500];

  late TemaWarnaPanel _draft;
  JwsSettings? _lastSynced;
  int _filterKategori = 0; // 0 = Semua, 1 = Jam & Teks, 2 = Bitmap & Ikon
  int _jedaGlobalMs = 40;
  Timer? _rgbTimer;
  int _faseTickMs = 0;
  bool _sedangMenyimpan = false;

  @override
  void initState() {
    super.initState();
    widget.jws.addListener(_onJwsChanged);
    _muatDariSettings(widget.jws.settings);
  }

  void _muatDariSettings(JwsSettings s) {
    _lastSynced = s;
    _draft = s.temaWarna;
    _jedaGlobalMs = _draft.element('jam').delayMs;
    _sinkronTimerAutoRgb();
  }

  void _onJwsChanged() {
    if (!mounted) return;
    if (!identical(_lastSynced, widget.jws.settings)) {
      setState(() => _muatDariSettings(widget.jws.settings));
    }
  }

  @override
  void didUpdateWidget(covariant SubHalamanTemaWarna oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onJwsChanged);
      widget.jws.addListener(_onJwsChanged);
      if (!identical(_lastSynced, widget.jws.settings)) {
        _muatDariSettings(widget.jws.settings);
      }
    }
  }

  @override
  void dispose() {
    widget.jws.removeListener(_onJwsChanged);
    _rgbTimer?.cancel();
    super.dispose();
  }

  void _sinkronTimerAutoRgb() {
    if (_draft.hasAutoRgb) {
      _rgbTimer ??= Timer.periodic(const Duration(milliseconds: 90), (_) {
        if (!mounted) return;
        setState(() {
          _faseTickMs = DateTime.now().millisecondsSinceEpoch;
        });
      });
    } else {
      _rgbTimer?.cancel();
      _rgbTimer = null;
    }
  }

  static Color _warnaPelangi(int pos) {
    final p = pos & 0xFF;
    if (p < 85) return Color.fromARGB(255, 255 - p * 3, p * 3, 0);
    if (p < 170) {
      final q = p - 85;
      return Color.fromARGB(255, 0, 255 - q * 3, q * 3);
    }
    final q = p - 170;
    return Color.fromARGB(255, q * 3, 0, 255 - q * 3);
  }

  Color _ambilWarnaAutoRgb(int delayMs, int offsetFase) {
    final jeda = delayMs.clamp(10, 10000);
    final nowMs = _faseTickMs > 0 ? _faseTickMs : DateTime.now().millisecondsSinceEpoch;
    final langkah = nowMs ~/ jeda;
    final geser = jeda < 150 ? langkah : (langkah * 28);
    return _warnaPelangi(geser + offsetFase);
  }

  Color _warnaPratinjau(String key, [int offsetFase = 0]) {
    final cfg = _draft.element(key);
    if (cfg.mode == 1) return cfg.color;
    if (cfg.mode == 2) return _ambilWarnaAutoRgb(cfg.delayMs, offsetFase);
    return MessageStyle.rgb565ToColor(TemaWarnaPanel.presetForKey(key).defaultColor565);
  }

  Future<void> _simpanKePanel() async {
    if (_sedangMenyimpan) return;
    setState(() => _sedangMenyimpan = true);
    try {
      await widget.jws.saveTemaWarna(_draft);
      if (mounted) {
        showAppSnackBar(
          context,
          'Tema warna & ikon bitmap berhasil dikirim ke panel',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Gagal menyimpan tema warna: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _sedangMenyimpan = false);
    }
  }

  void _terapkanBatch({required bool hanyaBitmap, required int mode}) {
    setState(() {
      _draft = _draft.applyBatch(
        bitmapOnly: hanyaBitmap,
        mode: mode,
        delayMs: _jedaGlobalMs,
      );
      _sinkronTimerAutoRgb();
    });
  }

  void _ubahJedaGlobal(int jedaMs) {
    final v = jedaMs.clamp(10, 10000);
    setState(() {
      _jedaGlobalMs = v;
      var updated = _draft;
      for (final p in TemaWarnaPanel.presets) {
        final el = updated.element(p.key);
        if (el.mode == 2) {
          updated = updated.copyWithElement(p.key, el.copyWith(delayMs: v));
        }
      }
      _draft = updated;
      _sinkronTimerAutoRgb();
    });
  }

  Future<void> _resetBawaan() async {
    setState(() {
      _draft = _draft.resetDefaults();
      _jedaGlobalMs = 40;
      _sinkronTimerAutoRgb();
    });
    if (!widget.jws.canSync) return;
    try {
      await widget.jws.resetTemaWarna();
      if (mounted) {
        showAppSnackBar(context, 'Seluruh warna dikembalikan ke bawaan mode', isSuccess: true);
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Reset lokal berhasil, kirim panel gagal: $e', isError: true);
      }
    }
  }

  Future<void> _bukaEditorElemen(ElemenWarnaDef def) async {
    final awal = _draft.element(def.key);
    final hasil = await showModalBottomSheet<ElemenWarnaConfig>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EditorElemenWarnaSheet(
        def: def,
        awal: awal,
        palet: _paletCepat,
        presetJeda: _presetJedaMs,
      ),
    );
    if (hasil == null || !mounted) return;
    setState(() {
      _draft = _draft.copyWithElement(def.key, hasil);
      if (hasil.mode == 2) _jedaGlobalMs = hasil.delayMs;
      _sinkronTimerAutoRgb();
    });
  }

  static List<int> _komponenRgb565(int color565) => [
        (((color565 >> 11) & 0x1F) * 255 / 31).round(),
        (((color565 >> 5) & 0x3F) * 255 / 63).round(),
        ((color565 & 0x1F) * 255 / 31).round(),
      ];

  static String _formatHex565(int color565) {
    final rgb = _komponenRgb565(color565);
    return '#${rgb[0].toRadixString(16).padLeft(2, '0')}'
            '${rgb[1].toRadixString(16).padLeft(2, '0')}'
            '${rgb[2].toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final status = context.statusColors;
    final elemenTerfilter = TemaWarnaPanel.presets.where((p) {
      if (_filterKategori == 1) return !p.isBitmap;
      if (_filterKategori == 2) return p.isBitmap;
      return true;
    }).toList();

    return AnimatedBuilder(
      animation: widget.jws,
      builder: (context, _) {
        final bolehKirim = widget.jws.canSync && !widget.jws.isBusy && !_sedangMenyimpan;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PratinjauTemaPanel(
                    warnaJam: _warnaPratinjau('jam', 0),
                    warnaLabel: _warnaPratinjau('lbl', 18),
                    warnaJadwal: _warnaPratinjau('jdw', 36),
                    warnaTanggal: _warnaPratinjau('tgl', 54),
                    warnaSorot: _warnaPratinjau('srt', 72),
                    warnaTeks: _warnaPratinjau('tks', 90),
                    warnaBmpKiri: _warnaPratinjau('b_kiri', 0),
                    warnaBmpKanan: _warnaPratinjau('b_knan', 85),
                    warnaBmpBingkai: _warnaPratinjau('b_frm', 170),
                    warnaBmpMuadzin: _warnaPratinjau('b_ikn', 42),
                    adaAutoRgb: _draft.hasAutoRgb,
                  ),
                  const SizedBox(height: 14),
                  SectionCard(
                    title: 'Aksi Cepat & Kecepatan Auto RGB',
                    subtitle:
                        'Terapkan Auto RGB ke semua tulisan atau khusus ikon bitmap dalam satu sentuhan',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: () => _terapkanBatch(hanyaBitmap: false, mode: 2),
                                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                                label: const Text('Semua Auto RGB'),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: () => _terapkanBatch(hanyaBitmap: true, mode: 2),
                                icon: const Icon(Icons.image_outlined, size: 18),
                                label: const Text('Semua Ikon Auto RGB'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _resetBawaan,
                                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                                label: const Text('Reset Bawaan'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              const Text(
                                'Jeda Pergantian Auto RGB',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              StatusPill(
                                label: _jedaGlobalMs < 150
                                    ? '$_jedaGlobalMs ms • Halus'
                                    : '$_jedaGlobalMs ms • Tegas',
                                color: status.info,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _presetJedaMs.map((ms) {
                            return ChoiceChip(
                              label: Text('${ms}ms'),
                              selected: _jedaGlobalMs == ms,
                              onSelected: (_) => _ubahJedaGlobal(ms),
                            );
                          }).toList(),
                        ),
                        Slider(
                          value: _jedaGlobalMs.clamp(10, 5000).toDouble(),
                          min: 10,
                          max: 5000,
                          divisions: 99,
                          label: '$_jedaGlobalMs ms',
                          onChanged: (v) => _ubahJedaGlobal(v.round()),
                        ),
                        Text(
                          'Tips: Delay < 150 ms menghasilkan gradasi pelangi halus; >= 150 ms berganti warna tegas tiap interval.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: status.textMuted,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SectionCard(
                    title: 'Daftar Elemen & Ikon Bitmap',
                    subtitle: 'Ketuk salah satu item untuk pilih Bawaan, Statik RGB atau Auto RGB',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('Semua (10)'),
                              selected: _filterKategori == 0,
                              onSelected: (_) => setState(() => _filterKategori = 0),
                            ),
                            ChoiceChip(
                              label: const Text('Jam & Teks (6)'),
                              selected: _filterKategori == 1,
                              onSelected: (_) => setState(() => _filterKategori = 1),
                            ),
                            ChoiceChip(
                              label: const Text('Bitmap & Ikon (4)'),
                              selected: _filterKategori == 2,
                              onSelected: (_) => setState(() => _filterKategori = 2),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final duaKolom = constraints.maxWidth >= 620;
                            if (!duaKolom) {
                              return Column(
                                children: [
                                  for (var i = 0; i < elemenTerfilter.length; i++) ...[
                                    if (i > 0) const SizedBox(height: 8),
                                    _TileElemenWarna(
                                      def: elemenTerfilter[i],
                                      config: _draft.element(elemenTerfilter[i].key),
                                      warnaTampil: _warnaPratinjau(
                                        elemenTerfilter[i].key,
                                        elemenTerfilter[i].id * 22,
                                      ),
                                      hexLabel: _formatHex565(
                                        _draft.element(elemenTerfilter[i].key).color565,
                                      ),
                                      onTap: () => _bukaEditorElemen(elemenTerfilter[i]),
                                    ),
                                  ],
                                ],
                              );
                            }
                            final rows = (elemenTerfilter.length / 2).ceil();
                            return Column(
                              children: [
                                for (var r = 0; r < rows; r++) ...[
                                  if (r > 0) const SizedBox(height: 10),
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        for (var c = 0; c < 2; c++) ...[
                                          if (c > 0) const SizedBox(width: 10),
                                          Expanded(
                                            child: (r * 2 + c) < elemenTerfilter.length
                                                ? _TileElemenWarna(
                                                    def: elemenTerfilter[r * 2 + c],
                                                    config: _draft.element(
                                                      elemenTerfilter[r * 2 + c].key,
                                                    ),
                                                    warnaTampil: _warnaPratinjau(
                                                      elemenTerfilter[r * 2 + c].key,
                                                      elemenTerfilter[r * 2 + c].id * 22,
                                                    ),
                                                    hexLabel: _formatHex565(
                                                      _draft
                                                          .element(elemenTerfilter[r * 2 + c].key)
                                                          .color565,
                                                    ),
                                                    onTap: () => _bukaEditorElemen(
                                                      elemenTerfilter[r * 2 + c],
                                                    ),
                                                  )
                                                : const SizedBox.shrink(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: bolehKirim ? _simpanKePanel : null,
                    icon: _sedangMenyimpan
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_rounded),
                    label: const Text('Simpan Warna ke Panel'),
                  ),
                  if (!widget.jws.canSync) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Hubungkan ke JWS berlisensi aktif untuk menyimpan perubahan ke perangkat.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: status.textMuted,
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PratinjauTemaPanel extends StatelessWidget {
  final Color warnaJam;
  final Color warnaLabel;
  final Color warnaJadwal;
  final Color warnaTanggal;
  final Color warnaSorot;
  final Color warnaTeks;
  final Color warnaBmpKiri;
  final Color warnaBmpKanan;
  final Color warnaBmpBingkai;
  final Color warnaBmpMuadzin;
  final bool adaAutoRgb;

  const _PratinjauTemaPanel({
    required this.warnaJam,
    required this.warnaLabel,
    required this.warnaJadwal,
    required this.warnaTanggal,
    required this.warnaSorot,
    required this.warnaTeks,
    required this.warnaBmpKiri,
    required this.warnaBmpKanan,
    required this.warnaBmpBingkai,
    required this.warnaBmpMuadzin,
    required this.adaAutoRgb,
  });

  @override
  Widget build(BuildContext context) {
    final status = context.statusColors;
    return SectionCard(
      title: 'Pratinjau Panel LED & Ikon Bitmap',
      subtitle: adaAutoRgb
          ? 'Auto RGB sedang aktif pada pratinjau langsung'
          : 'Tampilan simulasi warna setiap elemen & ikon',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF090D16),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: warnaBmpBingkai.withValues(alpha: 0.75), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _KotakIkonBitmap(
                  simbol: 'محمد',
                  label: 'Kiri',
                  warnaIkon: warnaBmpKiri,
                  warnaBingkai: warnaBmpBingkai,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '04',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: warnaJam,
                                height: 1,
                              ),
                            ),
                            Text(
                              ':',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: warnaSorot,
                                height: 1,
                              ),
                            ),
                            Text(
                              '32',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: warnaJam,
                                height: 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'JUM\'AT PAHING • 1448 H',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: warnaTanggal,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          Text(
                            'SUBUH',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: warnaLabel,
                            ),
                          ),
                          Text(
                            '04:28',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: warnaJadwal,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: warnaSorot.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: warnaSorot),
                            ),
                            child: Text(
                              'NEXT',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                color: warnaSorot,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _KotakIkonBitmap(
                  simbol: 'الله',
                  label: 'Kanan',
                  warnaIkon: warnaBmpKanan,
                  warnaBingkai: warnaBmpBingkai,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              height: 2.5,
              decoration: BoxDecoration(
                color: warnaTanggal,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'SELAMAT DATANG DI MASJID AL-JANNAH',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: warnaTeks,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: warnaBmpMuadzin.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: warnaBmpMuadzin.withValues(alpha: 0.8)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.record_voice_over_rounded, size: 14, color: warnaBmpMuadzin),
                      const SizedBox(width: 4),
                      Text(
                        'Muadzin',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: warnaBmpMuadzin,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Kanan/kiri menampilkan simulasi kaligrafi bitmap serta ikon event Adzan & Iqomah.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: status.textMuted.withValues(alpha: 0.85),
                    fontSize: 11,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KotakIkonBitmap extends StatelessWidget {
  final String simbol;
  final String label;
  final Color warnaIkon;
  final Color warnaBingkai;

  const _KotakIkonBitmap({
    required this.simbol,
    required this.label,
    required this.warnaIkon,
    required this.warnaBingkai,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 46, maxWidth: 56, minHeight: 46),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1729),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: warnaBingkai, width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              simbol,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: warnaIkon,
                height: 1.1,
              ),
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              color: warnaIkon.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}

class _TileElemenWarna extends StatelessWidget {
  final ElemenWarnaDef def;
  final ElemenWarnaConfig config;
  final Color warnaTampil;
  final String hexLabel;
  final VoidCallback onTap;

  const _TileElemenWarna({
    required this.def,
    required this.config,
    required this.warnaTampil,
    required this.hexLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final status = context.statusColors;
    final statusTeks = config.mode == 2
        ? 'Auto RGB • ${config.delayMs} ms'
        : (config.mode == 1 ? 'Statik • $hexLabel' : 'Bawaan Mode');

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: config.mode == 2
                      ? const SweepGradient(
                          colors: [
                            Color(0xFFFF0000),
                            Color(0xFFFFFF00),
                            Color(0xFF00FF00),
                            Color(0xFF00FFFF),
                            Color(0xFF3B82F6),
                            Color(0xFFFF00FF),
                            Color(0xFFFF0000),
                          ],
                        )
                      : null,
                  color: config.mode == 2 ? null : warnaTampil,
                  border: Border.all(color: status.border, width: 1.5),
                ),
                child: Icon(
                  def.isBitmap ? Icons.image_rounded : Icons.text_fields_rounded,
                  size: 17,
                  color: warnaTampil.computeLuminance() > 0.5
                      ? const Color(0xFF0F172A)
                      : Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            def.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (def.isBitmap)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: status.info.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Bitmap',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: status.info,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      def.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: status.textMuted,
                            fontSize: 11.5,
                          ),
                    ),
                    const SizedBox(height: 4),
                    StatusPill(
                      label: statusTeks,
                      color: config.mode == 2
                          ? status.info
                          : (config.mode == 1 ? AppTheme.primaryAmberDark : status.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.tune_rounded, size: 18, color: status.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorElemenWarnaSheet extends StatefulWidget {
  final ElemenWarnaDef def;
  final ElemenWarnaConfig awal;
  final List<Color> palet;
  final List<int> presetJeda;

  const _EditorElemenWarnaSheet({
    required this.def,
    required this.awal,
    required this.palet,
    required this.presetJeda,
  });

  @override
  State<_EditorElemenWarnaSheet> createState() => _EditorElemenWarnaSheetState();
}

class _EditorElemenWarnaSheetState extends State<_EditorElemenWarnaSheet> {
  late ElemenWarnaConfig _cfg;

  @override
  void initState() {
    super.initState();
    _cfg = widget.awal;
  }

  Widget _sliderKomponen({
    required String label,
    required int nilai,
    required Color warnaAktif,
    required ValueChanged<int> onUbah,
  }) {
    return Row(
      children: [
        SizedBox(width: 24, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
        Expanded(
          child: Slider(
            value: nilai.toDouble(),
            min: 0,
            max: 255,
            activeColor: warnaAktif,
            onChanged: (v) => onUbah(v.round()),
          ),
        ),
        SizedBox(width: 34, child: Text('$nilai', textAlign: TextAlign.end)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = context.statusColors;
    final c = _cfg.color;
    final rgb = _SubHalamanTemaWarnaState._komponenRgb565(_cfg.color565);
    final r = rgb[0];
    final g = rgb[1];
    final b = rgb[2];
    final hex = _SubHalamanTemaWarnaState._formatHex565(_cfg.color565);

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.def.label,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.def.subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: status.textMuted,
                            ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Mode Warna', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Bawaan Mode'),
                  selected: _cfg.mode == 0,
                  onSelected: (_) => setState(
                    () => _cfg = _cfg.copyWith(
                      mode: 0,
                      color565: widget.def.defaultColor565,
                    ),
                  ),
                ),
                ChoiceChip(
                  label: const Text('Warna Statik'),
                  selected: _cfg.mode == 1,
                  onSelected: (_) => setState(() => _cfg = _cfg.copyWith(mode: 1)),
                ),
                ChoiceChip(
                  label: const Text('Auto RGB'),
                  selected: _cfg.mode == 2,
                  onSelected: (_) => setState(() => _cfg = _cfg.copyWith(mode: 2)),
                ),
              ],
            ),
            if (_cfg.mode == 1) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Pilih Warna Statik', style: TextStyle(fontWeight: FontWeight.w700)),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: c,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: status.border),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(hex, style: TextStyle(fontFamily: 'monospace', color: status.textMuted)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: widget.palet.map((sw) {
                  final sw565 = MessageStyle.colorToRgb565(sw);
                  final dipilih = _cfg.color565 == sw565;
                  return InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() => _cfg = _cfg.copyWith(color565: sw565)),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: sw,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: dipilih ? AppTheme.primaryAmberDark : status.border,
                          width: dipilih ? 3 : 1.5,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              _sliderKomponen(
                label: 'R',
                nilai: r,
                warnaAktif: Colors.red,
                onUbah: (nr) => setState(
                  () => _cfg = _cfg.copyWith(
                    color565: MessageStyle.colorToRgb565(Color.fromARGB(255, nr, g, b)),
                  ),
                ),
              ),
              _sliderKomponen(
                label: 'G',
                nilai: g,
                warnaAktif: Colors.green,
                onUbah: (ng) => setState(
                  () => _cfg = _cfg.copyWith(
                    color565: MessageStyle.colorToRgb565(Color.fromARGB(255, r, ng, b)),
                  ),
                ),
              ),
              _sliderKomponen(
                label: 'B',
                nilai: b,
                warnaAktif: Colors.blue,
                onUbah: (nb) => setState(
                  () => _cfg = _cfg.copyWith(
                    color565: MessageStyle.colorToRgb565(Color.fromARGB(255, r, g, nb)),
                  ),
                ),
              ),
            ],
            if (_cfg.mode == 2) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Delay Auto RGB', style: TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                    '${_cfg.delayMs} ms',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.presetJeda.map((ms) {
                  return ChoiceChip(
                    label: Text('${ms}ms'),
                    selected: _cfg.delayMs == ms,
                    onSelected: (_) => setState(() => _cfg = _cfg.copyWith(delayMs: ms)),
                  );
                }).toList(),
              ),
              Slider(
                value: _cfg.delayMs.clamp(10, 5000).toDouble(),
                min: 10,
                max: 5000,
                divisions: 99,
                label: '${_cfg.delayMs} ms',
                onChanged: (v) => setState(() => _cfg = _cfg.copyWith(delayMs: v.round())),
              ),
            ],
            if (_cfg.mode == 0) ...[
              const SizedBox(height: 12),
              Text(
                'Elemen akan mengikuti warna bawaan masing-masing mode tampilan JWS secara otomatis.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: status.textMuted),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(_cfg),
              icon: const Icon(Icons.check_rounded),
              label: const Text('Terapkan ke Pratinjau'),
            ),
          ],
        ),
      ),
    );
  }
}
