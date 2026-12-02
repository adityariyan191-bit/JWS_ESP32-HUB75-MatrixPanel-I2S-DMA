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

static void gambarModeJamCountdown(uint16_t W, uint16_t H) {
  uint16_t zonaAtasH = (H >= 48) ? (H - 14) : 19;
  Disp->fillRect(0, 0, W, zonaAtasH, HITAM);
  JamBesar();

  char namaS[6], jamS[8], sisaS[12];
  cariJadwalBerikutnya(namaS, sizeof(namaS), jamS, sizeof(jamS), sisaS, sizeof(sisaS));

  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  if (W >= 112) {
    char dtk[4];
    snprintf(dtk, sizeof(dtk), ":%02d", now.Second());
    Disp->setTextColor(CIAN);
    Disp->setCursor(37, 15);
    Disp->print(dtk);

    char baris1[20];
    snprintf(baris1, sizeof(baris1), "%s %s", namaS, jamS);
    Disp->setTextColor(HIJAU);
    Disp->setCursor(W - 60, 7);
    Disp->print(baris1);

    Disp->setTextColor(KUNING);
    Disp->setCursor(W - 56, 16);
    Disp->print(sisaS);
  } else {
    Disp->setTextColor(HIJAU);
    Disp->setCursor(37, 7);
    Disp->print(namaS);
    bool tampilJam = ((millis() / 3000UL) % 2) == 0;
    Disp->setTextColor(KUNING);
    Disp->setCursor(35, 16);
    Disp->print(tampilJam ? jamS : sisaS);
  }
  Disp->drawFastHLine(0, zonaAtasH, W, BIRU);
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
      // Pada panel tinggi 32px, tampilkan 2 jadwal penuh per baris agar bebas tumpang tindih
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
    bool isNext = (kIdx[slot] == nextIdx);
    Disp->setTextColor(isNext ? HIJAU : PUTIH);
    char satu[14];
    snprintf(satu, sizeof(satu), "%s %s", kNama6[slot], kJam6[slot]);
    Disp->setCursor(3, 19);
    Disp->print(satu);
  }
  Disp->drawFastHLine(0, batasBawah - 1, W, BIRU);
}

static SlotTampilanCache *ambilCacheSlot(int address, int style_addr);

static void gambarModeMasjidKalender(uint16_t W, uint16_t H) {
  uint16_t batasBawah = (H >= 48) ? (H - 12) : (H - 10);
  Disp->fillRect(0, 0, W, batasBawah, HITAM);

  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  SlotTampilanCache *slotMasjid = ambilCacheSlot(550, 620);
  const char *masjidStr =
      (slotMasjid && slotMasjid->teks[0] != '\0') ? slotMasjid->teks : "MASJID AL-JANNAH";
  Disp->setTextColor(KUNING);
  Disp->setCursor(2, 7);
  char judulRingkas[20];
  snprintf(judulRingkas, sizeof(judulRingkas), "%.15s", masjidStr);
  Disp->print(judulRingkas);

  if (W >= 112) {
    char jamBuf[6];
    snprintf(jamBuf, sizeof(jamBuf), "%02d:%02d", now.Hour(), now.Minute());
    Disp->setTextColor(HIJAU);
    Disp->setCursor(W - 32, 7);
    Disp->print(jamBuf);
  }
  Disp->drawFastHLine(0, 9, W, BIRU);

  uint32_t fase = (millis() / 4000UL) % 3;
  char kalBuf[34];
  if (fase == 0) {
    snprintf(kalBuf, sizeof(kalBuf), "%s", HIJRIAH_STR);
    Disp->setTextColor(CIAN);
  } else if (fase == 1) {
    snprintf(kalBuf, sizeof(kalBuf), "%s", JAWA_STR);
    Disp->setTextColor(HIJAU);
  } else {
    uint8_t hIdx = (now.DayOfWeek() <= 6) ? now.DayOfWeek() : 0;
    snprintf(kalBuf, sizeof(kalBuf), "%s %02d-%02d-%04d", weekDay[hIdx], now.Day(), now.Month(), now.Year());
    Disp->setTextColor(PUTIH);
  }
  Disp->setCursor(2, (H >= 48) ? 25 : 19);
  Disp->print(kalBuf);
  Disp->drawFastHLine(0, batasBawah - 1, W, BIRU);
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

void dwCtr(int x, int y, const char *Msg) {

  int16_t x1, y1;
  uint16_t w = Disp->width(), h = Disp->height();
  Disp->getTextBounds(Msg, x, y, &x1, &y1, &w, &h);
  Disp->setCursor(x - w / 2, y);
  Disp->printf(Msg);
}

void jadwalSholat() {
  static uint8_t x;
  static uint8_t y;
  static uint8_t jadwal;
  static uint32_t mJ;
  uint32_t mL = millis();

  if ((mL - mJ) > 50) {
    if (x == 0 and y < 20) {
      mJ = mL;
      y++;
    }
    if (x == 1 and y > 0) {
      mJ = mL;
      y--;
    }
  }
  if ((mL - mJ) > 2000 and y == 20) {
    x = 1;
  }
  if (y == 0 and x == 1) {
    jadwal++;
    x = 0;
  }
  if (jadwal >= 8) {
    jadwal = 0;
  }

  if (jadwal == 0) {
    Disp->setFont(&Digital4x78pt7b);
    Disp->setTextColor(HIJAU);
    drawText(35, y - 9, "IMSAK");
    Disp->setFont(&Font5x78pt7b);
    Disp->setTextColor(KUNING);
    drawText(33, y - 6, imsak);
  }

  if (jadwal == 1) {
    Disp->setFont(&Digital4x78pt7b);
    Disp->setTextColor(HIJAU);
    drawText(33, y - 9, "SHUBUH");
    Disp->setFont(&Font5x78pt7b);
    Disp->setTextColor(KUNING);
    drawText(33, y - 6, subuh);
  }
  if (jadwal == 2) {

    Disp->setFont(&Digital4x78pt7b);
    Disp->setTextColor(HIJAU);
    drawText(33, y - 9, "TERBIT");
    Disp->setFont(&Font5x78pt7b);
    Disp->setTextColor(KUNING);
    drawText(33, y - 6, terbit);
  }

  if (jadwal == 3) {
    Disp->setFont(&Digital4x78pt7b);
    Disp->setTextColor(HIJAU);
    drawText(37, y - 9, "DUHA");
    Disp->setFont(&Font5x78pt7b);
    Disp->setTextColor(KUNING);
    drawText(33, y - 6, duha);
  }

  if (jadwal == 4) {
    Disp->setFont(&Digital4x78pt7b);
    Disp->setTextColor(HIJAU);
    drawText(33, y - 9, "DZUHUR");
    Disp->setFont(&Font5x78pt7b);
    Disp->setTextColor(KUNING);
    drawText(33, y - 6, duhur);
  }

  if (jadwal == 5) {
    Disp->setFont(&Digital4x78pt7b);
    Disp->setTextColor(HIJAU);
    drawText(33, y - 9, "ASHAR");
    Disp->setFont(&Font5x78pt7b);
    Disp->setTextColor(KUNING);
    drawText(33, y - 5, asar);
  }

  if (jadwal == 6) {
    Disp->setFont(&Digital4x78pt7b);
    Disp->setTextColor(HIJAU);
    drawText(33, y - 9, "MAGRIB");
    Disp->setFont(&Font5x78pt7b);
    Disp->setTextColor(KUNING);
    drawText(33, y - 6, magrib);
  }

  if (jadwal == 7) {
    Disp->setFont(&Digital4x78pt7b);
    Disp->setTextColor(HIJAU);
    drawText(33, y - 9, "ISYA'");
    Disp->setFont(&Font5x78pt7b);
    Disp->setTextColor(KUNING);
    drawText(33, y - 6, isya);
  }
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

  if (modeEfektif == 1) {
    gambarModeJamCountdown(W, H);
    uint16_t yTop = (H >= 48) ? (H - 13) : 20;
    Disp->fillRect(0, yTop, W, H - yTop, HITAM);
  } else if (modeEfektif == 2) {
    gambarModeMultiJadwal(W, H);
    uint16_t yTop = (H >= 48) ? (H - 11) : (H - 9);
    Disp->fillRect(0, yTop, W, H - yTop, HITAM);
  } else if (modeEfektif == 3) {
    gambarModeMasjidKalender(W, H);
    uint16_t yTop = (H >= 48) ? (H - 11) : (H - 9);
    Disp->fillRect(0, yTop, W, H - yTop, HITAM);
  } else if (modeEfektif == 4) {
    gambarModeMinimalisMalam(W, H);
    gambarTeks = false;
  } else {
    if (W < 112 && H < 48) {
      Animasi_tanggal();
      Disp->fillRect(0, 0, W, 16, HITAM);
    } else {
      Disp->fillRect(0, 0, W, 16, HITAM);
      Disp->fillRect(0, 16, W, H - 16, HITAM);
      gambarHeaderModeKlasikLebar(W);
    }
    JamBesar();
  }

  if (gambarTeks) {
    pilihFontPesan(style.font, style.size);
    Disp->setTextColor(style.color);
    const int16_t yBase = (modeEfektif >= 1 && modeEfektif <= 3 && H == 32) ? (int16_t)(H - 2) : (int16_t)(H - 1);
    Disp->setCursor(cursorX, yBase);
    Disp->print(teksPtr);
    if (style.flags & 1) { // Tebal semu (pseudo-bold)
      Disp->setCursor(cursorX + 1, yBase);
      Disp->print(teksPtr);
    }
  }
  if (modeEfektif == 0) {
    jadwalSholat();
  }
}

void blinkBlock(int DrawAdd) {

  if (!dwDo(DrawAdd))
    return;

  static uint32_t lsRn;
  static uint16_t ct, ct_l;
  int mnt, scd;
  uint32_t Tmr = millis();
  char locBuff[6];

  if (jumat) {
    ct_l = Prm.JM * 60;
  } else {
    ct_l = Prm.SO * 60;
  }

  if ((Tmr - lsRn) > 1000) {
    lsRn = Tmr;

    ct++;
  }

  if (ct > ct_l) {
    dwDone(DrawAdd);
    azzan = false;
    jumat = false;
    ct = 0;
  }
}

void drawAzzan(int DrawAdd) {
  // Periksa pemilih tampilan aktif
  if (!dwDo(DrawAdd))
    return;
  uint16_t ct_limit = 390; // Batas hitungan kedip 390 (harus angka genap)
  static uint8_t ct;
  static uint32_t lsRn;
  uint32_t Tmr = millis();

  if ((Tmr - lsRn) > 1000 and ct <= ct_limit)

  {
    lsRn = Tmr;
    // DoSwap = true;
    ct++;
  }
  if ((ct % 2) == 0) {
    Disp->setTextColor(PUTIH);
    Disp->setFont(&Tahoma5pt7b);
    Disp->setCursor(0, 25);
    Disp->print(sholatN(SholatNow));

    if (ct <= 20) {
      digitalWrite(32, HIGH);
    }
  } else {
    digitalWrite(32, LOW);
  }

  Disp->setFont(&Tahoma8pt7b);
  Disp->setCursor(0, 12);
  Disp->setTextColor(MERAH);
  Disp->print("ADZAN");

  // Picu audio adzan sekali pada awal siklus tampilan adzan
  if (ct == 1) {
    int pIdx = -1;
    if (SholatNow == 1)
      pIdx = 0;
    else if (SholatNow == 4)
      pIdx = 1;
    else if (SholatNow == 5)
      pIdx = 2;
    else if (SholatNow == 6)
      pIdx = 3;
    else if (SholatNow == 7)
      pIdx = 4;

    if (pIdx != -1 && PrmAudio.prayers[pIdx].a_en == 1 &&
        PrmAudio.prayers[pIdx].a_trk > 0) {
      myDFPlayer.play(PrmAudio.prayers[pIdx].a_trk);
      digitalWrite(ACTIVE_PIN.RELAY, HIGH);
    }
  }

  if ((Tmr - lsRn) > 500 and (ct > ct_limit)) {
    dwDone(DrawAdd);
    ct = 0;
    digitalWrite(32, LOW);
  }
}

void drawIqomah1(int DrawAdd) // Hitung mundur iqomah (menit)
{
  // Periksa pemilih tampilan aktif
  if (!dwDo(DrawAdd))
    return;

  static uint32_t lsRn;
  static uint32_t pMKedip;
  uint32_t Tmr = millis();
  static int ct;
  int mnt, scd, cn_l;
  char locBuff[6];

  cn_l = (Iqomah[SholatNow] * 60);

  if ((Tmr - lsRn) > 1000 and ct <= cn_l) {
    lsRn = Tmr;
    if (ct > (cn_l - 2))
      digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON); // Nyalakan buzzer 2 detik sebelum iqomah berakhir
    ct++;
    // DoSwap = true;
  }

  mnt = floor((cn_l - ct) / 60);
  scd = (cn_l - ct) % 60;
  if (mnt > 0) {
    Disp->setFont(&Tahoma5pt7b);
    sprintf(locBuff, "%02d:%02d", mnt, scd);
    Disp->setTextColor(HIJAU);
    drawText(15, 22, locBuff);
  } else {
    Disp->setFont(&Tahoma5pt7b);
    sprintf(locBuff, "%02d", scd);
    Disp->setTextColor(HIJAU);
    drawText(30, 22, locBuff);
  }

  Disp->setFont(&Tahoma5pt7b);
  Disp->setTextColor(MERAH);
  drawText(9, 10, "IQOMAH");

  if (ct > cn_l) {

    dwDone(DrawAdd);
    ct = 0;
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
  }
}

void JamBesar() {
  char jam[3];
  char menit[3];

  sprintf(jam, "%02d", now.Hour());
  sprintf(menit, "%02d", now.Minute());

  if (now.Second() % 2 == 0) {
    Disp->drawCircle(16, 4, 1, HITAM);
    Disp->drawCircle(16, 10, 1, HITAM);

  } else {

    Disp->drawCircle(16, 4, 1, PINK);
    Disp->drawCircle(16, 10, 1, PINK);
  }
  Disp->setCursor(1, 16);
  Disp->setFont(&Angka_6x15);
  Disp->setTextColor(MERAH);
  Disp->print(jam);
  Disp->setCursor(19, 16);
  Disp->setTextColor(MERAH);
  Disp->print(menit);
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

void drawQori(int DrawAdd) {
  if (!dwDo(DrawAdd))
    return;
  static bool started = false;

  // Ambil konfigurasi untuk waktu sholat saat ini
  if (SholatNow < 0 || SholatNow > 7) {
    dwDone(DrawAdd);
    return;
  }
  int pIdx = -1;
  // Petakan SholatNow (1:Subuh, 4:Dzuhur, 5:Ashar, 6:Maghrib, 7:Isya) ke indeks 0..4
  if (SholatNow == 1)
    pIdx = 0;
  else if (SholatNow == 4)
    pIdx = 1;
  else if (SholatNow == 5)
    pIdx = 2;
  else if (SholatNow == 6)
    pIdx = 3;
  else if (SholatNow == 7)
    pIdx = 4;

  if (pIdx == -1 || PrmAudio.prayers[pIdx].q_en == 0 ||
      PrmAudio.prayers[pIdx].q_trk == 0) {
    dwDone(DrawAdd);
    return;
  }

  if (!started) {
    myDFPlayer.play(PrmAudio.prayers[pIdx].q_trk);
    digitalWrite(ACTIVE_PIN.RELAY, HIGH);
    started = true;
  }
  if (myDFPlayer.available()) {
    if (myDFPlayer.readType() == DFPlayerPlayFinished) {
      digitalWrite(ACTIVE_PIN.RELAY, LOW);
      started = false;
      dwDone(DrawAdd);
    }
  }
}

void drawTarkhim(int DrawAdd) {
  if (!dwDo(DrawAdd))
    return;
  static bool started = false;

  int pIdx = -1;
  if (SholatNow == 1)
    pIdx = 0;
  else if (SholatNow == 4)
    pIdx = 1;
  else if (SholatNow == 5)
    pIdx = 2;
  else if (SholatNow == 6)
    pIdx = 3;
  else if (SholatNow == 7)
    pIdx = 4;

  if (pIdx == -1 || PrmAudio.prayers[pIdx].t_en == 0 ||
      PrmAudio.prayers[pIdx].t_trk == 0) {
    dwDone(DrawAdd);
    return;
  }

  if (!started) {
    myDFPlayer.play(PrmAudio.prayers[pIdx].t_trk);
    digitalWrite(ACTIVE_PIN.RELAY, HIGH);
    started = true;
  }
  if (myDFPlayer.available()) {
    if (myDFPlayer.readType() == DFPlayerPlayFinished) {
      digitalWrite(ACTIVE_PIN.RELAY, LOW);
      started = false;
      dwDone(DrawAdd);
    }
  }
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
