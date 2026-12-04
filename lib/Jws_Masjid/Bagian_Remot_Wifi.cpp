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

  // 1. Tangani Perintah Deskriptif (SAVE_*, VOL, PLAY, STOP, YNM, YAD, YJQ, YTW)
  if (cmd.startsWith("SAVE_") || cmd.startsWith("VOL") || cmd.startsWith("PLAY") ||
      cmd.startsWith("STOP") || cmd.startsWith("YNM") || cmd.startsWith("YAD") ||
      cmd.startsWith("YJQ") || cmd.startsWith("YTW")) {
    solved = true;
    
    // Pemecah token sederhana
    String tokens[15];
    int tokenCount = 0;
    int lastPos = 0;
    int pos = cmd.indexOf('|');
    while (pos != -1 && tokenCount < 14) {
      tokens[tokenCount++] = cmd.substring(lastPos, pos);
      lastPos = pos + 1;
      pos = cmd.indexOf('|', lastPos);
    }
    tokens[tokenCount++] = cmd.substring(lastPos);

    String action = tokens[0];

    if (action == "SAVE_WAKTU") {
        if (tokenCount >= 7) {
            Prm.kecerahan = tokens[1].toInt();
            Prm.ihyati = tokens[2].toInt();
            Prm.ch = tokens[3].toInt();
            Prm.buzzer = tokens[4].toInt();
            Prm.SO = tokens[5].toInt();
            Prm.JM = tokens[6].toInt();
            // Iqomah opsional (token 7-11)
            if (tokenCount >= 12) {
                Iqomah[1] = tokens[7].toInt();
                Iqomah[4] = tokens[8].toInt();
                Iqomah[5] = tokens[9].toInt();
                Iqomah[6] = tokens[10].toInt();
                Iqomah[7] = tokens[11].toInt();
            }
        }
    } 
    else if (action == "SAVE_IQO") {
        if (tokenCount >= 6) {
            Iqomah[1] = tokens[1].toInt();
            Iqomah[4] = tokens[2].toInt();
            Iqomah[5] = tokens[3].toInt();
            Iqomah[6] = tokens[4].toInt();
            Iqomah[7] = tokens[5].toInt();
        }
    }
    else if (action == "SAVE_MSG_V2") {
        if (tokenCount >= 3) {
            String msg = tokens[1];
            int speed = tokens[2].toInt();
            // Simpan info 1 sebagai default untuk perintah v2 ini
            for (int i=0; i<139; i++) EEPROM.write(100+i, (i < msg.length()) ? msg[i] : '\0');
            Prm.kecepatan = speed;
        }
    }
    else if (action == "SAVE_SYS") {
        if (tokenCount >= 6) {
            String ssid = tokens[1];
            String pass = tokens[2];
            uint8_t pw = tokens[3].toInt();
            uint8_t ph = tokens[4].toInt();
            uint8_t scan = tokens[5].toInt();
            
            for (int i=0; i<31; i++) EEPROM.write(800+i, (i < ssid.length()) ? ssid[i] : '\0');
            for (int i=0; i<63; i++) EEPROM.write(850+i, (i < pass.length()) ? pass[i] : '\0');
            EEPROM.put(960, pw);
            EEPROM.put(961, ph);
            EEPROM.put(963, scan);
            EEPROM.commit();
            ESP.restart();
        }
    }
    else if (action == "SAVE_AUDIO") {
        if (tokenCount >= 2) {
            PrmAudio.vol = tokens[1].toInt();
            myDFPlayer.volume(PrmAudio.vol);
        }
    }
    else if (action == "SAVE_ALARM") {
        if (tokenCount >= 6) {
            PrmAudio.al_h = tokens[1].toInt();
            PrmAudio.al_m = tokens[2].toInt();
            PrmAudio.al_trk = tokens[3].toInt();
            PrmAudio.al_en = tokens[4].toInt();
            PrmAudio.vol = tokens[5].toInt();
        }
    }
    else if (action == "VOL") {
        if (tokenCount >= 2) {
            PrmAudio.vol = tokens[1].toInt();
            myDFPlayer.volume(PrmAudio.vol);
        }
    }
    else if (action == "PLAY") {
        if (tokenCount >= 2) {
            String trk = tokens[1];
            uint8_t nTrk = (trk == "QORI") ? 1 : (trk == "TARKHIM" ? 2 : (trk == "ADZAN1" ? 3 : (uint8_t)constrain((int)trk.toInt(), 1, 99)));
            audioMulaiTrack(nTrk, AUDIO_MANUAL);
        }
    }
    else if (action == "STOP") {
        audioHentikan(true);
    }
    else if (action == "YNM") {
        if (tokenCount >= 6) {
            const bool nEn = tokens[1].toInt() == 1;
            const uint8_t nSh = (uint8_t)constrain((int)tokens[2].toInt(), 0, 23);
            const uint8_t nSm = (uint8_t)constrain((int)tokens[3].toInt(), 0, 59);
            const uint8_t nEh = (uint8_t)constrain((int)tokens[4].toInt(), 0, 23);
            const uint8_t nEm = (uint8_t)constrain((int)tokens[5].toInt(), 0, 59);
            setNightModeSchedule(nEn, nSh, nSm, nEh, nEm);
            EEPROM.write(970, nEn ? 1 : 0);
            EEPROM.write(971, nSh);
            EEPROM.write(972, nSm);
            EEPROM.write(973, nEh);
            EEPROM.write(974, nEm);
            EEPROM.write(975, 0xA5);
        }
    }
    else if (action == "YAD") {
        if (tokenCount >= 2) {
            const uint32_t autoSec = (uint32_t)constrain(tokens[1].toInt(), 3L, 86400L);
            setAutoModeCycleSeconds(autoSec);
            EEPROM.put(976, autoSec);
            EEPROM.write(980, 0xA6);
        }
    }
    else if (action == "YJQ") {
        // Format: YJQ|<mode>|<trk>|<trkEnd>|<lead>|<fixH>|<fixM>|<stopH>|<stopM>|<fixAdhan>|<loop>
        if (tokenCount >= 11) {
            PrmAudioExt.jf_mode = (uint8_t)constrain((int)tokens[1].toInt(), 0, 2);
            PrmAudioExt.jf_trk = (uint8_t)constrain((int)tokens[2].toInt(), 1, 99);
            PrmAudioExt.jf_trk_end = (uint8_t)constrain((int)tokens[3].toInt(), 0, 99);
            PrmAudioExt.jf_lead = (uint8_t)constrain((int)tokens[4].toInt(), 1, 120);
            PrmAudioExt.jf_fix_h = (uint8_t)constrain((int)tokens[5].toInt(), 0, 23);
            PrmAudioExt.jf_fix_m = (uint8_t)constrain((int)tokens[6].toInt(), 0, 59);
            PrmAudioExt.jf_stop_h = (uint8_t)constrain((int)tokens[7].toInt(), 0, 23);
            PrmAudioExt.jf_stop_m = (uint8_t)constrain((int)tokens[8].toInt(), 0, 59);
            PrmAudioExt.jf_fix_adhan = (uint8_t)(tokens[9].toInt() == 1 ? 1 : 0);
            PrmAudioExt.jf_loop = (uint8_t)(tokens[10].toInt() == 1 ? 1 : 0);
            saveAudioExtToEeprom(false);
            resetJumatManualStop();
        }
    }
    else if (action == "YTW") {
        // Format: YTW|RST | YTW|ALL|<mode>|<clr565>|<delayMs> | YTW|ICN|<...> | YTW|<idx>|<...>
        if (tokenCount >= 2 && tokens[1] == "RST") {
            setDefaultTemaWarna();
            saveTemaWarnaToEeprom(false);
        } else if (tokenCount >= 5) {
            int sIdx = -1, eIdx = -1;
            if (tokens[1] == "ALL") {
                sIdx = 0; eIdx = JUMLAH_WARNA_TEMA - 1;
            } else if (tokens[1] == "ICN") {
                sIdx = WARNA_BMP_KIRI; eIdx = JUMLAH_WARNA_TEMA - 1;
            } else {
                const int idx = tokens[1].toInt();
                if (idx >= 0 && idx < JUMLAH_WARNA_TEMA) sIdx = eIdx = idx;
            }
            if (sIdx >= 0) {
                const uint8_t m = (uint8_t)constrain((int)tokens[2].toInt(), 0, 2);
                const uint16_t c = (uint16_t)tokens[3].toInt();
                const uint16_t d = (uint16_t)constrain((int)tokens[4].toInt(), 10, 10000);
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

  // 2. Cadangan untuk perintah lama berbasis awalan huruf (X, Y, Z)
  if (!solved) {
      strcpy(CH_Prm, cmd.c_str());
      char bchar = CH_Prm[0];
      if (bchar == 'X' || bchar == 'Y' || bchar == 'Z') {
          OpenCon();
          client.println("OK_LEGACY");
      } else {
          client.println("UNKNOWN");
      }
  }
}

void OpenCon() {
  String wifi;
  uint16_t eeadd = 0;
  uint8_t eeput = 0;
  uint8_t eemax = 0;
  uint8_t lenprm = strlen(CH_Prm) - 3;
  int addr = 0;

  if (CH_Prm[0] == 'X') {
    if (CH_Prm[1] == 'N' and CH_Prm[2] == 'M') {
      eeadd = 100;
      eemax = 149;
    }

    else if (CH_Prm[1] == 'N' and CH_Prm[2] == '1') {
      eeadd = 250;
      eemax = 254;
    } else if (CH_Prm[1] == 'N' and CH_Prm[2] == '2') {
      eeadd = 505;
      eemax = 254;
    } else if (CH_Prm[1] == 'N' and CH_Prm[2] == '3') {
      eeadd = 760;
      eemax = 254;
    } else if (CH_Prm[1] == 'N' and CH_Prm[2] == '4') {
      eeadd = 1015;
      eemax = 255;
    }

    else if (CH_Prm[1] == 'S' and CH_Prm[2] == 'M') {
      eeadd = 1270;
      eemax = 99;
    } else if (CH_Prm[1] == 'J' and CH_Prm[2] == 'M') {
      eeadd = 1370;
      eemax = 99;
    }
    int eecount = 0;
    while ((eecount <= lenprm) and (eecount < eemax)) {
      EEPROM.write(eeadd + eecount, CH_Prm[3 + eecount]);
      eecount++;
      // EEPROM.commit();
    }
    EEPROM.write(eeadd + eecount, '\0');
    EEPROM.commit();
  }

  else if (CH_Prm[0] == 'Y') {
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
        {"JP", 25, 2},  {"PW", 960, 2}, {"PH", 961, 2}, {"PS", 963, 2},
        {"PD", 964, 2}, {"PT", 950, 2}, {"PC", 962, 2}, {"I1", 26, 2},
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
      uint8_t mode = (uint8_t)constrain((int)strtol(arg, nullptr, 10), 0, 9);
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
    wifi = String(CH_Prm);
    uint16_t yer = (byte(wifi.substring(7, 9).toInt()));
    uint8_t mon = (byte(wifi.substring(5, 7).toInt()));
    uint8_t dat = (byte(wifi.substring(3, 5).toInt()));
    uint8_t hor(byte(wifi.substring(9, 11).toInt()));
    uint8_t minu = (byte(wifi.substring(11, 13).toInt()));
    uint8_t seco = (byte(wifi.substring(13, 15).toInt()));
    Rtc.SetDateTime(RtcDateTime(yer, mon, dat, hor, minu, seco));
  } else if (CH_Prm[0] == 'Z' and CH_Prm[1] == 'B' and CH_Prm[2] == 'B') {
    int count = String(CH_Prm).substring(3, 4).toInt();
    if (count <= 0 || count > 9) count = 1;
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

void SavePrm() {
  Prm.stt = EEPROM.read(0);
  if (Prm.stt != 99) // Periksa nilai status Prm .. muat bawaan bila kosong
  {
    set_default_prm();
  }

  Prm.latitude = EEPROMReadfloat(1);
  Prm.longitude = EEPROMReadfloat(5);
  Prm.altitude = EEPROMReadfloat(9);
  Prm.zonawaktu = EEPROMReadfloat(13);
  Prm.kecerahan = EEPROMReadint(17);
  Prm.ihyati = EEPROMReadint(18);
  Prm.ch = EEPROMReadint(19);
  Prm.buzzer = EEPROMReadint(20);
  Prm.kecepatan = EEPROMReadint(21);
  Prm.kecepatan_jadwal = EEPROMReadint(22);
  Prm.SO = EEPROMReadint(23);
  Prm.JM = EEPROMReadint(24);
  Prm.jumlah_panel = EEPROMReadint(25);
  Iqomah[1] = EEPROMReadint(26);
  Iqomah[4] = EEPROMReadint(27);
  Iqomah[5] = EEPROMReadint(28);
  Iqomah[6] = EEPROMReadint(29);
  Iqomah[7] = EEPROMReadint(30);
  Prm.k1 = EEPROMReadint(31);
  Prm.k4 = EEPROMReadint(32);
  Prm.k5 = EEPROMReadint(33);
  Prm.k6 = EEPROMReadint(34);
  Prm.k7 = EEPROMReadint(35);
  Prm.MT = EEPROMReadint(96);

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
  if (Prm.k1 > 30) { Prm.k1 = 0; pulihPrm = true; }
  if (Prm.k4 > 30) { Prm.k4 = 0; pulihPrm = true; }
  if (Prm.k5 > 30) { Prm.k5 = 0; pulihPrm = true; }
  if (Prm.k6 > 30) { Prm.k6 = 0; pulihPrm = true; }
  if (Prm.k7 > 30) { Prm.k7 = 0; pulihPrm = true; }
  if (pulihPrm) {
    tulisPrmKeEeprom();
    EEPROM.commit();
    Serial.println("PRM korup dipulihkan ke nilai bawaan aman");
  }

  uint8_t dm = EEPROMReadint(966);
  setDisplayMode(dm <= 9 ? dm : 0);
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
  EEPROMWritefloat(1, Prm.latitude);
  EEPROMWritefloat(5, Prm.longitude);
  EEPROMWritefloat(9, Prm.altitude);
  EEPROMWritefloat(13, Prm.zonawaktu);
  EEPROM.write(17, Prm.kecerahan);
  EEPROM.write(18, Prm.ihyati);
  EEPROM.write(19, Prm.ch);
  EEPROM.write(20, Prm.buzzer);
  EEPROM.write(21, Prm.kecepatan);
  EEPROM.write(22, Prm.kecepatan_jadwal);
  EEPROM.write(23, Prm.SO);
  EEPROM.write(24, Prm.JM);
  EEPROM.write(25, Prm.jumlah_panel);
  EEPROM.write(26, Iqomah[1]);
  EEPROM.write(27, Iqomah[4]);
  EEPROM.write(28, Iqomah[5]);
  EEPROM.write(29, Iqomah[6]);
  EEPROM.write(30, Iqomah[7]);
  EEPROM.write(31, Prm.k1);
  EEPROM.write(32, Prm.k4);
  EEPROM.write(33, Prm.k5);
  EEPROM.write(34, Prm.k6);
  EEPROM.write(35, Prm.k7);
  EEPROM.write(96, Prm.MT);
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
  Serial.printf("PRM: stt=%u mode=%u bri=%u lat=%.4f lon=%.4f\n",
                Prm.stt, getDisplayMode(), Prm.kecerahan, Prm.latitude, Prm.longitude);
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
