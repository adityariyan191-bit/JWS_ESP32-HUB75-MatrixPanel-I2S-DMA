#pragma once
#include "config.h"
#include <ArduinoJson.h>

struct WifiCreds {
  String apSsid = DEFAULT_AP_SSID;
  String apPassword = DEFAULT_AP_PW;
  bool hideSsid = false;
  String staSsid;
  String staPassword;
  bool hasStaCreds = false;
};

bool beginStorage();
void loadWifiCreds(WifiCreds &out);
bool saveWifiCreds(const WifiCreds &in, bool mirrorEeprom = true);

uint32_t recordBootMode(JwsRunMode mode);
void saveLastModeBeforeRestart(JwsRunMode mode);
uint8_t getLastBootMode();
uint32_t getBootCount();

void loadCloudConfig(String &cloudUrlOut, bool &autoOtaOut);
bool saveCloudConfig(const String &cloudUrl, bool autoOta, bool hasUrl = true, bool hasAutoOta = true);

void loadDefaultConfig();
bool loadJwsConfig();
bool saveJwsConfigToLittleFs();
void populateJwsConfigJson(JsonDocument &doc, bool includeNetwork = true);
bool applyJsonSettingsPatch(JsonVariantConst doc, bool allowSystemFields, bool persist, bool &outShouldRestart);
