#ifndef _WS_CALC_
#define _WS_CALC_
//#include "Arduino.h"
#include "Definition.h"
#include "SholahTimeCalulation.h"
extern SholahTimeCalulation sholat;
//------------------------------------------
// Function calculate Pray Time
//------------------------------------------
/*Macro Function */
#define d2r(x) x*M_PI/180
#define r2d(x) x*180/M_PI

//Constanta 
    const float lunarY          = 354.367068f;
// Main Function
void sholatCal();
//Julian Date at GMT mid day
float E_Julian_date(int Year,int Month,int Days,float Longitude); // juliant date - 2451545
//Sun Declination 
float EqT(const float EJD);
float Dql(float EJD);
float HourAngle( float Alfa, float Declination, float Latitude);
void Pray_Time(float TimeZone, float Latitude, float Longitude,float Altitude,float Declination, float EquationOfTime );
float fix_hour(float a);
float fix_angle(float a);

void sholatCal(int y, int m, int d); // versi dengan parameter tanggal
//////hijiriyah voidku/////////////////////////////////////////////////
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