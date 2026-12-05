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

  if (!licenseManager.isActivated()) {
    client.println("ERR:UNLICENSED");
    return;
  }

  // Keluaran debug perintah socket
  Serial.print("Socket Cmd: ");
  Serial.println(cmd);

  bool solved = false;

  // 1. Tangani Perintah Deskriptif (SAVE_*, VOL, PLAY, STOP, YNM, YAD, YJQ, YTW) memakai token in-place
  if (cmd.startsWith("SAVE_") || cmd.startsWith("VOL") || cmd.startsWith("PLAY") ||
      cmd.startsWith("STOP") || cmd.startsWith("YNM") || cmd.startsWith("YAD") ||
      cmd.startsWith("YJQ") || cmd.startsWith("YTW")) {
    solved = true;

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

    if (strcmp(action, "SAVE_WAKTU") == 0) {
        if (tokenCount >= 7) {
            Prm.kecerahan = tokInt(tok[1]);
            Prm.ihyati = tokInt(tok[2]);
            Prm.ch = tokInt(tok[3]);
            Prm.buzzer = tokInt(tok[4]);
            Prm.SO = tokInt(tok[5]);
            Prm.JM = tokInt(tok[6]);
            if (tokenCount >= 12) {
                Iqomah[1] = tokInt(tok[7]);
                Iqomah[4] = tokInt(tok[8]);
                Iqomah[5] = tokInt(tok[9]);
                Iqomah[6] = tokInt(tok[10]);
                Iqomah[7] = tokInt(tok[11]);
            }
        }
    } 
    else if (strcmp(action, "SAVE_IQO") == 0) {
        if (tokenCount >= 6) {
            static const uint8_t kIqo[5] = {1, 4, 5, 6, 7};
            for (int j = 0; j < 5; j++) Iqomah[kIqo[j]] = tokInt(tok[j + 1]);
        }
    }
    else if (strcmp(action, "SAVE_MSG_V2") == 0 && tokenCount >= 3) {
        const size_t tLen = strlen(tok[1]);
        for (int i = 0; i < 139; i++) EEPROM.write(100 + i, (i < (int)tLen) ? tok[1][i] : '\0');
        Prm.kecepatan = tokInt(tok[2]);
    }
    else if (strcmp(action, "SAVE_SYS") == 0 && tokenCount >= 6) {
        auto tulisStr = [](int base, int n, const char *v) {
            const size_t vLen = strlen(v);
            for (int i = 0; i < n; i++) EEPROM.write(base + i, (i < (int)vLen) ? v[i] : '\0');
        };
        tulisStr(800, 31, tok[1]);
        tulisStr(850, 63, tok[2]);
        EEPROM.put(960, (uint8_t)tokInt(tok[3]));
        EEPROM.put(961, (uint8_t)tokInt(tok[4]));
        EEPROM.put(963, (uint8_t)tokInt(tok[5]));
        EEPROM.commit();
        ESP.restart();
    }
    else if (strcmp(action, "SAVE_AUDIO") == 0) {
        if (tokenCount >= 2) {
            PrmAudio.vol = tokInt(tok[1]);
            myDFPlayer.volume(PrmAudio.vol);
        }
    }
    else if (strcmp(action, "SAVE_ALARM") == 0) {
        if (tokenCount >= 6) {
            PrmAudio.al_h = tokInt(tok[1]);
            PrmAudio.al_m = tokInt(tok[2]);
            PrmAudio.al_trk = tokInt(tok[3]);
            PrmAudio.al_en = tokInt(tok[4]);
            PrmAudio.vol = tokInt(tok[5]);
        }
    }
    else if (strcmp(action, "VOL") == 0) {
        if (tokenCount >= 2) {
            PrmAudio.vol = tokInt(tok[1]);
            myDFPlayer.volume(PrmAudio.vol);
        }
    }
    else if (strcmp(action, "PLAY") == 0) {
        if (tokenCount >= 2) {
            const char *trk = tok[1];
            uint8_t nTrk = (strcmp(trk, "QORI") == 0) ? 1 : (strcmp(trk, "TARKHIM") == 0 ? 2 : (strcmp(trk, "ADZAN1") == 0 ? 3 : (uint8_t)constrain((int)tokInt(trk), 1, 99)));
            audioMulaiTrack(nTrk, AUDIO_MANUAL);
        }
    }
    else if (strcmp(action, "STOP") == 0) {
        audioHentikan(true);
    }
    else if (strcmp(action, "YNM") == 0) {
        if (tokenCount >= 6) {
            const bool nEn = tokInt(tok[1]) == 1;
            const uint8_t nSh = (uint8_t)constrain((int)tokInt(tok[2]), 0, 23);
            const uint8_t nSm = (uint8_t)constrain((int)tokInt(tok[3]), 0, 59);
            const uint8_t nEh = (uint8_t)constrain((int)tokInt(tok[4]), 0, 23);
            const uint8_t nEm = (uint8_t)constrain((int)tokInt(tok[5]), 0, 59);
            setNightModeSchedule(nEn, nSh, nSm, nEh, nEm);
            EEPROM.write(970, nEn ? 1 : 0);
            EEPROM.write(971, nSh);
            EEPROM.write(972, nSm);
            EEPROM.write(973, nEh);
            EEPROM.write(974, nEm);
            EEPROM.write(975, 0xA5);
        }
    }
    else if (strcmp(action, "YAD") == 0) {
        if (tokenCount >= 2) {
            const uint32_t autoSec = (uint32_t)constrain(tokInt(tok[1]), 3L, 86400L);
            setAutoModeCycleSeconds(autoSec);
            EEPROM.put(976, autoSec);
            EEPROM.write(980, 0xA6);
        }
    }
    else if (strcmp(action, "YJQ") == 0) {
        // Format: YJQ|<mode>|<trk>|<trkEnd>|<lead>|<fixH>|<fixM>|<stopH>|<stopM>|<fixAdhan>|<loop>
        if (tokenCount >= 11) {
            PrmAudioExt.jf_mode = (uint8_t)constrain((int)tokInt(tok[1]), 0, 2);
            PrmAudioExt.jf_trk = (uint8_t)constrain((int)tokInt(tok[2]), 1, 99);
            PrmAudioExt.jf_trk_end = (uint8_t)constrain((int)tokInt(tok[3]), 0, 99);
            PrmAudioExt.jf_lead = (uint8_t)constrain((int)tokInt(tok[4]), 1, 120);
            PrmAudioExt.jf_fix_h = (uint8_t)constrain((int)tokInt(tok[5]), 0, 23);
            PrmAudioExt.jf_fix_m = (uint8_t)constrain((int)tokInt(tok[6]), 0, 59);
            PrmAudioExt.jf_stop_h = (uint8_t)constrain((int)tokInt(tok[7]), 0, 23);
            PrmAudioExt.jf_stop_m = (uint8_t)constrain((int)tokInt(tok[8]), 0, 59);
            PrmAudioExt.jf_fix_adhan = (uint8_t)(tokInt(tok[9]) == 1 ? 1 : 0);
            PrmAudioExt.jf_loop = (uint8_t)(tokInt(tok[10]) == 1 ? 1 : 0);
            saveAudioExtToEeprom(false);
            resetJumatManualStop();
        }
    }
    else if (strcmp(action, "YTW") == 0) {
        // Format: YTW|RST | YTW|ALL|<mode>|<clr565>|<delayMs> | YTW|ICN|<...> | YTW|<idx>|<...>
        if (tokenCount >= 2 && strcmp(tok[1], "RST") == 0) {
            setDefaultTemaWarna();
            saveTemaWarnaToEeprom(false);
        } else if (tokenCount >= 5) {
            int sIdx = -1, eIdx = -1;
            if (strcmp(tok[1], "ALL") == 0) {
                sIdx = 0; eIdx = JUMLAH_WARNA_TEMA - 1;
            } else if (strcmp(tok[1], "ICN") == 0) {
                sIdx = WARNA_BMP_KIRI; eIdx = JUMLAH_WARNA_TEMA - 1;
            } else {
                const int idx = tokInt(tok[1]);
                if (idx >= 0 && idx < JUMLAH_WARNA_TEMA) sIdx = eIdx = idx;
            }
            if (sIdx >= 0) {
                const uint8_t m = (uint8_t)constrain((int)tokInt(tok[2]), 0, 2);
                const uint16_t c = (uint16_t)tokInt(tok[3]);
                const uint16_t d = (uint16_t)constrain((int)tokInt(tok[4]), 10, 10000);
                for (int k = sIdx; k <= eIdx; k++) {
                    gTemaWarna.el[k] = {m, c, d, 0};
                }
                saveTemaWarnaToEeprom(false);
            }
        }
    }

    tulisPrmKeEeprom();
    EEPROM.put(1100, PrmAudio);
    EEPROM.commit();
    SavePrm();
    saveJwsConfigToLittleFs();
    
    if (Prm.buzzer != 0) {
      picuBeepBuzzer(1, 80);
    }
    client.println("OK");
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
      audioMulaiTrack((uint8_t)constrain((int)strtol(arg, nullptr, 10), 1, 99), AUDIO_MANUAL);
    } else if (c1 == 'M' && c2 == 'S') {
      audioHentikan(true);
    }

    if (eeput == 1) {
      EEPROM.put(eeadd, (float)strtod(arg, nullptr));
    } else if (eeput == 2) {
      EEPROM.put(eeadd, (uint8_t)strtol(arg, nullptr, 10));
    }
    EEPROM.commit();
  }

  else if (CH_Prm[0] == 'Z' and CH_Prm[1] == 'D' and CH_Prm[2] == 'T') {
    if (strlen(CH_Prm) >= 15) {
      auto p2 = [](const char *s) -> uint8_t {
        return (uint8_t)((s[0] - '0') * 10 + (s[1] - '0'));
      };
      Rtc.SetDateTime(RtcDateTime(
          p2(CH_Prm + 7), p2(CH_Prm + 5), p2(CH_Prm + 3),
          p2(CH_Prm + 9), p2(CH_Prm + 11), p2(CH_Prm + 13)));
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
  SavePrm();
  
  if (Prm.buzzer == 1) {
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
    Serial.println("PRM korup dipulihkan ke nilai bawaan aman");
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
  Serial.printf("PRM: stt=%u mode=%u bri=%u lat=%s lon=%s\n",
                Prm.stt, getDisplayMode(), Prm.kecerahan,
                String(Prm.latitude, 4).c_str(), String(Prm.longitude, 4).c_str());
  Serial.printf("JADWAL: %s %s %s %s %s %s\n",
                imsak, subuh, duhur, asar, magrib, isya);
}

// I2C_ClearBus menghindari gagal baca RTC (nilai 00 atau 165)

int I2C_ClearBus() {

#if defined(TWCR) && defined(TWEN)
  TWCR &= ~(_BV(TWEN)); // Nonaktifkan antarmuka 2-Wire Atmel agar pin SDA dan SCL
                        // dapat dikendalikan langsung
#endif

  pinMode(
      ACTIVE_PIN.SDA,
      INPUT_PULLUP); // Jadikan pin SDA (data) dan SCL (clock) input ber-pullup.
  pinMode(ACTIVE_PIN.SCL, INPUT_PULLUP);

  delay(300); // Tunggu singkat stabilisasi jalur I2C/DS3231 sebelum pemindaian bus

  boolean SCL_LOW =
      (digitalRead(ACTIVE_PIN.SCL) == LOW); // Periksa apakah jalur SCL sedang LOW.
  if (SCL_LOW) { // Jika tertahan LOW, mikrokontroler tidak bisa menjadi master I2C.
    return 1;    // Galat bus I2C: jalur clock SCL macet LOW.
  }

  boolean SDA_LOW =
      (digitalRead(ACTIVE_PIN.SDA) == LOW); // Periksa kondisi input SDA.
  int clockCount = 20;                      // > 2x9 pulsa clock

  while (SDA_LOW && (clockCount > 0)) { // Jika jalur SDA masih LOW,
    clockCount--;
    // Catatan: bus I2C bertipe open-collector, JANGAN dorong SCL/SDA menjadi HIGH paksa.
    pinMode(
        ACTIVE_PIN.SCL,
        INPUT); // Lepaskan pull-up SCL agar saat menjadi output bernilai LOW
    pinMode(ACTIVE_PIN.SCL, OUTPUT);       // Kemudian turunkan clock SCL ke LOW
    delayMicroseconds(10);                 // selama >5 mikrodetik
    pinMode(ACTIVE_PIN.SCL, INPUT);        // Lepas status LOW pada SCL
    pinMode(ACTIVE_PIN.SCL, INPUT_PULLUP); // Aktifkan kembali resistor pull-up
    // Jangan dipaksa HIGH karena perangkat slave mungkin menahan clock stretching.
    delayMicroseconds(10); // selama >5 mikrodetik
    // Jeda >5uS menjamin perangkat I2C paling lambat tetap terbaca.
    SCL_LOW = (digitalRead(ACTIVE_PIN.SCL) == LOW); // Periksa ulang status SCL.
    int counter = 20;
    while (
        SCL_LOW &&
        (counter > 0)) { // Tunggu hingga SCL kembali HIGH maksimal 2 detik.
      counter--;
      delay(100);
      SCL_LOW = (digitalRead(ACTIVE_PIN.SCL) == LOW);
    }
    if (SCL_LOW) { // Masih LOW setelah 2 detik berarti galat
      return 2;    // Galat bus I2C: jalur clock SCL ditahan slave >2 detik
    }
    SDA_LOW = (digitalRead(ACTIVE_PIN.SDA) ==
               LOW); // Periksa ulang input SDA dan lanjutkan perulangan
  }
  if (SDA_LOW) { // Masih tertahan LOW
    return 3;    // Galat bus I2C: jalur data SDA tertahan LOW
  }

  // Selain kondisi di atas, tarik SDA ke LOW untuk sinyal Start atau Repeated Start
  pinMode(ACTIVE_PIN.SDA, INPUT);  // Lepas pull-up.
  pinMode(ACTIVE_PIN.SDA, OUTPUT); // Lalu jadikan LOW untuk mengirim sinyal
                                   // I2C Start atau Repeated Start.
  // Saat hanya ada satu master I2C, sinyal Start/Repeat Start setara Stop dan membersihkan bus.
  // Repeat Start adalah Start setelah Start tanpa didahului sinyal Stop.
  delayMicroseconds(10);          // Tunggu >5uS
  pinMode(ACTIVE_PIN.SDA, INPUT); // Lepas keluaran LOW
  pinMode(ACTIVE_PIN.SDA,
          INPUT_PULLUP); // Naikkan SDA ke HIGH sebagai sinyal I2C STOP.
  delayMicroseconds(10); // Tunggu >5uS
  pinMode(ACTIVE_PIN.SDA, INPUT); // Kembalikan pin ke input tri-state bawaan
  pinMode(ACTIVE_PIN.SCL, INPUT);
  return 0; // Semua normal
}
