#include "web_sync.h"
#include "Bagian_Remot_Wifi.h"
#include "Definition.h"
#include "Tampilan.h"
#include "WebHandler.h"
#include "cloud_ca.h"
#include "config.h"
#include "jws_display.h"
#include "license_manager.h"
#include "ota_capsule.h"
#include "storage_manager.h"
#include <ArduinoJson.h>
#include <ESPmDNS.h>
#include <HTTPClient.h>
#include <Update.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <esp_sntp.h>
#include <esp_task_wdt.h>
#include <mbedtls/md.h>

static StaConnState gStaState = STA_DISABLED_NO_CREDS;
static uint32_t gStaStartedAt = 0;
static uint32_t gStaBootCycleAt = 0;
static uint32_t gLastSyncAt = 0;
static uint32_t gLastRetryAt = 0;
static bool gInitialSyncDone = false;
static bool gNtpStarted = false;
static uint32_t gNextNtpSyncAt = 0;
static constexpr uint32_t NTP_SYNC_INTERVAL_MS = 21600000UL; // 6 jam sekali saat STA online
static uint64_t gAppliedConfigVer = 0;
static bool gConfigVerLoaded = false;
static WifiCreds gStaCreds;
static WiFiClient gPlainClient;
static WiFiClientSecure gTlsClient;

// Baca payload HTTP ke JSON via helper tunggal agar ukuran kode ArduinoJson tetap ringkas
static DeserializationError parseHttpJson(HTTPClient &http, JsonDocument &doc) {
  String body = http.getString();
  return jwsParseJson(doc, body.c_str());
}

static bool beginHttpWithUrl(HTTPClient &http, const char *url, uint16_t timeoutMs = 5000) {
  http.setFollowRedirects(HTTPC_STRICT_FOLLOW_REDIRECTS);
  http.setReuse(true);
  http.setTimeout(timeoutMs);
  if (url && strncmp(url, "https://", 8) == 0) {
    gTlsClient.setCACert(kJwsCloudRootCa);
    return http.begin(gTlsClient, url);
  }
  return http.begin(gPlainClient, url ? url : "");
}

static bool streamOtaWithSha256(HTTPClient &http, int expectedSize, const String &expectedSha256, String &statusOut) {
  int contentLen = http.getSize();
  if (contentLen <= 0) contentLen = expectedSize;

  OtaCapsuleDecoder decoder;
  if (!decoder.begin(getActivePcbType(), statusOut)) {
    return false;
  }

  mbedtls_md_context_t shaCtx;
  mbedtls_md_init(&shaCtx);
  const bool checkSha = expectedSha256.length() == 64;
  if (checkSha) {
    mbedtls_md_setup(&shaCtx, mbedtls_md_info_from_type(MBEDTLS_MD_SHA256), 0);
    mbedtls_md_starts(&shaCtx);
  }

  WiFiClient *stream = http.getStreamPtr();
  uint8_t buf[1024];
  size_t totalRead = 0;
  uint32_t lastDataMs = millis();
  uint8_t lastPct = 0;
  drawOtaProgressScreen(0, "CLOUD OTA");

  while (http.connected() && (contentLen <= 0 || (int)totalRead < contentLen)) {
    esp_task_wdt_reset();
    size_t avail = stream->available();
    if (avail > 0) {
      size_t toRead = avail < sizeof(buf) ? avail : sizeof(buf);
      int readBytes = stream->readBytes(buf, toRead);
      if (readBytes > 0) {
        if (checkSha) {
          mbedtls_md_update(&shaCtx, buf, (size_t)readBytes);
        }
        if (!decoder.write(buf, (size_t)readBytes, statusOut)) {
          if (checkSha) mbedtls_md_free(&shaCtx);
          drawImmediateStatusScreen("CLOUD OTA", "GAGAL");
          return false;
        }
        totalRead += (size_t)readBytes;
        lastDataMs = millis();
        uint8_t pct = decoder.progressPercent();
        if (pct >= 100) pct = 99;
        if (pct != lastPct) {
          lastPct = pct;
          drawOtaProgressScreen(pct, pct >= 99 ? "VERIFIKASI" : "CLOUD OTA");
        }
      }
    } else {
      if ((millis() - lastDataMs) > 15000UL) break;
      delay(2);
    }
  }

  drawOtaProgressScreen(99, "VERIFIKASI");

  if (checkSha) {
    uint8_t digest[32];
    mbedtls_md_finish(&shaCtx, digest);
    mbedtls_md_free(&shaCtx);
    char hex[65];
    static const char kHex[] = "0123456789abcdef";
    for (int i = 0; i < 32; ++i) {
      hex[i * 2] = kHex[digest[i] >> 4];
      hex[i * 2 + 1] = kHex[digest[i] & 0x0F];
    }
    hex[64] = '\0';
    if (strcasecmp(hex, expectedSha256.c_str()) != 0) {
      decoder.abort();
      statusOut = "SHA-256 paket OTA tidak cocok";
      return false;
    }
  }

  if (contentLen > 0 && totalRead != (size_t)contentLen) {
    decoder.abort();
    statusOut = "Unduhan paket OTA terputus";
    return false;
  }
  return decoder.finalize(statusOut);
}

bool performCloudOta(String &statusOut) {
  if (WiFi.status() != WL_CONNECTED) {
    statusOut = "WiFi STA belum terhubung ke router internet";
    return false;
  }
  String cloudUrl;
  bool autoOta = false;
  loadCloudConfig(cloudUrl, autoOta);
  if (cloudUrl.length() == 0) {
    statusOut = "URL Portal Web belum diatur";
    return false;
  }

  const String devId = licenseManager.getDeviceId();
  uint8_t pcb = getActivePcbType();
  if (pcb < 1 || pcb > 4) pcb = 0; // Mode Custom GPIO memakai rilis universal

  // Coba endpoint /api/firmware/check (sesuai Blueprint Lisensi/RBAC), fallback ke /api/public/firmware/latest
  HTTPClient http;
  int code = -1;
  DynamicJsonDocument doc(768);
  DeserializationError err = DeserializationError::EmptyInput;

  const String devProof = LicenseManager::computeDeviceSyncProof(devId);
  char urlBuf[256];
  for (int u = 0; u < 2 && code != 200; ++u) {
    esp_task_wdt_reset();
    if (u == 0) {
      snprintf(urlBuf, sizeof(urlBuf), "%s/api/firmware/check?device_id=%s&current_version=%d&pcb=%u",
               cloudUrl.c_str(), devId.c_str(), FIRMWARE_VERSION_CODE, (unsigned)pcb);
    } else {
      snprintf(urlBuf, sizeof(urlBuf), "%s/api/public/firmware/latest?pcb=%u&device_id=%s",
               cloudUrl.c_str(), (unsigned)pcb, devId.c_str());
    }
    if (!beginHttpWithUrl(http, urlBuf, 10000)) {
      if (u == 1) {
        statusOut = "Gagal koneksi ke URL portal";
        return false;
      }
      continue;
    }
    http.addHeader("X-JWS-Proof", devProof);
    code = http.GET();
    if (code == 200) {
      err = parseHttpJson(http, doc);
    }
    http.end();
  }
  if (code != 200) {
    char sBuf[48];
    snprintf(sBuf, sizeof(sBuf), "Gagal cek versi (HTTP %d)", code);
    statusOut = sBuf;
    return false;
  }

  if (err) {
    statusOut = "Respons manifest tidak valid";
    return false;
  }

  const char *remoteVer = doc["version"] | "";
  const char *binUrl = doc["url"] | "";
  const char *expectedSha = doc["sha256"] | "";
  int expectedSize = doc["size"] | 0;

  if (strcmp(remoteVer, FIRMWARE_VERSION) == 0 || binUrl[0] == '\0') {
    statusOut = "Firmware sudah versi terbaru";
    return false;
  }

  HTTPClient dlHttp;
  if (!beginHttpWithUrl(dlHttp, binUrl, 15000)) {
    statusOut = "Gagal membuka URL download .bin";
    return false;
  }
  esp_task_wdt_reset();
  int dlCode = dlHttp.GET();
  if (dlCode != 200) {
    char sBuf[40];
    snprintf(sBuf, sizeof(sBuf), "Download gagal (HTTP %d)", dlCode);
    statusOut = sBuf;
    dlHttp.end();
    return false;
  }

  const bool ok = streamOtaWithSha256(dlHttp, expectedSize, expectedSha, statusOut);
  dlHttp.end();
  if (!ok) {
    drawImmediateStatusScreen("CLOUD OTA", "GAGAL");
    return false;
  }

  drawOtaSuccessScreen(remoteVer, 4500);
  statusOut = "Update berhasil, restart...";
  return true;
}

static void terapkanStatusLisensiJson(JsonObjectConst licObj) {
  if (licObj.isNull()) return;
  bool revoked = licObj["revoked"] | false;
  bool licensed = licObj["licensed"] | false;
  const char *actPtr = licObj["activationCode"] | "";
  if (revoked) {
    if (licenseManager.isActivated()) {
      licenseManager.revoke();
    }
  } else if (licensed && actPtr[0] != '\0' && !licenseManager.isActivated()) {
    if (licenseManager.activateWithCode(actPtr)) {
      setLedStatusBanner("LISENSI AKTIF - TERIMA KASIH", 4000, false);
    }
  }
}

bool syncWithCloudPortal(String &statusOut) {
  if (WiFi.status() != WL_CONNECTED) {
    statusOut = "STA offline";
    return false;
  }
  String cloudUrl;
  bool autoOta = false;
  loadCloudConfig(cloudUrl, autoOta);
  if (cloudUrl.length() == 0) {
    statusOut = "Cloud URL kosong";
    return false;
  }

  if (!gConfigVerLoaded) {
    gAppliedConfigVer = getAppliedConfigVer();
    gConfigVerLoaded = true;
  }

  // POST /api/public/device/sync sekaligus membawa bukti device & menerima objek license zero-touch
  HTTPClient http;
  char syncUrl[176];
  snprintf(syncUrl, sizeof(syncUrl), "%s/api/public/device/sync", cloudUrl.c_str());
  if (!beginHttpWithUrl(http, syncUrl, 5000)) {
    statusOut = "Gagal koneksi sync";
    return false;
  }
  http.addHeader("Content-Type", "application/json");
  http.addHeader("X-JWS-Proof", LicenseManager::computeDeviceSyncProof(licenseManager.getDeviceId()));

  int code = -1;
  {
    // Rakit payload telemetri lewat snprintf agar hemat Flash & tanpa alokasi DynamicJsonDocument 2 KB
    const size_t cap = 1536;
    char *bodyBuf = (char *)malloc(cap);
    if (!bodyBuf) {
      http.end();
      statusOut = "Memori penuh";
      return false;
    }
    String masjid = bacaEEPROMString(550, 69);
    String teksJumat = bacaEEPROMString(710, 69);
    String teksKas = bacaEEPROMString(1520, 139);
    char sName[76], sMasjid[76], sJumat[76], sKas[148], sLat[16], sLon[16], sTz[16], sJp[148];
    salinAmanJson(sMasjid, sizeof(sMasjid), masjid.c_str());
    salinAmanJson(sName, sizeof(sName), masjid.length() > 0 ? masjid.c_str() : "JWS Al-JANNAH");
    salinAmanJson(sJumat, sizeof(sJumat), teksJumat.c_str());
    salinAmanJson(sKas, sizeof(sKas), teksKas.c_str());
    formatDesimal4(Prm.latitude, sLat, sizeof(sLat));
    formatDesimal4(Prm.longitude, sLon, sizeof(sLon));
    formatDesimal4(Prm.zonawaktu, sTz, sizeof(sTz));
    int pos = snprintf(
        bodyBuf, cap,
        "{\"deviceId\":\"%s\",\"name\":\"%s\",\"firmwareVersion\":\"%s\",\"firmwareVersionCode\":%d,"
        "\"hardwareVariant\":\"%s\",\"pcbType\":%u,\"ipAddress\":\"%s\",\"mode\":\"STA\","
        "\"isLicensed\":%s,\"licenseTier\":\"%s\",\"licenseEpoch\":%lu,"
        "\"panelWidth\":%u,\"panelHeight\":%u,\"panelCols\":%u,\"panelRows\":%u,"
        "\"updatedBy\":\"esp32\",\"ackConfigVersion\":%llu,\"settingsSnapshot\":{"
        "\"kecerahan\":%u,\"display_mode\":%u,\"iqom1\":%u,\"iqom4\":%u,\"iqom5\":%u,\"iqom6\":%u,\"iqom7\":%u,"
        "\"latitude\":%s,\"longitude\":%s,\"zonawaktu\":%s,\"n_masjid\":\"%s\",\"teks_jumat\":\"%s\",\"teks_kas\":\"%s\"",
        licenseManager.getDeviceId().c_str(), sName, FIRMWARE_VERSION, FIRMWARE_VERSION_CODE,
        HARDWARE_VARIANT, (unsigned)getActivePcbType(), WiFi.localIP().toString().c_str(),
        licenseManager.isActivated() ? "true" : "false", licenseManager.getTier().c_str(),
        (unsigned long)licenseManager.getLicenseEpoch(),
        (unsigned)cfg_panel_width, (unsigned)cfg_panel_height,
        (unsigned)cfg_panel_cols, (unsigned)cfg_panel_rows,
        (unsigned long long)gAppliedConfigVer,
        (unsigned)Prm.kecerahan, (unsigned)getDisplayMode(),
        (unsigned)Iqomah[1], (unsigned)Iqomah[4], (unsigned)Iqomah[5],
        (unsigned)Iqomah[6], (unsigned)Iqomah[7],
        sLat, sLon, sTz, sMasjid, sJumat, sKas);
    static const char *const kJumatKeys[5] = {
        "jumat_legi", "jumat_pahing", "jumat_pon", "jumat_wage", "jumat_kliwon"};
    for (uint8_t i = 0; i < 5 && pos > 0 && pos < (int)cap; i++) {
      salinAmanJson(sJp, sizeof(sJp), getJumatPasaranText(i));
      pos += snprintf(bodyBuf + pos, cap - (size_t)pos, ",\"%s\":\"%s\"", kJumatKeys[i], sJp);
    }
    if (pos > 0 && pos + 3 < (int)cap) {
      bodyBuf[pos++] = '}';
      bodyBuf[pos++] = '}';
      bodyBuf[pos] = '\0';
    }
    esp_task_wdt_reset();
    code = http.POST((uint8_t *)bodyBuf, (size_t)pos);
    free(bodyBuf);
  }
  if (code != 200) {
    char sBuf[28];
    snprintf(sBuf, sizeof(sBuf), "Sync HTTP %d", code);
    statusOut = sBuf;
    http.end();
    return false;
  }

  DynamicJsonDocument resp(3072);
  DeserializationError err = parseHttpJson(http, resp);
  http.end();
  if (err) {
    statusOut = "Payload sync tidak valid";
    return false;
  }

  // Perbarui status aktivasi/pencabutan lisensi sekaligus dari respons sync tunggal
  JsonObjectConst licObj = resp["license"];
  if (!licObj.isNull()) {
    terapkanStatusLisensiJson(licObj);
  }

  // Terapkan konfigurasi dari Web Server (termasuk hardware/panel/pinout bila ada & valid)
  bool hwRestartPending = false;
  JsonObjectConst pending = resp["pendingConfig"];
  if (!pending.isNull()) {
    uint64_t incomingVer = pending["configVersion"].as<uint64_t>();
    if (pending.size() > 0 && (incomingVer == 0 || incomingVer != gAppliedConfigVer)) {
      if (applyJsonSettingsPatch(pending, true, true, hwRestartPending)) {
        if (incomingVer > 0) {
          gAppliedConfigVer = incomingVer;
          saveAppliedConfigVer(incomingVer);
        }
        if (licenseManager.isActivated()) {
          setLedStatusBanner("CONFIG UPDATED", 3500, false);
        }
#if CORE_DEBUG_LEVEL > 0
        Serial.println("Sync cfg OK");
#endif
      }
    }
  }

  const bool shouldUpdate = resp["shouldUpdateFirmware"] | false;
  statusOut = "Tersinkron ke cloud";

  if (shouldUpdate && autoOta) {
    String otaMsg;
    if (performCloudOta(otaMsg)) {
      delay(400);
      ESP.restart();
    }
  }
  if (hwRestartPending) {
    saveLastModeBeforeRestart(JWS_MODE_STA);
    delay(400);
    ESP.restart();
  }
  return true;
}

void initWifiStaMode(const WifiCreds &creds) {
  gStaCreds = creds;
  WiFi.disconnect(true, true);

  if (!creds.hasStaCreds || creds.staSsid.length() == 0) {
    WiFi.mode(WIFI_OFF);
    gStaState = STA_DISABLED_NO_CREDS;
#if CORE_DEBUG_LEVEL > 0
    Serial.println("STA: NO CREDS");
#endif
    setLedStatusBanner("NO WIFI CREDS", 6000, false);
    return;
  }

  WiFi.persistent(false);
  WiFi.mode(WIFI_STA);
  WiFi.begin(creds.staSsid.c_str(), creds.staPassword.c_str());
  gStaState = STA_CONNECTING;
  gStaStartedAt = millis();
  gStaBootCycleAt = gStaStartedAt;
  gInitialSyncDone = false;
#if CORE_DEBUG_LEVEL > 0
  Serial.printf("STA->%s\n", creds.staSsid.c_str());
#endif
  setLedStatusBanner("CONNECTING WIFI...", 0, true);
}

StaConnState getStaConnState() {
  return gStaState;
}

static void mulaiSinkronNtp(uint32_t nowMs) {
  if (!gNtpStarted) {
    sntp_setoperatingmode(SNTP_OPMODE_POLL);
    sntp_setservername(0, (char *)"pool.ntp.org");
    sntp_setservername(1, (char *)"time.google.com");
    sntp_setservername(2, (char *)"id.pool.ntp.org");
    sntp_init();
    gNtpStarted = true;
  }
  gNextNtpSyncAt = nowMs;
}

static void prosesSinkronNtpNonBlokir(uint32_t nowMs) {
  if (!gNtpStarted || (int32_t)(nowMs - gNextNtpSyncAt) < 0) return;
  static uint32_t lastPollMs = 0;
  if ((nowMs - lastPollMs) < 2000UL) return;
  lastPollMs = nowMs;

  const time_t epoch = time(nullptr);
  if (epoch < 1704067200L) return; // Tunggu SNTP menerima waktu >= 2024-01-01 UTC
  const float tz = (isfinite(Prm.zonawaktu) && Prm.zonawaktu >= -12.0f && Prm.zonawaktu <= 14.0f)
                       ? Prm.zonawaktu
                       : 7.0f;
  const int32_t tzOff = (int32_t)lroundf(tz * 3600.0f);
  const uint32_t sec2000 = (uint32_t)((int64_t)(epoch - (time_t)c_UnixEpoch32) + tzOff);
  const RtcDateTime ntpDt(sec2000);
  if (ntpDt.IsValid() && ntpDt.Year() >= 2024 && ntpDt.Year() <= 2099) {
    const uint32_t curSec = now.TotalSeconds();
    const uint32_t selisih = (sec2000 >= curSec) ? (sec2000 - curSec) : (curSec - sec2000);
    if (now.Year() < 2024 || selisih >= 2UL) {
      simpanWaktuKeRtc(ntpDt);
    }
    gNextNtpSyncAt = nowMs + NTP_SYNC_INTERVAL_MS;
  }
}

void handleWebSyncLoop() {
  if (gStaState == STA_DISABLED_NO_CREDS) return;

  const uint32_t nowMs = millis();

  if (gStaState == STA_CONNECTING) {
    if (WiFi.status() == WL_CONNECTED) {
      gStaState = STA_ONLINE;
      if (!gStaCreds.staVerifiedOk) {
        gStaCreds.staVerifiedOk = true;
        saveStaModeFlags(true, true, false, true);
      }
#if CORE_DEBUG_LEVEL > 0
      Serial.println("STA IP:" + WiFi.localIP().toString());
#endif
      if (MDNS.begin("jws")) {
        MDNS.addService("http", "tcp", 80);
      }
      server.begin();
      setupWebServer();
      setLedStatusBanner("ONLINE - READY " + WiFi.localIP().toString(), 4000, false);
      mulaiSinkronNtp(nowMs);
      gLastSyncAt = nowMs;
      String msg;
      syncWithCloudPortal(msg);
      gInitialSyncDone = true;
      return;
    }

    if ((nowMs - gStaStartedAt) >= STA_CONNECT_TIMEOUT_MS) {
      gStaState = STA_FAILED;
      gLastRetryAt = nowMs;
      WiFi.disconnect(true);
#if CORE_DEBUG_LEVEL > 0
      Serial.println("STA timeout");
#endif
      setLedStatusBanner("WIFI FAILED", 5000, false);
    }
    return;
  }

  if (gStaState == STA_FAILED) {
    // Jika kredensial STA baru gagal tersambung > 45 detik, kembali otomatis ke Mode AP agar tidak terkunci
    if (!gStaCreds.staVerifiedOk && (nowMs - gStaBootCycleAt) >= 45000UL) {
#if CORE_DEBUG_LEVEL > 0
      Serial.println("STA->AP");
#endif
      drawImmediateStatusScreen("WIFI GAGAL", "KEMBALI MODE AP");
      saveStaModeFlags(false, false, true, true);
      delay(500);
      ESP.restart();
    }
    if ((nowMs - gLastRetryAt) >= 30000UL && gStaCreds.staSsid.length() > 0) {
      WiFi.begin(gStaCreds.staSsid.c_str(), gStaCreds.staPassword.c_str());
      gStaState = STA_CONNECTING;
      gStaStartedAt = nowMs;
    }
    return;
  }

  if (gStaState == STA_ONLINE) {
    if (WiFi.status() != WL_CONNECTED) {
      gStaState = STA_CONNECTING;
      gStaStartedAt = nowMs;
      setLedStatusBanner("CONNECTING WIFI...", 0, true);
      return;
    }
    prosesSinkronNtpNonBlokir(nowMs);
    const uint32_t interval = licenseManager.isActivated() ? STA_SYNC_INTERVAL_MS : STA_UNLICENSED_POLL_MS;
    if (!gInitialSyncDone || (nowMs - gLastSyncAt) >= interval) {
      gInitialSyncDone = true;
      gLastSyncAt = nowMs;
      String msg;
      syncWithCloudPortal(msg);
    }
  }
}
