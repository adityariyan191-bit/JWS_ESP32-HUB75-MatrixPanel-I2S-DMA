#include <Definition.h>
#include "Fonts/Font5x7.h"
#include "Fonts/Angka_6x15.h"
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
#include "storage_manager.h"

void setFontDefault5x7() {
  if (Disp) Disp->setFont(&Font5x78pt7b);
}

// Cache RAM untuk 7 slot pesan EEPROM agar loop render bebas pembacaan EEPROM berulang
struct SlotTampilanCache {
  int address;
  char teks[144];
  MessageStyle style;
  uint16_t textWidth;
  bool valid;
};

static SlotTampilanCache gCachePesan[7] = {
    {550, "", {}, 0, false},
    {100, "", {}, 0, false},
    {250, "", {}, 0, false},
    {400, "", {}, 0, false},
    {630, "", {}, 0, false},
    {710, "", {}, 0, false},
    {1520, "", {}, 0, false},
};

static uint8_t gDisplayMode = 0;

uint8_t getDisplayMode() {
  return gDisplayMode;
}

void setDisplayMode(uint8_t mode) {
  gDisplayMode = (mode <= 9) ? mode : 0;
}

// Konversi fase warna integer (0..255) ke RGB565 tanpa floating point untuk efek Pelangi RGB
static uint16_t warnaPelangi565(uint8_t pos) {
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
  return Disp->color565(r, g, b);
}

enum GayaKaligrafiSisi : uint8_t {
  SISI_ORGANIK_HIJAU = 0,
  SISI_BINGKAI_EMAS = 1,
  SISI_KUFI_BIRU = 2,
};

// Sprite kaligrafi & ikon PROGMEM sesuai foto referensi panel P5 128x32
static const uint8_t PROGMEM kBmpAllahOrg[78] = {
    0x01, 0x00, 0x00, 0x19, 0x02, 0x00, 0x09, 0x02, 0x00, 0x00, 0x1B, 0x00,
    0x03, 0x93, 0x00, 0x0B, 0x93, 0x80, 0x09, 0x83, 0x00, 0x08, 0x03, 0x00,
    0x10, 0x0B, 0x00, 0x24, 0x88, 0x00, 0x04, 0x8D, 0x00, 0x0C, 0xCD, 0x00,
    0x0C, 0xC9, 0x00, 0x1C, 0xCD, 0x00, 0x1F, 0xFD, 0x00, 0x1B, 0xFD, 0x80,
    0x18, 0xC7, 0x80, 0x38, 0xC7, 0x80, 0x38, 0xC6, 0x80, 0xA8, 0xE6, 0x80,
    0xAC, 0xF6, 0x80, 0xFD, 0xFC, 0x80, 0xFF, 0xBC, 0x80, 0xE7, 0x9C, 0x80,
    0x67, 0x00, 0x80, 0x02, 0x00, 0x00,
};

static const uint8_t PROGMEM kBmpMuhOrg[78] = {
    0x00, 0x80, 0x00, 0x07, 0x06, 0x00, 0x18, 0x06, 0x00, 0x20, 0x43, 0x00,
    0x02, 0xC4, 0x00, 0x1B, 0xC8, 0x00, 0x1C, 0x60, 0x00, 0x0D, 0x9C, 0x00,
    0x0E, 0x1E, 0x00, 0x06, 0x1B, 0x00, 0x03, 0x1F, 0x00, 0x03, 0x3E, 0x00,
    0x7B, 0x38, 0x00, 0x73, 0x60, 0x00, 0x31, 0xE0, 0x00, 0x01, 0xFF, 0xE0,
    0x01, 0xFF, 0xE0, 0x01, 0x8F, 0xC0, 0x03, 0x8F, 0x00, 0x03, 0x9E, 0x00,
    0x83, 0xB1, 0x00, 0x84, 0xE0, 0x40, 0x88, 0x71, 0x80, 0xF8, 0x7D, 0x00,
    0x78, 0x3E, 0x00, 0x70, 0x1F, 0x00,
};

static const uint8_t PROGMEM kBmpAllahEmas[66] = {
    0xF0, 0x30, 0x3C, 0x80, 0x48, 0x04, 0x80, 0x84, 0x04, 0x81, 0x02, 0x04,
    0x02, 0x29, 0x00, 0x04, 0x38, 0x80, 0x08, 0x00, 0x40, 0x10, 0x09, 0x20,
    0x20, 0x49, 0x10, 0x40, 0x49, 0x08, 0x83, 0x49, 0x04, 0x84, 0xC9, 0x04,
    0x44, 0x49, 0x08, 0x24, 0x49, 0x10, 0x17, 0xF9, 0x20, 0x08, 0x00, 0x40,
    0x04, 0x00, 0x80, 0x02, 0x01, 0x00, 0x81, 0x02, 0x04, 0x80, 0x84, 0x04,
    0x80, 0x48, 0x04, 0xF0, 0x30, 0x3C,
};

static const uint8_t PROGMEM kBmpMuhEmas[66] = {
    0xF0, 0x30, 0x3C, 0x80, 0x48, 0x04, 0x80, 0x84, 0x04, 0x81, 0x02, 0x04,
    0x02, 0x01, 0x00, 0x04, 0x00, 0x80, 0x08, 0x60, 0x40, 0x10, 0x18, 0x20,
    0x20, 0x04, 0x10, 0x43, 0x08, 0x08, 0x84, 0xD1, 0x04, 0x85, 0x62, 0x84,
    0x47, 0xFF, 0x88, 0x20, 0x00, 0x10, 0x13, 0x00, 0x20, 0x08, 0xC0, 0x40,
    0x04, 0x20, 0x80, 0x02, 0x01, 0x00, 0x81, 0x02, 0x04, 0x80, 0x84, 0x04,
    0x80, 0x48, 0x04, 0xF0, 0x30, 0x3C,
};

static const uint8_t PROGMEM kBmpBintangKufiIsi[66] = {
    0x00, 0x30, 0x00, 0x00, 0x78, 0x00, 0x00, 0xFC, 0x00, 0x1F, 0xFF, 0xE0,
    0x1F, 0xFF, 0xE0, 0x1F, 0xFF, 0xE0, 0x1F, 0xFF, 0xE0, 0x1F, 0xFF, 0xE0,
    0x3F, 0xFF, 0xF0, 0x7F, 0xFF, 0xF8, 0xFF, 0xFF, 0xFC, 0xFF, 0xFF, 0xFC,
    0x7F, 0xFF, 0xF8, 0x3F, 0xFF, 0xF0, 0x1F, 0xFF, 0xE0, 0x1F, 0xFF, 0xE0,
    0x1F, 0xFF, 0xE0, 0x1F, 0xFF, 0xE0, 0x1F, 0xFF, 0xE0, 0x00, 0xFC, 0x00,
    0x00, 0x78, 0x00, 0x00, 0x30, 0x00,
};

static const uint8_t PROGMEM kBmpBintangKufiBatas[66] = {
    0x00, 0x30, 0x00, 0x00, 0x48, 0x00, 0x00, 0x84, 0x00, 0x1F, 0x03, 0xE0,
    0x12, 0x01, 0x20, 0x14, 0x00, 0xA0, 0x18, 0x00, 0x60, 0x10, 0x00, 0x20,
    0x30, 0x00, 0x30, 0x50, 0x00, 0x28, 0x90, 0x00, 0x24, 0x90, 0x00, 0x24,
    0x50, 0x00, 0x28, 0x30, 0x00, 0x30, 0x10, 0x00, 0x20, 0x18, 0x00, 0x60,
    0x14, 0x00, 0xA0, 0x12, 0x01, 0x20, 0x1F, 0x03, 0xE0, 0x00, 0x84, 0x00,
    0x00, 0x48, 0x00, 0x00, 0x30, 0x00,
};

static const uint8_t PROGMEM kBmpAllahKufi[30] = {
    0x00, 0x00, 0x7F, 0xFC, 0x7F, 0xFC, 0x7C, 0x4C, 0x7C, 0x4C, 0x0C, 0x4C,
    0x0C, 0x4C, 0x7C, 0x4C, 0x7C, 0x4C, 0x6C, 0x4C, 0x6C, 0x4C, 0x6C, 0xCC,
    0x7F, 0xFC, 0x7F, 0xFC, 0x00, 0x00,
};

static const uint8_t PROGMEM kBmpMuhKufi[30] = {
    0x00, 0x00, 0x31, 0xBE, 0x31, 0xBE, 0x31, 0xA6, 0x31, 0xA6, 0x3F, 0xBE,
    0x30, 0x20, 0x30, 0x20, 0x3F, 0xBE, 0x31, 0x86, 0x31, 0x86, 0x31, 0x86,
    0x3F, 0xFE, 0x3F, 0xFE, 0x00, 0x00,
};

static const uint8_t PROGMEM kBmpMuadzin[32] = {
    0x00, 0x00, 0x00, 0x70, 0x00, 0xF8, 0x00, 0xF8,
    0x00, 0x70, 0x00, 0xFC, 0x09, 0xFC, 0x11, 0xFC,
    0x29, 0xFC, 0x11, 0xBC, 0x0B, 0x3C, 0x1F, 0xF0,
    0x1F, 0xFC, 0x3F, 0xFC, 0x3F, 0xFC, 0x00, 0x00,
};

enum MaskSisi : uint8_t {
  MASK_KIRI = 1,
  MASK_KANAN = 2,
  MASK_KEDUA = 3,
};

static int16_t lebarMarginSisi(uint16_t W, uint8_t gaya = SISI_BINGKAI_EMAS, uint8_t maskSisi = MASK_KEDUA) {
  (void)maskSisi;
  if (W < 120) return 0;
  // Sprite organik (lebar 20px) dan bingkai emas / bintang kufi (lebar 22px)
  return (gaya == SISI_ORGANIK_HIJAU) ? 20 : 22;
}

// Hitung offset geser halus bolak-balik bila teks lebih lebar dari jendela tampilan
static int16_t hitungGeserMarquee(int16_t lebarTeks, int16_t lebarArea, uint16_t msPerPx) {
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
    uint16_t W, uint16_t H, uint8_t gaya, uint8_t maskSisi = MASK_KEDUA) {
  const int16_t margin = lebarMarginSisi(W, gaya, maskSisi);
  if (margin == 0 || maskSisi == 0) return;

  // Masker sisi aktif agar teks berjalan terpotong rapi tepat di tepi kaligrafi
  if (maskSisi & MASK_KIRI) Disp->fillRect(0, 0, margin, H, HITAM);
  if (maskSisi & MASK_KANAN) Disp->fillRect((int16_t)W - margin, 0, margin, H, HITAM);

  const int16_t yTop = (H > 22) ? (int16_t)((H - 22) / 2) : 0;
  const int16_t yOrg = (H > 26) ? (int16_t)((H - 26) / 2) : 0;
  const bool tukarTunggal =
      (maskSisi == MASK_KANAN) && (((millis() / 4000UL) & 1UL) != 0);
  // Geser kBmpAllahOrg 18px dari tepi kanan agar simetris 1px dengan kBmpMuhOrg di sisi kiri
  const int16_t xKanan = (gaya == SISI_ORGANIK_HIJAU)
                             ? (int16_t)(W - (tukarTunggal ? 20 : 18))
                             : (int16_t)(W - 22);
  const int16_t xSisi[2] = {0, xKanan};

  for (int i = 0; i < 2; i++) {
    const uint8_t bit = (i == 0) ? MASK_KIRI : MASK_KANAN;
    if ((maskSisi & bit) == 0) continue;
    const int16_t sx = xSisi[i];
    const bool kiri = (i == 0 || tukarTunggal);
    if (gaya == SISI_BINGKAI_EMAS) {
      Disp->drawBitmap(sx, yTop, kiri ? kBmpMuhEmas : kBmpAllahEmas, 22, 22, KUNING);
    } else if (gaya == SISI_KUFI_BIRU) {
      Disp->drawBitmap(sx, yTop, kBmpBintangKufiIsi, 22, 22, BIRU);
      Disp->drawBitmap(sx, yTop, kBmpBintangKufiBatas, 22, 22, CIAN);
      Disp->drawBitmap(sx + 3, yTop + 4, kiri ? kBmpMuhKufi : kBmpAllahKufi, 16, 15, PUTIH);
    } else {
      Disp->drawBitmap(sx, yOrg, kiri ? kBmpMuhOrg : kBmpAllahOrg, 20, 26, HIJAU);
    }
  }
}

static void gambarIkonMuadzin(int16_t x, int16_t y) {
  Disp->fillRoundRect(x, y, 20, 20, 4, HIJAU);
  Disp->drawBitmap(x + 2, y + 2, kBmpMuadzin, 16, 16, HITAM);
}

static void gambarJamMerah(
    int16_t xLeft, uint8_t hh, uint8_t mm, bool kedipDetik, bool rapat = false) {
  char jam[3], menit[3];
  snprintf(jam, sizeof(jam), "%02u", hh % 100);
  snprintf(menit, sizeof(menit), "%02u", mm % 100);

  const uint16_t warnaTitik = (kedipDetik && (now.Second() % 2 == 0)) ? HITAM : MERAH;
  const int16_t cx = xLeft + (rapat ? 14 : 15);
  const int16_t cw = rapat ? 1 : 2;
  Disp->fillRect(xLeft + (rapat ? 13 : 14), 3, 3, 9, HITAM);
  Disp->fillRect(cx, 4, cw, 2, warnaTitik);
  Disp->fillRect(cx, 9, cw, 2, warnaTitik);

  Disp->setFont(&Angka_6x15);
  Disp->setTextSize(1);
  Disp->setTextColor(MERAH);
  Disp->setCursor(xLeft, 16);
  Disp->print(jam);
  Disp->setCursor(xLeft + (rapat ? 16 : 18), 16);
  Disp->print(menit);
}

static void pilihFontPesan(uint8_t fontId, uint8_t sz) {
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

// Cetak teks per-karakter saat Tebal/Pelangi aktif agar ada jarak hitam antarhuruf (tidak berdempet)
static void cetakTeksGaya(
    int16_t cx, int16_t yBase, const char *teks, const MessageStyle &style, uint16_t solidClr) {
  const bool tebal = (style.flags & 1) != 0;
  const bool pelangi = (style.flags & 2) != 0;
  if (!tebal && !pelangi) {
    Disp->setTextColor(solidClr);
    Disp->setCursor(cx, yBase);
    Disp->print(teks);
    return;
  }
  const uint16_t fase = (uint16_t)(millis() / 22UL);
  for (uint16_t i = 0; teks[i] != '\0'; ++i) {
    uint16_t clr = pelangi ? warnaPelangi565((uint8_t)((fase + i * 22U) & 0xFF)) : solidClr;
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

static void formatJamSholat(float stime, char *buf, size_t len) {
  if (!isfinite(stime) || stime <= 0.0f) {
    snprintf(buf, len, "--:--");
    return;
  }
  uint8_t shour = (uint8_t)floor(stime);
  uint8_t sminute = (uint8_t)floor((stime - (float)shour) * 60.0f);
  snprintf(buf, len, "%02d:%02d", shour % 24, sminute % 60);
}

static uint8_t cariJadwalBerikutnya(
    char *namaOut, size_t namaSz, char *jamOut, size_t jamSz, char *sisaOut, size_t sisaSz,
    int32_t *outSisaDet = nullptr) {
  static const uint8_t kIdxWajib[5] = {1, 4, 5, 6, 7};
  static const char *kNamaPendek[5] = {"SBH", "DZH", "ASH", "MGB", "ISY"};
  const int32_t sekarangDet = (int32_t)jame * 3600L + (int32_t)menite * 60L + (int32_t)detike;

  int ketemuPos = -1;
  int32_t targetDet = 0;
  for (int i = 0; i < 5; i++) {
    uint8_t idx = kIdxWajib[i];
    if (!isfinite(sholatT[idx])) continue;
    int32_t dSholat = (int32_t)lroundf(sholatT[idx] * 3600.0f);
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
  if (idxAsli == 4 && (daynow == 5 || harie == 5)) {
    snprintf(namaOut, namaSz, "JMT");
  } else {
    snprintf(namaOut, namaSz, "%s", kNamaPendek[ketemuPos]);
  }
  formatJamSholat(sholatT[idxAsli], jamOut, jamSz);

  uint32_t jj = (uint32_t)(sisaDet / 3600L);
  uint32_t mm = (uint32_t)((sisaDet % 3600L) / 60L);
  uint32_t ss = (uint32_t)(sisaDet % 60L);
  snprintf(sisaOut, sisaSz, "-%02lu:%02lu:%02lu", (unsigned long)jj, (unsigned long)mm, (unsigned long)ss);
  return idxAsli;
}

// Garis pemisah interaktif: melacak progres menuju sholat berikutnya & berkedip amber saat < 15 mnt
static void gambarGarisProgres(int16_t x, int16_t y, int16_t w, int32_t sisaDet) {
  if (w <= 4) return;
  Disp->drawFastHLine(x, y, w, Disp->color565(0, 40, 120));
  const bool segera = (sisaDet >= 0 && sisaDet < 900L);
  const int32_t clamped = constrain(sisaDet, 0L, 14400L);
  const int16_t fillW = (int16_t)max(2L, ((14400L - clamped) * (int32_t)w) / 14400L);
  const uint16_t clrFill = segera ? (((millis() / 450UL) & 1UL) ? KUNING : MERAH) : CIAN;
  Disp->drawFastHLine(x, y, fillW, clrFill);
  Disp->drawPixel(x + min((int16_t)(w - 1), fillW), y, PUTIH);
}

static void gambarSatuKolomJadwal(
    int16_t x, int16_t yTop, const char *label, const char *jam, bool sorot) {
  uint16_t clrLabel = sorot ? HIJAU : CIAN;
  uint16_t clrJam = sorot ? KUNING : PUTIH;
  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  Disp->setTextColor(clrLabel);
  Disp->setCursor(x, yTop);
  Disp->print(label);
  Disp->setTextColor(clrJam);
  Disp->setCursor(x, yTop + 8);
  Disp->print(jam);
}

static void gambarHeaderModeKlasikLebar(uint16_t W) {
  if (W < 112) return;
  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  uint32_t fase = (millis() / 4000UL) % 3;
  char infoKanan[28];
  if (fase == 0) {
    uint8_t hIdx = (now.DayOfWeek() <= 6) ? now.DayOfWeek() : 0;
    uint8_t pIdx = (tanggalJawa.pasaran <= 4) ? tanggalJawa.pasaran : 0;
    snprintf(infoKanan, sizeof(infoKanan), "%s %s", weekDay[hIdx], namaHariPasaran[pIdx]);
    Disp->setTextColor(CIAN);
  } else if (fase == 1) {
    snprintf(infoKanan, sizeof(infoKanan), "%02d-%02d-%04d", now.Day(), now.Month(), now.Year());
    Disp->setTextColor(PINK);
  } else {
    snprintf(infoKanan, sizeof(infoKanan), "%.18s", HIJRIAH_STR);
    Disp->setTextColor(HIJAU);
  }
  int16_t rx = (int16_t)W - (int16_t)(strlen(infoKanan) * 6) - 2;
  if (rx < 74) rx = 74;
  Disp->setCursor(rx, 8);
  Disp->print(infoKanan);

  char detikBuf[10];
  snprintf(detikBuf, sizeof(detikBuf), "%02d:%02d:%02d", now.Hour(), now.Minute(), now.Second());
  Disp->setTextColor(KUNING);
  Disp->setCursor(W >= 128 ? 78 : 74, 15);
  Disp->print(detikBuf);
}

static const char *namaPenuhUntukIdx(uint8_t idxAsli) {
  if (idxAsli == 4 && (daynow == 5 || harie == 5)) return "JUM'AT";
  static const char *const kNama[8] = {
      "IMSAK", "SUBUH", "TERBIT", "DUHA", "DZUHUR", "ASHAR", "MAGRIB", "ISYA'"};
  return (idxAsli < 8) ? kNama[idxAsli] : "SHOLAT";
}

static const char *const kLabelPendek8[8] = {
    "IMS", "SBH", "", "", "DZH", "ASH", "MGB", "ISY"};

static const char *labelPendekUntukIdx(uint8_t idx) {
  if (idx == 4 && (daynow == 5 || harie == 5)) return "JMT";
  return (idx < 8) ? kLabelPendek8[idx] : "";
}

static const char *teksJamUntukIdx(uint8_t idx) {
  const char *const kJam[8] = {imsak, subuh, terbit, duha, duhur, asar, magrib, isya};
  return (idx < 8) ? kJam[idx] : "--:--";
}

// Mode 0: Kaligrafi Hijau Kiri-Kanan + Jam Merah + Kolom Jadwal Sorot + Progres Bar
static void gambarModeKaligrafiJadwal(uint16_t W, uint16_t H) {
  const int16_t margin = lebarMarginSisi(W, SISI_ORGANIK_HIJAU, MASK_KEDUA);
  const bool panel128 = (W >= 120 && W < 180);
  const uint16_t zonaAtasH = (H >= 48) ? (H - 14) : 16;
  Disp->fillRect(margin, 0, (int16_t)W - 2 * margin, zonaAtasH + 1, HITAM);

  gambarJamMerah(panel128 ? margin : (margin + 1), now.Hour(), now.Minute(), true, panel128);

  const int16_t jx = panel128 ? (margin + 30) : (margin + 35);
  const int16_t jw = (int16_t)W - margin - jx;
  char namaS[6], jamS[8], sisaS[12];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(
      namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);

  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  if (jw >= 112) {
    const uint8_t startIdx = (jame >= 6) ? 1 : 0;
    static const uint8_t kSet[2][4] = {{1, 4, 5, 6}, {4, 5, 6, 7}};
    const int16_t colW = jw / 4;
    for (int k = 0; k < 4; k++) {
      uint8_t idx = kSet[startIdx][k];
      int16_t cx = jx + k * colW;
      const char *lbl = (colW >= 38) ? namaPenuhUntukIdx(idx) : labelPendekUntukIdx(idx);
      gambarSatuKolomJadwal(cx, 7, lbl, teksJamUntukIdx(idx), idx == nextIdx);
    }
  } else {
    static const uint8_t kPasang[3][2] = {{1, 4}, {5, 6}, {7, 0}};
    uint8_t grp = (uint8_t)((millis() / 3500UL) % 3);
    const int nCol = (jw >= 56) ? 2 : 1;
    for (int k = 0; k < nCol; k++) {
      uint8_t idx = kPasang[grp][k];
      bool sorot = (idx == nextIdx);
      int16_t cx = jx + k * 29;
      Disp->setTextColor(sorot ? KUNING : HIJAU);
      Disp->setCursor(cx + 5, 6);
      Disp->print(labelPendekUntukIdx(idx));
      Disp->setTextColor(sorot ? PUTIH : PINK);
      Disp->setCursor(cx, 14);
      Disp->print(teksJamUntukIdx(idx));
      if (sorot) Disp->drawFastHLine(cx, 15, 27, HIJAU);
    }
  }
  gambarGarisProgres(jx - 1, zonaAtasH, (int16_t)W - margin - (jx - 1), sisaDet);
}

// Mode 1: Kaligrafi Bingkai Emas + Jam Merah + Countdown Sholat + Progres Bar
static void gambarModeJamCountdown(uint16_t W, uint16_t H) {
  const int16_t margin = lebarMarginSisi(W);
  const uint16_t zonaAtasH = (H >= 48) ? (H - 14) : 17;
  Disp->fillRect(margin, 0, W - 2 * margin, zonaAtasH + 1, HITAM);
  gambarJamMerah(margin + 1, now.Hour(), now.Minute(), true);

  char namaS[6], jamS[8], sisaS[12];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(
      namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);
  const char *namaPenuh = namaPenuhUntukIdx(nextIdx);
  const bool segera = (sisaDet < 900L);

  const int16_t sx = margin + 35;
  const int16_t sw = (int16_t)W - margin - sx;
  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  int16_t x1, y1;
  uint16_t tw = 0, th = 0;
  bool tampilJam = ((millis() / 3500UL) % 2) == 0;

  if (sw >= 78) {
    char gabungan[24];
    snprintf(gabungan, sizeof(gabungan), "%s %s", namaPenuh, tampilJam ? jamS : sisaS);
    Disp->getTextBounds(gabungan, 0, 0, &x1, &y1, &tw, &th);
    int16_t gx = sx + (int16_t)max(0, ((int)sw - (int)tw) / 2);
    Disp->setTextColor(HIJAU);
    Disp->setCursor(gx, 12);
    Disp->print(namaPenuh);
    Disp->print(' ');
    Disp->setTextColor(tampilJam ? PINK : (segera ? MERAH : KUNING));
    Disp->print(tampilJam ? jamS : sisaS);
  } else {
    const char *lbl = (sw >= 36) ? namaPenuh : namaS;
    Disp->getTextBounds(lbl, 0, 0, &x1, &y1, &tw, &th);
    Disp->setTextColor(segera ? (((millis() / 500UL) & 1UL) ? KUNING : HIJAU) : HIJAU);
    Disp->setCursor(sx + (int16_t)max(0, ((int)sw - (int)tw) / 2), 7);
    Disp->print(lbl);

    char ringkas[12];
    const char *baris2 = jamS;
    if (!tampilJam) {
      Disp->getTextBounds(sisaS, 0, 0, &x1, &y1, &tw, &th);
      if ((int16_t)tw <= sw) {
        baris2 = sisaS;
      } else if (strncmp(sisaS, "-00:", 4) == 0) {
        snprintf(ringkas, sizeof(ringkas), "-%s", sisaS + 4);
        baris2 = ringkas;
      } else {
        snprintf(ringkas, sizeof(ringkas), "%.6s", sisaS);
        baris2 = ringkas;
      }
    }
    Disp->getTextBounds(baris2, 0, 0, &x1, &y1, &tw, &th);
    Disp->setTextColor(tampilJam ? PINK : (segera ? MERAH : KUNING));
    Disp->setCursor(sx + (int16_t)max(0, ((int)sw - (int)tw) / 2), 15);
    Disp->print(baris2);
  }
  gambarGarisProgres(sx - 1, zonaAtasH, (int16_t)W - margin - (sx - 1), sisaDet);
}

static void gambarModeMultiJadwal(uint16_t W, uint16_t H) {
  uint16_t batasBawah = (H >= 48) ? (H - 12) : ((W >= 120) ? 24 : 19);
  Disp->fillRect(0, 0, W, batasBawah, HITAM);

  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  char jamStr[10];
  snprintf(jamStr, sizeof(jamStr), "%02d:%02d:%02d", now.Hour(), now.Minute(), now.Second());
  Disp->setTextColor(KUNING);
  Disp->setCursor(1, 6);
  Disp->print(jamStr);

  char namaS[6], jamS[8], sisaS[12];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(
      namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);
  const bool altInfo = ((millis() / 4000UL) & 1UL) != 0;
  if (W >= 96) {
    char infoAtas[20];
    if (altInfo) {
      snprintf(infoAtas, sizeof(infoAtas), "%s %s", namaS, sisaS);
    } else {
      snprintf(infoAtas, sizeof(infoAtas), "NEXT %s %s", namaS, jamS);
    }
    int16_t x1, y1;
    uint16_t tw = 0, th = 0;
    Disp->getTextBounds(infoAtas, 0, 0, &x1, &y1, &tw, &th);
    if ((int16_t)tw > (int16_t)W - 49) {
      snprintf(infoAtas, sizeof(infoAtas), "%s %s", namaS, altInfo ? sisaS + 1 : jamS);
      Disp->getTextBounds(infoAtas, 0, 0, &x1, &y1, &tw, &th);
    }
    int16_t kx = (int16_t)max(48, (int)W - (int)tw - 2);
    Disp->setTextColor(altInfo ? CIAN : HIJAU);
    Disp->setCursor(kx, 6);
    Disp->print(infoAtas);
  }

  if (W >= 120) {
    if (H >= 48) {
      Disp->drawFastHLine(0, 8, W, BIRU);
      gambarSatuKolomJadwal(2, 17, "SBH", subuh, nextIdx == 1);
      gambarSatuKolomJadwal(45, 17, "DZH", duhur, nextIdx == 4);
      gambarSatuKolomJadwal(88, 17, "ASH", asar, nextIdx == 5);
      gambarSatuKolomJadwal(2, 35, "MGB", magrib, nextIdx == 6);
      gambarSatuKolomJadwal(45, 35, "ISY", isya, nextIdx == 7);
      gambarSatuKolomJadwal(88, 35, "IMS", imsak, false);
    } else {
      static const uint8_t kSet[2][4] = {{1, 4, 5, 6}, {5, 6, 7, 0}};
      static const int16_t kColX[4] = {3, 34, 65, 96};
      uint8_t hal = (uint8_t)((millis() / 4000UL) & 1UL);
      for (int k = 0; k < 4; k++) {
        uint8_t idx = kSet[hal][k];
        bool sorot = (idx == nextIdx);
        int16_t cx = kColX[k];
        Disp->setTextColor(sorot ? KUNING : CIAN);
        Disp->setCursor(cx + 5, 14);
        Disp->print(labelPendekUntukIdx(idx));
        Disp->setTextColor(sorot ? HIJAU : PUTIH);
        Disp->setCursor(cx, 22);
        Disp->print(teksJamUntukIdx(idx));
      }
    }
  } else {
    Disp->drawFastHLine(0, 8, W, BIRU);
    static const uint8_t kIdx[6] = {1, 4, 5, 6, 7, 0};
    uint8_t slot = (uint8_t)((millis() / 2500UL) % 6);
    Disp->setTextColor((kIdx[slot] == nextIdx) ? HIJAU : PUTIH);
    char satu[14];
    snprintf(satu, sizeof(satu), "%s %s", labelPendekUntukIdx(kIdx[slot]), teksJamUntukIdx(kIdx[slot]));
    Disp->setCursor(3, 16);
    Disp->print(satu);
  }
  gambarGarisProgres(0, batasBawah - 1, (int16_t)W, sisaDet);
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

static void gambarBarisBerlabel(
    int16_t cx, int16_t cw, int16_t y, const char *entri, uint16_t clrKiri, uint16_t clrKanan,
    int16_t cachedTw = -1) {
  const char *titik = strchr(entri, ':');
  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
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
static void gambarDaftarBerlabel(
    uint16_t W, uint16_t H, int16_t margin, const char *judul, int addr, int styleAddr,
    const char *cadangan, uint16_t clrJudul, uint16_t clrKiri, uint16_t clrKanan, bool garisJudul,
    const char *sumberKhusus = nullptr) {
  const int16_t cw = (int16_t)W - 2 * margin;
  Disp->fillRect(margin, 0, cw, (H >= 48) ? (H - 12) : H, HITAM);

  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  int16_t x1, y1;
  uint16_t jw = 0, jh = 0;
  Disp->getTextBounds(judul, 0, 0, &x1, &y1, &jw, &jh);
  Disp->setTextColor(clrJudul);
  Disp->setCursor(
      ((int16_t)jw <= cw) ? (margin + (cw - (int16_t)jw) / 2)
                          : (margin - hitungGeserMarquee((int16_t)jw, cw, 65)),
      7);
  Disp->print(judul);
  if (garisJudul) {
    Disp->drawFastHLine(margin, 9, cw, BIRU);
    const int16_t shX = margin + (int16_t)((millis() / 40UL) % (uint32_t)max((int16_t)4, cw));
    Disp->drawFastHLine(shX, 9, min((int16_t)6, (int16_t)(margin + cw - shX)), CIAN);
  }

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
          uint16_t tw = 0, th = 0;
          Disp->getTextBounds(awal, 0, 0, &x1, &y1, &tw, &th);
          gDaftarCache.tw[gDaftarCache.nSeg] = tw;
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
  const int baseIdx = (nSeg > 2) ? (int)((millis() / 3500UL) % nSeg) : 0;
  gambarBarisBerlabel(margin, cw, 18, gDaftarCache.teks + gDaftarCache.off[baseIdx], clrKiri, clrKanan, gDaftarCache.tw[baseIdx]);
  if (nSeg >= 2) {
    const int nextI = (baseIdx + 1) % nSeg;
    gambarBarisBerlabel(margin, cw, 29, gDaftarCache.teks + gDaftarCache.off[nextI], clrKiri, clrKanan, gDaftarCache.tw[nextI]);
  } else {
    SlotTampilanCache *slotMasjid = ambilCacheSlot(550, 620);
    const char *masjidStr =
        (slotMasjid && slotMasjid->teks[0] != '\0') ? slotMasjid->teks : HIJRIAH_STR;
    gambarBarisBerlabel(margin, cw, 29, masjidStr, clrKiri, clrKanan);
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
  const int16_t margin = lebarMarginSisi(W, SISI_KUFI_BIRU, MASK_KEDUA);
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
      clrJudul, HIJAU, PINK, true, getJumatPasaranText(pJumat));
}

static void gambarModeMinimalisMalam(uint16_t W, uint16_t H) {
  Disp->fillScreen(HITAM);
  JamBesar();
  char namaS[6], jamS[8], sisaS[12];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(
      namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);
  uint16_t hijauRedup = Disp->color565(0, 150, 75);
  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  if (W >= 112) {
    char barisAtas[18];
    snprintf(barisAtas, sizeof(barisAtas), "%s %s", namaPenuhUntukIdx(nextIdx), jamS);
    Disp->setTextColor(hijauRedup);
    Disp->setCursor(37, 7);
    Disp->print(barisAtas);
    Disp->setTextColor((sisaDet < 900L) ? KUNING : hijauRedup);
    Disp->setCursor(37, 15);
    Disp->print(sisaS);

    const uint16_t yGaris = (H >= 48) ? (H - 12) : 17;
    Disp->drawFastHLine(0, yGaris, W, Disp->color565(0, 38, 65));
    Disp->fillRect((int16_t)((now.Second() * ((int)W - 2)) / 60), yGaris, 2, 1, Disp->color565(0, 140, 160));

    char bawahBuf[34];
    if (((millis() / 5000UL) & 1UL) == 0) {
      snprintf(bawahBuf, sizeof(bawahBuf), "%s", HIJRIAH_STR);
    } else {
      uint8_t hIdx = (now.DayOfWeek() <= 6) ? now.DayOfWeek() : 0;
      uint8_t pIdx = (tanggalJawa.pasaran <= 4) ? tanggalJawa.pasaran : 0;
      snprintf(bawahBuf, sizeof(bawahBuf), "%s %s", weekDay[hIdx], namaHariPasaran[pIdx]);
    }
    int16_t x1, y1;
    uint16_t hw = 0, hh = 0;
    Disp->getTextBounds(bawahBuf, 0, 0, &x1, &y1, &hw, &hh);
    const int16_t availW = (int16_t)W - 4;
    const int16_t hx = ((int16_t)hw <= availW)
                           ? (((int16_t)W - (int16_t)hw) / 2)
                           : (2 - hitungGeserMarquee((int16_t)hw, availW, 65));
    Disp->setTextColor(ABU);
    Disp->setCursor(hx, H - 3);
    Disp->print(bawahBuf);
  } else {
    char baris[12];
    snprintf(baris, sizeof(baris), "%s %s", namaS, jamS);
    Disp->setTextColor(hijauRedup);
    Disp->setCursor(2, H - 3);
    Disp->print(baris);
  }
}

static void gambarDigit7Seg(
    int16_t x, int16_t y, uint8_t d, int16_t w, int16_t h, int16_t t, uint16_t clr) {
  static const uint8_t kSeg[10] = {0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F};
  if (d > 9) return;
  const uint8_t m = kSeg[d];
  const int16_t mid = h / 2;
  if (m & 0x01) Disp->fillRect(x + 1, y, w - 2, t, clr);                  // a (atas)
  if (m & 0x02) Disp->fillRect(x + w - t, y + 1, t, mid - 1, clr);        // b (kanan atas)
  if (m & 0x04) Disp->fillRect(x + w - t, y + mid, t, h - mid - 1, clr);  // c (kanan bawah)
  if (m & 0x08) Disp->fillRect(x + 1, y + h - t, w - 2, t, clr);          // d (bawah)
  if (m & 0x10) Disp->fillRect(x, y + mid, t, h - mid - 1, clr);          // e (kiri bawah)
  if (m & 0x20) Disp->fillRect(x, y + 1, t, mid - 1, clr);                // f (kiri atas)
  if (m & 0x40) Disp->fillRect(x + 1, y + mid - t / 2, w - 2, t, clr);    // g (tengah)
}

// Mode 6 (bagian 1): Jam merah 7-segmen ramping (44px lebar) + titik dua kuning berkedip
static void gambarJamBesarPenuh(uint16_t W, uint16_t H) {
  if (W < 120) return;
  const bool tinggiBesar = (H >= 48);
  const int16_t dw = tinggiBesar ? 11 : 9;
  const int16_t dh = tinggiBesar ? 38 : 28;
  const int16_t dt = tinggiBesar ? 3 : 2;
  const int16_t yTop = (int16_t)((H - dh) / 2);
  const int16_t maskW = tinggiBesar ? 56 : 45;
  Disp->fillRect(0, 0, maskW, H, HITAM);

  const uint16_t warnaTitik = (now.Second() % 2 == 0) ? HITAM : KUNING;
  const int16_t dotX = tinggiBesar ? 27 : 22;
  const int16_t dy1 = yTop + dh / 3;
  const int16_t dy2 = yTop + (dh * 2) / 3;
  Disp->fillRect(dotX - 1, dy1, 3, 1, warnaTitik);
  Disp->fillRect(dotX, dy1 - 1, 1, 3, warnaTitik);
  Disp->fillRect(dotX - 1, dy2, 3, 1, warnaTitik);
  Disp->fillRect(dotX, dy2 - 1, 1, 3, warnaTitik);

  const uint8_t d0 = (now.Hour() / 10) % 10;
  const uint8_t d1 = now.Hour() % 10;
  const uint8_t d2 = (now.Minute() / 10) % 10;
  const uint8_t d3 = now.Minute() % 10;
  const int16_t xPos[4] = {1, (int16_t)(1 + dw + 1), (int16_t)(dotX + 3), (int16_t)(dotX + 4 + dw)};
  const uint8_t dig[4] = {d0, d1, d2, d3};
  for (int i = 0; i < 4; i++) {
    gambarDigit7Seg(xPos[i], yTop, dig[i], dw, dh, dt, MERAH);
  }
}

// Mode 6 (bagian 2): Jam besar kiri + info sholat/countdown + garis progres
static void gambarModeJamBesarInfoTop(uint16_t W, uint16_t H) {
  const int16_t rx = (H >= 48) ? 56 : 45;
  const int16_t rw = (int16_t)W - rx;
  const uint16_t yBatas = (H >= 48) ? (H - 17) : 16;
  Disp->fillRect(rx, 0, rw, yBatas + 1, HITAM);

  char namaS[6], jamS[8], sisaS[12];
  int32_t sisaDet = 0;
  uint8_t nextIdx = cariJadwalBerikutnya(
      namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS), &sisaDet);
  const char *nama = namaPenuhUntukIdx(nextIdx);
  const bool altCountdown = ((millis() / 4000UL) & 1UL) != 0;
  char gabung[20];
  if (altCountdown) {
    snprintf(gabung, sizeof(gabung), "%s %s", namaS, sisaS);
  } else {
    snprintf(gabung, sizeof(gabung), "%s %s", nama, jamS);
  }

  Disp->setTextSize(1);
  Disp->setFont(&DejaVu_LGC_Sans_Condensed_Bold_12);
  int16_t x1, y1;
  uint16_t tw = 0, th = 0;
  Disp->getTextBounds(gabung, 0, 0, &x1, &y1, &tw, &th);
  bool pakaiFont5x7 = false;
  if ((int16_t)tw > rw) {
    Disp->setFont(&Font5x78pt7b);
    Disp->getTextBounds(gabung, 0, 0, &x1, &y1, &tw, &th);
    pakaiFont5x7 = true;
    if ((int16_t)tw > rw) {
      nama = namaS;
      snprintf(gabung, sizeof(gabung), "%s %s", nama, altCountdown ? sisaS : jamS);
      Disp->getTextBounds(gabung, 0, 0, &x1, &y1, &tw, &th);
    }
  }
  const int16_t tx = rx + (int16_t)max(0, ((int)rw - (int)tw) / 2);
  const int16_t yAtas = (H >= 48) ? (int16_t)(H / 2 - 4) : (pakaiFont5x7 ? 11 : 12);
  Disp->setCursor(tx, yAtas);
  Disp->setTextColor(altCountdown ? CIAN : HIJAU);
  Disp->print(altCountdown ? namaS : nama);
  Disp->print(' ');
  Disp->setTextColor(altCountdown ? ((sisaDet < 900L) ? MERAH : KUNING) : PUTIH);
  Disp->print(altCountdown ? sisaS : jamS);
  gambarGarisProgres(rx, yBatas, rw, sisaDet);
}

// Mode 8: Jam merah penuh + Kalender Hari/Pasaran/Masehi/Jum'at/Hijriah + Progres Bar
static void gambarModeKalenderHijriahJawa(uint16_t W, uint16_t H) {
  const int16_t rx = (H >= 48) ? 56 : 45;
  const int16_t rw = (int16_t)W - rx;
  const uint16_t yDiv = (H >= 48) ? (H - 17) : 16;
  Disp->fillRect(rx, 0, rw, yDiv + 1, HITAM);

  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  char baris1[28];
  const uint8_t faseTgl = (uint8_t)((millis() / 3500UL) % 3UL);
  if (faseTgl == 1) {
    snprintf(baris1, sizeof(baris1), "%02d-%02d-%04d", now.Day(), now.Month(), now.Year());
    Disp->setTextColor(CIAN);
  } else if (faseTgl == 2) {
    uint8_t sisaJ = 0, pJ = 0;
    hitungJumatBerikutnya(sisaJ, pJ);
    snprintf(baris1, sizeof(baris1), "JMT %s", namaHariPasaran[pJ]);
    Disp->setTextColor(PINK);
  } else {
    uint8_t hIdx = (now.DayOfWeek() <= 6) ? now.DayOfWeek() : 0;
    uint8_t pIdx = (tanggalJawa.pasaran <= 4) ? tanggalJawa.pasaran : 0;
    snprintf(baris1, sizeof(baris1), "%s %s", weekDay[hIdx], namaHariPasaran[pIdx]);
    Disp->setTextColor(KUNING);
  }
  int16_t x1, y1;
  uint16_t tw = 0, th = 0;
  Disp->getTextBounds(baris1, 0, 0, &x1, &y1, &tw, &th);
  const int16_t bx1 = ((int16_t)tw <= rw)
                          ? (rx + (rw - (int16_t)tw) / 2)
                          : (rx - hitungGeserMarquee((int16_t)tw, rw, 65));
  Disp->setCursor(bx1, (H >= 48) ? (int16_t)(yDiv / 2 - 2) : 7);
  Disp->print(baris1);

  Disp->setTextColor(HIJAU);
  Disp->getTextBounds(HIJRIAH_STR, 0, 0, &x1, &y1, &tw, &th);
  const int16_t bx2 = ((int16_t)tw <= rw)
                          ? (rx + (rw - (int16_t)tw) / 2)
                          : (rx - hitungGeserMarquee((int16_t)tw, rw, 65));
  Disp->setCursor(bx2, (H >= 48) ? (int16_t)(yDiv - 3) : 15);
  Disp->print(HIJRIAH_STR);

  char d1[6], d2[8], d3[12];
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
    if (gCachePesan[i].address != address) continue;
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
      int16_t x1, y1;
      uint16_t w = 0, h = 0;
      Disp->getTextBounds(slot.teks, 0, 0, &x1, &y1, &w, &h);
      slot.textWidth = w;
      slot.valid = true;
    }
    return &slot;
  }
  return nullptr;
}


char *sholatN(int number) // Ambil nama waktu sholat dari PROGMEM
{
  static char locBuff[8];
  int locLen = number * 8;
  memccpy_P(locBuff, sholatN_E + locLen, 0, 8);
  return locBuff;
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

  static const char *const kNama[8] = {
      "IMSAK", "SHUBUH", "TERBIT", "DUHA", "DZUHUR", "ASHAR", "MAGRIB", "ISYA'"};
  const uint16_t lx = (jadwal == 0) ? 35 : (jadwal == 3 ? 37 : 33);

  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  Disp->setTextColor(HIJAU);
  Disp->setCursor((int16_t)lx, (int16_t)y - 13);
  Disp->print(kNama[jadwal]);
  Disp->setTextColor(KUNING);
  Disp->setCursor(33, (int16_t)y - 5);
  Disp->print(teksJamUntukIdx(jadwal));
}

void drawText(uint16_t x, uint16_t y, const char *msg) {
  Disp->setCursor(x, y);
  // Disp->setTextColor(color);
  Disp->print(msg);
}

void informasi(int address, int style_addr, int DrawAdd) {
  if (!dwDo(DrawAdd)) return;
  
  static uint32_t x;
  if (reset_x != 0) { x = 0; reset_x = 0; }

  SlotTampilanCache *cached = ambilCacheSlot(address, style_addr);
  char fallbackData[144];
  MessageStyle style;
  const char *teksPtr = nullptr;
  uint16_t w = 0;

  if (cached) {
    teksPtr = cached->teks;
    style = cached->style;
    w = cached->textWidth;
  } else {
    for (int i = 0; i < 143; i++) {
      uint8_t b = EEPROM.read(address + i);
      if (b == '\0' || b == 0xFF) {
        fallbackData[i] = '\0';
        break;
      }
      fallbackData[i] = (char)b;
    }
    fallbackData[143] = '\0';
    teksPtr = fallbackData;
    EEPROM.get(style_addr, style);
    if (style.color == 0xFFFF && style.font == 0xFF) { // Bawaan
      style.color = KUNING; style.font = 3; style.effect = 0; style.speed = 50;
      style.size = 1; style.flags = 0;
    }
  }
  if (style.size < 1 || style.size > 4) style.size = 1;

  const uint16_t W = Disp->width();
  const uint16_t H = Disp->height();
  Disp->setTextWrap(false);
  static const uint8_t kSiklusAuto[7] = {0, 1, 2, 3, 6, 8, 9};
  const uint8_t modeEfektif = (gDisplayMode == 5)
      ? kSiklusAuto[(millis() / 15000UL) % 7]
      : gDisplayMode;
  const bool modeRunningPenuh = (modeEfektif == 7);
  if (teksPtr[0] == '\0' && modeRunningPenuh) {
    if (DrawAdd != 1) {
      dwDone(DrawAdd);
      x = 0;
      return;
    }
    teksPtr = "MASJID AL-JANNAH";
  }
  const bool teksKosong = (teksPtr[0] == '\0');
  if (teksKosong) {
    dwDone(DrawAdd);
    x = 0;
  }

  // Hitung kemajuan animasi pesan sebelum menggambar tata letak mode aktif
  static uint32_t lastAnim;
  const uint8_t gayaEfektif =
      (modeEfektif == 1) ? SISI_BINGKAI_EMAS
                         : (modeEfektif == 3 ? SISI_KUFI_BIRU : SISI_ORGANIK_HIJAU);
  const int16_t margin = lebarMarginSisi(W, gayaEfektif, MASK_KEDUA);
  int16_t areaLeft = 0;
  int16_t areaRight = (int16_t)W;
  if ((modeEfektif == 0 || modeEfektif == 1 || modeEfektif == 3) && W >= 120) {
    areaLeft = margin;
    areaRight = (int16_t)W - margin;
  } else if (modeEfektif == 9 && W >= 180) {
    const int16_t m9 = lebarMarginSisi(W, SISI_ORGANIK_HIJAU, MASK_KEDUA);
    areaLeft = m9;
    areaRight = (int16_t)W - m9;
  } else if ((modeEfektif == 6 || modeEfektif == 8) && W >= 120) {
    areaLeft = (H >= 48) ? 56 : 45;
  } else if (modeRunningPenuh && (style.flags & 4) && W >= 16) {
    areaLeft = 2;
    areaRight = (int16_t)W - 2;
  }
  const int16_t areaW = max((int16_t)16, (int16_t)(areaRight - areaLeft));

  // Rasio 1:1 proporsional (tanpa setTextSize vertikal); skala 1..4 dibatasi sesuai tinggi zona
  const bool modeJamBesar = ((modeEfektif == 6 || modeEfektif == 8) && W >= 120);
  const uint8_t effFont = (modeEfektif == 2 && H <= 32 && W >= 120) ? 3 : style.font;
  int16_t bx = 0, by = -6;
  uint16_t th = 7;
  uint8_t effSz = max((uint8_t)1, min((uint8_t)4, style.size));
  const uint16_t hBatas = modeRunningPenuh ? H : ((H <= 32) ? ((modeEfektif == 2) ? 8 : 15) : 16);
  while (effSz > 1) {
    int16_t tx1, ty1;
    uint16_t twTest = 0, thTest = 0;
    pilihFontPesan(effFont, effSz);
    Disp->getTextBounds("AB", 0, 0, &tx1, &ty1, &twTest, &thTest);
    if (thTest <= hBatas) break;
    effSz--;
  }
  if (!teksKosong) {
    pilihFontPesan(effFont, effSz);
    Disp->getTextBounds(teksPtr, 0, 0, &bx, &by, &w, &th);
    if ((style.flags & 1) != 0) w += (uint16_t)strlen(teksPtr) * 2U;
  }

  int16_t cursorX = areaLeft;
  bool gambarTeks = !teksKosong;

  if (!teksKosong) {
    if (style.effect == 0 || (style.effect == 1 && (int16_t)w > areaW)) { // GESER (SCROLL) / teks panjang
      int fullWidth = (int)w + areaW;
      if ((millis() - lastAnim) > style.speed) {
        if (x < (uint32_t)fullWidth) { lastAnim = millis(); ++x; }
        else { dwDone(DrawAdd); x = 0; }
      }
      cursorX = areaRight - (int16_t)x;
    } else if (style.effect == 1) { // DIAM (STATIC)
      if (x == 0) x = millis();
      if (millis() - x > 5000) { dwDone(DrawAdd); x = 0; }
      cursorX = areaLeft + (areaW - (int16_t)w) / 2;
    } else if (style.effect == 3) { // BOLAK-BALIK (MARQUEE PING-PONG)
      const uint16_t jedaMs = max((uint16_t)25, (uint16_t)style.speed);
      const uint32_t durasi = ((int16_t)w <= areaW)
          ? 6000UL
          : (uint32_t)(((int)w - (int)areaW + 2) * 2 + 24) * (uint32_t)jedaMs;
      if (x == 0) x = millis();
      if (millis() - x > durasi) { dwDone(DrawAdd); x = 0; }
      cursorX = ((int16_t)w <= areaW)
                    ? (areaLeft + (areaW - (int16_t)w) / 2)
                    : (areaLeft - hitungGeserMarquee((int16_t)w, areaW, jedaMs));
    } else { // KEDIP (BLINK)
      if (x == 0) x = millis();
      if (millis() - x > 5000) { dwDone(DrawAdd); x = 0; }
      if ((millis() / 500) % 2 == 0) {
        cursorX = ((int16_t)w <= areaW)
                      ? (areaLeft + (areaW - (int16_t)w) / 2)
                      : (areaLeft - hitungGeserMarquee((int16_t)w, areaW, 55));
      } else {
        gambarTeks = false;
      }
    }
  }

  if (modeEfektif == 1) {
    gambarModeJamCountdown(W, H);
    uint16_t yTop = (H >= 48) ? (H - 13) : 18;
    Disp->fillRect(areaLeft, yTop, areaW, H - yTop, HITAM);
  } else if (modeEfektif == 2) {
    gambarModeMultiJadwal(W, H);
    uint16_t yTop = (H >= 48) ? (H - 11) : ((W >= 120) ? 24 : 19);
    Disp->fillRect(0, yTop, W, H - yTop, HITAM);
  } else if (modeEfektif == 3) {
    gambarModeMasjidKalender(W, H);
    if (H >= 48) {
      Disp->fillRect(areaLeft, H - 11, areaW, 11, HITAM);
    } else {
      gambarTeks = false;
    }
  } else if (modeEfektif == 4) {
    gambarModeMinimalisMalam(W, H);
    gambarTeks = false;
  } else if (modeEfektif == 6 || modeEfektif == 8) {
    if (W < 120) {
      gambarModeMinimalisMalam(W, H);
      gambarTeks = false;
    } else {
      if (modeEfektif == 8) {
        gambarModeKalenderHijriahJawa(W, H);
      } else {
        gambarModeJamBesarInfoTop(W, H);
      }
      uint16_t yTop = (H >= 48) ? (H - 16) : 17;
      Disp->fillRect(areaLeft, yTop, areaW, H - yTop, HITAM);
    }
  } else if (modeEfektif == 9) {
    const int16_t m9 = (W >= 180) ? lebarMarginSisi(W, SISI_ORGANIK_HIJAU, MASK_KEDUA) : 0;
    const int16_t cw9 = (int16_t)W - 2 * m9;
    const bool altJudul9 = ((millis() / 4000UL) & 1UL) != 0;
    const char *judul9 = altJudul9
                             ? "LAPORAN KEUANGAN"
                             : ((cw9 >= 120) ? "KAS & INFAQ MASJID" : "KAS MASJID");
    gambarDaftarBerlabel(
        W, H, m9, judul9, 1520, 1660, "Saldo : Rp 0 | Masuk : Rp 0",
        altJudul9 ? KUNING : CIAN, KUNING, HIJAU, true);
    if (H >= 48) {
      Disp->fillRect(areaLeft, H - 11, areaW, 11, HITAM);
    } else {
      gambarTeks = false;
    }
  } else if (modeRunningPenuh) {
    Disp->fillScreen(HITAM);
  } else {
    if (W < 120) {
      if (H < 48) {
        Animasi_tanggal();
        Disp->fillRect(0, 0, W, 16, HITAM);
      } else {
        Disp->fillRect(0, 0, W, 16, HITAM);
        Disp->fillRect(0, 16, W, H - 16, HITAM);
        gambarHeaderModeKlasikLebar(W);
      }
      JamBesar();
    } else {
      gambarModeKaligrafiJadwal(W, H);
      uint16_t yTop = (H >= 48) ? (H - 13) : 17;
      Disp->fillRect(areaLeft, yTop, areaW, H - yTop, HITAM);
    }
  }

  if (gambarTeks) {
    pilihFontPesan(effFont, effSz);
    int16_t yBase = (int16_t)(H - 1);
    if (modeRunningPenuh) {
      yBase = (th > 0) ? (int16_t)(((int)H - (int)th) / 2 - by) : (int16_t)(H / 2 + 6);
    } else if (H <= 32) {
      if (modeEfektif == 2 && W >= 120) {
        yBase = 30; // Baris teks 24..30 tepat di bawah garis y=23
      } else if (W >= 120 && th > 0) {
        const int16_t yZone = (modeEfektif == 6 || modeEfektif == 8) ? 17 : ((modeEfektif == 1) ? 18 : 17);
        const int16_t hZone = (int16_t)H - yZone;
        yBase = yZone + (int16_t)(((int)hZone - (int)th) / 2 - by);
      } else {
        yBase = 28;
      }
    }
    const uint16_t clrSolid =
        (!modeRunningPenuh && (modeEfektif <= 1 || modeEfektif == 6 || modeEfektif == 8) && style.color == KUNING)
            ? CIAN
            : style.color;
    cetakTeksGaya(cursorX, yBase, teksPtr, style, clrSolid);
    if (effSz != 1) Disp->setTextSize(1);
  }
  if (modeEfektif == 0) {
    if (W < 120) {
      jadwalSholat();
    } else {
      gambarKaligrafiSisi(W, H, SISI_ORGANIK_HIJAU, MASK_KEDUA);
    }
  } else if (modeEfektif == 1) {
    gambarKaligrafiSisi(W, H, SISI_BINGKAI_EMAS, MASK_KEDUA);
  } else if (modeEfektif == 3) {
    gambarKaligrafiSisi(W, H, SISI_KUFI_BIRU, MASK_KEDUA);
  } else if ((modeEfektif == 6 || modeEfektif == 8) && W >= 120) {
    gambarJamBesarPenuh(W, H);
  } else if (modeEfektif == 9 && W >= 180) {
    gambarKaligrafiSisi(W, H, SISI_ORGANIK_HIJAU, MASK_KEDUA);
  } else if (modeRunningPenuh && (style.flags & 4) && W >= 16) {
    Disp->fillRect(0, 0, 2, H, HITAM);
    Disp->fillRect((int16_t)W - 2, 0, 2, H, HITAM);
    const uint16_t clrBatas = (style.flags & 2)
        ? warnaPelangi565((uint8_t)((millis() / 25UL) & 0xFF))
        : style.color;
    Disp->drawRect(0, 0, W, H, clrBatas);
    // Sorot sudut menyala bergantian agar bingkai Mode 7 tampak hidup
    const uint16_t clrSudut = ((millis() / 350UL) & 1UL) ? PUTIH : KUNING;
    const int16_t lenS = min((int16_t)6, (int16_t)(W / 8));
    Disp->drawFastHLine(0, 0, lenS, clrSudut);
    Disp->drawFastHLine((int16_t)W - lenS, 0, lenS, clrSudut);
    Disp->drawFastHLine(0, (int16_t)H - 1, lenS, clrSudut);
    Disp->drawFastHLine((int16_t)W - lenS, (int16_t)H - 1, lenS, clrSudut);
  }
}

// Helper bersama untuk tata letak Strip 3 (Adzan) & Strip 4 (Menuju Iqomah)
static void gambarLayarEventMuadzin(
    const char *angkaAtas, const char *labelBawah, uint8_t gayaSisi, bool tampilBawah,
    uint16_t warnaTitik = MERAH) {
  const uint16_t W = Disp->width();
  const uint16_t H = Disp->height();
  Disp->fillScreen(HITAM);
  const bool duaSisi = (W >= 180);
  const uint8_t maskSisi = (W >= 120) ? (duaSisi ? MASK_KEDUA : MASK_KANAN) : 0;
  const int16_t marginSisi = lebarMarginSisi(W, gayaSisi, maskSisi);
  const int16_t marginL = duaSisi ? marginSisi : 0; // P5 128px pakai sisi kanan agar teks 82px utuh
  const int16_t ix = marginL + 2;
  const int16_t iy = (H > 20) ? (int16_t)((H - 20) / 2) : 0;

  const int16_t cxStart = ix + 22;
  const int16_t marginR = (W >= 120) ? marginSisi : 0;
  const int16_t cw = (int16_t)max(24, (int)W - marginR - cxStart);

  int16_t x1, y1;
  uint16_t tw = 0, th = 0;
  if (cw >= 42 && H >= 30) {
    Disp->setFont(&Angka_6x15);
  } else {
    Disp->setFont(&Font5x78pt7b);
  }
  Disp->setTextSize(1);
  Disp->getTextBounds(angkaAtas, 0, 0, &x1, &y1, &tw, &th);
  Disp->setCursor(cxStart + (int16_t)max(0, ((int)cw - (int)tw) / 2), (H >= 32) ? 16 : 12);
  for (const char *p = angkaAtas; *p != '\0'; ++p) {
    Disp->setTextColor((*p == ':') ? warnaTitik : MERAH);
    Disp->print(*p);
  }

  if (tampilBawah) {
    Disp->setFont(&Font5x78pt7b);
    Disp->getTextBounds(labelBawah, 0, 0, &x1, &y1, &tw, &th);
    int16_t lx = ((int16_t)tw <= cw)
                     ? (cxStart + (cw - (int16_t)tw) / 2)
                     : (cxStart - hitungGeserMarquee((int16_t)tw, cw, 65));
    Disp->setTextColor(PUTIH);
    Disp->setCursor(lx, H - 3);
    Disp->print(labelBawah);
  }
  // Masker ikon kiri digambar belakangan agar teks geser panjang terpotong rapi di cxStart
  Disp->fillRect(0, 0, cxStart - 1, H, HITAM);
  gambarIkonMuadzin(ix, iy);
  gambarKaligrafiSisi(W, H, gayaSisi, maskSisi);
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
  const uint16_t warna = (slotSholat && slotSholat->style.color != KUNING)
                             ? slotSholat->style.color
                             : CIAN;
  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(2);
  Disp->setTextColor(warna);
  int16_t x1, y1;
  uint16_t tw = 0, th = 0;
  Disp->getTextBounds(teksShaf, 0, 0, &x1, &y1, &tw, &th);
  const int16_t yPos = (int16_t)(H / 2 + 6);
  if ((int16_t)tw <= (int16_t)W) {
    Disp->setCursor(((int16_t)W - (int16_t)tw) / 2, yPos);
  } else {
    if ((Tmr - animMs) > 35UL) {
      animMs = Tmr;
      scrollPos++;
      if (scrollPos > (int16_t)(tw + W)) scrollPos = 0;
    }
    Disp->setCursor((int16_t)W - scrollPos, yPos);
  }
  Disp->print(teksShaf);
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

void drawAzzan(int DrawAdd) {
  if (!dwDo(DrawAdd))
    return;
  const uint16_t ct_limit = 180; // Batas durasi tampilan adzan 180 detik (genap)
  static uint16_t ct;
  static uint32_t lsRn;
  uint32_t Tmr = millis();

  if ((Tmr - lsRn) > 1000 && ct <= ct_limit) {
    lsRn = Tmr;
    ct++;
  }
  if (ACTIVE_PIN.BUZZ != -1) {
    const bool nyala = ((ct % 2) == 0) && (ct <= 20);
    digitalWrite(ACTIVE_PIN.BUZZ, nyala ? ACTIVE_PIN.BUZZ_ON : ACTIVE_PIN.BUZZ_OFF);
  }

  char jamBuf[8], labelBuf[20];
  snprintf(jamBuf, sizeof(jamBuf), "%02u:%02u", now.Hour() % 100, now.Minute() % 100);
  snprintf(labelBuf, sizeof(labelBuf), "ADZAN %s", jumat ? "JUM'AT" : sholatN(SholatNow));
  gambarLayarEventMuadzin(jamBuf, labelBuf, SISI_KUFI_BIRU, (ct % 2) == 0);

  // Picu audio adzan sekali pada awal siklus tampilan adzan
  if (ct == 1) {
    const int8_t pIdx = sholatKeIndeksAudio(SholatNow);
    if (pIdx != -1 && PrmAudio.prayers[pIdx].a_en == 1 && PrmAudio.prayers[pIdx].a_trk > 0) {
      myDFPlayer.play(PrmAudio.prayers[pIdx].a_trk);
      if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, HIGH);
    }
  }

  if ((Tmr - lsRn) > 500 && ct > ct_limit) {
    dwDone(DrawAdd);
    ct = 0;
    if (ACTIVE_PIN.BUZZ != -1) digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
  }
}

void drawIqomah1(int DrawAdd) // Hitung mundur iqomah (menit)
{
  if (!dwDo(DrawAdd))
    return;

  static uint32_t lsRn;
  uint32_t Tmr = millis();
  static int ct;
  const int cn_l = (Iqomah[SholatNow] * 60);

  if ((Tmr - lsRn) > 1000 && ct <= cn_l) {
    lsRn = Tmr;
    if (ct > (cn_l - 2) && ACTIVE_PIN.BUZZ != -1) {
      digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON);
    }
    ct++;
  }

  int sisa = max(0, cn_l - ct);
  char cdBuf[8];
  snprintf(cdBuf, sizeof(cdBuf), "%02d:%02d", sisa / 60, sisa % 60);
  gambarLayarEventMuadzin(cdBuf, "MENUJU IQOMAH", SISI_ORGANIK_HIJAU, true, CIAN);

  if (ct > cn_l) {
    dwDone(DrawAdd);
    ct = 0;
    if (ACTIVE_PIN.BUZZ != -1) digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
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
  char out[24];
  char thnH[8];
  uint8_t blnH = (tanggalHijriah.bulan >= 1 && tanggalHijriah.bulan <= 12)
                     ? tanggalHijriah.bulan
                     : 1;
  sprintf(out, "%02d %s", tanggalHijriah.tanggal,
          namaBulanHijriah[blnH - 1]);
  sprintf(thnH, "%04dH", tanggalHijriah.tahun);
  // sprintf(hari,"%s %s %02d - %02d - %04d
  // ",weekDay[now.DayOfWeek()],namaHariPasaran[tanggalJawa.pasaran],now.Day(),now.Month(),now.Year());
  // String Hari = hari;
  if ((millis() - mT) > 30) {
    if (x == 0 and y < 8) {
      mT = millis();
      y++;
    }
  }
  if ((millis() - mT) > 3000 and y == 8) {
    x = 1;
  }
  if (x == 1 and y >= 8) {
    mT = millis();
    y++;
  }
  if ((millis() - mT) < 5000 and x == 1 and y == 32) {
    j++;
    y = 0;
  }
  if (y == 0 and x == 1) {
    x = 0;
  }
  Disp->setFont(&Font5x78pt7b);

  if (j >= 4) {
    j = 0;
  }

  if (j == 0) {
    uint8_t hIdx = (now.DayOfWeek() <= 6) ? now.DayOfWeek() : 0;
    uint8_t pIdx = (tanggalJawa.pasaran <= 4) ? tanggalJawa.pasaran : 0;
    Disp->setCursor(0, 30 - y);
    Disp->setTextColor(CIAN);
    Disp->print(weekDay[hIdx]);
    Disp->print(".");
    Disp->print(namaHariPasaran[pIdx]);
  }
  if (j == 1) {
    Disp->setCursor(3, 30 - y);
    Disp->setTextColor(PINK);
    Disp->print(now.Day());
    Disp->print("-");
    Disp->print(now.Month());
    Disp->print("-");
    Disp->print(now.Year());
  }

  if (j == 2) {
    Disp->setCursor(0, 30 - y);
    Disp->setTextColor(HIJAU);
    Disp->print(out);
  }

  if (j == 3) {
    Disp->setCursor(16, 30 - y);
    Disp->setTextColor(BIRU);
    Disp->print(thnH);
  }
}

static int8_t sholatKeIndeksAudio(int8_t sholatNow) {
  static const int8_t kMap[8] = {-1, 0, -1, -1, 1, 2, 3, 4};
  return (sholatNow >= 0 && sholatNow < 8) ? kMap[sholatNow] : -1;
}

static void jalankanAudioPraAdzan(int DrawAdd, bool adalahTarkhim, bool &started) {
  if (!dwDo(DrawAdd)) return;
  const int8_t pIdx = sholatKeIndeksAudio(SholatNow);
  if (pIdx == -1) {
    dwDone(DrawAdd);
    return;
  }
  const uint8_t en = adalahTarkhim ? PrmAudio.prayers[pIdx].t_en : PrmAudio.prayers[pIdx].q_en;
  const uint8_t trk = adalahTarkhim ? PrmAudio.prayers[pIdx].t_trk : PrmAudio.prayers[pIdx].q_trk;
  if (en == 0 || trk == 0) {
    dwDone(DrawAdd);
    return;
  }
  if (!started) {
    myDFPlayer.play(trk);
    if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, HIGH);
    started = true;
  }
  if (myDFPlayer.available() && myDFPlayer.readType() == DFPlayerPlayFinished) {
    if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, LOW);
    started = false;
    dwDone(DrawAdd);
  }
}

void drawQori(int DrawAdd) {
  static bool started = false;
  jalankanAudioPraAdzan(DrawAdd, false, started);
}

void drawTarkhim(int DrawAdd) {
  static bool started = false;
  jalankanAudioPraAdzan(DrawAdd, true, started);
}

void check_azzan() {
  SholatNow = -1;
  for (int i = 0; i <= 7; i++) {

    if (i != 0 and i != 2 and i != 3) // bukan terbit dan bukan dhuha
    {
      if (floatnow >= sholatT[i]) {
        SholatNow = i;
        if (!azzan and (floatnow > sholatT[i]) and
            (floatnow < (sholatT[i] + 0.03))) {
          if (daynow == 6 and SholatNow == 4 and Prm.MT == 1) {
            jumat = true;
          }
          azzan = true;
          RunSel = 105; // Mulai dari audio Qori
        }
      }
    }
  }
}
