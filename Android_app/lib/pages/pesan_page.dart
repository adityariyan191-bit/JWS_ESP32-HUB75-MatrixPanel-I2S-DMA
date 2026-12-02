import 'dart:async';

import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/display_mode_card.dart';

class PesanPage extends StatefulWidget {
  final JwsController jws;

  const PesanPage({super.key, required this.jws});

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

  @override
  void initState() {
    super.initState();
    _ctrls = MessageSlotDef.firmwareSlots
        .map((s) => TextEditingController(text: widget.jws.settings.messages[s.jsonKey] ?? ''))
        .toList();
    _styles = MessageSlotDef.firmwareSlots
        .map((s) => widget.jws.settings.messageStyles[s.jsonKey] ?? const MessageStyle())
        .toList();
    _lastSynced = widget.jws.settings;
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
        final ctrl = _ctrls[_selectedIdx];
        final style = _styles[_selectedIdx];
        final hue = HSVColor.fromColor(style.color).hue;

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
            SectionCard(
              title: 'Simulasi Panel LED Matrix',
              trailing: TextButton.icon(
                onPressed: () => setState(() => _previewReplayKey++),
                icon: const Icon(Icons.replay_rounded, size: 18),
                label: const Text('Ulangi'),
              ),
              child: _LedPreviewBanner(
                key: ValueKey('$_selectedIdx-$_previewReplayKey-${style.effect}-${style.speed}'),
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
                          : (slot.jsonKey == 'teks_sholat'
                              ? 'LURUS DAN RAPATKAN SHAF'
                              : 'Tulis teks untuk ${slot.label}...'),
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
              subtitle: 'Warna RGB565, font, dan efek disimpan langsung ke controller',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Warna Teks', style: TextStyle(fontWeight: FontWeight.w600)),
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
                      const Text('Hue'),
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
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: style.font,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Font Panel'),
                          items: const [
                            DropdownMenuItem(
                              value: 1,
                              child: Text('Tahoma 8', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: 0,
                              child: Text('Tahoma 5', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: 2,
                              child: Text('Digital', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: 3,
                              child: Text('Font 5x7', overflow: TextOverflow.ellipsis),
                            ),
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
                          initialValue: style.effect,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Efek'),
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
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _styles[_selectedIdx] = style.copyWith(effect: v));
                            }
                          },
                        ),
                      ),
                    ],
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
    final fontSize = switch (widget.style.font) {
      0 => 15.0,
      1 => 22.0,
      2 => 20.0,
      _ => 18.0,
    };
    final textStyle = TextStyle(
      color: widget.style.color,
      fontSize: fontSize,
      fontWeight: widget.style.isBold ? FontWeight.w900 : FontWeight.w600,
      fontFamily: widget.style.font == 2 ? 'monospace' : null,
      letterSpacing: 1.4,
      shadows: [
        Shadow(color: widget.style.color.withValues(alpha: 0.65), blurRadius: 8),
      ],
    );

    return Container(
      height: 64,
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: const Color(0xFF070A0F),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (widget.style.effect == 1) {
            return Center(
              child: Text(widget.text, style: textStyle, overflow: TextOverflow.ellipsis),
            );
          }
          if (widget.style.effect == 2) {
            return Center(
              child: AnimatedOpacity(
                opacity: _blinkVisible ? 1 : 0,
                duration: const Duration(milliseconds: 120),
                child: Text(widget.text, style: textStyle, overflow: TextOverflow.ellipsis),
              ),
            );
          }
          return AnimatedBuilder(
            animation: _anim,
            builder: (context, child) {
              final dx = constraints.maxWidth - (_anim.value * (constraints.maxWidth + 320));
              return Transform.translate(
                offset: Offset(dx, 18),
                child: Text(widget.text, style: textStyle, maxLines: 1, softWrap: false),
              );
            },
          );
        },
      ),
    );
  }
}
