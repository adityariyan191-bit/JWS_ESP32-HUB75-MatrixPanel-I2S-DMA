

#ifndef DEFINITION_H
#define DEFINITION_H
//#pragma once
#include "Arduino.h"
#include <EEPROM.h>
#include <ESP32-HUB75-MatrixPanel-I2S-DMA.h>
#include <SPI.h>
#include <Wire.h>
#include <RtcDS3231.h>
extern RtcDS3231<TwoWire> Rtc;
#include <WebServer.h>
#include <Common.h>
#include <WiFiClient.h>
#include <Adafruit_GFX.h>
#include "SholahTimeCalulation.h"
extern SholahTimeCalulation sholat;
#include <WiFi.h>
#include <DFRobotDFPlayerMini.h>


struct pin_config_t {
  int R1_PIN;
  int G1_PIN;
  int B1_PIN;
  int R2_PIN;
  int G2_PIN;
  int B2_PIN;

  int A_PIN;
  int B_PIN;
  int C_PIN;
  int D_PIN;
  int E_PIN;

  int LAT;
  int OE;
  int CLK;

  int BUZZ;
  int BUZZ_ON;
  int BUZZ_OFF;
  int SDA;
  int SCL;

  int RXD2;
  int TXD2;
  int RELAY;
  int SWITCH_PIN;
};
extern pin_config_t ACTIVE_PIN;
// ===================================
// KONFIGURASI PCB A
// ===================================
extern pin_config_t PCB_A;

// ===================================
// KONFIGURASI PCB B
// ===================================
extern pin_config_t PCB_B;

// ===================================
// KONFIGURASI PCB C
// ===================================
extern pin_config_t PCB_C;

// ===================================
// KONFIGURASI PCB D
// ===================================
extern pin_config_t PCB_D;


 


/*HUB75E    NodeMCU 32      RTC DS3231  NodeMCU 32
    --------------------      ----------------------
    R1        2               SCL         33
    G1        15              SDA         32
    B1        4               VCC         3.3V
    R2        16              GND         GND
    G2        27
    B2        17
    A         5
    B         18
    C         19
    D         21
    E         12
    LAT       26
    OE        25
    CLK       22*/

// Definisi pin HUB75 lama (cadangan referensi)
// #define R1_PIN 2
// #define G1_PIN 15
// #define B1_PIN 4
// #define R2_PIN 16
// #define G2_PIN 27
// #define B2_PIN 17

// #define A_PIN  5
// #define B_PIN 18
// #define C_PIN 19
// #define D_PIN 21
// #define E_PIN -1 // Tidak dipakai untuk panel tinggi 32px (isi -1 agar scan 1/16)
            
// #define LAT 26
// #define OE 25
// #define CLK 22

// Definisi pin tambahan lama
// // #define BUZZ 12 // Microten 12 
// #define BUZZ 23 // Boney hijau 23
// // #define RXD2 14
// // #define TXD2 13
// // #define RELAY 12
// #define RXD2 13
// #define TXD2 14
// #define RELAY_PIN 25
// const int SDA_PIN = 32;
// const int SCL_PIN = 33;

#include <Adafruit_GFX.h>

#define PANEL_WIDTH 64 // Lebar piksel tiap modul panel tunggal
#define PANEL_HEIGHT 32 // Tinggi piksel tiap modul panel tunggal
#define PANEL_NUMBER 2 // Jumlah modul panel horizontal bawaan (kolom)
#define FINAL_PANEL_WIDTH (PANEL_WIDTH * PANEL_NUMBER)
#define PANE_HEIGHT PANEL_HEIGHT

extern MatrixPanel_I2S_DMA *DmaDisp;
extern Adafruit_GFX *Disp;

inline uint16_t jwsColor565(uint8_t r, uint8_t g, uint8_t b) {
  return (uint16_t)(((r & 0xF8) << 8) | ((g & 0xFC) << 3) | (b >> 3));
}

extern uint8_t cfg_panel_width;
extern uint8_t cfg_panel_height;
extern uint8_t cfg_panel_count;
extern uint8_t cfg_panel_cols;
extern uint8_t cfg_panel_rows;
extern uint8_t cfg_panel_scan;
extern uint8_t cfg_panel_driver;
extern uint8_t cfg_panel_chain;
extern bool gPanelDmaFallback;
extern DFRobotDFPlayerMini myDFPlayer;
extern float sholatT[];
extern uint16_t ABU;
extern uint16_t PUTIH;
extern uint16_t MERAH;
extern uint16_t KUNING;
extern uint16_t BIRU;
extern uint16_t HIJAU;
extern uint16_t HITAM;
extern uint16_t CIAN;
extern uint16_t PINK;
extern uint16_t KUNING_TUA;
extern uint16_t PINK_MUDA;
extern uint16_t UNGU;
extern uint16_t CUSTOM;

//#define BUZZ 32

extern RtcDateTime now;
extern char weekDay[][7];
extern char monthYear2[][5];

#define EH 1948439.5f 
#define KH 0


extern uint8_t jumlahHariPerBulan[];
extern char namaBulanMasehi[][10];
extern char namaHariMasehi[][7];
extern char namaBulanHijriah[][14];
extern char namaBulanJawa[][12];
extern char namaHariPasaran[][7];

extern TanggalDanWaktu tanggalMasehi;
extern TanggalE tanggalHijriah;
extern TanggalJawa tanggalJawa;
extern JamDanMenit waktuMagrib;

extern WiFiServer server;
extern WiFiClient client;
extern const char *ssid;
extern const char *pw;
extern IPAddress ip;
extern IPAddress netmask;



extern struct_prm Prm;

extern uint8_t Iqomah[8];
extern float floatnow;
extern int8_t SholatNow;
extern boolean azzan;
extern bool gAlarmAudioAktif;
extern uint32_t gAlarmAudioStartMs;
bool isNightDimEfektifAktif();
void sinkronCadanganWaktuPerangkat(const RtcDateTime &dt, bool waktuValid = true);
void simpanWaktuKeRtc(const RtcDateTime &dtSet);
extern uint8_t daynow;
extern boolean jumat;
extern uint8_t reset_x;
extern int RunSel;
extern int RunFinish;
extern char imsak[];
extern char subuh[];
extern char terbit[];
extern char duha[];
extern char duhur[];
extern char asar[];
extern char magrib[];
extern char isya[];
extern unsigned char jame, menite, detike, detikLalu, menitLalu;
extern unsigned char tanggale, bulane, tahune, harie;

extern char HIJRIAH_STR[32];
extern char JAWA_STR[32];
extern int lastDayCache;

#endif
