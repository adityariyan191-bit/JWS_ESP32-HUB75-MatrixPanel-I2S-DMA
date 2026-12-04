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

  /// Memverifikasi tanda tangan ECDSA P-256 (64 byte raw r||s) terhadap hash SHA-256 (32 byte).
  static bool verifyEcdsaP256(const uint8_t hash32[32], const uint8_t sig64[64]);
  static bool verifySignedLicense(const String &deviceId, const String &tier, const String &rawCode);
  static String computeDefaultApPassword(const String &deviceId);
  static String computeDeviceSyncProof(const String &deviceId);
  static String normalizeCode(const String &rawCode);

 private:
  bool licensed_ = false;
  String tier_ = "STD";
  String deviceId_;
};

extern LicenseManager licenseManager;
