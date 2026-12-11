import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../utils/katalog_mp3_jws.dart';
import '../utils/prayer_calculator.dart';
import '../widgets/audio_controls_widgets.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';

part 'audio/audio_pemutar_subpage.dart';
part 'audio/audio_qori_jumat_subpage.dart';
part 'audio/audio_imsak_sahur_subpage.dart';
part 'audio/audio_lima_waktu_subpage.dart';
part 'audio/audio_relay_malam_subpage.dart';

/// Label nama trek DFPlayer sesuai katalog `MP3/MP3 JWS` (default folder 0 = Root/Datar).
String labelTrackAudio(int n, {int folder = 0}) => labelTrackDiFolder(folder, n);

/// Terjemahan status mesin audio ESP32 menjadi label ramah pengguna.
String labelStatusAudioEsp(int state) {
  return switch (state) {
    1 => 'Pemanasan Relay',
    2 => 'Qori Jum\'at Aktif',
    3 => 'Murotal Pra-Adzan',
    4 => 'Tarkhim Pra-Adzan',
    5 => 'Adzan Aktif',
    6 => 'Audio Iqomah',
    7 => 'Peringatan Imsak',
    8 => 'Alarm Harian',
    9 => 'Jadwal Harian',
    10 => 'Pemutar Manual',
    _ => 'Standby',
  };
}

String _formatJamMenit(int h, int m) =>
    '${h.clamp(0, 23).toString().padLeft(2, '0')}:${m.clamp(0, 59).toString().padLeft(2, '0')}';

(int h, int m) _kurangiMenitJam(int h, int m, int kurangMin) {
  final total = (h * 60 + m - kurangMin).clamp(0, 1439);
  return (total ~/ 60, total % 60);
}
