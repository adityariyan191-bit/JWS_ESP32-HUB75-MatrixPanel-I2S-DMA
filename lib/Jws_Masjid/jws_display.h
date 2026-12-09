#pragma once
#include <Arduino.h>

void setLedStatusBanner(const String &message, uint32_t durationMs = 3000, bool sticky = false);
void clearLedStatusBanner();
bool renderLedOverlayOrLock(bool isActivated, const String &deviceId, uint32_t licEpoch = 1);
void jwsCetakTeks(int16_t x, int16_t y, uint16_t clr, const char *txt);
void drawImmediateStatusScreen(const char *line1, const char *line2 = "");
void drawOtaProgressScreen(uint8_t percent, const char *statusText = nullptr);
void drawOtaSuccessScreen(const char *verStr = nullptr, uint32_t durationMs = 5200);
void picuBeepBuzzer(uint8_t ulang = 1, uint16_t durasiOnMs = 90, uint16_t jedaOffMs = 130);
void updateBuzzerNonBlokir();
