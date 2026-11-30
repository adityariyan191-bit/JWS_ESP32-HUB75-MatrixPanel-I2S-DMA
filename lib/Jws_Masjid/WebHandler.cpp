#include "WebHandler.h"
#include "WebPage.h"
#include "Bagian_Remot_Wifi.h"
#include "Definition.h"
#include "config.h"
#include "gpio_switch.h"
#include "jws_display.h"
#include "license_manager.h"
#include "storage_manager.h"
#include "web_sync.h"
#include <ArduinoJson.h>
#include <Update.h>
#include <WiFi.h>

WebServer serverHTTP(80);
static bool gWebServerStarted = false;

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
    changed = true;
  }
  if (doc.containsKey("password")) {
    creds.staPassword = doc["password"].as<String>();
    changed = true;
  }
  if (doc.containsKey("sta_ssid")) {
    creds.staSsid = doc["sta_ssid"].as<String>();
    creds.staSsid.trim();
    creds.hasStaCreds = creds.staSsid.length() > 0;
    changed = true;
  }
  if (doc.containsKey("sta_pw")) {
    creds.staPassword = doc["sta_pw"].as<String>();
    changed = true;
  }
  if (doc.containsKey("ap_ssid")) {
    String s = doc["ap_ssid"].as<String>();
    s.trim();
    if (s.length() > 0) creds.apSsid = s;
    changed = true;
  }
  if (doc.containsKey("ap_pw")) {
    String p = doc["ap_pw"].as<String>();
    if (p.length() >= 8) creds.apPassword = p;
    changed = true;
  }
  if (doc.containsKey("hide_ssid")) {
    creds.hideSsid = (doc["hide_ssid"].as<int>() == 1) || (doc["hide_ssid"].as<bool>() == true);
    changed = true;
  }

  if (changed) {
    saveWifiCreds(creds, true);
    beepFeedback(80);
    Serial.printf("WiFi creds saved to NVS (Mode stays %s). STA SSID=%s\n",
                  gpioSwitch.initialMode() == JWS_MODE_STA ? "STA" : "AP",
                  creds.staSsid.c_str());
    // SESUAI BLUEPRINT RULE 3: DILARANG memicu WiFi.begin() atau ESP.restart() otomatis!
    // Perpindahan AP <-> STA hanya terjadi melalui saklar fisik GPIO 34.
    serverHTTP.send(200, "application/json",
                    "{\"status\":\"saved\",\"mode\":\"AP\",\"restart_via_switch\":true}");
  } else {
    serverHTTP.send(200, "application/json", "{\"status\":\"no_change\"}");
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
  DynamicJsonDocument doc(2560);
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

  DynamicJsonDocument doc(2048);
  if (deserializeJson(doc, serverHTTP.arg("plain"))) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Failed to parse JSON\"}");
    return;
  }

  bool ignoredRestart = false;
  applyJsonSettingsPatch(doc.as<JsonVariantConst>(), false, true, ignoredRestart);
  beepFeedback();
  serverHTTP.send(200, "application/json", "{\"status\":\"success\"}");
}

void handlePostSystem() {
  if (!serverHTTP.hasArg("plain")) {
    serverHTTP.send(400, "text/plain", "Body not received");
    return;
  }

  DynamicJsonDocument doc(1024);
  if (deserializeJson(doc, serverHTTP.arg("plain"))) {
    serverHTTP.send(400, "text/plain", "Failed to parse JSON");
    return;
  }

  WifiCreds creds;
  loadWifiCreds(creds);
  bool wifiChanged = false;
  bool shouldRestart = false;

  if (doc.containsKey("ssid")) {
    String s = doc["ssid"].as<String>();
    if (s.length() > 0) {
      creds.apSsid = s;
      wifiChanged = true;
      shouldRestart = true;
    }
  }
  if (doc.containsKey("password")) {
    String p = doc["password"].as<String>();
    if (p.length() >= 8) {
      creds.apPassword = p;
      wifiChanged = true;
      shouldRestart = true;
    }
  }
  if (doc.containsKey("hide_ssid")) {
    creds.hideSsid = doc["hide_ssid"].as<uint8_t>() == 1;
    wifiChanged = true;
    shouldRestart = true;
  }
  if (wifiChanged) {
    saveWifiCreds(creds, true);
  }

  bool hwRestart = false;
  applyJsonSettingsPatch(doc.as<JsonVariantConst>(), true, true, hwRestart);
  shouldRestart = shouldRestart || hwRestart;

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
  DynamicJsonDocument doc(1280);
  WifiCreds wc;
  loadWifiCreds(wc);
  String cloudUrl;
  bool autoOta = false;
  loadCloudConfig(cloudUrl, autoOta);

  doc["version"] = FIRMWARE_VERSION;
  doc["version_code"] = FIRMWARE_VERSION_CODE;
  doc["hardware_variant"] = HARDWARE_VARIANT;
  doc["uptime"] = millis() / 1000;
  doc["free_heap"] = ESP.getFreeHeap();
  doc["flash_size"] = ESP.getFlashChipSize();

  doc["ssid"] = wc.apSsid;
  doc["sta_ssid"] = wc.staSsid;
  doc["has_wifi_creds"] = wc.hasStaCreds;
  doc["mode"] = (gpioSwitch.initialMode() == JWS_MODE_STA) ? "STA" : "AP";
  doc["switch_pin"] = MODE_SWITCH_PIN;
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
    Serial.printf("[OTA] Start: %s\n", upload.filename.c_str());
    if (!Update.begin(UPDATE_SIZE_UNKNOWN)) {
      Update.printError(Serial);
    }
  } else if (upload.status == UPLOAD_FILE_WRITE) {
    if (Update.write(upload.buf, upload.currentSize) != upload.currentSize) {
      Update.printError(Serial);
    }
  } else if (upload.status == UPLOAD_FILE_END) {
    if (Update.end(true)) {
      Serial.printf("[OTA] Upload success: %u bytes\n", upload.totalSize);
    } else {
      Update.printError(Serial);
    }
  }
}

void handleOTADone() {
  if (Update.hasError()) {
    serverHTTP.send(500, "text/plain", "Update gagal: " + String(Update.getError()));
  } else {
    saveLastModeBeforeRestart(gpioSwitch.initialMode());
    serverHTTP.send(200, "text/plain", "OK");
    delay(500);
    ESP.restart();
  }
}

void handleGetAudio() {
  StaticJsonDocument<1500> doc;
  char k[8];
  for (int i = 0; i < 5; i++) {
    snprintf(k, sizeof(k), "q%d_trk", i); doc[k] = PrmAudio.prayers[i].q_trk;
    snprintf(k, sizeof(k), "q%d_en", i);  doc[k] = PrmAudio.prayers[i].q_en;
    snprintf(k, sizeof(k), "t%d_trk", i); doc[k] = PrmAudio.prayers[i].t_trk;
    snprintf(k, sizeof(k), "t%d_en", i);  doc[k] = PrmAudio.prayers[i].t_en;
    snprintf(k, sizeof(k), "a%d_trk", i); doc[k] = PrmAudio.prayers[i].a_trk;
    snprintf(k, sizeof(k), "a%d_en", i);  doc[k] = PrmAudio.prayers[i].a_en;
    snprintf(k, sizeof(k), "i%d_trk", i); doc[k] = PrmAudio.prayers[i].i_trk;
    snprintf(k, sizeof(k), "i%d_en", i);  doc[k] = PrmAudio.prayers[i].i_en;
  }
  doc["al_h"] = PrmAudio.al_h;
  doc["al_m"] = PrmAudio.al_m;
  doc["al_trk"] = PrmAudio.al_trk;
  doc["al_en"] = PrmAudio.al_en;
  doc["sc_h"] = PrmAudio.sc_h;
  doc["sc_m"] = PrmAudio.sc_m;
  doc["sc_trk"] = PrmAudio.sc_trk;
  doc["sc_en"] = PrmAudio.sc_en;
  doc["audio_vol"] = PrmAudio.vol;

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
  StaticJsonDocument<1500> doc;
  if (deserializeJson(doc, serverHTTP.arg("plain"))) {
    serverHTTP.send(400, "application/json", "{\"error\":\"Invalid JSON\"}");
    return;
  }
  char k[8];
  for (int i = 0; i < 5; i++) {
    snprintf(k, sizeof(k), "q%d_trk", i); if (doc.containsKey(k)) PrmAudio.prayers[i].q_trk = doc[k];
    snprintf(k, sizeof(k), "q%d_en", i);  if (doc.containsKey(k)) PrmAudio.prayers[i].q_en = (uint8_t)doc[k];
    snprintf(k, sizeof(k), "t%d_trk", i); if (doc.containsKey(k)) PrmAudio.prayers[i].t_trk = doc[k];
    snprintf(k, sizeof(k), "t%d_en", i);  if (doc.containsKey(k)) PrmAudio.prayers[i].t_en = (uint8_t)doc[k];
    snprintf(k, sizeof(k), "a%d_trk", i); if (doc.containsKey(k)) PrmAudio.prayers[i].a_trk = doc[k];
    snprintf(k, sizeof(k), "a%d_en", i);  if (doc.containsKey(k)) PrmAudio.prayers[i].a_en = (uint8_t)doc[k];
    snprintf(k, sizeof(k), "i%d_trk", i); if (doc.containsKey(k)) PrmAudio.prayers[i].i_trk = doc[k];
    snprintf(k, sizeof(k), "i%d_en", i);  if (doc.containsKey(k)) PrmAudio.prayers[i].i_en = (uint8_t)doc[k];
  }
  if (doc.containsKey("al_h")) PrmAudio.al_h = doc["al_h"];
  if (doc.containsKey("al_m")) PrmAudio.al_m = doc["al_m"];
  if (doc.containsKey("al_trk")) PrmAudio.al_trk = doc["al_trk"];
  if (doc.containsKey("al_en")) PrmAudio.al_en = doc["al_en"];
  if (doc.containsKey("sc_h")) PrmAudio.sc_h = doc["sc_h"];
  if (doc.containsKey("sc_m")) PrmAudio.sc_m = doc["sc_m"];
  if (doc.containsKey("sc_trk")) PrmAudio.sc_trk = doc["sc_trk"];
  if (doc.containsKey("sc_en")) PrmAudio.sc_en = doc["sc_en"];
  if (doc.containsKey("audio_vol")) PrmAudio.vol = doc["audio_vol"];

  EEPROM.put(1100, PrmAudio);
  EEPROM.commit();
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
