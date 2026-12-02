#pragma once
#include "Arduino.h"
struct TanggalDanWaktu {
  uint8_t detik;
  uint8_t menit;
  uint8_t jam;
  uint8_t hari;
  uint8_t tanggal;
  uint8_t bulan;
  uint8_t tahun;
};

struct TanggalE {
  uint8_t tanggal;
  uint8_t bulan;
  uint16_t tahun;
};

struct TanggalJawa {
  uint8_t pasaran;
  uint8_t wuku;
  uint8_t tanggal;
  uint8_t bulan;
  uint16_t tahun;
};
struct JamDanMenit {
  uint8_t jam;
  uint8_t menit;
};

typedef struct {
  uint8_t stt;
  float latitude;
  float longitude;
  float altitude;
  float zonawaktu;
  uint8_t kecerahan;
  uint8_t ihyati;
  uint8_t iqom1;
  uint8_t iqom4;
  uint8_t iqom5;
  uint8_t iqom6;
  uint8_t iqom7;
  uint8_t k1;
  uint8_t k4;
  uint8_t k5;
  uint8_t k6;
  uint8_t k7;
  uint8_t ch;
  uint8_t buzzer;
  uint8_t kecepatan;
  uint8_t kecepatan_jadwal;
  uint8_t SO;
  uint8_t JM;
  uint8_t MT;
  uint8_t jumlah_panel;
} struct_prm;

struct PrayerAudio {
  uint8_t q_trk;
  uint8_t q_en;
  uint8_t t_trk;
  uint8_t t_en;
  uint8_t a_trk;
  uint8_t a_en;
  uint8_t i_trk;
  uint8_t i_en;
  uint8_t res[2]; // Cadangan (reserved)
};

struct AudioConfig {
  PrayerAudio prayers[5]; // 0:Subuh, 1:Dzuhur, 2:Ashar, 3:Maghrib, 4:Isya
  uint8_t al_h, al_m, al_trk, al_en;
  uint8_t sc_h, sc_m, sc_trk, sc_en;
  uint8_t vol;
  uint8_t res[7]; // Cadangan (reserved)
};

struct MessageStyle {
  uint16_t color;  // Warna RGB565
  uint8_t font;    // 0: Tahoma5, 1: Tahoma8, 2: Org01, 3: Font5x7, 4: SansTebal, 5: Condensed, 6: Roboto, 7: Serif
  uint8_t effect;  // 0: Geser, 1: Diam, 2: Kedip, 3: Bolak-Balik
  uint8_t speed;
  uint8_t flags;   // bit 0: Tebal, bit 1: Miring, bit 2: Garis bawah
  uint8_t size;    // Ukuran / skala huruf
  uint8_t res[3];  // Cadangan (reserved)
};

extern AudioConfig PrmAudio;