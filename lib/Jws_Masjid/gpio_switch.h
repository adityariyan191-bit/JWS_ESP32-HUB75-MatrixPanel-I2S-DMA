#pragma once
#include "config.h"

class GpioSwitchManager {
 public:
  void begin();
  JwsRunMode readInitialMode();
  bool pollSwitchChanged();

  JwsRunMode initialMode() const { return initialMode_; }
  int rawLevel() const;

 private:
  JwsRunMode initialMode_ = JWS_MODE_AP;
  JwsRunMode candidateMode_ = JWS_MODE_AP;
  uint32_t changeStartedAt_ = 0;
  bool trackingChange_ = false;
};

extern GpioSwitchManager gpioSwitch;
