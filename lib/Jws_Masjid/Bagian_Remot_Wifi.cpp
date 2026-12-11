#include "Arduino.h"
#include <Bagian_Remot_Wifi.h>
#include <Definition.h>
#include "license_manager.h"
#include "jws_display.h"
#include "storage_manager.h"
#include "Tampilan.h"

// Koneksi Remot

char CH_Prm[255];
extern bool screen_off;
static void tulisPrmKeEeprom();
void SerialWifi() {
  if (!client.connected()) {
    client = server.available();
    if (client) client.setTimeout(200); // Batas waktu singkat agar pemrosesan perintah cepat
    return;
  }

  if (!client.available()) return;

  String cmd = client.readStringUntil('\n');
  cmd.trim();
  if (cmd.length() == 0) return;

  // Izinkan tes beep diagnostik (ZBB) walau unit belum diaktivasi
  if (!licenseManager.isActivated() && !cmd.startsWith("ZBB")) {
    client.println("ERR:UNLICENSED");
    return;
  }

#if CORE_DEBUG_LEVEL > 0
  // Keluaran debug perintah socket
  Serial.print("Socket Cmd: ");
  Serial.println(cmd);
#endif

  bool solved = false;

  // 1. Tangani Perintah Deskriptif ber-pemisah '|' memakai token in-place
  if (strchr(cmd.c_str(), '|') != nullptr) {
    snprintf(CH_Prm, sizeof(CH_Prm), "%s", cmd.c_str());
    const char *tok[15];
    int tokenCount = 0;
    char *p = CH_Prm;
    tok[tokenCount++] = p;
    while (tokenCount < 15) {
      char *sep = strchr(p, '|');
      if (!sep) break;
      *sep = '\0';
      p = sep + 1;
      tok[tokenCount++] = p;
    }

    const char *action = tok[0];
    auto tokInt = [](const char *s) -> long { return strtol(s, nullptr, 10); };
    auto tokU8 = [&](int i, int lo, int hi) -> uint8_t {
      return (uint8_t)constrain((int)tokInt(tok[i]), lo, hi);
    };
    bool perluSimpanPermanen = true;

    if (strcmp(action, "VOL") == 0 && tokenCount >= 2) {
        solved = true;
        const uint8_t v = tokU8(1, 0, 30);
        audioSetVolume(v);
        if (tokenCount >= 3 && strcmp(tok[2], "TMP") == 0) perluSimpanPermanen = false;
        else PrmAudio.vol = v;
    } else if (strcmp(action, "YEQ") == 0 && tokenCount >= 2) {
        solved = true;
        audioSetEq(tokU8(1, 0, 5));
    } else if (strcmp(action, "YMP") == 0 && tokenCount >= 2) {
        solved = true;
        audioMulaiTrack(packAudioSlot((tokenCount >= 5) ? tokU8(4, 0, 99) : 0, tokU8(1, 1, 255)),
                        AUDIO_MANUAL, 0, (tokenCount >= 3) ? tokU8(2, 0, 30) : 0,
                        (tokenCount >= 4) && (tokInt(tok[3]) != 0));
        perluSimpanPermanen = false;
    } else if (strcmp(action, "YPA") == 0 && tokenCount >= 2) {
        solved = true;
        audioControlLive(tokU8(1, 0, 5), (tokenCount >= 3) ? (uint8_t)tokInt(tok[2]) : 0);
        perluSimpanPermanen = false;
    } else if (strcmp(action, "YNM") == 0 && tokenCount >= 6) {
        solved = true;
        simpanJadwalMalamEeprom(tokInt(tok[1]) == 1, tokU8(2, 0, 23), tokU8(3, 0, 59),
                                tokU8(4, 0, 23), tokU8(5, 0, 59));
    } else if (strcmp(action, "YAD") == 0 && tokenCount >= 2) {
        solved = true;
        const uint32_t autoSec = (uint32_t)constrain(tokInt(tok[1]), 3L, 86400L);
        setAutoModeCycleSeconds(autoSec);
        EEPROM.put(976, autoSec);
        EEPROM.write(980, 0xA6);
    } else if (strcmp(action, "YJQ") == 0 && tokenCount >= 11) {
        solved = true;
        static const struct { uint8_t AudioExtConfig::*ptr; uint8_t lo; uint8_t hi; } kYjq[10] = {
            {&AudioExtConfig::jf_mode, 0, 2},     {&AudioExtConfig::jf_trk, 1, 255},
            {&AudioExtConfig::jf_trk_end, 0, 255},{&AudioExtConfig::jf_lead, 1, 120},
            {&AudioExtConfig::jf_fix_h, 0, 23},   {&AudioExtConfig::jf_fix_m, 0, 59},
            {&AudioExtConfig::jf_stop_h, 0, 23},  {&AudioExtConfig::jf_stop_m, 0, 59},
            {&AudioExtConfig::jf_fix_adhan, 0, 1},{&AudioExtConfig::jf_loop, 0, 1},
        };
        for (int k = 0; k < 10; k++) PrmAudioExt.*(kYjq[k].ptr) = tokU8(k + 1, kYjq[k].lo, kYjq[k].hi);
        if (tokenCount >= 12) PrmAudio.jf_vol = tokU8(11, 0, 30);
        if (tokenCount >= 13) {
          PrmAudioFld.jf_fld = tokU8(12, 0, 99);
          saveAudioFoldersToEeprom(false);
        }
        saveAudioExtToEeprom(false);
        resetJumatManualStop();
    } else if (strcmp(action, "YTW") == 0) {
        solved = true;
        if (tokenCount >= 2 && strcmp(tok[1], "RST") == 0) {
            setDefaultTemaWarna();
            saveTemaWarnaToEeprom(false);
        } else if (tokenCount >= 5) {
            int sIdx = -1, eIdx = -1;
            if (strcmp(tok[1], "ALL") == 0) { sIdx = 0; eIdx = JUMLAH_WARNA_TEMA - 1; }
            else if (strcmp(tok[1], "ICN") == 0) { sIdx = WARNA_BMP_KIRI; eIdx = JUMLAH_WARNA_TEMA - 1; }
            else {
                const int idx = tokInt(tok[1]);
                if (idx >= 0 && idx < JUMLAH_WARNA_TEMA) sIdx = eIdx = idx;
            }
            if (sIdx >= 0) {
                const uint8_t m = tokU8(2, 0, 2);
                const uint16_t c = (uint16_t)tokInt(tok[3]);
                const uint16_t d = (uint16_t)constrain((int)tokInt(tok[4]), 10, 10000);
                for (int k = sIdx; k <= eIdx; k++) gTemaWarna.el[k] = {m, c, d, 0};
                saveTemaWarnaToEeprom(false);
            }
        }
    }

    if (solved) {
      if (perluSimpanPermanen) {
        tulisPrmKeEeprom();
        EEPROM.put(1100, PrmAudio);
        EEPROM.commit();
        SavePrm();
        saveJwsConfigToLittleFs();
        if (Prm.buzzer != 0) picuBeepBuzzer(1, 80);
      }
      client.println("OK");
    }
  }

  // 2. Cadangan perintah TCP ringkas berawalan huruf (Y, Z)
  if (!solved) {
      strcpy(CH_Prm, cmd.c_str());
      char bchar = CH_Prm[0];
      if (bchar == 'Y' || bchar == 'Z') {
          OpenCon();
          client.println("OK_LEGACY");
      } else {
          client.println("UNKNOWN");
      }
  }
}

void OpenCon() {
  uint16_t eeadd = 0;
  uint8_t eeput = 0;
  bool perluSimpanLittleFs = false;
  bool perluMuatUlangPrm = false;
  if (CH_Prm[0] == 'Y') {
    const char c1 = CH_Prm[1], c2 = CH_Prm[2];
    const char *arg = CH_Prm + 3;
    // Peta ringkas perintah TCP Y** -> offset EEPROM & tipe (1=float, 2=uint8)
    struct PetaY {
      char tag[3];
      uint16_t addr;
      uint8_t typ;
    };
    static const PetaY kPetaY[] = {
        {"LA", 1, 1},   {"LO", 5, 1},   {"AL", 9, 1},   {"TZ", 13, 1},
        {"BL", 17, 2},  {"IH", 18, 2},  {"CH", 19, 2},  {"BZ", 20, 2},
        {"S1", 21, 2},  {"S2", 22, 2},  {"SO", 23, 2},  {"SM", 24, 2},
        {"JP", 25, 2},  {"I1", 26, 2},
        {"I4", 27, 2},  {"I5", 28, 2},  {"I6", 29, 2},  {"I7", 30, 2},
        {"K1", 31, 2},  {"K4", 32, 2},  {"K5", 33, 2},  {"K6", 34, 2},
        {"K7", 35, 2},  {"SL", 66, 2},  {"SJ", 99, 2},  {"MT", 96, 1},
    };
    for (const auto &it : kPetaY) {
      if (it.tag[0] == c1 && it.tag[1] == c2) {
        eeadd = it.addr;
        eeput = it.typ;
        break;
      }
    }
    if (c1 == 'M' && c2 == 'D') {
      uint8_t mode = (uint8_t)constrain((int)strtol(arg, nullptr, 10), 0, 11);
      EEPROM.put(966, mode);
      EEPROM.commit();
      setDisplayMode(mode);
      saveJwsConfigToLittleFs();
    } else if (c1 == 'M' && c2 == 'P') {
      audioMulaiTrack((uint8_t)constrain((int)strtol(arg, nullptr, 10), 1, 255), AUDIO_MANUAL);
    } else if (c1 == 'M' && c2 == 'S') {
      audioHentikan(true);
    } else if (c1 == 'R' && c2 == 'L') {
      setRelayManual(strtol(arg, nullptr, 10) != 0);
    }

    if (eeput == 1) {
      EEPROM.put(eeadd, (float)strtod(arg, nullptr));
      perluSimpanLittleFs = true;
      perluMuatUlangPrm = true;
    } else if (eeput == 2) {
      EEPROM.put(eeadd, (uint8_t)strtol(arg, nullptr, 10));
      perluSimpanLittleFs = true;
      perluMuatUlangPrm = true;
    }
    if (perluMuatUlangPrm) EEPROM.commit();
  }

  else if (CH_Prm[0] == 'Z' and CH_Prm[1] == 'D' and CH_Prm[2] == 'T') {
    if (strlen(CH_Prm) >= 15) {
      auto p2 = [](const char *s) -> uint8_t {
        return (uint8_t)((s[0] - '0') * 10 + (s[1] - '0'));
      };
      const RtcDateTime dtSet(
          p2(CH_Prm + 7), p2(CH_Prm + 5), p2(CH_Prm + 3),
          p2(CH_Prm + 9), p2(CH_Prm + 11), p2(CH_Prm + 13));
      simpanWaktuKeRtc(dtSet);
      update_All_data();
    }
  } else if (CH_Prm[0] == 'Z' and CH_Prm[1] == 'B' and CH_Prm[2] == 'B') {
    int count = (CH_Prm[3] >= '1' && CH_Prm[3] <= '9') ? (CH_Prm[3] - '0') : 1;
    picuBeepBuzzer((uint8_t)count, 100, 150);
  } else if (CH_Prm[0] == 'Z' and CH_Prm[1] == 'R' and CH_Prm[2] == 'B') {
    ESP.restart();
  } else if (CH_Prm[0] == 'Z' and CH_Prm[1] == 'A' and CH_Prm[2] == 'P') {
    saveStaModeFlags(false, false, true, false);
    drawImmediateStatusScreen("KE MODE AP...", "RESTARTING...");
    delay(250);
    ESP.restart();
  } else if (CH_Prm[0] == 'Z' and CH_Prm[1] == 'S' and CH_Prm[2] == 'T') {
    WifiCreds wc;
    loadWifiCreds(wc);
    if (wc.hasStaCreds && wc.staSsid.length() > 0) {
      saveStaModeFlags(true, wc.staVerifiedOk, true, false);
      drawImmediateStatusScreen("KE MODE STA...", "RESTARTING...");
      delay(250);
      ESP.restart();
    }
  } else if (CH_Prm[0] == 'Z' and CH_Prm[1] == 'P' and CH_Prm[2] == 'O') {
    screen_off = !screen_off;
  }
  if (perluMuatUlangPrm) {
    SavePrm();
  }
  if (perluSimpanLittleFs) {
    saveJwsConfigToLittleFs();
  }

  const bool adalahTesBeep = (CH_Prm[0] == 'Z' && CH_Prm[1] == 'B' && CH_Prm[2] == 'B');
  if (Prm.buzzer == 1 && !adalahTesBeep) {
    picuBeepBuzzer(1, 80);
  }
} // Akhir fungsi OpenCon

void EEPROMWritefloat(int ee, float vl) {
  byte *p = (byte *)(void *)&vl;
  for (int i = 0; i < sizeof(vl); i++)
    EEPROM.write(ee++, *p++);
}

float EEPROMReadfloat(int ee) {
  float value = 0.0;
  byte *p = (byte *)(void *)&value;
  for (int i = 0; i < sizeof(value); i++)
    *p++ = EEPROM.read(ee++);
  return value;
}

uint8_t EEPROMReadint(int ee) {
  uint8_t vl = 0.0;
  byte *p = (byte *)(void *)&vl;
  for (int i = 0; i < sizeof(vl); i++)
    *p++ = EEPROM.read(ee++);
  return vl;
}

String bacaEEPROMString(int addr, int length) {
  String s;
  for (int i = 0; i < length; i++) {
    byte b = EEPROM.read(addr + i);
    if (b == 0 || b == 255) {
      break;
    }
    s += (char)b;
  }
  return s;
}

struct PrmByteMap {
  uint8_t addr;
  uint8_t *ptr;
};
static const PrmByteMap kPrmBytes[] = {
    {17, &Prm.kecerahan}, {18, &Prm.ihyati},    {19, &Prm.ch},
    {20, &Prm.buzzer},    {21, &Prm.kecepatan}, {22, &Prm.kecepatan_jadwal},
    {23, &Prm.SO},        {24, &Prm.JM},        {25, &Prm.jumlah_panel},
    {26, &Iqomah[1]},     {27, &Iqomah[4]},     {28, &Iqomah[5]},
    {29, &Iqomah[6]},     {30, &Iqomah[7]},     {31, &Prm.k1},
    {32, &Prm.k4},        {33, &Prm.k5},        {34, &Prm.k6},
    {35, &Prm.k7},        {96, &Prm.MT},
};
struct PrmFloatMap {
  uint8_t addr;
  float *ptr;
};
static const PrmFloatMap kPrmFloats[4] = {
    {1, &Prm.latitude}, {5, &Prm.longitude}, {9, &Prm.altitude}, {13, &Prm.zonawaktu},
};

void SavePrm() {
  Prm.stt = EEPROM.read(0);
  if (Prm.stt != 99) // Periksa nilai status Prm .. muat bawaan bila kosong
  {
    set_default_prm();
  }

  for (const auto &f : kPrmFloats) *(f.ptr) = EEPROMReadfloat(f.addr);
  for (const auto &b : kPrmBytes) *(b.ptr) = EEPROMReadint(b.addr);

  // Pulihkan otomatis parameter korup (NaN/ovf atau byte 0xFF/tergeser) agar jadwal sholat selalu valid
  bool pulihPrm = false;
  if (!isfinite(Prm.latitude) || Prm.latitude < -90.0f || Prm.latitude > 90.0f ||
      !isfinite(Prm.longitude) || Prm.longitude < -180.0f || Prm.longitude > 180.0f ||
      (fabsf(Prm.latitude) < 0.0001f && fabsf(Prm.longitude) < 0.0001f)) {
    Prm.latitude = -7.9419f;
    Prm.longitude = 112.6227f;
    pulihPrm = true;
  }
  if (!isfinite(Prm.altitude) || Prm.altitude < 0.0f || Prm.altitude > 9000.0f) {
    Prm.altitude = 510.0f;
    pulihPrm = true;
  }
  if (!isfinite(Prm.zonawaktu) || Prm.zonawaktu < -12.0f || Prm.zonawaktu > 14.0f) {
    Prm.zonawaktu = 7.0f;
    pulihPrm = true;
  }
  // Nilai 255 (100% kecerahan) sah tersimpan di EEPROM 17; jangan di-reset ke 80
  if (Prm.ihyati > 15) { Prm.ihyati = 2; pulihPrm = true; }
  if (Prm.buzzer > 1) { Prm.buzzer = 1; pulihPrm = true; }
  if (Prm.SO == 0 || Prm.SO > 60) { Prm.SO = 5; pulihPrm = true; }
  if (Prm.JM == 0 || Prm.JM > 60) { Prm.JM = 15; pulihPrm = true; }
  if (Prm.MT > 1) { Prm.MT = 1; pulihPrm = true; }
  for (uint8_t idx : {(uint8_t)1, (uint8_t)4, (uint8_t)5, (uint8_t)6, (uint8_t)7}) {
    if (Iqomah[idx] == 0 || Iqomah[idx] > 60) {
      Iqomah[idx] = 5;
      pulihPrm = true;
    }
  }
  for (uint8_t *kp : {&Prm.k1, &Prm.k4, &Prm.k5, &Prm.k6, &Prm.k7}) {
    if (*kp > 30) { *kp = 0; pulihPrm = true; }
  }
  if (pulihPrm) {
    tulisPrmKeEeprom();
    EEPROM.commit();
#if CORE_DEBUG_LEVEL > 0
    Serial.println("PRM korup dipulihkan ke nilai bawaan aman");
#endif
  }

  uint8_t dm = EEPROMReadint(966);
  setDisplayMode(dm <= 11 ? dm : 0);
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
  segarkanCacheTampilan();
  update_All_data();
}

static void tulisPrmKeEeprom() {
  // Simpan Prm & Iqomah pada offset EEPROM terkemas (0..35) tanpa bentrok padding struct
  EEPROM.write(0, 99);
  for (const auto &f : kPrmFloats) EEPROMWritefloat(f.addr, *(f.ptr));
  for (const auto &b : kPrmBytes) EEPROM.write(b.addr, *(b.ptr));
}

void set_default_prm() {
  Prm.stt = 99;
  Prm.latitude = -7.9419f;
  Prm.longitude = 112.6227f;
  Prm.altitude = 510.0f;
  Prm.zonawaktu = 7.0f;
  Prm.kecerahan = 80;
  Prm.ihyati = 2;
  Prm.ch = 0;
  Prm.buzzer = 1;
  Prm.kecepatan = 40;
  Prm.kecepatan_jadwal = 60;
  Prm.SO = 5;
  Prm.JM = 15;
  Prm.jumlah_panel = 2;
  Prm.MT = 1;
  Prm.k1 = Prm.k4 = Prm.k5 = Prm.k6 = Prm.k7 = 0;
  Iqomah[1] = Iqomah[4] = Iqomah[5] = Iqomah[6] = Iqomah[7] = 5;
  tulisPrmKeEeprom();
  EEPROM.commit();
}

void set_default_time() { Rtc.SetDateTime(RtcDateTime(20, 01, 01, 12, 0, 0)); }

void SendCon() {
#if CORE_DEBUG_LEVEL > 0
  Serial.printf("PRM: stt=%u mode=%u bri=%u lat=%s lon=%s\n",
                Prm.stt, getDisplayMode(), Prm.kecerahan,
                String(Prm.latitude, 4).c_str(), String(Prm.longitude, 4).c_str());
  Serial.printf("JADWAL: %s %s %s %s %s %s\n",
                imsak, subuh, duhur, asar, magrib, isya);
#endif
}

// I2C_ClearBus menghindari gagal baca RTC (nilai 00 atau 165)

int I2C_ClearBus(int sdaPin, int sclPin, uint16_t settleMs) {
  if (sdaPin < 0) sdaPin = ACTIVE_PIN.SDA;
  if (sclPin < 0) sclPin = ACTIVE_PIN.SCL;

#if defined(TWCR) && defined(TWEN)
  TWCR &= ~(_BV(TWEN)); // Nonaktifkan antarmuka 2-Wire Atmel agar pin SDA dan SCL
                        // dapat dikendalikan langsung
#endif

  pinMode(sdaPin, INPUT_PULLUP); // Jadikan pin SDA dan SCL input ber-pullup.
  pinMode(sclPin, INPUT_PULLUP);

  delay(settleMs); // Tunggu stabilisasi jalur I2C/DS3231 sebelum pemindaian bus

  boolean SCL_LOW =
      (digitalRead(sclPin) == LOW); // Periksa apakah jalur SCL sedang LOW.
  if (SCL_LOW) { // Jika tertahan LOW, mikrokontroler tidak bisa menjadi master I2C.
    return 1;    // Galat bus I2C: jalur clock SCL macet LOW.
  }

  boolean SDA_LOW =
      (digitalRead(sdaPin) == LOW); // Periksa kondisi input SDA.
  int clockCount = 20;              // > 2x9 pulsa clock

  while (SDA_LOW && (clockCount > 0)) { // Jika jalur SDA masih LOW,
    clockCount--;
    // Bus I2C bertipe open-drain: pastikan latch bernilai LOW sebelum mode OUTPUT
    digitalWrite(sclPin, LOW);
    pinMode(sclPin, OUTPUT);
    delayMicroseconds(10);
    pinMode(sclPin, INPUT_PULLUP);
    delayMicroseconds(10);
    SCL_LOW = (digitalRead(sclPin) == LOW); // Periksa ulang status SCL.
    int counter = 20;
    while (SCL_LOW && (counter > 0)) { // Tunggu hingga SCL kembali HIGH maksimal 2 detik.
      counter--;
      delay(100);
      SCL_LOW = (digitalRead(sclPin) == LOW);
    }
    if (SCL_LOW) { // Masih LOW setelah 2 detik berarti galat
      return 2;    // Galat bus I2C: jalur clock SCL ditahan slave >2 detik
    }
    SDA_LOW = (digitalRead(sdaPin) == LOW); // Periksa ulang input SDA dan lanjutkan perulangan
  }
  if (SDA_LOW) { // Masih tertahan LOW
    return 3;    // Galat bus I2C: jalur data SDA tertahan LOW
  }

  // Tarik SDA ke LOW lalu lepas ke HIGH untuk mengirim kondisi STOP I2C
  digitalWrite(sdaPin, LOW);
  pinMode(sdaPin, OUTPUT);
  delayMicroseconds(10);
  pinMode(sdaPin, INPUT_PULLUP);
  delayMicroseconds(10);
  return 0; // Semua normal
}
