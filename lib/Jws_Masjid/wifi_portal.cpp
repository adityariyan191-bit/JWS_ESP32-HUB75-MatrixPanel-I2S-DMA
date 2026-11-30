#include "wifi_portal.h"
#include "Definition.h"
#include "WebHandler.h"
#include "jws_display.h"
#include <ESPmDNS.h>
#include <WiFi.h>

void initWifiApMode(const WifiCreds &creds) {
  WiFi.disconnect(true, true);
  WiFi.mode(WIFI_AP);
  WiFi.softAPConfig(ip, ip, netmask);
  WiFi.softAP(creds.apSsid.c_str(), creds.apPassword.c_str(), 1, creds.hideSsid);

  if (MDNS.begin("jws")) {
    MDNS.addService("http", "tcp", 80);
    Serial.println("mDNS responder started: jws.local");
  }

  server.begin();
  setupWebServer();
  Serial.printf("AP Mode active (Single-Mode). SSID=%s IP=11.11.11.11\n", creds.apSsid.c_str());
  setLedStatusBanner("AP: " + creds.apSsid + " 11.11.11.11", 3000, false);
}
