#include "WebHandler.h"
#include "WebPage.h"
#include "Bagian_Remot_Wifi.h"
#include "Definition.h"
#include "config.h"
#include "gpio_switch.h"
#include "jws_display.h"
#include "license_manager.h"
#include "ota_capsule.h"
#include "storage_manager.h"
#include "web_sync.h"
#include <ArduinoJson.h>
#include <Update.h>
#include <WiFi.h>

WebServer serverHTTP(80);
static bool gWebServerStarted = false;
static OtaCapsuleDecoder gHttpOtaDecoder;
static bool gHttpOtaRejectedLicense = false;
static String gHttpOtaErr;

static void beepFeedback(int ms = 100) {
  if (ACTIVE_PIN.BUZZ != -1) {
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON);
    delay(ms);
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
  }
}

static bool requireActivatedDevice() {
  if (licenseManager.isActivated()) return true;
  serverHTTP.send(403, "application/json", "{\"error\":\"Device Not Licensed\"}");
  return false;
}

void handleRoot() {
  serverHTTP.sendHeader("Content-Encoding", "gzip");
  serverHTTP.send_P(200, "text/html", reinterpret_cast<const char *>(WEB_PAGE_HTML_GZ), sizeof(WEB_PAGE_HTML_GZ));
}

void handleScanWifi() {
  int n = WiFi.scanNetworks();
  DynamicJsonDocument doc(2048);
  JsonArray networks = doc.createNestedArray("networks");

  for (int i = 0; i < n; ++i) {
    JsonObject net = networks.createNestedObject();
    net["ssid"] = WiFi.SSID(i);
    net["rssi"] = WiFi.RSSI(i);
    net["secure"] = (WiFi.encryptionType(i) != WIFI_AUTH_OPEN);
  }

  String response;
  serializeJson(doc, response);
  serverHTTP.send(200, "application/json", response);
}

void handlePostWifiConfig() {
  if (!serverHTTP.hasArg("plain")) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Body not received\"}");
    return;
  }

  DynamicJsonDocument doc(1024);
  if (deserializeJson(doc, serverHTTP.arg("plain"))) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Invalid JSON\"}");
    return;
  }

  WifiCreds creds;
  loadWifiCreds(creds);
  bool changed = false;

  // Mendukung format Blueprint POST /api/wifi ({ssid, password}) dan /api/wifi/config ({sta_ssid, sta_pw, ap_ssid, ap_pw})
  if (doc.containsKey("ssid")) {
    creds.staSsid = doc["ssid"].as<String>();
    creds.staSsid.trim();
    creds.hasStaCreds = creds.staSsid.length() > 0;
    creds.staModeEnabled = creds.hasStaCreds;
    creds.staVerifiedOk = false;
    changed = true;
  }
  if (doc.containsKey("password")) {
    creds.staPassword = doc["password"].as<String>();
    creds.staVerifiedOk = false;
    changed = true;
  }
  if (doc.containsKey("sta_ssid")) {
    creds.staSsid = doc["sta_ssid"].as<String>();
    creds.staSsid.trim();
    creds.hasStaCreds = creds.staSsid.length() > 0;
    creds.staModeEnabled = creds.hasStaCreds;
    creds.staVerifiedOk = false;
    changed = true;
  }
  if (doc.containsKey("sta_pw")) {
    creds.staPassword = doc["sta_pw"].as<String>();
    creds.staVerifiedOk = false;
    changed = true;
  }
  if (doc.containsKey("sta_mode")) {
    bool wantSta = (doc["sta_mode"].as<int>() == 1) || (doc["sta_mode"].as<bool>() == true);
    creds.staModeEnabled = wantSta && creds.hasStaCreds;
    changed = true;
  }
  const String devId = licenseManager.getDeviceId();
  const String autoSsid = bangunSsidDefaultJws(bacaNamaMasjidAktif(), devId);
  const String autoPw = LicenseManager::computeDefaultApPassword(devId);
  const bool mintaAuto =
      doc.containsKey("ap_ssid_auto") &&
      ((doc["ap_ssid_auto"].as<int>() == 1) || (doc["ap_ssid_auto"].as<bool>() == true));
  const bool mintaPwAuto =
      doc.containsKey("ap_pw_auto") &&
      ((doc["ap_pw_auto"].as<int>() == 1) || (doc["ap_pw_auto"].as<bool>() == true));
  if (mintaAuto) {
    creds.apSsid = autoSsid;
    creds.apCustom = false;
    changed = true;
  } else if (doc.containsKey("ap_ssid")) {
    String s = doc["ap_ssid"].as<String>();
    s.trim();
    if (s.length() == 0) {
      creds.apSsid = autoSsid;
      creds.apCustom = false;
    } else {
      creds.apSsid = s;
      creds.apCustom = (s != autoSsid && s != DEFAULT_AP_SSID);
    }
    changed = true;
  }
  if (mintaPwAuto) {
    creds.apPassword = autoPw;
    creds.apPwCustom = false;
    changed = true;
  } else if (doc.containsKey("ap_pw")) {
    String p = doc["ap_pw"].as<String>();
    if (p.length() == 0) {
      creds.apPassword = autoPw;
      creds.apPwCustom = false;
      changed = true;
    } else if (p.length() >= 8) {
      creds.apPassword = p;
      creds.apPwCustom = (p != autoPw && p != DEFAULT_AP_PW);
      changed = true;
    }
  }
  if (doc.containsKey("hide_ssid")) {
    creds.hideSsid = (doc["hide_ssid"].as<int>() == 1) || (doc["hide_ssid"].as<bool>() == true);
    changed = true;
  }

  const bool restartNow = (doc["restart_now"].as<int>() == 1) || (doc["restart_now"].as<bool>() == true);
  if (changed) {
    saveWifiCreds(creds, true);
    beepFeedback(80);
    const char *activeStr = (gpioSwitch.initialMode() == JWS_MODE_STA) ? "STA" : "AP";
    const char *nextStr = (creds.hasStaCreds && creds.staModeEnabled) ? "STA" : "AP";
    Serial.printf("WiFi creds saved to NVS (active=%s, next=%s, ap_ssid=%s, sta_ssid=%s)\n",
                  activeStr, nextStr, creds.apSsid.c_str(), creds.staSsid.c_str());

    StaticJsonDocument<384> resp;
    resp["status"] = "saved";
    resp["mode"] = activeStr;
    resp["next_boot_mode"] = nextStr;
    resp["ssid"] = creds.apSsid;
    resp["ap_custom"] = creds.apCustom ? 1 : 0;
    resp["sta_mode"] = creds.staModeEnabled ? 1 : 0;
    resp["restart_required"] = (strcmp(activeStr, nextStr) != 0);
    resp["restarting"] = restartNow;
    String out;
    serializeJson(resp, out);
    serverHTTP.send(200, "application/json", out);

    if (restartNow) {
      delay(400);
      ESP.restart();
    }
  } else {
    serverHTTP.send(200, "application/json", "{\"status\":\"no_change\"}");
  }
}

void handlePostWifiMode() {
  if (!serverHTTP.hasArg("plain")) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Body not received\"}");
    return;
  }
  StaticJsonDocument<256> doc;
  if (deserializeJson(doc, serverHTTP.arg("plain"))) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Invalid JSON\"}");
    return;
  }
  String reqMode = doc["mode"] | "";
  reqMode.toUpperCase();
  const bool wantSta = (reqMode == "STA");
  const bool wantAp = (reqMode == "AP");
  if (!wantSta && !wantAp) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Mode harus AP atau STA\"}");
    return;
  }

  WifiCreds creds;
  loadWifiCreds(creds);
  if (wantSta && (!creds.hasStaCreds || creds.staSsid.length() == 0)) {
    serverHTTP.send(400, "application/json", "{\"error\":\"SSID router STA belum dikonfigurasi\"}");
    return;
  }

  saveStaModeFlags(wantSta, creds.staVerifiedOk, true, false);
  const bool doRestart = !doc.containsKey("restart") ||
                         (doc["restart"].as<int>() == 1) ||
                         (doc["restart"].as<bool>() == true);
  beepFeedback(100);

  StaticJsonDocument<192> resp;
  resp["status"] = "ok";
  resp["next_boot_mode"] = wantSta ? "STA" : "AP";
  resp["restarting"] = doRestart;
  String out;
  serializeJson(resp, out);
  serverHTTP.send(200, "application/json", out);

  if (doRestart) {
    drawImmediateStatusScreen(wantSta ? "KE MODE STA..." : "KE MODE AP...", "RESTARTING...");
    delay(400);
    ESP.restart();
  }
}

void handleActivateDevice() {
  if (!serverHTTP.hasArg("plain")) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Body not received\"}");
    return;
  }
  StaticJsonDocument<256> doc;
  if (deserializeJson(doc, serverHTTP.arg("plain"))) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Invalid JSON\"}");
    return;
  }

  String code = doc["code"] | doc["activation_code"] | "";
  if (licenseManager.activateWithCode(code)) {
    beepFeedback(180);
    setLedStatusBanner("LISENSI AKTIF - TERIMA KASIH", 4000, false);
    StaticJsonDocument<256> resp;
    resp["status"] = "activated";
    resp["device_id"] = licenseManager.getDeviceId();
    resp["tier"] = licenseManager.getTier();
    resp["is_licensed"] = true;
    String out;
    serializeJson(resp, out);
    serverHTTP.send(200, "application/json", out);
  } else {
    serverHTTP.send(401, "application/json", "{\"error\":\"Invalid Activation Code\"}");
  }
}

void handleGetSettings() {
  DynamicJsonDocument doc(6144);
  populateJwsConfigJson(doc, true);
  String response;
  serializeJson(doc, response);
  serverHTTP.send(200, "application/json", response);
}

void handlePostSettings() {
  if (!requireActivatedDevice()) return;
  if (!serverHTTP.hasArg("plain")) {
    serverHTTP.send(400, "text/plain", "Body not received");
    return;
  }

  DynamicJsonDocument doc(4096);
  if (deserializeJson(doc, serverHTTP.arg("plain"))) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Failed to parse JSON\"}");
    return;
  }

  bool ignoredRestart = false;
  applyJsonSettingsPatch(doc.as<JsonVariantConst>(), false, true, ignoredRestart);
  beepFeedback();
  serverHTTP.send(200, "application/json", "{\"status\":\"success\"}");
}

void handlePostConfigImport() {
  if (!requireActivatedDevice()) return;
  if (!serverHTTP.hasArg("plain")) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Body JSON tidak diterima\"}");
    return;
  }
  DynamicJsonDocument doc(6144);
  DeserializationError derr = deserializeJson(doc, serverHTTP.arg("plain"));
  if (derr) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Format file JSON tidak valid\"}");
    return;
  }

  bool shouldRestart = false;
  String errMsg;
  if (!applyJsonSettingsPatch(doc.as<JsonVariantConst>(), true, true, shouldRestart, &errMsg)) {
    StaticJsonDocument<256> errDoc;
    errDoc["error"] = errMsg.length() > 0 ? errMsg : "Konfigurasi gagal diterapkan";
    String out;
    serializeJson(errDoc, out);
    serverHTTP.send(400, "application/json", out);
    return;
  }

  myDFPlayer.volume(PrmAudio.vol);
  if (shouldRestart) {
    saveLastModeBeforeRestart(gpioSwitch.initialMode());
    beepFeedback(200);
    serverHTTP.send(200, "application/json", "{\"status\":\"imported\",\"restart\":true}");
    delay(600);
    ESP.restart();
  } else {
    beepFeedback(120);
    serverHTTP.send(200, "application/json", "{\"status\":\"imported\",\"restart\":false}");
  }
}

void handlePostSystem() {
  if (!requireActivatedDevice()) return;
  if (!serverHTTP.hasArg("plain")) {
    serverHTTP.send(400, "text/plain", "Body not received");
    return;
  }

  DynamicJsonDocument doc(2048);
  if (deserializeJson(doc, serverHTTP.arg("plain"))) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Format JSON tidak valid\"}");
    return;
  }

  bool shouldRestart = false;
  String errMsg;
  if (!applyJsonSettingsPatch(doc.as<JsonVariantConst>(), true, true, shouldRestart, &errMsg)) {
    StaticJsonDocument<256> errDoc;
    errDoc["error"] = errMsg.length() > 0 ? errMsg : "Validasi sistem/pinout gagal";
    String out;
    serializeJson(errDoc, out);
    serverHTTP.send(400, "application/json", out);
    return;
  }

  if (shouldRestart) {
    saveLastModeBeforeRestart(gpioSwitch.initialMode());
    beepFeedback(200);
    serverHTTP.send(200, "application/json", "{\"status\":\"restarting\"}");
    delay(600);
    ESP.restart();
  } else {
    beepFeedback();
    serverHTTP.send(200, "application/json", "{\"status\":\"success\"}");
  }
}

void handleGetInfo() {
  DynamicJsonDocument doc(1536);
  WifiCreds wc;
  loadWifiCreds(wc);
  String cloudUrl;
  bool autoOta = false;
  loadCloudConfig(cloudUrl, autoOta);

  doc["version"] = FIRMWARE_VERSION;
  doc["version_code"] = FIRMWARE_VERSION_CODE;
  doc["hardware_variant"] = HARDWARE_VARIANT;
  doc["pcb_config"] = getActivePcbType();
  doc["uptime"] = millis() / 1000;
  doc["free_heap"] = ESP.getFreeHeap();
  doc["flash_size"] = ESP.getFlashChipSize();

  doc["ssid"] = wc.apSsid;
  doc["ap_custom"] = wc.apCustom;
  doc["ap_pw_custom"] = wc.apPwCustom;
  doc["default_ap_ssid"] = bangunSsidDefaultJws(bacaNamaMasjidAktif(), licenseManager.getDeviceId());
  doc["sta_ssid"] = wc.staSsid;
  doc["has_wifi_creds"] = wc.hasStaCreds;
  doc["mode"] = (gpioSwitch.initialMode() == JWS_MODE_STA) ? "STA" : "AP";
  doc["next_boot_mode"] = (wc.hasStaCreds && wc.staModeEnabled) ? "STA" : "AP";
  doc["sta_verified"] = wc.staVerifiedOk;
  doc["switch_pin"] = gpioSwitch.switchPin();
  doc["boot_count"] = getBootCount();
  doc["sta_state"] = (int)getStaConnState();

  doc["device_id"] = licenseManager.getDeviceId();
  doc["is_licensed"] = licenseManager.isActivated();
  doc["license_tier"] = licenseManager.getTier();
  doc["cloud_url"] = cloudUrl;
  doc["auto_ota"] = autoOta ? 1 : 0;
  doc["sta_connected"] = (WiFi.status() == WL_CONNECTED);

  doc["h_str"] = HIJRIAH_STR;
  doc["j_str"] = JAWA_STR;

  const char *pNames[] = {"Imsak", "Subuh", "Terbit", "Dhuha", "Dzuhur", "Ashar", "Maghrib", "Isya"};
  auto pArr = doc.createNestedArray("prayers");
  for (int i = 0; i < 8; i++) {
    auto pObj = pArr.createNestedObject();
    pObj["n"] = pNames[i];
    pObj["t"] = sholatT[i];
  }

  String response;
  serializeJson(doc, response);
  serverHTTP.send(200, "application/json", response);
}

void handleOTAUpdate() {
  HTTPUpload &upload = serverHTTP.upload();
  if (upload.status == UPLOAD_FILE_START) {
    gHttpOtaRejectedLicense = !licenseManager.isActivated();
    gHttpOtaErr = "";
    if (gHttpOtaRejectedLicense) {
      gHttpOtaDecoder.abort();
      Serial.println("[OTA] Rejected: Device Not Licensed");
      return;
    }
    Serial.printf("[OTA] Start encrypted capsule: %s\n", upload.filename.c_str());
    drawImmediateStatusScreen("TERIMA OTA...", "VERIFIKASI...");
    gHttpOtaDecoder.begin(getActivePcbType(), gHttpOtaErr);
  } else if (upload.status == UPLOAD_FILE_WRITE) {
    if (gHttpOtaRejectedLicense || gHttpOtaDecoder.hasFailed()) return;
    if (!gHttpOtaDecoder.write(upload.buf, upload.currentSize, gHttpOtaErr)) {
      Serial.printf("[OTA] Capsule write error: %s\n", gHttpOtaErr.c_str());
    }
  } else if (upload.status == UPLOAD_FILE_END) {
    if (gHttpOtaRejectedLicense || gHttpOtaDecoder.hasFailed()) return;
    if (gHttpOtaDecoder.finalize(gHttpOtaErr)) {
      Serial.printf("[OTA] Capsule verified & flashed: %s (%u B)\n",
                    gHttpOtaDecoder.versionString().c_str(),
                    (unsigned)gHttpOtaDecoder.payloadSize());
    } else {
      Serial.printf("[OTA] Capsule finalize error: %s\n", gHttpOtaErr.c_str());
    }
  } else if (upload.status == UPLOAD_FILE_ABORTED) {
    gHttpOtaDecoder.abort();
    gHttpOtaErr = "Unggahan OTA dibatalkan sebelum selesai";
  }
}

void handleOTADone() {
  if (gHttpOtaRejectedLicense) {
    gHttpOtaDecoder.abort();
    serverHTTP.send(403, "application/json", "{\"error\":\"Device Not Licensed\"}");
    return;
  }
  if (gHttpOtaDecoder.hasFailed() || gHttpOtaErr.length() > 0) {
    String err = gHttpOtaErr.length() > 0 ? gHttpOtaErr : "Paket OTA tidak valid";
    gHttpOtaDecoder.abort();
    serverHTTP.send(400, "text/plain", err);
    return;
  }
  saveLastModeBeforeRestart(gpioSwitch.initialMode());
  drawImmediateStatusScreen("OTA SUKSES", "RESTARTING...");
  beepFeedback(180);
  serverHTTP.send(200, "text/plain", "OK");
  delay(500);
  ESP.restart();
}

void handleGetAudio() {
  StaticJsonDocument<1536> doc;
  populateAudioJson(doc.to<JsonObject>());

  String output;
  serializeJson(doc, output);
  serverHTTP.send(200, "application/json", output);
}

void handlePostAudio() {
  if (!requireActivatedDevice()) return;
  if (!serverHTTP.hasArg("plain")) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Body not received\"}");
    return;
  }
  StaticJsonDocument<1536> doc;
  if (deserializeJson(doc, serverHTTP.arg("plain"))) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Invalid JSON\"}");
    return;
  }
  applyAudioJson(doc.as<JsonObjectConst>());

  EEPROM.put(1100, PrmAudio);
  EEPROM.commit();
  saveJwsConfigToLittleFs();
  myDFPlayer.volume(PrmAudio.vol);
  beepFeedback();
  serverHTTP.send(200, "application/json", "{\"status\":\"ok\"}");
}

void handleManualPlay() {
  if (!requireActivatedDevice()) return;
  if (serverHTTP.hasArg("plain")) {
    StaticJsonDocument<200> doc;
    deserializeJson(doc, serverHTTP.arg("plain"));
    int trk = doc["track"] | 1;
    myDFPlayer.play(trk);
    if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, HIGH);
    serverHTTP.send(200, "application/json", "{\"status\":\"playing\"}");
  }
}

void handleManualStop() {
  myDFPlayer.stop();
  if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, LOW);
  serverHTTP.send(200, "application/json", "{\"status\":\"stopped\"}");
}

void handleSetVolume() {
  if (!requireActivatedDevice()) return;
  if (serverHTTP.hasArg("plain")) {
    StaticJsonDocument<200> doc;
    deserializeJson(doc, serverHTTP.arg("plain"));
    int vol = doc["vol"] | 20;
    PrmAudio.vol = constrain(vol, 0, 30);
    myDFPlayer.volume(PrmAudio.vol);
    EEPROM.put(1100, PrmAudio);
    EEPROM.commit();
    serverHTTP.send(200, "application/json", "{\"status\":\"ok\"}");
  }
}

void handleGetCloudConfig() {
  String cloudUrl;
  bool autoOta = false;
  loadCloudConfig(cloudUrl, autoOta);

  StaticJsonDocument<384> doc;
  doc["cloud_url"] = cloudUrl;
  doc["device_id"] = licenseManager.getDeviceId();
  doc["auto_ota"] = autoOta ? 1 : 0;
  doc["sta_connected"] = (WiFi.status() == WL_CONNECTED);
  doc["version"] = FIRMWARE_VERSION;
  doc["is_licensed"] = licenseManager.isActivated();
  doc["license_tier"] = licenseManager.getTier();
  String out;
  serializeJson(doc, out);
  serverHTTP.send(200, "application/json", out);
}

void handlePostCloudConfig() {
  if (!serverHTTP.hasArg("plain")) {
    serverHTTP.send(400, "text/plain", "Body not received");
    return;
  }
  StaticJsonDocument<384> doc;
  if (deserializeJson(doc, serverHTTP.arg("plain"))) {
    serverHTTP.send(400, "text/plain", "Invalid JSON");
    return;
  }
  const bool hasUrl = doc.containsKey("cloud_url");
  const bool hasAuto = doc.containsKey("auto_ota");
  saveCloudConfig(
      hasUrl ? doc["cloud_url"].as<String>() : "",
      hasAuto ? (doc["auto_ota"].as<uint8_t>() == 1) : false,
      hasUrl,
      hasAuto);
  beepFeedback();
  serverHTTP.send(200, "application/json", "{\"status\":\"ok\"}");
}

void handleCloudOtaTrigger() {
  String msg;
  bool ok = performCloudOta(msg);
  StaticJsonDocument<256> doc;
  doc["ok"] = ok;
  doc["message"] = msg;
  String out;
  serializeJson(doc, out);
  serverHTTP.send(ok ? 200 : 400, "application/json", out);
  if (ok) {
    saveLastModeBeforeRestart(gpioSwitch.initialMode());
    delay(500);
    ESP.restart();
  }
}

void handleCloudSyncTrigger() {
  String msg;
  bool ok = syncWithCloudPortal(msg);
  StaticJsonDocument<256> doc;
  doc["ok"] = ok;
  doc["message"] = msg;
  String out;
  serializeJson(doc, out);
  serverHTTP.send(ok ? 200 : 400, "application/json", out);
}

void handleCloudTasks() {
  if (gpioSwitch.initialMode() == JWS_MODE_STA) {
    handleWebSyncLoop();
  }
}

void setupWebServer() {
  if (gWebServerStarted) return;

  serverHTTP.on("/", HTTP_GET, handleRoot);
  // Endpoint standar aplikasi Android + portal
  serverHTTP.on("/api/settings", HTTP_GET, handleGetSettings);
  serverHTTP.on("/api/settings", HTTP_POST, handlePostSettings);
  serverHTTP.on("/api/system", HTTP_POST, handlePostSystem);
  serverHTTP.on("/api/info", HTTP_GET, handleGetInfo);
  serverHTTP.on("/api/ota", HTTP_POST, handleOTADone, handleOTAUpdate);
  serverHTTP.on("/api/wifi/scan", HTTP_GET, handleScanWifi);
  serverHTTP.on("/api/wifi/config", HTTP_POST, handlePostWifiConfig);
  serverHTTP.on("/api/wifi/mode", HTTP_POST, handlePostWifiMode);
  serverHTTP.on("/api/cloud", HTTP_GET, handleGetCloudConfig);
  serverHTTP.on("/api/cloud", HTTP_POST, handlePostCloudConfig);
  serverHTTP.on("/api/cloud/ota", HTTP_POST, handleCloudOtaTrigger);
  serverHTTP.on("/api/cloud/sync", HTTP_POST, handleCloudSyncTrigger);
  serverHTTP.on("/api/audio", HTTP_GET, handleGetAudio);
  serverHTTP.on("/api/audio", HTTP_POST, handlePostAudio);
  serverHTTP.on("/api/play", HTTP_POST, handleManualPlay);
  serverHTTP.on("/api/stop", HTTP_POST, handleManualStop);
  serverHTTP.on("/api/volume", HTTP_POST, handleSetVolume);

  // Alias Blueprint & Aktivasi Lisensi Device-Bound
  serverHTTP.on("/api/scan", HTTP_GET, handleScanWifi);
  serverHTTP.on("/api/wifi", HTTP_POST, handlePostWifiConfig);
  serverHTTP.on("/api/config", HTTP_GET, handleGetSettings);
  serverHTTP.on("/api/config", HTTP_POST, handlePostSettings);
  serverHTTP.on("/api/config/import", HTTP_POST, handlePostConfigImport);
  serverHTTP.on("/api/activate", HTTP_POST, handleActivateDevice);

  serverHTTP.onNotFound([]() {
    String message = "File Not Found\n\nURI: " + serverHTTP.uri() + "\n";
    serverHTTP.send(404, "text/plain", message);
  });

  serverHTTP.begin();
  gWebServerStarted = true;
  Serial.println("HTTP Web Server started on port 80");
}

void handleWebServer() {
  if (gWebServerStarted) {
    serverHTTP.handleClient();
  }
}
