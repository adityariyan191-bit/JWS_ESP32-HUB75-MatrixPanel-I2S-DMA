#pragma once
#include "config.h"

class GpioSwitchManager {
 public:
  void begin(int switchPin = MODE_SWITCH_PIN);
  JwsRunMode readInitialMode(int switchPin = MODE_SWITCH_PIN);
  bool pollSwitchChanged();

  JwsRunMode initialMode() const { return initialMode_; }
  int switchPin() const { return pin_; }
  int rawLevel() const;

 private:
  int pin_ = MODE_SWITCH_PIN;
  JwsRunMode initialMode_ = JWS_MODE_AP;
  JwsRunMode candidateMode_ = JWS_MODE_AP;
  uint32_t changeStartedAt_ = 0;
  bool trackingChange_ = false;
};

extern GpioSwitchManager gpioSwitch;
