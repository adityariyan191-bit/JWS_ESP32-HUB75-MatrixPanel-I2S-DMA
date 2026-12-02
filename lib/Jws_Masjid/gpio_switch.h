#pragma once
#include "config.h"

class GpioSwitchManager {
 public:
  void begin(int switchPin = MODE_SWITCH_PIN);
  void beginMode(JwsRunMode activeMode, bool enableBootApButton = true, int resetPin = 0);
  JwsRunMode readInitialMode(int switchPin = MODE_SWITCH_PIN);
  bool pollSwitchChanged();

  JwsRunMode initialMode() const { return initialMode_; }
  int switchPin() const { return pin_; }
  int rawLevel() const;

 private:
  int pin_ = 0;
  bool bootButtonEnabled_ = true;
  JwsRunMode initialMode_ = JWS_MODE_AP;
  uint32_t pressStartedAt_ = 0;
  bool pressing_ = false;
};

extern GpioSwitchManager gpioSwitch;
