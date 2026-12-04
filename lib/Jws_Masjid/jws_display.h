#pragma once
#include <Arduino.h>

void setLedStatusBanner(const String &message, uint32_t durationMs = 3000, bool sticky = false);
void clearLedStatusBanner();
bool renderLedOverlayOrLock(bool isActivated, const String &deviceId, uint32_t licEpoch = 1);
void drawImmediateStatusScreen(const String &line1, const String &line2 = "");
void picuBeepBuzzer(uint8_t ulang = 1, uint16_t durasiOnMs = 90, uint16_t jedaOffMs = 130);
void updateBuzzerNonBlokir();
