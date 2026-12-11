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
  uint8_t q_vol; // Volume Murotal & Tarkhim waktu ini (0=Ikut Master, 1..30)
  uint8_t a_vol; // Volume Adzan & Iqomah waktu ini (0=Ikut Master, 1..30)
};

struct AudioConfig {
  PrayerAudio prayers[5]; // 0:Subuh, 1:Dzuhur, 2:Ashar, 3:Maghrib, 4:Isya
  uint8_t al_h, al_m, al_trk, al_en;
  uint8_t sc_h, sc_m, sc_trk, sc_en;
  uint8_t vol;        // Master volume speaker (0..30, bawaan 20)
  uint8_t adzan_dur;  // Lama tampilan Adzan sebelum Iqomah (1..15 menit, bawaan 3)
  uint8_t adzan_beep; // Lama bunyi alarm buzzer Adzan (5..180 detik, bawaan 20)
  uint8_t eq;         // Equalizer DFPlayer (0=Normal..5=Bass)
  uint8_t jf_vol;     // Volume Qori / Qiro'at Jum'at (0=Ikut Master, 1..30)
  uint8_t sahur_vol;  // Volume Murotal Sahur (0=Ikut Master, 1..30)
  uint8_t imsak_vol;  // Volume Pra-Imsak & Imsak (0=Ikut Master, 1..30)
  uint8_t night_vol;  // Batas/Volume saat Mode Malam aktif (0=Ikut Normal, 1..30)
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
  uint8_t sahur_en;       // 0|1 aktifkan audio/murotal sahur terpisah sebelum Imsak
  uint8_t sahur_trk;      // Track khusus Murotal/Bangunkan Sahur (1..99, bawaan 1)
  uint8_t imsak_disp_sec; // Durasi layar notifikasi WAKTU IMSAK (15..240 detik, bawaan 60)
  uint8_t sahur_flags;    // bit0=Khusus Ramadhan, bit1=Biarkan Sahur selesai di Imsak, bit2=Buzzer saat mulai Sahur
  uint8_t imsak_pre_min;  // Peringatan menjelang Imsak (0|3|5|10|15 menit sebelum Imsak)
  uint8_t imsak_pre_trk;  // Track peringatan pra-Imsak (0=hanya beep, 1..99=putar MP3)
  uint8_t audio_flags;    // bit0=Soft-start fade-in, bit1=Adzan tetap penuh saat malam, bit2=Paksa night_vol
};

static constexpr uint8_t MAX_CUSTOM_ALARMS = 8;

// Satu kartu alarm/jadwal audio kustom yang dapat ditambah, dinamai, diatur hari & durasinya
struct CustomAlarmItem {
  char name[28];   // Nama/keperluan alarm (mis. "Tahajud", "Pengajian Ibu-ibu")
  uint8_t h;       // Jam (0..23)
  uint8_t m;       // Menit (0..59)
  uint8_t trk;     // Nomor track MP3 (1..99)
  uint8_t en;      // 0=nonaktif, 1=aktif
  uint8_t days;    // Bitmask hari aktif: bit0=Min..bit6=Sab (0x7F = setiap hari)
  uint8_t dur_min; // 0=putar sampai selesai penuh; 1..180=batas durasi menit opsional
  uint8_t vol;     // 0=Ikut Master; 1..30=Volume khusus kartu alarm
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
  uint8_t flags;   // bit 0: Tebal, bit 1: Pelangi, bit 2: Bingkai
  uint8_t size;    // Ukuran / skala huruf
  uint8_t res[3];  // Cadangan (reserved)
};

// Indeks elemen tampilan panel LED & bitmap ikon yang dapat diatur warnanya
enum IndeksWarnaTema : uint8_t {
  WARNA_JAM = 0,         // Jam utama, detik & jam besar 7-segmen
  WARNA_LABEL = 1,       // Label nama sholat & judul daftar
  WARNA_JADWAL = 2,      // Angka jam sholat, countdown & isi daftar
  WARNA_TANGGAL = 3,     // Hari, tanggal, Hijriah, Pasaran & garis progres
  WARNA_SOROT = 4,       // Penanda waktu sholat aktif/berikutnya & titik kedip
  WARNA_TEKS = 5,        // Warna umum teks berjalan & jeda Auto RGB pelangi teks
  WARNA_BMP_KIRI = 6,    // Bitmap kaligrafi sisi kiri (Muhammad SAW)
  WARNA_BMP_KANAN = 7,   // Bitmap kaligrafi sisi kanan (Allah SWT)
  WARNA_BMP_BINGKAI = 8, // Ornamen bingkai bitmap Kufi & bingkai tepi
  WARNA_BMP_IKON = 9,    // Bitmap ikon Muadzin (Adzan, Iqomah & Imsak)
  JUMLAH_WARNA_TEMA = 10
};

#pragma pack(push, 1)
// Pengaturan warna statik atau Auto RGB beserta jedanya untuk satu elemen tampilan
struct ElemenWarnaConfig {
  uint8_t mode;      // 0=Bawaan Mode, 1=Statik, 2=Auto RGB
  uint16_t color;    // Warna statik RGB565
  uint16_t delayMs;  // Jeda perubahan warna Auto RGB (10..10000 ms)
  uint8_t res;       // Cadangan
};

// Peta tema warna penuh (61 byte, disimpan di EEPROM 1700..1760 dan /jws_config.json)
struct TemaWarnaPanel {
  uint8_t magic;
  ElemenWarnaConfig el[JUMLAH_WARNA_TEMA];
};
#pragma pack(pop)

// Pemetaan folder DFPlayer (/01../99, 0=Mode Root/Datar warisan) disimpan di EEPROM 1030..1062
struct AudioFolderConfig {
  uint8_t magic;                      // 0xA8
  uint8_t prayers_fld[5][4];          // Indeks [waktu 0..4][fase 0:q, 1:t, 2:a, 3:i]
  uint8_t imsak_fld;                  // Folder audio Tiba Imsak
  uint8_t sahur_fld;                  // Folder audio Murotal Sahur
  uint8_t imsak_pre_fld;              // Folder audio Pra-Imsak
  uint8_t jf_fld;                     // Folder audio Qori Jum'at
  uint8_t alarm_fld[MAX_CUSTOM_ALARMS]; // Folder 8 kartu alarm kustom
};

extern AudioConfig PrmAudio;
extern AudioExtConfig PrmAudioExt;
extern AudioFolderConfig PrmAudioFld;
extern TemaWarnaPanel gTemaWarna;