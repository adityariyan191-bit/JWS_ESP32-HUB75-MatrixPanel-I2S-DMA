#include "WebHandler.h"
#include "WebPage.h"
#include <ArduinoJson.h>
#include <Bagian_Remot_Wifi.h>
#include <Definition.h>
#include <Update.h>

void beep(int ms = 100) {
  digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON);
  delay(ms);
  digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
}

#include <ESPmDNS.h>
#include <HTTPClient.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>

#define FIRMWARE_VERSION "v1.4.0"

class WebServer; 
extern WebServer serverHTTP;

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
  if (serverHTTP.hasArg("plain") == false) {
    serverHTTP.send(400, "text/plain", "Body not received");
    return;
  }

  String body = serverHTTP.arg("plain");
  DynamicJsonDocument doc(1024);
  deserializeJson(doc, body);

  bool changed = false;

  // Bridge Mode (STA) - Connect to router
  if (doc.containsKey("sta_ssid")) {
    String ssid = doc["sta_ssid"].as<String>();
    for (int i = 0; i < 31; i++) EEPROM.write(1200 + i, (i < ssid.length()) ? ssid[i] : '\0');
    changed = true;
  }
  if (doc.containsKey("sta_pw")) {
    String pw = doc["sta_pw"].as<String>();
    for (int i = 0; i < 63; i++) EEPROM.write(1240 + i, (i < pw.length()) ? pw[i] : '\0');
    changed = true;
  }

  // AP Mode - Controller's own network
  if (doc.containsKey("ap_ssid")) {
    String ssid = doc["ap_ssid"].as<String>();
    for (int i = 0; i < 31; i++) EEPROM.write(800 + i, (i < ssid.length()) ? ssid[i] : '\0');
    changed = true;
  }
  if (doc.containsKey("ap_pw")) {
    String pw = doc["ap_pw"].as<String>();
    for (int i = 0; i < 63; i++) EEPROM.write(850 + i, (i < pw.length()) ? pw[i] : '\0');
    changed = true;
  }

  if (changed) {
    EEPROM.commit();
    serverHTTP.send(200, "application/json", "{\"status\":\"restarting\"}");
    delay(1000);
    ESP.restart();
  } else {
    serverHTTP.send(200, "application/json", "{\"status\":\"no_change\"}");
  }
}

#undef FIRMWARE_VERSION
#define FIRMWARE_VERSION "v1.4.0"

// EEPROM Cloud Sync & OTA addresses (inside 2048-byte allocation)
static const int EE_CLOUD_URL = 1350;  // 128 bytes
static const int EE_DEVICE_ID = 1480;  // 32 bytes
static const int EE_AUTO_OTA = 1512;   // 1 byte

static String getDeviceId() {
  String id = bacaEEPROMString(EE_DEVICE_ID, 31);
  if (id.length() == 0) {
    uint64_t mac = ESP.getEfuseMac();
    char buf[16];
    snprintf(buf, sizeof(buf), "JWS-%06llX", (unsigned long long)(mac & 0xFFFFFFULL));
    id = String(buf);
    for (int i = 0; i < 31; i++) {
      EEPROM.write(EE_DEVICE_ID + i, (i < (int)id.length()) ? id[i] : '\0');
    }
    EEPROM.commit();
  }
  return id;
}

static String getCloudUrl() {
  String u = bacaEEPROMString(EE_CLOUD_URL, 127);
  u.trim();
  while (u.endsWith("/")) u.remove(u.length() - 1);
  return u;
}

static bool beginHttpWithUrl(HTTPClient &http, WiFiClient &plain, WiFiClientSecure &tls, const String &url) {
  http.setFollowRedirects(HTTPC_STRICT_FOLLOW_REDIRECTS);
  http.setTimeout(15000);
  if (url.startsWith("https://")) {
    tls.setInsecure();
    return http.begin(tls, url);
  }
  return http.begin(plain, url);
}

static bool performCloudOta(String &statusOut) {
  if (WiFi.status() != WL_CONNECTED) {
    statusOut = "WiFi STA belum terhubung ke router internet";
    return false;
  }
  String cloudUrl = getCloudUrl();
  if (cloudUrl.length() == 0) {
    statusOut = "URL Portal Web belum diatur";
    return false;
  }

  uint8_t pcb = EEPROMReadint(950);
  if (pcb < 1 || pcb > 4) pcb = 1;
  String checkUrl = cloudUrl + "/api/public/firmware/latest?pcb=" + String(pcb);

  WiFiClient plain;
  WiFiClientSecure tls;
  HTTPClient http;
  if (!beginHttpWithUrl(http, plain, tls, checkUrl)) {
    statusOut = "Gagal koneksi ke URL portal";
    return false;
  }

  int code = http.GET();
  if (code != 200) {
    statusOut = "Gagal cek versi (HTTP " + String(code) + ")";
    http.end();
    return false;
  }

  StaticJsonDocument<512> doc;
  DeserializationError err = deserializeJson(doc, http.getString());
  http.end();
  if (err) {
    statusOut = "Respons manifest tidak valid";
    return false;
  }

  String remoteVer = doc["version"].as<String>();
  String binUrl = doc["url"].as<String>();
  int expectedSize = doc["size"] | 0;
  if (remoteVer == FIRMWARE_VERSION || binUrl.length() == 0) {
    statusOut = "Firmware sudah versi terbaru (" + String(FIRMWARE_VERSION) + ")";
    return false;
  }

  WiFiClient dlPlain;
  WiFiClientSecure dlTls;
  HTTPClient dlHttp;
  if (!beginHttpWithUrl(dlHttp, dlPlain, dlTls, binUrl)) {
    statusOut = "Gagal membuka URL download .bin";
    return false;
  }

  int dlCode = dlHttp.GET();
  if (dlCode != 200) {
    statusOut = "Download gagal (HTTP " + String(dlCode) + ")";
    dlHttp.end();
    return false;
  }

  int contentLen = dlHttp.getSize();
  if (contentLen <= 0) contentLen = expectedSize;
  if (!Update.begin(contentLen > 0 ? (size_t)contentLen : UPDATE_SIZE_UNKNOWN)) {
    statusOut = "Memori OTA tidak cukup";
    dlHttp.end();
    return false;
  }

  WiFiClient *stream = dlHttp.getStreamPtr();
  size_t written = Update.writeStream(*stream);
  bool ok = (contentLen <= 0 || written == (size_t)contentLen) && Update.end(true);
  dlHttp.end();

  if (!ok) {
    statusOut = "Penulisan flash gagal: " + String(Update.getError());
    return false;
  }

  beep(250);
  statusOut = "Update ke " + remoteVer + " berhasil, restart...";
  return true;
}

static bool syncWithCloudPortal(String &statusOut) {
  if (WiFi.status() != WL_CONNECTED) {
    statusOut = "STA offline";
    return false;
  }
  String cloudUrl = getCloudUrl();
  if (cloudUrl.length() == 0) {
    statusOut = "Cloud URL kosong";
    return false;
  }

  WiFiClient plain;
  WiFiClientSecure tls;
  HTTPClient http;
  if (!beginHttpWithUrl(http, plain, tls, cloudUrl + "/api/public/device/sync")) {
    statusOut = "Gagal koneksi sync";
    return false;
  }
  http.addHeader("Content-Type", "application/json");

  StaticJsonDocument<512> payload;
  payload["deviceId"] = getDeviceId();
  String masjid = bacaEEPROMString(550, 69);
  payload["name"] = masjid.length() > 0 ? masjid : "JWS Al-Barokah";
  payload["firmwareVersion"] = FIRMWARE_VERSION;
  uint8_t pcb = EEPROMReadint(950);
  payload["pcbType"] = (pcb >= 1 && pcb <= 4) ? pcb : 1;
  payload["ipAddress"] = WiFi.localIP().toString();
  payload["updatedBy"] = "esp32";
  JsonObject snap = payload.createNestedObject("settingsSnapshot");
  snap["kecerahan"] = Prm.kecerahan;
  snap["iqom1"] = Iqomah[1];
  snap["iqom4"] = Iqomah[4];
  snap["iqom5"] = Iqomah[5];
  snap["iqom6"] = Iqomah[6];
  snap["iqom7"] = Iqomah[7];

  String body;
  serializeJson(payload, body);
  int code = http.POST(body);
  if (code != 200) {
    statusOut = "Sync HTTP " + String(code);
    http.end();
    return false;
  }

  StaticJsonDocument<512> resp;
  deserializeJson(resp, http.getString());
  http.end();
  bool shouldUpdate = resp["shouldUpdateFirmware"] | false;
  statusOut = "Tersinkron ke cloud";

  if (shouldUpdate && EEPROMReadint(EE_AUTO_OTA) == 1) {
    String otaMsg;
    if (performCloudOta(otaMsg)) {
      delay(400);
      ESP.restart();
    }
  }
  return true;
}

WebServer serverHTTP(80);

void handleRoot() { serverHTTP.send_P(200, "text/html", WEB_PAGE_HTML); }

void handleGetSettings() {
  DynamicJsonDocument doc(2048);

  doc["latitude"] = Prm.latitude;
  doc["longitude"] = Prm.longitude;
  doc["altitude"] = Prm.altitude;
  doc["zonawaktu"] = Prm.zonawaktu;
  doc["kecerahan"] = Prm.kecerahan;
  doc["ihyati"] = Prm.ihyati;
  doc["ch"] = Prm.ch;
  doc["buzzer"] = Prm.buzzer;
  doc["SO"] = Prm.SO;
  doc["JM"] = Prm.JM;

  doc["iqom1"] = Iqomah[1];
  doc["iqom4"] = Iqomah[4];
  doc["iqom5"] = Iqomah[5];
  doc["iqom6"] = Iqomah[6];
  doc["iqom7"] = Iqomah[7];

  doc["k1"] = Prm.k1;
  doc["k4"] = Prm.k4;
  doc["k5"] = Prm.k5;
  doc["k6"] = Prm.k6;
  doc["k7"] = Prm.k7;

  // Message strings and styles from EEPROM
  auto readMsgStyle = [](int addr, DynamicJsonDocument &d, String prefix) {
    MessageStyle s;
    EEPROM.get(addr, s);
    if (s.color == 0xFFFF && s.font == 0xFF) { // Uninitialized
      s.color = 0xF800; // RED
      s.font = 1;      // Tahoma8
      s.effect = 0;    // Scroll
      s.speed = 50;
      s.size = 1;
      s.flags = 0;
    }
    d[prefix + "_clr"] = s.color;
    d[prefix + "_fnt"] = s.font;
    d[prefix + "_eff"] = s.effect;
    d[prefix + "_spd"] = s.speed;
    d[prefix + "_sz"]  = s.size;
    d[prefix + "_flg"] = s.flags;
  };

  doc["n_masjid"] = bacaEEPROMString(550, 69);
  readMsgStyle(620, doc, "pesan");
  
  doc["info1"] = bacaEEPROMString(100, 139);
  readMsgStyle(240, doc, "i1");
  
  doc["info2"] = bacaEEPROMString(250, 139);
  readMsgStyle(390, doc, "i2");
  
  doc["info3"] = bacaEEPROMString(400, 139);
  readMsgStyle(540, doc, "i3");
  
  doc["teks_sholat"] = bacaEEPROMString(630, 69);
  readMsgStyle(700, doc, "shl");
  
  doc["teks_jumat"] = bacaEEPROMString(710, 69);
  readMsgStyle(780, doc, "jum");

  // Network Settings
  String ssid = bacaEEPROMString(800, 31);
  if (ssid == "")
    ssid = "AL_BAROKAH_JWS";
  doc["ssid"] = ssid;

  String pw = bacaEEPROMString(850, 63);
  if (pw == "")
    pw = "123456789";
  doc["password"] = pw;
  doc["hide_ssid"] = EEPROMReadint(920);

  uint8_t pcb = EEPROMReadint(950);
  if (pcb != 1 && pcb != 2)
    pcb = 1;
  doc["pcb_config"] = pcb;

  // Panel Config
  uint8_t pw_val = EEPROMReadint(960);
  uint8_t ph_val = EEPROMReadint(961);
  uint8_t pc_val = EEPROMReadint(962);
  doc["panel_width"] = (pw_val >= 8 && pw_val <= 255) ? pw_val : 64;
  doc["panel_height"] = (ph_val >= 8 && ph_val <= 255) ? ph_val : 32;
  doc["panel_count"] = (pc_val >= 1 && pc_val <= 16) ? pc_val : 2;
  doc["panel_scan"] = EEPROMReadint(963);
  doc["panel_driver"] = EEPROMReadint(964);

  String response;
  serializeJson(doc, response);
  serverHTTP.send(200, "application/json", response);
}

void handlePostSettings() {
  if (serverHTTP.hasArg("plain") == false) {
    serverHTTP.send(400, "text/plain", "Body not received");
    return;
  }

  String body = serverHTTP.arg("plain");
  DynamicJsonDocument doc(1024);
  DeserializationError error = deserializeJson(doc, body);

  if (error) {
    serverHTTP.send(400, "text/plain", "Failed to parse JSON");
    return;
  }

  // Update Settings in Memory and EEPROM

  if (doc.containsKey("latitude")) {
    Prm.latitude = doc["latitude"].as<float>();
    EEPROMWritefloat(1, Prm.latitude);
  }
  if (doc.containsKey("longitude")) {
    Prm.longitude = doc["longitude"].as<float>();
    EEPROMWritefloat(5, Prm.longitude);
  }
  if (doc.containsKey("altitude")) {
    Prm.altitude = doc["altitude"].as<float>();
    EEPROMWritefloat(9, Prm.altitude);
  }
  if (doc.containsKey("zonawaktu")) {
    Prm.zonawaktu = doc["zonawaktu"].as<float>();
    EEPROMWritefloat(13, Prm.zonawaktu);
  }
  if (doc.containsKey("kecerahan")) {
    Prm.kecerahan = doc["kecerahan"].as<uint8_t>();
    EEPROM.put(17, Prm.kecerahan);
  }
  if (doc.containsKey("ihyati")) {
    Prm.ihyati = doc["ihyati"].as<uint8_t>();
    EEPROM.put(18, Prm.ihyati);
  }
  if (doc.containsKey("ch")) {
    Prm.ch = doc["ch"].as<uint8_t>();
    EEPROM.put(19, Prm.ch);
  }
  if (doc.containsKey("buzzer")) {
    Prm.buzzer = doc["buzzer"].as<uint8_t>();
    EEPROM.put(20, Prm.buzzer);
  }
  if (doc.containsKey("SO")) {
    Prm.SO = doc["SO"].as<uint8_t>();
    EEPROM.put(23, Prm.SO);
  }
  if (doc.containsKey("JM")) {
    Prm.JM = doc["JM"].as<uint8_t>();
    EEPROM.put(24, Prm.JM);
  }

  if (doc.containsKey("iqom1")) {
    Iqomah[1] = doc["iqom1"].as<uint8_t>();
    EEPROM.put(26, Iqomah[1]);
  }
  if (doc.containsKey("iqom4")) {
    Iqomah[4] = doc["iqom4"].as<uint8_t>();
    EEPROM.put(27, Iqomah[4]);
  }
  if (doc.containsKey("iqom5")) {
    Iqomah[5] = doc["iqom5"].as<uint8_t>();
    EEPROM.put(28, Iqomah[5]);
  }
  if (doc.containsKey("iqom6")) {
    Iqomah[6] = doc["iqom6"].as<uint8_t>();
    EEPROM.put(29, Iqomah[6]);
  }
  if (doc.containsKey("iqom7")) {
    Iqomah[7] = doc["iqom7"].as<uint8_t>();
    EEPROM.put(30, Iqomah[7]);
  }

  if (doc.containsKey("k1")) {
    Prm.k1 = doc["k1"].as<uint8_t>();
    EEPROM.put(31, Prm.k1);
  }
  if (doc.containsKey("k4")) {
    Prm.k4 = doc["k4"].as<uint8_t>();
    EEPROM.put(32, Prm.k4);
  }
  if (doc.containsKey("k5")) {
    Prm.k5 = doc["k5"].as<uint8_t>();
    EEPROM.put(33, Prm.k5);
  }
  if (doc.containsKey("k6")) {
    Prm.k6 = doc["k6"].as<uint8_t>();
    EEPROM.put(34, Prm.k6);
  }
  if (doc.containsKey("k7")) {
    Prm.k7 = doc["k7"].as<uint8_t>();
    EEPROM.put(35, Prm.k7);
  }

  // --- Message / Pesan strings and styles ---
  auto writeStr = [](int addr, int maxLen, String val) {
    int l = min((int)val.length(), maxLen - 1);
    for (int i = 0; i < maxLen; i++)
      EEPROM.write(addr + i, (i < l) ? val[i] : '\0');
  };
  auto writeMsgStyle = [](int addr, String prefix, DynamicJsonDocument &d) {
    if (!d.containsKey(prefix + "_clr")) return;
    MessageStyle s;
    s.color = d[prefix + "_clr"].as<uint16_t>();
    s.font = d[prefix + "_fnt"].as<uint8_t>();
    s.effect = d[prefix + "_eff"].as<uint8_t>();
    s.speed = d[prefix + "_spd"].as<uint8_t>();
    s.size = d[prefix + "_sz"].as<uint8_t>();
    s.flags = d[prefix + "_flg"].as<uint8_t>();
    memset(s.res, 0, sizeof(s.res));
    EEPROM.put(addr, s);
  };

  if (doc.containsKey("n_masjid")) {
    writeStr(550, 70, doc["n_masjid"].as<String>());
    writeMsgStyle(620, "pesan", doc);
  }
  if (doc.containsKey("info1")) {
    writeStr(100, 140, doc["info1"].as<String>());
    writeMsgStyle(240, "i1", doc);
  }
  if (doc.containsKey("info2")) {
    writeStr(250, 140, doc["info2"].as<String>());
    writeMsgStyle(390, "i2", doc);
  }
  if (doc.containsKey("info3")) {
    writeStr(400, 140, doc["info3"].as<String>());
    writeMsgStyle(540, "i3", doc);
  }
  if (doc.containsKey("teks_sholat")) {
    writeStr(630, 70, doc["teks_sholat"].as<String>());
    writeMsgStyle(700, "shl", doc);
  }
  if (doc.containsKey("teks_jumat")) {
    writeStr(710, 70, doc["teks_jumat"].as<String>());
    writeMsgStyle(780, "jum", doc);
  }

  EEPROM.commit();
  SavePrm();
  beep(); // Feedback

  serverHTTP.send(200, "application/json", "{\"status\":\"success\"}");
}

void handlePostSystem() {
  if (serverHTTP.hasArg("plain") == false) {
    serverHTTP.send(400, "text/plain", "Body not received");
    return;
  }

  String body = serverHTTP.arg("plain");
  DynamicJsonDocument doc(1024);
  DeserializationError error = deserializeJson(doc, body);

  if (error) {
    serverHTTP.send(400, "text/plain", "Failed to parse JSON");
    return;
  }

  bool shouldRestart = false;

  if (doc.containsKey("ssid")) {
    String newSsid = doc["ssid"].as<String>();
    for (int i = 0; i < 31; i++) {
      if (i < newSsid.length())
        EEPROM.write(800 + i, newSsid[i]);
      else
        EEPROM.write(800 + i, '\0');
    }
    shouldRestart = true;
  }

  if (doc.containsKey("password")) {
    String newPw = doc["password"].as<String>();
    for (int i = 0; i < 63; i++) {
      if (i < newPw.length())
        EEPROM.write(850 + i, newPw[i]);
      else
        EEPROM.write(850 + i, '\0');
    }
    shouldRestart = true;
  }

  if (doc.containsKey("hide_ssid")) {
    EEPROM.put(920, doc["hide_ssid"].as<uint8_t>());
    shouldRestart = true;
  }

  if (doc.containsKey("pcb_config")) {
    uint8_t pcb_val = doc["pcb_config"].as<uint8_t>();

    // Save as active PCB
    EEPROM.put(950, pcb_val);

    // If checkbox is ticked, also save it as the fallback default PCB
    if (doc.containsKey("use_default") &&
        doc["use_default"].as<uint8_t>() == 1) {
      EEPROM.put(940, pcb_val);
    }

    shouldRestart = true;
  }

  // --- Panel LED Config ---
  if (doc.containsKey("panel_width")) {
    EEPROM.put(960, doc["panel_width"].as<uint8_t>());
    shouldRestart = true;
  }
  if (doc.containsKey("panel_height")) {
    EEPROM.put(961, doc["panel_height"].as<uint8_t>());
    shouldRestart = true;
  }
  if (doc.containsKey("panel_count")) {
    EEPROM.put(962, doc["panel_count"].as<uint8_t>());
    shouldRestart = true;
  }
  if (doc.containsKey("panel_scan")) {
    EEPROM.put(963, doc["panel_scan"].as<uint8_t>());
    shouldRestart = true;
  }
  if (doc.containsKey("panel_driver")) {
    EEPROM.put(964, doc["panel_driver"].as<uint8_t>());
    shouldRestart = true;
  }

  if (shouldRestart) {
    EEPROM.commit();
    beep(200); // Longer beep for system restart
    serverHTTP.send(200, "application/json", "{\"status\":\"restarting\"}");
    delay(1000);
    ESP.restart();
  } else {
    beep();
    serverHTTP.send(200, "application/json", "{\"status\":\"success\"}");
  }
}

void handleGetInfo() {
  DynamicJsonDocument doc(1024);
  doc["version"] = FIRMWARE_VERSION;
  doc["uptime"] = millis() / 1000;
  doc["free_heap"] = ESP.getFreeHeap();
  doc["flash_size"] = ESP.getFlashChipSize();
  
  String ssid = bacaEEPROMString(800, 31);
  doc["ssid"] = (ssid == "") ? "AL_BAROKAH_JWS" : ssid;
  doc["device_id"] = getDeviceId();
  doc["cloud_url"] = getCloudUrl();
  doc["auto_ota"] = EEPROMReadint(EE_AUTO_OTA) == 1 ? 1 : 0;
  doc["sta_connected"] = (WiFi.status() == WL_CONNECTED);

  // Added for Dashboard
  doc["h_str"] = HIJRIAH_STR;
  doc["j_str"] = JAWA_STR;
  
  const char* pNames[] = {"Imsak", "Subuh", "Terbit", "Dhuha", "Dzuhur", "Ashar", "Maghrib", "Isya"};
  auto pArr = doc.createNestedArray("prayers");
  for (int i = 0; i < 8; i++) {
    auto pObj = pArr.createNestedObject();
    pObj["n"] = pNames[i];
    pObj["t"] = sholatT[i]; // Float (hours)
  }

  String response;
  serializeJson(doc, response);
  serverHTTP.send(200, "application/json", response);
}

void handleOTAUpdate() {
  HTTPUpload &upload = serverHTTP.upload();
  if (upload.status == UPLOAD_FILE_START) {
    Serial.printf("[OTA] Start: %s (size: unknown)\n", upload.filename.c_str());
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
    serverHTTP.send(500, "text/plain",
                    "Update gagal: " + String(Update.getError()));
  } else {
    serverHTTP.send(200, "text/plain", "OK");
    delay(500);
    ESP.restart();
  }
}

void handleGetAudio() {
  StaticJsonDocument<1500> doc;
  for (int i = 0; i < 5; i++) {
    String p = String(i);
    doc["q" + p + "_trk"] = PrmAudio.prayers[i].q_trk;
    doc["q" + p + "_en"] = PrmAudio.prayers[i].q_en;
    doc["t" + p + "_trk"] = PrmAudio.prayers[i].t_trk;
    doc["t" + p + "_en"] = PrmAudio.prayers[i].t_en;
    doc["a" + p + "_trk"] = PrmAudio.prayers[i].a_trk;
    doc["a" + p + "_en"] = PrmAudio.prayers[i].a_en;
    doc["i" + p + "_trk"] = PrmAudio.prayers[i].i_trk;
    doc["i" + p + "_en"] = PrmAudio.prayers[i].i_en;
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
  if (serverHTTP.hasArg("plain")) {
    StaticJsonDocument<1500> doc;
    deserializeJson(doc, serverHTTP.arg("plain"));
    for (int i = 0; i < 5; i++) {
      String p = String(i);
      if (doc.containsKey("q" + p + "_trk"))
        PrmAudio.prayers[i].q_trk = doc["q" + p + "_trk"];
      if (doc.containsKey("q" + p + "_en"))
        PrmAudio.prayers[i].q_en = (uint8_t)doc["q" + p + "_en"];
      if (doc.containsKey("t" + p + "_trk"))
        PrmAudio.prayers[i].t_trk = doc["t" + p + "_trk"];
      if (doc.containsKey("t" + p + "_en"))
        PrmAudio.prayers[i].t_en = (uint8_t)doc["t" + p + "_en"];
      if (doc.containsKey("a" + p + "_trk"))
        PrmAudio.prayers[i].a_trk = doc["a" + p + "_trk"];
      if (doc.containsKey("a" + p + "_en"))
        PrmAudio.prayers[i].a_en = (uint8_t)doc["a" + p + "_en"];
      if (doc.containsKey("i" + p + "_trk"))
        PrmAudio.prayers[i].i_trk = doc["i" + p + "_trk"];
      if (doc.containsKey("i" + p + "_en"))
        PrmAudio.prayers[i].i_en = (uint8_t)doc["i" + p + "_en"];
    }
    if (doc.containsKey("al_h"))
      PrmAudio.al_h = doc["al_h"];
    if (doc.containsKey("al_m"))
      PrmAudio.al_m = doc["al_m"];
    if (doc.containsKey("al_trk"))
      PrmAudio.al_trk = doc["al_trk"];
    if (doc.containsKey("al_en"))
      PrmAudio.al_en = doc["al_en"];
    if (doc.containsKey("sc_h"))
      PrmAudio.sc_h = doc["sc_h"];
    if (doc.containsKey("sc_m"))
      PrmAudio.sc_m = doc["sc_m"];
    if (doc.containsKey("sc_trk"))
      PrmAudio.sc_trk = doc["sc_trk"];
    if (doc.containsKey("sc_en"))
      PrmAudio.sc_en = doc["sc_en"];
    if (doc.containsKey("audio_vol"))
      PrmAudio.vol = doc["audio_vol"];

    EEPROM.put(1100, PrmAudio);
    EEPROM.commit();
    myDFPlayer.volume(PrmAudio.vol);
    beep(); // Feedback
    serverHTTP.send(200, "application/json", "{\"status\":\"ok\"}");
  }
}

void handleManualPlay() {
  if (serverHTTP.hasArg("plain")) {
    StaticJsonDocument<200> doc;
    deserializeJson(doc, serverHTTP.arg("plain"));
    int trk = doc["track"];
    myDFPlayer.play(trk);
    digitalWrite(ACTIVE_PIN.RELAY, HIGH);
    serverHTTP.send(200, "application/json", "{\"status\":\"playing\"}");
  }
}

void handleManualStop() {
  myDFPlayer.stop();
  digitalWrite(ACTIVE_PIN.RELAY, LOW);
  serverHTTP.send(200, "application/json", "{\"status\":\"stopped\"}");
}

void handleSetVolume() {
  if (serverHTTP.hasArg("plain")) {
    StaticJsonDocument<200> doc;
    deserializeJson(doc, serverHTTP.arg("plain"));
    int vol = doc["vol"];
    myDFPlayer.volume(vol);
    serverHTTP.send(200, "application/json", "{\"status\":\"ok\"}");
  }
}

void handleGetCloudConfig() {
  StaticJsonDocument<384> doc;
  doc["cloud_url"] = getCloudUrl();
  doc["device_id"] = getDeviceId();
  doc["auto_ota"] = EEPROMReadint(EE_AUTO_OTA) == 1 ? 1 : 0;
  doc["sta_connected"] = (WiFi.status() == WL_CONNECTED);
  doc["version"] = FIRMWARE_VERSION;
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
  if (doc.containsKey("cloud_url")) {
    String url = doc["cloud_url"].as<String>();
    url.trim();
    for (int i = 0; i < 127; i++) {
      EEPROM.write(EE_CLOUD_URL + i, (i < (int)url.length()) ? url[i] : '\0');
    }
  }
  if (doc.containsKey("device_id")) {
    String id = doc["device_id"].as<String>();
    id.trim();
    if (id.length() > 0) {
      for (int i = 0; i < 31; i++) {
        EEPROM.write(EE_DEVICE_ID + i, (i < (int)id.length()) ? id[i] : '\0');
      }
    }
  }
  if (doc.containsKey("auto_ota")) {
    EEPROM.write(EE_AUTO_OTA, doc["auto_ota"].as<uint8_t>() == 1 ? 1 : 0);
  }
  EEPROM.commit();
  beep();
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
  static uint32_t lastRun = 0;
  static bool initialDone = false;
  uint32_t nowMs = millis();
  if (!initialDone && nowMs > 30000) {
    initialDone = true;
    lastRun = nowMs;
    if (WiFi.status() == WL_CONNECTED && getCloudUrl().length() > 0) {
      String msg;
      syncWithCloudPortal(msg);
    }
    return;
  }
  if (initialDone && (nowMs - lastRun) >= 21600000UL) {
    lastRun = nowMs;
    if (WiFi.status() == WL_CONNECTED && getCloudUrl().length() > 0) {
      String msg;
      syncWithCloudPortal(msg);
    }
  }
}

void setupWebServer() {
  serverHTTP.on("/", HTTP_GET, handleRoot);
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

  
  serverHTTP.onNotFound([]() {
      String message = "File Not Found\n\n";
      message += "URI: ";
      message += serverHTTP.uri();
      message += "\nMethod: ";
      message += (serverHTTP.method() == HTTP_GET) ? "GET" : "POST";
      message += "\nArguments: ";
      message += serverHTTP.args();
      message += "\n";
      serverHTTP.send(404, "text/plain", message);
      Serial.print("404 Not Found: ");
      Serial.println(serverHTTP.uri());
  });

  // Audio APIs
  serverHTTP.on("/api/audio", HTTP_GET, handleGetAudio);
  serverHTTP.on("/api/audio", HTTP_POST, handlePostAudio);
  serverHTTP.on("/api/play", HTTP_POST, handleManualPlay);
  serverHTTP.on("/api/stop", HTTP_POST, handleManualStop);
  serverHTTP.on("/api/volume", HTTP_POST, handleSetVolume);

  serverHTTP.begin();
  Serial.println("HTTP Web Server started on port 80");
}

void handleWebServer() { serverHTTP.handleClient(); }
