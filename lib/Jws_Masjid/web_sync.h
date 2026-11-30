#pragma once
#include "storage_manager.h"
#include <Arduino.h>

enum StaConnState : uint8_t {
  STA_DISABLED_NO_CREDS = 0,
  STA_CONNECTING = 1,
  STA_ONLINE = 2,
  STA_FAILED = 3,
};

void initWifiStaMode(const WifiCreds &creds);
void handleWebSyncLoop();
StaConnState getStaConnState();

bool syncWithCloudPortal(String &statusOut);
bool performCloudOta(String &statusOut);
