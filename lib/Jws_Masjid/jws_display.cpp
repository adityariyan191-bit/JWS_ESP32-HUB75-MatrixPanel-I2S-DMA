#include "jws_display.h"
#include "Definition.h"
#include "Tampilan.h"
#include <ESP32-HUB75-MatrixPanel-I2S-DMA.h>
#include <esp_task_wdt.h>

static String gBannerText;
static uint32_t gBannerUntilMs = 0;
static bool gBannerSticky = false;

// Mesin status buzzer non-blokir agar HTTP/TCP tidak menahan refresh panel HUB75
struct StatusBuzzer {
  uint8_t sisaUlang;
  bool sedangNyala;
  uint16_t durasiOnMs;
  uint16_t jedaOffMs;
  uint32_t mulaiFaseMs;
};

static StatusBuzzer gBuzzer = {0, false, 90, 130, 0};

void picuBeepBuzzer(uint8_t ulang, uint16_t durasiOnMs, uint16_t jedaOffMs) {
  if (ACTIVE_PIN.BUZZ == -1 || ulang == 0) return;
  gBuzzer.sisaUlang = ulang;
  gBuzzer.durasiOnMs = durasiOnMs > 0 ? durasiOnMs : 80;
  gBuzzer.jedaOffMs = jedaOffMs > 0 ? jedaOffMs : 120;
  gBuzzer.sedangNyala = true;
  gBuzzer.mulaiFaseMs = millis();
  digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON);
}

void updateBuzzerNonBlokir() {
  if (ACTIVE_PIN.BUZZ == -1 || gBuzzer.sisaUlang == 0) return;
  const uint32_t elapsed = millis() - gBuzzer.mulaiFaseMs;
  if (gBuzzer.sedangNyala) {
    if (elapsed >= gBuzzer.durasiOnMs) {
      digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
      gBuzzer.sedangNyala = false;
      gBuzzer.mulaiFaseMs = millis();
      if (gBuzzer.sisaUlang > 0) gBuzzer.sisaUlang--;
    }
  } else if (elapsed >= gBuzzer.jedaOffMs) {
    gBuzzer.sedangNyala = true;
    gBuzzer.mulaiFaseMs = millis();
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON);
  }
}

void setLedStatusBanner(const String &message, uint32_t durationMs, bool sticky) {
  gBannerText = message;
  gBannerSticky = sticky;
  gBannerUntilMs = sticky ? 0xFFFFFFFFUL : (millis() + durationMs);
}

void clearLedStatusBanner() {
  gBannerText = "";
  gBannerSticky = false;
  gBannerUntilMs = 0;
}

static void drawMarqueeLine(int yBottom, const String &text, uint16_t color, uint8_t speedMs) {
  if (!Disp) return;
  static uint32_t lastStep = 0;
  static int scrollX = 0;
  static String lastStr;
  static uint16_t cachedW = 0;

  setFontDefault5x7();
  Disp->setTextSize(1);
  Disp->setTextWrap(false);
  Disp->setTextColor(color);

  if (lastStr != text) {
    lastStr = text;
    scrollX = 0;
    int16_t x1, y1;
    uint16_t h = 0;
    Disp->getTextBounds(text.c_str(), 0, 0, &x1, &y1, &cachedW, &h);
  }

  const int totalWidth = (int)cachedW + Disp->width();
  if ((millis() - lastStep) >= speedMs) {
    lastStep = millis();
    scrollX = (scrollX + 1) % max(1, totalWidth);
  }
  Disp->setCursor(Disp->width() - scrollX, yBottom);
  Disp->print(text.c_str());
}

void drawImmediateStatusScreen(const char *line1, const char *line2) {
  if (!Disp) return;
  Disp->fillScreen(0);
  setFontDefault5x7();
  Disp->setTextSize(1);
  Disp->setTextWrap(false);
  Disp->setTextColor(KUNING);
  Disp->setCursor(2, 12);
  if (line1) Disp->print(line1);
  if (line2 && line2[0]) {
    Disp->setTextColor(CIAN);
    Disp->setCursor(2, 26);
    Disp->print(line2);
  }
  if (DmaDisp) DmaDisp->flipDMABuffer();
}

void drawOtaProgressScreen(uint8_t percent, const char *statusText) {
  if (!Disp) return;
  if (percent > 100) percent = 100;
  const int16_t W = Disp->width();
  const int16_t H = Disp->height();
  Disp->fillScreen(0);
  setFontDefault5x7();
  Disp->setTextSize(1);
  Disp->setTextWrap(false);

  // Baris 1: judul di kiri + persentase 0%..100% rata kanan
  const int16_t yTop = (H <= 20) ? 7 : 9;
  const char *judul = (W < 64) ? "OTA" : ((W < 96) ? "UPDATE" : "OTA UPDATE");
  Disp->setTextColor(KUNING);
  Disp->setCursor(2, yTop);
  Disp->print(judul);

  char pctBuf[6];
  snprintf(pctBuf, sizeof(pctBuf), "%u%%", (unsigned)percent);
  const int16_t pctW = (int16_t)strlen(pctBuf) * 6;
  Disp->setTextColor(percent >= 100 ? HIJAU : PUTIH);
  Disp->setCursor(max<int16_t>(2, W - pctW - 1), yTop);
  Disp->print(pctBuf);

  // Baris 2: progress bar visual adaptif lebar & tinggi panel
  const int16_t barW = max<int16_t>(8, W - 4);
  const int16_t barH = (H <= 20) ? 6 : (H >= 48 ? 10 : 7);
  const int16_t barY = (H <= 20) ? (H - barH - 1) : ((H >= 32) ? (H / 2 - barH / 2) : 13);
  Disp->drawRect(2, barY, barW, barH, CIAN);
  const int16_t innerW = (int16_t)((int32_t)(barW - 2) * percent / 100);
  if (innerW > 0) {
    Disp->fillRect(3, barY + 1, innerW, barH - 2, percent >= 100 ? HIJAU : KUNING);
  }

  // Baris 3 (panel tinggi >= 32px): status proses OTA
  if (H >= 32) {
    const char *st = (statusText && statusText[0])
                         ? statusText
                         : (percent >= 100 ? "SELESAI!" : (percent >= 99 ? "VERIFIKASI" : "MENGUNDUH"));
    const int16_t stW = (int16_t)strlen(st) * 6;
    Disp->setTextColor(percent >= 100 ? HIJAU : CIAN);
    Disp->setCursor(max<int16_t>(2, (W - stW) / 2), H - 3);
    Disp->print(st);
  }
  if (DmaDisp) DmaDisp->flipDMABuffer();
}

void drawOtaSuccessScreen(const char *verStr, uint32_t durationMs) {
  if (!Disp) return;
  // Tahan tampilan 100% SELESAI sejenak + bunyi buzzer sukses 2x
  drawOtaProgressScreen(100, "SELESAI!");
  picuBeepBuzzer(2, 110, 100);
  const uint32_t t100 = millis();
  while ((millis() - t100) < 650UL) {
    esp_task_wdt_reset();
    updateBuzzerNonBlokir();
    delay(15);
  }

  const int16_t W = Disp->width();
  const int16_t H = Disp->height();
  const char *hdr = (W < 64) ? "SUKSES!" : "OTA SUKSES!";
  const int16_t hdrX = max<int16_t>(2, (W - (int16_t)strlen(hdr) * 6) / 2);
  char msgBuf[72];
  if (verStr && verStr[0]) {
    snprintf(msgBuf, sizeof(msgBuf), "FIRMWARE BERHASIL DI-UPDATE %s", verStr);
  } else {
    snprintf(msgBuf, sizeof(msgBuf), "FIRMWARE BERHASIL DI-UPDATE");
  }
  const String pesan(msgBuf);

  const uint32_t startMs = millis();
  while ((millis() - startMs) < durationMs) {
    esp_task_wdt_reset();
    updateBuzzerNonBlokir();
    Disp->fillScreen(0);
    setFontDefault5x7();
    Disp->setTextSize(1);
    Disp->setTextWrap(false);
    Disp->setTextColor(HIJAU);
    Disp->setCursor(hdrX, (H <= 20) ? 7 : 10);
    Disp->print(hdr);
    if (H >= 32) {
      Disp->drawFastHLine(2, 13, W - 4, CIAN);
    }
    drawMarqueeLine((H <= 20) ? (H - 2) : (H - 4), pesan, PUTIH, 22);
    if (DmaDisp) DmaDisp->flipDMABuffer();
    delay(20);
  }
}

static void gambarLayarTesPanelTerkunci(const String &deviceId, uint32_t licEpoch, bool bannerActive) {
  const int16_t W = Disp->width();
  const int16_t H = Disp->height();
  Disp->fillScreen(0);

  // Garis pemisah antar modul panel agar terlihat jelas bila jumlah kolom/baris atau chain salah
  const uint16_t clrGrid = jwsColor565(0, 65, 110);
  for (uint8_t c = 1; c < cfg_panel_cols; ++c) {
    const int16_t gx = (int16_t)c * (int16_t)cfg_panel_width;
    if (gx > 0 && gx < W) Disp->drawFastVLine(gx, 0, H, clrGrid);
  }
  for (uint8_t r = 1; r < cfg_panel_rows; ++r) {
    const int16_t gy = (int16_t)r * (int16_t)cfg_panel_height;
    if (gy > 0 && gy < H) Disp->drawFastHLine(0, gy, W, clrGrid);
  }

  setFontDefault5x7();
  Disp->setTextSize(1);
  Disp->setTextWrap(false);

  const int16_t mk = (W >= 64 && H >= 32) ? 3 : 2;
  const int16_t tx = (W <= 40) ? 3 : (mk + 2);
  if (gPanelDmaFallback) {
    Disp->setTextColor(MERAH);
    Disp->setCursor(tx, 8);
    Disp->print("RAM DMA LIMIT!");
  } else {
    char infoBar[32];
    if (W <= 40) {
      snprintf(infoBar, sizeof(infoBar), "%dx%d", W, H);
    } else if (W < 96) {
      snprintf(infoBar, sizeof(infoBar), "TES %dx%d", W, H);
    } else {
      snprintf(infoBar, sizeof(infoBar), "TES %dx%d %dx%d", W, H, cfg_panel_cols, cfg_panel_rows);
    }
    Disp->setTextColor(HIJAU);
    Disp->setCursor(tx, (H <= 20) ? 8 : 9);
    Disp->print(infoBar);

    if (H >= 24) {
      char subBar[24];
      snprintf(subBar, sizeof(subBar), "CEK TEPI #%lu", (unsigned long)licEpoch);
      Disp->setTextColor(W < 96 ? CIAN : MERAH);
      Disp->setCursor(tx, (H >= 48) ? (H / 2 + 2) : 18);
      Disp->print(subBar);
    }
  }

  char marqBuf[96];
  if (bannerActive) {
    snprintf(marqBuf, sizeof(marqBuf), "%s", gBannerText.c_str());
  } else {
    snprintf(marqBuf, sizeof(marqBuf), "[TES PANEL %dx%d %dx%d] CEK TEPI - S#%lu - ID:%s",
             W, H, cfg_panel_cols, cfg_panel_rows, (unsigned long)licEpoch, deviceId.c_str());
  }
  const int16_t yMarq = (H <= 20) ? (H - 2) : (H - 4);
  drawMarqueeLine(yMarq, marqBuf, KUNING, 38);

  // Bingkai 1px penuh & penanda 4 sudut digambar paling akhir agar tidak tertimpa teks berjalan
  Disp->drawRect(0, 0, W, H, MERAH);
  Disp->fillRect(0, 0, mk, mk, PUTIH);
  Disp->fillRect(W - mk, 0, mk, mk, PUTIH);
  Disp->fillRect(0, H - mk, mk, mk, PUTIH);
  Disp->fillRect(W - mk, H - mk, mk, mk, PUTIH);
  if (DmaDisp) DmaDisp->flipDMABuffer();
}

bool renderLedOverlayOrLock(bool isActivated, const String &deviceId, uint32_t licEpoch) {
  if (!Disp) return false;

  const bool bannerActive =
      gBannerText.length() > 0 && (gBannerSticky || (int32_t)(millis() - gBannerUntilMs) < 0);

  if (!isActivated) {
    gambarLayarTesPanelTerkunci(deviceId, licEpoch, bannerActive);
    return true;
  }

  if (bannerActive) {
    Disp->fillScreen(0);
    setFontDefault5x7();
    Disp->setTextSize(1);
    Disp->setTextColor(CIAN);
    Disp->setCursor(2, 11);
    Disp->print("JWS AL-JANNAH");
    drawMarqueeLine(Disp->height() - 4, gBannerText, HIJAU, 32);
    if (DmaDisp) DmaDisp->flipDMABuffer();
    return true;
  }

  return false;
}
