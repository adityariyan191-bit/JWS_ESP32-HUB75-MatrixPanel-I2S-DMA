#include "license_manager.h"
#include "secrets.h"
#include <Preferences.h>
#include <mbedtls/md.h>

LicenseManager licenseManager;

static const char *kLicenseNs = "nvs_license";

String LicenseManager::getDeviceId() const {
  if (deviceId_.length() > 0) return deviceId_;
  uint64_t mac = ESP.getEfuseMac();
  // Format unik per chip: JWS-XXXXXX-XXXX
  uint32_t hi = (uint32_t)((mac >> 16) & 0xFFFFFFULL);
  uint16_t lo = (uint16_t)(mac & 0xFFFFULL);
  char buf[20];
  snprintf(buf, sizeof(buf), "JWS-%06X-%04X", hi, lo);
  return String(buf);
}

String LicenseManager::normalizeCode(const String &rawCode) {
  String hex;
  hex.reserve(16);
  for (size_t i = 0; i < rawCode.length(); ++i) {
    char c = rawCode.charAt(i);
    if (c == '-' || c == ' ' || c == '\t' || c == '\r' || c == '\n') continue;
    c = (char)toupper((unsigned char)c);
    if ((c >= '0' && c <= '9') || (c >= 'A' && c <= 'F')) {
      hex += c;
    } else {
      return "";
    }
  }
  if (hex.length() != 16) return "";
  return hex.substring(0, 4) + "-" + hex.substring(4, 8) + "-" +
         hex.substring(8, 12) + "-" + hex.substring(12, 16);
}

bool LicenseManager::constantTimeEquals(const String &a, const String &b) {
  if (a.length() != b.length() || a.length() == 0) return false;
  uint8_t diff = 0;
  for (size_t i = 0; i < a.length(); ++i) {
    diff |= (uint8_t)(a.charAt(i) ^ b.charAt(i));
  }
  return diff == 0;
}

String LicenseManager::computeExpectedCode(const String &deviceId, const String &tier) {
  String msg = deviceId + ":" + tier;
  uint8_t hmac[32];
  const mbedtls_md_info_t *mdInfo = mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
  mbedtls_md_context_t ctx;
  mbedtls_md_init(&ctx);
  mbedtls_md_setup(&ctx, mdInfo, 1);
  mbedtls_md_hmac_starts(&ctx, (const uint8_t *)JWS_LICENSE_SECRET, strlen(JWS_LICENSE_SECRET));
  mbedtls_md_hmac_update(&ctx, (const uint8_t *)msg.c_str(), msg.length());
  mbedtls_md_hmac_finish(&ctx, hmac);
  mbedtls_md_free(&ctx);

  char hex[17];
  for (int i = 0; i < 8; ++i) {
    snprintf(hex + (i * 2), 3, "%02X", hmac[i]);
  }
  hex[16] = '\0';
  String raw(hex);
  return raw.substring(0, 4) + "-" + raw.substring(4, 8) + "-" +
         raw.substring(8, 12) + "-" + raw.substring(12, 16);
}

void LicenseManager::begin() {
  deviceId_ = getDeviceId();
  Preferences prefs;
  if (!prefs.begin(kLicenseNs, true)) {
    licensed_ = false;
    return;
  }
  const bool savedFlag = prefs.getBool("is_licensed", false);
  const String savedTier = prefs.getString("tier", "STD");
  const String savedCode = normalizeCode(prefs.getString("act_code", ""));
  prefs.end();

  if (savedFlag && savedCode.length() > 0) {
    const String expected = computeExpectedCode(deviceId_, savedTier);
    if (constantTimeEquals(savedCode, expected)) {
      licensed_ = true;
      tier_ = savedTier;
      return;
    }
  }
  licensed_ = false;
  tier_ = "STD";
}

bool LicenseManager::activateWithCode(const String &rawCode) {
  const String normalized = normalizeCode(rawCode);
  if (normalized.length() == 0) return false;

  const char *tiers[] = {"PRO", "STD"};
  for (const char *candidateTier : tiers) {
    const String expected = computeExpectedCode(getDeviceId(), String(candidateTier));
    if (constantTimeEquals(normalized, expected)) {
      Preferences prefs;
      if (prefs.begin(kLicenseNs, false)) {
        prefs.putBool("is_licensed", true);
        prefs.putString("tier", candidateTier);
        prefs.putString("act_code", normalized);
        prefs.end();
      }
      licensed_ = true;
      tier_ = candidateTier;
      return true;
    }
  }
  return false;
}

void LicenseManager::revoke() {
  Preferences prefs;
  if (prefs.begin(kLicenseNs, false)) {
    prefs.clear();
    prefs.end();
  }
  licensed_ = false;
  tier_ = "STD";
}

String LicenseManager::computeDefaultApPassword(const String &deviceId) {
  String cleanId = deviceId;
  cleanId.trim();
  cleanId.toUpperCase();
  if (cleanId.length() == 0) cleanId = "JWS-000000-0000";

  const String msg = "wifi-ap:" + cleanId;
  uint8_t hmac[32];
  const mbedtls_md_info_t *mdInfo = mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
  mbedtls_md_context_t ctx;
  mbedtls_md_init(&ctx);
  mbedtls_md_setup(&ctx, mdInfo, 1);
  mbedtls_md_hmac_starts(&ctx, (const uint8_t *)JWS_LICENSE_SECRET, strlen(JWS_LICENSE_SECRET));
  mbedtls_md_hmac_update(&ctx, (const uint8_t *)msg.c_str(), msg.length());
  mbedtls_md_hmac_finish(&ctx, hmac);
  mbedtls_md_free(&ctx);

  char buf[16];
  snprintf(buf, sizeof(buf), "JWS@%02X%02X%02X%02X", hmac[0], hmac[1], hmac[2], hmac[3]);
  return String(buf);
}
