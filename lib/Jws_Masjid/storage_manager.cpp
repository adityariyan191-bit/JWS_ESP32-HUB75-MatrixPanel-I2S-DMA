#include "storage_manager.h"
#include "Bagian_Remot_Wifi.h"
#include "Definition.h"
#include "Tampilan.h"
#include "gpio_switch.h"
#include "license_manager.h"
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
static const char *kHwNs = "hw_cfg";
static bool gLittleFsMounted = false;
static uint8_t gActivePcbType = DEFAULT_PCB;

static const pin_config_t &presetPinUntukPcb(uint8_t pcb) {
  if (pcb == 1) return PCB_A;
  if (pcb == 3) return PCB_C;
  if (pcb == 4) return PCB_D;
  return PCB_B;
}

static bool gpioAdaDiEsp32(int pin) {
  if (pin < 0 || pin > 39) return false;
  if (pin >= 6 && pin <= 11) return false;
  return pin != 20 && pin != 24 && (pin < 28 || pin > 31);
}

static bool cekSatuPin(
    const char *nama, int pin, bool wajibAktif, bool hanyaInput, String &errOut) {
  if (pin == -1) {
    if (wajibAktif) {
      errOut = String("Pin wajib ") + nama + " tidak boleh -1";
      return false;
    }
    return true;
  }
  if (pin >= 6 && pin <= 11) {
    errOut = String("Pin ") + nama + " (GPIO " + pin + ") terpakai Flash SPI";
    return false;
  }
  if (!gpioAdaDiEsp32(pin)) {
    errOut = String("Pin ") + nama + " (GPIO " + pin + ") tidak tersedia di ESP32";
    return false;
  }
  if (!hanyaInput && pin >= 34 && pin <= 39) {
    errOut = String("Pin output ") + nama + " (GPIO " + pin + ") khusus input-only";
    return false;
  }
  return true;
}

uint8_t getActivePcbType() {
  return gActivePcbType;
}

bool validasiPinoutJws(const pin_config_t &p, bool ketatBentrok, String &alasanOut) {
  struct ItemPin {
    const char *nama;
    int pin;
    bool wajib;
    bool inputOnlyBoleh;
  };
  const ItemPin daftar[] = {
      {"R1", p.R1_PIN, true, false},    {"G1", p.G1_PIN, true, false},
      {"B1", p.B1_PIN, true, false},    {"R2", p.R2_PIN, true, false},
      {"G2", p.G2_PIN, true, false},    {"B2", p.B2_PIN, true, false},
      {"A", p.A_PIN, true, false},      {"B", p.B_PIN, true, false},
      {"C", p.C_PIN, true, false},      {"D", p.D_PIN, false, false},
      {"E", p.E_PIN, false, false},     {"LAT", p.LAT, true, false},
      {"OE", p.OE, true, false},        {"CLK", p.CLK, true, false},
      {"BUZZ", p.BUZZ, false, false},   {"SDA", p.SDA, false, false},
      {"SCL", p.SCL, false, false},     {"RXD2", p.RXD2, false, true},
      {"TXD2", p.TXD2, false, false},   {"RELAY", p.RELAY, false, false},
      {"SWITCH", p.SWITCH_PIN, false, true},
  };
  uint64_t terpakaiMask = 0;
  for (const auto &it : daftar) {
    if (!cekSatuPin(it.nama, it.pin, it.wajib, it.inputOnlyBoleh, alasanOut)) {
      return false;
    }
    if (ketatBentrok && it.pin >= 0) {
      uint64_t bit = 1ULL << (uint8_t)it.pin;
      if (terpakaiMask & bit) {
        alasanOut = String("Bentrok GPIO ") + it.pin + " pada " + it.nama;
        return false;
      }
      terpakaiMask |= bit;
    }
  }
  if (p.BUZZ != -1 && (p.BUZZ_ON == p.BUZZ_OFF || (p.BUZZ_ON != 0 && p.BUZZ_ON != 1) ||
                       (p.BUZZ_OFF != 0 && p.BUZZ_OFF != 1))) {
    alasanOut = "Logika BUZZ_ON dan BUZZ_OFF harus 0/1 berbeda";
    return false;
  }
  return true;
}

static bool parsePinsJson(
    JsonObjectConst obj, const pin_config_t &base, pin_config_t &out, String &errOut) {
  out = base;
  if (obj.containsKey("r1")) out.R1_PIN = obj["r1"].as<int>();
  if (obj.containsKey("g1")) out.G1_PIN = obj["g1"].as<int>();
  if (obj.containsKey("b1")) out.B1_PIN = obj["b1"].as<int>();
  if (obj.containsKey("r2")) out.R2_PIN = obj["r2"].as<int>();
  if (obj.containsKey("g2")) out.G2_PIN = obj["g2"].as<int>();
  if (obj.containsKey("b2")) out.B2_PIN = obj["b2"].as<int>();
  if (obj.containsKey("a")) out.A_PIN = obj["a"].as<int>();
  if (obj.containsKey("b")) out.B_PIN = obj["b"].as<int>();
  if (obj.containsKey("c")) out.C_PIN = obj["c"].as<int>();
  if (obj.containsKey("d")) out.D_PIN = obj["d"].as<int>();
  if (obj.containsKey("e")) out.E_PIN = obj["e"].as<int>();
  if (obj.containsKey("lat")) out.LAT = obj["lat"].as<int>();
  if (obj.containsKey("oe")) out.OE = obj["oe"].as<int>();
  if (obj.containsKey("clk")) out.CLK = obj["clk"].as<int>();
  if (obj.containsKey("buzz")) out.BUZZ = obj["buzz"].as<int>();
  if (obj.containsKey("buzz_on")) out.BUZZ_ON = obj["buzz_on"].as<int>();
  if (obj.containsKey("buzz_off")) out.BUZZ_OFF = obj["buzz_off"].as<int>();
  if (obj.containsKey("sda")) out.SDA = obj["sda"].as<int>();
  if (obj.containsKey("scl")) out.SCL = obj["scl"].as<int>();
  if (obj.containsKey("rxd2")) out.RXD2 = obj["rxd2"].as<int>();
  if (obj.containsKey("txd2")) out.TXD2 = obj["txd2"].as<int>();
  if (obj.containsKey("relay")) out.RELAY = obj["relay"].as<int>();
  if (obj.containsKey("switch_pin")) out.SWITCH_PIN = obj["switch_pin"].as<int>();
  if (out.SWITCH_PIN == -1) out.SWITCH_PIN = MODE_SWITCH_PIN;
  return validasiPinoutJws(out, true, errOut);
}

static void pinsKeJson(const pin_config_t &p, JsonObject obj) {
  obj["r1"] = p.R1_PIN;   obj["g1"] = p.G1_PIN;   obj["b1"] = p.B1_PIN;
  obj["r2"] = p.R2_PIN;   obj["g2"] = p.G2_PIN;   obj["b2"] = p.B2_PIN;
  obj["a"] = p.A_PIN;     obj["b"] = p.B_PIN;     obj["c"] = p.C_PIN;
  obj["d"] = p.D_PIN;     obj["e"] = p.E_PIN;     obj["lat"] = p.LAT;
  obj["oe"] = p.OE;       obj["clk"] = p.CLK;     obj["buzz"] = p.BUZZ;
  obj["buzz_on"] = p.BUZZ_ON;
  obj["buzz_off"] = p.BUZZ_OFF;
  obj["sda"] = p.SDA;     obj["scl"] = p.SCL;     obj["rxd2"] = p.RXD2;
  obj["txd2"] = p.TXD2;   obj["relay"] = p.RELAY; obj["switch_pin"] = p.SWITCH_PIN;
}

bool saveHardwareConfig(uint8_t pcb, const pin_config_t &pins, bool setAsDefault) {
  if (pcb < 1 || pcb > 5) pcb = DEFAULT_PCB;
  gActivePcbType = pcb;

  Preferences prefs;
  bool ok = false;
  if (prefs.begin(kHwNs, false)) {
    prefs.putBool("init", true);
    prefs.putUChar("pcb", pcb);
    if (setAsDefault) prefs.putUChar("def_pcb", pcb);
    prefs.putUChar("pw", cfg_panel_width);
    prefs.putUChar("ph", cfg_panel_height);
    prefs.putUChar("pc", cfg_panel_count);
    prefs.putUChar("ps", cfg_panel_scan);
    prefs.putUChar("pd", cfg_panel_driver);
    if (pcb == 5) {
      prefs.putBytes("pins", &pins, sizeof(pin_config_t));
    }
    prefs.end();
    ok = true;
  }

  EEPROM.put(950, pcb);
  if (setAsDefault) EEPROM.put(940, pcb);
  EEPROM.put(960, cfg_panel_width);
  EEPROM.put(961, cfg_panel_height);
  EEPROM.put(962, cfg_panel_count);
  EEPROM.put(963, cfg_panel_scan);
  EEPROM.put(964, cfg_panel_driver);
  EEPROM.commit();
  return ok;
}

void loadHardwareConfig(uint8_t &pcbOut, pin_config_t &pinsOut) {
  Preferences prefs;
  if (prefs.begin(kHwNs, true)) {
    if (prefs.getBool("init", false)) {
      uint8_t pcb = prefs.getUChar("pcb", 1);
      uint8_t pw = prefs.getUChar("pw", cfg_panel_width);
      uint8_t ph = prefs.getUChar("ph", cfg_panel_height);
      uint8_t pc = prefs.getUChar("pc", cfg_panel_count);
      uint8_t ps = prefs.getUChar("ps", cfg_panel_scan);
      uint8_t pd = prefs.getUChar("pd", cfg_panel_driver);
      if (pw >= 8 && pw < 255) cfg_panel_width = pw;
      if (ph >= 8 && ph < 255) cfg_panel_height = ph;
      if (pc >= 1 && pc < 32) cfg_panel_count = pc;
      if (ps < 4) cfg_panel_scan = ps;
      if (pd < 10) cfg_panel_driver = pd;

      if (pcb == 5 && prefs.getBytesLength("pins") == sizeof(pin_config_t)) {
        pin_config_t loadedPins;
        prefs.getBytes("pins", &loadedPins, sizeof(pin_config_t));
        prefs.end();
        String alasan;
        if (validasiPinoutJws(loadedPins, true, alasan)) {
          pcbOut = 5;
          pinsOut = loadedPins;
          gActivePcbType = 5;
          return;
        }
        pcb = DEFAULT_PCB;
      } else {
        prefs.end();
      }
      if (pcb < 1 || pcb > 4) pcb = DEFAULT_PCB;
      pcbOut = pcb;
      pinsOut = presetPinUntukPcb(pcb);
      gActivePcbType = pcb;
      return;
    }
    prefs.end();
  }

  // Boot pabrik pertama kali: pakai /jws_config.json hanya bila pinout eksplisit atau EEPROM pernah diset
  uint8_t legacyPcb = EEPROMReadint(950);
  if (gLittleFsMounted && LittleFS.exists(JWS_CONFIG_PATH)) {
    File f = LittleFS.open(JWS_CONFIG_PATH, FILE_READ);
    if (f) {
      DynamicJsonDocument doc(6144);
      if (deserializeJson(doc, f) == DeserializationError::Ok) {
        f.close();
        bool punyaPinEksplisit = doc["pins"].is<JsonObjectConst>();
        int jsonPcb = doc["pcb_config"] | 0;
        bool adaSettingEksplisit =
            punyaPinEksplisit || (legacyPcb >= 1 && legacyPcb <= 5) || (jsonPcb >= 2 && jsonPcb <= 5);
        if (adaSettingEksplisit) {
          bool ignored = false;
          String err;
          applyJsonSettingsPatch(doc.as<JsonVariantConst>(), true, false, ignored, &err);
          pcbOut = gActivePcbType;
          pinsOut = ACTIVE_PIN;
          saveHardwareConfig(pcbOut, pinsOut, false);
          return;
        }
      } else {
        f.close();
      }
    }
  }

  // Fallback legacy EEPROM 940..964 (bawaan DEFAULT_PCB = 2 PCB Hijau)
  uint8_t defPcb = EEPROMReadint(940);
  if (defPcb < 1 || defPcb > 4) defPcb = DEFAULT_PCB;
  uint8_t pcb = legacyPcb;
  if (pcb < 1 || pcb > 4) pcb = defPcb;

  uint8_t pw = EEPROMReadint(960);
  uint8_t ph = EEPROMReadint(961);
  uint8_t pc = EEPROMReadint(962);
  uint8_t ps = EEPROMReadint(963);
  uint8_t pd = EEPROMReadint(964);
  if (pw >= 8 && pw < 255) cfg_panel_width = pw;
  if (ph >= 8 && ph < 255) cfg_panel_height = ph;
  if (pc >= 1 && pc < 32) cfg_panel_count = pc;
  if (ps < 4) cfg_panel_scan = ps;
  if (pd < 10) cfg_panel_driver = pd;

  pcbOut = pcb;
  pinsOut = presetPinUntukPcb(pcb);
  gActivePcbType = pcb;
}

void populateAudioJson(JsonObject obj) {
  char k[8];
  for (int i = 0; i < 5; i++) {
    snprintf(k, sizeof(k), "q%d_trk", i); obj[k] = PrmAudio.prayers[i].q_trk;
    snprintf(k, sizeof(k), "q%d_en", i);  obj[k] = PrmAudio.prayers[i].q_en;
    snprintf(k, sizeof(k), "t%d_trk", i); obj[k] = PrmAudio.prayers[i].t_trk;
    snprintf(k, sizeof(k), "t%d_en", i);  obj[k] = PrmAudio.prayers[i].t_en;
    snprintf(k, sizeof(k), "a%d_trk", i); obj[k] = PrmAudio.prayers[i].a_trk;
    snprintf(k, sizeof(k), "a%d_en", i);  obj[k] = PrmAudio.prayers[i].a_en;
    snprintf(k, sizeof(k), "i%d_trk", i); obj[k] = PrmAudio.prayers[i].i_trk;
    snprintf(k, sizeof(k), "i%d_en", i);  obj[k] = PrmAudio.prayers[i].i_en;
  }
  obj["al_h"] = PrmAudio.al_h;
  obj["al_m"] = PrmAudio.al_m;
  obj["al_trk"] = PrmAudio.al_trk;
  obj["al_en"] = PrmAudio.al_en;
  obj["sc_h"] = PrmAudio.sc_h;
  obj["sc_m"] = PrmAudio.sc_m;
  obj["sc_trk"] = PrmAudio.sc_trk;
  obj["sc_en"] = PrmAudio.sc_en;
  obj["audio_vol"] = PrmAudio.vol;
}

void applyAudioJson(JsonObjectConst obj) {
  char k[8];
  for (int i = 0; i < 5; i++) {
    snprintf(k, sizeof(k), "q%d_trk", i); if (obj.containsKey(k)) PrmAudio.prayers[i].q_trk = obj[k];
    snprintf(k, sizeof(k), "q%d_en", i);  if (obj.containsKey(k)) PrmAudio.prayers[i].q_en = (uint8_t)obj[k];
    snprintf(k, sizeof(k), "t%d_trk", i); if (obj.containsKey(k)) PrmAudio.prayers[i].t_trk = obj[k];
    snprintf(k, sizeof(k), "t%d_en", i);  if (obj.containsKey(k)) PrmAudio.prayers[i].t_en = (uint8_t)obj[k];
    snprintf(k, sizeof(k), "a%d_trk", i); if (obj.containsKey(k)) PrmAudio.prayers[i].a_trk = obj[k];
    snprintf(k, sizeof(k), "a%d_en", i);  if (obj.containsKey(k)) PrmAudio.prayers[i].a_en = (uint8_t)obj[k];
    snprintf(k, sizeof(k), "i%d_trk", i); if (obj.containsKey(k)) PrmAudio.prayers[i].i_trk = obj[k];
    snprintf(k, sizeof(k), "i%d_en", i);  if (obj.containsKey(k)) PrmAudio.prayers[i].i_en = (uint8_t)obj[k];
  }
  if (obj.containsKey("al_h")) PrmAudio.al_h = obj["al_h"];
  if (obj.containsKey("al_m")) PrmAudio.al_m = obj["al_m"];
  if (obj.containsKey("al_trk")) PrmAudio.al_trk = obj["al_trk"];
  if (obj.containsKey("al_en")) PrmAudio.al_en = obj["al_en"];
  if (obj.containsKey("sc_h")) PrmAudio.sc_h = obj["sc_h"];
  if (obj.containsKey("sc_m")) PrmAudio.sc_m = obj["sc_m"];
  if (obj.containsKey("sc_trk")) PrmAudio.sc_trk = obj["sc_trk"];
  if (obj.containsKey("sc_en")) PrmAudio.sc_en = obj["sc_en"];
  if (obj.containsKey("audio_vol")) PrmAudio.vol = obj["audio_vol"];
}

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

static String bersihkanNamaSsid(const String &raw) {
  String out;
  out.reserve(raw.length());
  bool prevSpace = true;
  for (size_t i = 0; i < raw.length(); ++i) {
    char c = raw.charAt(i);
    if (c < 0x20 || c > 0x7E) c = ' ';
    if (c == ' ') {
      if (!prevSpace) {
        out += ' ';
        prevSpace = true;
      }
    } else {
      out += c;
      prevSpace = false;
    }
  }
  while (out.length() > 0) {
    char b = out.charAt(out.length() - 1);
    if (b == ' ' || b == '-' || b == '_' || b == '.' || b == '\'') {
      out.remove(out.length() - 1);
    } else {
      break;
    }
  }
  while (out.length() > 0) {
    char a = out.charAt(0);
    if (a == ' ' || a == '-' || a == '_') {
      out.remove(0, 1);
    } else {
      break;
    }
  }
  return out;
}

String bacaNamaMasjidAktif() {
  String s = bacaEEPROMString(550, 69);
  s.trim();
  if (s.length() > 0) return s;

  if (gLittleFsMounted && LittleFS.exists(JWS_CONFIG_PATH)) {
    File f = LittleFS.open(JWS_CONFIG_PATH, FILE_READ);
    if (f) {
      StaticJsonDocument<64> filter;
      filter["n_masjid"] = true;
      StaticJsonDocument<192> doc;
      if (deserializeJson(doc, f, DeserializationOption::Filter(filter)) == DeserializationError::Ok) {
        String j = doc["n_masjid"] | "";
        j.trim();
        if (j.length() > 0) {
          f.close();
          return j;
        }
      }
      f.close();
    }
  }
  return String(DEFAULT_MASJID_NAME);
}

String bangunSsidDefaultJws(const String &namaMasjid, const String &deviceId) {
  String id = deviceId;
  id.trim();
  id.toUpperCase();
  if (id.length() == 0) id = "JWS-000000-0000";

  const String suffix = "_" + id;
  const int maxTotal = 31;
  const int maxPrefix = max(4, maxTotal - (int)suffix.length());

  String prefix = bersihkanNamaSsid(namaMasjid);
  if (prefix.length() == 0) {
    prefix = bersihkanNamaSsid(String(DEFAULT_MASJID_NAME));
  }
  if ((int)prefix.length() > maxPrefix) {
    String upper = prefix;
    upper.toUpperCase();
    const bool semuaKapital = (prefix.length() > 1 && isupper((unsigned char)prefix.charAt(1)));
    struct PetaSingkat {
      const char *src;
      const char *kap;
      const char *mix;
    };
    const PetaSingkat peta[] = {
      {"MASJID JAMI' ", "MSJ ", "Msj "},
      {"MASJID JAMI ", "MSJ ", "Msj "},
      {"MASJID AGUNG ", "MSJ ", "Msj "},
      {"MASJID RAYA ", "MSJ ", "Msj "},
      {"MASJID ", "MSJ ", "Msj "},
      {"MUSHOLLA ", "MSH ", "Msh "},
      {"MUSHOLA ", "MSH ", "Msh "},
      {"MUSALA ", "MSH ", "Msh "},
      {"SURAU ", "SR ", "Sr "},
      {"LANGGAR ", "LG ", "Lg "},
    };
    for (const auto &it : peta) {
      if (upper.startsWith(it.src)) {
        prefix = String(semuaKapital ? it.kap : it.mix) + prefix.substring(strlen(it.src));
        break;
      }
    }
    prefix = bersihkanNamaSsid(prefix);
  }
  if ((int)prefix.length() > maxPrefix) {
    prefix = prefix.substring(0, maxPrefix);
    prefix = bersihkanNamaSsid(prefix);
  }
  if (prefix.length() == 0) prefix = "JWS";

  String ssid = prefix + suffix;
  if ((int)ssid.length() > maxTotal) ssid = ssid.substring(0, maxTotal);
  return ssid;
}

void loadWifiCreds(WifiCreds &out) {
  const String devId = licenseManager.getDeviceId();
  const String defaultDinamis = bangunSsidDefaultJws(bacaNamaMasjidAktif(), devId);
  const String pwStandar = LicenseManager::computeDefaultApPassword(devId);
  Preferences prefs;
  if (prefs.begin(kWifiNs, true)) {
    bool initialized = prefs.isKey("ap_ssid") || prefs.isKey("has_creds");
    if (initialized) {
      out.apSsid = prefs.getString("ap_ssid", "");
      out.apPassword = prefs.getString("ap_pw", "");
      out.hideSsid = prefs.getBool("hide_ssid", false);
      const bool hasCustomFlag = prefs.isKey("ap_custom");
      out.apCustom = prefs.getBool("ap_custom", false);
      const bool hasPwCustomFlag = prefs.isKey("ap_pw_custom");
      out.apPwCustom = prefs.getBool("ap_pw_custom", false);
      out.staSsid = prefs.getString("sta_ssid", "");
      out.staPassword = prefs.getString("sta_pw", "");
      out.hasStaCreds = prefs.getBool("has_creds", out.staSsid.length() > 0);
      out.staModeEnabled = prefs.getBool("sta_mode", false);
      out.staVerifiedOk = prefs.getBool("sta_ok", false);
      prefs.end();

      bool perluSimpan = false;
      if (!hasCustomFlag && out.apSsid.length() > 0 && out.apSsid != DEFAULT_AP_SSID && out.apSsid != defaultDinamis) {
        out.apCustom = true;
        perluSimpan = true;
      }
      if (!out.apCustom && (out.apSsid.length() == 0 || out.apSsid == DEFAULT_AP_SSID)) {
        out.apSsid = defaultDinamis;
        perluSimpan = true;
      } else if (out.apSsid.length() == 0) {
        out.apSsid = defaultDinamis;
        out.apCustom = false;
        perluSimpan = true;
      }
      if (!hasPwCustomFlag && out.apPassword.length() >= 8 && out.apPassword != DEFAULT_AP_PW && out.apPassword != pwStandar) {
        out.apPwCustom = true;
        perluSimpan = true;
      }
      if (!out.apPwCustom && (out.apPassword.length() < 8 || out.apPassword == DEFAULT_AP_PW)) {
        out.apPassword = pwStandar;
        perluSimpan = true;
      } else if (out.apPassword.length() < 8) {
        out.apPassword = pwStandar;
        out.apPwCustom = false;
        perluSimpan = true;
      }
      if (!out.hasStaCreds || out.staSsid.length() == 0) out.staModeEnabled = false;
      if (perluSimpan) {
        saveWifiCreds(out, true);
      }
      return;
    }
    prefs.end();
  }

  // Migrasi satu kali dari EEPROM legacy bila NVS wifi_creds masih kosong (awal tetap Mode AP)
  String eAp = bacaEEPROMString(800, 31);
  String eApPw = bacaEEPROMString(850, 63);
  String eSta = bacaEEPROMString(1200, 31);
  String eStaPw = bacaEEPROMString(1240, 63);

  const bool punyaCustomLama = (eAp.length() > 0 && eAp != DEFAULT_AP_SSID && eAp != defaultDinamis);
  const bool punyaPwCustomLama = (eApPw.length() >= 8 && eApPw != DEFAULT_AP_PW && eApPw != pwStandar);
  out.apCustom = punyaCustomLama;
  out.apSsid = punyaCustomLama ? eAp : defaultDinamis;
  out.apPwCustom = punyaPwCustomLama;
  out.apPassword = punyaPwCustomLama ? eApPw : pwStandar;
  out.hideSsid = EEPROMReadint(920) == 1;
  out.staSsid = (eSta != "null") ? eSta : "";
  out.staPassword = eStaPw;
  out.hasStaCreds = out.staSsid.length() > 0;
  out.staModeEnabled = false;
  out.staVerifiedOk = false;
  saveWifiCreds(out, true);
}

bool saveWifiCreds(const WifiCreds &in, bool mirrorEeprom) {
  Preferences prefs;
  bool ok = false;
  const bool hasSta = in.staSsid.length() > 0;
  const bool nextStaMode = hasSta && in.staModeEnabled;
  const String devId = licenseManager.getDeviceId();
  const String safeApSsid = in.apSsid.length() > 0
                                ? in.apSsid
                                : bangunSsidDefaultJws(bacaNamaMasjidAktif(), devId);
  const String safeApPw = in.apPassword.length() >= 8
                              ? in.apPassword
                              : LicenseManager::computeDefaultApPassword(devId);
  if (prefs.begin(kWifiNs, false)) {
    prefs.putString("ap_ssid", safeApSsid);
    prefs.putString("ap_pw", safeApPw);
    prefs.putBool("hide_ssid", in.hideSsid);
    prefs.putBool("ap_custom", in.apCustom);
    prefs.putBool("ap_pw_custom", in.apPwCustom);
    prefs.putString("sta_ssid", in.staSsid);
    prefs.putString("sta_pw", in.staPassword);
    prefs.putBool("has_creds", hasSta);
    prefs.putBool("sta_mode", nextStaMode);
    prefs.putBool("sta_ok", hasSta ? in.staVerifiedOk : false);
    prefs.end();
    ok = true;
  }

  ssid_str = safeApSsid;
  pw_str = safeApPw;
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

void saveStaModeFlags(bool staModeEnabled, bool staVerifiedOk, bool updateMode, bool updateVerified) {
  Preferences prefs;
  if (prefs.begin(kWifiNs, false)) {
    if (updateMode) prefs.putBool("sta_mode", staModeEnabled);
    if (updateVerified) prefs.putBool("sta_ok", staVerifiedOk);
    prefs.end();
  }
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

uint64_t getAppliedConfigVer() {
  Preferences prefs;
  uint64_t v = 0;
  if (prefs.begin(kSysNs, true)) {
    v = prefs.getULong64("cfg_ver", 0);
    prefs.end();
  }
  return v;
}

void saveAppliedConfigVer(uint64_t ver) {
  Preferences prefs;
  if (prefs.begin(kSysNs, false)) {
    prefs.putULong64("cfg_ver", ver);
    prefs.end();
  }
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
  doc["latitude"] = isfinite(Prm.latitude) ? Prm.latitude : -7.9419f;
  doc["longitude"] = isfinite(Prm.longitude) ? Prm.longitude : 112.6227f;
  doc["altitude"] = isfinite(Prm.altitude) ? Prm.altitude : 510.0f;
  doc["zonawaktu"] = isfinite(Prm.zonawaktu) ? Prm.zonawaktu : 7.0f;
  doc["kecerahan"] = Prm.kecerahan;
  doc["ihyati"] = (Prm.ihyati <= 15) ? Prm.ihyati : 2;
  doc["ch"] = Prm.ch;
  doc["buzzer"] = Prm.buzzer;
  doc["SO"] = Prm.SO;
  doc["JM"] = Prm.JM;
  doc["display_mode"] = getDisplayMode();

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
    doc["password"] = licenseManager.isActivated() ? wc.apPassword : String("");
    doc["hide_ssid"] = wc.hideSsid ? 1 : 0;
    doc["ap_custom"] = wc.apCustom ? 1 : 0;
    doc["ap_pw_custom"] = wc.apPwCustom ? 1 : 0;
    doc["sta_ssid"] = wc.staSsid;
    doc["sta_mode"] = wc.staModeEnabled ? 1 : 0;

    String cloudUrl;
    bool autoOta = false;
    loadCloudConfig(cloudUrl, autoOta);
    doc["cloud_url"] = cloudUrl;
    doc["auto_ota"] = autoOta ? 1 : 0;
  }

  doc["pcb_config"] = gActivePcbType;
  doc["panel_width"] = cfg_panel_width;
  doc["panel_height"] = cfg_panel_height;
  doc["panel_count"] = cfg_panel_count;
  doc["panel_scan"] = cfg_panel_scan;
  doc["panel_driver"] = cfg_panel_driver;
  pinsKeJson(ACTIVE_PIN, doc.createNestedObject("pins"));
  populateAudioJson(doc.createNestedObject("audio"));
}

bool saveJwsConfigToLittleFs() {
  if (!beginStorage()) return false;
  DynamicJsonDocument doc(6144);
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

bool applyJsonSettingsPatch(
    JsonVariantConst doc,
    bool allowSystemFields,
    bool persist,
    bool &outShouldRestart,
    String *errOut) {
  outShouldRestart = false;
  if (!doc.is<JsonObjectConst>()) {
    if (errOut) *errOut = "Format JSON tidak valid";
    return false;
  }

  // Validasi hardware/pinout terlebih dahulu sebelum memodifikasi konfigurasi apa pun
  uint8_t nextPcb = gActivePcbType;
  pin_config_t nextPins = ACTIVE_PIN;
  bool hwChanged = false;
  bool useDefaultPcb = false;
  if (allowSystemFields) {
    if (doc.containsKey("pcb_config")) {
      int reqPcb = doc["pcb_config"].as<int>();
      if (reqPcb < 1 || reqPcb > 5) {
        if (errOut) *errOut = "pcb_config harus bernilai 1..5";
        return false;
      }
      nextPcb = (uint8_t)reqPcb;
      nextPins = (nextPcb <= 4) ? presetPinUntukPcb(nextPcb) : ACTIVE_PIN;
      useDefaultPcb = doc.containsKey("use_default") && doc["use_default"].as<uint8_t>() == 1;
      hwChanged = true;
      outShouldRestart = true;
    }
    if (doc["pins"].is<JsonObjectConst>()) {
      String pinErr;
      if (!parsePinsJson(doc["pins"].as<JsonObjectConst>(), nextPins, nextPins, pinErr)) {
        if (errOut) *errOut = pinErr;
        return false;
      }
      if (!doc.containsKey("pcb_config")) {
        nextPcb = 5;
      }
      hwChanged = true;
      outShouldRestart = true;
    } else if (nextPcb == 5 && doc.containsKey("pcb_config")) {
      String pinErr;
      if (!validasiPinoutJws(nextPins, true, pinErr)) {
        if (errOut) *errOut = pinErr;
        return false;
      }
    }
  }

  if (doc.containsKey("latitude") && !doc["latitude"].isNull()) {
    float v = doc["latitude"].as<float>();
    if (isfinite(v) && v >= -90.0f && v <= 90.0f) {
      Prm.latitude = v;
      EEPROMWritefloat(1, Prm.latitude);
    }
  }
  if (doc.containsKey("longitude") && !doc["longitude"].isNull()) {
    float v = doc["longitude"].as<float>();
    if (isfinite(v) && v >= -180.0f && v <= 180.0f) {
      Prm.longitude = v;
      EEPROMWritefloat(5, Prm.longitude);
    }
  }
  if (doc.containsKey("altitude") && !doc["altitude"].isNull()) {
    float v = doc["altitude"].as<float>();
    if (isfinite(v) && v >= 0.0f && v <= 9000.0f) {
      Prm.altitude = v;
      EEPROMWritefloat(9, Prm.altitude);
    }
  }
  if (doc.containsKey("zonawaktu") && !doc["zonawaktu"].isNull()) {
    float v = doc["zonawaktu"].as<float>();
    if (isfinite(v) && v >= -12.0f && v <= 14.0f) {
      Prm.zonawaktu = v;
      EEPROMWritefloat(13, Prm.zonawaktu);
    }
  }
  if (doc.containsKey("kecerahan") && !doc["kecerahan"].isNull()) {
    Prm.kecerahan = doc["kecerahan"].as<uint8_t>();
    EEPROM.put(17, Prm.kecerahan);
  }
  if (doc.containsKey("ihyati") && !doc["ihyati"].isNull()) {
    int v = doc["ihyati"].as<int>();
    Prm.ihyati = (uint8_t)constrain(v, 0, 15);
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
  if (doc.containsKey("display_mode")) {
    uint8_t mode = (uint8_t)constrain(doc["display_mode"].as<int>(), 0, 5);
    EEPROM.put(966, mode);
    setDisplayMode(mode);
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

  bool masjidBerubah = false;
  String masjidBaru;
  if (doc.containsKey("n_masjid")) {
    masjidBaru = doc["n_masjid"].as<String>();
    masjidBaru.trim();
    writeEepromFixedString(550, 70, masjidBaru);
    writeMsgStyle(620, "pesan");
    masjidBerubah = true;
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

  if (doc["audio"].is<JsonObjectConst>()) {
    applyAudioJson(doc["audio"].as<JsonObjectConst>());
    EEPROM.put(1100, PrmAudio);
  }

  bool apSsidDiubahEksplisit = false;
  if (allowSystemFields) {
    if (doc.containsKey("panel_width")) {
      int v = doc["panel_width"].as<int>();
      cfg_panel_width = (uint8_t)constrain(v, 8, 255);
      hwChanged = true;
      outShouldRestart = true;
    }
    if (doc.containsKey("panel_height")) {
      int v = doc["panel_height"].as<int>();
      cfg_panel_height = (uint8_t)constrain(v, 8, 255);
      hwChanged = true;
      outShouldRestart = true;
    }
    if (doc.containsKey("panel_count")) {
      int v = doc["panel_count"].as<int>();
      cfg_panel_count = (uint8_t)constrain(v, 1, 16);
      hwChanged = true;
      outShouldRestart = true;
    }
    if (doc.containsKey("panel_scan")) {
      int v = doc["panel_scan"].as<int>();
      cfg_panel_scan = (uint8_t)constrain(v, 0, 3);
      hwChanged = true;
      outShouldRestart = true;
    }
    if (doc.containsKey("panel_driver")) {
      int v = doc["panel_driver"].as<int>();
      cfg_panel_driver = (uint8_t)constrain(v, 0, 9);
      hwChanged = true;
      outShouldRestart = true;
    }

    if (hwChanged) {
      ACTIVE_PIN = nextPins;
      if (persist) {
        saveHardwareConfig(nextPcb, nextPins, useDefaultPcb);
      } else {
        gActivePcbType = nextPcb;
      }
    }

    // Dukung pembaruan WiFi & Cloud dalam 1 transaksi Setup Awal / File Config
    if (doc.containsKey("sta_ssid") || doc.containsKey("sta_pw") ||
        doc.containsKey("sta_mode") ||
        doc.containsKey("ap_ssid") || doc.containsKey("ap_pw") ||
        doc.containsKey("ssid") || doc.containsKey("password") ||
        doc.containsKey("hide_ssid") || doc.containsKey("ap_ssid_auto") ||
        doc.containsKey("ap_pw_auto")) {
      WifiCreds wc;
      loadWifiCreds(wc);
      const String devId = licenseManager.getDeviceId();
      const String targetMasjid =
          (masjidBerubah && masjidBaru.length() > 0) ? masjidBaru : bacaNamaMasjidAktif();
      const String autoSsid = bangunSsidDefaultJws(targetMasjid, devId);
      const String autoPw = LicenseManager::computeDefaultApPassword(devId);
      const bool mintaAuto =
          doc.containsKey("ap_ssid_auto") &&
          ((doc["ap_ssid_auto"].as<int>() == 1) || (doc["ap_ssid_auto"].as<bool>() == true));
      const bool mintaPwAuto =
          doc.containsKey("ap_pw_auto") &&
          ((doc["ap_pw_auto"].as<int>() == 1) || (doc["ap_pw_auto"].as<bool>() == true));

      if (doc.containsKey("sta_ssid")) {
        wc.staSsid = doc["sta_ssid"].as<String>();
        wc.staSsid.trim();
        wc.hasStaCreds = wc.staSsid.length() > 0;
        wc.staModeEnabled = wc.hasStaCreds;
        wc.staVerifiedOk = false;
      }
      if (doc.containsKey("sta_pw")) {
        wc.staPassword = doc["sta_pw"].as<String>();
        wc.staVerifiedOk = false;
      }
      if (doc.containsKey("sta_mode")) {
        bool wantSta = (doc["sta_mode"].as<int>() == 1) || (doc["sta_mode"].as<bool>() == true);
        wc.staModeEnabled = wantSta && wc.hasStaCreds;
      }
      if (mintaAuto) {
        wc.apCustom = false;
        if (autoSsid != wc.apSsid) {
          wc.apSsid = autoSsid;
          outShouldRestart = true;
        }
        apSsidDiubahEksplisit = true;
      } else if (doc.containsKey("ap_ssid") || doc.containsKey("ssid")) {
        String s = (doc["ap_ssid"] | doc["ssid"]).as<String>();
        s.trim();
        if (s.length() == 0) {
          wc.apCustom = false;
          if (autoSsid != wc.apSsid) {
            wc.apSsid = autoSsid;
            outShouldRestart = true;
          }
          apSsidDiubahEksplisit = true;
        } else {
          wc.apCustom = (s != autoSsid && s != DEFAULT_AP_SSID);
          if (s != wc.apSsid) {
            wc.apSsid = s;
            outShouldRestart = true;
          }
          apSsidDiubahEksplisit = true;
        }
      }
      if (mintaPwAuto) {
        wc.apPwCustom = false;
        if (autoPw != wc.apPassword) {
          wc.apPassword = autoPw;
          outShouldRestart = true;
        }
      } else if (doc.containsKey("ap_pw") || doc.containsKey("password")) {
        String p = (doc["ap_pw"] | doc["password"]).as<String>();
        if (p.length() == 0) {
          wc.apPwCustom = false;
          if (autoPw != wc.apPassword) {
            wc.apPassword = autoPw;
            outShouldRestart = true;
          }
        } else if (p.length() >= 8) {
          wc.apPwCustom = (p != autoPw && p != DEFAULT_AP_PW);
          if (p != wc.apPassword) {
            wc.apPassword = p;
            outShouldRestart = true;
          }
        }
      }
      if (doc.containsKey("hide_ssid")) {
        bool nh = (doc["hide_ssid"].as<int>() == 1) || (doc["hide_ssid"].as<bool>() == true);
        if (nh != wc.hideSsid) {
          wc.hideSsid = nh;
          outShouldRestart = true;
        }
      }
      saveWifiCreds(wc, true);
    }

    if (doc.containsKey("cloud_url") || doc.containsKey("auto_ota")) {
      String cUrl = doc["cloud_url"] | "";
      bool hasUrl = doc.containsKey("cloud_url");
      bool hasAuto = doc.containsKey("auto_ota");
      bool aOta = doc["auto_ota"] | false;
      if (!aOta && doc["auto_ota"].as<int>() == 1) aOta = true;
      saveCloudConfig(cUrl, aOta, hasUrl, hasAuto);
    }
  }

  if (persist && !apSsidDiubahEksplisit && masjidBerubah) {
    WifiCreds wc;
    loadWifiCreds(wc);
    if (!wc.apCustom || wc.apSsid == DEFAULT_AP_SSID) {
      String autoSsid = bangunSsidDefaultJws(masjidBaru, licenseManager.getDeviceId());
      if (autoSsid != wc.apSsid) {
        wc.apSsid = autoSsid;
        wc.apCustom = false;
        saveWifiCreds(wc, true);
        if (allowSystemFields && gpioSwitch.initialMode() == JWS_MODE_AP) {
          outShouldRestart = true;
        }
      }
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
  writeEepromFixedString(550, 70, DEFAULT_MASJID_NAME);
  String infoAwal = String("Selamat Datang di ") + DEFAULT_MASJID_NAME;
  writeEepromFixedString(100, 140, infoAwal);
  writeEepromFixedString(250, 140, "Luruskan dan rapatkan shaf sholat");
  writeEepromFixedString(400, 140, "Matikan atau senyapkan ponsel Anda");
  writeEepromFixedString(630, 70, "LURUS DAN RAPATKAN SHAF");
  writeEepromFixedString(710, 70, "Khatib : USTADZ | Imam : USTADZ");
  EEPROM.put(966, (uint8_t)0);
  setDisplayMode(0);
  EEPROM.commit();
  SavePrm();
  WifiCreds wc;
  loadWifiCreds(wc);
  if (!wc.apCustom) {
    wc.apSsid = bangunSsidDefaultJws(DEFAULT_MASJID_NAME, licenseManager.getDeviceId());
    saveWifiCreds(wc, true);
  }
  saveJwsConfigToLittleFs();
}

bool loadJwsConfig() {
  beginStorage();
  if (!gLittleFsMounted || !LittleFS.exists(JWS_CONFIG_PATH)) {
    SavePrm();
    if (bacaEEPROMString(550, 69).length() == 0) {
      loadDefaultConfig();
      return true;
    }
    return saveJwsConfigToLittleFs();
  }

  File f = LittleFS.open(JWS_CONFIG_PATH, FILE_READ);
  if (!f) {
    loadDefaultConfig();
    return false;
  }

  DynamicJsonDocument doc(6144);
  DeserializationError err = deserializeJson(doc, f);
  f.close();
  if (err) {
    Serial.printf("LittleFS JSON parse failed: %s\n", err.c_str());
    loadDefaultConfig();
    return false;
  }

  bool ignored = false;
  applyJsonSettingsPatch(doc.as<JsonVariantConst>(), false, false, ignored);
  // Tandai header EEPROM terinisialisasi agar SavePrm() tidak menimpa data /jws_config.json setelah NVS dihapus
  EEPROM.write(0, 99);
  EEPROM.commit();
  SavePrm();
  // Migrasikan bawaan lama ("Ayo Jumatan" / "Ayo Sholat") & pulihkan /jws_config.json jika rusak
  bool perluSimpanLittleFs = false;
  String curJumat = bacaEEPROMString(710, 69);
  curJumat.trim();
  if (curJumat.length() == 0 || curJumat.equalsIgnoreCase("Ayo Jumatan")) {
    writeEepromFixedString(710, 70, "Khatib : USTADZ | Imam : USTADZ");
    perluSimpanLittleFs = true;
  }
  String curSholat = bacaEEPROMString(630, 69);
  curSholat.trim();
  if (curSholat.length() == 0 || curSholat.equalsIgnoreCase("Ayo Sholat")) {
    writeEepromFixedString(630, 70, "LURUS DAN RAPATKAN SHAF");
    perluSimpanLittleFs = true;
  }
  const float jLat = doc["latitude"] | NAN;
  const float jLon = doc["longitude"] | NAN;
  const int jIkh = doc["ihyati"] | 2;
  if (!isfinite(jLat) || !isfinite(jLon) || jIkh < 0 || jIkh > 15 ||
      (fabsf(jLat) < 0.0001f && fabsf(jLon) < 0.0001f)) {
    perluSimpanLittleFs = true;
  }
  if (perluSimpanLittleFs) {
    EEPROM.commit();
    segarkanCacheTampilan();
    saveJwsConfigToLittleFs();
  }
  return true;
}
