
#include <ESP32-HUB75-MatrixPanel-I2S-DMA.h>
#include <Bagian_Remot_Wifi.h>
#include <PRayer.h>
#include <Tampilan.h>
#include <Common.h>
#include <SPI.h>
#include <Wire.h>
#include <RtcDS3231.h>
#include <WebServer.h>
#include <WiFiClient.h>
#include <Adafruit_GFX.h>
#include <HardwareSerial.h>
HardwareSerial mySerial(2); // Use Serial2
RtcDS3231<TwoWire> Rtc(Wire);
#include <EEPROM.h>
#include <Fonts/BigNumber.h> //ok
#include <Fonts/Font5x7.h> //ok
#include <Fonts/Angka_6x15.h>
#include "Fonts/Tahoma8.h"
#include "Fonts/Tahoma5.h"
#include <Fonts/Digital4x7B.h>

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
  // BUZZ
  12,
  // I2C
  32, 33,
  // UART DFPlayer
  1, -1,
  // RELAY (via BUSY)
  -1
};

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
  // BUZZ
  23,
  // I2C
  32, 33,
  // UART DFPlayer
  13, 14,
  // RELAY
  12
};

pin_config_t ACTIVE_PIN;

MatrixPanel_I2S_DMA *Disp = nullptr;
DFRobotDFPlayerMini myDFPlayer;
RtcDateTime now;
char weekDay[][7] = {"AHAD", "SENIN", "SELASA", "RABU", "KAMIS", "JUM'AT", "SABTU", "AHAD"}; 
char monthYear2[][5] = { "DES", "JAN", "FEB", "MAR", "APR", "MEI", "JUN", "JUL", "AGT", "SEP", "OKT", "NOV", "DES" };
#define EH          1948439.5f 
#define KH   0


uint8_t jumlahHariPerBulan[] = { 31, 28, 31, 30, 31, 30, 31, 31,30, 31, 30, 31};
char namaBulanMasehi[][10] = {"Januari", "Februari", "Maret","April", "Mei", "Juni", "Juli", "Agustus", "September", "Oktober","November", "Desember"};
char namaHariMasehi[][7] = {"Minggu", "Senin", "Selasa", "Rabu","Kamis", "Jum'at", "Sabtu",};
char namaBulanHijriah[][14] = {"Muharram", "Safar", "R.awal","R.Akhir", "J.Awal", "J.Akir", "Rajab","Sya'ban", "Ramadhan", "Syawal","D.kaidah", "D.hijjah"};
char namaBulanJawa[][12] = { "Sura", "Sapar", "Mulud", "Bakda Mulud", "Jumadilawal", "Jumadilakir", "Rejeb", "Ruwah", "Pasa", "Sawal", "Sela", "Besar"};
char namaHariPasaran[][7] = {"LEGI", "PAHING", "PON", "WAGE", "KLIWON"};

TanggalDanWaktu tanggalMasehi;
TanggalE tanggalHijriah;
TanggalJawa tanggalJawa;
JamDanMenit waktuMagrib;


WiFiServer server(137);
WiFiClient client;
const char *ssid = "AL_BAROKAH_JWS";
const char *pw   = "123456789";  
IPAddress ip(11, 11, 11, 11);
IPAddress netmask(255, 255, 255, 0);


struct_prm  Prm;
float sholatT[8]  = {0, 0, 0, 0, 0, 0, 0, 0};
uint8_t Iqomah[8] = {0, 0, 0, 0, 0, 0, 0, 0};
float floatnow = 0;int8_t SholatNow = -1;boolean azzan    = false;
uint8_t daynow = 0;boolean jumat    = false;uint8_t reset_x = 0;
int         RunSel    = 1;int         RunFinish = 0 ;
char imsak [6];char subuh [6];char terbit[6];char duha  [6];
char duhur [6];char asar  [6];char magrib[6];char isya  [6];
unsigned char jame,menite,detike,detikLalu,menitLalu;
unsigned char tanggale,bulane,tahune,harie;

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
void firstRtc()
  {
  unsigned int temp_int;
  RtcDateTime now = Rtc.GetDateTime();

  temp_int=now.Year()-2000;
  tahune=temp_int;
  bulane=now.Month();
  tanggale=now.Day();
  harie=now.DayOfWeek();
  jame=now.Hour();
  menite=now.Minute();
  detike=now.Second(); 
  }


void matrix_init(){Disp->setBrightness8(Prm.kecerahan); Disp->clearScreen();}
void scan(){
      static uint16_t   lsRn;
      uint16_t     Tmr = millis();
    if ((int)now.Minute() == 0){   
        Disp->fillScreen(0);
  }
}

void updateTime()
{ RtcDateTime now = Rtc.GetDateTime();
  floatnow = (float)now.Hour() + (float)now.Minute() / 60 + (float)now.Second() / 3600;
  daynow   = now.DayOfWeek();    // load day Number
}

void Timer_Minute(int repeat_time) //load every  1 minute
{
  static uint16_t   lsRn;
  uint16_t          Tmr = millis();
  if ((Tmr - lsRn) > (repeat_time * 60000))
  {
    lsRn = Tmr;
    update_All_data();
  }
}


void update_All_data()
{
  uint8_t   date_cor = 0;
  updateTime();
  sholatCal();                                                // load Sholah Time
  islam();

   if ((floatnow > (float)23) or (floatnow < (float)3.5) )  {Disp->setBrightness8(10);}
    else                                                   {Disp->setBrightness8(Prm.kecerahan);}
}



void modeConfig() {
  Serial.println("\n=== MODE CONFIG ===");
  Serial.println("Pilih Board:");
  Serial.println("1 = PCB A");
  Serial.println("2 = PCB B");
  Serial.print("Pilihan: ");

  while (Serial.available() == 0) {
    delay(10);
  }

  int pilihan = Serial.parseInt();

  if (pilihan == 1) {
    ACTIVE_PIN = PCB_A;
    Serial.println("PCB A dipilih!");
  } 
  else if (pilihan == 2) {
    ACTIVE_PIN = PCB_B;
    Serial.println("PCB B dipilih!");
  } 
  else {
    Serial.println("Input salah. Default PCB A.");
    ACTIVE_PIN = PCB_A;
  }

  delay(1000);
}








void setup() {
  Serial.begin(115200);

  // Masuk mode config dulu
  modeConfig();

  int rtn = I2C_ClearBus(); // clear the I2C bus first before calling Wire.begin()
  if (rtn != 0) {
    if (rtn == 1) {
    } else if (rtn == 2) {
    } else if (rtn == 3) {
    }
  } else { // bus clear, re-enable Wire, now can start Wire Arduino master
    Wire.begin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL);
  }

  Rtc.Begin();

  // Lanjut setup JWS
  // initJWS(); // Function not defined
  //  mySerial.begin(9600);
  Serial2.begin(9600, SERIAL_8N1, ACTIVE_PIN.RXD2, ACTIVE_PIN.TXD2);
    

    if (ACTIVE_PIN.RELAY != -1) {
    pinMode(ACTIVE_PIN.RELAY, OUTPUT);
}

  if (!Rtc.GetIsRunning()) {
    Rtc.SetIsRunning(true);
  }

   Rtc.Enable32kHzPin(false);
   Rtc.SetSquareWavePin(DS3231SquareWavePin_ModeNone);
   Serial.println("Setup RTC selesai");
   


  Serial.println("Attempting DFPlayer begin...");
    mySerial.begin(9600, SERIAL_8N1, ACTIVE_PIN.RXD2, ACTIVE_PIN.TXD2);
   delay(15000); // Give DFPlayer more time to initialize
   bool dfPlayerReady = false;
   for(int i = 0; i < 5; i++) {
     if (myDFPlayer.begin(mySerial)) {
       Serial.println("DFPlayer OK");
       dfPlayerReady = true;
       break;
     } else {
       Serial.println("DFPlayer failed, retrying...");
       delay(2000);
     }
   }
   if (!dfPlayerReady) {
     Serial.println("DFPlayer failed after retries");
   }
   EEPROM.begin(4096);
   firstRtc();
   WiFi.mode(WIFI_AP);
   WiFi.softAPConfig(ip, ip, netmask);
   WiFi.softAP(ssid, pw);
   server.begin(); 
   HUB75_I2S_CFG mxconfig;mxconfig.mx_height = PANEL_HEIGHT;mxconfig.chain_length = PANEL_NUMBER;
   mxconfig.double_buff = true; 
   mxconfig.clkphase = false;
  //  mxconfig.gpio = {R1_PIN, G1_PIN, B1_PIN, R2_PIN, G2_PIN, B2_PIN,
  //                     A_PIN, B_PIN, C_PIN, D_PIN, E_PIN,
  //                     LAT, OE, CLK};
    mxconfig.gpio = {(signed char)ACTIVE_PIN.R1_PIN, (signed char)ACTIVE_PIN.G1_PIN, (signed char)ACTIVE_PIN.B1_PIN,
                     (signed char)ACTIVE_PIN.R2_PIN, (signed char)ACTIVE_PIN.G2_PIN, (signed char)ACTIVE_PIN.B2_PIN,
                     (signed char)ACTIVE_PIN.A_PIN, (signed char)ACTIVE_PIN.B_PIN, (signed char)ACTIVE_PIN.C_PIN,
                     (signed char)ACTIVE_PIN.D_PIN, (signed char)ACTIVE_PIN.E_PIN,
                     (signed char)ACTIVE_PIN.LAT, (signed char)ACTIVE_PIN.OE, (signed char)ACTIVE_PIN.CLK};

   Disp = new MatrixPanel_I2S_DMA(mxconfig);Disp->setBrightness8(Prm.kecerahan);
    if( not Disp->begin() )
      Serial.println("****** !KABOOM! I2S memory allocation failed ***********");

 // Initialize colors after display initialization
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

SavePrm();
updateTime(); 
SendCon();
    pinMode(ACTIVE_PIN.BUZZ,OUTPUT);
    pinMode(ACTIVE_PIN.RELAY, OUTPUT);
    digitalWrite(ACTIVE_PIN.RELAY, LOW); // Initially off
    digitalWrite(ACTIVE_PIN.BUZZ, HIGH);
    delay(100);
    digitalWrite(ACTIVE_PIN.BUZZ, LOW);
    delay(100);
    digitalWrite(ACTIVE_PIN.BUZZ, HIGH);
    delay(100);
    digitalWrite(ACTIVE_PIN.BUZZ, LOW);
    delay(100);
}

void loop() {
  SerialWifi();
  updateTime();
  Timer_Minute(1);
  Disp->flipDMABuffer();
  scan();
  matrix_init();
  check_azzan();
  informasi(100,50,JamBesar,1);//NAMA MASJID
  informasi(250,50,JamBesar,2);
  informasi(505,50,JamBesar,3);
  informasi(760,50,JamBesar,4);
  
  informasi(1270,40,JamBesar,102); 
  informasi(1370,40,JamBesar,103);


  drawQori(105);
  drawTarkhim(106);
  drawAzzan(100);
  drawIqomah1(101);
  blinkBlock(104);

  if (RunFinish == 1) {RunSel =2; RunFinish = 0;}  
  if (RunFinish == 2) {RunSel =3; RunFinish = 0;}  
  if (RunFinish == 3) {RunSel =4; RunFinish = 0;} 
  if (RunFinish == 4) {RunSel =1; RunFinish = 0;} 

 if(RunFinish ==99) {RunSel =100; RunFinish = 0;}
 if (RunFinish == 105) {RunSel = 106; RunFinish = 0;} // Qori done, next Tarkhim
 if (RunFinish == 106) {RunSel = 100; RunFinish = 0;} // Tarkhim done, next Azan
 if (RunFinish == 100 and jumat ) {RunSel = 103; RunFinish = 0; reset_x = 1;}else
 if (RunFinish == 100) { RunSel = 101; RunFinish = 0;}
 if (RunFinish == 101) {RunSel = 102; RunFinish = 0; reset_x = 1;}
 if (RunFinish == 102) {RunSel = 104; RunFinish = 0;}
 if (RunFinish == 103) {RunSel = 104; RunFinish = 0;}
 if (RunFinish == 104) {RunSel = 1;  RunFinish = 0;}
  
}

