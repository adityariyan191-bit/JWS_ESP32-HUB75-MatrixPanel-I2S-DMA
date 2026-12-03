import 'dart:async';

import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/prayer_calculator.dart';
import '../widgets/common_widgets.dart';
import '../widgets/display_mode_card.dart';
import '../widgets/jumat_schedule_card.dart';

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
  static const List<Color> _presetColors = [
    Color(0xFFFF0000),
    Color(0xFFFFFF00),
    Color(0xFF00FF00),
    Color(0xFF00FFFF),
    Color(0xFF3B82F6),
    Color(0xFFFF00FF),
    Color(0xFFFFFFFF),
  ];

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
    _selectedIdx = _indexForSlotKey(widget.initialSlotKey) ?? 0;
    _ctrls = MessageSlotDef.firmwareSlots
        .map((s) => TextEditingController(text: widget.jws.settings.messages[s.jsonKey] ?? ''))
        .toList();
    _styles = MessageSlotDef.firmwareSlots
        .map((s) => widget.jws.settings.messageStyles[s.jsonKey] ?? const MessageStyle())
        .toList();
    _lastSynced = widget.jws.settings;
  }

  @override
  void didUpdateWidget(covariant PesanPage oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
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
        if (!identical(_lastSynced, widget.jws.settings) && widget.jws.isDataLoaded) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !identical(_lastSynced, widget.jws.settings)) {
              _reloadFromController();
            }
          });
        }

        final slot = MessageSlotDef.firmwareSlots[_selectedIdx];
        final jumatIdx =
            MessageSlotDef.firmwareSlots.indexWhere((s) => s.jsonKey == 'teks_jumat');
        final upcomingJumat = PrayerCalculator.nextJumatInfo(
          DateTime.now(),
          koreksi: widget.jws.settings.koreksiHijriah,
        );
        final ctrl = _ctrls[_selectedIdx];
        final style = _styles[_selectedIdx];
        final hue = HSVColor.fromColor(style.color).hue;
        final rVal = (((style.color565 >> 11) & 0x1F) * 255 / 31).round();
        final gVal = (((style.color565 >> 5) & 0x3F) * 255 / 63).round();
        final bVal = ((style.color565 & 0x1F) * 255 / 31).round();
        final hexRgb =
            '#${rVal.toRadixString(16).padLeft(2, '0')}${gVal.toRadixString(16).padLeft(2, '0')}${bVal.toRadixString(16).padLeft(2, '0')}'
                .toUpperCase();

        return ListView(
          padding: const EdgeInsets.all(16),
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
                  border: Border.all(color: AppTheme.primaryAmberDark.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.mosque_rounded, size: 18, color: AppTheme.primaryAmberDark),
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
              child: _LedPreviewBanner(
                key: ValueKey(
                  '$_selectedIdx-$_previewReplayKey-${style.font}-${style.effect}-${style.speed}-${style.size}-${style.flags}',
                ),
                text: ctrl.text.isEmpty ? 'Pratinjau Teks ${slot.label}' : ctrl.text,
                style: style,
              ),
            ),
            const SizedBox(height: 12),
            DisplayModeSelectorCard(jws: widget.jws),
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
                              widget.jws.settings.messageStyles[slot.jsonKey] ?? const MessageStyle();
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
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'Tampilan & Animasi Teks',
              subtitle: 'Warna RGB565, ukuran, pelangi, bingkai & efek disimpan ke controller',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Warna Teks RGB', style: TextStyle(fontWeight: FontWeight.w600)),
                      const Spacer(),
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: style.color,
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
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: _presetColors.map((c) {
                      final c565 = MessageStyle.colorToRgb565(c);
                      final selected = style.color565 == c565;
                      return GestureDetector(
                        onTap: () => setState(() {
                          _styles[_selectedIdx] = style.copyWith(color565: c565);
                        }),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected ? AppTheme.primaryAmberDark : context.statusColors.border,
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
                              _styles[_selectedIdx] =
                                  style.copyWith(color565: MessageStyle.colorToRgb565(c));
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  _sliderRgb('R', rVal, Colors.redAccent, (nextR) {
                    final c565 = MessageStyle.colorToRgb565(Color.fromARGB(255, nextR, gVal, bVal));
                    setState(() => _styles[_selectedIdx] = style.copyWith(color565: c565));
                  }),
                  _sliderRgb('G', gVal, Colors.green, (nextG) {
                    final c565 = MessageStyle.colorToRgb565(Color.fromARGB(255, rVal, nextG, bVal));
                    setState(() => _styles[_selectedIdx] = style.copyWith(color565: c565));
                  }),
                  _sliderRgb('B', bVal, Colors.blueAccent, (nextB) {
                    final c565 = MessageStyle.colorToRgb565(Color.fromARGB(255, rVal, gVal, nextB));
                    setState(() => _styles[_selectedIdx] = style.copyWith(color565: c565));
                  }),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: style.font.clamp(0, 7),
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Font Panel'),
                          items: const [
                            DropdownMenuItem(value: 0, child: Text('Tahoma 5 (Ramping)', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 1, child: Text('Tahoma 8 (Halus)', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 2, child: Text('Tekno Kotak', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 3, child: Text('Font 5x7 (JWS)', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 4, child: Text('Sans Tebal', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 5, child: Text('Condensed Bold', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 6, child: Text('Roboto Bold', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 7, child: Text('Serif Klasik', overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _styles[_selectedIdx] = style.copyWith(font: v));
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: style.size.clamp(1, 4),
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Ukuran Teks'),
                          items: const [
                            DropdownMenuItem(value: 1, child: Text('1x Normal', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 2, child: Text('2x Besar', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 3, child: Text('3x Ekstra', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 4, child: Text('4x Penuh', overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _styles[_selectedIdx] = style.copyWith(size: v));
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: style.effect.clamp(0, 3),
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
                      if (v != null) {
                        setState(() => _styles[_selectedIdx] = style.copyWith(effect: v));
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Text('Jeda Gerak'),
                      Expanded(
                        child: Slider(
                          value: style.speed.clamp(10, 120).toDouble(),
                          min: 10,
                          max: 120,
                          onChanged: (v) => setState(() {
                            _styles[_selectedIdx] = style.copyWith(speed: v.round());
                          }),
                        ),
                      ),
                      Text('${style.speed} ms'),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tebal (Bold)'),
                    value: style.isBold,
                    onChanged: (v) {
                      final nextFlags = v ? (style.flags | 1) : (style.flags & ~1);
                      setState(() => _styles[_selectedIdx] = style.copyWith(flags: nextFlags));
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Warna Pelangi RGB (Dinamis)'),
                    subtitle: const Text('Teks berubah warna spektrum RGB otomatis'),
                    value: style.isRainbow,
                    onChanged: (v) {
                      final nextFlags = v ? (style.flags | 2) : (style.flags & ~2);
                      setState(() => _styles[_selectedIdx] = style.copyWith(flags: nextFlags));
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Bingkai Tepi Panel (Mode 7)'),
                    subtitle: const Text('Bingkai kotak penuh di sekeliling panel LED'),
                    value: style.hasBorder,
                    onChanged: (v) {
                      final nextFlags = v ? (style.flags | 4) : (style.flags & ~4);
                      setState(() => _styles[_selectedIdx] = style.copyWith(flags: nextFlags));
                    },
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: (widget.jws.canSync && !widget.jws.isBusy) ? _sendActiveSlot : null,
                      icon: const Icon(Icons.send_rounded),
                      label: Text('Kirim ${slot.label} ke Panel'),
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

class _LedPreviewBanner extends StatefulWidget {
  final String text;
  final MessageStyle style;

  const _LedPreviewBanner({
    super.key,
    required this.text,
    required this.style,
  });

  @override
  State<_LedPreviewBanner> createState() => _LedPreviewBannerState();
}

class _LedPreviewBannerState extends State<_LedPreviewBanner> with SingleTickerProviderStateMixin {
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
    final fontSize = (baseFont * (1.0 + (widget.style.size.clamp(1, 4) - 1) * 0.25)).clamp(13.0, 32.0);
    final textColor = widget.style.isRainbow ? Colors.white : widget.style.color;
    final textStyle = TextStyle(
      color: textColor,
      fontSize: fontSize,
      fontWeight: (widget.style.isBold || widget.style.font >= 4) ? FontWeight.w900 : FontWeight.w600,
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
