#ifndef _WS_CALC_
#define _WS_CALC_
//#include "Arduino.h"
#include "Definition.h"
#include "SholahTimeCalulation.h"
extern SholahTimeCalulation sholat;
//------------------------------------------
// Fungsi Penghitung Waktu Sholat
//------------------------------------------
/* Fungsi Makro */
#define d2r(x) x*M_PI/180
#define r2d(x) x*180/M_PI

// Konstanta 
    const float lunarY          = 354.367068f;
// Fungsi Utama
void sholatCal();
// Julian Date pada tengah hari GMT
float E_Julian_date(int Year,int Month,int Days,float Longitude); // Julian Date - 2451545
// Deklinasi Matahari 
float EqT(const float EJD);
float Dql(float EJD);
float HourAngle( float Alfa, float Declination, float Latitude);
void Pray_Time(float TimeZone, float Latitude, float Longitude,float Altitude,float Declination, float EquationOfTime );
float fix_hour(float a);
float fix_angle(float a);

void sholatCal(int y, int m, int d); // Versi dengan parameter tanggal
// Konversi kalender Hijriah dan Jawa
void islam();
double get_julian_date(TanggalE tanggal);
double konversiTanggalHijriahKeJulianDate(uint16_t tahun, uint8_t
    bulan, uint8_t tanggal);
void masehiKeHijriah(TanggalDanWaktu masehi, JamDanMenit
                     waktuSholatMagrib, int8_t koreksiHijriah, TanggalE & hijriah,
                     TanggalJawa & jawa);
uint8_t hariDariTanggal(TanggalDanWaktu tanggalDanWaktu);
void printKonversi(TanggalDanWaktu tanggalMasehi, TanggalE
                   tanggalHijriah, TanggalJawa tanggalJawa);
#endif