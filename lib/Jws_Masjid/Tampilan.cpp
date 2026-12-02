#include <Definition.h>
#include <ESP32-HUB75-MatrixPanel-I2S-DMA.h>
#include <PRayer.h>
#include <RtcDS3231.h>
#include <Tampilan.h>

// Cache RAM untuk 6 slot pesan EEPROM agar loop render bebas pembacaan EEPROM berulang
struct SlotTampilanCache {
  int address;
  char teks[144];
  MessageStyle style;
  uint16_t textWidth;
  bool valid;
};

static SlotTampilanCache gCachePesan[6] = {
    {550, "", {}, 0, false},
    {100, "", {}, 0, false},
    {250, "", {}, 0, false},
    {400, "", {}, 0, false},
    {630, "", {}, 0, false},
    {710, "", {}, 0, false},
};

static uint8_t gDisplayMode = 0;

uint8_t getDisplayMode() {
  return gDisplayMode;
}

void setDisplayMode(uint8_t mode) {
  gDisplayMode = (mode <= 5) ? mode : 0;
}

enum GayaKaligrafiSisi : uint8_t {
  SISI_ORGANIK_HIJAU = 0,
  SISI_BINGKAI_EMAS = 1,
  SISI_KUFI_BIRU = 2,
};

// Sprite PROGMEM ringkas (total < 250 byte) agar pemakaian Flash <= 90%
static const uint8_t PROGMEM kBmpAllahOrg[54] = {
    0x00, 0x60, 0x00, 0x00, 0xF0, 0x30, 0x00, 0x60, 0x70, 0x00, 0x00, 0x30,
    0x04, 0x30, 0x30, 0x0E, 0x33, 0x30, 0x04, 0x33, 0x30, 0x00, 0x33, 0x30,
    0x3C, 0x33, 0x30, 0x66, 0x33, 0x30, 0x66, 0x33, 0x30, 0x66, 0x33, 0x30,
    0x66, 0x33, 0x30, 0x3E, 0x33, 0x30, 0x06, 0x33, 0x30, 0x06, 0x33, 0x30,
    0x07, 0xFF, 0xF0, 0x03, 0xFF, 0xE0,
};

static const uint8_t PROGMEM kBmpMuhOrg[54] = {
    0x00, 0x70, 0x00, 0x00, 0xD8, 0x00, 0x00, 0x20, 0x00, 0x07, 0x03, 0xC0,
    0x0D, 0x86, 0x60, 0x00, 0x0C, 0x30, 0x3C, 0x0C, 0x30, 0x66, 0x07, 0xE0,
    0x66, 0x00, 0x60, 0x3E, 0x00, 0x60, 0x06, 0x07, 0xE0, 0x0C, 0x0C, 0x30,
    0x18, 0x18, 0x30, 0x3F, 0xEC, 0x70, 0x3F, 0xC7, 0xE0, 0x00, 0x00, 0x00,
    0x38, 0x01, 0xC0, 0x7C, 0x03, 0xE0,
};

static const uint8_t PROGMEM kBmpAllahKufi[54] = {
    0xEE, 0xEE, 0xC0, 0xAA, 0xAA, 0xC0, 0xAA, 0xAA, 0xC0, 0xAE, 0xAA, 0xC0,
    0xA0, 0xAA, 0xC0, 0xBF, 0xAA, 0xC0, 0x80, 0x2A, 0xC0, 0xBF, 0xAA, 0xC0,
    0xA0, 0xAA, 0xC0, 0xAE, 0xAA, 0xC0, 0xAA, 0xAA, 0xC0, 0xAA, 0xAA, 0xC0,
    0xAA, 0xAA, 0xC0, 0xAA, 0xBA, 0xC0, 0xAA, 0x80, 0xC0, 0xAB, 0xFF, 0xC0,
    0xA8, 0x00, 0x00, 0xBF, 0xFF, 0xC0,
};

static const uint8_t PROGMEM kBmpMuhKufi[54] = {
    0xFF, 0x3F, 0xC0, 0x81, 0x20, 0x40, 0xBD, 0x2F, 0x40, 0xA5, 0x29, 0x40,
    0xA7, 0xE9, 0x40, 0xA0, 0x01, 0x40, 0xBF, 0xFD, 0x40, 0xA0, 0x05, 0x40,
    0xAF, 0xF5, 0x40, 0xA8, 0x15, 0x40, 0xAB, 0xD5, 0x40, 0xAA, 0x55, 0x40,
    0xAE, 0x57, 0x40, 0xA0, 0x50, 0x40, 0xBF, 0xDF, 0xC0, 0x80, 0x40, 0x00,
    0xBF, 0xFF, 0xC0, 0x00, 0x00, 0x00,
};

static const uint8_t PROGMEM kBmpMuadzin[32] = {
    0x00, 0x00, 0x03, 0xC0, 0x07, 0xE0, 0x07, 0xE0,
    0x03, 0xC0, 0x21, 0x80, 0x33, 0xE0, 0x1F, 0xE0,
    0x0D, 0xE0, 0x09, 0xF0, 0x09, 0xF0, 0x09, 0xF0,
    0x09, 0xF0, 0x1D, 0xF0, 0x00, 0x00, 0x00, 0x00,
};

static int16_t lebarMarginSisi(uint16_t W) {
  return (W >= 120) ? 22 : 0;
}

static void gambarKaligrafiSisi(uint16_t W, uint16_t H, uint8_t gaya) {
  const int16_t margin = lebarMarginSisi(W);
  if (margin == 0) return;

  // Masker sisi kiri & kanan agar teks berjalan terpotong rapi di tepi kaligrafi
  Disp->fillRect(0, 0, margin, H, HITAM);
  Disp->fillRect(W - margin, 0, margin, H, HITAM);

  const int16_t yTop = (H > 22) ? (int16_t)((H - 22) / 2) : 0;
  const int16_t xSisi[2] = {0, (int16_t)(W - 22)};

  for (int i = 0; i < 2; i++) {
    const int16_t sx = xSisi[i];
    const uint8_t *bmpOrg = (i == 0) ? kBmpMuhOrg : kBmpAllahOrg;
    const uint8_t *bmpKufi = (i == 0) ? kBmpMuhKufi : kBmpAllahKufi;
    if (gaya == SISI_BINGKAI_EMAS) {
      Disp->drawRect(sx, yTop, 22, 22, KUNING);
      Disp->drawLine(sx + 10, yTop, sx + 21, yTop + 10, KUNING);
      Disp->drawLine(sx + 21, yTop + 11, sx + 10, yTop + 21, KUNING);
      Disp->drawLine(sx + 10, yTop + 21, sx, yTop + 11, KUNING);
      Disp->drawLine(sx, yTop + 10, sx + 10, yTop, KUNING);
      Disp->drawBitmap(sx, yTop + 2, bmpOrg, 22, 18, KUNING);
    } else if (gaya == SISI_KUFI_BIRU) {
      Disp->drawRect(sx, yTop, 22, 22, BIRU);
      Disp->drawRect(sx + 1, yTop + 1, 20, 20, CIAN);
      Disp->drawBitmap(sx + 2, yTop + 2, bmpKufi, 18, 18, PUTIH);
    } else {
      Disp->drawBitmap(sx, yTop + 2, bmpOrg, 22, 18, HIJAU);
    }
  }
}

static void gambarIkonMuadzin(int16_t x, int16_t y) {
  Disp->fillRoundRect(x, y, 20, 20, 4, HIJAU);
  Disp->drawBitmap(x + 2, y + 2, kBmpMuadzin, 16, 16, HITAM);
}

static void gambarJamMerah(int16_t xLeft, uint8_t hh, uint8_t mm, bool kedipDetik) {
  char jam[3], menit[3];
  snprintf(jam, sizeof(jam), "%02u", hh % 100);
  snprintf(menit, sizeof(menit), "%02u", mm % 100);

  const uint16_t warnaTitik = (kedipDetik && (now.Second() % 2 == 0)) ? HITAM : MERAH;
  Disp->fillRect(xLeft + 14, 3, 3, 9, HITAM);
  Disp->drawCircle(xLeft + 15, 4, 1, warnaTitik);
  Disp->drawCircle(xLeft + 15, 10, 1, warnaTitik);

  Disp->setFont(&Angka_6x15);
  Disp->setTextSize(1);
  Disp->setTextColor(MERAH);
  Disp->setCursor(xLeft, 16);
  Disp->print(jam);
  Disp->setCursor(xLeft + 18, 16);
  Disp->print(menit);
}

static void pilihFontPesan(uint8_t fontId, uint8_t sz) {
  if (fontId == 0) Disp->setFont(&Tahoma5pt7b);
  else if (fontId == 1) Disp->setFont(&Tahoma8pt7b);
  else if (fontId == 2) Disp->setFont(&Digital4x78pt7b);
  else Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(sz > 0 ? sz : 1);
}

static void formatJamSholat(float stime, char *buf, size_t len) {
  if (stime <= 0.0f) {
    snprintf(buf, len, "--:--");
    return;
  }
  uint8_t shour = (uint8_t)floor(stime);
  uint8_t sminute = (uint8_t)floor((stime - (float)shour) * 60.0f);
  snprintf(buf, len, "%02d:%02d", shour % 24, sminute % 60);
}

static uint8_t cariJadwalBerikutnya(
    char *namaOut, size_t namaSz, char *jamOut, size_t jamSz, char *sisaOut, size_t sisaSz) {
  static const uint8_t kIdxWajib[5] = {1, 4, 5, 6, 7};
  static const char *kNamaPendek[5] = {"SBH", "DZH", "ASH", "MGB", "ISY"};
  const int32_t sekarangDet = (int32_t)jame * 3600L + (int32_t)menite * 60L + (int32_t)detike;

  int ketemuPos = -1;
  int32_t targetDet = 0;
  for (int i = 0; i < 5; i++) {
    uint8_t idx = kIdxWajib[i];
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
    int32_t subuhDet = (int32_t)lroundf(sholatT[kIdxWajib[0]] * 3600.0f);
    sisaDet = (86400L - sekarangDet) + subuhDet;
  } else {
    sisaDet = targetDet - sekarangDet;
  }
  if (sisaDet < 0) sisaDet = 0;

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

// Mode 0: Kaligrafi Hijau + Jam Merah + Kolom Jadwal Sholat + Garis Biru (Strip 1)
static void gambarModeKaligrafiJadwal(uint16_t W, uint16_t H) {
  const int16_t margin = lebarMarginSisi(W);
  const uint16_t zonaAtasH = (H >= 48) ? (H - 14) : 17;
  Disp->fillRect(margin, 0, W - 2 * margin, zonaAtasH + 1, HITAM);

  gambarJamMerah(margin + 1, now.Hour(), now.Minute(), true);

  const int16_t jx = margin + 35;
  const int16_t jw = (int16_t)W - margin - jx;
  static const char *const kPendek[8] = {"IMS", "SBH", "", "", "DZH", "ASH", "MGB", "ISY"};
  const char *const kJam[8] = {imsak, subuh, "", "", duhur, asar, magrib, isya};

  Disp->setFont(&Digital4x78pt7b);
  Disp->setTextSize(1);
  if (jw >= 104) {
    // Panel lebar (>= 192px): tampilkan 4 kolom jadwal sekaligus seperti foto Strip 1
    const uint8_t startIdx = (jame >= 6) ? 1 : 0;
    static const uint8_t kSet[2][4] = {{1, 4, 5, 6}, {4, 5, 6, 7}};
    const int16_t colW = jw / 4;
    for (int k = 0; k < 4; k++) {
      uint8_t idx = kSet[startIdx][k];
      int16_t cx = jx + k * colW;
      const char *lbl = (colW >= 34) ? namaPenuhUntukIdx(idx) : kPendek[idx];
      Disp->setTextColor(HIJAU);
      Disp->setCursor(cx, 7);
      Disp->print(lbl);
      Disp->setTextColor(PINK);
      Disp->setCursor(cx, 15);
      Disp->print(kJam[idx]);
    }
  } else {
    // Panel 128px: tampilkan 2 kolom per siklus bergantian agar bebas tumpang tindih
    static const uint8_t kPasang[3][2] = {{1, 4}, {5, 6}, {7, 0}};
    uint8_t grp = (uint8_t)((millis() / 3500UL) % 3);
    const int16_t colW = (jw >= 44) ? (jw / 2) : jw;
    const int nCol = (jw >= 44) ? 2 : 1;
    for (int k = 0; k < nCol; k++) {
      uint8_t idx = kPasang[grp][k];
      int16_t cx = jx + k * colW;
      Disp->setTextColor(HIJAU);
      Disp->setCursor(cx, 7);
      Disp->print(kPendek[idx]);
      Disp->setTextColor(PINK);
      Disp->setCursor(cx, 15);
      Disp->print(kJam[idx]);
    }
  }
  Disp->drawFastHLine(margin, zonaAtasH, W - 2 * margin, BIRU);
}

// Mode 1: Kaligrafi Bingkai Emas + Jam Merah + Nama & Jam Sholat Berikutnya (Strip 2)
static void gambarModeJamCountdown(uint16_t W, uint16_t H) {
  const int16_t margin = lebarMarginSisi(W);
  const uint16_t zonaAtasH = (H >= 48) ? (H - 14) : 17;
  Disp->fillRect(margin, 0, W - 2 * margin, zonaAtasH + 1, HITAM);
  gambarJamMerah(margin + 1, now.Hour(), now.Minute(), true);

  char namaS[6], jamS[8], sisaS[12];
  uint8_t nextIdx = cariJadwalBerikutnya(namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS));
  const char *namaPenuh = namaPenuhUntukIdx(nextIdx);

  const int16_t sx = margin + 35;
  const int16_t sw = (int16_t)W - margin - sx;
  Disp->setTextSize(1);

  if (sw >= 72) {
    // Panel lebar: NAMA SHOLAT hijau + JAM magenta sejajar horizontal (seperti Strip 2)
    Disp->setFont(&Font5x78pt7b);
    char gabungan[20];
    snprintf(gabungan, sizeof(gabungan), "%s %s", namaPenuh, jamS);
    int16_t gx = sx + max(0, (sw - (int16_t)(strlen(gabungan) * 6)) / 2);
    Disp->setTextColor(HIJAU);
    Disp->setCursor(gx, 12);
    Disp->print(namaPenuh);
    Disp->print(' ');
    Disp->setTextColor(PINK);
    Disp->print(jamS);
  } else {
    // Panel 128px / 64px: susun 2 baris rapi (nama hijau atas, jam/countdown bawah)
    Disp->setFont(&Digital4x78pt7b);
    const char *lbl = (sw >= 34) ? namaPenuh : namaS;
    int16_t lx = sx + max(0, (sw - (int16_t)(strlen(lbl) * 5)) / 2);
    Disp->setTextColor(HIJAU);
    Disp->setCursor(lx, 7);
    Disp->print(lbl);

    bool tampilJam = ((millis() / 3500UL) % 2) == 0;
    const char *baris2 = tampilJam ? jamS : sisaS;
    int16_t bx = sx + max(0, (sw - (int16_t)(strlen(baris2) * 5)) / 2);
    Disp->setTextColor(tampilJam ? PINK : KUNING);
    Disp->setCursor(bx, 15);
    Disp->print(baris2);
  }
  Disp->drawFastHLine(margin, zonaAtasH, W - 2 * margin, BIRU);
}

static void gambarModeMultiJadwal(uint16_t W, uint16_t H) {
  uint16_t batasBawah = (H >= 48) ? (H - 12) : (H - 10);
  Disp->fillRect(0, 0, W, batasBawah, HITAM);

  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  char jamStr[10];
  snprintf(jamStr, sizeof(jamStr), "%02d:%02d:%02d", now.Hour(), now.Minute(), now.Second());
  Disp->setTextColor(KUNING);
  Disp->setCursor(2, 7);
  Disp->print(jamStr);

  char namaS[6], jamS[8], sisaS[12];
  uint8_t nextIdx = cariJadwalBerikutnya(namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS));
  if (W >= 96) {
    char infoAtas[18];
    snprintf(infoAtas, sizeof(infoAtas), "NEXT %s %s", namaS, jamS);
    int16_t kx = (int16_t)W - (int16_t)(strlen(infoAtas) * 6) - 2;
    if (kx < 54) kx = 54;
    Disp->setTextColor(HIJAU);
    Disp->setCursor(kx, 7);
    Disp->print(infoAtas);
  }
  Disp->drawFastHLine(0, 9, W, BIRU);

  if (W >= 120) {
    if (H >= 48) {
      gambarSatuKolomJadwal(2, 17, "SBH", subuh, nextIdx == 1);
      gambarSatuKolomJadwal(45, 17, "DZH", duhur, nextIdx == 4);
      gambarSatuKolomJadwal(88, 17, "ASH", asar, nextIdx == 5);
      gambarSatuKolomJadwal(2, 35, "MGB", magrib, nextIdx == 6);
      gambarSatuKolomJadwal(45, 35, "ISY", isya, nextIdx == 7);
      gambarSatuKolomJadwal(88, 35, "IMS", imsak, false);
    } else {
      static const uint8_t kPasang[3][2] = {{1, 4}, {5, 6}, {7, 0}};
      static const char *kLabel[8] = {"IMS", "SBH", "", "", "DZH", "ASH", "MGB", "ISY"};
      const char *kJam[8] = {imsak, subuh, "", "", duhur, asar, magrib, isya};
      uint8_t grp = (uint8_t)((millis() / 3500UL) % 3);
      for (int k = 0; k < 2; k++) {
        uint8_t idx = kPasang[grp][k];
        bool isNext = (idx == nextIdx);
        char item[14];
        snprintf(item, sizeof(item), "%s %s", (idx == 4 && (daynow == 5 || harie == 5)) ? "JMT" : kLabel[idx], kJam[idx]);
        Disp->setTextColor(isNext ? HIJAU : (k == 0 ? PUTIH : CIAN));
        Disp->setCursor(k == 0 ? 4 : (int16_t)(W / 2 + 2), 19);
        Disp->print(item);
      }
    }
  } else {
    static const uint8_t kIdx[6] = {1, 4, 5, 6, 7, 0};
    static const char *kNama6[6] = {"SBH", "DZH", "ASH", "MGB", "ISY", "IMS"};
    const char *kJam6[6] = {subuh, duhur, asar, magrib, isya, imsak};
    uint8_t slot = (uint8_t)((millis() / 2500UL) % 6);
    Disp->setTextColor((kIdx[slot] == nextIdx) ? HIJAU : PUTIH);
    char satu[14];
    snprintf(satu, sizeof(satu), "%s %s", kNama6[slot], kJam6[slot]);
    Disp->setCursor(3, 19);
    Disp->print(satu);
  }
  Disp->drawFastHLine(0, batasBawah - 1, W, BIRU);
}

static SlotTampilanCache *ambilCacheSlot(int address, int style_addr);

static void gambarBarisPetugas(int16_t cx, int16_t cw, int16_t y, const char *entri) {
  const char *titik = strchr(entri, ':');
  Disp->setFont(&Digital4x78pt7b);
  Disp->setTextSize(1);
  int16_t x1, y1;
  uint16_t tw = 0, th = 0;
  Disp->getTextBounds(entri, 0, 0, &x1, &y1, &tw, &th);
  int16_t startX = cx + ((int16_t)tw <= cw ? (cw - (int16_t)tw) / 2 : 0);
  Disp->setCursor(startX, y);
  if (titik) {
    Disp->setTextColor(KUNING);
    for (const char *p = entri; p <= titik; ++p) Disp->print(*p);
    Disp->setTextColor(PINK);
    Disp->print(titik + 1);
  } else {
    Disp->setTextColor(KUNING);
    Disp->print(entri);
  }
}

// Mode 3: Kufi Biru-Putih + Petugas Sholat Jum'at (Strip 6 pada foto)
static void gambarModeMasjidKalender(uint16_t W, uint16_t H) {
  const int16_t margin = lebarMarginSisi(W);
  const int16_t cw = (int16_t)W - 2 * margin;
  Disp->fillRect(margin, 0, cw, (H >= 48) ? (H - 12) : H, HITAM);

  Disp->setFont(&Digital4x78pt7b);
  Disp->setTextSize(1);
  const char *judul = (cw >= 110) ? "PETUGAS SHOLAT JUM'AT" : "PETUGAS JUM'AT";
  int16_t x1, y1;
  uint16_t jw = 0, jh = 0;
  Disp->getTextBounds(judul, 0, 0, &x1, &y1, &jw, &jh);
  Disp->setTextColor(CIAN);
  Disp->setCursor(margin + max(0, (cw - (int16_t)jw) / 2), 7);
  Disp->print(judul);

  SlotTampilanCache *slotJumat = ambilCacheSlot(710, 780);
  const char *sumber = (slotJumat && slotJumat->teks[0] != '\0')
                           ? slotJumat->teks
                           : "Khatib : USTADZ | Imam : USTADZ";
  char salin[72];
  snprintf(salin, sizeof(salin), "%s", sumber);

  // Pecah baris berdasarkan '|' atau ';' tanpa tarik strtok dari libc
  char *segmen[4];
  int nSeg = 0;
  char *cur = salin;
  while (*cur != '\0' && nSeg < 4) {
    while (*cur == ' ' || *cur == '|' || *cur == ';') cur++;
    if (*cur == '\0') break;
    segmen[nSeg++] = cur;
    while (*cur != '\0' && *cur != '|' && *cur != ';') cur++;
    if (*cur != '\0') *cur++ = '\0';
  }
  if (nSeg == 0) {
    segmen[0] = salin;
    nSeg = 1;
  }
  const int baseIdx = (nSeg > 2) ? (int)((millis() / 3500UL) % nSeg) : 0;
  gambarBarisPetugas(margin, cw, 17, segmen[baseIdx]);
  if (nSeg >= 2) {
    gambarBarisPetugas(margin, cw, 27, segmen[(baseIdx + 1) % nSeg]);
  } else {
    SlotTampilanCache *slotMasjid = ambilCacheSlot(550, 620);
    const char *masjidStr =
        (slotMasjid && slotMasjid->teks[0] != '\0') ? slotMasjid->teks : HIJRIAH_STR;
    gambarBarisPetugas(margin, cw, 27, masjidStr);
  }
}

static void gambarModeMinimalisMalam(uint16_t W, uint16_t H) {
  Disp->fillScreen(HITAM);
  JamBesar();
  char namaS[6], jamS[8], sisaS[12];
  cariJadwalBerikutnya(namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS));
  uint16_t hijauRedup = Disp->color565(0, 150, 75);
  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  Disp->setTextColor(hijauRedup);
  if (W >= 112) {
    char baris[22];
    snprintf(baris, sizeof(baris), "%s %s %s", namaS, jamS, sisaS);
    Disp->setCursor(38, 13);
    Disp->print(baris);
    Disp->setTextColor(ABU);
    Disp->setCursor(2, H - 3);
    Disp->print(HIJRIAH_STR);
  } else {
    char baris[12];
    snprintf(baris, sizeof(baris), "%s %s", namaS, jamS);
    Disp->setCursor(2, H - 3);
    Disp->print(baris);
  }
}

void segarkanCacheTampilan() {
  for (int i = 0; i < 6; i++) {
    gCachePesan[i].valid = false;
  }
}

static SlotTampilanCache *ambilCacheSlot(int address, int style_addr) {
  for (int i = 0; i < 6; i++) {
    if (gCachePesan[i].address != address) continue;
    SlotTampilanCache &slot = gCachePesan[i];
    if (!slot.valid) {
      const int maxLen = (address == 100 || address == 250 || address == 400) ? 139 : 69;
      for (int c = 0; c < maxLen; c++) {
        char ch = (char)EEPROM.read(address + c);
        slot.teks[c] = ch;
        if (ch == '\0') break;
      }
      slot.teks[maxLen] = '\0';
      EEPROM.get(style_addr, slot.style);
      if (slot.style.color == 0xFFFF && slot.style.font == 0xFF) {
        slot.style.color = KUNING;
        slot.style.font = 3;
        slot.style.effect = 0;
        slot.style.speed = 50;
      }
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
  const char *const kJam[8] = {imsak, subuh, terbit, duha, duhur, asar, magrib, isya};
  const uint16_t lx = (jadwal == 0) ? 35 : (jadwal == 3 ? 37 : 33);

  Disp->setFont(&Digital4x78pt7b);
  Disp->setTextSize(1);
  Disp->setTextColor(HIJAU);
  drawText(lx, y - 9, kNama[jadwal]);
  Disp->setFont(&Font5x78pt7b);
  Disp->setTextColor(KUNING);
  drawText(33, y - 6, kJam[jadwal]);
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
    if (cached->teks[0] == '\0') { dwDone(DrawAdd); return; }
    teksPtr = cached->teks;
    style = cached->style;
    w = cached->textWidth;
  } else {
    for (int i = 0; i < 143; i++) {
      fallbackData[i] = EEPROM.read(address + i);
      if (fallbackData[i] == '\0') break;
    }
    fallbackData[143] = '\0';
    if (fallbackData[0] == '\0') { dwDone(DrawAdd); return; }
    teksPtr = fallbackData;
    EEPROM.get(style_addr, style);
    if (style.color == 0xFFFF && style.font == 0xFF) { // Bawaan
      style.color = KUNING; style.font = 3; style.effect = 0; style.speed = 50;
    }
  }

  pilihFontPesan(style.font, style.size);
  Disp->setTextColor(style.color);

  // Hitung kemajuan animasi pesan sebelum menggambar tata letak mode aktif
  static uint32_t lastAnim;
  if (!cached) {
    int16_t x1, y1; uint16_t h;
    Disp->getTextBounds(teksPtr, 0, 0, &x1, &y1, &w, &h);
  }

  const uint16_t W = Disp->width();
  const uint16_t H = Disp->height();
  int16_t cursorX = 0;
  bool gambarTeks = true;

  if (style.effect == 0) { // GESER (SCROLL)
    int fullWidth = w + W;
    if ((millis() - lastAnim) > style.speed) {
      if (x < (uint32_t)fullWidth) { lastAnim = millis(); ++x; }
      else { dwDone(DrawAdd); x = 0; }
    }
    cursorX = (int16_t)W - (int16_t)x;
  } else if (style.effect == 1) { // DIAM (STATIC)
    if (x == 0) x = millis();
    if (millis() - x > 5000) { dwDone(DrawAdd); x = 0; }
    cursorX = ((int16_t)W - (int16_t)w) / 2;
  } else { // KEDIP (BLINK)
    if (x == 0) x = millis();
    if (millis() - x > 5000) { dwDone(DrawAdd); x = 0; }
    if ((millis() / 500) % 2 == 0) {
      cursorX = ((int16_t)W - (int16_t)w) / 2;
    } else {
      gambarTeks = false;
    }
  }

  Disp->setTextWrap(false);
  const uint8_t modeEfektif = (gDisplayMode == 5)
      ? (uint8_t)((millis() / 20000UL) % 4)
      : gDisplayMode;
  const int16_t margin = lebarMarginSisi(W);

  if (modeEfektif == 1) {
    gambarModeJamCountdown(W, H);
    uint16_t yTop = (H >= 48) ? (H - 13) : 18;
    Disp->fillRect(margin, yTop, W - 2 * margin, H - yTop, HITAM);
  } else if (modeEfektif == 2) {
    gambarModeMultiJadwal(W, H);
    uint16_t yTop = (H >= 48) ? (H - 11) : (H - 9);
    Disp->fillRect(0, yTop, W, H - yTop, HITAM);
  } else if (modeEfektif == 3) {
    gambarModeMasjidKalender(W, H);
    if (H >= 48) {
      Disp->fillRect(margin, H - 11, W - 2 * margin, 11, HITAM);
    } else {
      gambarTeks = false;
    }
  } else if (modeEfektif == 4) {
    gambarModeMinimalisMalam(W, H);
    gambarTeks = false;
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
      uint16_t yTop = (H >= 48) ? (H - 13) : 18;
      Disp->fillRect(margin, yTop, W - 2 * margin, H - yTop, HITAM);
    }
  }

  if (gambarTeks) {
    pilihFontPesan(style.font, style.size);
    Disp->setTextColor((modeEfektif <= 1 && style.color == KUNING) ? CIAN : style.color);
    const int16_t yBase = (modeEfektif <= 3 && H == 32) ? (int16_t)(H - 2) : (int16_t)(H - 1);
    Disp->setCursor(cursorX, yBase);
    Disp->print(teksPtr);
    if (style.flags & 1) { // Tebal semu (pseudo-bold)
      Disp->setCursor(cursorX + 1, yBase);
      Disp->print(teksPtr);
    }
  }
  if (modeEfektif == 0) {
    if (W < 120) {
      jadwalSholat();
    } else {
      gambarKaligrafiSisi(W, H, SISI_ORGANIK_HIJAU);
    }
  } else if (modeEfektif == 1) {
    gambarKaligrafiSisi(W, H, SISI_BINGKAI_EMAS);
  } else if (modeEfektif == 3) {
    gambarKaligrafiSisi(W, H, SISI_KUFI_BIRU);
  }
}

// Helper bersama untuk tata letak Strip 3 (Adzan) & Strip 4 (Menuju Iqomah)
static void gambarLayarEventMuadzin(
    const char *angkaAtas, const char *labelBawah, uint8_t gayaSisi, bool tampilBawah) {
  const uint16_t W = Disp->width();
  const uint16_t H = Disp->height();
  Disp->fillScreen(HITAM);
  const int16_t margin = lebarMarginSisi(W);
  const int16_t ix = margin + 2;
  gambarIkonMuadzin(ix, (H > 20) ? (int16_t)((H - 20) / 2) : 0);

  const int16_t cxStart = ix + 22;
  const int16_t cw = (int16_t)max(24, (int)W - margin - cxStart);

  int16_t x1, y1;
  uint16_t tw = 0, th = 0;
  if (cw >= 42 && H >= 30) {
    Disp->setFont(&Angka_6x15);
  } else {
    Disp->setFont(&Font5x78pt7b);
  }
  Disp->setTextSize(1);
  Disp->getTextBounds(angkaAtas, 0, 0, &x1, &y1, &tw, &th);
  Disp->setTextColor(MERAH);
  Disp->setCursor(cxStart + max(0, (cw - (int16_t)tw) / 2), (H >= 32) ? 15 : 12);
  Disp->print(angkaAtas);

  if (tampilBawah) {
    Disp->setFont(&Font5x78pt7b);
    Disp->getTextBounds(labelBawah, 0, 0, &x1, &y1, &tw, &th);
    if ((int16_t)tw > cw) {
      Disp->setFont(&Digital4x78pt7b);
      Disp->getTextBounds(labelBawah, 0, 0, &x1, &y1, &tw, &th);
    }
    Disp->setTextColor(PUTIH);
    Disp->setCursor(cxStart + max(0, (cw - (int16_t)tw) / 2), H - 3);
    Disp->print(labelBawah);
  }
  gambarKaligrafiSisi(W, H, gayaSisi);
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
    int pIdx = -1;
    if (SholatNow == 1) pIdx = 0;
    else if (SholatNow == 4) pIdx = 1;
    else if (SholatNow == 5) pIdx = 2;
    else if (SholatNow == 6) pIdx = 3;
    else if (SholatNow == 7) pIdx = 4;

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
  gambarLayarEventMuadzin(cdBuf, "MENUJU IQOMAH", SISI_ORGANIK_HIJAU, true);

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
