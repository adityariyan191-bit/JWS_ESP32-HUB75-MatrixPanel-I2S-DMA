#pragma once
#include "Arduino.h"
void SerialWifi();
int I2C_ClearBus(int sdaPin = -1, int sclPin = -1, uint16_t settleMs = 300);
void firstRtc();
void SendCon();
void SavePrm();
void OpenCon();
void set_default_prm();
void set_default_time();
void EEPROMWritefloat(int ee, float vl);
float EEPROMReadfloat(int ee);
uint8_t EEPROMReadint(int ee);
String bacaEEPROMString(int addr, int length);
void update_All_data();
// I2C_ClearBus menghindari gagal baca RTC (nilai 00 atau 165)