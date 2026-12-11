#pragma once
boolean dwDo(int DrawAdd);
void dwDone(int DrawAdd);
void jadwalSholat();
void informasi(int address, int style_addr, int DrawAdd);
void blinkBlock(int DrawAdd);
void drawAzzan(int DrawAdd);
void drawIqomah1(int DrawAdd); // Hitung mundur iqomah (menit)
void JamBesar();
void Animasi_tanggal();
void check_azzan();
void drawImsak(int DrawAdd);
void segarkanCacheTampilan(); // Invalidasi cache teks & gaya tampilan di RAM
void setDefaultTemaWarna();    // Pulihkan seluruh elemen warna & ikon ke bawaan mode
void setFontDefault5x7();      // Terapkan font bawaan Font5x78pt7b tanpa duplikasi simbol di Flash
uint8_t getDisplayMode();     // Ambil mode tampilan panel LED aktif (0..11)
void setDisplayMode(uint8_t mode); // Atur mode tampilan panel LED (0..11)
void setAutoModeCycleSeconds(uint32_t sec); // Atur jeda perpindahan Mode Otomatis (3..86400 detik)
uint32_t getAutoModeCycleSeconds();         // Ambil jeda perpindahan Mode Otomatis (detik)
void setNightModeSchedule(bool enabled, uint8_t startH, uint8_t startM, uint8_t endH, uint8_t endM);
void getNightModeSchedule(bool &enabled, uint8_t &startH, uint8_t &startM, uint8_t &endH, uint8_t &endM);
bool isNightModeActiveNow();
float getWaktuSholatEfektif(uint8_t idx);
class HardwareSerial;
void audioSetUart(HardwareSerial *uart);
void audioSetVolume(uint8_t vol);
void audioSetEq(uint8_t eq);
void audioControlLive(uint8_t cmd, uint8_t param = 0);
bool isAudioPaused();
bool isAudioLooping();
static inline uint16_t packAudioSlot(uint8_t fld, uint8_t trk) { return ((uint16_t)fld << 8) | trk; }
void audioMulaiTrack(uint16_t slot, uint8_t modeSumber, uint32_t durLimitMs = 0, uint8_t volMod = 0, bool loopOne = false);
void audioHentikan(bool userStop = false);
void updateAudioScheduler();
uint8_t getAudioStatusMode();
uint8_t getAudioActiveTrack();
uint8_t getAudioActiveFolder();
bool isRelayOn();
void setRelayManual(bool on);
bool isJumatQoriActiveNow();
void resetJumatManualStop();
void resetAudioSchedulerTriggers();
void putarAudioIqomahSholat(int8_t sholatNow);

 