#include <Definition.h>
#include <PRayer.h>
#include <RtcDS3231.h>
#include <Tampilan.h>
#include "jws_display.h"
#include "storage_manager.h"

static int8_t sholatKeIndeksAudio(int8_t sholatNow) {
  static const int8_t kMap[8] = {-1, 0, -1, -1, 1, 2, 3, 4};
  return (sholatNow >= 0 && sholatNow < 8) ? kMap[sholatNow] : -1;
}

__attribute__((noinline)) static uint16_t jamFloatKeMenit(float val) {
  if (!isfinite(val)) return 0;
  float fx = fix_hour(val);
  // Gunakan floor agar 100% selaras dengan PRayer.cpp & jam yang tampil di panel
  uint16_t m = (uint16_t)floorf(fx * 60.0f + 1e-4f);
  return (m >= 1440U) ? 1439U : m;
}

static int8_t gPendingIqomahPIdx = -1;
static uint32_t gPendingIqomahStartMs = 0;
static uint32_t gPendingIqomahDelayMs = 0;

static uint8_t gAudioMode = AUDIO_IDLE;
static uint16_t gAudioSlot = 0;
static uint8_t gAudioPlayTrk = 0;
static uint16_t gPendingSlot = 0;
static uint8_t gPendingMode = AUDIO_IDLE;
static bool gPendingLoop = false;
static bool gManualLoop = false;
static bool gDfHwLoopActive = false;
static uint8_t gPendingHwLoopOp = 0; // 0=tidak ada, 1=disableLoop, 2=enableLoop
static bool gAudioPaused = false;
static uint8_t gLastSentDfVol = 255;
static uint8_t gTargetSessionVol = 20;
static uint8_t gSoftStep = 0;
static uint32_t gSoftStepMs = 0;
static bool gRelayOn = false;
static bool gRelayManual = false;
static uint32_t gWarmupStartMs = 0;
static uint32_t gWarmupDelayMs = 0;
static uint32_t gLastDfCmdMs = 0;
static uint32_t gClearHwLoopAtMs = 0;
static uint32_t gAudioStartMs = 0;
static uint32_t gAudioDurLimitMs = 0; // 0 = putar penuh sampai MP3 selesai sendiri
static uint32_t gPendingDurLimitMs = 0;
static uint8_t gJfManualStopDay = 255;
static uint32_t gLastPraDayKey = 0xFFFFFFFFUL;
static uint32_t gLastAlarmDayKey[MAX_CUSTOM_ALARMS];
static uint32_t gLastAzzanDayKey = 0xFFFFFFFFUL;
static HardwareSerial *gDfUart = nullptr;
static uint8_t gDfBootInitStep = 0; // 0=tunggu 1.9 dtk (EQ), 1=tunggu 2.15 dtk (vol), 2=selesai

static void putarAudioIqomah(int8_t pIdx) {
  if (pIdx >= 0 && pIdx < 5 && PrmAudio.prayers[pIdx].i_en == 1 && PrmAudio.prayers[pIdx].i_trk > 0) {
    audioMulaiTrack(packAudioSlot(PrmAudioFld.prayers_fld[pIdx][3], PrmAudio.prayers[pIdx].i_trk),
                    AUDIO_IQOMAH, 5UL * 60000UL, PrmAudio.prayers[pIdx].a_vol);
  }
}

void putarAudioIqomahSholat(int8_t sholatNow) {
  const int8_t pIdx = sholatKeIndeksAudio(sholatNow);
  gPendingIqomahPIdx = -1; // Sudah ditangani tampilan aktif agar tidak putar ganda
  putarAudioIqomah(pIdx);
}

static void dfFlushUart() {
  if (gDfUart) gDfUart->flush();
  gLastDfCmdMs = millis();
}

void audioSetUart(HardwareSerial *uart) {
  gDfUart = uart;
  gDfBootInitStep = (uart != nullptr) ? 0 : 2;
}

static void kirimDfVolRaw(uint8_t v) {
  myDFPlayer.volume(v);
  dfFlushUart();
}

void audioSetVolume(uint8_t vol) {
  const uint8_t v = (uint8_t)constrain((int)vol, 0, 30);
  gLastSentDfVol = v;
  gTargetSessionVol = v;
  gSoftStep = 0;
  kirimDfVolRaw(v);
}

void audioSetEq(uint8_t eq) {
  PrmAudio.eq = (eq <= 5) ? eq : 0;
  myDFPlayer.EQ(PrmAudio.eq);
  dfFlushUart();
}

bool isAudioPaused() { return gAudioPaused; }
bool isAudioLooping() { return gManualLoop; }

static uint8_t hitungVolumeSesi(uint8_t volMod, uint8_t modeSumber) {
  uint8_t v = (volMod >= 1 && volMod <= 30) ? volMod : (uint8_t)min<int>(PrmAudio.vol, 30);
  if (PrmAudio.night_vol >= 1 && PrmAudio.night_vol <= 30 && isNightModeActiveNow()) {
    const bool bebasAdzan = (modeSumber == AUDIO_ADZAN) && ((PrmAudioExt.audio_flags & 2) != 0);
    if (!bebasAdzan) {
      v = ((PrmAudioExt.audio_flags & 4) != 0) ? PrmAudio.night_vol
                                               : (uint8_t)min<uint8_t>(v, PrmAudio.night_vol);
    }
  }
  return v;
}

void audioControlLive(uint8_t cmd, uint8_t param) {
  if (cmd == 5) {
    kirimDfVolRaw((param != 0) ? 0 : gTargetSessionVol);
    return;
  }
  if (cmd == 0) { myDFPlayer.start(); gAudioPaused = false; }
  else if (cmd == 1) { myDFPlayer.pause(); gAudioPaused = true; }
  else if (cmd == 2) { myDFPlayer.next(); gAudioPaused = false; }
  else if (cmd == 3) { myDFPlayer.previous(); gAudioPaused = false; }
  else if (cmd == 4) {
    gManualLoop = (param != 0);
    gDfHwLoopActive = gManualLoop;
    gPendingHwLoopOp = 0;
    if (gManualLoop) myDFPlayer.enableLoop();
    else myDFPlayer.disableLoop();
  }
  dfFlushUart();
}

static void setRelayOutput(bool on) {
  gRelayOn = (ACTIVE_PIN.RELAY != -1) ? on : false;
  if (ACTIVE_PIN.RELAY != -1) digitalWrite(ACTIVE_PIN.RELAY, on ? HIGH : LOW);
}

void resetJumatManualStop() {
  gJfManualStopDay = 255;
}

void resetAudioSchedulerTriggers() {
  gLastPraDayKey = 0xFFFFFFFFUL;
  for (uint8_t i = 0; i < MAX_CUSTOM_ALARMS; i++) gLastAlarmDayKey[i] = 0xFFFFFFFFUL;
  gLastAzzanDayKey = 0xFFFFFFFFUL;
  gJfManualStopDay = 255;
  gPendingIqomahPIdx = -1;
}

static void kirimPlayDfPlayer(uint16_t slot, uint8_t modeSumber, bool loopOne) {
  const uint8_t fld = (uint8_t)(slot >> 8);
  const uint8_t trk = (uint8_t)(slot & 0xFF);
  picuKedipLedDfPlayer();
  const bool akanLoop =
      loopOne || (modeSumber == AUDIO_QORI_JUMAT && ACTIVE_PIN.RXD2 == -1 &&
                  PrmAudioExt.jf_loop == 1 && PrmAudioExt.jf_trk_end <= PrmAudioExt.jf_trk);
  gPendingHwLoopOp = 0;
  if (fld > 0) {
    if (akanLoop) {
      gDfHwLoopActive = true;
      gPendingHwLoopOp = 2;
      gClearHwLoopAtMs = millis() + 220UL;
    } else if (gDfHwLoopActive) {
      gPendingHwLoopOp = 1;
      gClearHwLoopAtMs = millis() + 220UL;
    }
    myDFPlayer.playFolder(fld, trk);
  } else if (akanLoop) {
    gDfHwLoopActive = true;
    myDFPlayer.loop(trk);
  } else {
    // Jadwalkan disableLoop() non-blokir setelah play() aktif agar loop 0x08 Qori tidak terbawa ke Adzan
    if (gDfHwLoopActive) {
      gPendingHwLoopOp = 1;
      gClearHwLoopAtMs = millis() + 220UL;
    }
    myDFPlayer.play(trk);
  }
  dfFlushUart();
  if (gSerialMonAktif) {
    Serial.printf("[DF] PLAY f=%u t=%u m=%u lp=%d\n", fld, trk, modeSumber, akanLoop ? 1 : 0);
  }
}

uint8_t getAudioStatusMode() { return gAudioMode; }
uint8_t getAudioActiveTrack() { return (uint8_t)(gAudioSlot & 0xFF); }
uint8_t getAudioActiveFolder() { return (uint8_t)(gAudioSlot >> 8); }
bool isRelayOn() {
  if (ACTIVE_PIN.RELAY != -1) return gRelayOn;
  // Pada PCB tanpa pin Relay khusus (mis. PCB A via pin BUSY DFPlayer), Relay aktif saat audio diputar
  return (gAudioMode > AUDIO_WARMUP);
}

void setRelayManual(bool on) {
  if (ACTIVE_PIN.RELAY != -1) {
    gRelayManual = on;
    setRelayOutput(on);
    return;
  }
  // Relay terhubung ke pin BUSY DFPlayer (PCB A): kendali tes memakai putar/henti DFPlayer
  if (on) {
    audioMulaiTrack(1, AUDIO_MANUAL);
  } else {
    audioHentikan(true);
  }
}

bool isJumatQoriActiveNow() {
  return gAudioMode == AUDIO_QORI_JUMAT ||
         (gAudioMode == AUDIO_WARMUP && gPendingMode == AUDIO_QORI_JUMAT);
}

static void hitungJendelaQoriJumat(uint16_t &startMin, uint16_t &endMin) {
  const float dzF = getWaktuSholatEfektif(4);
  const uint16_t dzMin = isfinite(dzF) ? jamFloatKeMenit(dzF) : 720U;
  if (PrmAudioExt.jf_mode == 2) {
    endMin = (uint16_t)PrmAudioExt.jf_stop_h * 60U + PrmAudioExt.jf_stop_m;
    // Pengaman: Qori Pra-Jum'at tidak boleh melampaui waktu Adzan Jum'at efektif
    if (endMin > dzMin) endMin = dzMin;
  } else {
    uint16_t tOff = (PrmAudio.prayers[1].t_en == 1)
                        ? ((PrmAudioExt.t_lead[1] > 0) ? PrmAudioExt.t_lead[1] : 5U)
                        : 0U;
    endMin = (dzMin > tOff) ? (dzMin - tOff) : dzMin;
  }
  uint16_t lead = (PrmAudioExt.jf_lead >= 1) ? PrmAudioExt.jf_lead : 60;
  startMin = (endMin > lead) ? (endMin - lead) : 0;
}

__attribute__((noinline)) void audioMulaiTrack(uint16_t slot, uint8_t modeSumber, uint32_t durLimitMs, uint8_t volMod, bool loopOne) {
  const uint8_t trk = (uint8_t)(slot & 0xFF);
  if (trk == 0) return;
  const uint32_t nowMs = millis();
  gAudioPlayTrk = trk;
  // Putar manual MP3 dilarang mengubah tampilan mode/menghilangkan kaligrafi panel
  gAlarmAudioAktif = (modeSumber != AUDIO_MANUAL && modeSumber != AUDIO_IDLE);
  gAlarmAudioStartMs = nowMs;
  gAudioStartMs = nowMs;
  gAudioPaused = false;
  gManualLoop = loopOne;
  gRelayManual = false;

  const uint8_t targetVol = hitungVolumeSesi(volMod, modeSumber);
  const bool doSoft = ((PrmAudioExt.audio_flags & 1) != 0) && (targetVol >= 6);
  const uint8_t initVol = doSoft ? (uint8_t)max<int>(2, targetVol / 3) : targetVol;

  uint32_t waitMs = 0;
  if (!gRelayOn && ACTIVE_PIN.RELAY != -1 && PrmAudioExt.warmup_ds > 0) {
    setRelayOutput(true);
    waitMs = (uint32_t)PrmAudioExt.warmup_ds * 100UL;
  } else if (gLastDfCmdMs != 0 && (nowMs - gLastDfCmdMs) < 160UL) {
    // Jeda non-blokir antar-perintah UART DFPlayer agar paket play tidak jatuh setelah stop/volume
    waitMs = 160UL - (nowMs - gLastDfCmdMs);
  }
  if (initVol != gLastSentDfVol) {
    audioSetVolume(initVol);
    if (waitMs < 160UL) waitMs = 160UL;
  }
  gTargetSessionVol = targetVol;
  gSoftStep = doSoft ? 1 : 0;
  gSoftStepMs = nowMs + waitMs;

  if (waitMs > 0) {
    gPendingSlot = slot;
    gPendingMode = modeSumber;
    gPendingLoop = loopOne;
    gPendingDurLimitMs = durLimitMs;
    gAudioMode = AUDIO_WARMUP;
    gWarmupStartMs = nowMs;
    gWarmupDelayMs = waitMs;
    return;
  }
  if (!gRelayOn) setRelayOutput(true);
  gPendingSlot = 0;
  gPendingDurLimitMs = 0;
  gPendingLoop = false;
  gAudioDurLimitMs = durLimitMs;
  gAudioMode = modeSumber;
  gAudioSlot = slot;
  kirimPlayDfPlayer(slot, modeSumber, loopOne);
}

__attribute__((noinline)) void audioHentikan(bool userStop) {
  gPendingHwLoopOp = 0;
  setRelayOutput(false);
  myDFPlayer.stop();
  dfFlushUart();
  if (gSerialMonAktif) Serial.printf("[DF] STOP\n");
  gPendingSlot = 0;
  gPendingDurLimitMs = 0;
  gPendingLoop = false;
  gAudioDurLimitMs = 0;
  gAudioSlot = 0;
  gAudioPlayTrk = 0;
  gAudioMode = AUDIO_IDLE;
  gAudioPaused = false;
  gManualLoop = false;
  gSoftStep = 0;
  gAlarmAudioAktif = false;
  gRelayManual = false;
  setRelayOutput(false);
  if (userStop && harie == 5) gJfManualStopDay = now.Day();
}

void updateAudioScheduler() {
  const uint32_t nowMs = millis();
  // Sinkron EQ & volume tunda setelah DFPlayer selesai mount microSD (jeda 250ms aman untuk klon TX-only)
  if (gDfBootInitStep == 0 && gAudioMode == AUDIO_IDLE && nowMs >= 1900UL) {
    audioSetEq(PrmAudio.eq);
    gDfBootInitStep = 1;
  } else if (gDfBootInitStep == 1 && gAudioMode == AUDIO_IDLE && nowMs >= 2150UL) {
    audioSetVolume(PrmAudio.vol);
    gDfBootInitStep = 2;
  }
  if (gAudioMode == AUDIO_WARMUP && gPendingSlot != 0) {
    if ((nowMs - gWarmupStartMs) >= gWarmupDelayMs) {
      gAudioMode = gPendingMode;
      gAudioSlot = gPendingSlot;
      gAudioDurLimitMs = gPendingDurLimitMs;
      const bool lp = gPendingLoop;
      gPendingSlot = 0;
      gPendingDurLimitMs = 0;
      gPendingLoop = false;
      gAudioStartMs = nowMs;
      gSoftStepMs = nowMs;
      kirimPlayDfPlayer(gAudioSlot, gAudioMode, lp);
    }
  }
  if (gPendingHwLoopOp != 0 && gAudioMode > AUDIO_WARMUP &&
      (int32_t)(nowMs - gClearHwLoopAtMs) >= 0 && (nowMs - gLastDfCmdMs) >= 180UL) {
    if (gPendingHwLoopOp == 2) myDFPlayer.enableLoop();
    else { myDFPlayer.disableLoop(); gDfHwLoopActive = false; }
    dfFlushUart();
    gPendingHwLoopOp = 0;
  }
  if (gSoftStep > 0 && gAudioMode > AUDIO_WARMUP && !gAudioPaused &&
      (nowMs - gSoftStepMs) >= 400UL && (nowMs - gLastDfCmdMs) >= 180UL) {
    gSoftStepMs = nowMs;
    const bool akhir = (gSoftStep != 1);
    const uint8_t nv = akhir ? gTargetSessionVol : (uint8_t)max<int>(2, (gTargetSessionVol * 2) / 3);
    gLastSentDfVol = nv;
    kirimDfVolRaw(nv);
    gSoftStep = akhir ? 0 : 2;
  }

  if (gAudioMode != AUDIO_IDLE && gAudioMode != AUDIO_WARMUP) {
    bool finished = false;
    if (ACTIVE_PIN.RXD2 != -1 && myDFPlayer.available()) {
      const uint8_t ev = myDFPlayer.readType();
      const uint16_t val = myDFPlayer.read();
      if (gSerialMonAktif) Serial.printf("[DF] EV=%u val=%u\n", ev, val);
      if (ev == DFPlayerPlayFinished) {
        if (gAudioMode == AUDIO_QORI_JUMAT && harie == 5 && PrmAudioExt.jf_mode != 0 &&
            PrmAudioExt.jf_loop == 1) {
          uint16_t sMin = 0, eMin = 0;
          hitungJendelaQoriJumat(sMin, eMin);
          const uint16_t curMin = (uint16_t)jame * 60U + menite;
          if (curMin >= sMin && curMin < eMin) {
            if (PrmAudioExt.jf_trk_end > PrmAudioExt.jf_trk) {
              gAudioPlayTrk++;
              if (gAudioPlayTrk > PrmAudioExt.jf_trk_end) gAudioPlayTrk = PrmAudioExt.jf_trk;
            } else {
              gAudioPlayTrk = PrmAudioExt.jf_trk;
            }
            gAudioSlot = packAudioSlot((uint8_t)(gAudioSlot >> 8), gAudioPlayTrk);
            gAudioStartMs = nowMs;
            kirimPlayDfPlayer(gAudioSlot, AUDIO_QORI_JUMAT, false);
          } else {
            finished = true;
          }
        } else {
          finished = true;
        }
      } else if (ev == DFPlayerError) {
        finished = true;
      }
    }
    if (finished || (gAudioDurLimitMs > 0 && (nowMs - gAudioStartMs) >= gAudioDurLimitMs) ||
        (gAudioDurLimitMs == 0 && (nowMs - gAudioStartMs) >= 10800000UL)) {
      audioHentikan(false);
    }
  }

  static uint32_t lastSecMs = 0;
  static uint8_t lastImsakDay = 255;
  if ((nowMs - lastSecMs) < 1000UL) return;
  lastSecMs = nowMs;

  // Cadangan audio Iqomah saat layar sedang mati (screen_off) agar MP3 Iqomah tetap jalan
  if (gPendingIqomahPIdx >= 0 && (nowMs - gPendingIqomahStartMs) >= gPendingIqomahDelayMs) {
    const int8_t iqIdx = gPendingIqomahPIdx;
    gPendingIqomahPIdx = -1;
    putarAudioIqomah(iqIdx);
  }

  const uint16_t curMin = (uint16_t)jame * 60U + menite;
  const uint32_t dayMinKey = ((uint32_t)now.Day() << 12) | curMin;
  const bool dndAktif = (PrmAudioExt.dnd_night == 1) && isNightModeActiveNow();

  // 1. Penjadwal Qori Jum'at (Mode 1: Ikuti GPS, Mode 2: Waktu Paten misal 10:50 -> 11:50)
  if (harie == 5 && PrmAudioExt.jf_mode != 0 && isfinite(getWaktuSholatEfektif(4))) {
    uint16_t jfStart = 0, jfEnd = 0;
    hitungJendelaQoriJumat(jfStart, jfEnd);
    if (curMin >= jfStart && curMin < jfEnd) {
      if (gJfManualStopDay != now.Day() && RunSel < 100 && !azzan && !isJumatQoriActiveNow() &&
          gAudioMode != AUDIO_ADZAN && gAudioMode != AUDIO_IQOMAH) {
        audioMulaiTrack(packAudioSlot(PrmAudioFld.jf_fld, PrmAudioExt.jf_trk), AUDIO_QORI_JUMAT, 0, PrmAudio.jf_vol);
      }
    } else if (isJumatQoriActiveNow()) {
      audioHentikan(false);
    }
  } else if (isJumatQoriActiveNow()) {
    audioHentikan(false);
  }

  if (gLastPraDayKey == dayMinKey) return;
  gLastPraDayKey = dayMinKey;

  // 2. Pengingat Sahur, Pra-Imsak & Masuk Imsak (dukung mode khusus Ramadhan & volume/track terpisah)
  const bool bolehImsakHariIni =
      ((PrmAudioExt.sahur_flags & 1) == 0) || (tanggalHijriah.bulan == 9);
  if (bolehImsakHariIni && RunSel < 100 && isfinite(sholatT[0])) {
    const uint16_t imMin = jamFloatKeMenit(sholatT[0]);
    if (PrmAudioExt.sahur_en == 1 && PrmAudioExt.imsak_lead > 0 && PrmAudioExt.sahur_trk > 0) {
      const uint16_t sahurMin = (uint16_t)((imMin + 1440U - (PrmAudioExt.imsak_lead % 1440U)) % 1440U);
      if (curMin == sahurMin && gAudioMode != AUDIO_QORI_JUMAT) {
        if ((PrmAudioExt.sahur_flags & 4) != 0) picuBeepBuzzer(2, 150, 150);
        audioMulaiTrack(packAudioSlot(PrmAudioFld.sahur_fld, PrmAudioExt.sahur_trk), AUDIO_MUROTAL, 0, PrmAudio.sahur_vol);
      }
    }
    if (PrmAudioExt.imsak_pre_min > 0) {
      const uint16_t preMin = (uint16_t)((imMin + 1440U - PrmAudioExt.imsak_pre_min) % 1440U);
      if (curMin == preMin) {
        picuBeepBuzzer(2, 140, 140);
        if (PrmAudioExt.imsak_pre_trk > 0) {
          audioMulaiTrack(packAudioSlot(PrmAudioFld.imsak_pre_fld, PrmAudioExt.imsak_pre_trk), AUDIO_IMSAK, 0, PrmAudio.imsak_vol);
        }
      }
    }
    if (curMin == imMin && lastImsakDay != now.Day()) {
      lastImsakDay = now.Day();
      RunSel = 107;
      if (PrmAudioExt.imsak_beep != 0) picuBeepBuzzer(3, 180, 150);
      if (PrmAudioExt.imsak_en == 1 && PrmAudioExt.imsak_trk > 0) {
        audioMulaiTrack(packAudioSlot(PrmAudioFld.imsak_fld, PrmAudioExt.imsak_trk), AUDIO_IMSAK, 0, PrmAudio.imsak_vol);
      } else if (gAudioMode == AUDIO_MUROTAL && (PrmAudioExt.sahur_flags & 2) == 0) {
        audioHentikan(false);
      }
    }
  }

  // 3. Pengingat Sunnah Terbit / Dhuha (jika diaktifkan & tidak sedang DND Malam)
  if (!dndAktif && PrmAudioExt.sunnah_beep != 0) {
    static const uint8_t kSunnah[2] = {2, 3};
    for (uint8_t b = 0; b < 2; b++) {
      if ((PrmAudioExt.sunnah_beep & (1U << b)) && isfinite(sholatT[kSunnah[b]]) &&
          curMin == jamFloatKeMenit(sholatT[kSunnah[b]])) {
        picuBeepBuzzer(2, 120, 120);
      }
    }
  }

  // 4. Murotal/Tartil & Tarkhim Pra-Adzan untuk 5 waktu wajib (Subuh..Isya)
  if (RunSel < 100) {
    static const uint8_t kWajib[5] = {1, 4, 5, 6, 7};
    for (int i = 0; i < 5; i++) {
      const uint8_t sIdx = kWajib[i];
      const float wVal = getWaktuSholatEfektif(sIdx);
      if (!isfinite(wVal)) continue;
      const uint16_t wMin = jamFloatKeMenit(wVal);
      const uint8_t pEn[2] = {PrmAudio.prayers[i].t_en, PrmAudio.prayers[i].q_en};
      const uint8_t pTrk[2] = {PrmAudio.prayers[i].t_trk, PrmAudio.prayers[i].q_trk};
      const uint8_t pLead[2] = {
          (uint8_t)((PrmAudioExt.t_lead[i] > 0) ? PrmAudioExt.t_lead[i] : 5),
          (uint8_t)((PrmAudioExt.q_lead[i] > 0) ? PrmAudioExt.q_lead[i] : 15),
      };
      const uint8_t pMode[2] = {AUDIO_TARKHIM, AUDIO_MUROTAL};
      for (int ph = 0; ph < 2; ph++) {
        if (ph == 1 && i == 1 && harie == 5 && PrmAudioExt.jf_mode != 0) continue; // Jumat ditangani Qori Jumat
        if (pEn[ph] == 1 && pTrk[ph] > 0) {
          const uint16_t trigMin = (uint16_t)((wMin + 1440U - pLead[ph]) % 1440U);
          if (curMin == trigMin && (!dndAktif || i == 0)) {
            audioMulaiTrack(packAudioSlot(PrmAudioFld.prayers_fld[i][ph == 0 ? 1 : 0], pTrk[ph]),
                            pMode[ph], 0, PrmAudio.prayers[i].q_vol);
            break;
          }
        }
      }
    }
  }

  // 5. Alarm & Jadwal Audio Kustom Dinamis (hingga 8 kartu, filter hari, volume & putar sampai selesai)
  if (!dndAktif) {
    const uint8_t bitHari = (uint8_t)(1U << (harie % 7));
    for (uint8_t i = 0; i < gCustomAlarmCount; i++) {
      const CustomAlarmItem &al = gCustomAlarms[i];
      if (al.en == 1 && (al.days & bitHari) != 0 && al.h == jame && al.m == menite &&
          gLastAlarmDayKey[i] != dayMinKey) {
        gLastAlarmDayKey[i] = dayMinKey;
        const uint32_t durMs = (al.dur_min > 0) ? ((uint32_t)al.dur_min * 60000UL) : 0UL;
        audioMulaiTrack(packAudioSlot(PrmAudioFld.alarm_fld[i], (al.trk > 0) ? al.trk : 1),
                        AUDIO_ALARM, durMs, al.vol);
        break;
      }
    }
  }
}

void check_azzan() {
  SholatNow = -1;
  const uint16_t curMin = (uint16_t)jame * 60U + menite;
  for (int i = 0; i <= 7; i++) {
    if (i == 0 || i == 2 || i == 3) continue;
    const float eff = getWaktuSholatEfektif((uint8_t)i);
    if (!isfinite(eff)) continue;
    const uint16_t effMin = jamFloatKeMenit(eff);
    if (curMin >= effMin) {
      SholatNow = i;
      const uint32_t azKey = ((uint32_t)now.Day() << 8) | (uint8_t)i;
      if (curMin == effMin && gLastAzzanDayKey != azKey) {
        gLastAzzanDayKey = azKey;
        jumat = (harie == 5 && SholatNow == 4 && Prm.MT == 1);
        if (harie == 5 && SholatNow == 4) gJfManualStopDay = now.Day();
        const int8_t pIdx = sholatKeIndeksAudio(SholatNow);
        const uint8_t adzMenit =
            (PrmAudio.adzan_dur >= 1 && PrmAudio.adzan_dur <= 15) ? PrmAudio.adzan_dur : 3;
        if (pIdx != -1 && PrmAudio.prayers[pIdx].a_en == 1 && PrmAudio.prayers[pIdx].a_trk > 0) {
          // Batasi durasi maksimal Adzan (7..15 menit) agar DFPlayer TX-only tidak mengulang selamanya
          const uint32_t maxAdzMs =
              (uint32_t)min<uint16_t>(15U, (uint16_t)max<uint8_t>(adzMenit + 2U, 7U)) * 60000UL;
          audioMulaiTrack(packAudioSlot(PrmAudioFld.prayers_fld[pIdx][2], PrmAudio.prayers[pIdx].a_trk),
                          AUDIO_ADZAN, maxAdzMs, PrmAudio.prayers[pIdx].a_vol);
        } else if (gAudioMode != AUDIO_IDLE && gAudioMode != AUDIO_ADZAN) {
          audioHentikan(false);
        }
        if (!jumat && pIdx != -1 && PrmAudio.prayers[pIdx].i_en == 1 && PrmAudio.prayers[pIdx].i_trk > 0) {
          const uint32_t adzSec = (uint32_t)adzMenit * 60UL;
          gPendingIqomahPIdx = pIdx;
          gPendingIqomahStartMs = millis();
          gPendingIqomahDelayMs = (adzSec + (uint32_t)Iqomah[SholatNow] * 60UL) * 1000UL;
        } else {
          gPendingIqomahPIdx = -1;
        }
        azzan = true;
        RunSel = 100; // Masuk Adzan tepat waktu tanpa menunda jadwal
      }
    }
  }
}
