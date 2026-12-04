#include "license_manager.h"
#include "Definition.h"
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

static bool bacaAngkaSampai(const char *&p, char delim, uint32_t &outVal) {
  if (!p || *p < '0' || *p > '9') return false;
  uint32_t v = 0;
  while (*p >= '0' && *p <= '9') {
    if (v > 65535UL) return false;
    v = v * 10UL + (uint32_t)(*p - '0');
    ++p;
  }
  if (delim != '\0') {
    if ((*p != delim) && !(delim == 'x' && (*p == 'X'))) return false;
    ++p;
  }
  outVal = v;
  return v > 0;
}

bool LicenseManager::parseNormalizedCode(
    const String &rawCode,
    String &tierOut,
    uint16_t &panelWOut,
    uint16_t &panelHOut,
    uint8_t &colsOut,
    uint8_t &rowsOut,
    uint32_t &epochOut,
    String &sigB64Out,
    String &normOut) {
  char clean[144];
  size_t len = 0;
  for (size_t i = 0; i < rawCode.length() && len + 1 < sizeof(clean); ++i) {
    const char c = rawCode.charAt(i);
    if (c == ' ' || c == '\t' || c == '\r' || c == '\n') continue;
    clean[len++] = c;
  }
  clean[len] = '\0';
  if (len < 105 || len > 130) return false;
  if (strncasecmp(clean, "JWS2.", 5) != 0) return false;

  const char tc = (char)toupper((unsigned char)clean[5]);
  if ((tc != 'P' && tc != 'S') || clean[6] != '.') return false;

  const char *p = clean + 7;
  uint32_t pw = 0, ph = 0, cols = 0, rows = 0, ep = 0;
  if (!bacaAngkaSampai(p, 'x', pw) || !bacaAngkaSampai(p, '.', ph) ||
      !bacaAngkaSampai(p, 'x', cols) || !bacaAngkaSampai(p, '.', rows) ||
      !bacaAngkaSampai(p, '.', ep)) {
    return false;
  }
  if (pw < 8 || pw > 255 || ph < 8 || ph > 255 || cols < 1 || cols > 6 || rows < 1 || rows > 6) {
    return false;
  }
  uint8_t tmp[64];
  String sigStr(p);
  if (!decodeBase64Url64(sigStr, tmp)) return false;

  tierOut = (tc == 'P') ? "PRO" : "STD";
  panelWOut = (uint16_t)pw;
  panelHOut = (uint16_t)ph;
  colsOut = (uint8_t)cols;
  rowsOut = (uint8_t)rows;
  epochOut = ep;
  sigB64Out = sigStr;
  char nbuf[136];
  snprintf(nbuf, sizeof(nbuf), "JWS2.%c.%lu" "x" "%lu.%lu" "x" "%lu.%lu.%s",
           tc, (unsigned long)pw, (unsigned long)ph,
           (unsigned long)cols, (unsigned long)rows, (unsigned long)ep, p);
  normOut = nbuf;
  return true;
}

String LicenseManager::normalizeCode(const String &rawCode) {
  String tier, sigB64, norm;
  uint16_t pw = 0, ph = 0;
  uint8_t cols = 0, rows = 0;
  uint32_t ep = 0;
  return parseNormalizedCode(rawCode, tier, pw, ph, cols, rows, ep, sigB64, norm) ? norm : String("");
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
    const String &deviceId,
    const String &tier,
    uint16_t panelW,
    uint16_t panelH,
    uint8_t cols,
    uint8_t rows,
    uint32_t epoch,
    const String &rawCode,
    String *errOut) {
  String parsedTier, sigB64, norm;
  uint16_t cw = 0, ch = 0;
  uint8_t cc = 0, cr = 0;
  uint32_t cep = 0;
  char ebuf[128];
  if (!parseNormalizedCode(rawCode, parsedTier, cw, ch, cc, cr, cep, sigB64, norm)) {
    if (errOut) *errOut = "Format kode harus JWS2.<P|S>.<LxT>.<KxB>.<Sesi>.<Sig>";
    return false;
  }
  if (parsedTier != tier) {
    if (errOut) *errOut = "Tier lisensi tidak cocok";
    return false;
  }
  if (cw != panelW || ch != panelH || cc != cols || cr != rows) {
    if (errOut) {
      snprintf(ebuf, sizeof(ebuf), "Kode panel %ux%u (%ux%u) != aktif %ux%u (%ux%u)",
               cw, ch, cc, cr, panelW, panelH, cols, rows);
      *errOut = ebuf;
    }
    return false;
  }
  if (cep != epoch) {
    if (errOut) {
      snprintf(ebuf, sizeof(ebuf), "Kode sesi #%lu hangus, buat kode Sesi #%lu",
               (unsigned long)cep, (unsigned long)epoch);
      *errOut = ebuf;
    }
    return false;
  }

  uint8_t sig64[64];
  if (!decodeBase64Url64(sigB64, sig64)) return false;

  char msg[96];
  const int mLen = snprintf(
      msg, sizeof(msg), "JWS-LIC2:%s:%s:%ux%u:%ux%u:%lu",
      deviceId.c_str(), tier.c_str(), panelW, panelH, cols, rows, (unsigned long)epoch);
  uint8_t hash32[32];
  if (mLen <= 0 || mbedtls_md(mbedtls_md_info_from_type(MBEDTLS_MD_SHA256),
                              (const uint8_t *)msg, (size_t)mLen, hash32) != 0) {
    return false;
  }
  const bool ok = verifyEcdsaP256(hash32, sig64);
  if (!ok && errOut) *errOut = "Tanda tangan ECDSA tidak valid";
  return ok;
}

void LicenseManager::begin() {
  deviceId_ = getDeviceId();
  epoch_ = 1;
  Preferences prefs;
  if (!prefs.begin(kLicenseNs, true)) {
    licensed_ = false;
    return;
  }
  const uint32_t savedEpoch = prefs.getUInt("lic_epoch", 1);
  epoch_ = savedEpoch > 0 ? savedEpoch : 1;
  const bool savedFlag = prefs.getBool("is_licensed", false);
  const String savedTier = prefs.getString("tier", "STD");
  const String savedCode = normalizeCode(prefs.getString("act_code", ""));
  prefs.end();

  if (savedFlag && savedCode.length() > 0 &&
      verifySignedLicense(
          deviceId_, savedTier, cfg_panel_width, cfg_panel_height, cfg_panel_cols,
          cfg_panel_rows, epoch_, savedCode)) {
    licensed_ = true;
    tier_ = savedTier;
    return;
  }
  licensed_ = false;
  tier_ = "STD";
}

bool LicenseManager::activateWithCode(const String &rawCode) {
  lastErr_ = "";
  String candidateTier, sigB64, normalized;
  uint16_t pw = 0, ph = 0;
  uint8_t cols = 0, rows = 0;
  uint32_t ep = 0;
  if (!parseNormalizedCode(rawCode, candidateTier, pw, ph, cols, rows, ep, sigB64, normalized)) {
    lastErr_ = "Format kode tidak valid (wajib JWS2.<P|S>.<LxT>.<KxB>.<Sesi>.<Sig>)";
    return false;
  }

  const String devId = getDeviceId();
  if (!verifySignedLicense(
          devId, candidateTier, cfg_panel_width, cfg_panel_height, cfg_panel_cols,
          cfg_panel_rows, epoch_, normalized, &lastErr_)) {
    return false;
  }

  Preferences prefs;
  if (prefs.begin(kLicenseNs, false)) {
    prefs.putUInt("lic_epoch", epoch_);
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
    prefs.putBool("is_licensed", false);
    prefs.remove("tier");
    prefs.remove("act_code");
    if (epoch_ == 0) epoch_ = 1;
    prefs.putUInt("lic_epoch", epoch_);
    prefs.end();
  }
  licensed_ = false;
  tier_ = "STD";
}

bool LicenseManager::bumpEpochAndRevoke() {
  epoch_++;
  if (epoch_ == 0) epoch_ = 1;
  Preferences prefs;
  bool ok = false;
  if (prefs.begin(kLicenseNs, false)) {
    prefs.putUInt("lic_epoch", epoch_);
    prefs.putBool("is_licensed", false);
    prefs.remove("tier");
    prefs.remove("act_code");
    prefs.end();
    ok = true;
  }
  licensed_ = false;
  tier_ = "STD";
  lastErr_ = "Panel diubah - lisensi dicabut, wajib buat kode baru";
  return ok;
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
