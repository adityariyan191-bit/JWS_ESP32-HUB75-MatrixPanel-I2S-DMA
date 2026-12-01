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
      if (slot.style.font == 0) Disp->setFont(&Tahoma5pt7b);
      else if (slot.style.font == 1) Disp->setFont(&Tahoma8pt7b);
      else if (slot.style.font == 2) Disp->setFont(&Digital4x78pt7b);
      else Disp->setFont(&Font5x78pt7b);
      Disp->setTextSize(slot.style.size > 0 ? slot.style.size : 1);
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

  // Atur Jenis Huruf (Font)
  if (style.font == 0) Disp->setFont(&Tahoma5pt7b);
  else if (style.font == 1) Disp->setFont(&Tahoma8pt7b);
  else if (style.font == 2) Disp->setFont(&Digital4x78pt7b);
  else Disp->setFont(&Font5x78pt7b);
  
  Disp->setTextSize(style.size > 0 ? style.size : 1);
  Disp->setTextColor(style.color);

  // Hitung koordinat dan animasi teks
  static uint32_t lastAnim;
  if (!cached) {
    int16_t x1, y1; uint16_t h;
    Disp->getTextBounds(teksPtr, 0, 0, &x1, &y1, &w, &h);
  }
  
  if (style.effect == 0) { // GESER (SCROLL)
    int fullWidth = w + Disp->width();
    if ((millis() - lastAnim) > style.speed) {
      if (x < fullWidth) { lastAnim = millis(); ++x; }
      else { dwDone(DrawAdd); x = 0; }
    }
    Disp->setCursor(Disp->width() - x, Disp->height() - 1);
  } else if (style.effect == 1) { // DIAM (STATIC)
    if (x == 0) x = millis(); // Pakai ulang x sebagai waktu mulai
    if (millis() - x > 5000) { dwDone(DrawAdd); x = 0; }
    Disp->setCursor((Disp->width() - w) / 2, Disp->height() - 1);
  } else if (style.effect == 2) { // KEDIP (BLINK)
    if (x == 0) x = millis();
    if (millis() - x > 5000) { dwDone(DrawAdd); x = 0; }
    if ((millis() / 500) % 2 == 0) {
       Disp->setCursor((Disp->width() - w) / 2, Disp->height() - 1);
    } else {
       Disp->setTextColor(HITAM);
    }
  }

  Animasi_tanggal();
  Disp->fillRect(0, 0, Disp->width(), 16, HITAM);
  JamBesar();

  Disp->print(teksPtr);
  if (style.flags & 1) { // Tebal semu (pseudo-bold)
      Disp->setCursor(Disp->getCursorX() - w - 1, Disp->getCursorY());
      Disp->print(teksPtr);
  }
  jadwalSholat();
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
  sprintf(out, "%02d %s", tanggalHijriah.tanggal,
          namaBulanHijriah[tanggalHijriah.bulan - 1]);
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
    Disp->setCursor(0, 30 - y);
    Disp->setTextColor(CIAN);
    Disp->print(weekDay[now.DayOfWeek()]);
    Disp->print(".");
    Disp->print(namaHariPasaran[tanggalJawa.pasaran]);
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
