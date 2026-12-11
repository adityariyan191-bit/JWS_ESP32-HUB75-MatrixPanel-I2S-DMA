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
extern uint8_t cfg_panel_cols;
extern uint8_t cfg_panel_rows;
extern uint8_t cfg_panel_scan;
extern uint8_t cfg_panel_driver;
extern uint8_t cfg_panel_chain;

static const char *kWifiNs = "wifi_creds";
static const char *kSysNs = "sys_state";
static const char *kCloudNs = "cloud_cfg";
static const char *kHwNs = "hw_cfg";
static const char *kJumatNs = "jws_jumat";
static const char *kAlarmNs = "jws_alarms";
CustomAlarmItem gCustomAlarms[MAX_CUSTOM_ALARMS];
uint8_t gCustomAlarmCount = 0;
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
    if (!wajibAktif) return true;
    errOut = String("Pin ") + nama + " wajib diisi";
    return false;
  }
  const char *fmt = nullptr;
  if (pin >= 6 && pin <= 11) fmt = "Pin %s (GPIO %d) terpakai Flash SPI";
  else if (!gpioAdaDiEsp32(pin)) fmt = "GPIO %s:%d tidak valid";
  else if (!hanyaInput && pin >= 34 && pin <= 39) fmt = "GPIO %s:%d khusus input";
  if (!fmt) return true;
  char buf[64];
  snprintf(buf, sizeof(buf), fmt, nama, pin);
  errOut = buf;
  return false;
}

uint8_t getActivePcbType() {
  return gActivePcbType;
}

bool validasiPinoutJws(const pin_config_t &p, bool ketatBentrok, String &alasanOut) {
  struct ItemPin {
    const char *nama;
    int pin_config_t::*ptr;
    uint8_t flags; // bit0=wajib, bit1=inputOnlyBoleh
  };
  static const ItemPin daftar[21] = {
      {"R1", &pin_config_t::R1_PIN, 1},      {"G1", &pin_config_t::G1_PIN, 1},
      {"B1", &pin_config_t::B1_PIN, 1},      {"R2", &pin_config_t::R2_PIN, 1},
      {"G2", &pin_config_t::G2_PIN, 1},      {"B2", &pin_config_t::B2_PIN, 1},
      {"A", &pin_config_t::A_PIN, 1},        {"B", &pin_config_t::B_PIN, 1},
      {"C", &pin_config_t::C_PIN, 1},        {"D", &pin_config_t::D_PIN, 0},
      {"E", &pin_config_t::E_PIN, 0},        {"LAT", &pin_config_t::LAT, 1},
      {"OE", &pin_config_t::OE, 1},          {"CLK", &pin_config_t::CLK, 1},
      {"BUZZ", &pin_config_t::BUZZ, 0},      {"SDA", &pin_config_t::SDA, 0},
      {"SCL", &pin_config_t::SCL, 0},        {"RXD2", &pin_config_t::RXD2, 2},
      {"TXD2", &pin_config_t::TXD2, 0},      {"RELAY", &pin_config_t::RELAY, 0},
      {"SWITCH", &pin_config_t::SWITCH_PIN, 2},
  };
  uint64_t terpakaiMask = 0;
  for (const auto &it : daftar) {
    const int pinVal = p.*(it.ptr);
    if (!cekSatuPin(it.nama, pinVal, (it.flags & 1) != 0, (it.flags & 2) != 0, alasanOut)) {
      return false;
    }
    if (ketatBentrok && pinVal >= 0) {
      uint64_t bit = 1ULL << (uint8_t)pinVal;
      if (terpakaiMask & bit) {
        char ebuf[48];
        snprintf(ebuf, sizeof(ebuf), "Bentrok GPIO %d di %s", pinVal, it.nama);
        alasanOut = ebuf;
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
    JsonVariantConst pv = obj[it.key];
    if (!pv.isNull()) out.*(it.ptr) = pv.as<int>();
  }
  if (out.SWITCH_PIN == -1) out.SWITCH_PIN = MODE_SWITCH_PIN;
  return validasiPinoutJws(out, true, errOut);
}

static void pinsKeJson(const pin_config_t &p, JsonObject obj) {
  for (const auto &it : kPinMap) {
    obj[it.key] = p.*(it.ptr);
  }
}

struct PanelUintField {
  const char *key;
  const char *nvsKey;
  uint16_t eeAddr;
  uint8_t *dst;
  uint8_t minVal;
  uint8_t maxVal;
};

static const PanelUintField kPanelFields[8] = {
    {"panel_width", "pw", 960, &cfg_panel_width, 16, 128},
    {"panel_height", "ph", 961, &cfg_panel_height, 8, 128},
    {"panel_count", "pc", 962, &cfg_panel_count, 1, 36},
    {"panel_cols", "pcols", 969, &cfg_panel_cols, 1, 6},
    {"panel_rows", "prows", 967, &cfg_panel_rows, 1, 6},
    {"panel_scan", "ps", 963, &cfg_panel_scan, 0, 4},
    {"panel_driver", "pd", 964, &cfg_panel_driver, 0, 9},
    {"panel_chain", "pchain", 968, &cfg_panel_chain, 0, 8},
};

static void normalkanDimensiPanel(bool punyaCols, bool punyaCount) {
  if (cfg_panel_width < 16 || cfg_panel_width > 128) cfg_panel_width = PANEL_WIDTH;
  if (cfg_panel_height < 8 || cfg_panel_height > 128) cfg_panel_height = PANEL_HEIGHT;
  if (cfg_panel_scan > 4) cfg_panel_scan = 0;
  if (cfg_panel_driver > 9) cfg_panel_driver = 0;
  if (cfg_panel_chain > 8) cfg_panel_chain = 0;
  cfg_panel_rows = constrain(cfg_panel_rows, (uint8_t)1, (uint8_t)6);
  if (!punyaCols && punyaCount) {
    cfg_panel_cols = constrain(
        (uint8_t)(cfg_panel_count / max((uint8_t)1, cfg_panel_rows)), (uint8_t)1, (uint8_t)6);
  }
  cfg_panel_cols = constrain(cfg_panel_cols, (uint8_t)1, (uint8_t)6);
  cfg_panel_count = (uint8_t)(cfg_panel_cols * cfg_panel_rows);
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
    for (const auto &p : kPanelFields) prefs.putUChar(p.nvsKey, *(p.dst));
    if (pcb == 5) {
      prefs.putBytes("pins", &pins, sizeof(pin_config_t));
    }
    prefs.end();
    ok = true;
  }

  EEPROM.put(950, pcb);
  if (setAsDefault) EEPROM.put(940, pcb);
  for (const auto &p : kPanelFields) EEPROM.put(p.eeAddr, *(p.dst));
  EEPROM.commit();
  return ok;
}

void loadHardwareConfig(uint8_t &pcbOut, pin_config_t &pinsOut) {
  Preferences prefs;
  if (prefs.begin(kHwNs, true)) {
    if (prefs.getBool("init", false)) {
      uint8_t pcb = prefs.getUChar("pcb", 1);
      uint8_t pcols = prefs.getUChar("pcols", 0);
      for (const auto &p : kPanelFields) {
        uint8_t v = prefs.getUChar(p.nvsKey, *(p.dst));
        if (v >= p.minVal && v <= p.maxVal) *(p.dst) = v;
      }
      normalkanDimensiPanel(pcols >= 1 && pcols <= 6, true);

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
      String raw = f.readString();
      f.close();
      DynamicJsonDocument doc(8192);
      if (jwsParseJson(doc, raw.c_str()) == DeserializationError::Ok) {
        bool punyaPinEksplisit = !doc["pins"].isNull();
        int jsonPcb = doc["pcb_config"].isNull() ? 0 : doc["pcb_config"].as<int>();
        // Preset 1..4 pasca hapus NVS/EEPROM wajib mengikuti DEFAULT_PCB firmware terbaru (kecuali pin kustom 5)
        bool adaSettingEksplisit =
            (jsonPcb == 5 && punyaPinEksplisit) || (legacyPcb >= 1 && legacyPcb <= 5);
        if (adaSettingEksplisit) {
          bool ignored = false;
          String err;
          applyJsonSettingsPatch(doc.as<JsonVariantConst>(), true, false, ignored, &err);
          pcbOut = gActivePcbType;
          pinsOut = ACTIVE_PIN;
          saveHardwareConfig(pcbOut, pinsOut, false);
          return;
        }
      }
    }
  }

  // Fallback legacy EEPROM 940..969 (lewati pembacaan dimensi bila EEPROM masih 0xFF kosong)
  uint8_t defPcb = EEPROMReadint(940);
  if (defPcb < 1 || defPcb > 4) defPcb = DEFAULT_PCB;
  uint8_t pcb = legacyPcb;
  if (pcb < 1 || pcb > 4) pcb = defPcb;

  const bool eePanelValid = (legacyPcb >= 1 && legacyPcb <= 5);
  uint8_t pcols = eePanelValid ? EEPROMReadint(969) : 0;
  if (eePanelValid) {
    for (const auto &p : kPanelFields) {
      uint8_t v = EEPROMReadint(p.eeAddr);
      if (v >= p.minVal && v <= p.maxVal) *(p.dst) = v;
    }
  }
  normalkanDimensiPanel(pcols >= 1 && pcols <= 6, eePanelValid);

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

static const AudioScalarField kAudioScalars[16] = {
    {"al_h", &AudioConfig::al_h},           {"al_m", &AudioConfig::al_m},
    {"al_trk", &AudioConfig::al_trk},       {"al_en", &AudioConfig::al_en},
    {"sc_h", &AudioConfig::sc_h},           {"sc_m", &AudioConfig::sc_m},
    {"sc_trk", &AudioConfig::sc_trk},       {"sc_en", &AudioConfig::sc_en},
    {"audio_vol", &AudioConfig::vol},       {"adzan_dur", &AudioConfig::adzan_dur},
    {"adzan_beep", &AudioConfig::adzan_beep}, {"audio_eq", &AudioConfig::eq},
    {"jf_vol", &AudioConfig::jf_vol},       {"sahur_vol", &AudioConfig::sahur_vol},
    {"imsak_vol", &AudioConfig::imsak_vol}, {"night_vol", &AudioConfig::night_vol},
};

struct ExtAudioField {
  const char *key;
  uint8_t AudioExtConfig::*ptr;
  uint8_t minVal;
  uint8_t maxVal;
};

static const ExtAudioField kExtAudioFields[27] = {
    {"imsak_off", &AudioExtConfig::imsak_off, 5, 30},
    {"imsak_en", &AudioExtConfig::imsak_en, 0, 1},
    {"imsak_trk", &AudioExtConfig::imsak_trk, 1, 255},
    {"imsak_lead", &AudioExtConfig::imsak_lead, 0, 60},
    {"imsak_beep", &AudioExtConfig::imsak_beep, 0, 1},
    {"jf_mode", &AudioExtConfig::jf_mode, 0, 2},
    {"jf_trk", &AudioExtConfig::jf_trk, 1, 255},
    {"jf_trk_end", &AudioExtConfig::jf_trk_end, 0, 255},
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
    {"sahur_en", &AudioExtConfig::sahur_en, 0, 1},
    {"sahur_trk", &AudioExtConfig::sahur_trk, 1, 255},
    {"imsak_disp_sec", &AudioExtConfig::imsak_disp_sec, 15, 240},
    {"sahur_flags", &AudioExtConfig::sahur_flags, 0, 7},
    {"imsak_pre_min", &AudioExtConfig::imsak_pre_min, 0, 15},
    {"imsak_pre_trk", &AudioExtConfig::imsak_pre_trk, 0, 255},
    {"audio_flags", &AudioExtConfig::audio_flags, 0, 7},
};

static void resetExtHanya();

static void normalisasiExtSahur() {
  if (PrmAudio.adzan_dur < 1 || PrmAudio.adzan_dur > 15) PrmAudio.adzan_dur = 3;
  if (PrmAudio.adzan_beep < 5 || PrmAudio.adzan_beep > 180) PrmAudio.adzan_beep = 20;
  if (PrmAudio.eq > 5) PrmAudio.eq = 0;
  uint8_t *const vols[14] = {
      &PrmAudio.jf_vol, &PrmAudio.sahur_vol, &PrmAudio.imsak_vol, &PrmAudio.night_vol,
      &PrmAudio.prayers[0].q_vol, &PrmAudio.prayers[0].a_vol,
      &PrmAudio.prayers[1].q_vol, &PrmAudio.prayers[1].a_vol,
      &PrmAudio.prayers[2].q_vol, &PrmAudio.prayers[2].a_vol,
      &PrmAudio.prayers[3].q_vol, &PrmAudio.prayers[3].a_vol,
      &PrmAudio.prayers[4].q_vol, &PrmAudio.prayers[4].a_vol,
  };
  for (uint8_t *vp : vols) {
    if (*vp > 30) *vp = 0;
  }
  if (PrmAudioExt.audio_flags > 7) PrmAudioExt.audio_flags = 0;
  if (PrmAudioExt.sahur_trk == 0) {
    PrmAudioExt.sahur_trk = (PrmAudioExt.imsak_trk > 0) ? PrmAudioExt.imsak_trk : 1;
    if (PrmAudioExt.imsak_lead > 0) PrmAudioExt.sahur_en = 1;
  }
  if (PrmAudioExt.imsak_disp_sec < 15 || PrmAudioExt.imsak_disp_sec > 240) {
    PrmAudioExt.imsak_disp_sec = 60;
  }
  if (PrmAudioExt.imsak_pre_min > 15) PrmAudioExt.imsak_pre_min = 0;
}

static void sanitasiAlarmItem(CustomAlarmItem &dst) {
  dst.name[sizeof(dst.name) - 1] = '\0';
  if (dst.h > 23) dst.h = 0;
  if (dst.m > 59) dst.m = 0;
  if (dst.trk == 0) dst.trk = 1;
  dst.en = (dst.en != 0) ? 1 : 0;
  dst.days &= 0x7F;
  if (dst.days == 0) dst.days = 0x7F;
  if (dst.dur_min > 180) dst.dur_min = 0;
  if (dst.vol > 30) dst.vol = 0;
}

static void isiAlarmBawaanDariLegacy() {
  memset(gCustomAlarms, 0, sizeof(gCustomAlarms));
  gCustomAlarmCount = 2;
  const uint8_t hh[2] = {PrmAudio.al_h, PrmAudio.sc_h};
  const uint8_t mm[2] = {PrmAudio.al_m, PrmAudio.sc_m};
  const uint8_t tt[2] = {PrmAudio.al_trk, PrmAudio.sc_trk};
  const uint8_t ee[2] = {PrmAudio.al_en, PrmAudio.sc_en};
  static const char *const kNm[2] = {"Alarm Harian", "Jadwal Audio"};
  for (uint8_t i = 0; i < 2; i++) {
    strcpy(gCustomAlarms[i].name, kNm[i]);
    gCustomAlarms[i].h = (hh[i] <= 23) ? hh[i] : (i == 0 ? 4 : 6);
    gCustomAlarms[i].m = mm[i];
    gCustomAlarms[i].trk = tt[i];
    gCustomAlarms[i].en = ee[i];
    gCustomAlarms[i].days = 0x7F;
    sanitasiAlarmItem(gCustomAlarms[i]);
  }
}

static void sinkronAlarmNvs(bool simpan) {
  Preferences prefs;
  if (!prefs.begin(kAlarmNs, !simpan)) {
    if (!simpan) isiAlarmBawaanDariLegacy();
    return;
  }
  if (simpan) {
    prefs.putUChar("cnt", gCustomAlarmCount);
    if (gCustomAlarmCount > 0) {
      prefs.putBytes("list", gCustomAlarms, (size_t)gCustomAlarmCount * sizeof(CustomAlarmItem));
    }
  } else {
    uint8_t cnt = prefs.getUChar("cnt", 0xFF);
    bool ok = false;
    if (cnt <= MAX_CUSTOM_ALARMS) {
      memset(gCustomAlarms, 0, sizeof(gCustomAlarms));
      const size_t need = (size_t)cnt * sizeof(CustomAlarmItem);
      const size_t legacyItem = sizeof(CustomAlarmItem) - 1;
      const size_t got = prefs.getBytesLength("list");
      if (cnt == 0 || got == need) {
        if (cnt > 0) prefs.getBytes("list", gCustomAlarms, need);
        ok = true;
      } else if (got == (size_t)cnt * legacyItem) {
        uint8_t legacyBuf[MAX_CUSTOM_ALARMS * (sizeof(CustomAlarmItem) - 1)];
        prefs.getBytes("list", legacyBuf, got);
        for (uint8_t i = 0; i < cnt; i++) {
          memcpy(&gCustomAlarms[i], legacyBuf + i * legacyItem, legacyItem);
        }
        ok = true;
      }
      if (ok) {
        gCustomAlarmCount = cnt;
        for (uint8_t i = 0; i < cnt; i++) sanitasiAlarmItem(gCustomAlarms[i]);
      }
    }
    if (!ok) isiAlarmBawaanDariLegacy();
  }
  prefs.end();
}

void saveCustomAlarms() { sinkronAlarmNvs(true); }
void loadCustomAlarms() { sinkronAlarmNvs(false); }

AudioFolderConfig PrmAudioFld;

static void initExtFields(bool preset) {
  memset(&PrmAudioExt, 0, sizeof(PrmAudioExt));
  PrmAudioExt.ver = 1;
  for (uint8_t i = 0; i < 5; i++) {
    PrmAudioExt.q_lead[i] = 15;
    PrmAudioExt.t_lead[i] = 5;
  }
  PrmAudioExt.imsak_off = 10;
  PrmAudioExt.imsak_trk = preset ? 4 : 5;
  PrmAudioExt.imsak_beep = 1;
  PrmAudioExt.sahur_trk = 1;
  PrmAudioExt.imsak_disp_sec = 60;
  PrmAudioExt.sahur_flags = 2;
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

void setDefaultAudioConfigFull(bool denganPresetFolder) {
  memset(&PrmAudio, 0, sizeof(PrmAudio));
  memset(&PrmAudioFld, 0, sizeof(PrmAudioFld));
  PrmAudioFld.magic = 0xA8;
  for (uint8_t i = 0; i < 5; i++) {
    PrmAudio.prayers[i].q_trk = 1;
    PrmAudio.prayers[i].t_trk = (i == 0) ? 2 : 1;
    PrmAudio.prayers[i].a_trk = (i == 0) ? 1 : 3;
    PrmAudio.prayers[i].a_en = 1;
    PrmAudio.prayers[i].i_trk = 4;
    PrmAudio.prayers[i].i_en = 1;
    if (denganPresetFolder) {
      PrmAudioFld.prayers_fld[i][0] = 1;
      PrmAudioFld.prayers_fld[i][1] = 9;
      PrmAudioFld.prayers_fld[i][2] = 10;
    }
  }
  PrmAudio.al_trk = 1;
  PrmAudio.sc_trk = 1;
  PrmAudio.vol = 20;
  PrmAudio.adzan_dur = 3;
  PrmAudio.adzan_beep = 20;
  initExtFields(denganPresetFolder);
  if (denganPresetFolder) {
    PrmAudioFld.jf_fld = 8;
    PrmAudioFld.sahur_fld = 11;
    PrmAudioFld.imsak_fld = 11;
    PrmAudioFld.imsak_pre_fld = 11;
    PrmAudioFld.alarm_fld[0] = 9;
    PrmAudioFld.alarm_fld[1] = 12;
  }
}

void saveAudioFoldersToEeprom(bool commitNow) {
  PrmAudioFld.magic = 0xA8;
  EEPROM.put(1030, PrmAudioFld);
  if (commitNow) EEPROM.commit();
}

void loadAudioFoldersFromEeprom() {
  if (EEPROM.read(1030) == 0xA8) {
    EEPROM.get(1030, PrmAudioFld);
    if (PrmAudioFld.magic == 0xA8) return;
  }
  memset(&PrmAudioFld, 0, sizeof(PrmAudioFld));
  saveAudioFoldersToEeprom(true);
}

void saveAudioExtToEeprom(bool commitNow) {
  PrmAudioExt.ver = 1;
  EEPROM.write(981, 0xA7);
  EEPROM.put(982, PrmAudioExt);
  if (commitNow) EEPROM.commit();
}

void loadAudioExtFromEeprom() {
  if (EEPROM.read(981) != 0xA7) {
    initExtFields(false);
    saveAudioExtToEeprom(true);
    return;
  }
  EEPROM.get(982, PrmAudioExt);
  if (PrmAudioExt.ver != 1 || PrmAudioExt.imsak_off < 5 || PrmAudioExt.imsak_off > 30 ||
      PrmAudioExt.jf_mode > 2 || PrmAudioExt.jf_lead == 0 || PrmAudioExt.jf_lead > 120) {
    initExtFields(false);
    saveAudioExtToEeprom(true);
    return;
  }
  normalisasiExtSahur();
}

__attribute__((noinline)) static int jInt(JsonVariantConst v, int defVal = 0) {
  return v.isNull() ? defVal : v.as<int>();
}

__attribute__((noinline)) static float jFloat(JsonVariantConst v, float defVal = NAN) {
  return v.isNull() ? defVal : v.as<float>();
}

static const char *const kStyleSuffix[5] = {"fnt", "eff", "spd", "sz", "flg"};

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
    const int m = jInt(el["m"], -1);
    if (m >= 0 && m <= 2) gTemaWarna.el[i].mode = (uint8_t)m;
    const int c = jInt(el["c"], -1);
    if (c >= 0) gTemaWarna.el[i].color = (uint16_t)c;
    const int d = jInt(el["d"], -1);
    if (d >= 0) gTemaWarna.el[i].delayMs = (uint16_t)constrain(d, 10, 10000);
    gTemaWarna.el[i].res = 0;
  }
  gTemaWarna.magic = 0xB7;
}

static uint8_t *prayerExtraSlot(int i, int col) {
  if (col == 0) return &PrmAudioExt.q_lead[i];
  if (col == 1) return &PrmAudioExt.t_lead[i];
  if (col == 2) return &PrmAudio.prayers[i].q_vol;
  return &PrmAudio.prayers[i].a_vol;
}

static const struct { const char *fmt; uint8_t hi; } kPrayerExtraMeta[4] = {
    {"q%d_lead", 60}, {"t%d_lead", 30}, {"q%d_vol", 30}, {"a%d_vol", 30}};

static const struct {
  const char *key;
  uint8_t AudioFolderConfig::*ptr;
} kFldExt[4] = {
    {"imsak_fld", &AudioFolderConfig::imsak_fld},
    {"sahur_fld", &AudioFolderConfig::sahur_fld},
    {"imsak_pre_fld", &AudioFolderConfig::imsak_pre_fld},
    {"jf_fld", &AudioFolderConfig::jf_fld},
};

__attribute__((noinline)) static uint8_t jClampU8(JsonVariantConst v, int lo, int hi) {
  return (uint8_t)constrain(jInt(v), lo, hi);
}

__attribute__((noinline)) static void fmtPrayerKey(char *k, char pfx, int i, const char *sfx) {
  snprintf(k, 12, "%c%d_%s", pfx, i, sfx);
}

void populateAudioJson(JsonObject obj) {
  char k[12];
  for (int i = 0; i < 5; i++) {
    for (int f = 0; f < 4; f++) {
      const auto &c = kPrayerAudioCols[f];
      fmtPrayerKey(k, c.pfx, i, "trk");
      obj[k] = PrmAudio.prayers[i].*(c.trk);
      fmtPrayerKey(k, c.pfx, i, "en");
      obj[k] = PrmAudio.prayers[i].*(c.en);
      fmtPrayerKey(k, c.pfx, i, "fld");
      obj[k] = PrmAudioFld.prayers_fld[i][f];
    }
    for (int col = 0; col < 4; col++) {
      snprintf(k, sizeof(k), kPrayerExtraMeta[col].fmt, i);
      obj[k] = *prayerExtraSlot(i, col);
    }
  }
  for (const auto &f : kAudioScalars) {
    obj[f.key] = PrmAudio.*(f.ptr);
  }
  for (const auto &ef : kExtAudioFields) {
    obj[ef.key] = PrmAudioExt.*(ef.ptr);
  }
  for (const auto &ff : kFldExt) {
    obj[ff.key] = PrmAudioFld.*(ff.ptr);
  }
  obj["al_cnt"] = gCustomAlarmCount;
  char ak[4] = {'a', 'l', '0', '\0'};
  char abuf[64];
  for (uint8_t i = 0; i < gCustomAlarmCount; i++) {
    const CustomAlarmItem &al = gCustomAlarms[i];
    ak[2] = (char)('0' + i);
    snprintf(abuf, sizeof(abuf), "%s|%u|%u|%u|%u|%u|%u|%u|%u",
             al.name, al.h, al.m, al.trk, al.en, al.days, al.dur_min, al.vol,
             PrmAudioFld.alarm_fld[i]);
    obj[ak] = abuf;
  }
}

void applyAudioJson(JsonObjectConst obj) {
  char k[12];
  for (int i = 0; i < 5; i++) {
    for (int f = 0; f < 4; f++) {
      const auto &c = kPrayerAudioCols[f];
      fmtPrayerKey(k, c.pfx, i, "trk");
      JsonVariantConst vt = obj[k];
      if (!vt.isNull()) PrmAudio.prayers[i].*(c.trk) = jClampU8(vt, 1, 255);
      fmtPrayerKey(k, c.pfx, i, "en");
      JsonVariantConst ve = obj[k];
      if (!ve.isNull()) PrmAudio.prayers[i].*(c.en) = (uint8_t)jInt(ve);
      fmtPrayerKey(k, c.pfx, i, "fld");
      JsonVariantConst vf = obj[k];
      if (!vf.isNull()) PrmAudioFld.prayers_fld[i][f] = jClampU8(vf, 0, 99);
    }
    for (int col = 0; col < 4; col++) {
      snprintf(k, sizeof(k), kPrayerExtraMeta[col].fmt, i);
      JsonVariantConst vx = obj[k];
      if (!vx.isNull()) {
        *prayerExtraSlot(i, col) = jClampU8(vx, 0, (int)kPrayerExtraMeta[col].hi);
      }
    }
  }
  for (const auto &f : kAudioScalars) {
    JsonVariantConst vs = obj[f.key];
    if (!vs.isNull()) PrmAudio.*(f.ptr) = (uint8_t)jInt(vs);
  }
  for (const auto &ef : kExtAudioFields) {
    JsonVariantConst vef = obj[ef.key];
    if (!vef.isNull()) {
      PrmAudioExt.*(ef.ptr) = jClampU8(vef, (int)ef.minVal, (int)ef.maxVal);
    }
  }
  for (const auto &ff : kFldExt) {
    JsonVariantConst vf = obj[ff.key];
    if (!vf.isNull()) PrmAudioFld.*(ff.ptr) = jClampU8(vf, 0, 99);
  }
  normalisasiExtSahur();

  JsonVariantConst vCnt = obj["al_cnt"];
  if (!vCnt.isNull()) {
    memset(gCustomAlarms, 0, sizeof(gCustomAlarms));
    memset(PrmAudioFld.alarm_fld, 0, sizeof(PrmAudioFld.alarm_fld));
    const uint8_t reqCnt = jClampU8(vCnt, 0, (int)MAX_CUSTOM_ALARMS);
    uint8_t idx = 0;
    char ak[4] = {'a', 'l', '0', '\0'};
    for (uint8_t i = 0; i < reqCnt; i++) {
      ak[2] = (char)('0' + i);
      const char *p = obj[ak] | "";
      if (!p[0]) continue;
      CustomAlarmItem &dst = gCustomAlarms[idx];
      const char *sep = strchr(p, '|');
      size_t nLen = sep ? (size_t)(sep - p) : strlen(p);
      if (nLen >= sizeof(dst.name)) nLen = sizeof(dst.name) - 1;
      memcpy(dst.name, p, nLen);
      dst.name[nLen] = '\0';
      int vals[8] = {4, 0, 1, 0, 127, 0, 0, 0};
      for (int vi = 0; vi < 8 && sep; vi++) {
        p = sep + 1;
        vals[vi] = atoi(p);
        sep = strchr(p, '|');
      }
      dst.h = (uint8_t)vals[0];
      dst.m = (uint8_t)vals[1];
      dst.trk = (uint8_t)vals[2];
      dst.en = (uint8_t)vals[3];
      dst.days = (uint8_t)vals[4];
      dst.dur_min = (uint8_t)vals[5];
      dst.vol = (uint8_t)vals[6];
      PrmAudioFld.alarm_fld[idx] = (uint8_t)constrain(vals[7], 0, 99);
      sanitasiAlarmItem(dst);
      idx++;
    }
    gCustomAlarmCount = idx;
    PrmAudio.al_en = (idx >= 1) ? gCustomAlarms[0].en : 0;
    if (idx >= 1) { PrmAudio.al_h = gCustomAlarms[0].h; PrmAudio.al_m = gCustomAlarms[0].m; PrmAudio.al_trk = gCustomAlarms[0].trk; }
    PrmAudio.sc_en = (idx >= 2) ? gCustomAlarms[1].en : 0;
    if (idx >= 2) { PrmAudio.sc_h = gCustomAlarms[1].h; PrmAudio.sc_m = gCustomAlarms[1].m; PrmAudio.sc_trk = gCustomAlarms[1].trk; }
  }
}

static void writeEepromFixedString(int addr, int maxLen, const char *val) {
  const int limit = min((int)(val ? strlen(val) : 0), maxLen - 1);
  for (int i = 0; i < maxLen; ++i) {
    EEPROM.write(addr + i, (i < limit) ? (uint8_t)val[i] : 0);
  }
}

bool beginStorage() {
  if (!gLittleFsMounted) {
    gLittleFsMounted = LittleFS.begin(true);
#if CORE_DEBUG_LEVEL > 0
    if (!gLittleFsMounted) {
      Serial.println("LittleFS Mount Failed");
    }
#endif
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
  return (s.length() > 0) ? s : String(DEFAULT_MASJID_NAME);
}

String bangunSsidDefaultJws(const String &namaMasjid, const String &deviceId) {
  char id[24];
  snprintf(id, sizeof(id), "%s", deviceId.c_str());
  size_t idLen = strlen(id);
  while (idLen > 0 && isspace((unsigned char)id[idLen - 1])) id[--idLen] = '\0';
  size_t idStart = 0;
  while (id[idStart] && isspace((unsigned char)id[idStart])) ++idStart;
  if (id[idStart] == '\0') {
    snprintf(id, sizeof(id), "JWS-000000-0000");
    idStart = 0;
  } else {
    for (size_t i = idStart; id[i]; ++i) id[i] = (char)toupper((unsigned char)id[i]);
  }
  const int maxPrefix = max(4, 31 - ((int)strlen(id + idStart) + 1));

  String prefix = bersihkanNamaSsid(namaMasjid);
  if (prefix.length() == 0) prefix = bersihkanNamaSsid(String(DEFAULT_MASJID_NAME));
  if ((int)prefix.length() > maxPrefix) {
    static const char *const kSrc[] = {
      "MASJID JAMI' ", "MASJID JAMI ", "MASJID AGUNG ", "MASJID RAYA ",
      "MASJID ", "MUSHOLLA ", "MUSHOLA ", "MUSALA ", "SURAU ", "LANGGAR "
    };
    static const char *const kRep[] = {
      "Msj ", "Msj ", "Msj ", "Msj ", "Msj ", "Msh ", "Msh ", "Msh ", "Sr ", "Lg "
    };
    const bool kap = (prefix.length() > 1 && isupper((unsigned char)prefix.charAt(1)));
    for (size_t i = 0; i < sizeof(kSrc) / sizeof(kSrc[0]); ++i) {
      const size_t n = strlen(kSrc[i]);
      if (strncasecmp(prefix.c_str(), kSrc[i], n) == 0) {
        String rep = kRep[i];
        if (kap) rep.toUpperCase();
        prefix = bersihkanNamaSsid(rep + prefix.substring(n));
        break;
      }
    }
  }
  if ((int)prefix.length() > maxPrefix) prefix = bersihkanNamaSsid(prefix.substring(0, maxPrefix));
  if (prefix.length() == 0) prefix = "JWS";

  char out[32];
  snprintf(out, sizeof(out), "%s_%s", prefix.c_str(), id + idStart);
  return String(out);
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
      auto normField = [&](String &val, bool &custom, bool hasFlag, uint8_t minLen,
                           const char *legacyDef, const String &newDef) {
        if (!hasFlag && val.length() >= minLen && val != legacyDef && val != newDef) {
          custom = true;
          perluSimpan = true;
        }
        if ((!custom && (val.length() < minLen || val == legacyDef)) || val.length() < minLen) {
          if (val.length() < minLen) custom = false;
          val = newDef;
          perluSimpan = true;
        }
      };
      normField(out.apSsid, out.apCustom, hasCustomFlag, 1, DEFAULT_AP_SSID, defaultDinamis);
      normField(out.apPassword, out.apPwCustom, hasPwCustomFlag, 8, DEFAULT_AP_PW, pwStandar);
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
    writeEepromFixedString(800, 32, ssid_str.c_str());
    writeEepromFixedString(850, 64, pw_str.c_str());
    EEPROM.write(920, in.hideSsid ? 1 : 0);
    writeEepromFixedString(1200, 32, in.staSsid.c_str());
    writeEepromFixedString(1240, 64, in.staPassword.c_str());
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

  writeEepromFixedString(1350, 128, nextUrl.c_str());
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
    const uint8_t sVals[5] = {s.font, s.effect, s.speed, s.size, s.flags};
    snprintf(k, sizeof(k), "%s_clr", slot.pfx);
    doc[k] = s.color;
    for (uint8_t si = 0; si < 5; si++) {
      snprintf(k, sizeof(k), "%s_%s", slot.pfx, kStyleSuffix[si]);
      doc[k] = sVals[si];
    }
  }
  for (uint8_t i = 0; i < 5; i++) {
    doc[kJumatPasaranKeys[i]] = (const char *)gJumatPasaran[i];
  }

  if (includeNetwork) {
    WifiCreds wc;
    loadWifiCreds(wc);
    doc["ssid"] = wc.apSsid;
    if (licenseManager.isActivated()) {
      doc["password"] = wc.apPassword;
    } else {
      doc["password"] = "";
    }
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

DeserializationError jwsParseJson(JsonDocument &doc, const char *raw) {
  return deserializeJson(doc, raw ? raw : "");
}

size_t jwsWriteJson(const JsonDocument &doc, String &out) {
  return serializeJson(doc, out);
}

const char *salinAmanJson(char *dst, size_t cap, const char *src) {
  size_t i = 0;
  if (src) {
    while (*src && i + 1 < cap) {
      char c = *src++;
      if (c == '"' || c == '\\' || (unsigned char)c < 0x20) c = ' ';
      dst[i++] = c;
    }
  }
  dst[i] = '\0';
  return dst;
}

const char *formatDesimal4(float nilai, char *dst, size_t cap) {
  const float aman = isfinite(nilai) ? nilai : 0.0f;
  const bool neg = (aman < 0.0f);
  const uint32_t scaled = (uint32_t)lroundf((neg ? -aman : aman) * 10000.0f);
  snprintf(dst, cap, "%s%lu.%04lu", neg ? "-" : "",
           (unsigned long)(scaled / 10000UL), (unsigned long)(scaled % 10000UL));
  return dst;
}

bool saveJwsConfigToLittleFs() {
  if (!beginStorage()) return false;
  DynamicJsonDocument doc(8192);
  if (doc.capacity() == 0) return false;
  populateJwsConfigJson(doc, false);

  File f = LittleFS.open(JWS_CONFIG_TMP_PATH, FILE_WRITE);
  if (!f) return false;
  // Serialisasi lewat helper tunggal agar template ArduinoJson tidak terduplikasi di Flash
  String out;
  out.reserve(4096);
  jwsWriteJson(doc, out);
  size_t written = (out.length() > 0) ? f.print(out) : 0;
  f.close();
  if (written == 0) {
    LittleFS.remove(JWS_CONFIG_TMP_PATH);
    return false;
  }
  LittleFS.remove(JWS_CONFIG_PATH);
  return LittleFS.rename(JWS_CONFIG_TMP_PATH, JWS_CONFIG_PATH);
}

static bool isJsonFlagTrue(JsonVariantConst v) {
  return (v.as<int>() == 1) || (v.is<bool>() && v.as<bool>());
}

void terapkanPatchWifiCreds(
    JsonObjectConst doc,
    WifiCreds &wc,
    const String &targetMasjid,
    bool ssidAsSta,
    bool &outChanged,
    bool &outApRestart) {
  const String devId = licenseManager.getDeviceId();
  const String autoSsid = bangunSsidDefaultJws(targetMasjid, devId);
  const String autoPw = LicenseManager::computeDefaultApPassword(devId);

  JsonVariantConst vStaSsid = !doc["sta_ssid"].isNull() ? doc["sta_ssid"] : (ssidAsSta ? doc["ssid"] : JsonVariantConst());
  if (!vStaSsid.isNull()) {
    wc.staSsid = String(vStaSsid | "");
    wc.staSsid.trim();
    wc.hasStaCreds = wc.staSsid.length() > 0;
    wc.staModeEnabled = wc.hasStaCreds;
    wc.staVerifiedOk = false;
    outChanged = true;
  }
  JsonVariantConst vStaPw = !doc["sta_pw"].isNull() ? doc["sta_pw"] : (ssidAsSta ? doc["password"] : JsonVariantConst());
  if (!vStaPw.isNull()) {
    wc.staPassword = String(vStaPw | "");
    wc.staVerifiedOk = false;
    outChanged = true;
  }
  JsonVariantConst vStaMode = doc["sta_mode"];
  if (!vStaMode.isNull()) {
    wc.staModeEnabled = isJsonFlagTrue(vStaMode) && wc.hasStaCreds;
    outChanged = true;
  }

  JsonVariantConst vAutoSsid = doc["ap_ssid_auto"];
  JsonVariantConst vAutoPw = doc["ap_pw_auto"];
  const bool mintaAuto = !vAutoSsid.isNull() && isJsonFlagTrue(vAutoSsid);
  const bool mintaPwAuto = !vAutoPw.isNull() && isJsonFlagTrue(vAutoPw);

  JsonVariantConst vApSsid = !doc["ap_ssid"].isNull() ? doc["ap_ssid"] : (!ssidAsSta ? doc["ssid"] : JsonVariantConst());
  if (mintaAuto) {
    wc.apCustom = false;
    if (autoSsid != wc.apSsid) {
      wc.apSsid = autoSsid;
      outApRestart = true;
    }
    outChanged = true;
  } else if (!vApSsid.isNull()) {
    String s(vApSsid | "");
    s.trim();
    wc.apCustom = s.length() > 0 && (s != autoSsid && s != DEFAULT_AP_SSID);
    const String nextAp = (s.length() == 0) ? autoSsid : s;
    if (nextAp != wc.apSsid) {
      wc.apSsid = nextAp;
      outApRestart = true;
    }
    outChanged = true;
  }

  JsonVariantConst vApPw = !doc["ap_pw"].isNull() ? doc["ap_pw"] : (!ssidAsSta ? doc["password"] : JsonVariantConst());
  if (mintaPwAuto) {
    wc.apPwCustom = false;
    if (autoPw != wc.apPassword) {
      wc.apPassword = autoPw;
      outApRestart = true;
    }
    outChanged = true;
  } else if (!vApPw.isNull()) {
    String p(vApPw | "");
    if (p.length() == 0 || p.length() >= 8) {
      const String nextPw = (p.length() == 0) ? autoPw : p;
      wc.apPwCustom = (p.length() > 0) && (p != autoPw && p != DEFAULT_AP_PW);
      if (nextPw != wc.apPassword) {
        wc.apPassword = nextPw;
        outApRestart = true;
      }
      outChanged = true;
    }
  }

  JsonVariantConst vHide = doc["hide_ssid"];
  if (!vHide.isNull()) {
    const bool nh = isJsonFlagTrue(vHide);
    if (nh != wc.hideSsid) {
      wc.hideSsid = nh;
      outApRestart = true;
    }
    outChanged = true;
  }
}

void simpanJadwalMalamEeprom(bool en, uint8_t sh, uint8_t sm, uint8_t eh, uint8_t em) {
  setNightModeSchedule(en, sh, sm, eh, em);
  EEPROM.write(970, en ? 1 : 0);
  EEPROM.write(971, sh);
  EEPROM.write(972, sm);
  EEPROM.write(973, eh);
  EEPROM.write(974, em);
  EEPROM.write(975, 0xA5);
}

bool applyJsonSettingsPatch(
    JsonObjectConst doc,
    bool allowSystemFields,
    bool persist,
    bool &outShouldRestart,
    String *errOut,
    bool panelOnlyPreActivation) {
  outShouldRestart = false;
  if (doc.isNull()) {
    if (errOut) *errOut = "Format JSON tidak valid";
    return false;
  }

  // Validasi hardware/pinout terlebih dahulu sebelum memodifikasi konfigurasi apa pun
  const uint8_t oldPcb = gActivePcbType;
  const pin_config_t oldPins = ACTIVE_PIN;
  uint8_t nextPcb = gActivePcbType;
  pin_config_t nextPins = ACTIVE_PIN;
  bool hwChanged = false;
  bool useDefaultPcb = false;
  if (allowSystemFields) {
    const uint8_t oldPanel[7] = {
        cfg_panel_width, cfg_panel_height, cfg_panel_cols, cfg_panel_rows,
        cfg_panel_scan,  cfg_panel_driver, cfg_panel_chain};
    JsonVariantConst vPcb = doc["pcb_config"];
    if (!vPcb.isNull()) {
      int reqPcb = vPcb.as<int>();
      if (reqPcb < 1 || reqPcb > 5) {
        if (errOut) *errOut = "pcb_config harus 1..5";
        return false;
      }
      nextPcb = (uint8_t)reqPcb;
      nextPins = (nextPcb <= 4) ? presetPinUntukPcb(nextPcb) : ACTIVE_PIN;
      JsonVariantConst vUseDef = doc["use_default"];
      useDefaultPcb = (jInt(vUseDef, 0) == 1);
      hwChanged = true;
      outShouldRestart = true;
    }
    JsonObjectConst objPins = doc["pins"];
    if (!objPins.isNull() && (vPcb.isNull() || nextPcb == 5)) {
      String pinErr;
      if (!parsePinsJson(objPins, nextPins, nextPins, pinErr)) {
        if (errOut) *errOut = pinErr;
        return false;
      }
      if (doc["pcb_config"].isNull()) nextPcb = 5;
      hwChanged = true;
      outShouldRestart = true;
    } else if (nextPcb == 5 && !doc["pcb_config"].isNull()) {
      String pinErr;
      if (!validasiPinoutJws(nextPins, true, pinErr)) {
        if (errOut) *errOut = pinErr;
        return false;
      }
    }

    const bool adaCols = !doc["panel_cols"].isNull();
    const bool adaCount = !doc["panel_count"].isNull();
    for (const auto &p : kPanelFields) {
      JsonVariantConst vp = doc[p.key];
      if (!vp.isNull()) {
        const int rawVal = vp.as<int>();
        if (rawVal >= p.minVal && rawVal <= p.maxVal) {
          *(p.dst) = (uint8_t)rawVal;
          hwChanged = true;
          outShouldRestart = true;
        } else if (persist) {
          *(p.dst) = (uint8_t)constrain(rawVal, p.minVal, p.maxVal);
          hwChanged = true;
          outShouldRestart = true;
        }
      }
    }
    normalkanDimensiPanel(adaCols, adaCount);
    const bool panelDiubah =
        (cfg_panel_width != oldPanel[0]) || (cfg_panel_height != oldPanel[1]) ||
        (cfg_panel_cols != oldPanel[2]) || (cfg_panel_rows != oldPanel[3]) ||
        (cfg_panel_scan != oldPanel[4]) || (cfg_panel_driver != oldPanel[5]) ||
        (cfg_panel_chain != oldPanel[6]);
    const bool pcbDiubah =
        (nextPcb != oldPcb) ||
        (nextPcb == 5 && memcmp(&nextPins, &oldPins, sizeof(pin_config_t)) != 0);
    if (hwChanged) {
      ACTIVE_PIN = nextPins;
      if (persist) {
        if (panelDiubah || pcbDiubah) licenseManager.bumpEpochAndRevoke();
        saveHardwareConfig(nextPcb, nextPins, useDefaultPcb);
      } else {
        gActivePcbType = nextPcb;
      }
    }
    if (panelOnlyPreActivation) {
      if (persist) saveJwsConfigToLittleFs();
      return true;
    }
  }

  for (const auto &f : kFloatFields) {
    JsonVariantConst vf = doc[f.key];
    if (!vf.isNull()) {
      float v = jFloat(vf);
      if (isfinite(v) && v >= f.minVal && v <= f.maxVal) {
        *(f.dst) = v;
        EEPROMWritefloat(f.eepromAddr, v);
      }
    }
  }
  JsonVariantConst vIh = doc["ihyati"];
  if (!vIh.isNull()) {
    Prm.ihyati = (uint8_t)constrain(jInt(vIh), 0, 15);
    EEPROM.put(18, Prm.ihyati);
  }
  JsonVariantConst vDm = doc["display_mode"];
  if (!vDm.isNull()) {
    uint8_t mode = (uint8_t)constrain(jInt(vDm), 0, 11);
    EEPROM.put(966, mode);
    setDisplayMode(mode);
  }
  JsonVariantConst vAm = doc["auto_mode_sec"];
  if (!vAm.isNull()) {
    uint32_t autoSec = (uint32_t)constrain(jInt(vAm, 15), 3, 86400);
    EEPROM.put(976, autoSec);
    EEPROM.write(980, 0xA6);
    setAutoModeCycleSeconds(autoSec);
  }
  {
    bool nEn = false;
    uint8_t nt[4] = {22, 0, 4, 0};
    getNightModeSchedule(nEn, nt[0], nt[1], nt[2], nt[3]);
    bool ubahMalam = false;
    JsonVariantConst vNe = doc["night_en"];
    if (!vNe.isNull()) {
      nEn = isJsonFlagTrue(vNe);
      ubahMalam = true;
    }
    static const struct { const char *k; uint8_t hi; } kNt[4] = {
        {"night_sh", 23}, {"night_sm", 59}, {"night_eh", 23}, {"night_em", 59}};
    for (int i = 0; i < 4; i++) {
      JsonVariantConst vn = doc[kNt[i].k];
      if (!vn.isNull()) {
        nt[i] = (uint8_t)constrain(jInt(vn), 0, (int)kNt[i].hi);
        ubahMalam = true;
      }
    }
    if (ubahMalam) simpanJadwalMalamEeprom(nEn, nt[0], nt[1], nt[2], nt[3]);
  }
  for (const auto &f : kUintFields) {
    JsonVariantConst vu = doc[f.key];
    if (!vu.isNull()) {
      *(f.dst) = (uint8_t)jInt(vu);
      EEPROM.put(f.addr, *(f.dst));
    }
  }

  auto writeMsgStyle = [&doc](int addr, const char *prefix) {
    char k[14];
    snprintf(k, sizeof(k), "%s_clr", prefix);
    JsonVariantConst vClr = doc[k];
    if (vClr.isNull()) return;
    MessageStyle s;
    s.color = (uint16_t)jInt(vClr);
    static const uint8_t kStyDef[5] = {1, 0, 50, 1, 0};
    uint8_t *dsts[5] = {&s.font, &s.effect, &s.speed, &s.size, &s.flags};
    for (uint8_t si = 0; si < 5; si++) {
      snprintf(k, sizeof(k), "%s_%s", prefix, kStyleSuffix[si]);
      *(dsts[si]) = (uint8_t)jInt(doc[k], kStyDef[si]);
    }
    memset(s.res, 0, sizeof(s.res));
    EEPROM.put(addr, s);
  };

  bool masjidBerubah = false;
  String masjidBaru;
  for (const auto &slot : kMsgSlotCfg) {
    JsonVariantConst vSlot = doc[slot.key];
    if (vSlot.isNull()) continue;
    String val(vSlot | "");
    if (slot.txtAddr == 550) {
      val.trim();
      masjidBaru = val;
      masjidBerubah = true;
    }
    writeEepromFixedString(slot.txtAddr, slot.maxLen, val.c_str());
    writeMsgStyle(slot.styAddr, slot.pfx);
  }
  bool jumatPasaranBerubah = false;
  for (uint8_t i = 0; i < 5; i++) {
    JsonVariantConst vJp = doc[kJumatPasaranKeys[i]];
    if (vJp.isNull()) continue;
    String val(vJp | "");
    val.trim();
    snprintf(gJumatPasaran[i], sizeof(gJumatPasaran[i]), "%s", val.c_str());
    jumatPasaranBerubah = true;
  }
  if (jumatPasaranBerubah && persist) {
    sinkronJumatNvs(true);
  }

  JsonObjectConst objAudio = doc["audio"];
  if (!objAudio.isNull()) {
    applyAudioJson(objAudio);
    EEPROM.put(1100, PrmAudio);
    saveAudioExtToEeprom(false);
    saveAudioFoldersToEeprom(false);
    if (persist) saveCustomAlarms();
    sholatCal();
  }
  JsonObjectConst objTema = doc["tema_warna"];
  if (!objTema.isNull()) {
    applyTemaWarnaJson(objTema);
    saveTemaWarnaToEeprom(false);
  }

  bool apSsidDiubahEksplisit = false;
  if (allowSystemFields) {
    // Dukung pembaruan WiFi & Cloud dalam 1 transaksi Setup Awal / File Config
    WifiCreds wc;
    loadWifiCreds(wc);
    const String targetMasjid =
        (masjidBerubah && masjidBaru.length() > 0) ? masjidBaru : bacaNamaMasjidAktif();
    bool wifiChanged = false;
    bool wifiRestart = false;
    terapkanPatchWifiCreds(doc, wc, targetMasjid, false, wifiChanged, wifiRestart);
    if (wifiChanged) {
      if (wifiRestart) outShouldRestart = true;
      if (!doc["ap_ssid_auto"].isNull() || !doc["ap_ssid"].isNull() || !doc["ssid"].isNull()) {
        apSsidDiubahEksplisit = true;
      }
      saveWifiCreds(wc, true);
    }

    JsonVariantConst vUrl = doc["cloud_url"];
    JsonVariantConst vAuto = doc["auto_ota"];
    if (!vUrl.isNull() || !vAuto.isNull()) {
      const bool hasUrl = !vUrl.isNull();
      const bool hasAuto = !vAuto.isNull();
      String cUrl(hasUrl ? (vUrl | "") : "");
      bool aOta = hasAuto && isJsonFlagTrue(vAuto);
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
  struct SlotAwal {
    uint16_t addr;
    uint8_t len;
    const char *txt;
  };
  static const SlotAwal kSlotAwal[7] = {
      {550, 70, DEFAULT_MASJID_NAME},
      {100, 140, "Selamat Datang di " DEFAULT_MASJID_NAME},
      {250, 140, "Luruskan dan rapatkan shaf sholat"},
      {400, 140, "Matikan atau senyapkan ponsel Anda"},
      {630, 70, "LURUS DAN RAPATKAN SHAF"},
      {710, 70, "Khatib : USTADZ | Imam : USTADZ"},
      {1520, 140, "Saldo : Rp 0 | Masuk : Rp 0"},
  };
  for (const auto &s : kSlotAwal) writeEepromFixedString(s.addr, s.len, s.txt);
  memset(gJumatPasaran, 0, sizeof(gJumatPasaran));
  sinkronJumatNvs(true);
  EEPROM.put(966, (uint8_t)0);
  setDisplayMode(0);
  setAutoModeCycleSeconds(15);
  EEPROM.put(976, (uint32_t)15);
  EEPROM.write(980, 0xA6);
  simpanJadwalMalamEeprom(false, 22, 0, 4, 0);
  setDefaultAudioConfigFull(true);
  EEPROM.put(1100, PrmAudio);
  saveAudioExtToEeprom(false);
  saveAudioFoldersToEeprom(false);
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
    loadTemaWarnaFromEeprom();
    return saveJwsConfigToLittleFs();
  }

  File f = LittleFS.open(JWS_CONFIG_PATH, FILE_READ);
  if (!f) {
    loadDefaultConfig();
    return false;
  }

  DynamicJsonDocument doc(8192);
  String raw = f.readString();
  f.close();
  DeserializationError err = jwsParseJson(doc, raw.c_str());
  if (err) {
#if CORE_DEBUG_LEVEL > 0
    Serial.printf("LittleFS JSON parse failed: %s\n", err.c_str());
#endif
    loadDefaultConfig();
    return false;
  }

  loadTemaWarnaFromEeprom();
  bool ignored = false;
  applyJsonSettingsPatch(doc.as<JsonObjectConst>(), false, false, ignored);
  // Tulis header EEPROM hanya bila belum terinisialisasi agar tidak mengauskan Flash tiap boot
  if (EEPROM.read(0) != 99) {
    EEPROM.write(0, 99);
    EEPROM.commit();
  }
  SavePrm();
  // Migrasikan bawaan lama ("Ayo Jumatan" / "Ayo Sholat") & isi slot kosong
  bool perluSimpanLittleFs = false;
  static const struct { uint16_t addr; uint8_t len; const char *lama; const char *baru; } kMig[3] = {
      {710, 70, "Ayo Jumatan", "Khatib : USTADZ | Imam : USTADZ"},
      {1520, 140, "", "Saldo : Rp 0 | Masuk : Rp 0"},
      {630, 70, "Ayo Sholat", "LURUS DAN RAPATKAN SHAF"},
  };
  for (const auto &m : kMig) {
    String cur = bacaEEPROMString(m.addr, m.len - 1);
    cur.trim();
    if (cur.length() == 0 || (m.lama[0] && cur.equalsIgnoreCase(m.lama))) {
      writeEepromFixedString(m.addr, m.len, m.baru);
      perluSimpanLittleFs = true;
    }
  }
  const float jLat = jFloat(doc["latitude"]);
  const float jLon = jFloat(doc["longitude"]);
  const int jIkh = jInt(doc["ihyati"], 2);
  const int jPw = jInt(doc["panel_width"], PANEL_WIDTH);
  const int jPh = jInt(doc["panel_height"], PANEL_HEIGHT);
  if (!isfinite(jLat) || !isfinite(jLon) || jIkh < 0 || jIkh > 15 ||
      (fabsf(jLat) < 0.0001f && fabsf(jLon) < 0.0001f) ||
      jPw < 16 || jPw > 128 || jPh < 8 || jPh > 128 ||
      (gActivePcbType <= 4 &&
       (jInt(doc["pcb_config"]) != gActivePcbType ||
        jInt(doc["pins"]["buzz_on"], -1) != ACTIVE_PIN.BUZZ_ON ||
        jInt(doc["pins"]["txd2"], -1) != ACTIVE_PIN.TXD2 ||
        jInt(doc["pins"]["rxd2"], -1) != ACTIVE_PIN.RXD2)) ||
      doc["tema_warna"].isNull()) {
    perluSimpanLittleFs = true;
  }
  if (perluSimpanLittleFs) {
    EEPROM.commit();
    segarkanCacheTampilan();
    saveJwsConfigToLittleFs();
  }
  return true;
}
