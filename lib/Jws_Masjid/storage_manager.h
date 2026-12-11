#pragma once
#include "config.h"
#include "Definition.h"
#include <ArduinoJson.h>

struct WifiCreds {
  String apSsid = DEFAULT_AP_SSID;
  String apPassword = DEFAULT_AP_PW;
  bool hideSsid = false;
  bool apCustom = false;   // false = otomatis mengikuti Nama Masjid + ID Aktivasi
  bool apPwCustom = false; // false = otomatis mengikuti sandi AP standar chip
  String staSsid;
  String staPassword;
  bool hasStaCreds = false;
  bool staModeEnabled = false; // false = boot ke Mode AP, true = boot ke Mode STA
  bool staVerifiedOk = false;  // true setelah pernah sukses terhubung ke router
};

String bacaNamaMasjidAktif();
String bangunSsidDefaultJws(const String &namaMasjid, const String &deviceId);
void simpanJadwalMalamEeprom(bool en, uint8_t sh, uint8_t sm, uint8_t eh, uint8_t em);
bool beginStorage();
void loadWifiCreds(WifiCreds &out);
bool saveWifiCreds(const WifiCreds &in, bool mirrorEeprom = true);
void saveStaModeFlags(bool staModeEnabled, bool staVerifiedOk, bool updateMode, bool updateVerified);

uint32_t recordBootMode(JwsRunMode mode);
void saveLastModeBeforeRestart(JwsRunMode mode);
uint8_t getLastBootMode();
uint32_t getBootCount();
uint64_t getAppliedConfigVer();
void saveAppliedConfigVer(uint64_t ver);

void loadCloudConfig(String &cloudUrlOut, bool &autoOtaOut);
bool saveCloudConfig(const String &cloudUrl, bool autoOta, bool hasUrl = true, bool hasAutoOta = true);

uint8_t getActivePcbType();
const char *getJumatPasaranText(uint8_t pasaranIdx);
bool validasiPinoutJws(const pin_config_t &pins, bool ketatBentrok, String &alasanOut);
void loadHardwareConfig(uint8_t &pcbOut, pin_config_t &pinsOut);
bool saveHardwareConfig(uint8_t pcb, const pin_config_t &pins, bool setAsDefault);

void setDefaultAudioConfigFull(bool denganPresetFolder = false);
void loadAudioExtFromEeprom();
void saveAudioExtToEeprom(bool commitNow = true);
void loadAudioFoldersFromEeprom();
void saveAudioFoldersToEeprom(bool commitNow = true);
extern CustomAlarmItem gCustomAlarms[MAX_CUSTOM_ALARMS];
extern uint8_t gCustomAlarmCount;
void loadCustomAlarms();
void saveCustomAlarms();
void populateAudioJson(JsonObject obj);
void applyAudioJson(JsonObjectConst obj);
void loadTemaWarnaFromEeprom();
void saveTemaWarnaToEeprom(bool commitNow = true);
void populateTemaWarnaJson(JsonObject obj);
void applyTemaWarnaJson(JsonObjectConst obj);

void loadDefaultConfig();
bool loadJwsConfig();
bool saveJwsConfigToLittleFs();
DeserializationError jwsParseJson(JsonDocument &doc, const char *raw);
size_t jwsWriteJson(const JsonDocument &doc, String &out);
const char *salinAmanJson(char *dst, size_t cap, const char *src);
const char *formatDesimal4(float nilai, char *dst, size_t cap);
void populateJwsConfigJson(DynamicJsonDocument &doc, bool includeNetwork = true);
void terapkanPatchWifiCreds(
    JsonObjectConst doc,
    WifiCreds &wc,
    const String &targetMasjid,
    bool ssidAsSta,
    bool &outChanged,
    bool &outApRestart);
bool applyJsonSettingsPatch(
    JsonObjectConst doc,
    bool allowSystemFields,
    bool persist,
    bool &outShouldRestart,
    String *errOut = nullptr,
    bool panelOnlyPreActivation = false);
