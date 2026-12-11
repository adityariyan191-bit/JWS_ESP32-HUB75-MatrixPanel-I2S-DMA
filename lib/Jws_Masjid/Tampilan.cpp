#include <Definition.h>
#include "bitmap_tampilan.h"
#include "Fonts/Font5x7.h"
#include "Fonts/Tahoma8.h"
#include "Fonts/Tahoma5.h"
#include "Fonts/Org_01.h"
#include "Fonts/SansSerif_bold_10.h"
#include "Fonts/DejaVu_LGC_Sans_Condensed_Bold_12.h"
#include "Fonts/Roboto_Bold_14.h"
#include "Fonts/Serif_bold_14.h"
#include <ESP32-HUB75-MatrixPanel-I2S-DMA.h>
#include <PRayer.h>
#include <RtcDS3231.h>
#include <Tampilan.h>
#include "jws_display.h"
#include "Bagian_Remot_Wifi.h"
#include "storage_manager.h"

void setFontDefault5x7() {
  if (Disp) {
    Disp->setFont(&Font5x78pt7b);
    Disp->setTextSize(1);
  }
}

// Cache RAM untuk 7 slot pesan EEPROM (diletakkan di .bss agar nol beban Flash)
struct SlotTampilanCache {
  char teks[144];
  MessageStyle style;
  uint16_t textWidth;
  bool valid;
};

static const uint16_t kAddrCachePesan[7] = {550, 100, 250, 400, 630, 710, 1520};
static SlotTampilanCache gCachePesan[7];

static uint8_t gDisplayMode = 0;
static uint32_t gAutoModeSec = 15;
static bool gNightModeEn = false;
static uint8_t gNightStartH = 22;
static uint8_t gNightStartM = 0;
static uint8_t gNightEndH = 4;
static uint8_t gNightEndM = 0;
TemaWarnaPanel gTemaWarna;

void setDefaultTemaWarna() {
  static const uint16_t kWarnaBawaan[JUMLAH_WARNA_TEMA] = {
      0xF800, // Jam utama (Merah)
      0x07FF, // Label sholat & judul (Sian)
      0xFFFF, // Jam sholat & isi daftar (Putih)
      0x07E0, // Tanggal & garis progres (Hijau)
      0xFFE0, // Penanda sholat berikutnya & sorot (Kuning)
      0xFFE0, // Teks berjalan umum (Kuning)
      0x07E0, // Bitmap kaligrafi kiri (Hijau)
      0x07E0, // Bitmap kaligrafi kanan (Hijau)
      0x07FF, // Ornamen bingkai bitmap (Sian)
      0x07E0, // Bitmap ikon Muadzin (Hijau)
  };
  gTemaWarna.magic = 0xB7;
  for (uint8_t i = 0; i < JUMLAH_WARNA_TEMA; i++) {
    gTemaWarna.el[i].mode = 0;
    gTemaWarna.el[i].color = kWarnaBawaan[i];
    gTemaWarna.el[i].delayMs = 40;
    gTemaWarna.el[i].res = 0;
  }
}

uint8_t getDisplayMode() {
  return gDisplayMode;
}

void setDisplayMode(uint8_t mode) {
  gDisplayMode = (mode <= 11) ? mode : 0;
}

void setAutoModeCycleSeconds(uint32_t sec) {
  if (sec < 3UL) sec = 3UL;
  if (sec > 86400UL) sec = 86400UL;
  gAutoModeSec = sec;
}

uint32_t getAutoModeCycleSeconds() {
  return gAutoModeSec;
}

void setNightModeSchedule(bool enabled, uint8_t startH, uint8_t startM, uint8_t endH, uint8_t endM) {
  gNightModeEn = enabled;
  gNightStartH = (startH <= 23) ? startH : 22;
  gNightStartM = (startM <= 59) ? startM : 0;
  gNightEndH = (endH <= 23) ? endH : 4;
  gNightEndM = (endM <= 59) ? endM : 0;
}

void getNightModeSchedule(bool &enabled, uint8_t &startH, uint8_t &startM, uint8_t &endH, uint8_t &endM) {
  enabled = gNightModeEn;
  startH = gNightStartH;
  startM = gNightStartM;
  endH = gNightEndH;
  endM = gNightEndM;
}

bool isNightModeActiveNow() {
  if (!gNightModeEn) return false;
  const uint16_t startMin = (uint16_t)gNightStartH * 60U + gNightStartM;
  const uint16_t endMin = (uint16_t)gNightEndH * 60U + gNightEndM;
  if (startMin == endMin) return false;
  const uint16_t curMin = (uint16_t)now.Hour() * 60U + now.Minute();
  if (startMin < endMin) {
    return curMin >= startMin && curMin < endMin;
  }
  return curMin >= startMin || curMin < endMin;
}

// Konversi fase warna integer (0..255) ke RGB565 tanpa floating point untuk efek Pelangi RGB
__attribute__((noinline)) static uint16_t warnaPelangi565(uint8_t pos) {
  uint8_t r = 0, g = 0, b = 0;
  if (pos < 85) {
    r = 255 - pos * 3;
    g = pos * 3;
  } else if (pos < 170) {
    pos -= 85;
    g = 255 - pos * 3;
    b = pos * 3;
  } else {
    pos -= 170;
    b = 255 - pos * 3;
    r = pos * 3;
  }
  return jwsColor565(r, g, b);
}

__attribute__((noinline)) static uint32_t hitungFaseAutoRgb(uint16_t delayMs) {
  const uint32_t jeda = (uint32_t)constrain((int)delayMs, 10, 10000);
  const uint32_t langkah = millis() / jeda;
  // Delay <150 ms memakai gradasi halus; delay >=150 ms berganti warna tegas per interval
  return (jeda < 150UL) ? langkah : (langkah * 28UL);
}

__attribute__((noinline)) static uint16_t ambilWarnaAutoRgb(
    uint16_t delayMs, uint16_t offsetFase = 0) {
  return warnaPelangi565((uint8_t)((hitungFaseAutoRgb(delayMs) + offsetFase) & 0xFF));
}

__attribute__((noinline)) static uint16_t resolveWarnaElemen(
    uint8_t idx, uint16_t warnaBawaan, uint16_t offsetFase = 0) {
  if (idx >= JUMLAH_WARNA_TEMA) return warnaBawaan;
  const ElemenWarnaConfig &cfg = gTemaWarna.el[idx];
  if (cfg.mode == 1) return cfg.color;
  if (cfg.mode == 2) return ambilWarnaAutoRgb(cfg.delayMs, offsetFase);
  return warnaBawaan;
}

enum GayaKaligrafiSisi : uint8_t {
  SISI_ORGANIK_HIJAU = 0,
  SISI_BINGKAI_EMAS = 1,
  SISI_KUFI_BIRU = 2,
};

// Sprite kaligrafi 32x32 PROGMEM (128 byte per ikon) & ikon Muadzin 32x32 (Adzan & Iqomah)
static const uint8_t PROGMEM kBmpAllah32[128] = {
    0x00, 0x00, 0x00, 0x00, 0x00, 0x04, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00,
    0x00, 0xC2, 0x00, 0x60, 0x00, 0x42, 0x00, 0x60, 0x00, 0x80, 0x00, 0x70,
    0x00, 0x00, 0x8A, 0x70, 0x00, 0x0A, 0x8C, 0x78, 0x00, 0xCF, 0x84, 0x3C,
    0x00, 0xC7, 0x00, 0x30, 0x00, 0xC0, 0x00, 0x30, 0x01, 0x80, 0x02, 0x30,
    0x02, 0x00, 0x83, 0x10, 0x04, 0x21, 0x83, 0x10, 0x00, 0x61, 0x83, 0x98,
    0x00, 0xE1, 0xC3, 0x98, 0x00, 0xE1, 0xC1, 0x18, 0x01, 0xE0, 0xC1, 0x98,
    0x01, 0x62, 0xC5, 0x88, 0x41, 0x6A, 0xD5, 0xCC, 0x41, 0x44, 0xC9, 0xCC,
    0x41, 0x40, 0xE0, 0xCC, 0x43, 0x40, 0xE0, 0xCC, 0x43, 0x40, 0xE0, 0xE4,
    0x42, 0x40, 0xE0, 0x64, 0x62, 0x40, 0xF0, 0x46, 0x62, 0x61, 0xB8, 0xC6,
    0x36, 0x61, 0xBF, 0xC6, 0x3E, 0x7F, 0x1F, 0x86, 0x3C, 0x3F, 0x0F, 0x86,
    0x1C, 0x3F, 0x00, 0x04, 0x00, 0x0C, 0x00, 0x04,
};

static const uint8_t PROGMEM kBmpMuh32[128] = {
    0x00, 0x07, 0x00, 0x00, 0x00, 0x30, 0x07, 0x00, 0x00, 0xC0, 0x05, 0x00,
    0x03, 0x00, 0x07, 0x00, 0x0C, 0x01, 0x03, 0x80, 0x00, 0x15, 0x06, 0x00,
    0x03, 0x1F, 0x18, 0x00, 0x03, 0x80, 0x00, 0x00, 0x01, 0xC3, 0xC0, 0x00,
    0x00, 0xCC, 0x1E, 0x00, 0x00, 0xE0, 0x3F, 0x00, 0x00, 0x70, 0x33, 0x80,
    0x00, 0x30, 0x33, 0x80, 0x00, 0x38, 0x3F, 0x00, 0x03, 0x18, 0x7C, 0x00,
    0x1B, 0x18, 0xF0, 0x00, 0x1C, 0x19, 0xC0, 0x00, 0x04, 0x0B, 0x80, 0x00,
    0x04, 0x0F, 0x01, 0xFE, 0x00, 0x0F, 0xFF, 0xFC, 0x00, 0x0F, 0xFF, 0xF8,
    0x20, 0x0C, 0x03, 0xE0, 0x20, 0x1C, 0x0F, 0x80, 0x00, 0x36, 0x3E, 0x00,
    0x40, 0x36, 0x70, 0xC0, 0x40, 0x62, 0x40, 0x40, 0x40, 0xC3, 0x80, 0x10,
    0x41, 0x81, 0xE0, 0xA0, 0x67, 0x01, 0xF8, 0xC0, 0x3F, 0x00, 0xFE, 0x00,
    0x3E, 0x00, 0x3F, 0x80, 0x18, 0x00, 0x0F, 0x00,
};

static const uint8_t PROGMEM kBmpMuadzin32[128] = {
    0x07, 0xFF, 0xFF, 0xE0, 0x1F, 0xFF, 0xFF, 0xF8, 0x3F, 0xFF, 0xFF, 0xFC,
    0x7F, 0xFF, 0xC3, 0xFE, 0x7F, 0xFF, 0x80, 0xFE, 0xFF, 0xFF, 0x80, 0x7F,
    0xFF, 0xFF, 0x00, 0x3F, 0xFF, 0xFF, 0x00, 0x1F, 0xFF, 0xFF, 0x00, 0x0F,
    0xFF, 0xFE, 0x00, 0x0F, 0xFF, 0xFE, 0x00, 0x0F, 0xFF, 0xFE, 0x00, 0x1F,
    0xFF, 0xFE, 0x00, 0x3F, 0xFF, 0xFE, 0x00, 0x7F, 0xFF, 0xE6, 0x00, 0xFF,
    0xFF, 0xC6, 0x01, 0xFF, 0xFF, 0x1C, 0x01, 0xFF, 0xFC, 0xDC, 0xC0, 0xFF,
    0xFF, 0xB1, 0xC0, 0x7F, 0xFE, 0x61, 0xC0, 0x7F, 0xDD, 0xC3, 0x80, 0x3F,
    0xF3, 0x83, 0x00, 0x1F, 0xEB, 0x80, 0x00, 0x0F, 0x9B, 0x00, 0x00, 0x07,
    0xFB, 0x00, 0x00, 0x07, 0xFB, 0x00, 0x00, 0x07, 0xFB, 0x00, 0x00, 0x07,
    0x7B, 0x80, 0x00, 0x06, 0x7B, 0xF0, 0x00, 0x06, 0x3F, 0xF0, 0x00, 0x0C,
    0x1F, 0xFF, 0xFF, 0xF8, 0x07, 0xFF, 0xFF, 0xE0,
};

// Kaligrafi Kufi + bingkai belah ketupat geometris 32x32 untuk Mode Bingkai Emas & Kufi Biru
static const uint8_t PROGMEM kBmpAllahKufi32[128] = {
    0xFF, 0xF9, 0x9F, 0xFF, 0xFF, 0xF3, 0xCF, 0xFF, 0xC0, 0x06, 0x60, 0x03,
    0xDF, 0xCC, 0x33, 0xFB, 0xD0, 0x18, 0x18, 0x0B, 0xD0, 0x30, 0x0C, 0x0B,
    0xD0, 0x60, 0x86, 0x0B, 0xD0, 0xC1, 0x83, 0x0B, 0xD1, 0x81, 0x81, 0x8B,
    0xD3, 0x01, 0x80, 0xCB, 0xC6, 0x11, 0x88, 0x63, 0xCC, 0x71, 0x8D, 0x33,
    0x99, 0xF1, 0x8D, 0x99, 0x33, 0x31, 0x8D, 0x8C, 0x66, 0x31, 0x8D, 0x86,
    0xCC, 0x61, 0x84, 0xC3, 0xCE, 0xE1, 0x86, 0xC3, 0x67, 0xE1, 0x86, 0xC6,
    0x30, 0x61, 0x86, 0xCC, 0x98, 0x61, 0x86, 0x99, 0xCC, 0x73, 0xCE, 0x33,
    0xC6, 0x3E, 0x7C, 0x63, 0xD3, 0x1C, 0x38, 0xCB, 0xD1, 0x80, 0x01, 0x8B,
    0xD0, 0xC0, 0x03, 0x0B, 0xD0, 0x60, 0x06, 0x0B, 0xD0, 0x30, 0x0C, 0x0B,
    0xD0, 0x18, 0x18, 0x0B, 0xDF, 0xCC, 0x33, 0xFB, 0xC0, 0x06, 0x60, 0x03,
    0xFF, 0xF3, 0xCF, 0xFF, 0xFF, 0xF9, 0x9F, 0xFF,
};

static const uint8_t PROGMEM kBmpMuhKufi32[128] = {
    0xFF, 0xF9, 0x9F, 0xFF, 0xFF, 0xF3, 0xCF, 0xFF, 0xC0, 0x06, 0x60, 0x03,
    0xDF, 0xCC, 0x33, 0xFB, 0xD0, 0x18, 0x18, 0x0B, 0xD0, 0x30, 0x0C, 0x0B,
    0xD0, 0x60, 0x06, 0x0B, 0xD0, 0xC0, 0x03, 0x0B, 0xD1, 0x80, 0x01, 0x8B,
    0xD3, 0x20, 0x0C, 0xCB, 0xC6, 0x30, 0x1E, 0x63, 0xCC, 0x30, 0x17, 0x33,
    0x98, 0x18, 0x1E, 0x19, 0x30, 0x18, 0x70, 0x0C, 0x60, 0x0C, 0xC1, 0xC6,
    0xC0, 0x0D, 0xFF, 0xE3, 0xC0, 0x0C, 0x07, 0xF3, 0x61, 0x06, 0x1E, 0x06,
    0x31, 0x06, 0x78, 0x0C, 0x99, 0x8F, 0xE0, 0x19, 0xCC, 0xFD, 0xC0, 0x33,
    0xC6, 0x70, 0xE0, 0x63, 0xD3, 0x00, 0x7C, 0xCB, 0xD1, 0x80, 0x39, 0x8B,
    0xD0, 0xC0, 0x03, 0x0B, 0xD0, 0x60, 0x06, 0x0B, 0xD0, 0x30, 0x0C, 0x0B,
    0xD0, 0x18, 0x18, 0x0B, 0xDF, 0xCC, 0x33, 0xFB, 0xC0, 0x06, 0x60, 0x03,
    0xFF, 0xF3, 0xCF, 0xFF, 0xFF, 0xF9, 0x9F, 0xFF,
};

// Kaligrafi Kufi Murabba (19x19 dalam 24x19 = 57 byte) untuk Mode 3 Kufi Biru-Putih (Rub el-Hizb sian)
static const uint8_t PROGMEM kBmpAllahMurabba[57] = {
    0xFF, 0xFF, 0xE0, 0xFF, 0xFF, 0xE0, 0x00, 0x00, 0x00, 0xFF, 0x8C, 0x60,
    0xFF, 0x8C, 0x60, 0x01, 0x8C, 0x60, 0x01, 0x8C, 0x60, 0x01, 0x8C, 0x60,
    0x01, 0x8C, 0x60, 0xFF, 0x8C, 0x60, 0xFF, 0x8C, 0x60, 0xC1, 0x8C, 0x60,
    0xC1, 0x8C, 0x60, 0xC1, 0x8C, 0x60, 0xC1, 0x8C, 0x60, 0xC1, 0x8C, 0x60,
    0xC1, 0x8C, 0x60, 0xFF, 0xFF, 0xE0, 0xFF, 0xFF, 0xE0,
};

static const uint8_t PROGMEM kBmpMuhMurabba[57] = {
    0xC3, 0xBF, 0xE0, 0xC3, 0xBF, 0xE0, 0xC3, 0xB8, 0x60, 0xC3, 0xB8, 0x60,
    0xC3, 0xB8, 0x60, 0xC3, 0xB8, 0x60, 0xFF, 0xBF, 0xE0, 0xFF, 0xBF, 0xE0,
    0xC0, 0x0C, 0x00, 0xC0, 0x0C, 0x00, 0xFF, 0x9F, 0xE0, 0xFF, 0x9F, 0xE0,
    0xC1, 0x80, 0x60, 0xC1, 0x80, 0x60, 0xC1, 0x80, 0x60, 0xC1, 0x80, 0x60,
    0xC1, 0x80, 0x60, 0xFF, 0xFF, 0xE0, 0xFF, 0xFF, 0xE0,
};

enum MaskSisi : uint8_t {
  MASK_KIRI = 1,
  MASK_KANAN = 2,
  MASK_KEDUA = 3,
};

// Kaligrafi 32x32 hanya tampil pada Mode 0, 1, 3 (panel H >= 24) saat tidak sedang adzan/iqomah/alarm audio
static bool modeMemakaiKaligrafi(uint8_t modeEfektif) {
  if (!Disp || Disp->height() < 24 || azzan || gAlarmAudioAktif) return false;
  return modeEfektif == 0 || modeEfektif == 1 || modeEfektif == 3;
}

static int16_t lebarMarginMode(uint16_t W, uint8_t modeEfektif) {
  return (W >= 120 && modeMemakaiKaligrafi(modeEfektif)) ? 32 : 0;
}

static int16_t lebarMarginSisi(uint16_t W, uint8_t gaya = SISI_BINGKAI_EMAS, uint8_t maskSisi = MASK_KEDUA) {
  (void)gaya;
  (void)maskSisi;
  return (W >= 120) ? 32 : 0;
}

// Hitung offset geser halus bolak-balik bila teks lebih lebar dari jendela tampilan
__attribute__((noinline)) static int16_t hitungGeserMarquee(int16_t lebarTeks, int16_t lebarArea, uint16_t msPerPx) {
  if (lebarTeks <= lebarArea || lebarArea <= 0) return 0;
  const int16_t jarak = lebarTeks - lebarArea + 2;
  const uint32_t jeda = 12UL;
  const uint32_t siklus = (uint32_t)(jarak * 2) + jeda * 2;
  const uint32_t fase = (millis() / (uint32_t)max((uint16_t)25, msPerPx)) % siklus;
  if (fase < jeda) return 0;
  if (fase < jeda + (uint32_t)jarak) return (int16_t)(fase - jeda);
  if (fase < jeda * 2 + (uint32_t)jarak) return jarak;
  return (int16_t)(siklus - fase);
}

static void gambarKaligrafiSisi(
    uint16_t W, uint16_t H, uint8_t gaya, uint8_t maskSisi = MASK_KEDUA, uint16_t clrPaksa = 0) {
  const int16_t margin = lebarMarginSisi(W, gaya, maskSisi);
  if (margin == 0 || maskSisi == 0) return;

  // Masker sisi 32px aktif agar teks berjalan terpotong rapi di tepi kaligrafi 32x32
  if (maskSisi & MASK_KIRI) Disp->fillRect(0, 0, margin, H, HITAM);
  if (maskSisi & MASK_KANAN) Disp->fillRect((int16_t)W - margin, 0, margin, H, HITAM);

  const int16_t yPos = (H > 32) ? (int16_t)((H - 32) / 2) : 0;
  const bool tukarTunggal =
      (maskSisi == MASK_KANAN) && (((millis() / 4000UL) & 1UL) != 0);
  const int16_t xSisi[2] = {0, (int16_t)(W - 32)};

  for (int i = 0; i < 2; i++) {
    const uint8_t bit = (i == 0) ? MASK_KIRI : MASK_KANAN;
    if ((maskSisi & bit) == 0) continue;
    const int16_t sx = xSisi[i];
    const bool kiri = (i == 0 || tukarTunggal);
    const uint8_t elIkon = (i == 0) ? WARNA_BMP_KIRI : WARNA_BMP_KANAN;
    const uint16_t faseIkon = (i == 0) ? 0U : 85U;
    const uint8_t *bmp = kiri ? kBmpMuh32 : kBmpAllah32;
    if (gaya == SISI_BINGKAI_EMAS) {
      const uint8_t *bmpKufi = kiri ? kBmpMuhKufi32 : kBmpAllahKufi32;
      const uint16_t clrEmas = clrPaksa ? clrPaksa : resolveWarnaElemen(elIkon, KUNING, faseIkon);
      Disp->drawBitmap(sx, yPos, bmpKufi, 32, 32, clrEmas);
    } else if (gaya == SISI_KUFI_BIRU) {
      const uint16_t biruDalam = (gTemaWarna.el[WARNA_BMP_BINGKAI].mode == 0)
                                     ? jwsColor565(0, 32, 130)
                                     : HITAM;
      const uint16_t clrFrame = resolveWarnaElemen(WARNA_BMP_BINGKAI, CIAN, 170U);
      Disp->fillRect(sx + 5, yPos + 5, 21, 21, biruDalam);
      Disp->drawRect(sx + 3, yPos + 3, 25, 25, clrFrame);
      Disp->drawRect(sx + 4, yPos + 4, 23, 23, clrFrame);
      for (int16_t k = 0; k < 3; k++) {
        const int16_t len = 1 + k * 2;
        const int16_t off = 15 - k;
        Disp->drawFastHLine(sx + off, yPos + k, len, clrFrame);
        Disp->drawFastHLine(sx + off, yPos + 30 - k, len, clrFrame);
        Disp->drawFastVLine(sx + k, yPos + off, len, clrFrame);
        Disp->drawFastVLine(sx + 30 - k, yPos + off, len, clrFrame);
      }
      const uint8_t *bmpMurabba = kiri ? kBmpMuhMurabba : kBmpAllahMurabba;
      const uint16_t clrKufi = clrPaksa ? clrPaksa : resolveWarnaElemen(elIkon, PUTIH, faseIkon);
      Disp->drawBitmap(sx + 6, yPos + 6, bmpMurabba, 19, 19, clrKufi);
    } else {
      const uint16_t clrOrg = clrPaksa ? clrPaksa : resolveWarnaElemen(elIkon, HIJAU, faseIkon);
      Disp->drawBitmap(sx, yPos, bmp, 32, 32, clrOrg);
      if (gTemaWarna.el[WARNA_BMP_BINGKAI].mode != 0) {
        Disp->drawRect(sx, yPos, 32, 32, resolveWarnaElemen(WARNA_BMP_BINGKAI, CIAN, 170U));
      }
    }
  }
}

__attribute__((noinline)) static void gambarIkonMuadzin(int16_t x, int16_t y) {
  Disp->drawBitmap(x, y, kBmpMuadzin32, 32, 32, resolveWarnaElemen(WARNA_BMP_IKON, HIJAU, 42U));
}

__attribute__((noinline)) static void gambarBitmapSkala(
    int16_t x, int16_t y, const uint8_t *bmp, uint8_t w, uint8_t h, uint8_t scale, uint16_t clr) {
  if (scale <= 1) {
    Disp->drawBitmap(x, y, bmp, w, h, clr);
    return;
  }
  const uint8_t bpr = (uint8_t)((w + 7) >> 3);
  for (uint8_t ry = 0; ry < h; ++ry) {
    for (uint8_t rx = 0; rx < w; ++rx) {
      if ((pgm_read_byte(&bmp[ry * bpr + (rx >> 3)]) & (0x80 >> (rx & 7))) != 0) {
        Disp->fillRect(x + (int16_t)rx * scale, y + (int16_t)ry * scale, scale, scale, clr);
      }
    }
  }
}

__attribute__((noinline)) static void gambarTitikDuaBitmap(
    int16_t cx, int16_t y1, int16_t y2, bool besar, uint16_t clr, uint8_t scale = 1) {
  const uint8_t *bmp = besar ? kBmpTitikDuaBesar : kBmpTitikDuaDiamond;
  const uint8_t sz = besar ? 4 : 3;
  const int16_t off = besar ? 2 : 1;
  gambarBitmapSkala(cx - off * (int16_t)scale, y1 - off * (int16_t)scale, bmp, sz, sz, scale, clr);
  gambarBitmapSkala(cx - off * (int16_t)scale, y2 - off * (int16_t)scale, bmp, sz, sz, scale, clr);
}

__attribute__((noinline)) static int16_t lebarTeksJam16(const char *teks, bool rapat) {
  int16_t total = 0;
  for (const char *p = teks; *p != '\0'; ++p) {
    if (*p >= '0' && *p <= '9') {
      total += (int16_t)(rapat ? kLebarDigit16Rapat[*p - '0'] : kLebarDigit16[*p - '0']);
    } else if (*p == ':') {
      total += 3;
    } else {
      total += 4;
    }
    if (p[1] != '\0') {
      total += (*p == ':' || p[1] == ':') ? (rapat ? 0 : 1) : 1;
    }
  }
  return total;
}

__attribute__((noinline)) static void gambarTeksJam16(
    int16_t x, int16_t yTop, const char *teks, uint16_t clrDigit, uint16_t clrColon,
    bool rapat, uint8_t scale = 1) {
  int16_t cx = x;
  for (const char *p = teks; *p != '\0'; ++p) {
    if (*p >= '0' && *p <= '9') {
      const uint8_t dig = (uint8_t)(*p - '0');
      const uint8_t *bmp = rapat ? kBmpDigit16Rapat[dig] : kBmpDigit16[dig];
      const uint8_t w = rapat ? kLebarDigit16Rapat[dig] : kLebarDigit16[dig];
      gambarBitmapSkala(cx, yTop, bmp, 8, 16, scale, clrDigit);
      cx += ((int16_t)w + ((p[1] == ':') ? (rapat ? 0 : 1) : 1)) * (int16_t)scale;
    } else if (*p == ':') {
      gambarTitikDuaBitmap(cx + (int16_t)scale, yTop + 4 * (int16_t)scale, yTop + 11 * (int16_t)scale, false, clrColon, scale);
      cx += (3 + (rapat ? 0 : 1)) * (int16_t)scale;
    } else {
      cx += 5 * (int16_t)scale;
    }
  }
}

// Jam 29x16: Jam HH (6x16) + 2 titik dua diamond + Menit 5x7 (atas) & Detik 5x7 (bawah) sesuai referensi 08:52/31
__attribute__((noinline)) static void gambarJamTumpuk16(
    int16_t xLeft, uint8_t hh, uint8_t mm, uint8_t ss,
    uint16_t clrJam, uint16_t clrColon, uint8_t scale = 1, int16_t yTop = 0) {
  const int16_t sc = (int16_t)scale;
  gambarBitmapSkala(xLeft, yTop, kBmpDigit16Rapat[(hh / 10) % 10], 8, 16, scale, clrJam);
  gambarBitmapSkala(xLeft + 7 * sc, yTop, kBmpDigit16Rapat[hh % 10], 8, 16, scale, clrJam);
  gambarTitikDuaBitmap(xLeft + 15 * sc, yTop + 4 * sc, yTop + 11 * sc, false, clrColon, scale);
  gambarBitmapSkala(xLeft + 18 * sc, yTop, kBmpDigit5x7[(mm / 10) % 10], 8, 7, scale, clrJam);
  gambarBitmapSkala(xLeft + 24 * sc, yTop, kBmpDigit5x7[mm % 10], 8, 7, scale, clrJam);
  gambarBitmapSkala(xLeft + 18 * sc, yTop + 9 * sc, kBmpDigit5x7[(ss / 10) % 10], 8, 7, scale, clrJam);
  gambarBitmapSkala(xLeft + 24 * sc, yTop + 9 * sc, kBmpDigit5x7[ss % 10], 8, 7, scale, clrJam);
}

__attribute__((noinline)) static void gambarJamMerah(
    int16_t xLeft, uint8_t hh, uint8_t mm, bool kedipDetik, bool rapat = false) {
  char buf[6];
  snprintf(buf, sizeof(buf), "%02u:%02u", hh % 100, mm % 100);
  const uint16_t clrJam = resolveWarnaElemen(WARNA_JAM, MERAH);
  const uint16_t clrTitikNyala =
      (gTemaWarna.el[WARNA_SOROT].mode != 0) ? resolveWarnaElemen(WARNA_SOROT, clrJam, 64U) : clrJam;
  const uint16_t warnaTitik = (kedipDetik && (now.Second() % 2 == 0)) ? HITAM : clrTitikNyala;
  gambarTeksJam16(xLeft, 0, buf, clrJam, warnaTitik, rapat);
}

__attribute__((noinline)) static void pilihFontPesan(uint8_t fontId, uint8_t sz) {
  static const GFXfont *const kDaftarFont[8] = {
      &Tahoma5pt7b,
      &Tahoma8pt7b,
      &Org_01,
      &Font5x78pt7b,
      &SansSerif_bold_10,
      &DejaVu_LGC_Sans_Condensed_Bold_12,
      &Roboto_Bold_14,
      &Serif_bold_14,
  };
  Disp->setFont(kDaftarFont[(fontId < 8) ? fontId : 3]);
  Disp->setTextSize(sz > 0 ? sz : 1);
}

// Cetak teks per-karakter saat Tebal/Pelangi/Auto-RGB aktif agar jarak huruf tetap rapi
__attribute__((noinline)) static void cetakTeksGaya(
    int16_t cx, int16_t yBase, const char *teks, const MessageStyle &style, uint16_t solidClr) {
  const ElemenWarnaConfig &temaTeks = gTemaWarna.el[WARNA_TEKS];
  const bool tebal = (style.flags & 1) != 0;
  const bool pelangi = (temaTeks.mode == 2) || (temaTeks.mode == 0 && (style.flags & 2) != 0);
  const uint16_t clrSolidEfektif = (temaTeks.mode == 1) ? temaTeks.color : solidClr;
  if (!tebal && !pelangi) {
    jwsCetakTeks(cx, yBase, clrSolidEfektif, teks);
    return;
  }
  const uint32_t fase = hitungFaseAutoRgb(temaTeks.delayMs);
  for (uint16_t i = 0; teks[i] != '\0'; ++i) {
    uint16_t clr = pelangi ? warnaPelangi565((uint8_t)((fase + i * 22U) & 0xFF)) : clrSolidEfektif;
    Disp->setTextColor(clr);
    Disp->setCursor(cx, yBase);
    Disp->print(teks[i]);
    if (tebal) {
      Disp->setCursor(cx + 1, yBase);
      Disp->print(teks[i]);
      cx = Disp->getCursorX() + 1;
    } else {
      cx = Disp->getCursorX();
    }
  }
}

__attribute__((noinline)) static void formatJamSholat(float stime, char *buf, size_t len) {
  if (!isfinite(stime) || stime <= 0.0f) {
    snprintf(buf, len, "--:--");
    return;
  }
  uint8_t shour = (uint8_t)floor(stime);
  uint8_t sminute = (uint8_t)floor((stime - (float)shour) * 60.0f);
  snprintf(buf, len, "%02d:%02d", shour % 24, sminute % 60);
}

__attribute__((noinline)) static const char *namaPenuhUntukIdx(uint8_t idxAsli) {
  if (idxAsli == 4 && (daynow == 5 || harie == 5)) return "JUM'AT";
  static const char *const kNama[8] = {
      "IMSAK", "SUBUH", "TERBIT", "DUHA", "DZUHUR", "ASHAR", "MAGRIB", "ISYA'"};
  return (idxAsli < 8) ? kNama[idxAsli] : "SHOLAT";
}

// Pilih label jadwal sholat (4..6 karakter) yang pasti muat dalam batas lebar maxW tanpa bertabrakan
__attribute__((noinline)) static const char *labelJadwalUntukLebar(uint8_t idxAsli, int16_t maxW) {
  const char *penuh = namaPenuhUntukIdx(idxAsli);
  if (maxW >= 35) return penuh;
  // Fallback alami 5 huruf (<= 29px) saat ruang sempit < 35px (tidak pernah 3 huruf)
  if (idxAsli == 4 && !(daynow == 5 || harie == 5)) return "DUHUR";
  if (idxAsli == 6) return "MGRIB";
  if (idxAsli == 2) return "TERBT";
  return penuh;
}

float getWaktuSholatEfektif(uint8_t idx) {
  if (idx == 4 && harie == 5 && PrmAudioExt.jf_mode == 2 && PrmAudioExt.jf_fix_adhan == 1) {
    return (float)PrmAudioExt.jf_fix_h + (float)PrmAudioExt.jf_fix_m / 60.0f;
  }
  return (idx < 8) ? sholatT[idx] : NAN;
}

__attribute__((noinline)) static uint16_t jamFloatKeMenit(float val) {
  if (!isfinite(val)) return 0;
  float fx = fix_hour(val);
  // Gunakan floor agar 100% selaras dengan PRayer.cpp & jam yang tampil di panel
  uint16_t m = (uint16_t)floorf(fx * 60.0f + 1e-4f);
  return (m >= 1440U) ? 1439U : m;
}

__attribute__((noinline)) static uint8_t cariJadwalBerikutnya(
    char *namaOut, size_t namaSz, char *jamOut, size_t jamSz, char *sisaOut, size_t sisaSz,
    int32_t *outSisaDet = nullptr) {
  static const uint8_t kIdxWajib[5] = {1, 4, 5, 6, 7};
  const int32_t sekarangDet = (int32_t)jame * 3600L + (int32_t)menite * 60L + (int32_t)detike;

  int ketemuPos = -1;
  int32_t targetDet = 0;
  for (int i = 0; i < 5; i++) {
    uint8_t idx = kIdxWajib[i];
    float eff = getWaktuSholatEfektif(idx);
    if (!isfinite(eff)) continue;
    int32_t dSholat = (int32_t)lroundf(eff * 3600.0f);
    if (dSholat > sekarangDet) {
      ketemuPos = i;
      targetDet = dSholat;
      break;
    }
  }

  int32_t sisaDet = 0;
  if (ketemuPos < 0) {
    ketemuPos = 0;
    const float subuhVal = isfinite(sholatT[kIdxWajib[0]]) ? sholatT[kIdxWajib[0]] : 4.5f;
    int32_t subuhDet = (int32_t)lroundf(subuhVal * 3600.0f);
    sisaDet = (86400L - sekarangDet) + subuhDet;
  } else {
    sisaDet = targetDet - sekarangDet;
  }
  if (sisaDet < 0) sisaDet = 0;
  if (outSisaDet) *outSisaDet = sisaDet;

  uint8_t idxAsli = kIdxWajib[ketemuPos];
  snprintf(namaOut, namaSz, "%s", namaPenuhUntukIdx(idxAsli));
  formatJamSholat(getWaktuSholatEfektif(idxAsli), jamOut, jamSz);

  uint32_t jj = (uint32_t)(sisaDet / 3600L);
  uint32_t mm = (uint32_t)((sisaDet % 3600L) / 60L);
  uint32_t ss = (uint32_t)(sisaDet % 60L);
  snprintf(sisaOut, sisaSz, "-%02lu:%02lu:%02lu", (unsigned long)jj, (unsigned long)mm, (unsigned long)ss);
  return idxAsli;
}

// Garis pemisah interaktif: melacak progres menuju sholat berikutnya & berkedip amber saat < 15 mnt
__attribute__((noinline)) static void gambarGarisProgres(int16_t x, int16_t y, int16_t w, int32_t sisaDet) {
  if (w <= 4) return;
  Disp->drawFastHLine(x, y, w, jwsColor565(0, 40, 120));
  const bool segera = (sisaDet >= 0 && sisaDet < 900L);
  const int32_t clamped = constrain(sisaDet, 0L, 14400L);
  const int16_t fillW = (int16_t)max(2L, ((14400L - clamped) * (int32_t)w) / 14400L);
  const uint16_t clrFill = segera
      ? (((millis() / 450UL) & 1UL) ? resolveWarnaElemen(WARNA_SOROT, KUNING)
                                    : resolveWarnaElemen(WARNA_JAM, MERAH))
      : resolveWarnaElemen(WARNA_TANGGAL, CIAN, 30U);
  Disp->drawFastHLine(x, y, fillW, clrFill);
  Disp->drawPixel(x + min((int16_t)(w - 1), fillW), y, resolveWarnaElemen(WARNA_JADWAL, PUTIH));
}

__attribute__((noinline)) static uint16_t ukurLebarTeks(
    const char *txt, int16_t *byOut = nullptr, uint16_t *thOut = nullptr) {
  int16_t x1 = 0, y1 = 0;
  uint16_t tw = 0, th = 0;
  Disp->getTextBounds(txt, 0, 0, &x1, &y1, &tw, &th);
  if (byOut) *byOut = y1;
  if (thOut) *thOut = th;
  return tw;
}

__attribute__((noinline)) static void cetakTeksTengah(
    int16_t x, int16_t y, int16_t w, const char *txt, uint16_t clr) {
  const uint16_t tw = ukurLebarTeks(txt);
  jwsCetakTeks(x + (int16_t)max(0, ((int)w - (int)tw) / 2), y, clr, txt);
}

__attribute__((noinline)) static void cetakTeksTengahAtauMarquee(
    int16_t x, int16_t y, int16_t w, const char *txt, uint16_t clr, uint16_t stepMs) {
  const uint16_t tw = ukurLebarTeks(txt);
  const int16_t tx = ((int16_t)tw <= w)
                         ? (x + (w - (int16_t)tw) / 2)
                         : (x - hitungGeserMarquee((int16_t)tw, w, stepMs));
  jwsCetakTeks(tx, y, clr, txt);
}

__attribute__((noinline)) static void gambarSatuKolomJadwal(
    int16_t x, int16_t colW, int16_t yTop, const char *label, const char *jam, bool sorot) {
  const uint16_t clrLabel = sorot
      ? resolveWarnaElemen(WARNA_SOROT, HIJAU)
      : resolveWarnaElemen(WARNA_LABEL, CIAN);
  const uint16_t clrJam = sorot
      ? resolveWarnaElemen(WARNA_SOROT, KUNING, 40U)
      : resolveWarnaElemen(WARNA_JADWAL, PUTIH);
  setFontDefault5x7();
  cetakTeksTengah(x, yTop, colW, label, clrLabel);
  cetakTeksTengah(x, yTop + 8, colW, jam, clrJam);
}

static void gambarHeaderModeKlasikLebar(uint16_t W) {
  if (W < 112) return;
  setFontDefault5x7();
  uint32_t fase = (millis() / 4000UL) % 3;
  char infoKanan[28];
  if (fase == 0) {
    uint8_t hIdx = (now.DayOfWeek() <= 6) ? now.DayOfWeek() : 0;
    uint8_t pIdx = (tanggalJawa.pasaran <= 4) ? tanggalJawa.pasaran : 0;
    snprintf(infoKanan, sizeof(infoKanan), "%s %s", weekDay[hIdx], namaHariPasaran[pIdx]);
    Disp->setTextColor(resolveWarnaElemen(WARNA_TANGGAL, CIAN));
  } else if (fase == 1) {
    snprintf(infoKanan, sizeof(infoKanan), "%02d-%02d-%04d", now.Day(), now.Month(), now.Year());
    Disp->setTextColor(resolveWarnaElemen(WARNA_TANGGAL, PINK, 24U));
  } else {
    snprintf(infoKanan, sizeof(infoKanan), "%.18s", HIJRIAH_STR);
    Disp->setTextColor(resolveWarnaElemen(WARNA_TANGGAL, HIJAU, 48U));
  }
  int16_t rx = (int16_t)W - (int16_t)(strlen(infoKanan) * 6) - 2;
  if (rx < 74) rx = 74;
  Disp->setCursor(rx, 8);
  Disp->print(infoKanan);

  char detikBuf[10];
  snprintf(detikBuf, sizeof(detikBuf), "%02d:%02d:%02d", now.Hour(), now.Minute(), now.Second());
  jwsCetakTeks(W >= 128 ? 78 : 74, 15, resolveWarnaElemen(WARNA_JAM, KUNING), detikBuf);
}

static char kJumatFixBuf[8] = "11:50";
__attribute__((noinline)) static const char *teksJamUntukIdx(uint8_t idx) {
  if (idx == 4 && harie == 5 && PrmAudioExt.jf_mode == 2 && PrmAudioExt.jf_fix_adhan == 1) {
    snprintf(kJumatFixBuf, sizeof(kJumatFixBuf), "%02u:%02u", PrmAudioExt.jf_fix_h % 24, PrmAudioExt.jf_fix_m % 60);
    return kJumatFixBuf;
  }
  const char *const kJam[8] = {imsak, subuh, terbit, duha, duhur, asar, magrib, isya};
  return (idx < 8) ? kJam[idx] : "--:--";
}

static const uint8_t kJadwalRingkas[6] = {1, 4, 5, 6, 7, 0};
static const uint8_t kSet4Jadwal[2][4] = {{1, 4, 5, 6}, {5, 6, 7, 0}};

// Mode 0: Kaligrafi Hijau Kiri-Kanan + Jam Merah + Kolom Jadwal Sorot (4-6 karakter) + Progres Bar
static void gambarModeKaligrafiJadwal(uint16_t W, uint16_t H) {
  const int16_t margin = lebarMarginMode(W, 0);
  const bool panel128 = (W >= 120 && W < 180);
  const uint16_t zonaAtasH = (H >= 48) ? (H - 14) : 16;
  Disp->fillRect(margin, 0, (int16_t)W - 2 * margin, zonaAtasH + 1, HITAM);

  gambarJamMerah(panel128 ? margin : (margin + 1), now.Hour(), now.Minute(), true, panel128);

  const int16_t jx = panel128 ? (margin + 30) : (margin + 36);
  const int16_t jw = (int16_t)W - margin - jx;
  char namaS[10], jamS[8], sisaS[12];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(
      namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);

  setFontDefault5x7();
  // Pastikan tiap kolom minimal >= 38px agar nama sholat 4..6 huruf tidak bertabrakan
  if (jw >= 156) {
    const uint8_t hal = (uint8_t)((millis() / 3500UL) & 1UL);
    const int16_t colW = jw / 4;
    for (int k = 0; k < 4; k++) {
      uint8_t idx = kSet4Jadwal[hal][k];
      gambarSatuKolomJadwal(
          jx + k * colW, colW, 7, labelJadwalUntukLebar(idx, colW - 2),
          teksJamUntukIdx(idx), idx == nextIdx);
    }
  } else {
    const int n = (jw >= 114) ? 3 : ((jw >= 76) ? 2 : 1);
    const uint8_t hal = (uint8_t)((millis() / 2800UL) % (uint32_t)(6 / n));
    const int16_t colW = jw / n;
    for (int k = 0; k < n; k++) {
      uint8_t idx = kJadwalRingkas[hal * n + k];
      gambarSatuKolomJadwal(
          jx + k * colW, colW, 7, labelJadwalUntukLebar(idx, (n > 1) ? (colW - 2) : colW),
          teksJamUntukIdx(idx), idx == nextIdx);
    }
  }
  gambarGarisProgres(jx - 1, zonaAtasH, (int16_t)W - margin - (jx - 1), sisaDet);
}

// Pilih format hitung mundur terpendek yang muat di lebar kolom (DRY untuk Mode 1, 2, 4, 6)
__attribute__((noinline)) static const char *pilihCountdownRingkas(
    int16_t maxW, int32_t sisaDet, const char *sisaFull, char *buf, size_t len) {
  if ((int16_t)ukurLebarTeks(sisaFull) <= maxW) return sisaFull;
  const int d = (sisaDet > 0) ? (int)sisaDet : 0;
  if (d >= 3600) {
    snprintf(buf, len, "-%dj%02d", d / 3600, (d % 3600) / 60);
  } else {
    snprintf(buf, len, "-%02d:%02d", d / 60, d % 60);
  }
  if ((int16_t)ukurLebarTeks(buf) > maxW) snprintf(buf, len, "-%dm", max(1, d / 60));
  return buf;
}

__attribute__((noinline)) static const char *sisaMuatDenganNama(
    int16_t maxW, const char *nama, int32_t sisaDet, const char *sisaFull, char *buf, size_t len) {
  char test[28];
  snprintf(test, sizeof(test), "%s %s", nama, sisaFull);
  if ((int16_t)ukurLebarTeks(test) <= maxW) return sisaFull;
  const uint16_t twN = ukurLebarTeks(nama);
  return pilihCountdownRingkas(
      max((int16_t)16, (int16_t)(maxW - (int16_t)twN - 4)),
      sisaDet, sisaFull, buf, len);
}

static uint16_t warnaInfoBerikutnya(bool tampilJam, bool segera) {
  if (tampilJam) return resolveWarnaElemen(WARNA_JADWAL, PINK);
  return segera ? resolveWarnaElemen(WARNA_JAM, MERAH)
                : resolveWarnaElemen(WARNA_SOROT, KUNING);
}

// Mode 1: Kaligrafi Bingkai Emas 32x32 + Jam Merah + Countdown Sholat + Progres Bar
static void gambarModeJamCountdown(uint16_t W, uint16_t H) {
  const int16_t margin = lebarMarginMode(W, 1);
  const bool panel128 = (W >= 120 && W < 180);
  const uint16_t zonaAtasH = (H >= 48) ? (H - 14) : 17;
  Disp->fillRect(margin, 0, W - 2 * margin, zonaAtasH + 1, HITAM);
  gambarJamMerah(panel128 ? margin : (margin + 1), now.Hour(), now.Minute(), true, panel128);

  char namaS[10], jamS[8], sisaS[12];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(
      namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);
  const bool segera = (sisaDet < 900L);

  const int16_t sx = panel128 ? (margin + 30) : (margin + 36);
  const int16_t sw = (int16_t)W - margin - sx;
  setFontDefault5x7();
  bool tampilJam = ((millis() / 3500UL) % 2) == 0;
  const uint16_t clrKanan = warnaInfoBerikutnya(tampilJam, segera);

  if (sw >= 78) {
    char ringkas[12], gabungan[28];
    const char *kananStr = tampilJam
        ? jamS
        : sisaMuatDenganNama(sw, namaS, sisaDet, sisaS, ringkas, sizeof(ringkas));
    snprintf(gabungan, sizeof(gabungan), "%s %s", namaS, kananStr);
    const uint16_t tw = ukurLebarTeks(gabungan);
    int16_t gx = sx + (int16_t)max(0, ((int)sw - (int)tw) / 2);
    jwsCetakTeks(gx, 12, resolveWarnaElemen(WARNA_LABEL, HIJAU), namaS);
    Disp->print(' ');
    Disp->setTextColor(clrKanan);
    Disp->print(kananStr);
  } else {
    const char *lbl = labelJadwalUntukLebar(nextIdx, sw);
    const uint16_t clrLbl =
        segera ? (((millis() / 500UL) & 1UL) ? resolveWarnaElemen(WARNA_SOROT, KUNING)
                                             : resolveWarnaElemen(WARNA_LABEL, HIJAU))
               : resolveWarnaElemen(WARNA_LABEL, HIJAU);
    cetakTeksTengah(sx, 7, sw, lbl, clrLbl);

    char ringkas[12];
    const char *baris2 = tampilJam ? jamS : pilihCountdownRingkas(sw, sisaDet, sisaS, ringkas, sizeof(ringkas));
    cetakTeksTengah(sx, 15, sw, baris2, clrKanan);
  }
  gambarGarisProgres(sx - 1, zonaAtasH, (int16_t)W - margin - (sx - 1), sisaDet);
}

static void gambarModeMultiJadwal(uint16_t W, uint16_t H) {
  const int16_t margin = 0; // Mode 2 selalu layar penuh tanpa kaligrafi sisi
  const int16_t cw = (int16_t)W - 2 * margin;
  uint16_t batasBawah = (H >= 48) ? (H - 12) : ((W >= 120) ? 24 : 19);
  Disp->fillRect(margin, 0, cw, batasBawah, HITAM);

  setFontDefault5x7();
  char jamStr[10];
  snprintf(jamStr, sizeof(jamStr), "%02d:%02d:%02d", now.Hour(), now.Minute(), now.Second());

  char namaS[10], jamS[8], sisaS[12];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(
      namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);
  const bool altInfo = ((millis() / 3500UL) & 1UL) != 0;
  uint16_t tw = 0;

  if (cw >= 100) {
    jwsCetakTeks(margin + 1, 6, resolveWarnaElemen(WARNA_JAM, KUNING), jamStr);

    const int16_t maxR = cw - 49;
    char infoAtas[26], ringkas[12];
    if (altInfo) {
      snprintf(infoAtas, sizeof(infoAtas), "%s %s", namaS,
               sisaMuatDenganNama(maxR, namaS, sisaDet, sisaS, ringkas, sizeof(ringkas)));
      tw = ukurLebarTeks(infoAtas);
    } else {
      snprintf(infoAtas, sizeof(infoAtas), "NEXT %s %s", namaS, jamS);
      tw = ukurLebarTeks(infoAtas);
      if ((int16_t)tw > maxR) {
        snprintf(infoAtas, sizeof(infoAtas), "%s %s", namaS, jamS);
        tw = ukurLebarTeks(infoAtas);
      }
    }
    int16_t kx = margin + (int16_t)max(48, (int)cw - (int)tw - 1);
    jwsCetakTeks(kx, 6,
            altInfo ? resolveWarnaElemen(WARNA_SOROT, CIAN) : resolveWarnaElemen(WARNA_LABEL, HIJAU),
            infoAtas);
  } else {
    char topBuf[24];
    if (altInfo && W >= 120) {
      snprintf(topBuf, sizeof(topBuf), "%s %s", namaS, jamS);
    } else {
      snprintf(topBuf, sizeof(topBuf), "%s", jamStr);
    }
    cetakTeksTengahAtauMarquee(
        margin, 6, cw, topBuf,
        (altInfo && W >= 120) ? resolveWarnaElemen(WARNA_LABEL, HIJAU)
                              : resolveWarnaElemen(WARNA_JAM, KUNING),
        65);
  }

  if (W >= 120) {
    if (cw >= 120) {
    if (H >= 48) {
      Disp->drawFastHLine(margin, 8, cw, resolveWarnaElemen(WARNA_TANGGAL, BIRU));
      const int16_t cW = cw / 3;
      const int16_t rowGap = max((int16_t)18, (int16_t)((H - 22) / 2));
      const int16_t y1 = (int16_t)max(12, ((int)H - 14 - rowGap - 14) / 2);
      for (int i = 0; i < 6; i++) {
        uint8_t idx = kJadwalRingkas[i];
        gambarSatuKolomJadwal(
            margin + (i % 3) * cW, cW, (i < 3) ? y1 : (int16_t)(y1 + rowGap),
            labelJadwalUntukLebar(idx, cW - 2), teksJamUntukIdx(idx), idx == nextIdx);
      }
    } else {
        const bool empat = (cw >= 156);
        const int n = empat ? 4 : 3;
        const uint8_t hal = (uint8_t)((millis() / 3800UL) & 1UL);
        const int16_t step = cw / n;
        for (int k = 0; k < n; k++) {
          uint8_t idx = empat ? kSet4Jadwal[hal][k] : kJadwalRingkas[hal * 3 + k];
          gambarSatuKolomJadwal(
              margin + k * step, step, 14,
              labelJadwalUntukLebar(idx, step - 2), teksJamUntukIdx(idx), idx == nextIdx);
        }
      }
    } else {
      // Panel 128px (cw = 64px): susun horizontal Nama (4-6 huruf) di kiri + Jam di kanan agar 0 tabrakan
      if (H >= 48) Disp->drawFastHLine(margin, 8, cw, resolveWarnaElemen(WARNA_TANGGAL, BIRU));
      const int nBaris = (H >= 48) ? 4 : 2;
      const uint8_t start = (nBaris == 4)
                                ? (uint8_t)(((millis() / 3500UL) & 1UL) ? 2 : 0)
                                : (uint8_t)(((millis() / 3000UL) % 3UL) * 2);
      for (int r = 0; r < nBaris; r++) {
        uint8_t idx = kJadwalRingkas[start + r];
        bool sorot = (idx == nextIdx);
        int16_t yBaris = (H >= 48) ? (int16_t)(16 + r * 9) : (int16_t)(14 + r * 8);
        const char *lbl = namaPenuhUntukIdx(idx);
        const char *jamT = teksJamUntukIdx(idx);
        const uint16_t twJ = ukurLebarTeks(jamT);
        jwsCetakTeks(margin, yBaris,
                sorot ? resolveWarnaElemen(WARNA_SOROT, KUNING) : resolveWarnaElemen(WARNA_LABEL, CIAN),
                lbl);
        jwsCetakTeks(margin + cw - (int16_t)twJ, yBaris,
                sorot ? resolveWarnaElemen(WARNA_SOROT, HIJAU, 40U) : resolveWarnaElemen(WARNA_JADWAL, PUTIH),
                jamT);
      }
    }
  } else {
    Disp->drawFastHLine(0, 8, W, resolveWarnaElemen(WARNA_TANGGAL, BIRU));
    uint8_t slot = (uint8_t)((millis() / 2500UL) % 6);
    uint8_t idx = kJadwalRingkas[slot];
    char satu[16];
    snprintf(satu, sizeof(satu), "%s %s", namaPenuhUntukIdx(idx), teksJamUntukIdx(idx));
    tw = ukurLebarTeks(satu);
    int16_t sx = ((int16_t)tw <= (int16_t)W)
                     ? (((int16_t)W - (int16_t)tw) / 2)
                     : -hitungGeserMarquee((int16_t)tw, (int16_t)W, 65);
    jwsCetakTeks(sx, 16,
            (idx == nextIdx) ? resolveWarnaElemen(WARNA_SOROT, HIJAU) : resolveWarnaElemen(WARNA_JADWAL, PUTIH),
            satu);
  }
  gambarGarisProgres(margin, batasBawah - 1, cw, sisaDet);
}

static SlotTampilanCache *ambilCacheSlot(int address, int style_addr);

static struct {
  int address;
  int16_t cw;
  char teks[144];
  uint8_t nSeg;
  int16_t off[4];
  uint16_t tw[4];
  bool valid;
} gDaftarCache = {-1, 0, {0}, 0, {0}, {0}, false};

__attribute__((noinline)) static void gambarBarisBerlabel(
    int16_t cx, int16_t cw, int16_t y, const char *entri, uint16_t clrKiri, uint16_t clrKanan,
    int16_t cachedTw = -1) {
  const char *titik = strchr(entri, ':');
  setFontDefault5x7();
  uint16_t tw = (cachedTw >= 0) ? (uint16_t)cachedTw : 0;
  if (cachedTw < 0) {
    int16_t x1, y1;
    uint16_t th = 0;
    Disp->getTextBounds(entri, 0, 0, &x1, &y1, &tw, &th);
  }
  int16_t startX = ((int16_t)tw <= cw)
                       ? (cx + (cw - (int16_t)tw) / 2)
                       : (cx - hitungGeserMarquee((int16_t)tw, cw, 65));
  Disp->setCursor(startX, y);
  if (titik) {
    Disp->setTextColor(clrKiri);
    for (const char *p = entri; p <= titik; ++p) Disp->print(*p);
    Disp->setTextColor(clrKanan);
    Disp->print(titik + 1);
  } else {
    Disp->setTextColor(clrKiri);
    Disp->print(entri);
  }
}

// Helper bersama Mode 3 (Petugas Jum'at) & Mode 9 (Laporan Kas & Infaq Masjid)
__attribute__((noinline)) static void gambarDaftarBerlabel(
    uint16_t W, uint16_t H, int16_t margin, const char *judul, int addr, int styleAddr,
    const char *cadangan, uint16_t clrJudul, uint16_t clrKiri, uint16_t clrKanan,
    const char *sumberKhusus) {
  const int16_t cw = (int16_t)W - 2 * margin;
  Disp->fillRect(margin, 0, cw, (H >= 48) ? (H - 12) : H, HITAM);

  setFontDefault5x7();
  cetakTeksTengahAtauMarquee(margin, 7, cw, judul, clrJudul, 65);
  Disp->drawFastHLine(margin, 9, cw, resolveWarnaElemen(WARNA_TANGGAL, BIRU));
  const int16_t shX = margin + (int16_t)((millis() / 40UL) % (uint32_t)max((int16_t)4, cw));
  Disp->drawFastHLine(
      shX, 9, min((int16_t)6, (int16_t)(margin + cw - shX)),
      resolveWarnaElemen(WARNA_SOROT, CIAN));

  const char *sumber = nullptr;
  if (sumberKhusus && sumberKhusus[0] != '\0') {
    sumber = sumberKhusus;
  } else {
    SlotTampilanCache *slotData = ambilCacheSlot(addr, styleAddr);
    sumber = (slotData && slotData->teks[0] != '\0') ? slotData->teks : cadangan;
  }

  // Gunakan cache hasil pemecahan segmen & lebar piksel agar tidak hitung ulang di tiap frame
  if (!gDaftarCache.valid || gDaftarCache.address != addr || gDaftarCache.cw != cw ||
      strcmp(gDaftarCache.teks, sumber) != 0) {
    char kerja[144];
    snprintf(kerja, sizeof(kerja), "%s", sumber);
    snprintf(gDaftarCache.teks, sizeof(gDaftarCache.teks), "%s", sumber);
    gDaftarCache.address = addr;
    gDaftarCache.cw = cw;
    gDaftarCache.nSeg = 0;
    char *cur = kerja;
    char dst[144];
    size_t pos = 0;
    while (*cur != '\0' && gDaftarCache.nSeg < 4) {
      while (*cur == ' ' || *cur == '|' || *cur == ';') cur++;
      if (*cur == '\0') break;
      char *awal = cur;
      while (*cur != '\0' && *cur != '|' && *cur != ';') cur++;
      char *akhir = cur;
      if (*cur != '\0') *cur++ = '\0';
      while (akhir > awal && akhir[-1] == ' ') *--akhir = '\0';
      if (*awal != '\0') {
        size_t len = strlen(awal) + 1;
        if (pos + len <= sizeof(dst)) {
          gDaftarCache.off[gDaftarCache.nSeg] = (int16_t)pos;
          memcpy(dst + pos, awal, len);
          gDaftarCache.tw[gDaftarCache.nSeg] = ukurLebarTeks(awal);
          gDaftarCache.nSeg++;
          pos += len;
        }
      }
    }
    if (gDaftarCache.nSeg > 0) {
      memcpy(gDaftarCache.teks, dst, pos);
    } else {
      gDaftarCache.teks[0] = '\0';
      gDaftarCache.off[0] = 0;
      gDaftarCache.tw[0] = 0;
      gDaftarCache.nSeg = 1;
    }
    gDaftarCache.valid = true;
  }

  const int nSeg = gDaftarCache.nSeg;
  const int16_t yRowA = (H >= 64) ? (int16_t)(H / 2 - 4) : 18;
  const int16_t yRowB = (H >= 64) ? (int16_t)(H / 2 + 12) : 29;
  const int baseIdx = (nSeg > 2) ? (int)((millis() / 3500UL) % nSeg) : 0;
  gambarBarisBerlabel(margin, cw, yRowA, gDaftarCache.teks + gDaftarCache.off[baseIdx], clrKiri, clrKanan, gDaftarCache.tw[baseIdx]);
  if (nSeg >= 2) {
    const int nextI = (baseIdx + 1) % nSeg;
    gambarBarisBerlabel(margin, cw, yRowB, gDaftarCache.teks + gDaftarCache.off[nextI], clrKiri, clrKanan, gDaftarCache.tw[nextI]);
  } else {
    SlotTampilanCache *slotMasjid = ambilCacheSlot(550, 620);
    const char *masjidStr =
        (slotMasjid && slotMasjid->teks[0] != '\0') ? slotMasjid->teks : HIJRIAH_STR;
    gambarBarisBerlabel(margin, cw, yRowB, masjidStr, clrKiri, clrKanan);
  }
}

// Hitung sisa hari ke Jum'at terdekat (0 = hari ini) & pasaran Jawanya berdasarkan hari sipil
static void hitungJumatBerikutnya(uint8_t &outSisaHari, uint8_t &outPasaranIdx) {
  const uint8_t dow = (now.DayOfWeek() <= 6) ? now.DayOfWeek() : 0;
  const uint8_t pNow = (tanggalJawa.pasaran <= 4) ? tanggalJawa.pasaran : 0;
  const uint16_t mNow = (uint16_t)now.Hour() * 60U + now.Minute();
  const uint16_t mMag = (uint16_t)waktuMagrib.jam * 60U + waktuMagrib.menit;
  const uint8_t pSipil = (uint8_t)((pNow + ((mNow >= mMag) ? 4U : 0U)) % 5U);
  outSisaHari = (uint8_t)((5U + 7U - dow) % 7U);
  outPasaranIdx = (uint8_t)((pSipil + outSisaHari) % 5U);
}

// Mode 3: Kufi Biru-Putih + Info Jum'at Mendatang (Pasaran) + Petugas Terstruktur
static void gambarModeMasjidKalender(uint16_t W, uint16_t H) {
  const int16_t margin = lebarMarginMode(W, 3);
  const int16_t cw = (int16_t)W - 2 * margin;
  uint8_t sisaHari = 0, pJumat = 0;
  hitungJumatBerikutnya(sisaHari, pJumat);

  char judulBuf[32];
  const uint8_t faseAlt = (uint8_t)((millis() / 3200UL) % 3UL);
  uint16_t clrJudul = CIAN;
  if (cw >= 148 && faseAlt != 2) {
    snprintf(
        judulBuf, sizeof(judulBuf),
        (sisaHari == 0) ? "HARI INI JUM'AT %s"
                        : ((sisaHari == 1) ? "BESOK JUM'AT %s" : "JUM'AT %s DEPAN"),
        namaHariPasaran[pJumat]);
    clrJudul = KUNING;
  } else if (faseAlt == 0) {
    snprintf(judulBuf, sizeof(judulBuf), "JUM'AT %s", namaHariPasaran[pJumat]);
    clrJudul = KUNING;
  } else if (faseAlt == 1) {
    snprintf(
        judulBuf, sizeof(judulBuf),
        (sisaHari == 0) ? "HR INI JUM'AT"
                        : ((sisaHari == 1) ? "BESOK JUM'AT" : "PETUGAS JUM'AT"));
  } else {
    snprintf(judulBuf, sizeof(judulBuf), "KHUTBAH %s", duhur);
    clrJudul = HIJAU;
  }

  gambarDaftarBerlabel(
      W, H, margin, judulBuf, 710, 780, "Khatib : USTADZ | Imam : USTADZ",
      resolveWarnaElemen(WARNA_LABEL, clrJudul),
      resolveWarnaElemen(WARNA_SOROT, HIJAU),
      resolveWarnaElemen(WARNA_JADWAL, PINK),
      getJumatPasaranText(pJumat));
}

__attribute__((noinline)) static void gambarModeMinimalisMalam(uint16_t W, uint16_t H) {
  const int16_t margin = 0; // Mode 4 selalu layar penuh tanpa kaligrafi sisi
  const int16_t cw = (int16_t)W - 2 * margin;
  Disp->fillRect(margin, 0, cw, H, HITAM);

  char namaS[10], jamS[8], sisaS[12];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(
      namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);
  const uint16_t hijauRedup = jwsColor565(0, 150, 75);
  const uint16_t clrLabelMalam = resolveWarnaElemen(WARNA_LABEL, hijauRedup);
  const uint16_t clrSorotMalam = resolveWarnaElemen(WARNA_SOROT, KUNING);
  const uint16_t clrBawahMalam = resolveWarnaElemen(WARNA_TANGGAL, ABU);
  const uint16_t yGaris = (H >= 48) ? (H - 12) : 17;
  setFontDefault5x7();
  if (W >= 112) {
    // Jam merah 4 digit di kiri makan x=1..31; zona kanan mulai x=35 agar bebas bertumpuk
    const int16_t sx = 35;
    const int16_t sw = (int16_t)W - sx;
    if (sw >= 72) {
      char barisAtas[20];
      snprintf(barisAtas, sizeof(barisAtas), "%s %s", namaS, jamS);
      cetakTeksTengahAtauMarquee(sx, 7, sw, barisAtas, clrLabelMalam, 65);

      char ringkas[12];
      const char *barisBawah = pilihCountdownRingkas(sw, sisaDet, sisaS, ringkas, sizeof(ringkas));
      cetakTeksTengah(
          sx, 15, sw, barisBawah,
          (sisaDet < 900L) ? clrSorotMalam : resolveWarnaElemen(WARNA_JADWAL, hijauRedup));
    } else {
      const char *lbl = labelJadwalUntukLebar(nextIdx, sw);
      cetakTeksTengah(sx, 7, sw, lbl, clrLabelMalam);

      const bool altCountdown = ((millis() / 4000UL) & 1UL) != 0;
      char ringkas[12];
      const char *baris2 = altCountdown
          ? pilihCountdownRingkas(sw, sisaDet, sisaS, ringkas, sizeof(ringkas))
          : jamS;
      cetakTeksTengah(
          sx, 15, sw, baris2,
          (altCountdown && sisaDet < 900L)
              ? clrSorotMalam
              : resolveWarnaElemen(WARNA_JADWAL, hijauRedup));
    }
    // Masker area kiri sebelum menggambar jam besar+menit/detik agar teks geser tidak menabrak
    Disp->fillRect(0, 0, sx - 1, yGaris, HITAM);
    const uint16_t clrJamMalam = resolveWarnaElemen(WARNA_JAM, MERAH);
    const uint16_t clrTitikMalam = (now.Second() % 2 == 0)
        ? HITAM
        : ((gTemaWarna.el[WARNA_SOROT].mode != 0) ? resolveWarnaElemen(WARNA_SOROT, clrJamMalam, 64U)
                                                  : clrJamMalam);
    gambarJamTumpuk16(1, now.Hour(), now.Minute(), now.Second(), clrJamMalam, clrTitikMalam);

    Disp->drawFastHLine(margin, yGaris, cw, resolveWarnaElemen(WARNA_TANGGAL, jwsColor565(0, 38, 65)));
    Disp->fillRect(
        margin + (int16_t)((now.Second() * max(2, (int)cw - 2)) / 60), yGaris, 2, 1,
        resolveWarnaElemen(WARNA_SOROT, jwsColor565(0, 140, 160)));

    char bawahBuf[34];
    if (((millis() / 5000UL) & 1UL) == 0) {
      snprintf(bawahBuf, sizeof(bawahBuf), "%s", HIJRIAH_STR);
    } else {
      uint8_t hIdx = (now.DayOfWeek() <= 6) ? now.DayOfWeek() : 0;
      uint8_t pIdx = (tanggalJawa.pasaran <= 4) ? tanggalJawa.pasaran : 0;
      snprintf(bawahBuf, sizeof(bawahBuf), "%s %s", weekDay[hIdx], namaHariPasaran[pIdx]);
    }
    setFontDefault5x7();
    const int16_t availW = max((int16_t)8, (int16_t)(cw - 2));
    cetakTeksTengahAtauMarquee(margin + 1, H - 3, availW, bawahBuf, clrBawahMalam, 65);
  } else {
    gambarJamMerah((int16_t)max(1, ((int)W - 30) / 2), now.Hour(), now.Minute(), true, true);
    Disp->drawFastHLine(0, yGaris, W, resolveWarnaElemen(WARNA_TANGGAL, jwsColor565(0, 38, 65)));
    char baris[16];
    snprintf(baris, sizeof(baris), "%s %s", namaS, jamS);
    const int16_t availW = max((int16_t)8, (int16_t)((int)W - 2));
    cetakTeksTengahAtauMarquee(1, H - 3, availW, baris, clrLabelMalam, 65);
  }
}

static int16_t lebarMaskJamBesar(uint16_t W, uint16_t H, bool denganDetik = false) {
  if (W < 100) return 28;
  if (denganDetik && W >= 192 && H >= 30 && H < 48) return 71;
  if (H >= 80 && W >= 180) return 80;
  return (H >= 48) ? 59 : 44;
}

__attribute__((noinline)) static void gambarDigit7Seg(
    int16_t x, int16_t y, uint8_t d, int16_t w, int16_t h, int16_t t, uint16_t clr) {
  static const uint8_t kSeg[10] = {0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F};
  if (d > 9) return;
  const uint8_t m = kSeg[d];
  const int16_t mid = h / 2;
  const int16_t gt = t / 2;

  struct SegH { uint8_t bit; int16_t y0; int8_t dir; };
  const SegH kSH[3] = {
      {0x01, y, 1},
      {0x08, (int16_t)(y + h - t), -1},
      {0x40, (int16_t)(y + mid - gt), 0},
  };
  for (const auto &s : kSH) {
    if ((m & s.bit) == 0) continue;
    for (int16_t r = 0; r < t; r++) {
      const int16_t ins = 1 + ((s.dir > 0) ? r : ((s.dir < 0) ? (t - 1 - r) : abs(r - gt)));
      if (w > 2 * ins) Disp->drawFastHLine(x + ins, s.y0 + r, w - 2 * ins, clr);
    }
  }

  struct SegV { uint8_t bit; int16_t x0, y0, y1; bool left; };
  const SegV kSV[4] = {
      {0x02, (int16_t)(x + w - t), (int16_t)(y + 1), (int16_t)(y + mid - 1), false},
      {0x04, (int16_t)(x + w - t), (int16_t)(y + mid + 1), (int16_t)(y + h - 2), false},
      {0x10, x, (int16_t)(y + mid + 1), (int16_t)(y + h - 2), true},
      {0x20, x, (int16_t)(y + 1), (int16_t)(y + mid - 1), true},
  };
  for (const auto &s : kSV) {
    if ((m & s.bit) == 0) continue;
    for (int16_t c = 0; c < t; c++) {
      const int16_t len = s.y1 - s.y0 + 1 - 2 * c;
      if (len > 0) {
        Disp->drawFastVLine(s.left ? (s.x0 + c) : (s.x0 + t - 1 - c), s.y0 + c, len, clr);
      }
    }
  }
}

// Mode 6 & 8 (bagian 1): Jam merah 7-segmen beveled adaptif (HH:MM atau HH:MM:SS di widescreen Mode 8)
static void gambarJamBesarPenuh(uint16_t W, uint16_t H, bool denganDetik = false) {
  if (W < 120) return;
  const int16_t margin = 0; // Mode 6 & 8 selalu layar penuh tanpa kaligrafi sisi
  const int16_t cw = (int16_t)W - 2 * margin;
  const bool modeDetik = denganDetik && W >= 192 && H >= 30 && H < 48;
  const bool tinggiJumbo = (H >= 80 && cw >= 180);
  const bool tinggiBesar = (H >= 48);
  const bool lebarBesar = (cw >= 100);
  const int16_t dw = lebarBesar ? (tinggiJumbo ? 15 : (tinggiBesar ? 11 : 9)) : 5;
  const int16_t dh = lebarBesar ? (tinggiJumbo ? 52 : (tinggiBesar ? 38 : 28)) : (tinggiBesar ? 24 : 15);
  const int16_t dt = (lebarBesar && tinggiBesar) ? (tinggiJumbo ? 4 : 3) : 2;
  const int16_t dg = (lebarBesar && tinggiBesar) ? (tinggiJumbo ? 4 : 3) : 1;
  const int16_t yTop = lebarBesar
      ? (tinggiBesar ? (int16_t)max(2, ((int)H - 16 - dh) / 2) : (int16_t)((H - dh) / 2))
      : (tinggiBesar ? 2 : 1);
  const int16_t maskW = lebarMaskJamBesar(W, H, modeDetik);
  Disp->fillRect(margin, 0, maskW, lebarBesar ? (int16_t)H : (yTop + dh + 1), HITAM);

  const int16_t x0 = margin + 1;
  const uint16_t clrJamBesar = resolveWarnaElemen(WARNA_JAM, MERAH);
  const uint16_t warnaTitik =
      (now.Second() % 2 == 0) ? HITAM : resolveWarnaElemen(WARNA_SOROT, KUNING, 64U);
  const int16_t dy1 = yTop + dh / 3;
  const int16_t dy2 = yTop + (dh * 2) / 3;
  const int16_t colonGap = max((int16_t)2, dg);
  const int16_t dot1X = x0 + 2 * dw + dg + colonGap;
  gambarTitikDuaBitmap(dot1X, dy1, dy2, tinggiBesar, warnaTitik);

  const uint8_t dig[6] = {
      (uint8_t)((now.Hour() / 10) % 10),
      (uint8_t)(now.Hour() % 10),
      (uint8_t)((now.Minute() / 10) % 10),
      (uint8_t)(now.Minute() % 10),
      (uint8_t)((now.Second() / 10) % 10),
      (uint8_t)(now.Second() % 10),
  };
  int16_t xPos[6] = {
      x0,
      (int16_t)(x0 + dw + dg),
      (int16_t)(dot1X + colonGap + 1),
      (int16_t)(dot1X + colonGap + 1 + dw + dg),
      0,
      0,
  };
  const int nDig = modeDetik ? 6 : 4;
  if (modeDetik) {
    const int16_t dot2X = xPos[3] + dw + 2;
    gambarTitikDuaBitmap(dot2X, dy1, dy2, false, warnaTitik);
    xPos[4] = dot2X + 3;
    xPos[5] = dot2X + 4 + dw;
  }
  for (int i = 0; i < nDig; i++) {
    gambarDigit7Seg(xPos[i], yTop, dig[i], dw, dh, dt, clrJamBesar);
  }
}

// Mode 6 (bagian 2): Info sholat/countdown (4-6 huruf penuh) di sebelah kanan jam 7-segmen + progres
static void gambarModeJamBesarInfoTop(uint16_t W, uint16_t H) {
  const int16_t margin = 0; // Mode 6 selalu layar penuh tanpa kaligrafi sisi
  const int16_t rx = margin + lebarMaskJamBesar(W, H);
  const int16_t rw = (int16_t)W - margin - rx;
  const uint16_t yBatas = (H >= 48) ? (H - 17) : 16;
  Disp->fillRect(rx, 0, rw, yBatas + 1, HITAM);

  char namaS[10], jamS[8], sisaS[12];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(
      namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);
  const bool altCountdown = ((millis() / 4000UL) & 1UL) != 0;
  uint16_t tw = 0;
  Disp->setTextSize(1);

  if (rw >= 52) {
    char ringkas[12], gabung[28];
    const char *kanan = altCountdown ? sisaS : jamS;
    snprintf(gabung, sizeof(gabung), "%s %s", namaS, kanan);
    Disp->setFont(&DejaVu_LGC_Sans_Condensed_Bold_12);
    tw = ukurLebarTeks(gabung);
    bool pakaiFont5x7 = false;
    if ((int16_t)tw > rw) {
      Disp->setFont(&SansSerif_bold_10);
      tw = ukurLebarTeks(gabung);
    }
    if ((int16_t)tw > rw) {
      setFontDefault5x7();
      tw = ukurLebarTeks(gabung);
      pakaiFont5x7 = true;
      if ((int16_t)tw > rw && altCountdown) {
        kanan = sisaMuatDenganNama(rw, namaS, sisaDet, sisaS, ringkas, sizeof(ringkas));
        snprintf(gabung, sizeof(gabung), "%s %s", namaS, kanan);
        tw = ukurLebarTeks(gabung);
      }
    }
    const int16_t tx = rx + (int16_t)max(0, ((int)rw - (int)tw) / 2);
    const int16_t yAtas = (H >= 48) ? (int16_t)(H / 2 - 4) : (pakaiFont5x7 ? 11 : 12);
    jwsCetakTeks(tx, yAtas,
        altCountdown ? resolveWarnaElemen(WARNA_LABEL, CIAN) : resolveWarnaElemen(WARNA_LABEL, HIJAU),
        namaS);
    Disp->print(' ');
    Disp->setTextColor(
        altCountdown ? ((sisaDet < 900L) ? resolveWarnaElemen(WARNA_JAM, MERAH)
                                         : resolveWarnaElemen(WARNA_SOROT, KUNING))
                     : resolveWarnaElemen(WARNA_JADWAL, PUTIH));
    Disp->print(kanan);
  } else {
    // Panel 128px dengan ikon 32x32 + jam 28px -> sisi kanan rw=36px muat nama sholat penuh 4-6 huruf
    setFontDefault5x7();
    const char *lbl = labelJadwalUntukLebar(nextIdx, rw);
    cetakTeksTengah(
        rx, 7, rw, lbl,
        altCountdown ? resolveWarnaElemen(WARNA_LABEL, CIAN) : resolveWarnaElemen(WARNA_LABEL, HIJAU));

    char ringkas[12];
    const char *baris2 = altCountdown
        ? pilihCountdownRingkas(rw, sisaDet, sisaS, ringkas, sizeof(ringkas))
        : jamS;
    cetakTeksTengah(
        rx, 14, rw, baris2,
        altCountdown ? ((sisaDet < 900L) ? resolveWarnaElemen(WARNA_JAM, MERAH)
                                         : resolveWarnaElemen(WARNA_SOROT, KUNING))
                     : resolveWarnaElemen(WARNA_JADWAL, PUTIH));
  }
  gambarGarisProgres(rx, yBatas, rw, sisaDet);
}

// Mode 8: Jam merah 7-segmen + Kalender Hari/Pasaran/Masehi/Jum'at/Hijriah + Progres Bar
static void gambarModeKalenderHijriahJawa(uint16_t W, uint16_t H) {
  const int16_t margin = 0; // Mode 8 selalu layar penuh tanpa kaligrafi sisi
  const bool denganDetik = (W >= 192 && H >= 30 && H < 48);
  const int16_t rx = margin + lebarMaskJamBesar(W, H, denganDetik);
  const int16_t rw = (int16_t)W - margin - rx;
  const uint16_t yDiv = (H >= 48) ? (H - 17) : 16;
  Disp->fillRect(rx, 0, rw, yDiv + 1, HITAM);

  setFontDefault5x7();
  char baris1[28];
  const uint8_t faseTgl = (uint8_t)((millis() / 3500UL) % 3UL);
  uint16_t clrBaris1;
  if (faseTgl == 1) {
    snprintf(baris1, sizeof(baris1), "%02d-%02d-%04d", now.Day(), now.Month(), now.Year());
    clrBaris1 = resolveWarnaElemen(WARNA_TANGGAL, CIAN);
  } else if (faseTgl == 2) {
    uint8_t sisaJ = 0, pJ = 0;
    hitungJumatBerikutnya(sisaJ, pJ);
    snprintf(baris1, sizeof(baris1), "JUM'AT %s", namaHariPasaran[pJ]);
    clrBaris1 = resolveWarnaElemen(WARNA_TANGGAL, PINK, 24U);
  } else {
    uint8_t hIdx = (now.DayOfWeek() <= 6) ? now.DayOfWeek() : 0;
    uint8_t pIdx = (tanggalJawa.pasaran <= 4) ? tanggalJawa.pasaran : 0;
    snprintf(baris1, sizeof(baris1), "%s %s", weekDay[hIdx], namaHariPasaran[pIdx]);
    clrBaris1 = resolveWarnaElemen(WARNA_TANGGAL, KUNING);
  }
  if (denganDetik && faseTgl == 1) {
    Disp->setFont(&DejaVu_LGC_Sans_Condensed_Bold_12);
    cetakTeksTengahAtauMarquee(rx, 13, rw, baris1, clrBaris1, 65);
    setFontDefault5x7();
  } else {
    cetakTeksTengahAtauMarquee(rx, (H >= 48) ? (int16_t)(yDiv / 2 - 2) : 7, rw, baris1, clrBaris1, 65);
    cetakTeksTengahAtauMarquee(
        rx, (H >= 48) ? (int16_t)(yDiv - 3) : 14, rw, HIJRIAH_STR,
        resolveWarnaElemen(WARNA_TANGGAL, HIJAU, 48U), 65);
  }

  char d1[10], d2[8], d3[12];
  int32_t sisaDet = 0;
  cariJadwalBerikutnya(d1, sizeof(d1), d2, sizeof(d2), d3, sizeof(d3), &sisaDet);
  gambarGarisProgres(rx, yDiv, rw, sisaDet);
}

void segarkanCacheTampilan() {
  for (int i = 0; i < 7; i++) {
    gCachePesan[i].valid = false;
  }
  gDaftarCache.valid = false;
}

static SlotTampilanCache *ambilCacheSlot(int address, int style_addr) {
  for (int i = 0; i < 7; i++) {
    if ((int)kAddrCachePesan[i] != address) continue;
    SlotTampilanCache &slot = gCachePesan[i];
    if (!slot.valid) {
      const int maxLen =
          (address == 100 || address == 250 || address == 400 || address == 1520) ? 139 : 69;
      for (int c = 0; c < maxLen; c++) {
        uint8_t b = EEPROM.read(address + c);
        if (b == '\0' || b == 0xFF) {
          slot.teks[c] = '\0';
          break;
        }
        slot.teks[c] = (char)b;
      }
      slot.teks[maxLen] = '\0';
      EEPROM.get(style_addr, slot.style);
      if (slot.style.color == 0xFFFF && slot.style.font == 0xFF) {
        slot.style.color = KUNING;
        slot.style.font = 3;
        slot.style.effect = 0;
        slot.style.speed = 50;
        slot.style.size = 1;
        slot.style.flags = 0;
      }
      if (slot.style.size < 1 || slot.style.size > 4) slot.style.size = 1;
      pilihFontPesan(slot.style.font, slot.style.size);
      slot.textWidth = ukurLebarTeks(slot.teks);
      slot.valid = true;
    }
    return &slot;
  }
  return nullptr;
}


boolean dwDo(int DrawAdd) {
  if (RunSel == DrawAdd) {
    return true;
  } else {
    return false;
  }
}

void dwDone(int DrawAdd) {
  RunFinish = DrawAdd;
  RunSel = 0;
}

void jadwalSholat() {
  static uint8_t x, y, jadwal;
  static uint32_t mJ;
  uint32_t mL = millis();

  if ((mL - mJ) > 50) {
    if (x == 0 && y < 20) { mJ = mL; y++; }
    if (x == 1 && y > 0) { mJ = mL; y--; }
  }
  if ((mL - mJ) > 2000 && y == 20) x = 1;
  if (y == 0 && x == 1) { jadwal = (uint8_t)((jadwal + 1) % 8); x = 0; }

  const uint16_t lx = (jadwal == 0) ? 35 : (jadwal == 3 ? 37 : 33);

  setFontDefault5x7();
  jwsCetakTeks((int16_t)lx, (int16_t)y - 13, resolveWarnaElemen(WARNA_LABEL, HIJAU), namaPenuhUntukIdx(jadwal));
  jwsCetakTeks(33, (int16_t)y - 5, resolveWarnaElemen(WARNA_JADWAL, KUNING), teksJamUntukIdx(jadwal));
}

// Tata letak adaptif Mode 10 (jam penuh 16px*skala) & Mode 11 (jam tumpuk detik) untuk P10/P5/P4/P2 (1x1..6x6)
struct StripAdaptifInfo {
  bool aktif;
  bool jamTumpuk;
  bool bottomFull;
  uint8_t scale;
  int16_t rx;
  int16_t topH;
  int16_t yClk;
};

__attribute__((noinline)) static StripAdaptifInfo hitungStripAdaptif(
    uint16_t W, uint16_t H, uint8_t modeEfektif, bool modeRunningPenuh) {
  StripAdaptifInfo sa{false, false, false, 1, 31, (int16_t)H, 0};
  const bool modeKhas = (modeEfektif == 10 || modeEfektif == 11);
  const bool stripH16 = (H <= 20 && W >= 64 && !modeRunningPenuh);
  if ((!modeKhas && !stripH16) || W < 64 || modeRunningPenuh) return sa;

  sa.aktif = true;
  sa.jamTumpuk = (modeEfektif == 11) ||
                 (stripH16 && modeEfektif != 10 &&
                  (modeEfektif == 2 || modeEfektif == 4 || modeEfektif == 8));
  int16_t baseW = 29;
  if (!sa.jamTumpuk) {
    char jamBuf[6];
    snprintf(jamBuf, sizeof(jamBuf), "%02u:%02u", now.Hour() % 100, now.Minute() % 100);
    baseW = lebarTeksJam16(jamBuf, true);
  }
  const int16_t needRight = (W < 96) ? 31 : 48;
  const int16_t availH =
      (H >= 48 && W < 180) ? (int16_t)(H - 18) : ((H >= 80) ? (int16_t)(H - 22) : (int16_t)H);
  for (uint8_t sc = 4; sc >= 1; --sc) {
    if (16 * (int16_t)sc <= availH && baseW * (int16_t)sc + 3 + needRight <= (int16_t)W) {
      sa.scale = sc;
      break;
    }
    if (sc == 1) break;
  }
  sa.bottomFull = (H >= 28) && (W < 96 || (H >= 48 && W < 180) || H >= 80);
  sa.topH = sa.bottomFull
                ? (int16_t)(H - ((H >= 80) ? 20 : ((H >= 48) ? 18 : 14)))
                : (int16_t)H;
  sa.yClk = max((int16_t)0, (int16_t)((sa.topH - 16 * (int16_t)sa.scale) / 2));
  sa.rx = baseW * (int16_t)sa.scale + 3;
  return sa;
}

__attribute__((noinline)) static int16_t gambarAtasStripAdaptif(
    const StripAdaptifInfo &sa, uint16_t W, uint16_t H, uint8_t modeEfektif) {
  const int16_t rw = max((int16_t)12, (int16_t)((int16_t)W - sa.rx));
  if (modeEfektif == 8 && !sa.bottomFull) {
    Disp->fillRect(sa.rx, 0, rw, (H <= 20) ? 8 : (int16_t)(sa.topH / 2), HITAM);
    char tgl[12];
    snprintf(tgl, sizeof(tgl), "%02d-%02d-%04d", now.Day(), now.Month(), now.Year());
    setFontDefault5x7();
    cetakTeksTengahAtauMarquee(sa.rx, 7, rw, tgl, resolveWarnaElemen(WARNA_TANGGAL, CIAN), 65);
    return (H <= 20) ? 8 : (int16_t)(sa.topH / 2);
  }

  char namaS[10], jamS[8], sisaS[12], barisAtas[20];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);
  const uint16_t clrAtas = (sisaDet < 900L)
                               ? resolveWarnaElemen(WARNA_SOROT, KUNING)
                               : resolveWarnaElemen(WARNA_LABEL, HIJAU);

  if (sa.bottomFull) {
    Disp->fillRect(0, 0, W, sa.topH + 2, HITAM);
    const bool besar64 = (H >= 60 && rw >= 54);
    if (besar64) Disp->setFont(&SansSerif_bold_10);
    else setFontDefault5x7();
    Disp->setTextSize(1);
    const int16_t yL = (H >= 48) ? max((int16_t)11, (int16_t)(sa.topH / 2 - 4)) : 8;
    const int16_t yJ = (H >= 48) ? max((int16_t)23, (int16_t)(sa.topH / 2 + 10)) : 16;
    cetakTeksTengahAtauMarquee(sa.rx, yL, rw, labelJadwalUntukLebar(nextIdx, rw), clrAtas, 65);
    cetakTeksTengah(sa.rx, yJ, rw, jamS, resolveWarnaElemen(WARNA_JADWAL, PUTIH));
    Disp->drawFastHLine(0, sa.topH + 1, W, resolveWarnaElemen(WARNA_TANGGAL, BIRU));
    return sa.topH + 2;
  }

  const int16_t midY = (H <= 20) ? 8 : (int16_t)(sa.topH / 2);
  Disp->fillRect(sa.rx, 0, rw, midY, HITAM);
  snprintf(barisAtas, sizeof(barisAtas), "%s %s", labelJadwalUntukLebar(nextIdx, (rw < 65) ? 28 : rw), jamS);
  const bool fnt10 = (H >= 48 && rw >= 80);
  if (fnt10) Disp->setFont(&SansSerif_bold_10);
  else setFontDefault5x7();
  Disp->setTextSize(1);
  if (fnt10 && (int16_t)ukurLebarTeks(barisAtas) > rw) setFontDefault5x7();
  const int16_t yTop = (H <= 20) ? 7 : max((int16_t)9, (int16_t)(midY / 2 + 3));
  cetakTeksTengahAtauMarquee(sa.rx, yTop, rw, barisAtas, clrAtas, 65);
  return midY;
}

__attribute__((noinline)) static void gambarJamStripAdaptif(
    const StripAdaptifInfo &sa, uint16_t H) {
  Disp->fillRect(0, 0, sa.rx - 1, sa.bottomFull ? sa.topH : (int16_t)H, HITAM);
  const uint16_t clrJam = resolveWarnaElemen(WARNA_JAM, MERAH);
  const uint16_t clrTitikNyala =
      (gTemaWarna.el[WARNA_SOROT].mode != 0) ? resolveWarnaElemen(WARNA_SOROT, clrJam, 64U) : clrJam;
  const uint16_t warnaTitik = (now.Second() % 2 == 0) ? HITAM : clrTitikNyala;
  if (sa.jamTumpuk) {
    gambarJamTumpuk16(1, now.Hour(), now.Minute(), now.Second(), clrJam, warnaTitik, sa.scale, sa.yClk);
  } else {
    char jamBuf[6];
    snprintf(jamBuf, sizeof(jamBuf), "%02u:%02u", now.Hour() % 100, now.Minute() % 100);
    gambarTeksJam16(1, sa.yClk, jamBuf, clrJam, warnaTitik, true, sa.scale);
  }
}

void informasi(int address, int style_addr, int DrawAdd) {
  if (!dwDo(DrawAdd)) return;
  
  static uint32_t x;
  if (reset_x != 0) { x = 0; reset_x = 0; }

  SlotTampilanCache *cached = ambilCacheSlot(address, style_addr);
  if (!cached) {
    if (DrawAdd < 105) dwDone(DrawAdd);
    return;
  }
  const char *teksPtr = cached->teks;
  MessageStyle style = cached->style;
  uint16_t w = cached->textWidth;
  if (style.size < 1 || style.size > 4) style.size = 1;

  const uint16_t W = Disp->width();
  const uint16_t H = Disp->height();
  Disp->setTextWrap(false);
  // Mode Malam Otomatis mengalihkan tampilan ke Mode 4 pada jam terjadwal tanpa menimpa gDisplayMode
  static const uint8_t kSiklusAuto[11] = {0, 1, 2, 3, 4, 6, 7, 8, 9, 10, 11};
  const uint32_t jedaAutoMs = ((gAutoModeSec >= 3UL) ? gAutoModeSec : 15UL) * 1000UL;
  const uint8_t modeDasar = (gDisplayMode == 5)
      ? kSiklusAuto[(millis() / jedaAutoMs) % 11]
      : gDisplayMode;
  const uint8_t modeEfektif = isNightModeActiveNow() ? 4 : modeDasar;
  static uint8_t lastModeEfektif = 255;
  if (lastModeEfektif != modeEfektif) {
    lastModeEfektif = modeEfektif;
    x = 0;
  }
  const bool modeRunningPenuh = (modeEfektif == 7);
  if (teksPtr[0] == '\0' && modeRunningPenuh) {
    if (DrawAdd != 1 && gDisplayMode != 5 && DrawAdd < 105) {
      dwDone(DrawAdd);
      x = 0;
      return;
    }
    teksPtr = "MASJID AL-JANNAH";
  }
  const bool teksKosong = (teksPtr[0] == '\0');
  if (teksKosong) {
    if (DrawAdd < 105) dwDone(DrawAdd);
    x = 0;
  }

  // Ikon 32x32 Allah & Muhammad hanya tampil pada Mode 0, 1, 3 (H >= 24) dan sembunyi saat adzan/iqomah/alarm audio
  static uint32_t lastAnim;
  const StripAdaptifInfo sa = hitungStripAdaptif(W, H, modeEfektif, modeRunningPenuh);
  const bool mode8Detik = (modeEfektif == 8 && W >= 192 && H >= 30 && H < 48);
  const uint8_t gayaEfektif =
      (modeEfektif == 1) ? SISI_BINGKAI_EMAS
                         : (modeEfektif == 3 ? SISI_KUFI_BIRU : SISI_ORGANIK_HIJAU);
  const bool tampilSisi = modeMemakaiKaligrafi(modeEfektif);
  const int16_t margin = (tampilSisi && W >= 120) ? 32 : 0;
  int16_t areaLeft = margin;
  int16_t areaRight = (int16_t)W - margin;
  const int16_t cwTengah = (int16_t)(areaRight - areaLeft);
  if (sa.aktif) {
    areaLeft = sa.bottomFull ? 0 : sa.rx;
    areaRight = (int16_t)W;
  } else if ((modeEfektif == 6 || modeEfektif == 8) && W >= 120 && cwTengah >= 100) {
    areaLeft = margin + lebarMaskJamBesar(W, H, mode8Detik);
  } else if (modeRunningPenuh && (style.flags & 4) && cwTengah >= 16) {
    areaLeft += 2;
    areaRight -= 2;
  }
  const int16_t areaW = max((int16_t)16, (int16_t)(areaRight - areaLeft));

  // Rasio 1:1 proporsional; Mode 6/8 H=32 & strip adaptif memakai font bersih proporsional tinggi zona
  const uint8_t effFont = sa.aktif
      ? ((H <= 20) ? 3 : ((H >= 48 && W >= 120 && style.font == 3 && style.size == 1) ? 4 : style.font))
      : ((modeEfektif == 2 && H <= 32 && W >= 120)
             ? 3
             : (((modeEfektif == 6 || modeEfektif == 8) && W >= 120 && H >= 30 && H <= 32 &&
                 style.font == 3 && style.size == 1)
                    ? 4
                    : style.font));
  int16_t bx = 0, by = -6;
  uint16_t th = 7;
  uint8_t effSz = max((uint8_t)1, min((uint8_t)4, style.size));
  const uint16_t hBatas = sa.aktif
      ? (sa.bottomFull ? (uint16_t)(H - sa.topH - 3) : (uint16_t)max(8, (int)sa.topH / 2 - 1))
      : (modeRunningPenuh ? ((style.flags & 4) ? (uint16_t)(H - 2) : H)
                          : ((H <= 32) ? ((modeEfektif == 2) ? 8 : 15) : 16));
  while (effSz > 1) {
    uint16_t thTest = 0;
    pilihFontPesan(effFont, effSz);
    ukurLebarTeks("AB", nullptr, &thTest);
    if (thTest <= hBatas) break;
    effSz--;
  }
  if (!teksKosong) {
    pilihFontPesan(effFont, effSz);
    w = ukurLebarTeks(teksPtr, &by, &th);
    if ((style.flags & 1) != 0) w += (uint16_t)strlen(teksPtr) * 2U;
  }

  int16_t cursorX = areaLeft;
  bool gambarTeks = !teksKosong;

  if (!teksKosong) {
    bool animSelesai = false;
    const bool modeScroll = (style.effect == 0 || (style.effect == 1 && (int16_t)w > areaW));
    if (modeScroll) { // GESER (SCROLL) / teks panjang
      int fullWidth = (int)w + areaW;
      if ((millis() - lastAnim) > style.speed) {
        if (x < (uint32_t)fullWidth) { lastAnim = millis(); ++x; }
        else animSelesai = true;
      }
      cursorX = areaRight - (int16_t)x;
    } else {
      if (x == 0) x = millis();
      const uint32_t elaps = millis() - x;
      if (style.effect == 1) { // DIAM (STATIC)
        animSelesai = (elaps > 5000);
        cursorX = areaLeft + (areaW - (int16_t)w) / 2;
      } else if (style.effect == 3) { // BOLAK-BALIK (MARQUEE PING-PONG)
        const uint16_t jedaMs = max((uint16_t)25, (uint16_t)style.speed);
        const uint32_t durasi = ((int16_t)w <= areaW)
            ? 6000UL
            : (uint32_t)(((int)w - (int)areaW + 2) * 2 + 24) * (uint32_t)jedaMs;
        animSelesai = (elaps > durasi);
        cursorX = ((int16_t)w <= areaW)
                      ? (areaLeft + (areaW - (int16_t)w) / 2)
                      : (areaLeft - hitungGeserMarquee((int16_t)w, areaW, jedaMs));
      } else { // KEDIP (BLINK)
        animSelesai = (elaps > 5000);
        if ((millis() / 500) % 2 == 0) {
          cursorX = ((int16_t)w <= areaW)
                        ? (areaLeft + (areaW - (int16_t)w) / 2)
                        : (areaLeft - hitungGeserMarquee((int16_t)w, areaW, 55));
        } else {
          gambarTeks = false;
        }
      }
    }
    if (animSelesai) { if (DrawAdd < 105) dwDone(DrawAdd); x = 0; }
  }

  int16_t clearTop = -1;
  if (sa.aktif) {
    clearTop = gambarAtasStripAdaptif(sa, W, H, modeEfektif);
  } else if (modeEfektif == 1) {
    gambarModeJamCountdown(W, H);
    clearTop = (H >= 48) ? (int16_t)(H - 13) : 18;
  } else if (modeEfektif == 2) {
    gambarModeMultiJadwal(W, H);
    clearTop = (H >= 48) ? (int16_t)(H - 11) : ((W >= 120) ? 24 : 19);
  } else if (modeEfektif == 3) {
    gambarModeMasjidKalender(W, H);
    if (H >= 48) clearTop = (int16_t)(H - 11);
    else gambarTeks = false;
  } else if (modeEfektif == 4) {
    gambarModeMinimalisMalam(W, H);
    gambarTeks = false;
  } else if (modeEfektif == 6 || modeEfektif == 8) {
    if (W < 120) {
      gambarModeMinimalisMalam(W, H);
      gambarTeks = false;
    } else {
      if (modeEfektif == 8) gambarModeKalenderHijriahJawa(W, H);
      else gambarModeJamBesarInfoTop(W, H);
      clearTop = (H >= 48) ? (int16_t)(H - 16) : 17;
    }
  } else if (modeEfektif == 9) {
    const bool altJudul9 = ((millis() / 4000UL) & 1UL) != 0;
    const char *judul9 = altJudul9
                             ? "LAPORAN KEUANGAN"
                             : ((cwTengah >= 120) ? "KAS & INFAQ MASJID" : "KAS MASJID");
    gambarDaftarBerlabel(
        W, H, margin, judul9, 1520, 1660, "Saldo : Rp 0 | Masuk : Rp 0",
        resolveWarnaElemen(WARNA_LABEL, altJudul9 ? KUNING : CIAN),
        resolveWarnaElemen(WARNA_SOROT, KUNING),
        resolveWarnaElemen(WARNA_JADWAL, HIJAU), "");
    if (H >= 48) clearTop = (int16_t)(H - 11);
    else gambarTeks = false;
  } else if (modeRunningPenuh) {
    Disp->fillScreen(HITAM);
  } else if (W < 120) {
    if (H <= 20) {
      // Panel tunggal 32x16 (1x1 P10): tampilkan HH:MM rapat di baris atas agar baris bawah tetap bebas
      Disp->fillRect(0, 0, W, 8, HITAM);
      char jamBuf[6];
      snprintf(jamBuf, sizeof(jamBuf), "%02u:%02u", now.Hour() % 100, now.Minute() % 100);
      setFontDefault5x7();
      cetakTeksTengah(0, 7, (int16_t)W, jamBuf, resolveWarnaElemen(WARNA_JAM, MERAH));
      clearTop = 8;
    } else {
      if (H < 48) {
        Animasi_tanggal();
        Disp->fillRect(0, 0, W, 16, HITAM);
      } else {
        Disp->fillRect(0, 0, W, H, HITAM);
        gambarHeaderModeKlasikLebar(W);
      }
      JamBesar();
    }
  } else {
    gambarModeKaligrafiJadwal(W, H);
    clearTop = (H >= 48) ? (int16_t)(H - 13) : 17;
  }
  if (clearTop >= 0 && clearTop < (int16_t)H) {
    Disp->fillRect(areaLeft, clearTop, areaW, (int16_t)H - clearTop, HITAM);
  }

  if (gambarTeks) {
    pilihFontPesan(effFont, effSz);
    int16_t yBase = (int16_t)(H - 3);
    if (modeRunningPenuh) {
      yBase = (th > 0) ? (int16_t)(((int)H - (int)th) / 2 - by) : (int16_t)(H / 2 + 6);
    } else if (H <= 32) {
      if (H <= 20) {
        yBase = (int16_t)(H - 1);
      } else if (sa.aktif) {
        const int16_t zTop = sa.bottomFull ? (int16_t)(sa.topH + 2) : (int16_t)(sa.topH / 2);
        const int16_t zH = (int16_t)H - zTop;
        yBase = (th > 0) ? (zTop + (int16_t)(((int)zH - (int)th) / 2 - by)) : (int16_t)(H - 3);
      } else if (modeEfektif == 2 && W >= 120) {
        yBase = 30; // Baris teks 24..30 tepat di bawah garis y=23
      } else if (W >= 120 && th > 0) {
        const int16_t yZone = (modeEfektif == 6 || modeEfektif == 8) ? 17 : ((modeEfektif == 1) ? 18 : 17);
        const int16_t hZone = (int16_t)H - yZone;
        yBase = yZone + (int16_t)(((int)hZone - (int)th) / 2 - by);
      } else {
        yBase = 28;
      }
    }
    cetakTeksGaya(cursorX, yBase, teksPtr, style, style.color);
    if (effSz != 1) Disp->setTextSize(1);
  }
  if (sa.aktif) {
    gambarJamStripAdaptif(sa, H);
  } else if (modeEfektif == 0 && W < 120 && H > 20) {
    jadwalSholat();
  } else if (H <= 20) {
    // Panel 1x1 P10 (32x16) sudah menampilkan jam di atas; tidak menimpa baris bawah
  } else {
    if ((modeEfektif == 6 || modeEfektif == 8) && W >= 120) {
      gambarJamBesarPenuh(W, H, mode8Detik);
    } else if (modeRunningPenuh && (style.flags & 4) && cwTengah >= 16) {
      Disp->fillRect(margin, 0, 2, H, HITAM);
      Disp->fillRect(margin + cwTengah - 2, 0, 2, H, HITAM);
      const uint16_t clrDefaultBatas = (style.flags & 2)
          ? ambilWarnaAutoRgb(gTemaWarna.el[WARNA_TEKS].delayMs)
          : style.color;
      const uint16_t clrBatas = resolveWarnaElemen(WARNA_BMP_BINGKAI, clrDefaultBatas, 170U);
      Disp->drawRect(margin, 0, cwTengah, H, clrBatas);
      const uint16_t clrSudut =
          ((millis() / 350UL) & 1UL) ? resolveWarnaElemen(WARNA_JADWAL, PUTIH)
                                     : resolveWarnaElemen(WARNA_SOROT, KUNING);
      const int16_t lenS = min((int16_t)6, (int16_t)(cwTengah / 8));
      for (int i = 0; i < 4; ++i) {
        Disp->drawFastHLine((i & 1) ? (margin + cwTengah - lenS) : margin,
                            (i & 2) ? ((int16_t)H - 1) : 0, lenS, clrSudut);
      }
    }
    // Tampilkan ikon 32x32 Allah & Muhammad hanya pada Mode 0, 1, 3 (W >= 120) saat tidak alarm/adzan
    if (tampilSisi) {
      gambarKaligrafiSisi(W, H, gayaEfektif, MASK_KEDUA);
    }
  }
}

// Helper bersama untuk tata letak Strip 3 (Adzan) & Strip 4 (Menuju Iqomah) tanpa kaligrafi sisi
static void gambarLayarEventMuadzin(
    const char *angkaAtas, const char *labelBawah, uint8_t gayaSisi, bool tampilBawah,
    uint16_t warnaTitik = MERAH) {
  (void)gayaSisi;
  const uint16_t W = Disp->width();
  const uint16_t H = Disp->height();
  Disp->fillScreen(HITAM);
  const int16_t ix = (W >= 96) ? 2 : 0;
  const int16_t iy = (H > 32) ? (int16_t)((H - 32) / 2) : 0;

  const int16_t cxStart = (W >= 96) ? (ix + 34) : (ix + 33);
  const int16_t cw = (int16_t)max(24, (int)W - cxStart);

  const uint16_t clrEventJam = resolveWarnaElemen(WARNA_JAM, MERAH);
  const uint16_t clrEventTitik = resolveWarnaElemen(WARNA_SOROT, warnaTitik, 64U);
  if (cw >= 38 && H >= 24) {
    const int16_t twJam = lebarTeksJam16(angkaAtas, false);
    const int16_t kx = cxStart + (int16_t)max(0, ((int)cw - (int)twJam) / 2);
    const int16_t ky = (H >= 32) ? 1 : 0;
    gambarTeksJam16(kx, ky, angkaAtas, clrEventJam, clrEventTitik, false);
  } else {
    setFontDefault5x7();
    const uint16_t tw = ukurLebarTeks(angkaAtas);
    Disp->setCursor(cxStart + (int16_t)max(0, ((int)cw - (int)tw) / 2), (H >= 32) ? 16 : 12);
    for (const char *p = angkaAtas; *p != '\0'; ++p) {
      Disp->setTextColor((*p == ':') ? clrEventTitik : clrEventJam);
      Disp->print(*p);
    }
  }

  if (tampilBawah) {
    setFontDefault5x7();
    cetakTeksTengahAtauMarquee(
        cxStart, H - 3, cw, labelBawah, resolveWarnaElemen(WARNA_TANGGAL, PUTIH), 65);
  }
  // Masker ikon kiri digambar belakangan agar teks geser panjang terpotong rapi di cxStart
  Disp->fillRect(0, 0, cxStart - 1, H, HITAM);
  gambarIkonMuadzin(ix, iy);
}

void blinkBlock(int DrawAdd) {
  if (!dwDo(DrawAdd))
    return;

  static uint32_t lsRn, animMs;
  static uint16_t ct, ct_l;
  static int16_t scrollPos;
  uint32_t Tmr = millis();

  ct_l = (jumat ? Prm.JM : Prm.SO) * 60;
  if ((Tmr - lsRn) > 1000) {
    lsRn = Tmr;
    ct++;
  }

  // Strip 5: Teks besar warna cian full-lebar layar (bawaan "LURUS DAN RAPATKAN SHAF")
  const uint16_t W = Disp->width();
  const uint16_t H = Disp->height();
  Disp->fillScreen(HITAM);
  SlotTampilanCache *slotSholat = ambilCacheSlot(630, 700);
  const char *teksShaf = (slotSholat && slotSholat->teks[0] != '\0')
                             ? slotSholat->teks
                             : "LURUS DAN RAPATKAN SHAF";
  MessageStyle gayaSholat = {};
  if (slotSholat) {
    gayaSholat = slotSholat->style;
  } else {
    gayaSholat.color = CIAN;
    gayaSholat.size = 2;
  }
  const uint16_t warna = (slotSholat && slotSholat->style.color != KUNING)
                             ? slotSholat->style.color
                             : CIAN;
  setFontDefault5x7();
  Disp->setTextSize(2);
  const uint16_t tw = ukurLebarTeks(teksShaf);
  const int16_t yPos = (int16_t)(H / 2 + 6);
  int16_t cursorShaf = 0;
  if ((int16_t)tw <= (int16_t)W) {
    cursorShaf = ((int16_t)W - (int16_t)tw) / 2;
  } else {
    if ((Tmr - animMs) > 35UL) {
      animMs = Tmr;
      scrollPos++;
      if (scrollPos > (int16_t)(tw + W)) scrollPos = 0;
    }
    cursorShaf = (int16_t)W - scrollPos;
  }
  cetakTeksGaya(cursorShaf, yPos, teksShaf, gayaSholat, warna);
  Disp->setTextSize(1);

  if (ct > ct_l) {
    dwDone(DrawAdd);
    azzan = false;
    jumat = false;
    ct = 0;
    scrollPos = 0;
  }
}

static int8_t sholatKeIndeksAudio(int8_t sholatNow);
static int8_t gPendingIqomahPIdx = -1;
static uint32_t gPendingIqomahStartMs = 0;
static uint32_t gPendingIqomahDelayMs = 0;

void drawAzzan(int DrawAdd) {
  if (!dwDo(DrawAdd))
    return;
  const uint8_t adzanMenit = (PrmAudio.adzan_dur >= 1 && PrmAudio.adzan_dur <= 15) ? PrmAudio.adzan_dur : 3;
  const uint16_t ct_limit = (uint16_t)adzanMenit * 60U;
  const uint8_t beepDetik = (PrmAudio.adzan_beep >= 5 && PrmAudio.adzan_beep <= 180) ? PrmAudio.adzan_beep : 20;
  static uint16_t ct;
  static uint32_t lsRn;
  uint32_t Tmr = millis();

  if ((Tmr - lsRn) > 1000 && ct <= ct_limit) {
    lsRn = Tmr;
    ct++;
  }
  if (ACTIVE_PIN.BUZZ != -1) {
    const bool nyala = (PrmAudioExt.a_beep != 0) && ((ct % 2) == 0) && (ct <= beepDetik);
    digitalWrite(ACTIVE_PIN.BUZZ, nyala ? ACTIVE_PIN.BUZZ_ON : ACTIVE_PIN.BUZZ_OFF);
  }

  char jamBuf[8], labelBuf[20];
  snprintf(jamBuf, sizeof(jamBuf), "%02u:%02u", now.Hour() % 100, now.Minute() % 100);
  snprintf(labelBuf, sizeof(labelBuf), "ADZAN %s", jumat ? "JUM'AT" : namaPenuhUntukIdx((uint8_t)SholatNow));
  gambarLayarEventMuadzin(jamBuf, labelBuf, SISI_KUFI_BIRU, (ct % 2) == 0);

  if ((Tmr - lsRn) > 500 && ct > ct_limit) {
    dwDone(DrawAdd);
    ct = 0;
    if (ACTIVE_PIN.BUZZ != -1) digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
  }
}

static void putarAudioIqomah(int8_t pIdx) {
  if (pIdx >= 0 && pIdx < 5 && PrmAudio.prayers[pIdx].i_en == 1 && PrmAudio.prayers[pIdx].i_trk > 0) {
    audioMulaiTrack(packAudioSlot(PrmAudioFld.prayers_fld[pIdx][3], PrmAudio.prayers[pIdx].i_trk),
                    AUDIO_IQOMAH, 5UL * 60000UL, PrmAudio.prayers[pIdx].a_vol);
  }
}

void drawIqomah1(int DrawAdd) // Hitung mundur iqomah (menit)
{
  static uint32_t lsRn;
  static int ct;
  if (!dwDo(DrawAdd)) {
    if (ct > 0) {
      ct = 0;
      if (ACTIVE_PIN.BUZZ != -1) digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
    }
    return;
  }

  uint32_t Tmr = millis();
  const int cn_l = (Iqomah[SholatNow] * 60);

  if ((Tmr - lsRn) > 1000 && ct <= cn_l) {
    lsRn = Tmr;
    if (ct > (cn_l - 2) && ACTIVE_PIN.BUZZ != -1 && PrmAudioExt.i_beep != 0) {
      digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON);
    }
    ct++;
  }

  int sisa = max(0, cn_l - ct);
  char cdBuf[8];
  snprintf(cdBuf, sizeof(cdBuf), "%02d:%02d", sisa / 60, sisa % 60);
  gambarLayarEventMuadzin(cdBuf, "MENUJU IQOMAH", SISI_ORGANIK_HIJAU, true, CIAN);

  if (ct > cn_l) {
    const int8_t pIdx = sholatKeIndeksAudio(SholatNow);
    gPendingIqomahPIdx = -1; // Sudah ditangani tampilan aktif agar tidak putar ganda
    putarAudioIqomah(pIdx);
    dwDone(DrawAdd);
    ct = 0;
    if (ACTIVE_PIN.BUZZ != -1) digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
  }
}

void drawImsak(int DrawAdd) {
  if (!dwDo(DrawAdd)) return;
  static uint16_t ct = 0;
  static uint32_t lsRn = 0;
  uint32_t tmr = millis();
  if ((tmr - lsRn) > 1000UL) {
    lsRn = tmr;
    ct++;
  }
  char jamBuf[8];
  snprintf(jamBuf, sizeof(jamBuf), "%02u:%02u", now.Hour() % 100, now.Minute() % 100);
  gambarLayarEventMuadzin(jamBuf, "WAKTU IMSAK", SISI_ORGANIK_HIJAU, (ct % 2) == 0, KUNING);
  const uint16_t durDisp = (PrmAudioExt.imsak_disp_sec >= 15 && PrmAudioExt.imsak_disp_sec <= 240)
                               ? PrmAudioExt.imsak_disp_sec
                               : 60U;
  if (ct >= durDisp) {
    ct = 0;
    dwDone(DrawAdd);
  }
}

void JamBesar() {
  gambarJamMerah(1, now.Hour(), now.Minute(), true);
}

void Animasi_tanggal() {
  static uint32_t x;
  static uint32_t y;
  static uint8_t j;
  static uint32_t mT;
  char out[28];
  uint8_t blnH = (tanggalHijriah.bulan >= 1 && tanggalHijriah.bulan <= 12)
                     ? tanggalHijriah.bulan
                     : 1;
  if ((millis() - mT) > 30) {
    if (x == 0 and y < 8) {
      mT = millis();
      y++;
    }
  }
  if ((millis() - mT) > 3000 and y == 8) x = 1;
  if (x == 1 and y >= 8) {
    mT = millis();
    y++;
  }
  if ((millis() - mT) < 5000 and x == 1 and y == 32) {
    j++;
    y = 0;
  }
  if (y == 0 and x == 1) x = 0;
  if (j >= 4) j = 0;
  setFontDefault5x7();

  int16_t cx = 0;
  uint16_t clrDef = CIAN;
  uint8_t rgbOff = 0;
  if (j == 0) {
    snprintf(out, sizeof(out), "%s.%s",
             weekDay[(now.DayOfWeek() <= 6) ? now.DayOfWeek() : 0],
             namaHariPasaran[(tanggalJawa.pasaran <= 4) ? tanggalJawa.pasaran : 0]);
  } else if (j == 1) {
    snprintf(out, sizeof(out), "%d-%d-%d", now.Day(), now.Month(), now.Year());
    cx = 3; clrDef = PINK; rgbOff = 24U;
  } else if (j == 2) {
    snprintf(out, sizeof(out), "%02d %s", tanggalHijriah.tanggal, namaBulanHijriah[blnH - 1]);
    clrDef = HIJAU; rgbOff = 48U;
  } else {
    snprintf(out, sizeof(out), "%04dH", tanggalHijriah.tahun);
    cx = 16; clrDef = BIRU; rgbOff = 72U;
  }
  jwsCetakTeks(cx, 30 - y, resolveWarnaElemen(WARNA_TANGGAL, clrDef, rgbOff), out);
}

static int8_t sholatKeIndeksAudio(int8_t sholatNow) {
  static const int8_t kMap[8] = {-1, 0, -1, -1, 1, 2, 3, 4};
  return (sholatNow >= 0 && sholatNow < 8) ? kMap[sholatNow] : -1;
}

static uint8_t gAudioMode = AUDIO_IDLE;
static uint16_t gAudioSlot = 0;
static uint8_t gAudioPlayTrk = 0;
static uint16_t gPendingSlot = 0;
static uint8_t gPendingMode = AUDIO_IDLE;
static bool gPendingLoop = false;
static bool gManualLoop = false;
static bool gDfHwLoopActive = false;
static uint8_t gPendingHwLoopOp = 0; // 0=tidak ada, 1=disableLoop, 2=enableLoop
static bool gAudioPaused = false;
static uint8_t gLastSentDfVol = 255;
static uint8_t gTargetSessionVol = 20;
static uint8_t gSoftStep = 0;
static uint32_t gSoftStepMs = 0;
static bool gRelayOn = false;
static bool gRelayManual = false;
static uint32_t gWarmupStartMs = 0;
static uint32_t gWarmupDelayMs = 0;
static uint32_t gLastDfCmdMs = 0;
static uint32_t gClearHwLoopAtMs = 0;
static uint32_t gAudioStartMs = 0;
static uint32_t gAudioDurLimitMs = 0; // 0 = putar penuh sampai MP3 selesai sendiri
static uint32_t gPendingDurLimitMs = 0;
static uint8_t gJfManualStopDay = 255;
static uint32_t gLastPraDayKey = 0xFFFFFFFFUL;
static uint32_t gLastAlarmDayKey[MAX_CUSTOM_ALARMS];
static uint32_t gLastAzzanDayKey = 0xFFFFFFFFUL;
static HardwareSerial *gDfUart = nullptr;
static uint8_t gDfBootInitStep = 0; // 0=tunggu 1.9 dtk (EQ), 1=tunggu 2.15 dtk (vol), 2=selesai

static void dfFlushUart() {
  if (gDfUart) gDfUart->flush();
  gLastDfCmdMs = millis();
}

void audioSetUart(HardwareSerial *uart) {
  gDfUart = uart;
  gDfBootInitStep = (uart != nullptr) ? 0 : 2;
}

static void kirimDfVolRaw(uint8_t v) {
  myDFPlayer.volume(v);
  dfFlushUart();
}

void audioSetVolume(uint8_t vol) {
  const uint8_t v = (uint8_t)constrain((int)vol, 0, 30);
  gLastSentDfVol = v;
  gTargetSessionVol = v;
  gSoftStep = 0;
  kirimDfVolRaw(v);
}

void audioSetEq(uint8_t eq) {
  PrmAudio.eq = (eq <= 5) ? eq : 0;
  myDFPlayer.EQ(PrmAudio.eq);
  dfFlushUart();
}

bool isAudioPaused() { return gAudioPaused; }
bool isAudioLooping() { return gManualLoop; }

static uint8_t hitungVolumeSesi(uint8_t volMod, uint8_t modeSumber) {
  uint8_t v = (volMod >= 1 && volMod <= 30) ? volMod : (uint8_t)min<int>(PrmAudio.vol, 30);
  if (PrmAudio.night_vol >= 1 && PrmAudio.night_vol <= 30 && isNightModeActiveNow()) {
    const bool bebasAdzan = (modeSumber == AUDIO_ADZAN) && ((PrmAudioExt.audio_flags & 2) != 0);
    if (!bebasAdzan) {
      v = ((PrmAudioExt.audio_flags & 4) != 0) ? PrmAudio.night_vol
                                               : (uint8_t)min<uint8_t>(v, PrmAudio.night_vol);
    }
  }
  return v;
}

void audioControlLive(uint8_t cmd, uint8_t param) {
  if (cmd == 5) {
    kirimDfVolRaw((param != 0) ? 0 : gTargetSessionVol);
    return;
  }
  if (cmd == 0) { myDFPlayer.start(); gAudioPaused = false; }
  else if (cmd == 1) { myDFPlayer.pause(); gAudioPaused = true; }
  else if (cmd == 2) { myDFPlayer.next(); gAudioPaused = false; }
  else if (cmd == 3) { myDFPlayer.previous(); gAudioPaused = false; }
  else if (cmd == 4) {
    gManualLoop = (param != 0);
    gDfHwLoopActive = gManualLoop;
    gPendingHwLoopOp = 0;
    if (gManualLoop) myDFPlayer.enableLoop();
    else myDFPlayer.disableLoop();
  }
  dfFlushUart();
}

static void setRelayOutput(bool on) {
  gRelayOn = (ACTIVE_PIN.RELAY != -1) ? on : false;
  if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, on ? HIGH : LOW);
}

void resetJumatManualStop() {
  gJfManualStopDay = 255;
}

void resetAudioSchedulerTriggers() {
  gLastPraDayKey = 0xFFFFFFFFUL;
  for (uint8_t i = 0; i < MAX_CUSTOM_ALARMS; i++) gLastAlarmDayKey[i] = 0xFFFFFFFFUL;
  gLastAzzanDayKey = 0xFFFFFFFFUL;
  gJfManualStopDay = 255;
  gPendingIqomahPIdx = -1;
}

static void kirimPlayDfPlayer(uint16_t slot, uint8_t modeSumber, bool loopOne) {
  const uint8_t fld = (uint8_t)(slot >> 8);
  const uint8_t trk = (uint8_t)(slot & 0xFF);
  picuKedipLedDfPlayer();
  const bool akanLoop =
      loopOne || (modeSumber == AUDIO_QORI_JUMAT && ACTIVE_PIN.RXD2 == -1 &&
                  PrmAudioExt.jf_loop == 1 && PrmAudioExt.jf_trk_end <= PrmAudioExt.jf_trk);
  gPendingHwLoopOp = 0;
  if (fld > 0) {
    if (akanLoop) {
      gDfHwLoopActive = true;
      gPendingHwLoopOp = 2;
      gClearHwLoopAtMs = millis() + 220UL;
    } else if (gDfHwLoopActive) {
      gPendingHwLoopOp = 1;
      gClearHwLoopAtMs = millis() + 220UL;
    }
    myDFPlayer.playFolder(fld, trk);
  } else if (akanLoop) {
    gDfHwLoopActive = true;
    myDFPlayer.loop(trk);
  } else {
    // Jadwalkan disableLoop() non-blokir setelah play() aktif agar loop 0x08 Qori tidak terbawa ke Adzan
    if (gDfHwLoopActive) {
      gPendingHwLoopOp = 1;
      gClearHwLoopAtMs = millis() + 220UL;
    }
    myDFPlayer.play(trk);
  }
  dfFlushUart();
  if (gSerialMonAktif) {
    Serial.printf("[DF] PLAY f=%u t=%u m=%u lp=%d\n", fld, trk, modeSumber, akanLoop ? 1 : 0);
  }
}

uint8_t getAudioStatusMode() { return gAudioMode; }
uint8_t getAudioActiveTrack() { return (uint8_t)(gAudioSlot & 0xFF); }
uint8_t getAudioActiveFolder() { return (uint8_t)(gAudioSlot >> 8); }
bool isRelayOn() {
  if (ACTIVE_PIN.RELAY != -1) return gRelayOn;
  // Pada PCB tanpa pin Relay khusus (mis. PCB A via pin BUSY DFPlayer), Relay aktif saat audio diputar
  return (gAudioMode > AUDIO_WARMUP);
}

void setRelayManual(bool on) {
  if (ACTIVE_PIN.RELAY != -1) {
    gRelayManual = on;
    setRelayOutput(on);
    return;
  }
  // Relay terhubung ke pin BUSY DFPlayer (PCB A): kendali tes memakai putar/henti DFPlayer
  if (on) {
    audioMulaiTrack(1, AUDIO_MANUAL);
  } else {
    audioHentikan(true);
  }
}

bool isJumatQoriActiveNow() {
  return gAudioMode == AUDIO_QORI_JUMAT ||
         (gAudioMode == AUDIO_WARMUP && gPendingMode == AUDIO_QORI_JUMAT);
}

static void hitungJendelaQoriJumat(uint16_t &startMin, uint16_t &endMin) {
  const float dzF = getWaktuSholatEfektif(4);
  const uint16_t dzMin = isfinite(dzF) ? jamFloatKeMenit(dzF) : 720U;
  if (PrmAudioExt.jf_mode == 2) {
    endMin = (uint16_t)PrmAudioExt.jf_stop_h * 60U + PrmAudioExt.jf_stop_m;
    // Pengaman: Qori Pra-Jum'at tidak boleh melampaui waktu Adzan Jum'at efektif
    if (endMin > dzMin) endMin = dzMin;
  } else {
    uint16_t tOff = (PrmAudio.prayers[1].t_en == 1)
                        ? ((PrmAudioExt.t_lead[1] > 0) ? PrmAudioExt.t_lead[1] : 5U)
                        : 0U;
    endMin = (dzMin > tOff) ? (dzMin - tOff) : dzMin;
  }
  uint16_t lead = (PrmAudioExt.jf_lead >= 1) ? PrmAudioExt.jf_lead : 60;
  startMin = (endMin > lead) ? (endMin - lead) : 0;
}

__attribute__((noinline)) void audioMulaiTrack(uint16_t slot, uint8_t modeSumber, uint32_t durLimitMs, uint8_t volMod, bool loopOne) {
  const uint8_t trk = (uint8_t)(slot & 0xFF);
  if (trk == 0) return;
  const uint32_t nowMs = millis();
  gAudioPlayTrk = trk;
  // Putar manual MP3 dilarang mengubah tampilan mode/menghilangkan kaligrafi panel
  gAlarmAudioAktif = (modeSumber != AUDIO_MANUAL && modeSumber != AUDIO_IDLE);
  gAlarmAudioStartMs = nowMs;
  gAudioStartMs = nowMs;
  gAudioPaused = false;
  gManualLoop = loopOne;
  gRelayManual = false;

  const uint8_t targetVol = hitungVolumeSesi(volMod, modeSumber);
  const bool doSoft = ((PrmAudioExt.audio_flags & 1) != 0) && (targetVol >= 6);
  const uint8_t initVol = doSoft ? (uint8_t)max<int>(2, targetVol / 3) : targetVol;

  uint32_t waitMs = 0;
  if (!gRelayOn && ACTIVE_PIN.RELAY != -1 && PrmAudioExt.warmup_ds > 0) {
    setRelayOutput(true);
    waitMs = (uint32_t)PrmAudioExt.warmup_ds * 100UL;
  } else if (gLastDfCmdMs != 0 && (nowMs - gLastDfCmdMs) < 160UL) {
    // Jeda non-blokir antar-perintah UART DFPlayer agar paket play tidak jatuh setelah stop/volume
    waitMs = 160UL - (nowMs - gLastDfCmdMs);
  }
  if (initVol != gLastSentDfVol) {
    audioSetVolume(initVol);
    if (waitMs < 160UL) waitMs = 160UL;
  }
  gTargetSessionVol = targetVol;
  gSoftStep = doSoft ? 1 : 0;
  gSoftStepMs = nowMs + waitMs;

  if (waitMs > 0) {
    gPendingSlot = slot;
    gPendingMode = modeSumber;
    gPendingLoop = loopOne;
    gPendingDurLimitMs = durLimitMs;
    gAudioMode = AUDIO_WARMUP;
    gWarmupStartMs = nowMs;
    gWarmupDelayMs = waitMs;
    return;
  }
  if (!gRelayOn) setRelayOutput(true);
  gPendingSlot = 0;
  gPendingDurLimitMs = 0;
  gPendingLoop = false;
  gAudioDurLimitMs = durLimitMs;
  gAudioMode = modeSumber;
  gAudioSlot = slot;
  kirimPlayDfPlayer(slot, modeSumber, loopOne);
}

__attribute__((noinline)) void audioHentikan(bool userStop) {
  gPendingHwLoopOp = 0;
  setRelayOutput(false);
  myDFPlayer.stop();
  dfFlushUart();
  if (gSerialMonAktif) Serial.printf("[DF] STOP\n");
  gPendingSlot = 0;
  gPendingDurLimitMs = 0;
  gPendingLoop = false;
  gAudioDurLimitMs = 0;
  gAudioSlot = 0;
  gAudioPlayTrk = 0;
  gAudioMode = AUDIO_IDLE;
  gAudioPaused = false;
  gManualLoop = false;
  gSoftStep = 0;
  gAlarmAudioAktif = false;
  gRelayManual = false;
  setRelayOutput(false);
  if (userStop && harie == 5) gJfManualStopDay = now.Day();
}

void updateAudioScheduler() {
  const uint32_t nowMs = millis();
  // Sinkron EQ & volume tunda setelah DFPlayer selesai mount microSD (jeda 250ms aman untuk klon TX-only)
  if (gDfBootInitStep == 0 && gAudioMode == AUDIO_IDLE && nowMs >= 1900UL) {
    audioSetEq(PrmAudio.eq);
    gDfBootInitStep = 1;
  } else if (gDfBootInitStep == 1 && gAudioMode == AUDIO_IDLE && nowMs >= 2150UL) {
    audioSetVolume(PrmAudio.vol);
    gDfBootInitStep = 2;
  }
  if (gAudioMode == AUDIO_WARMUP && gPendingSlot != 0) {
    if ((nowMs - gWarmupStartMs) >= gWarmupDelayMs) {
      gAudioMode = gPendingMode;
      gAudioSlot = gPendingSlot;
      gAudioDurLimitMs = gPendingDurLimitMs;
      const bool lp = gPendingLoop;
      gPendingSlot = 0;
      gPendingDurLimitMs = 0;
      gPendingLoop = false;
      gAudioStartMs = nowMs;
      gSoftStepMs = nowMs;
      kirimPlayDfPlayer(gAudioSlot, gAudioMode, lp);
    }
  }
  if (gPendingHwLoopOp != 0 && gAudioMode > AUDIO_WARMUP &&
      (int32_t)(nowMs - gClearHwLoopAtMs) >= 0 && (nowMs - gLastDfCmdMs) >= 180UL) {
    if (gPendingHwLoopOp == 2) myDFPlayer.enableLoop();
    else { myDFPlayer.disableLoop(); gDfHwLoopActive = false; }
    dfFlushUart();
    gPendingHwLoopOp = 0;
  }
  if (gSoftStep > 0 && gAudioMode > AUDIO_WARMUP && !gAudioPaused &&
      (nowMs - gSoftStepMs) >= 400UL && (nowMs - gLastDfCmdMs) >= 180UL) {
    gSoftStepMs = nowMs;
    const bool akhir = (gSoftStep != 1);
    const uint8_t nv = akhir ? gTargetSessionVol : (uint8_t)max<int>(2, (gTargetSessionVol * 2) / 3);
    gLastSentDfVol = nv;
    kirimDfVolRaw(nv);
    gSoftStep = akhir ? 0 : 2;
  }

  if (gAudioMode != AUDIO_IDLE && gAudioMode != AUDIO_WARMUP) {
    bool finished = false;
    if (ACTIVE_PIN.RXD2 != -1 && myDFPlayer.available()) {
      const uint8_t ev = myDFPlayer.readType();
      const uint16_t val = myDFPlayer.read();
      if (gSerialMonAktif) Serial.printf("[DF] EV=%u val=%u\n", ev, val);
      if (ev == DFPlayerPlayFinished) {
        if (gAudioMode == AUDIO_QORI_JUMAT && harie == 5 && PrmAudioExt.jf_mode != 0 &&
            PrmAudioExt.jf_loop == 1) {
          uint16_t sMin = 0, eMin = 0;
          hitungJendelaQoriJumat(sMin, eMin);
          const uint16_t curMin = (uint16_t)jame * 60U + menite;
          if (curMin >= sMin && curMin < eMin) {
            if (PrmAudioExt.jf_trk_end > PrmAudioExt.jf_trk) {
              gAudioPlayTrk++;
              if (gAudioPlayTrk > PrmAudioExt.jf_trk_end) gAudioPlayTrk = PrmAudioExt.jf_trk;
            } else {
              gAudioPlayTrk = PrmAudioExt.jf_trk;
            }
            gAudioSlot = packAudioSlot((uint8_t)(gAudioSlot >> 8), gAudioPlayTrk);
            gAudioStartMs = nowMs;
            kirimPlayDfPlayer(gAudioSlot, AUDIO_QORI_JUMAT, false);
          } else {
            finished = true;
          }
        } else {
          finished = true;
        }
      } else if (ev == DFPlayerError) {
        finished = true;
      }
    }
    if (finished || (gAudioDurLimitMs > 0 && (nowMs - gAudioStartMs) >= gAudioDurLimitMs) ||
        (gAudioDurLimitMs == 0 && (nowMs - gAudioStartMs) >= 10800000UL)) {
      audioHentikan(false);
    }
  }

  static uint32_t lastSecMs = 0;
  static uint8_t lastImsakDay = 255;
  if ((nowMs - lastSecMs) < 1000UL) return;
  lastSecMs = nowMs;

  // Cadangan audio Iqomah saat layar sedang mati (screen_off) agar MP3 Iqomah tetap jalan
  if (gPendingIqomahPIdx >= 0 && (nowMs - gPendingIqomahStartMs) >= gPendingIqomahDelayMs) {
    const int8_t iqIdx = gPendingIqomahPIdx;
    gPendingIqomahPIdx = -1;
    putarAudioIqomah(iqIdx);
  }

  const uint16_t curMin = (uint16_t)jame * 60U + menite;
  const uint32_t dayMinKey = ((uint32_t)now.Day() << 12) | curMin;
  const bool dndAktif = (PrmAudioExt.dnd_night == 1) && isNightModeActiveNow();

  // 1. Penjadwal Qori Jum'at (Mode 1: Ikuti GPS, Mode 2: Waktu Paten misal 10:50 -> 11:50)
  if (harie == 5 && PrmAudioExt.jf_mode != 0 && isfinite(getWaktuSholatEfektif(4))) {
    uint16_t jfStart = 0, jfEnd = 0;
    hitungJendelaQoriJumat(jfStart, jfEnd);
    if (curMin >= jfStart && curMin < jfEnd) {
      if (gJfManualStopDay != now.Day() && RunSel < 100 && !azzan && !isJumatQoriActiveNow() &&
          gAudioMode != AUDIO_ADZAN && gAudioMode != AUDIO_IQOMAH) {
        audioMulaiTrack(packAudioSlot(PrmAudioFld.jf_fld, PrmAudioExt.jf_trk), AUDIO_QORI_JUMAT, 0, PrmAudio.jf_vol);
      }
    } else if (isJumatQoriActiveNow()) {
      audioHentikan(false);
    }
  } else if (isJumatQoriActiveNow()) {
    audioHentikan(false);
  }

  if (gLastPraDayKey == dayMinKey) return;
  gLastPraDayKey = dayMinKey;

  // 2. Pengingat Sahur, Pra-Imsak & Masuk Imsak (dukung mode khusus Ramadhan & volume/track terpisah)
  const bool bolehImsakHariIni =
      ((PrmAudioExt.sahur_flags & 1) == 0) || (tanggalHijriah.bulan == 9);
  if (bolehImsakHariIni && RunSel < 100 && isfinite(sholatT[0])) {
    const uint16_t imMin = jamFloatKeMenit(sholatT[0]);
    if (PrmAudioExt.sahur_en == 1 && PrmAudioExt.imsak_lead > 0 && PrmAudioExt.sahur_trk > 0) {
      const uint16_t sahurMin = (uint16_t)((imMin + 1440U - (PrmAudioExt.imsak_lead % 1440U)) % 1440U);
      if (curMin == sahurMin && gAudioMode != AUDIO_QORI_JUMAT) {
        if ((PrmAudioExt.sahur_flags & 4) != 0) picuBeepBuzzer(2, 150, 150);
        audioMulaiTrack(packAudioSlot(PrmAudioFld.sahur_fld, PrmAudioExt.sahur_trk), AUDIO_MUROTAL, 0, PrmAudio.sahur_vol);
      }
    }
    if (PrmAudioExt.imsak_pre_min > 0) {
      const uint16_t preMin = (uint16_t)((imMin + 1440U - PrmAudioExt.imsak_pre_min) % 1440U);
      if (curMin == preMin) {
        picuBeepBuzzer(2, 140, 140);
        if (PrmAudioExt.imsak_pre_trk > 0) {
          audioMulaiTrack(packAudioSlot(PrmAudioFld.imsak_pre_fld, PrmAudioExt.imsak_pre_trk), AUDIO_IMSAK, 0, PrmAudio.imsak_vol);
        }
      }
    }
    if (curMin == imMin && lastImsakDay != now.Day()) {
      lastImsakDay = now.Day();
      RunSel = 107;
      if (PrmAudioExt.imsak_beep != 0) picuBeepBuzzer(3, 180, 150);
      if (PrmAudioExt.imsak_en == 1 && PrmAudioExt.imsak_trk > 0) {
        audioMulaiTrack(packAudioSlot(PrmAudioFld.imsak_fld, PrmAudioExt.imsak_trk), AUDIO_IMSAK, 0, PrmAudio.imsak_vol);
      } else if (gAudioMode == AUDIO_MUROTAL && (PrmAudioExt.sahur_flags & 2) == 0) {
        audioHentikan(false);
      }
    }
  }

  // 3. Pengingat Sunnah Terbit / Dhuha (jika diaktifkan & tidak sedang DND Malam)
  if (!dndAktif && PrmAudioExt.sunnah_beep != 0) {
    static const uint8_t kSunnah[2] = {2, 3};
    for (uint8_t b = 0; b < 2; b++) {
      if ((PrmAudioExt.sunnah_beep & (1U << b)) && isfinite(sholatT[kSunnah[b]]) &&
          curMin == jamFloatKeMenit(sholatT[kSunnah[b]])) {
        picuBeepBuzzer(2, 120, 120);
      }
    }
  }

  // 4. Murotal/Tartil & Tarkhim Pra-Adzan untuk 5 waktu wajib (Subuh..Isya)
  if (RunSel < 100) {
    static const uint8_t kWajib[5] = {1, 4, 5, 6, 7};
    for (int i = 0; i < 5; i++) {
      const uint8_t sIdx = kWajib[i];
      const float wVal = getWaktuSholatEfektif(sIdx);
      if (!isfinite(wVal)) continue;
      const uint16_t wMin = jamFloatKeMenit(wVal);
      const uint8_t pEn[2] = {PrmAudio.prayers[i].t_en, PrmAudio.prayers[i].q_en};
      const uint8_t pTrk[2] = {PrmAudio.prayers[i].t_trk, PrmAudio.prayers[i].q_trk};
      const uint8_t pLead[2] = {
          (uint8_t)((PrmAudioExt.t_lead[i] > 0) ? PrmAudioExt.t_lead[i] : 5),
          (uint8_t)((PrmAudioExt.q_lead[i] > 0) ? PrmAudioExt.q_lead[i] : 15),
      };
      const uint8_t pMode[2] = {AUDIO_TARKHIM, AUDIO_MUROTAL};
      for (int ph = 0; ph < 2; ph++) {
        if (ph == 1 && i == 1 && harie == 5 && PrmAudioExt.jf_mode != 0) continue; // Jumat ditangani Qori Jumat
        if (pEn[ph] == 1 && pTrk[ph] > 0) {
          const uint16_t trigMin = (uint16_t)((wMin + 1440U - pLead[ph]) % 1440U);
          if (curMin == trigMin && (!dndAktif || i == 0)) {
            audioMulaiTrack(packAudioSlot(PrmAudioFld.prayers_fld[i][ph == 0 ? 1 : 0], pTrk[ph]),
                            pMode[ph], 0, PrmAudio.prayers[i].q_vol);
            break;
          }
        }
      }
    }
  }

  // 5. Alarm & Jadwal Audio Kustom Dinamis (hingga 8 kartu, filter hari, volume & putar sampai selesai)
  if (!dndAktif) {
    const uint8_t bitHari = (uint8_t)(1U << (harie % 7));
    for (uint8_t i = 0; i < gCustomAlarmCount; i++) {
      const CustomAlarmItem &al = gCustomAlarms[i];
      if (al.en == 1 && (al.days & bitHari) != 0 && al.h == jame && al.m == menite &&
          gLastAlarmDayKey[i] != dayMinKey) {
        gLastAlarmDayKey[i] = dayMinKey;
        const uint32_t durMs = (al.dur_min > 0) ? ((uint32_t)al.dur_min * 60000UL) : 0UL;
        audioMulaiTrack(packAudioSlot(PrmAudioFld.alarm_fld[i], (al.trk > 0) ? al.trk : 1),
                        AUDIO_ALARM, durMs, al.vol);
        break;
      }
    }
  }
}

void check_azzan() {
  SholatNow = -1;
  const uint16_t curMin = (uint16_t)jame * 60U + menite;
  for (int i = 0; i <= 7; i++) {
    if (i == 0 || i == 2 || i == 3) continue;
    const float eff = getWaktuSholatEfektif((uint8_t)i);
    if (!isfinite(eff)) continue;
    const uint16_t effMin = jamFloatKeMenit(eff);
    if (curMin >= effMin) {
      SholatNow = i;
      const uint32_t azKey = ((uint32_t)now.Day() << 8) | (uint8_t)i;
      if (curMin == effMin && gLastAzzanDayKey != azKey) {
        gLastAzzanDayKey = azKey;
        jumat = (harie == 5 && SholatNow == 4 && Prm.MT == 1);
        if (harie == 5 && SholatNow == 4) gJfManualStopDay = now.Day();
        const int8_t pIdx = sholatKeIndeksAudio(SholatNow);
        const uint8_t adzMenit =
            (PrmAudio.adzan_dur >= 1 && PrmAudio.adzan_dur <= 15) ? PrmAudio.adzan_dur : 3;
        if (pIdx != -1 && PrmAudio.prayers[pIdx].a_en == 1 && PrmAudio.prayers[pIdx].a_trk > 0) {
          // Batasi durasi maksimal Adzan (7..15 menit) agar DFPlayer TX-only tidak mengulang selamanya
          const uint32_t maxAdzMs =
              (uint32_t)min<uint16_t>(15U, (uint16_t)max<uint8_t>(adzMenit + 2U, 7U)) * 60000UL;
          audioMulaiTrack(packAudioSlot(PrmAudioFld.prayers_fld[pIdx][2], PrmAudio.prayers[pIdx].a_trk),
                          AUDIO_ADZAN, maxAdzMs, PrmAudio.prayers[pIdx].a_vol);
        } else if (gAudioMode != AUDIO_IDLE && gAudioMode != AUDIO_ADZAN) {
          audioHentikan(false);
        }
        if (!jumat && pIdx != -1 && PrmAudio.prayers[pIdx].i_en == 1 && PrmAudio.prayers[pIdx].i_trk > 0) {
          const uint32_t adzSec = (uint32_t)adzMenit * 60UL;
          gPendingIqomahPIdx = pIdx;
          gPendingIqomahStartMs = millis();
          gPendingIqomahDelayMs = (adzSec + (uint32_t)Iqomah[SholatNow] * 60UL) * 1000UL;
        } else {
          gPendingIqomahPIdx = -1;
        }
        azzan = true;
        RunSel = 100; // Masuk Adzan tepat waktu tanpa menunda jadwal
      }
    }
  }
}
