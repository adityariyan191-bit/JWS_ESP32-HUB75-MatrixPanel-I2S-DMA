
#include <Adafruit_GFX.h>
#include <Bagian_Remot_Wifi.h>
#include <Common.h>
#include <ESP32-HUB75-MatrixPanel-I2S-DMA.h>
#include <ESP32-VirtualMatrixPanel-I2S-DMA.h>
#include <HardwareSerial.h>
#include <PRayer.h>
#include <RtcDS3231.h>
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

RtcDS3231<TwoWire> Rtc(Wire);
#include <ESPmDNS.h>
#include <EEPROM.h>
#include <esp_log.h>
#include <esp_task_wdt.h>

static constexpr uint32_t WDT_TIMEOUT_SEC = 30;

// ===================================
// KONFIGURASI PCB BAWAAN
// Pengaturan awal untuk board yang baru di-flash pertama kali.
// 1 = PCB Tipe A (Merah Microten - Bawaan Sementara)
// 2 = PCB Tipe B (PCB Hijau)
// ===================================
#ifndef DEFAULT_PCB
#define DEFAULT_PCB 1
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
    12, HIGH, LOW,
    // Pin I2C SDA, SCL (PCB Merah: SDA=32, SCL=33)
    32, 33,
    // Pin UART DFPlayer (ESP32 RX=-1, ESP32 TX=1 -> RX DFPlayer)
    -1, 1,
    // Pin Relay amplifier (lewat pin BUSY DFPlayer, -1 = otomatis via audio), Switch AP/STA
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

MatrixPanel_I2S_DMA *DmaDisp = nullptr;
VirtualMatrixPanel *VDisp = nullptr;
Adafruit_GFX *Disp = nullptr;
DFRobotDFPlayerMini myDFPlayer;
RtcDateTime now;
static bool gRtcTerdeteksi = false;
static bool gPernahWaktuRtcValid = false;
static RtcDateTime gCadanganWaktu(2026, 12, 2, 12, 0, 0);
static uint32_t gCadanganWaktuMs = 0;

// Indikator LED diagnostik aktif-LOW pada GPIO 14 (LOW = menyala, HIGH = padam)
#define LED_DIAG_PIN 14
static bool gLedDiagAktif = false;
// Status bus I2C utama dari I2C_ClearBus: 0 = idle HIGH, 1/2 = SCL macet LOW, 3 = SDA macet LOW
static uint8_t gI2cBusErr = 0;
// 0 = RTC normal, 1 = kalender tereset (<2024), 2 = galat baca I2C, 3 = 0x68 NACK (bus HIGH), 4 = bus SDA/SCL macet LOW
static uint8_t gRtcDiagKode = 0;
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
bool gAlarmAudioAktif = false;
uint32_t gAlarmAudioStartMs = 0;
uint8_t daynow = 0;
boolean jumat = false;
uint8_t reset_x = 0;

// Konfigurasi panel LED (dimuat dari NVS/EEPROM 960-969, cadangan konstanta kompilasi)
uint8_t cfg_panel_width = PANEL_WIDTH;
uint8_t cfg_panel_height = PANEL_HEIGHT;
uint8_t cfg_panel_cols = PANEL_NUMBER;
uint8_t cfg_panel_rows = 1;
uint8_t cfg_panel_count = PANEL_NUMBER;
uint8_t cfg_panel_scan = 0;   // 0=1/16, 1=1/8, 2=1/4, 3=1/32, 4=1/20
uint8_t cfg_panel_driver = 0; // 0=SHIFTREG, 1=FM6126A, 2=ICN2038S, 3=MBI5124
uint8_t cfg_panel_chain = 0;  // 0=Tunggal/Normal, 1..8=PANEL_CHAIN_TYPE multi-baris
bool gPanelDmaFallback = false;

AudioConfig PrmAudio;
AudioExtConfig PrmAudioExt;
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
static void salinSekarangKeGlobal() {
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

void sinkronCadanganWaktuPerangkat(const RtcDateTime &dt, bool waktuValid) {
  gCadanganWaktu = dt;
  gCadanganWaktuMs = millis();
  gPernahWaktuRtcValid = waktuValid && (dt.Year() >= 2024 && dt.Year() <= 2099);
  now = dt;
  salinSekarangKeGlobal();
}

bool isNightDimEfektifAktif() {
  if (getDisplayMode() == 4) return true;
  // Tanpa RTC berwaktu valid, jangan mengunci kecerahan ke 2% (5) seolah tengah malam
  if (!gPernahWaktuRtcValid || now.Year() < 2024 || now.Year() > 2099) return false;
  bool nEn = false;
  uint8_t nSh = 22, nSm = 0, nEh = 4, nEm = 0;
  getNightModeSchedule(nEn, nSh, nSm, nEh, nEm);
  return isNightModeActiveNow() ||
         (!nEn && ((floatnow > 23.0f) || (floatnow < 3.5f)));
}

static uint8_t hitungKecerahanEfektif() {
  return isNightDimEfektifAktif() ? 5 : Prm.kecerahan; // 2% dari 255 = 5 saat Mode Malam aktif
}

void matrix_init() {
  if (!Disp || !DmaDisp) return;
  static int16_t kecerahanTerakhir = -1;
  const uint8_t target = hitungKecerahanEfektif();
  if ((int16_t)target != kecerahanTerakhir) {
    DmaDisp->setBrightness8(target);
    kecerahanTerakhir = (int16_t)target;
  }
  DmaDisp->clearScreen();
}

static bool ujiDs3231PadaPin(int sdaPin, int sclPin, uint16_t settleMs = 2);
static void pastikanOsilatorRtcAktif();

void updateTime() {
  static uint32_t terakhirBacaRtc = 0;
  static bool sudahInisialisasi = false;
  const uint32_t sekarangMs = millis();
  if (sudahInisialisasi && (sekarangMs - terakhirBacaRtc) < 200UL) {
    return;
  }
  sudahInisialisasi = true;
  terakhirBacaRtc = sekarangMs;

  static uint32_t terakhirCobaUlangRtc = 0;
  if (!gRtcTerdeteksi && (sekarangMs - terakhirCobaUlangRtc) >= 5000UL) {
    terakhirCobaUlangRtc = sekarangMs;
    if (ujiDs3231PadaPin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL, 2)) {
      gRtcTerdeteksi = true;
      pastikanOsilatorRtcAktif();
    } else {
      gRtcDiagKode = (gI2cBusErr != 0) ? 4 : 3;
    }
  }
  if (gRtcTerdeteksi) {
    RtcDateTime baca = Rtc.GetDateTime();
    if (Rtc.LastError() == 0 && baca.IsValid()) {
      if (baca.Year() >= 2024 && baca.Year() <= 2099) {
        if (gRtcDiagKode >= 2) gRtcDiagKode = 0;
        sinkronCadanganWaktuPerangkat(baca, true);
        return;
      }
      gRtcDiagKode = 1;
    } else if (Rtc.LastError() != 0) {
      gRtcDiagKode = 2;
    }
  }
  // Pertahankan jam berjalan dari cadangan terakhir bila RTC absent/galat sesaat
  now = gCadanganWaktu + (uint32_t)((sekarangMs - gCadanganWaktuMs) / 1000UL);
  salinSekarangKeGlobal();
}

void firstRtc() {
  updateTime();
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

  if (!DmaDisp) return;
  DmaDisp->setBrightness8(hitungKecerahanEfektif());
}

void loadSystemConfig() {
  // EEPROM.begin(2048) sudah dijalankan di awal setup()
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
#if CORE_DEBUG_LEVEL > 0
  Serial.printf("PCB %d buzz=%d(%d/%d) i2c=%d/%d %dx%d (%dx%d=%d)\n", pcb,
                ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_ON, ACTIVE_PIN.BUZZ_OFF,
                ACTIVE_PIN.SDA, ACTIVE_PIN.SCL,
                cfg_panel_width, cfg_panel_height, cfg_panel_cols, cfg_panel_rows, cfg_panel_count);
#endif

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
    PrmAudio.al_trk = 1;
    PrmAudio.sc_trk = 1;
    PrmAudio.vol = 20;
    EEPROM.put(1100, PrmAudio);
    EEPROM.commit();
  }
  loadAudioExtFromEeprom();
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

static void pastikanOsilatorRtcAktif() {
  // Pastikan bit EOSC = 0 agar DS3231 tetap berjalan saat beralih ke baterai VBAT
  Rtc.SetIsRunning(true);
  Rtc.Enable32kHzPin(false);
  Rtc.SetSquareWavePin(DS3231SquareWavePin_ModeNone);
}

static bool pinBebasUntukI2c(int pin) {
  return !pinDipakaiHub75(pin, ACTIVE_PIN) &&
         pin != ACTIVE_PIN.BUZZ && pin != ACTIVE_PIN.RXD2 &&
         pin != ACTIVE_PIN.TXD2 && pin != ACTIVE_PIN.RELAY &&
         pin != ACTIVE_PIN.SWITCH_PIN &&
         !(gLedDiagAktif && pin == LED_DIAG_PIN);
}

static bool ujiDs3231PadaPin(int sdaPin, int sclPin, uint16_t settleMs) {
  if (sdaPin == sclPin || !pinBebasUntukI2c(sdaPin) || !pinBebasUntukI2c(sclPin)) {
    return false;
  }
  Wire.end();
  const int busErr = I2C_ClearBus(sdaPin, sclPin, settleMs);
  if (sdaPin == ACTIVE_PIN.SDA && sclPin == ACTIVE_PIN.SCL) {
    gI2cBusErr = (uint8_t)busErr;
  }
  if (!Wire.begin(sdaPin, sclPin)) return false;
  static const uint32_t kClocks[] = {100000UL, 40000UL, 10000UL};
  for (int coba = 0; coba < 3; coba++) {
    Wire.setClock(kClocks[coba]);
    Wire.beginTransmission(0x68);
    if (Wire.endTransmission() == 0) return true;
    delay(15);
  }
  return false;
}

static bool ledDiagTersedia() {
  return pinBebasUntukI2c(LED_DIAG_PIN) &&
         ACTIVE_PIN.SDA != LED_DIAG_PIN && ACTIVE_PIN.SCL != LED_DIAG_PIN;
}

static uint8_t hitungKodeKedipLed() {
  if (gRtcDiagKode == 4) return 8;                  // 8 kedip: Jalur I2C SDA/SCL macet LOW (0V)
  if (gRtcDiagKode == 3) return 5;                  // 5 kedip: Bus HIGH, RTC DS3231 (0x68) tak membalas ACK
  if (gRtcDiagKode == 2) return 4;                  // 4 kedip: Galat baca/tulis I2C RTC
  if (gRtcDiagKode == 1) return 3;                  // 3 kedip: Kalender RTC sempat tereset (<2024)
  if (!licenseManager.isActivated()) return 6;      // 6 kedip: RTC normal, lisensi belum aktif
  if (WiFi.getMode() == WIFI_STA) {
    return (WiFi.status() == WL_CONNECTED) ? 2 : 7; // 2 kedip: STA online; 7 kedip: STA belum terhubung
  }
  return 1;                                         // 1 kedip: RTC normal, lisensi aktif, Mode AP siap
}

static uint8_t gLedDfKedipSisa = 0;

void picuKedipLedDfPlayer() {
  if (gLedDiagAktif) gLedDfKedipSisa = 2;
}

static void updateLedDiagnostik() {
  if (!gLedDiagAktif) return;
  const uint32_t sekarangMs = millis();
  static uint8_t targetAktif = 0;
  static uint8_t kedipSelesai = 0;
  static bool nyala = false;
  static bool modeDfCepat = false;
  static uint32_t batasMs = 0;

  // Prioritaskan kedip 2x cepat (70 ms ON / 70 ms OFF) saat akan memutar trek DFPlayer
  if (gLedDfKedipSisa > 0 && !modeDfCepat) {
    modeDfCepat = true;
    nyala = false;
    kedipSelesai = 0;
    digitalWrite(LED_DIAG_PIN, HIGH);
    batasMs = sekarangMs;
  }
  if (modeDfCepat) {
    if ((int32_t)(sekarangMs - batasMs) < 0) return;
    if (nyala) {
      nyala = false;
      digitalWrite(LED_DIAG_PIN, HIGH);
      if (gLedDfKedipSisa > 0) gLedDfKedipSisa--;
      if (gLedDfKedipSisa == 0) {
        modeDfCepat = false;
        batasMs = sekarangMs + 450UL;
      } else {
        batasMs = sekarangMs + 70UL;
      }
    } else {
      nyala = true;
      digitalWrite(LED_DIAG_PIN, LOW);
      batasMs = sekarangMs + 70UL;
    }
    return;
  }

  const uint8_t target = hitungKodeKedipLed();
  if (target != targetAktif) {
    targetAktif = target;
    kedipSelesai = 0;
    nyala = false;
    digitalWrite(LED_DIAG_PIN, HIGH);
    batasMs = sekarangMs + 250UL;
    return;
  }
  if ((int32_t)(sekarangMs - batasMs) < 0) return;

  if (nyala) {
    nyala = false;
    digitalWrite(LED_DIAG_PIN, HIGH);
    kedipSelesai++;
    if (kedipSelesai >= targetAktif) {
      kedipSelesai = 0;
      batasMs = sekarangMs + 1800UL;
    } else {
      batasMs = sekarangMs + 280UL;
    }
  } else {
    nyala = true;
    digitalWrite(LED_DIAG_PIN, LOW);
    batasMs = sekarangMs + 220UL;
  }
}

void simpanWaktuKeRtc(const RtcDateTime &dtSet) {
  if (!gRtcTerdeteksi) {
    gRtcTerdeteksi = ujiDs3231PadaPin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL, 20);
  }
  if (gRtcTerdeteksi) {
    pastikanOsilatorRtcAktif();
    Rtc.SetDateTime(dtSet);
    if (Rtc.LastError() != 0) {
      delay(10);
      Rtc.SetDateTime(dtSet);
    }
    gRtcDiagKode = (Rtc.LastError() == 0) ? 0 : 2;
  } else {
    gRtcDiagKode = (gI2cBusErr != 0) ? 4 : 3;
  }
  sinkronCadanganWaktuPerangkat(dtSet, true);
  resetAudioSchedulerTriggers();
}

static void inisialisasiRtcDiBoot() {
  // Deteksi RTC DS3231 sebelum HUB75 DMA & WiFi aktif agar jalur I2C bersih
  bool rtcTerdeteksi = ujiDs3231PadaPin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL, 250);
  if (!rtcTerdeteksi) {
    if (ujiDs3231PadaPin(ACTIVE_PIN.SCL, ACTIVE_PIN.SDA, 2)) {
      const int lama = ACTIVE_PIN.SDA;
      ACTIVE_PIN.SDA = ACTIVE_PIN.SCL;
      ACTIVE_PIN.SCL = lama;
      rtcTerdeteksi = true;
    } else {
      static const int8_t kI2cKandidat[] = {32, 33, 23, 13, 14};
      for (size_t a = 0; a < sizeof(kI2cKandidat) && !rtcTerdeteksi; a++) {
        for (size_t b = 0; b < sizeof(kI2cKandidat) && !rtcTerdeteksi; b++) {
          if (a == b) continue;
          const int cSda = kI2cKandidat[a];
          const int cScl = kI2cKandidat[b];
          if (cSda == ACTIVE_PIN.SDA && cScl == ACTIVE_PIN.SCL) continue;
          if (ujiDs3231PadaPin(cSda, cScl, 2)) {
            ACTIVE_PIN.SDA = cSda;
            ACTIVE_PIN.SCL = cScl;
            rtcTerdeteksi = true;
          }
        }
      }
    }
    if (!rtcTerdeteksi) {
      Wire.end();
      Wire.begin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL);
    }
  }

  gRtcTerdeteksi = rtcTerdeteksi;
  const RtcDateTime waktuAwal(2026, 12, 2, 12, 0, 0);
  if (rtcTerdeteksi) {
    pastikanOsilatorRtcAktif();
    RtcDateTime baca(0);
    uint8_t errBaca = 1;
    for (int coba = 0; coba < 3; coba++) {
      baca = Rtc.GetDateTime();
      errBaca = Rtc.LastError();
      if (errBaca == 0 && baca.IsValid()) break;
      delay(15);
    }
    const bool kalenderValid = (errBaca == 0) && baca.IsValid() &&
                               baca.Year() >= 2024 && baca.Year() <= 2099;
    if (kalenderValid) {
      if (!Rtc.IsDateTimeValid() && Rtc.LastError() == 0) {
        const RtcDateTime bacaUlang = Rtc.GetDateTime();
        if (Rtc.LastError() == 0 && bacaUlang.IsValid() && bacaUlang.Year() >= 2024) {
          baca = bacaUlang;
          Rtc.SetDateTime(baca);
        }
      }
      gRtcDiagKode = 0;
      sinkronCadanganWaktuPerangkat(baca, true);
    } else if (errBaca == 0) {
      gRtcDiagKode = 1;
      Rtc.SetDateTime(waktuAwal);
      sinkronCadanganWaktuPerangkat(waktuAwal, true);
    } else {
      gRtcDiagKode = 2;
      sinkronCadanganWaktuPerangkat(waktuAwal, false);
    }
  } else {
    gRtcDiagKode = (gI2cBusErr != 0) ? 4 : 3;
    sinkronCadanganWaktuPerangkat(waktuAwal, false);
  }
}

void setup() {
  startTime = millis();
  EEPROM.begin(2048);

  // 1. Muat konfigurasi sistem, NVS/LittleFS, dan status lisensi ECDSA sebelum HUB75 & UART
  beginStorage();
  loadSystemConfig();
  const bool dfPakaiUart0 = (ACTIVE_PIN.RXD2 == 1 || ACTIVE_PIN.TXD2 == 1 ||
                             ACTIVE_PIN.RXD2 == 3 || ACTIVE_PIN.TXD2 == 3);
  if (dfPakaiUart0) {
    // Matikan log IDF dan lepaskan UART0 penuh lalu tahan pin 1 HIGH sebelum dipakai 9600 baud DFPlayer
    esp_log_level_set("*", ESP_LOG_NONE);
    Serial.end();
    if (ACTIVE_PIN.TXD2 != -1) {
      digitalWrite(ACTIVE_PIN.TXD2, HIGH);
      pinMode(ACTIVE_PIN.TXD2, OUTPUT);
    }
  } else {
    Serial.begin(115200);
  }
  if (ACTIVE_PIN.BUZZ != -1) {
    pinMode(ACTIVE_PIN.BUZZ, OUTPUT);
    digitalWrite(ACTIVE_PIN.BUZZ, ACTIVE_PIN.BUZZ_OFF);
  }
  gLedDiagAktif = ledDiagTersedia();
  if (gLedDiagAktif) {
    pinMode(LED_DIAG_PIN, OUTPUT);
    digitalWrite(LED_DIAG_PIN, HIGH); // Awal padam (logika aktif LOW)
  }
  licenseManager.begin();
  loadJwsConfig();
  inisialisasiRtcDiBoot();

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

  const uint32_t bootNum = recordBootMode(runMode);
#if CORE_DEBUG_LEVEL > 0
  Serial.printf("%s|%s|lic=%d|boot=%lu\n",
                runMode == JWS_MODE_STA ? "STA" : "AP",
                licenseManager.getDeviceId().c_str(),
                licenseManager.isActivated() ? 1 : 0,
                (unsigned long)bootNum);
#else
  (void)bootNum;
#endif

  // 4. Inisialisasi panel HUB75 lebih awal agar status koneksi & tes panel/lisensi langsung tampil
  if (cfg_panel_width < 16 || cfg_panel_width > 128) cfg_panel_width = PANEL_WIDTH;
  if (cfg_panel_height < 8 || cfg_panel_height > 128) cfg_panel_height = PANEL_HEIGHT;
  cfg_panel_cols = constrain(cfg_panel_cols, (uint8_t)1, (uint8_t)6);
  cfg_panel_rows = constrain(cfg_panel_rows, (uint8_t)1, (uint8_t)6);
  cfg_panel_count = (uint8_t)(cfg_panel_cols * cfg_panel_rows);
  const uint32_t totalPx =
      (uint32_t)cfg_panel_width * cfg_panel_cols * (uint32_t)cfg_panel_height * cfg_panel_rows;

  bool dmaOk = false;
  for (int coba = 0; coba < 3 && !dmaOk; coba++) {
    const bool fallback = (coba >= 1) || (totalPx > 24576UL);
    if (fallback && coba == 0) continue;
    HUB75_I2S_CFG cfg;
    cfg.mx_width = (coba == 2) ? PANEL_WIDTH : cfg_panel_width;
    cfg.mx_height = (coba == 2) ? PANEL_HEIGHT : cfg_panel_height;
    cfg.chain_length = fallback ? 1 : cfg_panel_count;
    cfg.double_buff = !fallback && (totalPx <= 8192UL);
    cfg.clkphase = false;
    if (cfg_panel_driver == 1) cfg.driver = HUB75_I2S_CFG::FM6126A;
    else if (cfg_panel_driver == 2) cfg.driver = HUB75_I2S_CFG::ICN2038S;
    else if (cfg_panel_driver == 3) cfg.driver = HUB75_I2S_CFG::MBI5124;
    cfg.gpio = {
        (signed char)ACTIVE_PIN.R1_PIN, (signed char)ACTIVE_PIN.G1_PIN,
        (signed char)ACTIVE_PIN.B1_PIN, (signed char)ACTIVE_PIN.R2_PIN,
        (signed char)ACTIVE_PIN.G2_PIN, (signed char)ACTIVE_PIN.B2_PIN,
        (signed char)ACTIVE_PIN.A_PIN,  (signed char)ACTIVE_PIN.B_PIN,
        (signed char)ACTIVE_PIN.C_PIN,  (signed char)ACTIVE_PIN.D_PIN,
        (signed char)ACTIVE_PIN.E_PIN,  (signed char)ACTIVE_PIN.LAT,
        (signed char)ACTIVE_PIN.OE,     (signed char)ACTIVE_PIN.CLK};
    delete DmaDisp;
    DmaDisp = new MatrixPanel_I2S_DMA(cfg);
    dmaOk = DmaDisp && DmaDisp->begin();
    if (!dmaOk) {
      delete DmaDisp;
      DmaDisp = nullptr;
    } else if (fallback) {
      gPanelDmaFallback = true;
    }
  }
  if (dmaOk && DmaDisp) {
    DmaDisp->setBrightness8(Prm.kecerahan);

    if (!gPanelDmaFallback && (cfg_panel_rows > 1 || cfg_panel_chain > 0)) {
      const uint8_t chainCode = (cfg_panel_chain > 0 && cfg_panel_chain <= 8)
                                    ? cfg_panel_chain
                                    : (uint8_t)CHAIN_TOP_LEFT_DOWN_ZZ;
      VDisp = new VirtualMatrixPanel(
          *DmaDisp, cfg_panel_rows, cfg_panel_cols, cfg_panel_width, cfg_panel_height,
          (PANEL_CHAIN_TYPE)chainCode);
      if (cfg_panel_height == 16 && cfg_panel_scan == 2) {
        VDisp->setPhysicalPanelScanRate(FOUR_SCAN_16PX_HIGH);
      } else if (cfg_panel_height == 32 && cfg_panel_scan == 1) {
        VDisp->setPhysicalPanelScanRate(FOUR_SCAN_32PX_HIGH);
      } else if (cfg_panel_height == 64 && cfg_panel_scan == 0) {
        VDisp->setPhysicalPanelScanRate(FOUR_SCAN_64PX_HIGH);
      }
      Disp = VDisp;
    } else {
      Disp = DmaDisp;
    }

    ABU = jwsColor565(128, 128, 128);
    PUTIH = jwsColor565(255, 255, 255);
    MERAH = jwsColor565(255, 0, 0);
    KUNING = jwsColor565(255, 255, 0);
    BIRU = jwsColor565(0, 0, 255);
    HIJAU = jwsColor565(0, 255, 0);
    HITAM = jwsColor565(0, 0, 0);
    CIAN = jwsColor565(0, 255, 255);
    PINK = jwsColor565(255, 0, 255);
    KUNING_TUA = jwsColor565(255, 165, 0);
    PINK_MUDA = jwsColor565(255, 192, 203);
    UNGU = jwsColor565(128, 0, 128);
    CUSTOM = jwsColor565(255, 255, 255);
    DmaDisp->clearScreen();
    drawImmediateStatusScreen("JWS AL-JANNAH",
                              runMode == JWS_MODE_STA ? "MODE STA ONLINE" : "MODE AP: SETUP WIFI");
  } else {
    Disp = nullptr;
#if CORE_DEBUG_LEVEL > 0
    Serial.println("[HUB75] DMA gagal; lanjutkan WiFi AP tanpa panel");
#endif
  }

  // 5. Mode WiFi Tunggal Aktif (DILARANG WIFI_AP_STA) berbasis NVS wifi_creds
  if (runMode == JWS_MODE_STA) {
    initWifiStaMode(wifiCreds);
  } else {
    initWifiApMode(wifiCreds);
  }

  // 5. Inisialisasi Relay Amplifier & DFPlayer Mini
  if (ACTIVE_PIN.RELAY != -1) {
    pinMode(ACTIVE_PIN.RELAY, OUTPUT);
    digitalWrite(ACTIVE_PIN.RELAY, LOW);
  }

  if (ACTIVE_PIN.RXD2 != -1 || ACTIVE_PIN.TXD2 != -1) {
    HardwareSerial &dfUart = dfPakaiUart0 ? Serial : Serial2;
    dfUart.begin(9600, SERIAL_8N1, ACTIVE_PIN.RXD2, ACTIVE_PIN.TXD2);
    audioSetUart(&dfUart);
    delay(350);
    if (dfPakaiUart0) {
      // Tutup sisa frame acak 115200 baud dari ROM bootloader ESP32 pada pin TX0 sebelum kirim perintah 9600 baud
      dfUart.write((uint8_t)0xEF);
      dfUart.write((uint8_t)0xEF);
      dfUart.flush();
      delay(30);
    }
    const bool pakaiAck = (ACTIVE_PIN.RXD2 != -1);
    bool dfPlayerReady = false;
    if (pakaiAck) {
      for (int i = 0; i < 2; i++) {
        if (myDFPlayer.begin(dfUart, true, true)) {
          dfPlayerReady = true;
          break;
        }
        delay(250);
      }
    }
    if (!dfPlayerReady) {
      // Mode satu arah TX-only (RXD2 == -1 seperti PCB A pin 1): pakai UART0 native tanpa reset ulang
      myDFPlayer.begin(dfUart, false, false);
      delay(250);
      dfPlayerReady = true;
    }
    audioSetVolume(PrmAudio.vol);
    (void)dfPlayerReady;
  }
#if CORE_DEBUG_LEVEL > 0
  Serial.printf("RTC Boot: %02d/%02d/%04d %02d:%02d:%02d (det=%d val=%d err=%u)\n",
                now.Day(), now.Month(), now.Year(),
                now.Hour(), now.Minute(), now.Second(),
                gRtcTerdeteksi ? 1 : 0,
                gPernahWaktuRtcValid ? 1 : 0,
                (unsigned)Rtc.LastError());
#endif
  update_All_data();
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
  // Aktifkan Watchdog Hardware 30 detik agar perangkat pulih otomatis bila I2C/socket macet
  esp_task_wdt_init(WDT_TIMEOUT_SEC, true);
  esp_task_wdt_add(NULL);
}

void check_audio_timers() {
  updateAudioScheduler();
}

void loop() {
  esp_task_wdt_reset();
  // Deteksi tombol BOOT fisik (tahan GPIO 0 >= 3 detik saat STA untuk kembali ke Mode AP)
  if (gpioSwitch.pollSwitchChanged()) {
    drawImmediateStatusScreen("KE MODE AP...", "RESTARTING...");
    saveStaModeFlags(false, false, true, true);
    saveLastModeBeforeRestart(JWS_MODE_AP);
    delay(250);
    ESP.restart();
  }

  updateLedDiagnostik();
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

  // Panel DMA tunggal (>8192 px) dibatasi ~30 FPS (33 ms) agar bebas kedip; <=8192 px tetap 60 FPS
  static uint32_t lastRenderMs = 0;
  const uint32_t nowMs = millis();
  const uint32_t totalPx =
      (uint32_t)cfg_panel_width * cfg_panel_cols * cfg_panel_height * cfg_panel_rows;
  const uint32_t jedaFrameMs = (totalPx > 8192UL) ? 33UL : 16UL;
  if (Disp && DmaDisp && (nowMs - lastRenderMs) >= jedaFrameMs) {
    lastRenderMs = nowMs;

    // Kunci perangkat jika belum teraktivasi atau tampilkan layar tes panel / banner
    if (!renderLedOverlayOrLock(
            licenseManager.isActivated(), licenseManager.getDeviceId(),
            licenseManager.getLicenseEpoch())) {
      if (screen_off) {
        Disp->fillScreen(0);
        DmaDisp->flipDMABuffer();
      } else {
        DmaDisp->flipDMABuffer();
        matrix_init();
        informasi(550, 620, (RunSel == 105 || RunSel == 106) ? RunSel : 1); // Pesan Bulan / Nama Masjid (tetap tampil saat Qori/Tarkhim tanpa kaligrafi)
        informasi(100, 240, 2); // Info 1
        informasi(250, 390, 3); // Info 2
        informasi(400, 540, 4); // Info 3

        informasi(630, 700, 102); // Teks Sholat
        informasi(710, 780, 103); // Teks Jumat

        drawQori(105);
        drawTarkhim(106);
        drawImsak(107);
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
  if (RunFinish == 104 || RunFinish == 107) {
    RunSel = 1;
    RunFinish = 0;
  }
}
