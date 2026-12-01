#include "gpio_switch.h"

GpioSwitchManager gpioSwitch;

static bool pinSaklarValid(int pin) {
  if (pin < 0 || pin > 39) return false;
  if (pin >= 6 && pin <= 11) return false; // Flash SPI internal
  return pin != 20 && pin != 24 && (pin < 28 || pin > 31);
}

void GpioSwitchManager::begin(int switchPin) {
  pin_ = pinSaklarValid(switchPin) ? switchPin : MODE_SWITCH_PIN;
  pinMode(pin_, INPUT);
}

int GpioSwitchManager::rawLevel() const {
  return digitalRead(pin_);
}

JwsRunMode GpioSwitchManager::readInitialMode(int switchPin) {
  begin(switchPin);
  int lowCount = 0;
  constexpr int samples = 10;
  const int stepMs = SWITCH_BOOT_DEBOUNCE_MS / samples;
  for (int i = 0; i < samples; ++i) {
    if (digitalRead(pin_) == LOW) {
      ++lowCount;
    }
    delay(stepMs > 0 ? stepMs : 10);
  }
  initialMode_ = (lowCount > (samples / 2)) ? JWS_MODE_STA : JWS_MODE_AP;
  candidateMode_ = initialMode_;
  trackingChange_ = false;
  return initialMode_;
}

bool GpioSwitchManager::pollSwitchChanged() {
  const JwsRunMode current = (digitalRead(pin_) == LOW) ? JWS_MODE_STA : JWS_MODE_AP;
  if (current == initialMode_) {
    trackingChange_ = false;
    return false;
  }

  const uint32_t nowMs = millis();
  if (!trackingChange_ || candidateMode_ != current) {
    trackingChange_ = true;
    candidateMode_ = current;
    changeStartedAt_ = nowMs;
    return false;
  }

  return (nowMs - changeStartedAt_) >= SWITCH_RUNTIME_DEBOUNCE_MS;
}
