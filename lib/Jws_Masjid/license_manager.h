#pragma once
#include <Arduino.h>

class LicenseManager {
 public:
  void begin();
  String getDeviceId() const;
  String getTier() const { return tier_; }
  uint32_t getLicenseEpoch() const { return epoch_; }
  String getLastError() const { return lastErr_; }
  bool isActivated() const { return licensed_; }

  bool activateWithCode(const String &rawCode);
  void revoke();
  /// Mencabut lisensi aktif & menaikkan sesi panel agar kode lama tidak dapat dipakai kembali.
  bool bumpEpochAndRevoke();

  /// Memverifikasi tanda tangan ECDSA P-256 (64 byte raw r||s) terhadap hash SHA-256 (32 byte).
  static bool verifyEcdsaP256(const uint8_t hash32[32], const uint8_t sig64[64]);
  static bool parseNormalizedCode(
      const String &rawCode,
      String &tierOut,
      uint16_t &panelWOut,
      uint16_t &panelHOut,
      uint8_t &colsOut,
      uint8_t &rowsOut,
      uint32_t &epochOut,
      uint8_t *sig64Out,
      String &normOut);
  static bool verifySignedLicense(
      const String &deviceId,
      String &tierInOut,
      bool enforceTier,
      uint16_t panelW,
      uint16_t panelH,
      uint8_t cols,
      uint8_t rows,
      uint32_t epoch,
      const String &rawCode,
      String *normOut = nullptr,
      String *errOut = nullptr);
  static String computeDefaultApPassword(const String &deviceId);
  static String computeDeviceSyncProof(const String &deviceId);
  static String normalizeCode(const String &rawCode);

 private:
  bool licensed_ = false;
  String tier_ = "STD";
  uint32_t epoch_ = 1;
  String deviceId_;
  String lastErr_;
};

extern LicenseManager licenseManager;
