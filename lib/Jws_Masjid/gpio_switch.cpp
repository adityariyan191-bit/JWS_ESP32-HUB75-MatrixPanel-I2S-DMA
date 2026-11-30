#include "gpio_switch.h"

GpioSwitchManager gpioSwitch;

void GpioSwitchManager::begin() {
  pinMode(MODE_SWITCH_PIN, INPUT);
}

int GpioSwitchManager::rawLevel() const {
  return digitalRead(MODE_SWITCH_PIN);
}

JwsRunMode GpioSwitchManager::readInitialMode() {
  begin();
  int lowCount = 0;
  constexpr int samples = 10;
  const int stepMs = SWITCH_BOOT_DEBOUNCE_MS / samples;
  for (int i = 0; i < samples; ++i) {
    if (digitalRead(MODE_SWITCH_PIN) == LOW) {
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
  const JwsRunMode current = (digitalRead(MODE_SWITCH_PIN) == LOW) ? JWS_MODE_STA : JWS_MODE_AP;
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
