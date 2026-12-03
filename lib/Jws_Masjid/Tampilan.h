#pragma once
//#include "Arduino.h"
 // sholatN 9 x 8 
   const char static sholatN_E[] PROGMEM = {"IMSAK\0\0\0"
                                            "SHUBUH\0\0" 
                                            "TERBIT\0\0"  
                                            "DHUHA\0\0\0"   
                                            "DZUHUR\0\0"    
                                            "ASHAR\0\0\0"   
                                            "MAGRIB\0\0"    
                                            "ISYA'\0\0\0"
                                            "JUM'AT\0\0"
                                            };
char* sholatN(int number); // Ambil nama waktu sholat dari memori progmem
boolean dwDo(int DrawAdd);
void dwDone(int DrawAdd);
void jadwalSholat();
void drawText(uint16_t x, uint16_t y,const char *msg);
void informasi(int address, int style_addr, int DrawAdd);
void blinkBlock(int DrawAdd);
void drawAzzan(int DrawAdd);
void drawIqomah1(int DrawAdd); // Hitung mundur iqomah (menit)
void JamBesar();
void Animasi_tanggal();
void check_azzan();
void drawQori(int DrawAdd);
void drawTarkhim(int DrawAdd);
void segarkanCacheTampilan(); // Invalidasi cache teks & gaya tampilan di RAM
void setFontDefault5x7();      // Terapkan font bawaan Font5x78pt7b tanpa duplikasi simbol di Flash
uint8_t getDisplayMode();     // Ambil mode tampilan panel LED aktif (0..9)
void setDisplayMode(uint8_t mode); // Atur mode tampilan panel LED (0..9)

 