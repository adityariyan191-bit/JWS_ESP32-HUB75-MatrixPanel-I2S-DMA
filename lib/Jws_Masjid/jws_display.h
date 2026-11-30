#pragma once
#include <Arduino.h>

void setLedStatusBanner(const String &message, uint32_t durationMs = 3000, bool sticky = false);
void clearLedStatusBanner();
bool renderLedOverlayOrLock(bool isActivated, const String &deviceId);
void drawImmediateStatusScreen(const String &line1, const String &line2 = "");
