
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

HardwareSerial mySerial(2); // Use Serial2
RtcDS3231<TwoWire> Rtc(Wire);
#include <ESPmDNS.h>

#include "Fonts/Tahoma5.h"
#include "Fonts/Tahoma8.h"
#include <EEPROM.h>
#include <Fonts/Angka_6x15.h>
#include <Fonts/Digital4x7B.h>
#include <Fonts/Font5x7.h> //ok

// ===================================
// DEFAULT PCB CONFIGURATION
// Setup default untuk board yang baru di-flash pertama kali.
// 1 = PCB Tipe A (Default lama)
// 2 = PCB Tipe B
// ===================================
#define DEFAULT_PCB 1

// ===================================
// KONFIGURASI PCB A
// ===================================
pin_config_t PCB_A = {
    // RGB pins
    2, 15, 4, 16, 27, 17,
    // ABCD
    5, 18, 19, 21, -1,
    // LAT OE CLK
    26, 25, 22,
    // BUZZ, ON, OFF
    12, LOW, HIGH,
    // I2C
    33, 32,
    // UART DFPlayer
    14, 13,
    // RELAY (via BUSY)
    -1};

// ===================================
// KONFIGURASI PCB B
// ===================================
pin_config_t PCB_B = {
    // RGB pins
    2, 15, 4, 16, 27, 17,
    // ABCD
    5, 18, 19, 21, -1,
    // LAT OE CLK
    26, 25, 22,
    // BUZZ, ON, OFF
    23, HIGH, LOW,
    // I2C
    33, 32,
    // UART DFPlayer
    13, 14,
    // RELAY
    12};

// ===================================
// KONFIGURASI PCB C (Placeholder)
// ===================================
pin_config_t PCB_C = {
    // RGB pins
    2, 15, 4, 16, 27, 17,
    // ABCD
    5, 18, 19, 21, -1,
    // LAT OE CLK
    26, 25, 22,
    // BUZZ, ON, OFF
    12, HIGH, LOW, // Different buzz pin
    // I2C
    23, 13, // Different I2C pins
    // UART DFPlayer
    14, 27,
    // RELAY
    -1};

// ===================================
// KONFIGURASI PCB D (Placeholder)
// ===================================
pin_config_t PCB_D = {
    // RGB pins
    2, 15, 4, 16, 27, 17,
    // ABCD
    5, 18, 19, 21, -1,
    // LAT OE CLK
    26, 25, 22,
    // BUZZ, ON, OFF
    23, HIGH, LOW,
    // I2C
    32, 33,
    // UART DFPlayer
    1, -1,
    // RELAY
    -1};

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
String ssid_str = "AL_JANNAH_JWS";
String pw_str = "123456789";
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

// Panel LED config (loaded from EEPROM 960-964, defaults to compile-time
// defines)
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

// Color definitions moved to after Disp initialization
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
  unsigned int temp_int;
  RtcDateTime now = Rtc.GetDateTime();

  temp_int = now.Year() - 2000;
  tahune = temp_int;
  bulane = now.Month();
  tanggale = now.Day();
  harie = now.DayOfWeek();
  jame = now.Hour();
  menite = now.Minute();
  detike = now.Second();
}

void matrix_init() {
  if (!Disp) return;
  Disp->setBrightness8(Prm.kecerahan);
  Disp->clearScreen();
}
void scan() {
  if (!Disp) return;
  static uint16_t lsRn;
  uint16_t Tmr = millis();
  if ((int)now.Minute() == 0) {
    Disp->fillScreen(0);
  }
}

void updateTime() {
  RtcDateTime now = Rtc.GetDateTime();
  floatnow =
      (float)now.Hour() + (float)now.Minute() / 60 + (float)now.Second() / 3600;
  daynow = now.DayOfWeek(); // load day Number
}

void Timer_Minute(int repeat_time) // load every  1 minute
{
  static uint16_t lsRn;
  uint16_t Tmr = millis();
  if ((Tmr - lsRn) > (repeat_time * 60000)) {
    lsRn = Tmr;
    update_All_data();
  }
}

void update_All_data() {
  uint8_t date_cor = 0;
  updateTime();
  sholatCal(); // load Sholah Time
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

  // Load SSID
  String s = bacaEEPROMString(800, 31);
  if (s != "")
    ssid_str = s;

  // Load Password
  String p = bacaEEPROMString(850, 63);
  if (p != "")
    pw_str = p;

  // Load Hide SSID Status
  hide_ssid_val = EEPROMReadint(920) == 1;

  // Load Saved Default PCB
  uint8_t default_pcb = EEPROMReadint(940);
  if (default_pcb != 1 && default_pcb != 2) {
    default_pcb = DEFAULT_PCB;
  }

  // Load Active PCB Config
  uint8_t pcb = EEPROMReadint(950);

  // Jika EEPROM masih kosong (255) atau invalid, gunakan default_pcb
  if (pcb < 1 || pcb > 4) {
    pcb = default_pcb;
  }

  if (pcb == 2) {
    ACTIVE_PIN = PCB_B;
    Serial.println("Loaded System Config: PCB B");
  } else if (pcb == 3) {
    ACTIVE_PIN = PCB_C;
    Serial.println("Loaded System Config: PCB C");
  } else if (pcb == 4) {
    ACTIVE_PIN = PCB_D;
    Serial.println("Loaded System Config: PCB D");
  } else {
    ACTIVE_PIN = PCB_A;
    Serial.println("Loaded System Config: PCB A");
  }

  // Load Panel LED Config from EEPROM 960-964
  // 0xFF (255) = uninitialized flash => use compile-time defaults
  uint8_t pw_e = EEPROMReadint(960);
  uint8_t ph_e = EEPROMReadint(961);
  uint8_t pc_e = EEPROMReadint(962);
  uint8_t ps_e = EEPROMReadint(963);
  uint8_t pd_e = EEPROMReadint(964);
  if (pw_e >= 8 && pw_e < 255)
    cfg_panel_width = pw_e;
  if (ph_e >= 8 && ph_e < 255)
    cfg_panel_height = ph_e;
  if (pc_e >= 1 && pc_e < 32)
    cfg_panel_count = pc_e;
  if (ps_e < 4)
    cfg_panel_scan = ps_e; // only 0-3 are valid
  if (pd_e < 10)
    cfg_panel_driver = pd_e; // only 0-9 are valid
  Serial.printf("Panel: %dx%d x%d chain, scan=%d driver=%d\n", cfg_panel_width,
                cfg_panel_height, cfg_panel_count, cfg_panel_scan,
                cfg_panel_driver);

  // Load Audio Config from EEPROM 1100
  EEPROM.get(1100, PrmAudio);
  if (PrmAudio.vol > 30) { // Uninitialized or invalid val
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

void setup() {
  startTime = millis();
  EEPROM.begin(2048);
  Serial.begin(115200);

  // 1. Baca saklar fisik GPIO 34 dengan debounce 100ms sebelum inisialisasi WiFi
  const JwsRunMode runMode = gpioSwitch.readInitialMode();
  Serial.printf("GPIO %d initial mode: %s\n", MODE_SWITCH_PIN,
                runMode == JWS_MODE_STA ? "STA (LOW)" : "AP (HIGH)");

  // 2. Load konfigurasi PCB, panel, NVS, LittleFS, dan status lisensi HMAC
  loadSystemConfig();
  beginStorage();
  loadJwsConfig();
  licenseManager.begin();
  const uint32_t bootNum = recordBootMode(runMode);
  Serial.printf("Device ID: %s | Licensed: %s (%s) | Boot #%lu\n",
                licenseManager.getDeviceId().c_str(),
                licenseManager.isActivated() ? "YES" : "NO",
                licenseManager.getTier().c_str(),
                (unsigned long)bootNum);

  // 3. Inisialisasi panel HUB75 lebih awal agar status koneksi & lisensi langsung tampil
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
    Serial.println("****** !KABOOM! I2S memory allocation failed ***********");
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
                            runMode == JWS_MODE_STA ? "MODE STA ONLINE" : "MODE AP LOKAL");

  // 4. Single-Active Mode WiFi (NO WIFI_AP_STA) berbasis NVS wifi_creds
  WifiCreds wifiCreds;
  loadWifiCreds(wifiCreds);
  ssid_str = wifiCreds.apSsid;
  pw_str = wifiCreds.apPassword;
  hide_ssid_val = wifiCreds.hideSsid;

  if (runMode == JWS_MODE_STA) {
    initWifiStaMode(wifiCreds);
  } else {
    initWifiApMode(wifiCreds);
  }

  // 5. Setup RTC I2C & DFPlayer Mini
  int rtn = I2C_ClearBus();
  if (rtn == 0) {
    Wire.begin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL);
  }

  Rtc.Begin();
  Serial.println("\n--- I2C Scanner ---");
  byte count = 0;
  for (byte i = 8; i < 120; i++) {
    Wire.beginTransmission(i);
    if (Wire.endTransmission() == 0) {
      Serial.print("I2C device found at address 0x");
      Serial.println(i, HEX);
      count++;
      delay(1);
    }
  }
  if (count == 0) Serial.println("NO I2C DEVICES FOUND! (Cek Kabel RTC)");
  Serial.println("-------------------");

  Serial2.begin(9600, SERIAL_8N1, ACTIVE_PIN.RXD2, ACTIVE_PIN.TXD2);

  if (ACTIVE_PIN.RELAY != -1) {
    pinMode(ACTIVE_PIN.RELAY, OUTPUT);
    digitalWrite(ACTIVE_PIN.RELAY, LOW);
  }

  if (!Rtc.GetIsRunning()) {
    Rtc.SetIsRunning(true);
  }
  Rtc.Enable32kHzPin(false);
  Rtc.SetSquareWavePin(DS3231SquareWavePin_ModeNone);
  Serial.println("Setup RTC selesai");

  Serial.println("Attempting DFPlayer begin...");
  mySerial.begin(9600, SERIAL_8N1, ACTIVE_PIN.RXD2, ACTIVE_PIN.TXD2);
  delay(2000);
  bool dfPlayerReady = false;
  for (int i = 0; i < 3; i++) {
    if (myDFPlayer.begin(mySerial)) {
      Serial.println("DFPlayer OK");
      dfPlayerReady = true;
      break;
    } else {
      Serial.println("DFPlayer failed, retrying...");
      delay(500);
    }
  }
  if (!dfPlayerReady) {
    Serial.println("DFPlayer failed after retries");
  }

  firstRtc();
  SavePrm();
  updateTime();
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
  // Deteksi perubahan posisi saklar fisik GPIO 34 (debounce 150ms non-blocking)
  if (gpioSwitch.pollSwitchChanged()) {
    Serial.println("Switch GPIO 34 changed -> Switching mode & restarting...");
    drawImmediateStatusScreen("SWITCHING MODE...", "RESTARTING...");
    saveLastModeBeforeRestart(gpioSwitch.initialMode());
    delay(150);
    ESP.restart();
  }

  handleCloudTasks();
  handleWebServer();
  if (WiFi.getMode() != WIFI_OFF) {
    SerialWifi();
  }
  updateTime();
  Timer_Minute(1);

  static uint32_t lastRtcPrint = 0;
  if (millis() - lastRtcPrint >= 1000) {
    lastRtcPrint = millis();
    Serial.printf("RTC Time: %02d/%02d/20%02d %02d:%02d:%02d\n", tanggale, bulane, tahune, jame, menite, detike);
  }

  // Kunci perangkat jika belum teraktivasi atau tampilkan status koneksi/update di LED
  if (renderLedOverlayOrLock(licenseManager.isActivated(), licenseManager.getDeviceId())) {
    return;
  }

  if (screen_off) {
    Disp->fillScreen(0);
    Disp->flipDMABuffer();
    return;
  }

  Disp->flipDMABuffer();
  scan();
  matrix_init();
  check_azzan();
  check_audio_timers();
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
  } // Qori done, next Tarkhim
  if (RunFinish == 106) {
    RunSel = 100;
    RunFinish = 0;
  } // Tarkhim done, next Azan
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
