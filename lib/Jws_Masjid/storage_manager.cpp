#include "storage_manager.h"
#include "Bagian_Remot_Wifi.h"
#include "Definition.h"
#include "Tampilan.h"
#include <EEPROM.h>
#include <LittleFS.h>
#include <Preferences.h>

extern String ssid_str;
extern String pw_str;
extern bool hide_ssid_val;
extern uint8_t cfg_panel_width;
extern uint8_t cfg_panel_height;
extern uint8_t cfg_panel_count;
extern uint8_t cfg_panel_scan;
extern uint8_t cfg_panel_driver;

static const char *kWifiNs = "wifi_creds";
static const char *kSysNs = "sys_state";
static const char *kCloudNs = "cloud_cfg";
static bool gLittleFsMounted = false;

static void writeEepromFixedString(int addr, int maxLen, const String &val) {
  int limit = min((int)val.length(), maxLen - 1);
  for (int i = 0; i < maxLen; ++i) {
    EEPROM.write(addr + i, (i < limit) ? val[i] : '\0');
  }
}

bool beginStorage() {
  if (!gLittleFsMounted) {
    gLittleFsMounted = LittleFS.begin(true);
    if (!gLittleFsMounted) {
      Serial.println("LittleFS Mount Failed");
    }
  }
  return gLittleFsMounted;
}

void loadWifiCreds(WifiCreds &out) {
  Preferences prefs;
  if (prefs.begin(kWifiNs, true)) {
    bool initialized = prefs.isKey("ap_ssid") || prefs.isKey("has_creds");
    if (initialized) {
      out.apSsid = prefs.getString("ap_ssid", DEFAULT_AP_SSID);
      out.apPassword = prefs.getString("ap_pw", DEFAULT_AP_PW);
      out.hideSsid = prefs.getBool("hide_ssid", false);
      out.staSsid = prefs.getString("sta_ssid", "");
      out.staPassword = prefs.getString("sta_pw", "");
      out.hasStaCreds = prefs.getBool("has_creds", out.staSsid.length() > 0);
      prefs.end();
      if (out.apSsid.length() == 0) out.apSsid = DEFAULT_AP_SSID;
      if (out.apPassword.length() < 8) out.apPassword = DEFAULT_AP_PW;
      return;
    }
    prefs.end();
  }

  // Migrasi satu kali dari EEPROM legacy bila NVS wifi_creds masih kosong
  String eAp = bacaEEPROMString(800, 31);
  String eApPw = bacaEEPROMString(850, 63);
  String eSta = bacaEEPROMString(1200, 31);
  String eStaPw = bacaEEPROMString(1240, 63);

  out.apSsid = eAp.length() > 0 ? eAp : DEFAULT_AP_SSID;
  out.apPassword = eApPw.length() >= 8 ? eApPw : DEFAULT_AP_PW;
  out.hideSsid = EEPROMReadint(920) == 1;
  out.staSsid = (eSta != "null") ? eSta : "";
  out.staPassword = eStaPw;
  out.hasStaCreds = out.staSsid.length() > 0;
  saveWifiCreds(out, false);
}

bool saveWifiCreds(const WifiCreds &in, bool mirrorEeprom) {
  Preferences prefs;
  bool ok = false;
  if (prefs.begin(kWifiNs, false)) {
    prefs.putString("ap_ssid", in.apSsid.length() > 0 ? in.apSsid : DEFAULT_AP_SSID);
    prefs.putString("ap_pw", in.apPassword.length() >= 8 ? in.apPassword : DEFAULT_AP_PW);
    prefs.putBool("hide_ssid", in.hideSsid);
    prefs.putString("sta_ssid", in.staSsid);
    prefs.putString("sta_pw", in.staPassword);
    prefs.putBool("has_creds", in.staSsid.length() > 0);
    prefs.end();
    ok = true;
  }

  ssid_str = in.apSsid.length() > 0 ? in.apSsid : DEFAULT_AP_SSID;
  pw_str = in.apPassword.length() >= 8 ? in.apPassword : DEFAULT_AP_PW;
  hide_ssid_val = in.hideSsid;

  if (mirrorEeprom) {
    writeEepromFixedString(800, 32, ssid_str);
    writeEepromFixedString(850, 64, pw_str);
    EEPROM.write(920, in.hideSsid ? 1 : 0);
    writeEepromFixedString(1200, 32, in.staSsid);
    writeEepromFixedString(1240, 64, in.staPassword);
    EEPROM.commit();
  }
  return ok;
}

uint32_t recordBootMode(JwsRunMode mode) {
  Preferences prefs;
  uint32_t count = 1;
  if (prefs.begin(kSysNs, false)) {
    count = prefs.getUInt("boot_count", 0) + 1;
    prefs.putUInt("boot_count", count);
    prefs.putUChar("last_mode", (uint8_t)mode);
    prefs.end();
  }
  return count;
}

void saveLastModeBeforeRestart(JwsRunMode mode) {
  Preferences prefs;
  if (prefs.begin(kSysNs, false)) {
    prefs.putUChar("last_mode", (uint8_t)mode);
    prefs.end();
  }
}

uint8_t getLastBootMode() {
  Preferences prefs;
  uint8_t m = 0;
  if (prefs.begin(kSysNs, true)) {
    m = prefs.getUChar("last_mode", 0);
    prefs.end();
  }
  return m;
}

uint32_t getBootCount() {
  Preferences prefs;
  uint32_t c = 0;
  if (prefs.begin(kSysNs, true)) {
    c = prefs.getUInt("boot_count", 0);
    prefs.end();
  }
  return c;
}

void loadCloudConfig(String &cloudUrlOut, bool &autoOtaOut) {
  Preferences prefs;
  if (prefs.begin(kCloudNs, true)) {
    bool hasUrl = prefs.isKey("cloud_url");
    String url = prefs.getString("cloud_url", "");
    bool autoOta = prefs.getBool("auto_ota", false);
    prefs.end();
    if (hasUrl) {
      url.trim();
      while (url.endsWith("/")) url.remove(url.length() - 1);
      cloudUrlOut = url.length() > 0 ? url : DEFAULT_CLOUD_URL;
      autoOtaOut = autoOta;
      return;
    }
  }

  String legacy = bacaEEPROMString(1350, 127);
  legacy.trim();
  while (legacy.endsWith("/")) legacy.remove(legacy.length() - 1);
  cloudUrlOut = legacy.length() > 0 ? legacy : DEFAULT_CLOUD_URL;
  autoOtaOut = (EEPROMReadint(1512) == 1);
}

bool saveCloudConfig(const String &cloudUrl, bool autoOta, bool hasUrl, bool hasAutoOta) {
  String curUrl;
  bool curAuto = false;
  loadCloudConfig(curUrl, curAuto);

  String nextUrl = hasUrl ? cloudUrl : curUrl;
  nextUrl.trim();
  while (nextUrl.endsWith("/")) nextUrl.remove(nextUrl.length() - 1);
  bool nextAuto = hasAutoOta ? autoOta : curAuto;

  Preferences prefs;
  bool ok = false;
  if (prefs.begin(kCloudNs, false)) {
    prefs.putString("cloud_url", nextUrl);
    prefs.putBool("auto_ota", nextAuto);
    prefs.end();
    ok = true;
  }

  writeEepromFixedString(1350, 128, nextUrl);
  EEPROM.write(1512, nextAuto ? 1 : 0);
  EEPROM.commit();
  return ok;
}

void populateJwsConfigJson(JsonDocument &doc, bool includeNetwork) {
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

  auto writeStyleJson = [&doc](int addr, const char *prefix) {
    MessageStyle s;
    EEPROM.get(addr, s);
    if (s.color == 0xFFFF && s.font == 0xFF) {
      s.color = 0xF800;
      s.font = 1;
      s.effect = 0;
      s.speed = 50;
      s.size = 1;
      s.flags = 0;
    }
    String p(prefix);
    doc[p + "_clr"] = s.color;
    doc[p + "_fnt"] = s.font;
    doc[p + "_eff"] = s.effect;
    doc[p + "_spd"] = s.speed;
    doc[p + "_sz"] = s.size;
    doc[p + "_flg"] = s.flags;
  };

  doc["n_masjid"] = bacaEEPROMString(550, 69);
  writeStyleJson(620, "pesan");
  doc["info1"] = bacaEEPROMString(100, 139);
  writeStyleJson(240, "i1");
  doc["info2"] = bacaEEPROMString(250, 139);
  writeStyleJson(390, "i2");
  doc["info3"] = bacaEEPROMString(400, 139);
  writeStyleJson(540, "i3");
  doc["teks_sholat"] = bacaEEPROMString(630, 69);
  writeStyleJson(700, "shl");
  doc["teks_jumat"] = bacaEEPROMString(710, 69);
  writeStyleJson(780, "jum");

  if (includeNetwork) {
    WifiCreds wc;
    loadWifiCreds(wc);
    doc["ssid"] = wc.apSsid;
    doc["password"] = wc.apPassword;
    doc["hide_ssid"] = wc.hideSsid ? 1 : 0;
  }

  uint8_t pcb = EEPROMReadint(950);
  if (pcb < 1 || pcb > 4) pcb = 1;
  doc["pcb_config"] = pcb;
  doc["panel_width"] = cfg_panel_width;
  doc["panel_height"] = cfg_panel_height;
  doc["panel_count"] = cfg_panel_count;
  doc["panel_scan"] = cfg_panel_scan;
  doc["panel_driver"] = cfg_panel_driver;
}

bool saveJwsConfigToLittleFs() {
  if (!beginStorage()) return false;
  DynamicJsonDocument doc(2560);
  populateJwsConfigJson(doc, false);

  File f = LittleFS.open(JWS_CONFIG_TMP_PATH, FILE_WRITE);
  if (!f) return false;
  size_t written = serializeJson(doc, f);
  f.close();
  if (written == 0) {
    LittleFS.remove(JWS_CONFIG_TMP_PATH);
    return false;
  }
  LittleFS.remove(JWS_CONFIG_PATH);
  return LittleFS.rename(JWS_CONFIG_TMP_PATH, JWS_CONFIG_PATH);
}

bool applyJsonSettingsPatch(JsonVariantConst doc, bool allowSystemFields, bool persist, bool &outShouldRestart) {
  outShouldRestart = false;
  if (!doc.is<JsonObjectConst>()) return false;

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

  if (doc.containsKey("iqom1")) { Iqomah[1] = doc["iqom1"].as<uint8_t>(); EEPROM.put(26, Iqomah[1]); }
  if (doc.containsKey("iqom4")) { Iqomah[4] = doc["iqom4"].as<uint8_t>(); EEPROM.put(27, Iqomah[4]); }
  if (doc.containsKey("iqom5")) { Iqomah[5] = doc["iqom5"].as<uint8_t>(); EEPROM.put(28, Iqomah[5]); }
  if (doc.containsKey("iqom6")) { Iqomah[6] = doc["iqom6"].as<uint8_t>(); EEPROM.put(29, Iqomah[6]); }
  if (doc.containsKey("iqom7")) { Iqomah[7] = doc["iqom7"].as<uint8_t>(); EEPROM.put(30, Iqomah[7]); }

  if (doc.containsKey("k1")) { Prm.k1 = doc["k1"].as<uint8_t>(); EEPROM.put(31, Prm.k1); }
  if (doc.containsKey("k4")) { Prm.k4 = doc["k4"].as<uint8_t>(); EEPROM.put(32, Prm.k4); }
  if (doc.containsKey("k5")) { Prm.k5 = doc["k5"].as<uint8_t>(); EEPROM.put(33, Prm.k5); }
  if (doc.containsKey("k6")) { Prm.k6 = doc["k6"].as<uint8_t>(); EEPROM.put(34, Prm.k6); }
  if (doc.containsKey("k7")) { Prm.k7 = doc["k7"].as<uint8_t>(); EEPROM.put(35, Prm.k7); }

  auto writeMsgStyle = [&doc](int addr, const char *prefix) {
    String p(prefix);
    if (!doc.containsKey(p + "_clr")) return;
    MessageStyle s;
    s.color = doc[p + "_clr"].as<uint16_t>();
    s.font = doc[p + "_fnt"] | 1;
    s.effect = doc[p + "_eff"] | 0;
    s.speed = doc[p + "_spd"] | 50;
    s.size = doc[p + "_sz"] | 1;
    s.flags = doc[p + "_flg"] | 0;
    memset(s.res, 0, sizeof(s.res));
    EEPROM.put(addr, s);
  };

  if (doc.containsKey("n_masjid")) {
    writeEepromFixedString(550, 70, doc["n_masjid"].as<String>());
    writeMsgStyle(620, "pesan");
  }
  if (doc.containsKey("info1")) {
    writeEepromFixedString(100, 140, doc["info1"].as<String>());
    writeMsgStyle(240, "i1");
  }
  if (doc.containsKey("info2")) {
    writeEepromFixedString(250, 140, doc["info2"].as<String>());
    writeMsgStyle(390, "i2");
  }
  if (doc.containsKey("info3")) {
    writeEepromFixedString(400, 140, doc["info3"].as<String>());
    writeMsgStyle(540, "i3");
  }
  if (doc.containsKey("teks_sholat")) {
    writeEepromFixedString(630, 70, doc["teks_sholat"].as<String>());
    writeMsgStyle(700, "shl");
  }
  if (doc.containsKey("teks_jumat")) {
    writeEepromFixedString(710, 70, doc["teks_jumat"].as<String>());
    writeMsgStyle(780, "jum");
  }

  if (allowSystemFields) {
    if (doc.containsKey("pcb_config")) {
      uint8_t pcb_val = doc["pcb_config"].as<uint8_t>();
      if (pcb_val >= 1 && pcb_val <= 4) {
        EEPROM.put(950, pcb_val);
        if (doc.containsKey("use_default") && doc["use_default"].as<uint8_t>() == 1) {
          EEPROM.put(940, pcb_val);
        }
        outShouldRestart = true;
      }
    }
    if (doc.containsKey("panel_width")) {
      cfg_panel_width = doc["panel_width"].as<uint8_t>();
      EEPROM.put(960, cfg_panel_width);
      outShouldRestart = true;
    }
    if (doc.containsKey("panel_height")) {
      cfg_panel_height = doc["panel_height"].as<uint8_t>();
      EEPROM.put(961, cfg_panel_height);
      outShouldRestart = true;
    }
    if (doc.containsKey("panel_count")) {
      cfg_panel_count = doc["panel_count"].as<uint8_t>();
      EEPROM.put(962, cfg_panel_count);
      outShouldRestart = true;
    }
    if (doc.containsKey("panel_scan")) {
      cfg_panel_scan = doc["panel_scan"].as<uint8_t>();
      EEPROM.put(963, cfg_panel_scan);
      outShouldRestart = true;
    }
    if (doc.containsKey("panel_driver")) {
      cfg_panel_driver = doc["panel_driver"].as<uint8_t>();
      EEPROM.put(964, cfg_panel_driver);
      outShouldRestart = true;
    }
  }

  if (persist) {
    EEPROM.commit();
    SavePrm();
    saveJwsConfigToLittleFs();
  } else {
    segarkanCacheTampilan();
  }
  return true;
}

void loadDefaultConfig() {
  set_default_prm();
  writeEepromFixedString(550, 70, "MASJID AL-JANNAH");
  writeEepromFixedString(100, 140, "Selamat Datang di Masjid Al-JANNAH");
  writeEepromFixedString(250, 140, "Luruskan dan rapatkan shaf sholat");
  writeEepromFixedString(400, 140, "Matikan atau senyapkan ponsel Anda");
  writeEepromFixedString(630, 70, "Ayo Sholat");
  writeEepromFixedString(710, 70, "Ayo Jumatan");
  EEPROM.commit();
  SavePrm();
  saveJwsConfigToLittleFs();
}

bool loadJwsConfig() {
  beginStorage();
  if (!gLittleFsMounted || !LittleFS.exists(JWS_CONFIG_PATH)) {
    SavePrm();
    return saveJwsConfigToLittleFs();
  }

  File f = LittleFS.open(JWS_CONFIG_PATH, FILE_READ);
  if (!f) {
    loadDefaultConfig();
    return false;
  }

  DynamicJsonDocument doc(2560);
  DeserializationError err = deserializeJson(doc, f);
  f.close();
  if (err) {
    Serial.printf("LittleFS JSON parse failed: %s\n", err.c_str());
    loadDefaultConfig();
    return false;
  }

  bool ignored = false;
  applyJsonSettingsPatch(doc.as<JsonVariantConst>(), false, false, ignored);
  EEPROM.commit();
  SavePrm();
  return true;
}
