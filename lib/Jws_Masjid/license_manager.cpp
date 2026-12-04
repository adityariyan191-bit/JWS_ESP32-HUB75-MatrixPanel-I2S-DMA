#include "license_manager.h"
#include "secrets.h"
#include <Preferences.h>
#include <mbedtls/ecdsa.h>
#include <mbedtls/ecp.h>
#include <mbedtls/md.h>

LicenseManager licenseManager;

static const char *kLicenseNs = "nvs_license";

static int base64UrlCharVal(char c) {
  if (c >= 'A' && c <= 'Z') return c - 'A';
  if (c >= 'a' && c <= 'z') return (c - 'a') + 26;
  if (c >= '0' && c <= '9') return (c - '0') + 52;
  if (c == '-') return 62;
  if (c == '_') return 63;
  return -1;
}

static bool decodeBase64Url64(const String &b64, uint8_t out[64]) {
  if (b64.length() != 86) return false;
  int o = 0;
  for (int i = 0; i < 84; i += 4) {
    const int a = base64UrlCharVal(b64.charAt(i));
    const int b = base64UrlCharVal(b64.charAt(i + 1));
    const int c = base64UrlCharVal(b64.charAt(i + 2));
    const int d = base64UrlCharVal(b64.charAt(i + 3));
    if (a < 0 || b < 0 || c < 0 || d < 0) return false;
    out[o++] = (uint8_t)((a << 2) | (b >> 4));
    out[o++] = (uint8_t)(((b & 0x0F) << 4) | (c >> 2));
    out[o++] = (uint8_t)(((c & 0x03) << 6) | d);
  }
  const int a = base64UrlCharVal(b64.charAt(84));
  const int b = base64UrlCharVal(b64.charAt(85));
  if (a < 0 || b < 0 || (b & 0x0F) != 0) return false;
  out[63] = (uint8_t)((a << 2) | (b >> 4));
  return true;
}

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
  String clean;
  clean.reserve(rawCode.length());
  for (size_t i = 0; i < rawCode.length(); ++i) {
    char c = rawCode.charAt(i);
    if (c == ' ' || c == '\t' || c == '\r' || c == '\n') continue;
    clean += c;
  }
  // Format resmi ECDSA P-256: JWS1.<P|S>.<86-char-base64url> (total 93 karakter)
  if (clean.length() != 93 || clean.charAt(4) != '.' || clean.charAt(6) != '.') {
    return "";
  }
  String prefix = clean.substring(0, 4);
  prefix.toUpperCase();
  if (prefix != "JWS1") return "";

  const char tChar = (char)toupper((unsigned char)clean.charAt(5));
  if (tChar != 'P' && tChar != 'S') return "";

  const String body = clean.substring(7);
  uint8_t tmp[64];
  if (!decodeBase64Url64(body, tmp)) return "";
  return String("JWS1.") + tChar + "." + body;
}

bool LicenseManager::verifyEcdsaP256(const uint8_t hash32[32], const uint8_t sig64[64]) {
  mbedtls_ecp_group grp;
  mbedtls_ecp_point Q;
  mbedtls_mpi r, s;
  mbedtls_ecp_group_init(&grp);
  mbedtls_ecp_point_init(&Q);
  mbedtls_mpi_init(&r);
  mbedtls_mpi_init(&s);

  const bool ok =
      (mbedtls_ecp_group_load(&grp, MBEDTLS_ECP_DP_SECP256R1) == 0) &&
      (mbedtls_ecp_point_read_binary(&grp, &Q, kJwsAuthPubKey, sizeof(kJwsAuthPubKey)) == 0) &&
      (mbedtls_mpi_read_binary(&r, sig64, 32) == 0) &&
      (mbedtls_mpi_read_binary(&s, sig64 + 32, 32) == 0) &&
      (mbedtls_ecdsa_verify(&grp, hash32, 32, &Q, &r, &s) == 0);

  mbedtls_ecp_group_free(&grp);
  mbedtls_ecp_point_free(&Q);
  mbedtls_mpi_free(&r);
  mbedtls_mpi_free(&s);
  return ok;
}

bool LicenseManager::verifySignedLicense(
    const String &deviceId, const String &tier, const String &rawCode) {
  const String normalized = normalizeCode(rawCode);
  if (normalized.length() != 93) return false;

  const char expectedTierChar = (tier == "PRO") ? 'P' : 'S';
  if (normalized.charAt(5) != expectedTierChar) return false;

  uint8_t sig64[64];
  if (!decodeBase64Url64(normalized.substring(7), sig64)) return false;

  const String msg = "JWS-LIC1:" + deviceId + ":" + tier;
  uint8_t hash32[32];
  if (mbedtls_md(mbedtls_md_info_from_type(MBEDTLS_MD_SHA256),
                 (const uint8_t *)msg.c_str(),
                 msg.length(),
                 hash32) != 0) {
    return false;
  }
  return verifyEcdsaP256(hash32, sig64);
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

  if (savedFlag && savedCode.length() == 93 && verifySignedLicense(deviceId_, savedTier, savedCode)) {
    licensed_ = true;
    tier_ = savedTier;
    return;
  }
  licensed_ = false;
  tier_ = "STD";
}

bool LicenseManager::activateWithCode(const String &rawCode) {
  const String normalized = normalizeCode(rawCode);
  if (normalized.length() != 93) return false;

  const String candidateTier = (normalized.charAt(5) == 'P') ? "PRO" : "STD";
  const String devId = getDeviceId();
  if (!verifySignedLicense(devId, candidateTier, normalized)) {
    return false;
  }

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

void LicenseManager::revoke() {
  Preferences prefs;
  if (prefs.begin(kLicenseNs, false)) {
    prefs.clear();
    prefs.end();
  }
  licensed_ = false;
  tier_ = "STD";
}

static void hitungHmacHex(
    const char *secret, const String &msg, uint8_t out[32]) {
  const mbedtls_md_info_t *mdInfo = mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
  mbedtls_md_context_t ctx;
  mbedtls_md_init(&ctx);
  mbedtls_md_setup(&ctx, mdInfo, 1);
  mbedtls_md_hmac_starts(&ctx, (const uint8_t *)secret, strlen(secret));
  mbedtls_md_hmac_update(&ctx, (const uint8_t *)msg.c_str(), msg.length());
  mbedtls_md_hmac_finish(&ctx, out);
  mbedtls_md_free(&ctx);
}

String LicenseManager::computeDefaultApPassword(const String &deviceId) {
  String cleanId = deviceId;
  cleanId.trim();
  cleanId.toUpperCase();
  if (cleanId.length() == 0) cleanId = "JWS-000000-0000";

  uint8_t hmac[32];
  hitungHmacHex(JWS_WIFI_AP_SECRET, "wifi-ap:" + cleanId, hmac);

  char buf[16];
  snprintf(buf, sizeof(buf), "JWS@%02X%02X%02X%02X", hmac[0], hmac[1], hmac[2], hmac[3]);
  return String(buf);
}

String LicenseManager::computeDeviceSyncProof(const String &deviceId) {
  String cleanId = deviceId;
  cleanId.trim();
  cleanId.toUpperCase();

  uint8_t hmac[32];
  hitungHmacHex(JWS_DEVICE_SYNC_KEY, "sync:" + cleanId, hmac);

  char hex[25];
  for (int i = 0; i < 12; ++i) {
    snprintf(hex + i * 2, 3, "%02x", hmac[i]);
  }
  hex[24] = '\0';
  return String(hex);
}
