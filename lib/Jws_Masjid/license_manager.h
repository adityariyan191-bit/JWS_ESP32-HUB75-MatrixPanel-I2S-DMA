#pragma once
#include <Arduino.h>

class LicenseManager {
 public:
  void begin();
  String getDeviceId() const;
  String getTier() const { return tier_; }
  bool isActivated() const { return licensed_; }

  bool activateWithCode(const String &rawCode);
  void revoke();

  static String computeExpectedCode(const String &deviceId, const String &tier);
  static String computeDefaultApPassword(const String &deviceId);
  static String normalizeCode(const String &rawCode);
  static bool constantTimeEquals(const String &a, const String &b);

 private:
  bool licensed_ = false;
  String tier_ = "STD";
  String deviceId_;
};

extern LicenseManager licenseManager;
