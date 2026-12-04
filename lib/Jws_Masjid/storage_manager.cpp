#include "storage_manager.h"
#include "Bagian_Remot_Wifi.h"
#include "Definition.h"
#include "PRayer.h"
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
static const char *kJumatNs = "jws_jumat";
static const char *const kJumatPasaranKeys[5] = {
    "jumat_legi", "jumat_pahing", "jumat_pon", "jumat_wage", "jumat_kliwon"};
static char gJumatPasaran[5][140] = {{0}};
static bool gLittleFsMounted = false;
static uint8_t gActivePcbType = DEFAULT_PCB;

const char *getJumatPasaranText(uint8_t pasaranIdx) {
  return (pasaranIdx < 5) ? gJumatPasaran[pasaranIdx] : "";
}

static void sinkronJumatNvs(bool simpan) {
  Preferences prefs;
  if (!prefs.begin(kJumatNs, !simpan)) return;
  for (uint8_t i = 0; i < 5; i++) {
    if (simpan) {
      prefs.putString(kJumatPasaranKeys[i], gJumatPasaran[i]);
    } else {
      String val = prefs.getString(kJumatPasaranKeys[i], "");
      snprintf(gJumatPasaran[i], sizeof(gJumatPasaran[i]), "%s", val.c_str());
    }
  }
  prefs.end();
}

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

struct PinMapEntry {
  const char *key;
  int pin_config_t::*ptr;
};

static const PinMapEntry kPinMap[23] = {
    {"r1", &pin_config_t::R1_PIN},         {"g1", &pin_config_t::G1_PIN},
    {"b1", &pin_config_t::B1_PIN},         {"r2", &pin_config_t::R2_PIN},
    {"g2", &pin_config_t::G2_PIN},         {"b2", &pin_config_t::B2_PIN},
    {"a", &pin_config_t::A_PIN},           {"b", &pin_config_t::B_PIN},
    {"c", &pin_config_t::C_PIN},           {"d", &pin_config_t::D_PIN},
    {"e", &pin_config_t::E_PIN},           {"lat", &pin_config_t::LAT},
    {"oe", &pin_config_t::OE},             {"clk", &pin_config_t::CLK},
    {"buzz", &pin_config_t::BUZZ},         {"buzz_on", &pin_config_t::BUZZ_ON},
    {"buzz_off", &pin_config_t::BUZZ_OFF}, {"sda", &pin_config_t::SDA},
    {"scl", &pin_config_t::SCL},           {"rxd2", &pin_config_t::RXD2},
    {"txd2", &pin_config_t::TXD2},         {"relay", &pin_config_t::RELAY},
    {"switch_pin", &pin_config_t::SWITCH_PIN},
};

static bool parsePinsJson(
    JsonObjectConst obj, const pin_config_t &base, pin_config_t &out, String &errOut) {
  out = base;
  for (const auto &it : kPinMap) {
    if (obj.containsKey(it.key)) out.*(it.ptr) = obj[it.key].as<int>();
  }
  if (out.SWITCH_PIN == -1) out.SWITCH_PIN = MODE_SWITCH_PIN;
  return validasiPinoutJws(out, true, errOut);
}

static void pinsKeJson(const pin_config_t &p, JsonObject obj) {
  for (const auto &it : kPinMap) {
    obj[it.key] = p.*(it.ptr);
  }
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

struct PrayerAudioCol {
  char pfx;
  uint8_t PrayerAudio::*trk;
  uint8_t PrayerAudio::*en;
};

static const PrayerAudioCol kPrayerAudioCols[4] = {
    {'q', &PrayerAudio::q_trk, &PrayerAudio::q_en},
    {'t', &PrayerAudio::t_trk, &PrayerAudio::t_en},
    {'a', &PrayerAudio::a_trk, &PrayerAudio::a_en},
    {'i', &PrayerAudio::i_trk, &PrayerAudio::i_en},
};

struct AudioScalarField {
  const char *key;
  uint8_t AudioConfig::*ptr;
};

static const AudioScalarField kAudioScalars[9] = {
    {"al_h", &AudioConfig::al_h},     {"al_m", &AudioConfig::al_m},
    {"al_trk", &AudioConfig::al_trk}, {"al_en", &AudioConfig::al_en},
    {"sc_h", &AudioConfig::sc_h},     {"sc_m", &AudioConfig::sc_m},
    {"sc_trk", &AudioConfig::sc_trk}, {"sc_en", &AudioConfig::sc_en},
    {"audio_vol", &AudioConfig::vol},
};

struct ExtAudioField {
  const char *key;
  uint8_t AudioExtConfig::*ptr;
  uint8_t minVal;
  uint8_t maxVal;
};

static const ExtAudioField kExtAudioFields[20] = {
    {"imsak_off", &AudioExtConfig::imsak_off, 5, 30},
    {"imsak_en", &AudioExtConfig::imsak_en, 0, 1},
    {"imsak_trk", &AudioExtConfig::imsak_trk, 1, 99},
    {"imsak_lead", &AudioExtConfig::imsak_lead, 0, 60},
    {"imsak_beep", &AudioExtConfig::imsak_beep, 0, 1},
    {"jf_mode", &AudioExtConfig::jf_mode, 0, 2},
    {"jf_trk", &AudioExtConfig::jf_trk, 1, 99},
    {"jf_trk_end", &AudioExtConfig::jf_trk_end, 0, 99},
    {"jf_lead", &AudioExtConfig::jf_lead, 1, 120},
    {"jf_fix_h", &AudioExtConfig::jf_fix_h, 0, 23},
    {"jf_fix_m", &AudioExtConfig::jf_fix_m, 0, 59},
    {"jf_stop_h", &AudioExtConfig::jf_stop_h, 0, 23},
    {"jf_stop_m", &AudioExtConfig::jf_stop_m, 0, 59},
    {"jf_fix_adhan", &AudioExtConfig::jf_fix_adhan, 0, 1},
    {"jf_loop", &AudioExtConfig::jf_loop, 0, 1},
    {"relay_warmup_ds", &AudioExtConfig::warmup_ds, 0, 50},
    {"dnd_night", &AudioExtConfig::dnd_night, 0, 1},
    {"a_beep", &AudioExtConfig::a_beep, 0, 1},
    {"i_beep", &AudioExtConfig::i_beep, 0, 1},
    {"sunnah_beep", &AudioExtConfig::sunnah_beep, 0, 3},
};

void setDefaultAudioExt() {
  memset(&PrmAudioExt, 0, sizeof(PrmAudioExt));
  PrmAudioExt.ver = 1;
  PrmAudioExt.imsak_off = 10;
  PrmAudioExt.imsak_trk = 5;
  PrmAudioExt.imsak_beep = 1;
  PrmAudioExt.jf_mode = 1;
  PrmAudioExt.jf_trk = 1;
  PrmAudioExt.jf_lead = 60;
  PrmAudioExt.jf_fix_h = 11;
  PrmAudioExt.jf_fix_m = 50;
  PrmAudioExt.jf_stop_h = 11;
  PrmAudioExt.jf_stop_m = 50;
  PrmAudioExt.jf_fix_adhan = 1;
  PrmAudioExt.jf_loop = 1;
  PrmAudioExt.warmup_ds = 15;
  PrmAudioExt.a_beep = 1;
  PrmAudioExt.i_beep = 1;
}

void saveAudioExtToEeprom(bool commitNow) {
  PrmAudioExt.ver = 1;
  EEPROM.write(981, 0xA7);
  EEPROM.put(982, PrmAudioExt);
  if (commitNow) EEPROM.commit();
}

void loadAudioExtFromEeprom() {
  if (EEPROM.read(981) != 0xA7) {
    setDefaultAudioExt();
    saveAudioExtToEeprom(true);
    return;
  }
  EEPROM.get(982, PrmAudioExt);
  if (PrmAudioExt.ver != 1 || PrmAudioExt.imsak_off < 5 || PrmAudioExt.imsak_off > 30 ||
      PrmAudioExt.jf_mode > 2 || PrmAudioExt.jf_lead == 0 || PrmAudioExt.jf_lead > 120) {
    setDefaultAudioExt();
    saveAudioExtToEeprom(true);
  }
}

static const char *const kTemaWarnaKeys[JUMLAH_WARNA_TEMA] = {
    "jam", "lbl", "jdw", "tgl", "srt", "tks", "b_kiri", "b_knan", "b_frm", "b_ikn"};

void saveTemaWarnaToEeprom(bool commitNow) {
  gTemaWarna.magic = 0xB7;
  EEPROM.put(1700, gTemaWarna);
  if (commitNow) EEPROM.commit();
}

void loadTemaWarnaFromEeprom() {
  TemaWarnaPanel baca;
  EEPROM.get(1700, baca);
  if (baca.magic != 0xB7) {
    setDefaultTemaWarna();
    saveTemaWarnaToEeprom(true);
    return;
  }
  for (uint8_t i = 0; i < JUMLAH_WARNA_TEMA; i++) {
    if (baca.el[i].mode > 2) baca.el[i].mode = 0;
    if (baca.el[i].delayMs < 10 || baca.el[i].delayMs > 10000) baca.el[i].delayMs = 40;
    baca.el[i].res = 0;
  }
  gTemaWarna = baca;
}

void populateTemaWarnaJson(JsonObject obj) {
  for (uint8_t i = 0; i < JUMLAH_WARNA_TEMA; i++) {
    JsonObject el = obj.createNestedObject(kTemaWarnaKeys[i]);
    el["m"] = gTemaWarna.el[i].mode;
    el["c"] = gTemaWarna.el[i].color;
    el["d"] = gTemaWarna.el[i].delayMs;
  }
}

void applyTemaWarnaJson(JsonObjectConst obj) {
  for (uint8_t i = 0; i < JUMLAH_WARNA_TEMA; i++) {
    JsonObjectConst el = obj[kTemaWarnaKeys[i]];
    if (el.isNull()) continue;
    const int m = el["m"] | -1;
    if (m >= 0 && m <= 2) gTemaWarna.el[i].mode = (uint8_t)m;
    const long c = el["c"] | -1L;
    if (c >= 0L) gTemaWarna.el[i].color = (uint16_t)c;
    const int d = el["d"] | -1;
    if (d >= 0) gTemaWarna.el[i].delayMs = (uint16_t)constrain(d, 10, 10000);
    gTemaWarna.el[i].res = 0;
  }
  gTemaWarna.magic = 0xB7;
}

void populateAudioJson(JsonObject obj) {
  char k[12];
  for (int i = 0; i < 5; i++) {
    for (const auto &c : kPrayerAudioCols) {
      snprintf(k, sizeof(k), "%c%d_trk", c.pfx, i);
      obj[k] = PrmAudio.prayers[i].*(c.trk);
      snprintf(k, sizeof(k), "%c%d_en", c.pfx, i);
      obj[k] = PrmAudio.prayers[i].*(c.en);
    }
    snprintf(k, sizeof(k), "q%d_lead", i);
    obj[k] = PrmAudioExt.q_lead[i];
    snprintf(k, sizeof(k), "t%d_lead", i);
    obj[k] = PrmAudioExt.t_lead[i];
  }
  for (const auto &f : kAudioScalars) {
    obj[f.key] = PrmAudio.*(f.ptr);
  }
  for (const auto &ef : kExtAudioFields) {
    obj[ef.key] = PrmAudioExt.*(ef.ptr);
  }
}

void applyAudioJson(JsonObjectConst obj) {
  char k[12];
  for (int i = 0; i < 5; i++) {
    for (const auto &c : kPrayerAudioCols) {
      snprintf(k, sizeof(k), "%c%d_trk", c.pfx, i);
      if (obj.containsKey(k)) PrmAudio.prayers[i].*(c.trk) = obj[k];
      snprintf(k, sizeof(k), "%c%d_en", c.pfx, i);
      if (obj.containsKey(k)) PrmAudio.prayers[i].*(c.en) = (uint8_t)obj[k];
    }
    snprintf(k, sizeof(k), "q%d_lead", i);
    if (obj.containsKey(k)) PrmAudioExt.q_lead[i] = (uint8_t)constrain(obj[k].as<int>(), 0, 60);
    snprintf(k, sizeof(k), "t%d_lead", i);
    if (obj.containsKey(k)) PrmAudioExt.t_lead[i] = (uint8_t)constrain(obj[k].as<int>(), 0, 30);
  }
  for (const auto &f : kAudioScalars) {
    if (obj.containsKey(f.key)) PrmAudio.*(f.ptr) = obj[f.key];
  }
  for (const auto &ef : kExtAudioFields) {
    if (obj.containsKey(ef.key)) {
      PrmAudioExt.*(ef.ptr) = (uint8_t)constrain(obj[ef.key].as<int>(), (int)ef.minVal, (int)ef.maxVal);
    }
  }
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
      // Pakai kembali instantiansi DynamicJsonDocument yang sudah ada demi hemat Flash
      DynamicJsonDocument doc(6144);
      if (deserializeJson(doc, f) == DeserializationError::Ok) {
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

static void trimTrailingSlashes(String &s) {
  s.trim();
  while (s.endsWith("/")) s.remove(s.length() - 1);
}

void loadCloudConfig(String &cloudUrlOut, bool &autoOtaOut) {
  Preferences prefs;
  if (prefs.begin(kCloudNs, true)) {
    bool hasUrl = prefs.isKey("cloud_url");
    String url = prefs.getString("cloud_url", "");
    bool autoOta = prefs.getBool("auto_ota", false);
    prefs.end();
    if (hasUrl) {
      trimTrailingSlashes(url);
      cloudUrlOut = url.length() > 0 ? url : DEFAULT_CLOUD_URL;
      autoOtaOut = autoOta;
      return;
    }
  }

  String legacy = bacaEEPROMString(1350, 127);
  trimTrailingSlashes(legacy);
  cloudUrlOut = legacy.length() > 0 ? legacy : DEFAULT_CLOUD_URL;
  autoOtaOut = (EEPROMReadint(1512) == 1);
}

bool saveCloudConfig(const String &cloudUrl, bool autoOta, bool hasUrl, bool hasAutoOta) {
  String curUrl;
  bool curAuto = false;
  loadCloudConfig(curUrl, curAuto);

  String nextUrl = hasUrl ? cloudUrl : curUrl;
  trimTrailingSlashes(nextUrl);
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

struct FloatEepromField {
  const char *key;
  float *dst;
  uint16_t eepromAddr;
  float minVal;
  float maxVal;
  float defVal;
};

static const FloatEepromField kFloatFields[4] = {
    {"latitude", &Prm.latitude, 1, -90.0f, 90.0f, -7.9419f},
    {"longitude", &Prm.longitude, 5, -180.0f, 180.0f, 112.6227f},
    {"altitude", &Prm.altitude, 9, 0.0f, 9000.0f, 510.0f},
    {"zonawaktu", &Prm.zonawaktu, 13, -12.0f, 14.0f, 7.0f},
};

struct UintEepromField {
  const char *key;
  uint8_t *dst;
  uint16_t addr;
};

static const UintEepromField kUintFields[15] = {
    {"kecerahan", &Prm.kecerahan, 17}, {"ch", &Prm.ch, 19},
    {"buzzer", &Prm.buzzer, 20},       {"SO", &Prm.SO, 23},
    {"JM", &Prm.JM, 24},               {"iqom1", &Iqomah[1], 26},
    {"iqom4", &Iqomah[4], 27},         {"iqom5", &Iqomah[5], 28},
    {"iqom6", &Iqomah[6], 29},         {"iqom7", &Iqomah[7], 30},
    {"k1", &Prm.k1, 31},               {"k4", &Prm.k4, 32},
    {"k5", &Prm.k5, 33},               {"k6", &Prm.k6, 34},
    {"k7", &Prm.k7, 35},
};

struct MsgSlotDefCfg {
  const char *key;
  const char *pfx;
  uint16_t txtAddr;
  uint8_t maxLen;
  uint16_t styAddr;
};

static const MsgSlotDefCfg kMsgSlotCfg[7] = {
    {"n_masjid", "pesan", 550, 70, 620},
    {"info1", "i1", 100, 140, 240},
    {"info2", "i2", 250, 140, 390},
    {"info3", "i3", 400, 140, 540},
    {"teks_sholat", "shl", 630, 70, 700},
    {"teks_jumat", "jum", 710, 70, 780},
    {"teks_kas", "kas", 1520, 140, 1660},
};

struct PanelUintField {
  const char *key;
  uint8_t *dst;
  int minVal;
  int maxVal;
};

static const PanelUintField kPanelFields[5] = {
    {"panel_width", &cfg_panel_width, 8, 255},
    {"panel_height", &cfg_panel_height, 8, 255},
    {"panel_count", &cfg_panel_count, 1, 16},
    {"panel_scan", &cfg_panel_scan, 0, 3},
    {"panel_driver", &cfg_panel_driver, 0, 9},
};

void populateJwsConfigJson(DynamicJsonDocument &doc, bool includeNetwork) {
  for (const auto &f : kFloatFields) {
    doc[f.key] = isfinite(*(f.dst)) ? *(f.dst) : f.defVal;
  }
  doc["ihyati"] = (Prm.ihyati <= 15) ? Prm.ihyati : 2;
  doc["display_mode"] = getDisplayMode();
  doc["auto_mode_sec"] = getAutoModeCycleSeconds();
  bool nEn = false;
  uint8_t nSh = 22, nSm = 0, nEh = 4, nEm = 0;
  getNightModeSchedule(nEn, nSh, nSm, nEh, nEm);
  doc["night_en"] = nEn ? 1 : 0;
  doc["night_sh"] = nSh;
  doc["night_sm"] = nSm;
  doc["night_eh"] = nEh;
  doc["night_em"] = nEm;
  for (const auto &f : kUintFields) {
    doc[f.key] = *(f.dst);
  }

  char k[14];
  for (const auto &slot : kMsgSlotCfg) {
    doc[slot.key] = bacaEEPROMString(slot.txtAddr, slot.maxLen - 1);
    MessageStyle s;
    EEPROM.get(slot.styAddr, s);
    if (s.color == 0xFFFF && s.font == 0xFF) {
      s.color = 0xF800;
      s.font = 1;
      s.effect = 0;
      s.speed = 50;
      s.size = 1;
      s.flags = 0;
    }
    snprintf(k, sizeof(k), "%s_clr", slot.pfx); doc[k] = s.color;
    snprintf(k, sizeof(k), "%s_fnt", slot.pfx); doc[k] = s.font;
    snprintf(k, sizeof(k), "%s_eff", slot.pfx); doc[k] = s.effect;
    snprintf(k, sizeof(k), "%s_spd", slot.pfx); doc[k] = s.speed;
    snprintf(k, sizeof(k), "%s_sz", slot.pfx);  doc[k] = s.size;
    snprintf(k, sizeof(k), "%s_flg", slot.pfx); doc[k] = s.flags;
  }
  for (uint8_t i = 0; i < 5; i++) {
    doc[kJumatPasaranKeys[i]] = (const char *)gJumatPasaran[i];
  }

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
  for (const auto &p : kPanelFields) {
    doc[p.key] = *(p.dst);
  }
  pinsKeJson(ACTIVE_PIN, doc.createNestedObject("pins"));
  populateAudioJson(doc.createNestedObject("audio"));
  populateTemaWarnaJson(doc.createNestedObject("tema_warna"));
}

bool saveJwsConfigToLittleFs() {
  if (!beginStorage()) return false;
  DynamicJsonDocument doc(6144);
  populateJwsConfigJson(doc, false);

  File f = LittleFS.open(JWS_CONFIG_TMP_PATH, FILE_WRITE);
  if (!f) return false;
  // Serialisasi lewat String tunggal agar template Writer<fs::File> tidak terduplikasi di Flash
  String out;
  out.reserve(3500);
  serializeJson(doc, out);
  size_t written = (out.length() > 0) ? f.print(out) : 0;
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

  for (const auto &f : kFloatFields) {
    if (doc.containsKey(f.key) && !doc[f.key].isNull()) {
      float v = doc[f.key].as<float>();
      if (isfinite(v) && v >= f.minVal && v <= f.maxVal) {
        *(f.dst) = v;
        EEPROMWritefloat(f.eepromAddr, v);
      }
    }
  }
  if (doc.containsKey("ihyati") && !doc["ihyati"].isNull()) {
    Prm.ihyati = (uint8_t)constrain(doc["ihyati"].as<int>(), 0, 15);
    EEPROM.put(18, Prm.ihyati);
  }
  if (doc.containsKey("display_mode")) {
    uint8_t mode = (uint8_t)constrain(doc["display_mode"].as<int>(), 0, 9);
    EEPROM.put(966, mode);
    setDisplayMode(mode);
  }
  if (doc.containsKey("auto_mode_sec") && !doc["auto_mode_sec"].isNull()) {
    uint32_t autoSec = (uint32_t)constrain(doc["auto_mode_sec"].as<long>(), 3L, 86400L);
    EEPROM.put(976, autoSec);
    EEPROM.write(980, 0xA6);
    setAutoModeCycleSeconds(autoSec);
  }
  if (doc.containsKey("night_en") || doc.containsKey("night_sh") ||
      doc.containsKey("night_sm") || doc.containsKey("night_eh") ||
      doc.containsKey("night_em")) {
    bool nEn = false;
    uint8_t nSh = 22, nSm = 0, nEh = 4, nEm = 0;
    getNightModeSchedule(nEn, nSh, nSm, nEh, nEm);
    if (doc.containsKey("night_en")) {
      nEn = (doc["night_en"].as<int>() == 1) ||
            (doc["night_en"].is<bool>() && doc["night_en"].as<bool>());
    }
    if (doc.containsKey("night_sh")) nSh = (uint8_t)constrain(doc["night_sh"].as<int>(), 0, 23);
    if (doc.containsKey("night_sm")) nSm = (uint8_t)constrain(doc["night_sm"].as<int>(), 0, 59);
    if (doc.containsKey("night_eh")) nEh = (uint8_t)constrain(doc["night_eh"].as<int>(), 0, 23);
    if (doc.containsKey("night_em")) nEm = (uint8_t)constrain(doc["night_em"].as<int>(), 0, 59);
    setNightModeSchedule(nEn, nSh, nSm, nEh, nEm);
    EEPROM.write(970, nEn ? 1 : 0);
    EEPROM.write(971, nSh);
    EEPROM.write(972, nSm);
    EEPROM.write(973, nEh);
    EEPROM.write(974, nEm);
    EEPROM.write(975, 0xA5);
  }
  for (const auto &f : kUintFields) {
    if (doc.containsKey(f.key) && !doc[f.key].isNull()) {
      *(f.dst) = doc[f.key].as<uint8_t>();
      EEPROM.put(f.addr, *(f.dst));
    }
  }

  auto writeMsgStyle = [&doc](int addr, const char *prefix) {
    char k[14];
    snprintf(k, sizeof(k), "%s_clr", prefix);
    if (!doc.containsKey(k)) return;
    MessageStyle s;
    s.color = doc[k].as<uint16_t>();
    snprintf(k, sizeof(k), "%s_fnt", prefix); s.font = doc[k] | 1;
    snprintf(k, sizeof(k), "%s_eff", prefix); s.effect = doc[k] | 0;
    snprintf(k, sizeof(k), "%s_spd", prefix); s.speed = doc[k] | 50;
    snprintf(k, sizeof(k), "%s_sz", prefix);  s.size = doc[k] | 1;
    snprintf(k, sizeof(k), "%s_flg", prefix); s.flags = doc[k] | 0;
    memset(s.res, 0, sizeof(s.res));
    EEPROM.put(addr, s);
  };

  bool masjidBerubah = false;
  String masjidBaru;
  for (const auto &slot : kMsgSlotCfg) {
    if (!doc.containsKey(slot.key)) continue;
    String val = doc[slot.key].as<String>();
    if (slot.txtAddr == 550) {
      val.trim();
      masjidBaru = val;
      masjidBerubah = true;
    }
    writeEepromFixedString(slot.txtAddr, slot.maxLen, val);
    writeMsgStyle(slot.styAddr, slot.pfx);
  }
  bool jumatPasaranBerubah = false;
  for (uint8_t i = 0; i < 5; i++) {
    if (!doc.containsKey(kJumatPasaranKeys[i])) continue;
    String val = doc[kJumatPasaranKeys[i]].as<String>();
    val.trim();
    snprintf(gJumatPasaran[i], sizeof(gJumatPasaran[i]), "%s", val.c_str());
    jumatPasaranBerubah = true;
  }
  if (jumatPasaranBerubah && persist) {
    sinkronJumatNvs(true);
  }

  if (doc["audio"].is<JsonObjectConst>()) {
    applyAudioJson(doc["audio"].as<JsonObjectConst>());
    EEPROM.put(1100, PrmAudio);
    saveAudioExtToEeprom(false);
    sholatCal();
  }
  if (doc["tema_warna"].is<JsonObjectConst>()) {
    applyTemaWarnaJson(doc["tema_warna"].as<JsonObjectConst>());
    saveTemaWarnaToEeprom(false);
  }

  bool apSsidDiubahEksplisit = false;
  if (allowSystemFields) {
    for (const auto &p : kPanelFields) {
      if (doc.containsKey(p.key)) {
        *(p.dst) = (uint8_t)constrain(doc[p.key].as<int>(), p.minVal, p.maxVal);
        hwChanged = true;
        outShouldRestart = true;
      }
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
  writeEepromFixedString(1520, 140, "Saldo : Rp 0 | Masuk : Rp 0");
  memset(gJumatPasaran, 0, sizeof(gJumatPasaran));
  sinkronJumatNvs(true);
  EEPROM.put(966, (uint8_t)0);
  setDisplayMode(0);
  setAutoModeCycleSeconds(15);
  EEPROM.put(976, (uint32_t)15);
  EEPROM.write(980, 0xA6);
  setNightModeSchedule(false, 22, 0, 4, 0);
  EEPROM.write(970, 0);
  EEPROM.write(971, 22);
  EEPROM.write(972, 0);
  EEPROM.write(973, 4);
  EEPROM.write(974, 0);
  EEPROM.write(975, 0xA5);
  setDefaultAudioExt();
  saveAudioExtToEeprom(false);
  setDefaultTemaWarna();
  saveTemaWarnaToEeprom(false);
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
  sinkronJumatNvs(false);
  if (!gLittleFsMounted || !LittleFS.exists(JWS_CONFIG_PATH)) {
    SavePrm();
    if (bacaEEPROMString(550, 69).length() == 0) {
      loadDefaultConfig();
      return true;
    }
    if (EEPROM.read(975) == 0xA5) {
      setNightModeSchedule(
          EEPROM.read(970) == 1, EEPROM.read(971), EEPROM.read(972),
          EEPROM.read(973), EEPROM.read(974));
    }
    if (EEPROM.read(980) == 0xA6) {
      uint32_t autoSec = 15;
      EEPROM.get(976, autoSec);
      setAutoModeCycleSeconds(autoSec);
    }
    loadAudioExtFromEeprom();
    loadTemaWarnaFromEeprom();
    return saveJwsConfigToLittleFs();
  }

  File f = LittleFS.open(JWS_CONFIG_PATH, FILE_READ);
  if (!f) {
    loadDefaultConfig();
    return false;
  }

  DynamicJsonDocument doc(6144);
  String raw = f.readString();
  f.close();
  DeserializationError err = deserializeJson(doc, raw);
  if (err) {
    Serial.printf("LittleFS JSON parse failed: %s\n", err.c_str());
    loadDefaultConfig();
    return false;
  }

  loadTemaWarnaFromEeprom();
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
  // Isi teks bawaan laporan kas bila slot EEPROM 1520 masih kosong
  String curKas = bacaEEPROMString(1520, 139);
  curKas.trim();
  if (curKas.length() == 0) {
    writeEepromFixedString(1520, 140, "Saldo : Rp 0 | Masuk : Rp 0");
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
      (fabsf(jLat) < 0.0001f && fabsf(jLon) < 0.0001f) ||
      !doc.containsKey("tema_warna")) {
    perluSimpanLittleFs = true;
  }
  if (perluSimpanLittleFs) {
    EEPROM.commit();
    segarkanCacheTampilan();
    saveJwsConfigToLittleFs();
  }
  return true;
}
