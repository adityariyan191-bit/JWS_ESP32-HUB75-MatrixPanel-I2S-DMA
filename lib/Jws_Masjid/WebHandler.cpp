#include "WebHandler.h"
#include "Bagian_Remot_Wifi.h"
#include "PRayer.h"
#include "Tampilan.h"
#include "Definition.h"
#include "config.h"
#include "gpio_switch.h"
#include "jws_display.h"
#include "license_manager.h"
#include "ota_capsule.h"
#include "storage_manager.h"
#include "web_sync.h"
#include <ArduinoJson.h>
#include <Update.h>
#include <WiFi.h>
#include <esp_task_wdt.h>

WebServer serverHTTP(80);
static bool gWebServerStarted = false;
static OtaCapsuleDecoder gHttpOtaDecoder;
static bool gHttpOtaRejectedLicense = false;
static uint8_t gHttpOtaLastPct = 255;
static String gHttpOtaErr;

static void beepFeedback(int ms = 100) {
  picuBeepBuzzer(1, (uint16_t)ms);
}

__attribute__((noinline)) static void kirimJsonStr(int code, const char *json) {
  serverHTTP.send(code, "application/json", json);
}

static bool requireActivatedDevice() {
  if (licenseManager.isActivated()) return true;
  kirimJsonStr(403, "{\"error\":\"Device Not Licensed\"}");
  return false;
}

// Helper tunggal untuk menghindari duplikasi instansiasi template ArduinoJson di Flash
static void kirimJsonDoc(int code, DynamicJsonDocument &doc) {
  if (doc.capacity() == 0) {
    kirimJsonStr(503, "{\"error\":\"OOM\"}");
    return;
  }
  String out;
  const size_t est = doc.memoryUsage() + 256U;
  out.reserve(est < 4096U ? est : 4096U);
  jwsWriteJson(doc, out);
  kirimJsonStr(code, out.c_str());
}

static void kirimJsonError(int code, const String &msg, const char *cadangan) {
  const char *s = msg.length() > 0 ? msg.c_str() : cadangan;
  char buf[192];
  snprintf(buf, sizeof(buf), "{\"error\":\"%s\"}", s ? s : "Error");
  kirimJsonStr(code, buf);
}

static bool bacaBodyJsonDoc(DynamicJsonDocument &doc) {
  if (!serverHTTP.hasArg("plain")) {
    kirimJsonStr(400, "{\"error\":\"Body not received\"}");
    return false;
  }
  if (jwsParseJson(doc, serverHTTP.arg("plain").c_str())) {
    kirimJsonStr(400, "{\"error\":\"Invalid JSON\"}");
    return false;
  }
  return true;
}

void handleScanWifi() {
  // Dwell aktif 120 ms/kanal lebih cepat (~2,5x) lalu WiFi.scanDelete() langsung bebaskan heap AP
  esp_task_wdt_reset();
  int n = WiFi.scanNetworks(false, false, false, 120);
  esp_task_wdt_reset();
  const size_t cap = 1536;
  char *buf = (char *)malloc(cap);
  if (!buf) {
    WiFi.scanDelete();
    kirimJsonStr(503, "{\"error\":\"OOM\"}");
    return;
  }
  int pos = snprintf(buf, cap, "{\"networks\":[");
  char sSsid[40];
  for (int i = 0; i < n && pos > 0 && pos + 80 < (int)cap; ++i) {
    salinAmanJson(sSsid, sizeof(sSsid), WiFi.SSID(i).c_str());
    pos += snprintf(
        buf + pos, cap - (size_t)pos,
        "%s{\"ssid\":\"%s\",\"rssi\":%d,\"secure\":%s}",
        (i == 0) ? "" : ",", sSsid, (int)WiFi.RSSI(i),
        (WiFi.encryptionType(i) != WIFI_AUTH_OPEN) ? "true" : "false");
  }
  WiFi.scanDelete();
  if (pos > 0 && pos + 3 < (int)cap) {
    buf[pos++] = ']';
    buf[pos++] = '}';
    buf[pos] = '\0';
  }
  kirimJsonStr(200, buf);
  free(buf);
}

void handlePostWifiConfig() {
  DynamicJsonDocument doc(1024);
  if (!bacaBodyJsonDoc(doc)) return;

  WifiCreds creds;
  loadWifiCreds(creds);
  bool changed = false;
  bool dummyRestart = false;
  terapkanPatchWifiCreds(
      doc.as<JsonObjectConst>(), creds, bacaNamaMasjidAktif(), true, changed, dummyRestart);

  const bool restartNow = (doc["restart_now"] | 0) != 0;
  if (changed) {
    saveWifiCreds(creds, true);
    beepFeedback(80);
    const char *activeStr = (gpioSwitch.initialMode() == JWS_MODE_STA) ? "STA" : "AP";
    const char *nextStr = (creds.hasStaCreds && creds.staModeEnabled) ? "STA" : "AP";
#if CORE_DEBUG_LEVEL > 0
    Serial.printf("NVS WiFi: %s->%s\n", activeStr, nextStr);
#endif

  char respBuf[192];
  snprintf(respBuf, sizeof(respBuf),
           "{\"status\":\"saved\",\"mode\":\"%s\",\"next_boot_mode\":\"%s\","
           "\"ssid\":\"%s\",\"ap_custom\":%d,\"sta_mode\":%d,\"restart_required\":%s,\"restarting\":%s}",
           activeStr, nextStr, creds.apSsid.c_str(), creds.apCustom ? 1 : 0,
           creds.staModeEnabled ? 1 : 0, (strcmp(activeStr, nextStr) != 0) ? "true" : "false",
           restartNow ? "true" : "false");
  kirimJsonStr(200, respBuf);

    if (restartNow) {
      delay(400);
      ESP.restart();
    }
  } else {
    kirimJsonStr(200, "{\"status\":\"no_change\"}");
  }
}

void handlePostWifiMode() {
  DynamicJsonDocument doc(256);
  if (!bacaBodyJsonDoc(doc)) return;
  const char *reqMode = doc["mode"] | "";
  const bool wantSta = (strcasecmp(reqMode, "STA") == 0);
  const bool wantAp = (strcasecmp(reqMode, "AP") == 0);
  if (!wantSta && !wantAp) {
    kirimJsonStr(400, "{\"error\":\"Mode harus AP atau STA\"}");
    return;
  }

  WifiCreds creds;
  loadWifiCreds(creds);
  if (wantSta && (!creds.hasStaCreds || creds.staSsid.length() == 0)) {
    kirimJsonStr(400, "{\"error\":\"SSID router STA belum dikonfigurasi\"}");
    return;
  }

  saveStaModeFlags(wantSta, creds.staVerifiedOk, true, false);
  const int rstVal = doc["restart"] | 1;
  const bool doRestart = (rstVal != 0);
  beepFeedback(100);

  char respBuf[112];
  snprintf(respBuf, sizeof(respBuf),
           "{\"status\":\"ok\",\"next_boot_mode\":\"%s\",\"restarting\":%s}",
           wantSta ? "STA" : "AP", doRestart ? "true" : "false");
  kirimJsonStr(200, respBuf);

  if (doRestart) {
    drawImmediateStatusScreen(wantSta ? "KE MODE STA..." : "KE MODE AP...", "RESTARTING...");
    delay(400);
    ESP.restart();
  }
}

void handleActivateDevice() {
  DynamicJsonDocument doc(512);
  if (!bacaBodyJsonDoc(doc)) return;

  const char *rawCode = doc["code"] | "";
  if (!rawCode[0]) rawCode = doc["activation_code"] | "";
  if (licenseManager.activateWithCode(String(rawCode))) {
    beepFeedback(180);
    setLedStatusBanner("LISENSI AKTIF - TERIMA KASIH", 4000, false);
    char respBuf[224];
    snprintf(respBuf, sizeof(respBuf),
             "{\"status\":\"activated\",\"device_id\":\"%s\",\"tier\":\"%s\",\"lic_epoch\":%lu,"
             "\"panel_width\":%u,\"panel_height\":%u,\"panel_cols\":%u,\"panel_rows\":%u,\"is_licensed\":true}",
             licenseManager.getDeviceId().c_str(), licenseManager.getTier().c_str(),
             (unsigned long)licenseManager.getLicenseEpoch(),
             cfg_panel_width, cfg_panel_height, cfg_panel_cols, cfg_panel_rows);
    kirimJsonStr(200, respBuf);
  } else {
    kirimJsonError(401, licenseManager.getLastError(), "Kode aktivasi tidak valid");
  }
}

void handleGetSettings() {
  DynamicJsonDocument doc(8192);
  if (doc.capacity() == 0) {
    kirimJsonStr(503, "{\"error\":\"OOM\"}");
    return;
  }
  populateJwsConfigJson(doc, true);
  kirimJsonDoc(200, doc);
}

void handlePostSettings() {
  if (!requireActivatedDevice()) return;
  DynamicJsonDocument doc(8192);
  if (!bacaBodyJsonDoc(doc)) return;

  bool ignoredRestart = false;
  applyJsonSettingsPatch(doc.as<JsonObjectConst>(), false, true, ignoredRestart);
  beepFeedback();
  kirimJsonStr(200, "{\"status\":\"success\"}");
}

static void jalankanPatchSistem(
    size_t docSize,
    bool updateVol,
    const char *errCadangan,
    const char *okNoRestart,
    const char *okRestart,
    bool izinkanPanelPraAktivasi = false) {
  const bool belumAktif = !licenseManager.isActivated();
  if (belumAktif && !izinkanPanelPraAktivasi) {
    kirimJsonStr(403, "{\"error\":\"Device Not Licensed\"}");
    return;
  }
  DynamicJsonDocument doc(docSize);
  if (!bacaBodyJsonDoc(doc)) return;

  bool shouldRestart = false;
  String errMsg;
  if (!applyJsonSettingsPatch(
          doc.as<JsonObjectConst>(), true, true, shouldRestart, &errMsg,
          belumAktif && izinkanPanelPraAktivasi)) {
    kirimJsonError(400, errMsg, errCadangan);
    return;
  }
  if (updateVol && !belumAktif) audioSetVolume(PrmAudio.vol);
  if (shouldRestart) {
    saveLastModeBeforeRestart(gpioSwitch.initialMode());
    beepFeedback(200);
    kirimJsonStr(200, okRestart);
    delay(600);
    ESP.restart();
  } else {
    beepFeedback(updateVol ? 120 : 100);
    kirimJsonStr(200, okNoRestart);
  }
}

void handlePostConfigImport() {
  jalankanPatchSistem(
      8192, true, "Konfigurasi gagal diterapkan",
      "{\"status\":\"imported\",\"restart\":false}",
      "{\"status\":\"imported\",\"restart\":true}");
}

void handlePostSystem() {
  jalankanPatchSistem(
      2048, false, "Validasi sistem/pinout gagal",
      "{\"status\":\"success\"}",
      "{\"status\":\"restarting\"}",
      true);
}

void handleGetInfo() {
  WifiCreds wc;
  loadWifiCreds(wc);
  String cloudUrl;
  bool autoOta = false;
  loadCloudConfig(cloudUrl, autoOta);

  bool nEn = false;
  uint8_t nSh = 22, nSm = 0, nEh = 4, nEm = 0;
  getNightModeSchedule(nEn, nSh, nSm, nEh, nEm);

  const String defSsid = bangunSsidDefaultJws(bacaNamaMasjidAktif(), licenseManager.getDeviceId());
  char sAp[40], sDefAp[40], sSta[40], sUrl[136], sHijri[48], sJawa[48];
  salinAmanJson(sAp, sizeof(sAp), wc.apSsid.c_str());
  salinAmanJson(sDefAp, sizeof(sDefAp), defSsid.c_str());
  salinAmanJson(sSta, sizeof(sSta), wc.staSsid.c_str());
  salinAmanJson(sUrl, sizeof(sUrl), cloudUrl.c_str());
  salinAmanJson(sHijri, sizeof(sHijri), HIJRIAH_STR);
  salinAmanJson(sJawa, sizeof(sJawa), JAWA_STR);

  const bool aktif = licenseManager.isActivated();
  const char *modeStr = (gpioSwitch.initialMode() == JWS_MODE_STA) ? "STA" : "AP";
  const char *nextStr = (wc.hasStaCreds && wc.staModeEnabled) ? "STA" : "AP";

  const size_t cap = 1664;
  char *buf = (char *)malloc(cap);
  if (!buf) {
    kirimJsonStr(503, "{\"error\":\"OOM\"}");
    return;
  }
  int pos = snprintf(
      buf, cap,
      "{\"version\":\"%s\",\"version_code\":%d,\"hardware_variant\":\"%s\","
      "\"pcb_config\":%d,\"uptime\":%lu,\"free_heap\":%u,\"flash_size\":%u,"
      "\"ssid\":\"%s\",\"ap_custom\":%s,\"ap_pw_custom\":%s,\"default_ap_ssid\":\"%s\","
      "\"sta_ssid\":\"%s\",\"has_wifi_creds\":%s,\"mode\":\"%s\",\"next_boot_mode\":\"%s\","
      "\"sta_verified\":%s,\"switch_pin\":%d,\"boot_count\":%lu,\"sta_state\":%d,"
      "\"device_id\":\"%s\",\"is_licensed\":%s,\"license_tier\":\"%s\",\"lic_epoch\":%lu,",
      FIRMWARE_VERSION, FIRMWARE_VERSION_CODE, HARDWARE_VARIANT, getActivePcbType(),
      (unsigned long)(millis() / 1000UL), (unsigned)ESP.getFreeHeap(),
      (unsigned)ESP.getFlashChipSize(), sAp, wc.apCustom ? "true" : "false",
      wc.apPwCustom ? "true" : "false", sDefAp, sSta,
      wc.hasStaCreds ? "true" : "false", modeStr, nextStr,
      wc.staVerifiedOk ? "true" : "false", gpioSwitch.switchPin(),
      (unsigned long)getBootCount(), (int)getStaConnState(),
      licenseManager.getDeviceId().c_str(), aktif ? "true" : "false",
      licenseManager.getTier().c_str(), (unsigned long)licenseManager.getLicenseEpoch());

  if (pos > 0 && pos < (int)cap) {
    pos += snprintf(
        buf + pos, cap - (size_t)pos,
        "\"panel_width\":%u,\"panel_height\":%u,\"panel_cols\":%u,\"panel_rows\":%u,"
        "\"panel_count\":%u,\"panel_scan\":%u,\"panel_driver\":%u,\"panel_chain\":%u,"
        "\"panel_dma_fallback\":%s,\"cloud_url\":\"%s\",\"auto_ota\":%d,\"sta_connected\":%s,"
        "\"night_en\":%d,\"night_sh\":%u,\"night_sm\":%u,\"night_eh\":%u,\"night_em\":%u,"
        "\"night_active\":%d,\"auto_mode_sec\":%lu,\"audio_state\":%d,\"audio_fld\":%d,\"audio_trk\":%d,"
        "\"audio_vol\":%d,\"audio_eq\":%d,\"audio_paused\":%d,\"audio_loop\":%d,"
        "\"relay_on\":%d,\"jf_active\":%d,\"h_str\":\"%s\",\"j_str\":\"%s\",\"prayers\":[",
        cfg_panel_width, cfg_panel_height, cfg_panel_cols, cfg_panel_rows, cfg_panel_count,
        cfg_panel_scan, cfg_panel_driver, cfg_panel_chain,
        gPanelDmaFallback ? "true" : "false", sUrl, autoOta ? 1 : 0,
        (WiFi.status() == WL_CONNECTED) ? "true" : "false", nEn ? 1 : 0,
        (unsigned)nSh, (unsigned)nSm, (unsigned)nEh, (unsigned)nEm,
        isNightDimEfektifAktif() ? 1 : 0, (unsigned long)getAutoModeCycleSeconds(),
        (int)getAudioStatusMode(), (int)getAudioActiveFolder(), (int)getAudioActiveTrack(),
        (int)PrmAudio.vol, (int)(PrmAudio.eq <= 5 ? PrmAudio.eq : 0),
        isAudioPaused() ? 1 : 0, isAudioLooping() ? 1 : 0,
        isRelayOn() ? 1 : 0, isJumatQoriActiveNow() ? 1 : 0, sHijri, sJawa);
  }

  static const char *const pNames[] = {
      "Imsak", "Subuh", "Terbit", "Dhuha", "Dzuhur", "Ashar", "Maghrib", "Isya"};
  for (int i = 0; i < 8 && pos > 0 && pos < (int)cap; ++i) {
    const float jamEff = getWaktuSholatEfektif((uint8_t)i);
    const float jamAman = (isfinite(jamEff) && jamEff >= 0.0f) ? jamEff : 0.0f;
    const uint32_t scaled = (uint32_t)lroundf(jamAman * 10000.0f);
    pos += snprintf(
        buf + pos, cap - (size_t)pos,
        "%s{\"n\":\"%s\",\"t\":%lu.%04lu}",
        (i == 0) ? "" : ",", pNames[i],
        (unsigned long)(scaled / 10000UL), (unsigned long)(scaled % 10000UL));
  }
  if (pos > 0 && pos + 2 < (int)cap) {
    buf[pos++] = ']';
    buf[pos++] = '}';
    buf[pos] = '\0';
  }
  kirimJsonStr(200, buf);
  free(buf);
}

void handleOTAUpdate() {
  esp_task_wdt_reset();
  HTTPUpload &upload = serverHTTP.upload();
  if (upload.status == UPLOAD_FILE_START) {
    gHttpOtaRejectedLicense = !licenseManager.isActivated();
    gHttpOtaErr = "";
    if (gHttpOtaRejectedLicense) {
      gHttpOtaDecoder.abort();
#if CORE_DEBUG_LEVEL > 0
      Serial.println("[OTA] No license");
#endif
      return;
    }
#if CORE_DEBUG_LEVEL > 0
    Serial.printf("[OTA] Start: %s\n", upload.filename.c_str());
#endif
    gHttpOtaLastPct = 0;
    drawOtaProgressScreen(0, "MENERIMA");
    gHttpOtaDecoder.begin(getActivePcbType(), gHttpOtaErr);
  } else if (upload.status == UPLOAD_FILE_WRITE) {
    if (gHttpOtaRejectedLicense || gHttpOtaDecoder.hasFailed()) return;
    if (!gHttpOtaDecoder.write(upload.buf, upload.currentSize, gHttpOtaErr)) {
      drawImmediateStatusScreen("OTA GAGAL", "CEK PAKET");
#if CORE_DEBUG_LEVEL > 0
      Serial.printf("[OTA] Err: %s\n", gHttpOtaErr.c_str());
#endif
    } else {
      uint8_t pct = gHttpOtaDecoder.progressPercent();
      if (pct >= 100) pct = 99; // Tahan 99% sampai verifikasi ECDSA & SHA-256 lulus
      if (pct != gHttpOtaLastPct) {
        gHttpOtaLastPct = pct;
        drawOtaProgressScreen(pct, pct >= 99 ? "VERIFIKASI" : "MENGUNDUH");
      }
    }
  } else if (upload.status == UPLOAD_FILE_END) {
    if (gHttpOtaRejectedLicense || gHttpOtaDecoder.hasFailed()) return;
    drawOtaProgressScreen(99, "VERIFIKASI");
    if (gHttpOtaDecoder.finalize(gHttpOtaErr)) {
      drawOtaProgressScreen(100, "SELESAI!");
#if CORE_DEBUG_LEVEL > 0
      Serial.printf("[OTA] OK %s %uB\n",
                    gHttpOtaDecoder.versionString().c_str(),
                    (unsigned)gHttpOtaDecoder.payloadSize());
#endif
    } else {
      drawImmediateStatusScreen("OTA GAGAL", "VERIFIKASI ERR");
#if CORE_DEBUG_LEVEL > 0
      Serial.printf("[OTA] Fin err: %s\n", gHttpOtaErr.c_str());
#endif
    }
  } else if (upload.status == UPLOAD_FILE_ABORTED) {
    gHttpOtaDecoder.abort();
    gHttpOtaErr = "Unggahan OTA dibatalkan sebelum selesai";
    drawImmediateStatusScreen("OTA BATAL", "TERPUTUS");
  }
}

void handleOTADone() {
  if (gHttpOtaRejectedLicense) {
    gHttpOtaDecoder.abort();
    kirimJsonStr(403, "{\"error\":\"Device Not Licensed\"}");
    return;
  }
  if (gHttpOtaDecoder.hasFailed() || gHttpOtaErr.length() > 0) {
    String err = gHttpOtaErr.length() > 0 ? gHttpOtaErr : "Paket OTA tidak valid";
    gHttpOtaDecoder.abort();
    drawImmediateStatusScreen("OTA GAGAL", "COBA LAGI");
    serverHTTP.send(400, "text/plain", err);
    return;
  }
  saveLastModeBeforeRestart(gpioSwitch.initialMode());
  // Kirim 200 OK duluan agar aplikasi Android langsung menerima status sukses sebelum animasi layar & restart
  serverHTTP.send(200, "text/plain", "OK");
  delay(150);
  drawOtaSuccessScreen(gHttpOtaDecoder.versionString().c_str(), 5200);
  ESP.restart();
}

static void kirimHasilCloud(bool ok, const String &msg) {
  char buf[224];
  snprintf(buf, sizeof(buf), "{\"ok\":%s,\"message\":\"%s\"}", ok ? "true" : "false", msg.c_str());
  kirimJsonStr(ok ? 200 : 400, buf);
}

void handleGetAudio() {
  DynamicJsonDocument doc(4096);
  populateAudioJson(doc.to<JsonObject>());
  kirimJsonDoc(200, doc);
}

void handlePostAudio() {
  if (!requireActivatedDevice()) return;
  DynamicJsonDocument doc(4096);
  if (!bacaBodyJsonDoc(doc)) return;
  applyAudioJson(doc.as<JsonObjectConst>());

  EEPROM.put(1100, PrmAudio);
  saveAudioExtToEeprom(false);
  saveAudioFoldersToEeprom(false);
  EEPROM.commit();
  saveCustomAlarms();
  resetAudioSchedulerTriggers();
  sholatCal();
  saveJwsConfigToLittleFs();
  audioSetEq(PrmAudio.eq);
  delay(160);
  audioSetVolume(PrmAudio.vol);
  beepFeedback();
  kirimJsonStr(200, "{\"status\":\"ok\"}");
}

void handleManualPlay() {
  if (!requireActivatedDevice()) return;
  DynamicJsonDocument doc(256);
  if (!bacaBodyJsonDoc(doc)) return;
  const char *cmd = doc["cmd"] | "";
  if (cmd[0] != '\0') {
    static const struct { const char *name; uint8_t code; uint8_t param; } kPlayCmds[8] = {
        {"resume", 0, 0},   {"pause", 1, 0},   {"next", 2, 0}, {"prev", 3, 0},
        {"loop_on", 4, 1},  {"loop_off", 4, 0},{"mute", 5, 1}, {"unmute", 5, 0},
    };
    for (const auto &pc : kPlayCmds) {
      if (strcmp(cmd, pc.name) == 0) {
        audioControlLive(pc.code, pc.param);
        kirimJsonStr(200, "{\"status\":\"ok\"}");
        return;
      }
    }
  }
  const int eqVal = doc["eq"] | -1;
  if (eqVal >= 0) audioSetEq((uint8_t)constrain(eqVal, 0, 5));
  audioMulaiTrack(packAudioSlot((uint8_t)constrain(doc["folder"] | 0, 0, 99),
                                (uint8_t)constrain(doc["track"] | 1, 1, 255)),
                  AUDIO_MANUAL, 0, (uint8_t)constrain(doc["vol"] | 0, 0, 30),
                  (doc["loop"] | 0) != 0);
  kirimJsonStr(200, "{\"status\":\"playing\"}");
}

void handleManualStop() {
  audioHentikan(true);
  kirimJsonStr(200, "{\"status\":\"stopped\"}");
}

void handleSetVolume() {
  if (!requireActivatedDevice()) return;
  DynamicJsonDocument doc(256);
  if (!bacaBodyJsonDoc(doc)) return;
  bool simpan = false;
  const int eqVal = doc["eq"] | -1;
  if (eqVal >= 0) {
    audioSetEq((uint8_t)constrain(eqVal, 0, 5));
    simpan = true;
  }
  const int flgVal = doc["audio_flags"] | -1;
  if (flgVal >= 0) {
    PrmAudioExt.audio_flags = (uint8_t)constrain(flgVal, 0, 7);
    saveAudioExtToEeprom(false);
    simpan = true;
  }
  const int volVal = doc["vol"] | -1;
  if (volVal >= 0) {
    const uint8_t v = (uint8_t)constrain(volVal, 0, 30);
    audioSetVolume(v);
    if ((doc["temp"] | 0) == 0) {
      PrmAudio.vol = v;
      simpan = true;
    }
  }
  if (simpan) {
    EEPROM.put(1100, PrmAudio);
    EEPROM.commit();
  }
  kirimJsonStr(200, "{\"status\":\"ok\"}");
}

void handleManualRelay() {
  if (!requireActivatedDevice()) return;
  const String &body = serverHTTP.arg("plain");
  const bool on = (body.indexOf("false") >= 0) ? false : ((body.indexOf("true") >= 0) ? true : !isRelayOn());
  setRelayManual(on);
  kirimJsonStr(200, isRelayOn() ? "{\"status\":\"ok\",\"relay_on\":true}"
                                : "{\"status\":\"ok\",\"relay_on\":false}");
}

void handleGetCloudConfig() {
  String cloudUrl;
  bool autoOta = false;
  loadCloudConfig(cloudUrl, autoOta);

  char buf[256];
  snprintf(buf, sizeof(buf),
           "{\"cloud_url\":\"%s\",\"device_id\":\"%s\",\"auto_ota\":%d,\"sta_connected\":%s,\"version\":\"%s\",\"is_licensed\":%s,\"license_tier\":\"%s\"}",
           cloudUrl.c_str(), licenseManager.getDeviceId().c_str(), autoOta ? 1 : 0,
           (WiFi.status() == WL_CONNECTED) ? "true" : "false", FIRMWARE_VERSION,
           licenseManager.isActivated() ? "true" : "false", licenseManager.getTier().c_str());
  kirimJsonStr(200, buf);
}

void handlePostCloudConfig() {
  DynamicJsonDocument doc(384);
  if (!bacaBodyJsonDoc(doc)) return;
  JsonVariantConst vUrl = doc["cloud_url"];
  JsonVariantConst vAuto = doc["auto_ota"];
  const bool hasUrl = !vUrl.isNull();
  const bool hasAuto = !vAuto.isNull();
  saveCloudConfig(
      hasUrl ? String(vUrl | "") : String(""),
      hasAuto ? (vAuto.as<uint8_t>() == 1) : false,
      hasUrl,
      hasAuto);
  beepFeedback();
  kirimJsonStr(200, "{\"status\":\"ok\"}");
}

void handleCloudOtaTrigger() {
  String msg;
  bool ok = performCloudOta(msg);
  kirimHasilCloud(ok, msg);
  if (ok) {
    saveLastModeBeforeRestart(gpioSwitch.initialMode());
    delay(500);
    ESP.restart();
  }
}

void handleCloudSyncTrigger() {
  String msg;
  bool ok = syncWithCloudPortal(msg);
  kirimHasilCloud(ok, msg);
}

void handleCloudTasks() {
  if (gpioSwitch.initialMode() == JWS_MODE_STA) {
    handleWebSyncLoop();
  }
}

void setupWebServer() {
  if (gWebServerStarted) return;

  struct RuteHttp {
    const char *uri;
    HTTPMethod method;
    void (*fn)();
  };
  static const RuteHttp kRute[] = {
      {"/api/settings", HTTP_GET, handleGetSettings},
      {"/api/settings", HTTP_POST, handlePostSettings},
      {"/api/system", HTTP_POST, handlePostSystem},
      {"/api/info", HTTP_GET, handleGetInfo},
      {"/api/wifi/scan", HTTP_GET, handleScanWifi},
      {"/api/wifi/config", HTTP_POST, handlePostWifiConfig},
      {"/api/wifi/mode", HTTP_POST, handlePostWifiMode},
      {"/api/cloud", HTTP_GET, handleGetCloudConfig},
      {"/api/cloud", HTTP_POST, handlePostCloudConfig},
      {"/api/cloud/ota", HTTP_POST, handleCloudOtaTrigger},
      {"/api/cloud/sync", HTTP_POST, handleCloudSyncTrigger},
      {"/api/audio", HTTP_GET, handleGetAudio},
      {"/api/audio", HTTP_POST, handlePostAudio},
      {"/api/play", HTTP_POST, handleManualPlay},
      {"/api/stop", HTTP_POST, handleManualStop},
      {"/api/volume", HTTP_POST, handleSetVolume},
      {"/api/relay", HTTP_POST, handleManualRelay},
      {"/api/scan", HTTP_GET, handleScanWifi},
      {"/api/wifi", HTTP_POST, handlePostWifiConfig},
      {"/api/config", HTTP_GET, handleGetSettings},
      {"/api/config", HTTP_POST, handlePostSettings},
      {"/api/config/import", HTTP_POST, handlePostConfigImport},
      {"/api/activate", HTTP_POST, handleActivateDevice},
  };
  for (const auto &r : kRute) {
    serverHTTP.on(r.uri, r.method, r.fn);
  }
  serverHTTP.on("/api/ota", HTTP_POST, handleOTADone, handleOTAUpdate);

  serverHTTP.onNotFound([]() { kirimJsonStr(404, "{\"error\":\"Not Found\"}"); });

  serverHTTP.begin();
  gWebServerStarted = true;
#if CORE_DEBUG_LEVEL > 0
  Serial.println("HTTP Web Server started on port 80");
#endif
}

void handleWebServer() {
  if (gWebServerStarted) {
    serverHTTP.handleClient();
  }
}
