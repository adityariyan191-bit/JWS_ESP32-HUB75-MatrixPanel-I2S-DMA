#include "jws_display.h"
#include "Definition.h"
#include <ESP32-HUB75-MatrixPanel-I2S-DMA.h>

static String gBannerText;
static uint32_t gBannerUntilMs = 0;
static bool gBannerSticky = false;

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
  if (lastStr != text) {
    lastStr = text;
    scrollX = 0;
  }

  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  Disp->setTextWrap(false);
  Disp->setTextColor(color);

  int16_t x1, y1;
  uint16_t w = 0, h = 0;
  Disp->getTextBounds(text.c_str(), 0, 0, &x1, &y1, &w, &h);

  const int totalWidth = (int)w + Disp->width();
  if ((millis() - lastStep) >= speedMs) {
    lastStep = millis();
    scrollX = (scrollX + 1) % max(1, totalWidth);
  }
  Disp->setCursor(Disp->width() - scrollX, yBottom);
  Disp->print(text.c_str());
}

void drawImmediateStatusScreen(const String &line1, const String &line2) {
  if (!Disp) return;
  Disp->fillScreen(0);
  Disp->setFont(&Font5x78pt7b);
  Disp->setTextSize(1);
  Disp->setTextWrap(false);
  Disp->setTextColor(KUNING);
  Disp->setCursor(2, 12);
  Disp->print(line1.c_str());
  if (line2.length() > 0) {
    Disp->setTextColor(CIAN);
    Disp->setCursor(2, 26);
    Disp->print(line2.c_str());
  }
  Disp->flipDMABuffer();
}

bool renderLedOverlayOrLock(bool isActivated, const String &deviceId) {
  if (!Disp) return false;

  const bool bannerActive =
      gBannerText.length() > 0 && (gBannerSticky || (int32_t)(millis() - gBannerUntilMs) < 0);

  if (!isActivated) {
    Disp->fillScreen(0);
    Disp->setFont(&Digital4x78pt7b);
    Disp->setTextSize(1);
    Disp->setTextColor(MERAH);
    Disp->setCursor(2, 11);
    Disp->print("PERANGKAT TERKUNCI");

    String msg = bannerActive
                     ? gBannerText
                     : ("[PERANGKAT TERKUNCI] SILAKAN AKTIVASI LISENSI - ID: " + deviceId);
    drawMarqueeLine(28, msg, KUNING, 35);
    Disp->flipDMABuffer();
    return true;
  }

  if (bannerActive) {
    Disp->fillScreen(0);
    Disp->setFont(&Digital4x78pt7b);
    Disp->setTextSize(1);
    Disp->setTextColor(CIAN);
    Disp->setCursor(2, 11);
    Disp->print("JWS AL-JANNAH");
    drawMarqueeLine(28, gBannerText, HIJAU, 32);
    Disp->flipDMABuffer();
    return true;
  }

  return false;
}
