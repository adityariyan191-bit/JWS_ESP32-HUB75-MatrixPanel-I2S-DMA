#include "web_sync.h"
#include "Bagian_Remot_Wifi.h"
#include "Definition.h"
#include "Tampilan.h"
#include "WebHandler.h"
#include "cloud_ca.h"
#include "config.h"
#include "jws_display.h"
#include "license_manager.h"
#include "ota_capsule.h"
#include "storage_manager.h"
#include <ArduinoJson.h>
#include <ESPmDNS.h>
#include <HTTPClient.h>
#include <Update.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <mbedtls/md.h>

static StaConnState gStaState = STA_DISABLED_NO_CREDS;
static uint32_t gStaStartedAt = 0;
static uint32_t gStaBootCycleAt = 0;
static uint32_t gLastSyncAt = 0;
static uint32_t gLastRetryAt = 0;
static bool gInitialSyncDone = false;
static uint64_t gAppliedConfigVer = 0;
static bool gConfigVerLoaded = false;
static WifiCreds gStaCreds;
static WiFiClient gPlainClient;
static WiFiClientSecure gTlsClient;

// Baca payload HTTP ke JSON via satu templat String agar ukuran kode ArduinoJson tetap ringkas
static DeserializationError parseHttpJson(HTTPClient &http, JsonDocument &doc) {
  String body = http.getString();
  return deserializeJson(doc, body.c_str());
}

static bool beginHttpWithUrl(HTTPClient &http, const String &url, uint16_t timeoutMs = 5000) {
  http.setFollowRedirects(HTTPC_STRICT_FOLLOW_REDIRECTS);
  http.setReuse(true);
  http.setTimeout(timeoutMs);
  if (url.startsWith("https://")) {
    gTlsClient.setCACert(kJwsCloudRootCa);
    return http.begin(gTlsClient, url);
  }
  return http.begin(gPlainClient, url);
}

static bool streamOtaWithSha256(HTTPClient &http, int expectedSize, const String &expectedSha256, String &statusOut) {
  int contentLen = http.getSize();
  if (contentLen <= 0) contentLen = expectedSize;

  OtaCapsuleDecoder decoder;
  if (!decoder.begin(getActivePcbType(), statusOut)) {
    return false;
  }

  mbedtls_md_context_t shaCtx;
  mbedtls_md_init(&shaCtx);
  const bool checkSha = expectedSha256.length() == 64;
  if (checkSha) {
    mbedtls_md_setup(&shaCtx, mbedtls_md_info_from_type(MBEDTLS_MD_SHA256), 0);
    mbedtls_md_starts(&shaCtx);
  }

  WiFiClient *stream = http.getStreamPtr();
  uint8_t buf[1024];
  size_t totalRead = 0;
  uint32_t lastDataMs = millis();

  while (http.connected() && (contentLen <= 0 || (int)totalRead < contentLen)) {
    size_t avail = stream->available();
    if (avail > 0) {
      size_t toRead = avail < sizeof(buf) ? avail : sizeof(buf);
      int readBytes = stream->readBytes(buf, toRead);
      if (readBytes > 0) {
        if (checkSha) {
          mbedtls_md_update(&shaCtx, buf, (size_t)readBytes);
        }
        if (!decoder.write(buf, (size_t)readBytes, statusOut)) {
          if (checkSha) mbedtls_md_free(&shaCtx);
          return false;
        }
        totalRead += (size_t)readBytes;
        lastDataMs = millis();
      }
    } else {
      if ((millis() - lastDataMs) > 15000UL) break;
      delay(2);
    }
  }

  if (checkSha) {
    uint8_t digest[32];
    mbedtls_md_finish(&shaCtx, digest);
    mbedtls_md_free(&shaCtx);
    char hex[65];
    for (int i = 0; i < 32; ++i) snprintf(hex + i * 2, 3, "%02x", digest[i]);
    hex[64] = '\0';
    if (!expectedSha256.equalsIgnoreCase(String(hex))) {
      decoder.abort();
      statusOut = "SHA-256 paket OTA tidak cocok";
      return false;
    }
  }

  if (contentLen > 0 && totalRead != (size_t)contentLen) {
    decoder.abort();
    statusOut = "Unduhan paket OTA terputus";
    return false;
  }
  return decoder.finalize(statusOut);
}

bool performCloudOta(String &statusOut) {
  if (WiFi.status() != WL_CONNECTED) {
    statusOut = "WiFi STA belum terhubung ke router internet";
    return false;
  }
  String cloudUrl;
  bool autoOta = false;
  loadCloudConfig(cloudUrl, autoOta);
  if (cloudUrl.length() == 0) {
    statusOut = "URL Portal Web belum diatur";
    return false;
  }

  const String devId = licenseManager.getDeviceId();
  uint8_t pcb = getActivePcbType();
  if (pcb < 1 || pcb > 4) pcb = 0; // Mode Custom GPIO memakai rilis universal

  // Coba endpoint /api/firmware/check (sesuai Blueprint Lisensi/RBAC), fallback ke /api/public/firmware/latest
  String checkUrl = cloudUrl + "/api/firmware/check?device_id=" + devId +
                    "&current_version=" + String(FIRMWARE_VERSION_CODE) +
                    "&pcb=" + String(pcb);

  HTTPClient http;
  int code = -1;
  DynamicJsonDocument doc(768);
  DeserializationError err = DeserializationError::EmptyInput;

  const String devProof = LicenseManager::computeDeviceSyncProof(devId);
  if (beginHttpWithUrl(http, checkUrl, 10000)) {
    http.addHeader("X-JWS-Proof", devProof);
    code = http.GET();
    if (code == 200) {
      err = parseHttpJson(http, doc);
    }
    http.end();
  }

  if (code != 200) {
    String fallbackUrl = cloudUrl + "/api/public/firmware/latest?pcb=" + String(pcb) +
                         "&device_id=" + devId;
    if (!beginHttpWithUrl(http, fallbackUrl, 10000)) {
      statusOut = "Gagal koneksi ke URL portal";
      return false;
    }
    http.addHeader("X-JWS-Proof", devProof);
    code = http.GET();
    if (code != 200) {
      char sBuf[48];
      snprintf(sBuf, sizeof(sBuf), "Gagal cek versi (HTTP %d)", code);
      statusOut = sBuf;
      http.end();
      return false;
    }
    err = parseHttpJson(http, doc);
    http.end();
  }

  if (err) {
    statusOut = "Respons manifest tidak valid";
    return false;
  }

  String remoteVer = doc["version"].as<String>();
  String binUrl = doc["url"].as<String>();
  String expectedSha = doc["sha256"].as<String>();
  int expectedSize = doc["size"] | 0;

  if (remoteVer == FIRMWARE_VERSION || binUrl.length() == 0) {
    statusOut = "Firmware sudah versi terbaru";
    return false;
  }

  HTTPClient dlHttp;
  if (!beginHttpWithUrl(dlHttp, binUrl, 15000)) {
    statusOut = "Gagal membuka URL download .bin";
    return false;
  }
  int dlCode = dlHttp.GET();
  if (dlCode != 200) {
    char sBuf[40];
    snprintf(sBuf, sizeof(sBuf), "Download gagal (HTTP %d)", dlCode);
    statusOut = sBuf;
    dlHttp.end();
    return false;
  }

  drawImmediateStatusScreen("CLOUD OTA...", remoteVer);
  const bool ok = streamOtaWithSha256(dlHttp, expectedSize, expectedSha, statusOut);
  dlHttp.end();
  if (!ok) return false;

  if (ACTIVE_PIN.BUZZ != -1) {
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON);
    delay(200);
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
  }
  statusOut = "Update berhasil, restart...";
  return true;
}

static void terapkanStatusLisensiJson(JsonObjectConst licObj) {
  if (licObj.isNull()) return;
  bool revoked = licObj["revoked"] | false;
  bool licensed = licObj["licensed"] | false;
  String actCode = licObj["activationCode"].as<String>();
  if (revoked) {
    if (licenseManager.isActivated()) {
      licenseManager.revoke();
    }
  } else if (licensed && actCode.length() > 0 && !licenseManager.isActivated()) {
    if (licenseManager.activateWithCode(actCode)) {
      setLedStatusBanner("LISENSI AKTIF - TERIMA KASIH", 4000, false);
    }
  }
}

static void checkZeroTouchLicense(const String &cloudUrl) {
  if (WiFi.status() != WL_CONNECTED || cloudUrl.length() == 0) return;

  HTTPClient http;
  const String devId = licenseManager.getDeviceId();
  char urlBuf[160];
  snprintf(urlBuf, sizeof(urlBuf),
           "%s/api/device/status?id=%s&pw=%u&ph=%u&pc=%u&pr=%u&ep=%lu",
           cloudUrl.c_str(), devId.c_str(),
           cfg_panel_width, cfg_panel_height, cfg_panel_cols, cfg_panel_rows,
           (unsigned long)licenseManager.getLicenseEpoch());
  if (!beginHttpWithUrl(http, urlBuf, 5000)) return;
  http.addHeader("X-JWS-Proof", LicenseManager::computeDeviceSyncProof(devId));

  int code = http.GET();
  if (code == 200) {
    DynamicJsonDocument doc(768);
    if (!parseHttpJson(http, doc)) {
      terapkanStatusLisensiJson(doc.as<JsonObjectConst>());
    }
  }
  http.end();
}

bool syncWithCloudPortal(String &statusOut) {
  if (WiFi.status() != WL_CONNECTED) {
    statusOut = "STA offline";
    return false;
  }
  String cloudUrl;
  bool autoOta = false;
  loadCloudConfig(cloudUrl, autoOta);
  if (cloudUrl.length() == 0) {
    statusOut = "Cloud URL kosong";
    return false;
  }

  if (!gConfigVerLoaded) {
    gAppliedConfigVer = getAppliedConfigVer();
    gConfigVerLoaded = true;
  }

  // Jika belum teraktivasi, cek /api/device/status; saat aktif cukup 1x HTTPS /api/public/device/sync
  if (!licenseManager.isActivated()) {
    checkZeroTouchLicense(cloudUrl);
  }

  HTTPClient http;
  if (!beginHttpWithUrl(http, cloudUrl + "/api/public/device/sync", 5000)) {
    statusOut = "Gagal koneksi sync";
    return false;
  }
  http.addHeader("Content-Type", "application/json");
  http.addHeader("X-JWS-Proof", LicenseManager::computeDeviceSyncProof(licenseManager.getDeviceId()));

  int code = -1;
  {
    DynamicJsonDocument payload(2048);
    payload["deviceId"] = licenseManager.getDeviceId();
    String masjid = bacaEEPROMString(550, 69);
    payload["name"] = masjid.length() > 0 ? masjid : "JWS Al-JANNAH";
    payload["firmwareVersion"] = FIRMWARE_VERSION;
    payload["firmwareVersionCode"] = FIRMWARE_VERSION_CODE;
    payload["hardwareVariant"] = HARDWARE_VARIANT;
    payload["pcbType"] = getActivePcbType();
    payload["ipAddress"] = WiFi.localIP().toString();
    payload["mode"] = "STA";
    payload["isLicensed"] = licenseManager.isActivated();
    payload["licenseTier"] = licenseManager.getTier();
    payload["licenseEpoch"] = licenseManager.getLicenseEpoch();
    payload["panelWidth"] = cfg_panel_width;
    payload["panelHeight"] = cfg_panel_height;
    payload["panelCols"] = cfg_panel_cols;
    payload["panelRows"] = cfg_panel_rows;
    payload["updatedBy"] = "esp32";
    payload["ackConfigVersion"] = gAppliedConfigVer;

    JsonObject snap = payload.createNestedObject("settingsSnapshot");
    snap["kecerahan"] = Prm.kecerahan;
    snap["display_mode"] = getDisplayMode();
    snap["iqom1"] = Iqomah[1];
    snap["iqom4"] = Iqomah[4];
    snap["iqom5"] = Iqomah[5];
    snap["iqom6"] = Iqomah[6];
    snap["iqom7"] = Iqomah[7];
    snap["latitude"] = Prm.latitude;
    snap["longitude"] = Prm.longitude;
    snap["zonawaktu"] = Prm.zonawaktu;
    snap["n_masjid"] = masjid;
    snap["teks_jumat"] = bacaEEPROMString(710, 69);
    snap["teks_kas"] = bacaEEPROMString(1520, 139);
    static const char *const kJumatKeys[5] = {
        "jumat_legi", "jumat_pahing", "jumat_pon", "jumat_wage", "jumat_kliwon"};
    for (uint8_t i = 0; i < 5; i++) {
      snap[kJumatKeys[i]] = getJumatPasaranText(i);
    }

    String body;
    serializeJson(payload, body);
    code = http.POST(body);
  }
  if (code != 200) {
    char sBuf[28];
    snprintf(sBuf, sizeof(sBuf), "Sync HTTP %d", code);
    statusOut = sBuf;
    http.end();
    return false;
  }

  DynamicJsonDocument resp(3072);
  DeserializationError err = parseHttpJson(http, resp);
  http.end();
  if (err) {
    statusOut = "Payload sync tidak valid";
    return false;
  }

  // Perbarui status aktivasi/pencabutan lisensi sekaligus dari respons sync tunggal
  JsonObjectConst licObj = resp["license"];
  if (!licObj.isNull()) {
    terapkanStatusLisensiJson(licObj);
  }

  // Terapkan konfigurasi dari Web Server (termasuk hardware/panel/pinout bila ada & valid)
  bool hwRestartPending = false;
  JsonObjectConst pending = resp["pendingConfig"];
  if (!pending.isNull()) {
    uint64_t incomingVer = pending["configVersion"].as<uint64_t>();
    if (pending.size() > 0 && (incomingVer == 0 || incomingVer != gAppliedConfigVer)) {
      if (applyJsonSettingsPatch(pending, true, true, hwRestartPending)) {
        if (incomingVer > 0) {
          gAppliedConfigVer = incomingVer;
          saveAppliedConfigVer(incomingVer);
        }
        if (licenseManager.isActivated()) {
          setLedStatusBanner("CONFIG UPDATED", 3500, false);
        }
        Serial.println("Sync cfg OK");
      }
    }
  }

  const bool shouldUpdate = resp["shouldUpdateFirmware"] | false;
  statusOut = "Tersinkron ke cloud";

  if (shouldUpdate && autoOta) {
    String otaMsg;
    if (performCloudOta(otaMsg)) {
      delay(400);
      ESP.restart();
    }
  }
  if (hwRestartPending) {
    saveLastModeBeforeRestart(JWS_MODE_STA);
    delay(400);
    ESP.restart();
  }
  return true;
}

void initWifiStaMode(const WifiCreds &creds) {
  gStaCreds = creds;
  WiFi.disconnect(true, true);

  if (!creds.hasStaCreds || creds.staSsid.length() == 0) {
    WiFi.mode(WIFI_OFF);
    gStaState = STA_DISABLED_NO_CREDS;
    Serial.println("STA: NO CREDS");
    setLedStatusBanner("NO WIFI CREDS", 6000, false);
    return;
  }

  WiFi.persistent(false);
  WiFi.mode(WIFI_STA);
  WiFi.begin(creds.staSsid.c_str(), creds.staPassword.c_str());
  gStaState = STA_CONNECTING;
  gStaStartedAt = millis();
  gStaBootCycleAt = gStaStartedAt;
  gInitialSyncDone = false;
  Serial.printf("STA->%s\n", creds.staSsid.c_str());
  setLedStatusBanner("CONNECTING WIFI...", 0, true);
}

StaConnState getStaConnState() {
  return gStaState;
}

void handleWebSyncLoop() {
  if (gStaState == STA_DISABLED_NO_CREDS) return;

  const uint32_t nowMs = millis();

  if (gStaState == STA_CONNECTING) {
    if (WiFi.status() == WL_CONNECTED) {
      gStaState = STA_ONLINE;
      if (!gStaCreds.staVerifiedOk) {
        gStaCreds.staVerifiedOk = true;
        saveStaModeFlags(true, true, false, true);
      }
      Serial.println("STA IP:" + WiFi.localIP().toString());
      if (MDNS.begin("jws")) {
        MDNS.addService("http", "tcp", 80);
      }
      server.begin();
      setupWebServer();
      setLedStatusBanner("ONLINE - READY " + WiFi.localIP().toString(), 4000, false);
      gLastSyncAt = nowMs;
      String msg;
      syncWithCloudPortal(msg);
      gInitialSyncDone = true;
      return;
    }

    if ((nowMs - gStaStartedAt) >= STA_CONNECT_TIMEOUT_MS) {
      gStaState = STA_FAILED;
      gLastRetryAt = nowMs;
      WiFi.disconnect(true);
      Serial.println("STA timeout");
      setLedStatusBanner("WIFI FAILED", 5000, false);
    }
    return;
  }

  if (gStaState == STA_FAILED) {
    // Jika kredensial STA baru gagal tersambung > 45 detik, kembali otomatis ke Mode AP agar tidak terkunci
    if (!gStaCreds.staVerifiedOk && (nowMs - gStaBootCycleAt) >= 45000UL) {
      Serial.println("STA->AP");
      drawImmediateStatusScreen("WIFI GAGAL", "KEMBALI MODE AP");
      saveStaModeFlags(false, false, true, true);
      delay(500);
      ESP.restart();
    }
    if ((nowMs - gLastRetryAt) >= 30000UL && gStaCreds.staSsid.length() > 0) {
      WiFi.begin(gStaCreds.staSsid.c_str(), gStaCreds.staPassword.c_str());
      gStaState = STA_CONNECTING;
      gStaStartedAt = nowMs;
    }
    return;
  }

  if (gStaState == STA_ONLINE) {
    if (WiFi.status() != WL_CONNECTED) {
      gStaState = STA_CONNECTING;
      gStaStartedAt = nowMs;
      setLedStatusBanner("CONNECTING WIFI...", 0, true);
      return;
    }
    const uint32_t interval = licenseManager.isActivated() ? STA_SYNC_INTERVAL_MS : STA_UNLICENSED_POLL_MS;
    if (!gInitialSyncDone || (nowMs - gLastSyncAt) >= interval) {
      gInitialSyncDone = true;
      gLastSyncAt = nowMs;
      String msg;
      syncWithCloudPortal(msg);
    }
  }
}
