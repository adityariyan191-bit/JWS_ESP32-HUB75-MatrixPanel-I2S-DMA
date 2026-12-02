
#include <Adafruit_GFX.h>
#include <Bagian_Remot_Wifi.h>
#include <Common.h>
#include <ESP32-HUB75-MatrixPanel-I2S-DMA.h>
#include <HardwareSerial.h>
#include <PRayer.h>
#include <RtcDS3231.h>
#include <SPI.h>
#include <Tampilan.h>
#include <WebHandler.h>
#include <WebServer.h>
#include <WiFiClient.h>
#include <Wire.h>
#include <config.h>
#include <gpio_switch.h>
#include <jws_display.h>
#include <license_manager.h>
#include <storage_manager.h>
#include <web_sync.h>
#include <wifi_portal.h>

HardwareSerial mySerial(2); // Gunakan Serial2 untuk DFPlayer
RtcDS3231<TwoWire> Rtc(Wire);
#include <ESPmDNS.h>

#include "Fonts/Tahoma5.h"
#include "Fonts/Tahoma8.h"
#include <EEPROM.h>
#include <Fonts/Angka_6x15.h>
#include <Fonts/Font5x7.h> // Font bawaan

// ===================================
// KONFIGURASI PCB BAWAAN
// Pengaturan awal untuk board yang baru di-flash pertama kali.
// 1 = PCB Tipe A (Microten)
// 2 = PCB Tipe B (PCB Hijau - Bawaan)
// ===================================
#ifndef DEFAULT_PCB
#define DEFAULT_PCB 2
#endif

// ===================================
// KONFIGURASI PCB A
// ===================================
pin_config_t PCB_A = {
    // Pin RGB
    2, 15, 4, 16, 27, 17,
    // Pin baris A B C D E
    5, 18, 19, 21, -1,
    // Pin LAT OE CLK
    26, 25, 22,
    // Pin Buzzer, logika NYALA, logika MATI
    12, LOW, HIGH,
    // Pin I2C SDA, SCL
    33, 32,
    // Pin UART DFPlayer
    14, 13,
    // Pin Relay amplifier (lewat pin BUSY, -1 = nonaktif), Switch AP/STA
    -1, MODE_SWITCH_PIN};

// ===================================
// KONFIGURASI PCB B
// ===================================
pin_config_t PCB_B = {
    // Pin RGB
    2, 15, 4, 16, 27, 17,
    // Pin baris A B C D E
    5, 18, 19, 21, -1,
    // Pin LAT OE CLK
    26, 25, 22,
    // Pin Buzzer, logika NYALA, logika MATI
    23, HIGH, LOW,
    // Pin I2C SDA, SCL (PCB Hijau: SDA=32, SCL=33 sesuai Definition.h)
    32, 33,
    // Pin UART DFPlayer
    13, 14,
    // Pin Relay amplifier, Switch AP/STA
    12, MODE_SWITCH_PIN};

// ===================================
// KONFIGURASI PCB C (Cadangan)
// ===================================
pin_config_t PCB_C = {
    // Pin RGB
    2, 15, 4, 16, 27, 17,
    // Pin baris A B C D E
    5, 18, 19, 21, -1,
    // Pin LAT OE CLK
    26, 25, 22,
    // Pin Buzzer, logika NYALA, logika MATI
    12, HIGH, LOW, // Pin buzzer berbeda
    // Pin I2C SDA, SCL
    23, 13, // Pin I2C berbeda
    // Pin UART DFPlayer
    14, 27,
    // Pin Relay amplifier, Switch AP/STA
    -1, MODE_SWITCH_PIN};

// ===================================
// KONFIGURASI PCB D (Cadangan)
// ===================================
pin_config_t PCB_D = {
    // Pin RGB
    2, 15, 4, 16, 27, 17,
    // Pin baris A B C D E
    5, 18, 19, 21, -1,
    // Pin LAT OE CLK
    26, 25, 22,
    // Pin Buzzer, logika NYALA, logika MATI
    23, HIGH, LOW,
    // Pin I2C SDA, SCL
    32, 33,
    // Pin UART DFPlayer
    1, -1,
    // Pin Relay amplifier, Switch AP/STA
    -1, MODE_SWITCH_PIN};

pin_config_t ACTIVE_PIN;

MatrixPanel_I2S_DMA *Disp = nullptr;
DFRobotDFPlayerMini myDFPlayer;
RtcDateTime now;
char weekDay[][7] = {"AHAD",  "SENIN",  "SELASA", "RABU",
                     "KAMIS", "JUM'AT", "SABTU",  "AHAD"};
char monthYear2[][5] = {"DES", "JAN", "FEB", "MAR", "APR", "MEI", "JUN",
                        "JUL", "AGT", "SEP", "OKT", "NOV", "DES"};
#define EH 1948439.5f
#define KH 0

uint8_t jumlahHariPerBulan[] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
char namaBulanMasehi[][10] = {"Januari",   "Februari", "Maret",    "April",
                              "Mei",       "Juni",     "Juli",     "Agustus",
                              "September", "Oktober",  "November", "Desember"};
char namaHariMasehi[][7] = {
    "Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jum'at", "Sabtu",
};
char namaBulanHijriah[][14] = {"Muharram", "Safar",  "R.awal",   "R.Akhir",
                               "J.Awal",   "J.Akir", "Rajab",    "Sya'ban",
                               "Ramadhan", "Syawal", "D.kaidah", "D.hijjah"};
char namaBulanJawa[][12] = {
    "Sura",  "Sapar", "Mulud", "Bakda Mulud", "Jumadilawal", "Jumadilakir",
    "Rejeb", "Ruwah", "Pasa",  "Sawal",       "Sela",        "Besar"};
char namaHariPasaran[][7] = {"LEGI", "PAHING", "PON", "WAGE", "KLIWON"};

TanggalDanWaktu tanggalMasehi;
TanggalE tanggalHijriah;
TanggalJawa tanggalJawa;
JamDanMenit waktuMagrib;

WiFiServer server(137);
WiFiClient client;
String ssid_str = DEFAULT_AP_SSID;
String pw_str = DEFAULT_AP_PW;
bool hide_ssid_val = false;
IPAddress ip(11, 11, 11, 11);
IPAddress netmask(255, 255, 255, 0);

struct_prm Prm;
float sholatT[8] = {0, 0, 0, 0, 0, 0, 0, 0};
uint8_t Iqomah[8] = {0, 0, 0, 0, 0, 0, 0, 0};
float floatnow = 0;
int8_t SholatNow = -1;
boolean azzan = false;
uint8_t daynow = 0;
boolean jumat = false;
uint8_t reset_x = 0;

// Konfigurasi panel LED (dimuat dari EEPROM 960-964, cadangan konstanta kompilasi)
uint8_t cfg_panel_width = PANEL_WIDTH;
uint8_t cfg_panel_height = PANEL_HEIGHT;
uint8_t cfg_panel_count = PANEL_NUMBER;
uint8_t cfg_panel_scan = 0;   // 0=1/16, 1=1/8, 2=1/4, 3=1/32
uint8_t cfg_panel_driver = 0; // 0=SHIFTREG, 1=FM6126A, 2=ICN2038S, 3=MBI5124

AudioConfig PrmAudio;
int RunSel = 1;
int RunFinish = 0;
char imsak[6];
char subuh[6];
char terbit[6];
char duha[6];
char duhur[6];
char asar[6];
char magrib[6];
char isya[6];
unsigned char jame, menite, detike, detikLalu, menitLalu;
unsigned char tanggale, bulane, tahune, harie;

char HIJRIAH_STR[32];
char JAWA_STR[32];
int lastDayCache = -1;

// Definisi warna diinisialisasi setelah objek Disp aktif
uint16_t ABU;
uint16_t PUTIH;
uint16_t MERAH;
uint16_t KUNING;
uint16_t BIRU;
uint16_t HIJAU;
uint16_t HITAM;
uint16_t CIAN;
uint16_t PINK;
uint16_t KUNING_TUA;
uint16_t PINK_MUDA;
uint16_t UNGU;
uint16_t CUSTOM;
void firstRtc() {
  now = Rtc.GetDateTime();
  tahune = (uint8_t)(now.Year() >= 2000 ? now.Year() - 2000 : now.Year());
  bulane = now.Month();
  tanggale = now.Day();
  harie = now.DayOfWeek();
  jame = now.Hour();
  menite = now.Minute();
  detike = now.Second();
}

void matrix_init() {
  if (!Disp) return;
  static uint8_t kecerahanTerakhir = 255;
  const uint8_t target = ((floatnow > 23.0f) || (floatnow < 3.5f)) ? 10 : Prm.kecerahan;
  if (target != kecerahanTerakhir) {
    Disp->setBrightness8(target);
    kecerahanTerakhir = target;
  }
  Disp->clearScreen();
}
void scan() {
  if (!Disp) return;
  if ((int)now.Minute() == 0) {
    Disp->fillScreen(0);
  }
}

void updateTime() {
  static uint32_t terakhirBacaRtc = 0;
  static bool sudahInisialisasi = false;
  const uint32_t sekarangMs = millis();
  if (sudahInisialisasi && (sekarangMs - terakhirBacaRtc) < 200UL) {
    return;
  }
  sudahInisialisasi = true;
  terakhirBacaRtc = sekarangMs;

  now = Rtc.GetDateTime();
  tahune = (uint8_t)(now.Year() >= 2000 ? now.Year() - 2000 : now.Year());
  bulane = now.Month();
  tanggale = now.Day();
  harie = now.DayOfWeek();
  jame = now.Hour();
  menite = now.Minute();
  detike = now.Second();
  floatnow = (float)jame + (float)menite / 60.0f + (float)detike / 3600.0f;
  daynow = harie;
}

void Timer_Minute(int repeat_time) // Jalankan pembaruan tiap interval menit
{
  static uint32_t lsRn = 0;
  const uint32_t tmr = millis();
  if ((tmr - lsRn) >= (uint32_t)repeat_time * 60000UL) {
    lsRn = tmr;
    update_All_data();
  }
}

void update_All_data() {
  updateTime();
  sholatCal(); // Hitung ulang jadwal waktu sholat
  islam();

  if (!Disp) return;
  if ((floatnow > (float)23) or (floatnow < (float)3.5)) {
    Disp->setBrightness8(10);
  } else {
    Disp->setBrightness8(Prm.kecerahan);
  }
}

void loadSystemConfig() {
  EEPROM.begin(2048);

  // Muat SSID Access Point
  String s = bacaEEPROMString(800, 31);
  if (s != "")
    ssid_str = s;

  // Muat Kata Sandi Access Point
  String p = bacaEEPROMString(850, 63);
  if (p != "")
    pw_str = p;

  // Muat Status Sembunyikan SSID
  hide_ssid_val = EEPROMReadint(920) == 1;

  // Muat Konfigurasi PCB & Panel LED (NVS hw_cfg -> LittleFS -> Legacy EEPROM 940..964)
  uint8_t pcb = 1;
  loadHardwareConfig(pcb, ACTIVE_PIN);
  Serial.printf("Loaded System Config: PCB %d (Switch GPIO %d)\n", pcb, ACTIVE_PIN.SWITCH_PIN);
  Serial.printf("Panel: %dx%d x%d chain, scan=%d driver=%d\n", cfg_panel_width,
                cfg_panel_height, cfg_panel_count, cfg_panel_scan,
                cfg_panel_driver);

  // Muat Konfigurasi Audio dari EEPROM 1100
  EEPROM.get(1100, PrmAudio);
  if (PrmAudio.vol > 30) { // Belum diinisialisasi atau nilai di luar batas
    memset(&PrmAudio, 0, sizeof(PrmAudio));
    for (int i = 0; i < 5; i++) {
      PrmAudio.prayers[i].q_trk = 1;
      PrmAudio.prayers[i].q_en = 0;
      PrmAudio.prayers[i].t_trk = 2;
      PrmAudio.prayers[i].t_en = 0;
      PrmAudio.prayers[i].a_trk = 3;
      PrmAudio.prayers[i].a_en = 1;
      PrmAudio.prayers[i].i_trk = 4;
      PrmAudio.prayers[i].i_en = 1;
    }
    PrmAudio.vol = 20;
    EEPROM.put(1100, PrmAudio);
    EEPROM.commit();
  }
}

bool screen_off = false;
unsigned long startTime = 0;

static bool pinZeroDipakai(const pin_config_t &p) {
  return p.R1_PIN == 0 || p.G1_PIN == 0 || p.B1_PIN == 0 ||
         p.R2_PIN == 0 || p.G2_PIN == 0 || p.B2_PIN == 0 ||
         p.A_PIN == 0 || p.B_PIN == 0 || p.C_PIN == 0 ||
         p.D_PIN == 0 || p.E_PIN == 0 || p.LAT == 0 ||
         p.OE == 0 || p.CLK == 0 || p.BUZZ == 0 ||
         p.SDA == 0 || p.SCL == 0 || p.RXD2 == 0 ||
         p.TXD2 == 0 || p.RELAY == 0;
}

static bool pinDipakaiHub75(int pin, const pin_config_t &p) {
  if (pin < 0 || pin > 33 || (pin >= 6 && pin <= 11)) return true;
  return pin == p.R1_PIN || pin == p.G1_PIN || pin == p.B1_PIN ||
         pin == p.R2_PIN || pin == p.G2_PIN || pin == p.B2_PIN ||
         pin == p.A_PIN  || pin == p.B_PIN  || pin == p.C_PIN  ||
         pin == p.D_PIN  || pin == p.E_PIN  || pin == p.LAT    ||
         pin == p.OE     || pin == p.CLK;
}

static bool ujiDs3231PadaPin(int sdaPin, int sclPin) {
  if (sdaPin == sclPin || pinDipakaiHub75(sdaPin, ACTIVE_PIN) || pinDipakaiHub75(sclPin, ACTIVE_PIN)) {
    return false;
  }
  Wire.end();
  if (!Wire.begin(sdaPin, sclPin)) return false;
  Wire.beginTransmission(0x68);
  return Wire.endTransmission() == 0;
}

void setup() {
  startTime = millis();
  EEPROM.begin(2048);
  Serial.begin(115200);

  // 1. Muat konfigurasi pinout PCB, panel & NVS/LittleFS sebelum inisialisasi HUB75 dan WiFi
  beginStorage();
  loadSystemConfig();

  // 2. Muat konfigurasi WiFi NVS: awal nyala selalu Mode AP; jadi Mode STA setelah dikonfigurasi WiFi + restart
  WifiCreds wifiCreds;
  loadWifiCreds(wifiCreds);
  ssid_str = wifiCreds.apSsid;
  pw_str = wifiCreds.apPassword;
  hide_ssid_val = wifiCreds.hideSsid;

  const JwsRunMode runMode =
      (wifiCreds.hasStaCreds && wifiCreds.staSsid.length() > 0 && wifiCreds.staModeEnabled)
          ? JWS_MODE_STA
          : JWS_MODE_AP;
  gpioSwitch.beginMode(runMode, !pinZeroDipakai(ACTIVE_PIN), 0);
  Serial.printf("Boot Single-Mode: %s (hasStaCreds=%d, staMode=%d)\n",
                runMode == JWS_MODE_STA ? "STA" : "AP",
                wifiCreds.hasStaCreds ? 1 : 0,
                wifiCreds.staModeEnabled ? 1 : 0);

  // 3. Muat parameter sholat, pesan, audio dari /jws_config.json serta status lisensi HMAC
  loadJwsConfig();
  licenseManager.begin();
  const uint32_t bootNum = recordBootMode(runMode);
  Serial.printf("Device ID: %s | Licensed: %s (%s) | Boot #%lu\n",
                licenseManager.getDeviceId().c_str(),
                licenseManager.isActivated() ? "YES" : "NO",
                licenseManager.getTier().c_str(),
                (unsigned long)bootNum);

  // 4. Inisialisasi panel HUB75 lebih awal agar status koneksi & lisensi langsung tampil
  HUB75_I2S_CFG mxconfig;
  mxconfig.mx_width = cfg_panel_width;
  mxconfig.mx_height = cfg_panel_height;
  mxconfig.chain_length = cfg_panel_count;
  mxconfig.double_buff = true;
  mxconfig.clkphase = false;

  if (cfg_panel_driver == 1)
    mxconfig.driver = HUB75_I2S_CFG::FM6126A;
  else if (cfg_panel_driver == 2)
    mxconfig.driver = HUB75_I2S_CFG::ICN2038S;
  else if (cfg_panel_driver == 3)
    mxconfig.driver = HUB75_I2S_CFG::MBI5124;

  mxconfig.gpio = {
      (signed char)ACTIVE_PIN.R1_PIN, (signed char)ACTIVE_PIN.G1_PIN,
      (signed char)ACTIVE_PIN.B1_PIN, (signed char)ACTIVE_PIN.R2_PIN,
      (signed char)ACTIVE_PIN.G2_PIN, (signed char)ACTIVE_PIN.B2_PIN,
      (signed char)ACTIVE_PIN.A_PIN,  (signed char)ACTIVE_PIN.B_PIN,
      (signed char)ACTIVE_PIN.C_PIN,  (signed char)ACTIVE_PIN.D_PIN,
      (signed char)ACTIVE_PIN.E_PIN,  (signed char)ACTIVE_PIN.LAT,
      (signed char)ACTIVE_PIN.OE,     (signed char)ACTIVE_PIN.CLK};

  Disp = new MatrixPanel_I2S_DMA(mxconfig);
  if (not Disp->begin())
    Serial.println("HUB75 I2S init gagal");
  Disp->setBrightness8(Prm.kecerahan);

  ABU = Disp->color565(128, 128, 128);
  PUTIH = Disp->color565(255, 255, 255);
  MERAH = Disp->color565(255, 0, 0);
  KUNING = Disp->color565(255, 255, 0);
  BIRU = Disp->color565(0, 0, 255);
  HIJAU = Disp->color565(0, 255, 0);
  HITAM = Disp->color565(0, 0, 0);
  CIAN = Disp->color565(0, 255, 255);
  PINK = Disp->color565(255, 0, 255);
  KUNING_TUA = Disp->color565(255, 165, 0);
  PINK_MUDA = Disp->color565(255, 192, 203);
  UNGU = Disp->color565(128, 0, 128);
  CUSTOM = Disp->color565(255, 255, 255);
  Disp->clearScreen();
  drawImmediateStatusScreen("JWS AL-JANNAH",
                            runMode == JWS_MODE_STA ? "MODE STA ONLINE" : "MODE AP: SETUP WIFI");

  // 5. Mode WiFi Tunggal Aktif (DILARANG WIFI_AP_STA) berbasis NVS wifi_creds
  if (runMode == JWS_MODE_STA) {
    initWifiStaMode(wifiCreds);
  } else {
    initWifiApMode(wifiCreds);
  }

  // 5. Inisialisasi RTC I2C & DFPlayer Mini (selalu eksplisit sertakan pin SDA/SCL)
  int rtn = I2C_ClearBus();
  Serial.printf("I2C init: SDA=%d SCL=%d (clearBus=%d)\n",
                ACTIVE_PIN.SDA, ACTIVE_PIN.SCL, rtn);
  Wire.begin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL);
  Rtc.Begin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL);

  Serial.println("\n--- I2C Scanner ---");
  byte count = 0;
  bool rtcTerdeteksi = false;
  for (byte i = 8; i < 120; i++) {
    Wire.beginTransmission(i);
    if (Wire.endTransmission() == 0) {
      Serial.print("I2C device found at address 0x");
      Serial.println(i, HEX);
      if (i == 0x68) rtcTerdeteksi = true;
      count++;
      delay(1);
    }
  }
  if (!rtcTerdeteksi) {
    const int kandidat[][2] = {
        {ACTIVE_PIN.SCL, ACTIVE_PIN.SDA},
        {32, 33},
        {33, 32},
        {23, 13},
        {13, 23},
        {14, 13},
        {13, 14},
    };
    for (size_t k = 0; k < sizeof(kandidat) / sizeof(kandidat[0]); k++) {
      const int cSda = kandidat[k][0];
      const int cScl = kandidat[k][1];
      if (cSda == ACTIVE_PIN.SDA && cScl == ACTIVE_PIN.SCL) continue;
      if (ujiDs3231PadaPin(cSda, cScl)) {
        ACTIVE_PIN.SDA = cSda;
        ACTIVE_PIN.SCL = cScl;
        Rtc.Begin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL);
        rtcTerdeteksi = true;
        count++;
        Serial.printf("AUTO-RECOVER RTC: DS3231 (0x68) ditemukan di SDA=%d SCL=%d!\n",
                      cSda, cScl);
        break;
      }
    }
    if (!rtcTerdeteksi) {
      Wire.end();
      Wire.begin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL);
      Rtc.Begin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL);
    }
  }
  if (count == 0) Serial.println("I2C RTC tidak ditemukan");
  Serial.println("---");

  Serial2.begin(9600, SERIAL_8N1, ACTIVE_PIN.RXD2, ACTIVE_PIN.TXD2);

  if (ACTIVE_PIN.RELAY != -1) {
    pinMode(ACTIVE_PIN.RELAY, OUTPUT);
    digitalWrite(ACTIVE_PIN.RELAY, LOW);
  }

  if (rtcTerdeteksi) {
    if (!Rtc.GetIsRunning()) {
      Rtc.SetIsRunning(true);
    }
    Rtc.Enable32kHzPin(false);
    Rtc.SetSquareWavePin(DS3231SquareWavePin_ModeNone);
  }
  Serial.println("RTC OK");

  mySerial.begin(9600, SERIAL_8N1, ACTIVE_PIN.RXD2, ACTIVE_PIN.TXD2);
  // Tunggu 600ms awal agar modul siap; loop 3x retry sudah memberi total hingga ~2,1s bila lambat
  delay(600);
  bool dfPlayerReady = false;
  for (int i = 0; i < 3; i++) {
    if (myDFPlayer.begin(mySerial)) {
      Serial.println("DFPlayer OK");
      dfPlayerReady = true;
      break;
    } else {
      delay(500);
    }
  }
  if (!dfPlayerReady) {
    Serial.println("DFPlayer gagal");
  }

  firstRtc();
  if (rtcTerdeteksi &&
      (!Rtc.IsDateTimeValid() || now.Year() < 2024 || now.Year() > 2099 ||
       now.Month() < 1 || now.Month() > 12 || now.Day() < 1 ||
       now.Day() > 31)) {
    // Bersihkan flag OSF / register tanggal acak dengan tanggal bawaan aman
    Rtc.SetDateTime(RtcDateTime(2026, 12, 2, 12, 0, 0));
    firstRtc();
    Serial.println("RTC OSF -> disetel awal (sinkron via App)");
  }
  Serial.printf("RTC Boot: %02d/%02d/%04d %02d:%02d:%02d (det=%d val=%d run=%d err=%u)\n",
                now.Day(), now.Month(), now.Year(),
                now.Hour(), now.Minute(), now.Second(),
                rtcTerdeteksi ? 1 : 0,
                Rtc.IsDateTimeValid() ? 1 : 0,
                Rtc.GetIsRunning() ? 1 : 0,
                (unsigned)Rtc.LastError());
  SavePrm();
  updateTime();
  if (now.Year() >= 2020 && now.Month() >= 1 && now.Month() <= 12 &&
      now.Day() >= 1 && now.Day() <= 31) {
    update_All_data();
  }
  SendCon();
  if (ACTIVE_PIN.BUZZ != -1) {
    pinMode(ACTIVE_PIN.BUZZ, OUTPUT);
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON);
    delay(100);
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
    delay(100);
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON);
    delay(100);
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
  }
}

void check_audio_timers() {
  static uint32_t lastCheck = 0;
  if (millis() - lastCheck < 10000)
    return;
  lastCheck = millis();

  RtcDateTime now = Rtc.GetDateTime();
  uint8_t h = now.Hour();
  uint8_t m = now.Minute();

  if (PrmAudio.al_en == 1 && PrmAudio.al_h == h && PrmAudio.al_m == m) {
    myDFPlayer.play(PrmAudio.al_trk);
    if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, HIGH);
  }
  if (PrmAudio.sc_en == 1 && PrmAudio.sc_h == h && PrmAudio.sc_m == m) {
    myDFPlayer.play(PrmAudio.sc_trk);
    if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, HIGH);
  }

  if (RunSel == 0 && ACTIVE_PIN.RELAY != -1) {
    if (myDFPlayer.available()) {
      if (myDFPlayer.readType() == DFPlayerPlayFinished) {
        digitalWrite(ACTIVE_PIN.RELAY, LOW);
      }
    }
  }
}

void loop() {
  // Deteksi tombol BOOT fisik (tahan GPIO 0 >= 3 detik saat STA untuk kembali ke Mode AP)
  if (gpioSwitch.pollSwitchChanged()) {
    Serial.println("BOOT button held -> Resetting to Mode AP & restarting...");
    drawImmediateStatusScreen("KE MODE AP...", "RESTARTING...");
    saveStaModeFlags(false, false, true, true);
    saveLastModeBeforeRestart(JWS_MODE_AP);
    delay(250);
    ESP.restart();
  }

  updateBuzzerNonBlokir();
  handleCloudTasks();
  handleWebServer();
  if (WiFi.getMode() != WIFI_OFF) {
    SerialWifi();
  }
  updateTime();
  Timer_Minute(1);
  check_azzan();
  check_audio_timers();

#if CORE_DEBUG_LEVEL > 0
  static uint32_t lastRtcPrint = 0;
  if (millis() - lastRtcPrint >= 1000) {
    lastRtcPrint = millis();
    Serial.printf("RTC Time: %02d/%02d/20%02d %02d:%02d:%02d\n", tanggale, bulane, tahune, jame, menite, detike);
  }
#endif

  // Batasi refresh buffer DMA ke ~60 FPS (16 ms); scan() & matrix_init() wajib di dalam blok ini
  // karena matrix_init() memanggil Disp->clearScreen() ke back buffer sebelum menggambar ulang.
  static uint32_t lastRenderMs = 0;
  const uint32_t nowMs = millis();
  if ((nowMs - lastRenderMs) >= 16UL) {
    lastRenderMs = nowMs;

    // Kunci perangkat jika belum teraktivasi atau tampilkan status koneksi/update di LED
    if (!renderLedOverlayOrLock(licenseManager.isActivated(), licenseManager.getDeviceId())) {
      if (screen_off) {
        Disp->fillScreen(0);
        Disp->flipDMABuffer();
      } else {
        Disp->flipDMABuffer();
        scan();
        matrix_init();
        informasi(550, 620, 1); // Pesan Bulan / Nama Masjid
        informasi(100, 240, 2); // Info 1
        informasi(250, 390, 3); // Info 2
        informasi(400, 540, 4); // Info 3

        informasi(630, 700, 102); // Teks Sholat
        informasi(710, 780, 103); // Teks Jumat

        drawQori(105);
        drawTarkhim(106);
        drawAzzan(100);
        drawIqomah1(101);
        blinkBlock(104);
      }
    }
  }

  if (RunFinish == 1) {
    RunSel = 2;
    RunFinish = 0;
  }
  if (RunFinish == 2) {
    RunSel = 3;
    RunFinish = 0;
  }
  if (RunFinish == 3) {
    RunSel = 4;
    RunFinish = 0;
  }
  if (RunFinish == 4) {
    RunSel = 1;
    RunFinish = 0;
  }

  if (RunFinish == 99) {
    RunSel = 100;
    RunFinish = 0;
  }
  if (RunFinish == 105) {
    RunSel = 106;
    RunFinish = 0;
  } // Qori selesai, lanjut Tarkhim
  if (RunFinish == 106) {
    RunSel = 100;
    RunFinish = 0;
  } // Tarkhim selesai, lanjut Adzan
  if (RunFinish == 100 and jumat) {
    RunSel = 103;
    RunFinish = 0;
    reset_x = 1;
  } else if (RunFinish == 100) {
    RunSel = 101;
    RunFinish = 0;
  }
  if (RunFinish == 101) {
    RunSel = 102;
    RunFinish = 0;
    reset_x = 1;
  }
  if (RunFinish == 102) {
    RunSel = 104;
    RunFinish = 0;
  }
  if (RunFinish == 103) {
    RunSel = 104;
    RunFinish = 0;
  }
  if (RunFinish == 104) {
    RunSel = 1;
    RunFinish = 0;
  }
}
