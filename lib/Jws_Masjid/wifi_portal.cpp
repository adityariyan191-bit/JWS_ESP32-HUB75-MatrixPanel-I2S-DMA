#include "wifi_portal.h"
#include "Definition.h"
#include "WebHandler.h"
#include "jws_display.h"
#include <ESPmDNS.h>
#include <WiFi.h>

void initWifiApMode(const WifiCreds &creds) {
  WiFi.disconnect(true, true);
  WiFi.persistent(false);
  WiFi.mode(WIFI_AP);
  // Terapkan SSID & sandi AP terlebih dahulu agar driver tidak memakai cache NVS lama
  const bool apOk = WiFi.softAP(
      creds.apSsid.c_str(), creds.apPassword.c_str(), 1, creds.hideSsid);
  delay(100);
  const bool ipOk = WiFi.softAPConfig(ip, ip, netmask);

  if (MDNS.begin("jws")) {
    MDNS.addService("http", "tcp", 80);
#if CORE_DEBUG_LEVEL > 0
    Serial.println("mDNS: jws.local");
#endif
  }

  server.begin();
  setupWebServer();
#if CORE_DEBUG_LEVEL > 0
  Serial.printf("AP Active: SSID=%s apOk=%d ipOk=%d IP=%s\n",
                WiFi.softAPSSID().c_str(), apOk ? 1 : 0, ipOk ? 1 : 0,
                WiFi.softAPIP().toString().c_str());
#else
  (void)apOk;
  (void)ipOk;
#endif
  setLedStatusBanner("AP: " + creds.apSsid + " 11.11.11.11", 3000, false);
}
