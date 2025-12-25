#pragma once
#include "Arduino.h"
struct TanggalDanWaktu
{
  uint8_t detik;
  uint8_t menit;
  uint8_t jam;
  uint8_t hari;
  uint8_t tanggal;
  uint8_t bulan;
  uint8_t tahun;
};

struct TanggalE
{
  uint8_t tanggal;
  uint8_t bulan;
  uint16_t tahun;
};

struct TanggalJawa
{
  uint8_t pasaran;
  uint8_t wuku;
  uint8_t tanggal;
  uint8_t bulan;
  uint16_t tahun;
};
struct JamDanMenit
{
  uint8_t jam;
  uint8_t menit;
};

typedef struct
{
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