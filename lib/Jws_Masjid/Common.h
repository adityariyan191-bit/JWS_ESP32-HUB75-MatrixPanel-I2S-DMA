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

// Konfigurasi tambahan audio (EEPROM 981..1018): Imsak, jeda pra-adzan, Qori Jumat 2 mode, & relay
struct AudioExtConfig {
  uint8_t ver;            // Versi struktur (1 = aktif)
  uint8_t imsak_off;      // Offset Imsak sebelum Subuh (5..30 menit, bawaan 10)
  uint8_t imsak_en;       // 0|1 bunyikan audio Imsak
  uint8_t imsak_trk;      // Track audio Imsak/Sahur (1..99, bawaan 5)
  uint8_t imsak_lead;     // Menit murotal sahur sebelum Imsak (0..60)
  uint8_t imsak_beep;     // 0|1 bunyikan buzzer saat Imsak
  uint8_t q_lead[5];      // Menit mulai Murotal sebelum Adzan (0..60)
  uint8_t t_lead[5];      // Menit mulai Tarkhim sebelum Adzan (0..30)
  uint8_t jf_mode;        // 0=Mati, 1=Ikut Jadwal GPS, 2=Paten/Permanen
  uint8_t jf_trk;         // Track awal Qori Jumat (1..99)
  uint8_t jf_trk_end;     // Track akhir Qori Jumat (0 atau <=jf_trk = ulang 1 track)
  uint8_t jf_lead;        // Durasi nyala sebelum jam selesai/Jumat (1..120 menit, bawaan 60)
  uint8_t jf_fix_h;       // Jam paten masuk Jumat Mode 2 (bawaan 11)
  uint8_t jf_fix_m;       // Menit paten masuk Jumat Mode 2 (bawaan 50 -> 11:50)
  uint8_t jf_stop_h;      // Jam mati otomatis Qori Mode 2 (bawaan 11)
  uint8_t jf_stop_m;      // Menit mati otomatis Qori Mode 2 (bawaan 50 -> 11:50)
  uint8_t jf_fix_adhan;   // 0=Adzan ikut GPS, 1=Adzan/jadwal Jumat ikut jam paten Mode 2
  uint8_t jf_loop;        // 0=Putar 1x, 1=Putar berkelanjutan hingga jam selesai
  uint8_t warmup_ds;      // Jeda warmup relay sebelum play (0..50 x100ms, bawaan 15 = 1.5 detik)
  uint8_t dnd_night;      // 0|1 senyap alarm/jadwal harian saat Mode Malam aktif
  uint8_t a_beep;         // 0|1 buzzer saat Adzan (bawaan 1)
  uint8_t i_beep;         // 0|1 buzzer saat akhir Iqomah (bawaan 1)
  uint8_t sunnah_beep;    // bit0=Terbit, bit1=Dhuha beep+notifikasi
  uint8_t res[6];         // Cadangan
};

enum JwsAudioState {
  AUDIO_IDLE = 0,
  AUDIO_WARMUP = 1,
  AUDIO_QORI_JUMAT = 2,
  AUDIO_MUROTAL = 3,
  AUDIO_TARKHIM = 4,
  AUDIO_ADZAN = 5,
  AUDIO_IQOMAH = 6,
  AUDIO_IMSAK = 7,
  AUDIO_ALARM = 8,
  AUDIO_JADWAL = 9,
  AUDIO_MANUAL = 10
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
extern AudioExtConfig PrmAudioExt;