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

  // 1. Tangani Perintah Deskriptif (SAVE_*, VOL, PLAY, STOP)
  if (cmd.startsWith("SAVE_") || cmd.startsWith("VOL") || cmd.startsWith("PLAY") || cmd.startsWith("STOP")) {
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
            if (trk == "QORI") myDFPlayer.play(1);
            else if (trk == "TARKHIM") myDFPlayer.play(2);
            else if (trk == "ADZAN1") myDFPlayer.play(3);
            else myDFPlayer.play(trk.toInt());
            if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, HIGH);
        }
    }
    else if (action == "STOP") {
        myDFPlayer.stop();
        if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, LOW);
    }

    EEPROM.put(0, Prm);
    EEPROM.put(1100, PrmAudio);
    EEPROM.commit();
    SavePrm();
    saveJwsConfigToLittleFs();
    
    if (Prm.buzzer != 0) {
      digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON); delay(80);
      digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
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
    wifi = String(CH_Prm);
    if (wifi.substring(1, 3).equals("LA")) {
      eeadd = 1;
      eeput = 1;
    } else if (wifi.substring(1, 3).equals("LO")) {
      eeadd = 5;
      eeput = 1;
    } else if (wifi.substring(1, 3).equals("AL")) {
      eeadd = 9;
      eeput = 1;
    } else if (wifi.substring(1, 3).equals("TZ")) {
      eeadd = 13;
      eeput = 1;
    } else if (wifi.substring(1, 3).equals("BL")) {
      eeadd = 17;
      eeput = 2;
    } // kecerahan
    else if (wifi.substring(1, 3).equals("IH")) {
      eeadd = 18;
      eeput = 2;
    } // ihyati
    else if (wifi.substring(1, 3).equals("CH")) {
      eeadd = 19;
      eeput = 2;
    } // koreksi hijriah
    else if (wifi.substring(1, 3).equals("BZ")) {
      eeadd = 20;
      eeput = 2;
    } // Buzzer
    else if (wifi.substring(1, 3).equals("S1")) {
      eeadd = 21;
      eeput = 2;
    } // kecepatan Text1
    else if (wifi.substring(1, 3).equals("S2")) {
      eeadd = 22;
      eeput = 2;
    } // kecepatan Text2
    else if (wifi.substring(1, 3).equals("SO")) {
      eeadd = 23;
      eeput = 2;
    } // Lama Sholat
    else if (wifi.substring(1, 3).equals("SM")) {
      eeadd = 24;
      eeput = 2;
    } // LamaJumat
    else if (wifi.substring(1, 3).equals("JP")) {
      eeadd = 25;
      eeput = 2;
    } // Jumlah Panel
    else if (wifi.substring(1, 3).equals("PW")) {
      eeadd = 960;
      eeput = 2;
    } // Lebar panel LED
    else if (wifi.substring(1, 3).equals("PH")) {
      eeadd = 961;
      eeput = 2;
    } // Tinggi panel LED
    else if (wifi.substring(1, 3).equals("PS")) {
      eeadd = 963;
      eeput = 2;
    } // Mode scan panel LED
    else if (wifi.substring(1, 3).equals("PD")) {
      eeadd = 964;
      eeput = 2;
    } // Driver IC panel LED
    else if (wifi.substring(1, 3).equals("PT")) {
      eeadd = 950;
      eeput = 2;
    } // Tipe PCB (1=A, 2=B)
    else if (wifi.substring(1, 3).equals("PC")) {
      eeadd = 962;
      eeput = 2;
    } // Jumlah rantai panel LED
    else if (wifi.substring(1, 3).equals("I1")) {
      eeadd = 26;
      eeput = 2;
    } // iqomah subuh
    else if (wifi.substring(1, 3).equals("I4")) {
      eeadd = 27;
      eeput = 2;
    } // iqomah dzuhur
    else if (wifi.substring(1, 3).equals("I5")) {
      eeadd = 28;
      eeput = 2;
    } // iqomah ashar
    else if (wifi.substring(1, 3).equals("I6")) {
      eeadd = 29;
      eeput = 2;
    } // iqomah Magrib
    else if (wifi.substring(1, 3).equals("I7")) {
      eeadd = 30;
      eeput = 2;
    } // iqomah isya
    else if (wifi.substring(1, 3).equals("K1")) {
      eeadd = 31;
      eeput = 2;
    } // Koreksi subuh
    else if (wifi.substring(1, 3).equals("K4")) {
      eeadd = 32;
      eeput = 2;
    } // Koreksi Dzuhur
    else if (wifi.substring(1, 3).equals("K5")) {
      eeadd = 33;
      eeput = 2;
    } // Koreksi Ashar
    else if (wifi.substring(1, 3).equals("K6")) {
      eeadd = 34;
      eeput = 2;
    } // Koreksi Maghrib
    else if (wifi.substring(1, 3).equals("K7")) {
      eeadd = 35;
      eeput = 2;
    } // Koreksi Isya
    else if (wifi.substring(1, 3).equals("SL")) {
      eeadd = 66;
      eeput = 2;
    } else if (wifi.substring(1, 3).equals("SJ")) {
      eeadd = 99;
      eeput = 2;
    } else if (wifi.substring(1, 3).equals("MT")) {
      eeadd = 96;
      eeput = 1;
    } else if (wifi.substring(1, 3).equals("MD")) {
      uint8_t mode = (uint8_t)constrain(wifi.substring(3, wifi.length()).toInt(), 0, 5);
      EEPROM.put(966, mode);
      EEPROM.commit();
      setDisplayMode(mode);
      saveJwsConfigToLittleFs();
    } else if (wifi.substring(1, 3).equals("MP")) { // Perintah putar MP3
      int trackNumber = wifi.substring(3, wifi.length()).toInt();
      myDFPlayer.play(trackNumber);
      digitalWrite(ACTIVE_PIN.RELAY, HIGH); // Nyalakan relay saat MP3 diputar
    } else if (wifi.substring(1, 3).equals("MS")) { // Perintah hentikan MP3
      myDFPlayer.stop();
      digitalWrite(ACTIVE_PIN.RELAY, LOW); // Matikan relay saat MP3 berhenti
    }

    if (eeput == 1) {
      EEPROM.put(eeadd, (float)wifi.substring(3, wifi.length()).toFloat());
      EEPROM.commit();
    }
    if (eeput == 2) {
      EEPROM.put(eeadd, (uint8_t)wifi.substring(3, wifi.length()).toInt());
      EEPROM.commit();
    }

    if (eeput == 3) {
      EEPROM.put(eeadd, (uint8_t)wifi.substring(4, wifi.length()).toInt());
      EEPROM.commit();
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
    for (int i=0; i<count; i++) {
        digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON); delay(100);
        digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF); delay(150);
    }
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
      digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON); delay(80);
      digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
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

  EEPROM.get(0, Prm);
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
  uint8_t dm = EEPROMReadint(966);
  setDisplayMode(dm <= 5 ? dm : 0);
  segarkanCacheTampilan();
  update_All_data();
}

void set_default_prm() {
  // Simpan parameter bawaan mulai awal alamat EEPROM 0
  Prm = (struct_prm){99, -7.9419, 112.6227, 510, 7, 220, 0, 5,  5,  5, 5,  5,
                     0,  0,       0,        0,   0, 1,   1, 40, 60, 5, 15, 1};
  EEPROM.put(0, Prm);
  EEPROM.put(55, "BULAN PURNAMA\0");
  EEPROM.put(130, "Info 1\0");
  EEPROM.put(280, "Info 2\0");
  EEPROM.put(430, "Info 3\0");
  EEPROM.put(580, "Ayo Sholat\0");
  EEPROM.put(730, "Ayo Jumatan\0");

  EEPROMWritefloat(1, -7.9419);
  EEPROMWritefloat(5, 112.6227);
  EEPROMWritefloat(9, 510);
  EEPROMWritefloat(13, 7);

  EEPROM.commit();
}

void set_default_time() { Rtc.SetDateTime(RtcDateTime(20, 01, 01, 12, 0, 0)); }

void SendCon() {

  Serial.print(F("PARAMETER :"));
  Serial.print("\n");
  Serial.print(F("=============================="));
  Serial.print("\n");
  Serial.print(F("1. Stt  : "));
  Serial.print(Prm.stt);
  Serial.print("\n"); // Lintang (latitude)
  Serial.print(F("1. Latitude  : "));
  Serial.print(Prm.latitude, 7);
  Serial.print("\n"); // Lintang (latitude)
  Serial.print(F("2. Longitude  : "));
  Serial.print(Prm.longitude, 7);
  Serial.print("\n"); // Bujur (longitude)
  Serial.print(F("3. Altitude  : "));
  Serial.print(Prm.altitude, 7);
  Serial.print("\n"); // Ketinggian (altitude)
  Serial.print(F("4. Time Zone  : "));
  Serial.print(Prm.zonawaktu, 0);
  Serial.print("\n"); // Zona waktu (WIB/WITA/WIT)
  Serial.print(F("5. Ikhtiyati  : "));
  Serial.print(Prm.ihyati);
  Serial.print("\n"); // Lama ikhtiyati
  Serial.print(F("6. Lama Sholat  : "));
  Serial.print(Prm.SO);
  Serial.print("\n"); // Lama sholat
  Serial.print(F("7. Lama Sholat Jum'at  : "));
  Serial.print(Prm.JM);
  Serial.print("\n"); // Lama sholat jumat
  Serial.print(F("8.Kondisi Buzzer  : "));
  Serial.print(Prm.buzzer);
  Serial.print("\n"); // Status nyala/mati buzzer
  Serial.print(F("kecerahan  : "));
  Serial.print(Prm.kecerahan);
  Serial.print("\n");
  Serial.print(F("=============================="));
  Serial.print("\n");
  Serial.print(F("END OF PARAMETER :"));
  Serial.print("\n");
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

  delay(2500); // Tunggu 2,5 detik. Diperlukan saat penyalaan awal modul DS3231
               // agar siap beroperasi serta memberi jeda IDE unggah program
               // sebelum serial mengganggu jalur pemrograman.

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
