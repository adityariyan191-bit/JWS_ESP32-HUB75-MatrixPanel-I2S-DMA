#include "gpio_switch.h"

GpioSwitchManager gpioSwitch;

static bool pinSaklarValid(int pin) {
  if (pin < 0 || pin > 39) return false;
  if (pin >= 6 && pin <= 11) return false; // Flash SPI internal
  return pin != 20 && pin != 24 && (pin < 28 || pin > 31);
}

void GpioSwitchManager::begin(int switchPin) {
  pin_ = pinSaklarValid(switchPin) ? switchPin : 0;
  // Pin strapping/tombol BOOT (GPIO 0) mendukung INPUT_PULLUP tanpa floating
  pinMode(pin_, (pin_ < 34) ? INPUT_PULLUP : INPUT);
}

void GpioSwitchManager::beginMode(JwsRunMode activeMode, bool enableBootApButton, int resetPin) {
  initialMode_ = activeMode;
  bootButtonEnabled_ = enableBootApButton && pinSaklarValid(resetPin) && (resetPin < 34);
  pin_ = pinSaklarValid(resetPin) ? resetPin : 0;
  pressing_ = false;
  pressStartedAt_ = 0;
  if (bootButtonEnabled_) {
    pinMode(pin_, INPUT_PULLUP);
  }
}

int GpioSwitchManager::rawLevel() const {
  return digitalRead(pin_);
}

JwsRunMode GpioSwitchManager::readInitialMode(int switchPin) {
  beginMode(JWS_MODE_AP, true, switchPin < 34 ? switchPin : 0);
  return initialMode_;
}

bool GpioSwitchManager::pollSwitchChanged() {
  // Tombol BOOT fisik hanya dipakai untuk kembali darurat ke Mode AP saat sedang Mode STA
  if (!bootButtonEnabled_ || initialMode_ != JWS_MODE_STA) {
    pressing_ = false;
    return false;
  }
  if (digitalRead(pin_) != LOW) {
    pressing_ = false;
    return false;
  }
  const uint32_t nowMs = millis();
  if (!pressing_) {
    pressing_ = true;
    pressStartedAt_ = nowMs;
    return false;
  }
  return (nowMs - pressStartedAt_) >= 3000UL;
}
