import 'dart:async';

import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/jumat_schedule_card.dart';
import '../widgets/menu_ikon_grid.dart';

/// Widget pratinjau simulasi tampilan LED Matrix berjalan/diam/berkedip.
class PratinjauPanelLedBanner extends StatefulWidget {
  final String text;
  final MessageStyle style;

  const PratinjauPanelLedBanner({
    super.key,
    required this.text,
    required this.style,
  });

  @override
  State<PratinjauPanelLedBanner> createState() => _PratinjauPanelLedBannerState();
}

class _PratinjauPanelLedBannerState extends State<PratinjauPanelLedBanner>
    with SingleTickerProviderStateMixin {
  late AnimationController _anim;
  bool _blinkVisible = true;
  Timer? _blinkTimer;

  @override
  void initState() {
    super.initState();
    final msPerLoop = (widget.style.speed * 70).clamp(1500, 9000);
    _anim = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: msPerLoop),
    )..repeat();
    if (widget.style.effect == 2) {
      _blinkTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (mounted) setState(() => _blinkVisible = !_blinkVisible);
      });
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    _blinkTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseFont = switch (widget.style.font.clamp(0, 7)) {
      0 => 13.0,
      1 => 17.0,
      2 => 14.0,
      3 => 15.0,
      4 => 16.0,
      5 => 17.0,
      6 => 18.0,
      _ => 18.0,
    };
    final fontSize = (baseFont * (1.0 + (widget.style.size.clamp(1, 4) - 1) * 0.25))
        .clamp(13.0, 32.0);
    final textColor = widget.style.isRainbow ? Colors.white : widget.style.color;
    final textStyle = TextStyle(
      color: textColor,
      fontSize: fontSize,
      fontWeight:
          (widget.style.isBold || widget.style.font >= 4) ? FontWeight.w900 : FontWeight.w600,
      fontFamily: switch (widget.style.font.clamp(0, 7)) {
        2 || 3 => 'monospace',
        7 => 'serif',
        _ => null,
      },
      letterSpacing: widget.style.isBold ? 2.4 : 1.4,
      shadows: [
        Shadow(color: widget.style.color.withValues(alpha: 0.65), blurRadius: 8),
      ],
    );

    Widget buildLabel({bool singleLine = true}) {
      final t = Text(
        widget.text,
        style: textStyle,
        maxLines: singleLine ? 1 : null,
        softWrap: !singleLine,
        overflow: singleLine ? TextOverflow.visible : TextOverflow.ellipsis,
      );
      if (!widget.style.isRainbow) return t;
      return ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          colors: [
            Color(0xFFFF3333),
            Color(0xFFFACC15),
            Color(0xFF4ADE80),
            Color(0xFF22D3EE),
            Color(0xFFE879F9),
          ],
        ).createShader(bounds),
        child: t,
      );
    }

    final borderColor = widget.style.hasBorder
        ? (widget.style.isRainbow ? const Color(0xFF22D3EE) : widget.style.color)
        : const Color(0xFF334155);

    return Container(
      height: 68,
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: const Color(0xFF070A0F),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: widget.style.hasBorder ? 2 : 1),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (widget.style.effect == 1) {
            return Center(child: buildLabel(singleLine: false));
          }
          if (widget.style.effect == 2) {
            return Center(
              child: AnimatedOpacity(
                opacity: _blinkVisible ? 1 : 0,
                duration: const Duration(milliseconds: 120),
                child: buildLabel(singleLine: false),
              ),
            );
          }
          if (widget.style.effect == 3) {
            return AnimatedBuilder(
              animation: _anim,
              builder: (context, child) {
                final t = _anim.value <= 0.5 ? _anim.value * 2 : (1 - _anim.value) * 2;
                final dx = (t - 0.5) * 48;
                return Center(
                  child: Transform.translate(offset: Offset(dx, 0), child: buildLabel()),
                );
              },
            );
          }
          return AnimatedBuilder(
            animation: _anim,
            builder: (context, child) {
              final dx = constraints.maxWidth - (_anim.value * (constraints.maxWidth + 320));
              return Center(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Transform.translate(offset: Offset(dx, 0), child: buildLabel()),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Sub-halaman pengaturan Warna RGB565, Jenis Font, Ukuran & Animasi Teks.
class SubHalamanGayaTeks extends StatefulWidget {
  final JwsController jws;
  final MessageSlotDef slot;
  final String teksSaatIni;
  final MessageStyle gayaAwal;

  const SubHalamanGayaTeks({
    super.key,
    required this.jws,
    required this.slot,
    required this.teksSaatIni,
    required this.gayaAwal,
  });

  @override
  State<SubHalamanGayaTeks> createState() => _SubHalamanGayaTeksState();
}

class _SubHalamanGayaTeksState extends State<SubHalamanGayaTeks> {
  static const List<Color> _presetColors = [
    Color(0xFFFF0000),
    Color(0xFFFFFF00),
    Color(0xFF00FF00),
    Color(0xFF00FFFF),
    Color(0xFF3B82F6),
    Color(0xFFFF00FF),
    Color(0xFFFFFFFF),
  ];

  late MessageStyle _style;
  late String _teksDraft;
  JwsSettings? _lastSynced;
  bool _dirty = false;
  int _previewReplayKey = 0;

  @override
  void initState() {
    super.initState();
    _style = widget.gayaAwal;
    _teksDraft = widget.teksSaatIni;
    _lastSynced = widget.jws.settings;
    widget.jws.addListener(_onJwsChanged);
  }

  void _onJwsChanged() {
    if (!mounted) return;
    if (!identical(_lastSynced, widget.jws.settings)) {
      _lastSynced = widget.jws.settings;
      if (!_dirty) {
        setState(() {
          _style = widget.jws.settings.messageStyles[widget.slot.jsonKey] ?? _style;
          final msg = widget.jws.settings.messages[widget.slot.jsonKey];
          if (msg != null && msg.isNotEmpty) _teksDraft = msg;
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant SubHalamanGayaTeks oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jws != widget.jws) {
      oldWidget.jws.removeListener(_onJwsChanged);
      widget.jws.addListener(_onJwsChanged);
    }
  }

  @override
  void dispose() {
    widget.jws.removeListener(_onJwsChanged);
    super.dispose();
  }

  void _ubahStyle(MessageStyle next) {
    setState(() {
      _dirty = true;
      _style = next;
    });
  }

  Widget _sliderRgb(String label, int value, Color activeColor, ValueChanged<int> onChanged) {
    return Row(
      children: [
        SizedBox(
          width: 20,
          child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: activeColor)),
        ),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: 0,
            max: 255,
            activeColor: activeColor,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
        SizedBox(
          width: 32,
          child: Text('$value', textAlign: TextAlign.end),
        ),
      ],
    );
  }

  Future<void> _simpanDanKirim() async {
    final teks = _teksDraft.trim().isNotEmpty
        ? _teksDraft.trim()
        : (widget.jws.settings.messages[widget.slot.jsonKey] ?? '');
    if (teks.isEmpty) {
      showAppSnackBar(
        context,
        'Isi teks pesan di layar sebelumnya terlebih dahulu',
        isError: true,
      );
      return;
    }
    try {
      await widget.jws.saveMessageSlot(widget.slot, teks, _style);
      if (mounted) {
        setState(() => _dirty = false);
        showAppSnackBar(
          context,
          'Gaya & animasi ${widget.slot.label} dikirim ke panel',
          isSuccess: true,
        );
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
        final hue = HSVColor.fromColor(_style.color).hue;
        final rVal = (((_style.color565 >> 11) & 0x1F) * 255 / 31).round();
        final gVal = (((_style.color565 >> 5) & 0x3F) * 255 / 63).round();
        final bVal = ((_style.color565 & 0x1F) * 255 / 31).round();
        final hexRgb =
            '#${rVal.toRadixString(16).padLeft(2, '0')}${gVal.toRadixString(16).padLeft(2, '0')}${bVal.toRadixString(16).padLeft(2, '0')}'
                .toUpperCase();

        return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        wadahKontenResponsif(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionCard(
                title: 'Simulasi Panel LED Matrix',
                trailing: TextButton.icon(
                  onPressed: () => setState(() => _previewReplayKey++),
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: const Text('Ulangi'),
                ),
                child: PratinjauPanelLedBanner(
                  key: ValueKey(
                    'sub-$_previewReplayKey-${_style.font}-${_style.effect}-${_style.speed}-${_style.size}-${_style.flags}',
                  ),
                  text: _teksDraft.isEmpty
                      ? 'Pratinjau Teks ${widget.slot.label}'
                      : _teksDraft,
                  style: _style,
                ),
              ),
              const SizedBox(height: 14),
              SectionCard(
                title: 'Tampilan & Animasi ${widget.slot.label}',
                subtitle: 'Warna RGB565, ukuran, pelangi, bingkai & efek disimpan ke controller',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          const Text('Warna Teks RGB', style: TextStyle(fontWeight: FontWeight.w600)),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: _style.color,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: context.statusColors.border),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '$hexRgb ($rVal,$gVal,$bVal)',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  color: context.statusColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: _presetColors.map((c) {
                        final c565 = MessageStyle.colorToRgb565(c);
                        final selected = _style.color565 == c565;
                        return GestureDetector(
                          onTap: () => _ubahStyle(_style.copyWith(color565: c565)),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? AppTheme.primaryAmberDark
                                    : context.statusColors.border,
                                width: selected ? 3 : 1,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const SizedBox(width: 28, child: Text('Hue')),
                        Expanded(
                          child: Slider(
                            value: hue,
                            min: 0,
                            max: 360,
                            onChanged: (v) {
                              final c = HSVColor.fromAHSV(1, v, 1, 1).toColor();
                              setState(() {
                                _dirty = true;
                                _style = _style.copyWith(color565: MessageStyle.colorToRgb565(c));
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    _sliderRgb('R', rVal, Colors.redAccent, (nextR) {
                      final c565 =
                          MessageStyle.colorToRgb565(Color.fromARGB(255, nextR, gVal, bVal));
                      setState(() {
                        _dirty = true;
                        _style = _style.copyWith(color565: c565);
                      });
                    }),
                    _sliderRgb('G', gVal, Colors.green, (nextG) {
                      final c565 =
                          MessageStyle.colorToRgb565(Color.fromARGB(255, rVal, nextG, bVal));
                      setState(() {
                        _dirty = true;
                        _style = _style.copyWith(color565: c565);
                      });
                    }),
                    _sliderRgb('B', bVal, Colors.blueAccent, (nextB) {
                      final c565 =
                          MessageStyle.colorToRgb565(Color.fromARGB(255, rVal, gVal, nextB));
                      setState(() {
                        _dirty = true;
                        _style = _style.copyWith(color565: c565);
                      });
                    }),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            key: ValueKey('gaya_font_${_style.font.clamp(0, 7)}'),
                            initialValue: _style.font.clamp(0, 7),
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Font Panel'),
                            items: const [
                              DropdownMenuItem(
                                value: 0,
                                child: Text('Tahoma 5 (Ramping)', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 1,
                                child: Text('Tahoma 8 (Halus)', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 2,
                                child: Text('Tekno Kotak', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 3,
                                child: Text('Font 5x7 (JWS)', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 4,
                                child: Text('Sans Tebal', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 5,
                                child: Text('Condensed Bold', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 6,
                                child: Text('Roboto Bold', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 7,
                                child: Text('Serif Klasik', overflow: TextOverflow.ellipsis),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) _ubahStyle(_style.copyWith(font: v));
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            key: ValueKey('gaya_size_${_style.size.clamp(1, 4)}'),
                            initialValue: _style.size.clamp(1, 4),
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Ukuran Teks'),
                            items: const [
                              DropdownMenuItem(
                                value: 1,
                                child: Text('1x Normal', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 2,
                                child: Text('2x Besar', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 3,
                                child: Text('3x Ekstra', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 4,
                                child: Text('4x Penuh', overflow: TextOverflow.ellipsis),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) _ubahStyle(_style.copyWith(size: v));
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      key: ValueKey('gaya_effect_${_style.effect.clamp(0, 3)}'),
                      initialValue: _style.effect.clamp(0, 3),
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Efek Gerak'),
                      items: const [
                        DropdownMenuItem(
                          value: 0,
                          child: Text('Geser Kiri', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 1,
                          child: Text('Diam / Statis', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 2,
                          child: Text('Berkedip', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 3,
                          child: Text('Bolak-Balik', overflow: TextOverflow.ellipsis),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) _ubahStyle(_style.copyWith(effect: v));
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Text('Jeda Gerak'),
                        Expanded(
                          child: Slider(
                            value: _style.speed.clamp(10, 120).toDouble(),
                            min: 10,
                            max: 120,
                            onChanged: (v) => _ubahStyle(_style.copyWith(speed: v.round())),
                          ),
                        ),
                        Text('${_style.speed} ms'),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Tebal (Bold)'),
                      value: _style.isBold,
                      onChanged: (v) {
                        final nextFlags = v ? (_style.flags | 1) : (_style.flags & ~1);
                        _ubahStyle(_style.copyWith(flags: nextFlags));
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Warna Pelangi RGB (Dinamis)'),
                      subtitle: const Text('Teks berubah warna spektrum RGB otomatis'),
                      value: _style.isRainbow,
                      onChanged: (v) {
                        final nextFlags = v ? (_style.flags | 2) : (_style.flags & ~2);
                        _ubahStyle(_style.copyWith(flags: nextFlags));
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Bingkai Tepi Panel (Mode 7)'),
                      subtitle: const Text('Bingkai kotak penuh di sekeliling panel LED'),
                      value: _style.hasBorder,
                      onChanged: (v) {
                        final nextFlags = v ? (_style.flags | 4) : (_style.flags & ~4);
                        _ubahStyle(_style.copyWith(flags: nextFlags));
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _simpanDanKirim : null,
                icon: const Icon(Icons.send_rounded),
                label: Text('Simpan Gaya & Kirim ${widget.slot.label}'),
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

/// Sub-halaman Jadwal Petugas Jum'at 5 Pasaran Jawa (Khatib, Imam, Muadzin).
class SubHalamanPetugasJumat extends StatelessWidget {
  final JwsController jws;

  const SubHalamanPetugasJumat({super.key, required this.jws});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        wadahKontenResponsif(
          child: JumatPasaranEditorCard(jws: jws),
        ),
      ],
    );
  }
}
