#include "ota_capsule.h"
#include "license_manager.h"
#include "secrets.h"
#include <Update.h>

OtaCapsuleDecoder::~OtaCapsuleDecoder() {
  abort();
}

uint32_t OtaCapsuleDecoder::readLe32(const uint8_t *p) {
  return (uint32_t)p[0] |
         ((uint32_t)p[1] << 8) |
         ((uint32_t)p[2] << 16) |
         ((uint32_t)p[3] << 24);
}

bool OtaCapsuleDecoder::constTimeEq32(const uint8_t *a, const uint8_t *b) {
  uint8_t diff = 0;
  for (int i = 0; i < 32; ++i) {
    diff |= (uint8_t)(a[i] ^ b[i]);
  }
  return diff == 0;
}

void OtaCapsuleDecoder::freeContexts() {
  if (!contextsActive_) return;
  mbedtls_aes_free(&aesCtx_);
  mbedtls_md_free(&pkgShaCtx_);
  mbedtls_md_free(&plainShaCtx_);
  contextsActive_ = false;
}

void OtaCapsuleDecoder::abort() {
  if (updateBegun_) {
    Update.abort();
    updateBegun_ = false;
  }
  freeContexts();
  stage_ = CAP_IDLE;
}

void OtaCapsuleDecoder::reset() {
  abort();
  failed_ = false;
  lastError_ = "";
  headerPos_ = 0;
  versionCode_ = 0;
  pcbMask_ = 0;
  payloadSize_ = 0;
  payloadWritten_ = 0;
  versionStr_ = "";
  trailerPos_ = 0;
  ncOff_ = 0;
  memset(headerBuf_, 0, sizeof(headerBuf_));
  memset(trailerBuf_, 0, sizeof(trailerBuf_));
  memset(nonceCounter_, 0, sizeof(nonceCounter_));
  memset(streamBlock_, 0, sizeof(streamBlock_));
}

bool OtaCapsuleDecoder::failWith(const char *msg, String &errOut) {
  failed_ = true;
  lastError_ = msg ? msg : "";
  errOut = lastError_;
  abort();
  return false;
}

bool OtaCapsuleDecoder::begin(uint8_t activePcbType, String &errOut) {
  reset();
  activePcb_ = activePcbType;
  stage_ = CAP_HEADER;
  errOut = "";
  return true;
}

bool OtaCapsuleDecoder::parseHeaderAndInitUpdate(String &errOut) {
  if (memcmp(headerBuf_, "JWSPKG02", 8) != 0) {
    return failWith("Format paket OTA tidak sah (wajib kapsul JWSPKG02 bertanda tangan resmi)", errOut);
  }
  versionCode_ = readLe32(headerBuf_ + 8);
  pcbMask_ = headerBuf_[12];
  payloadSize_ = readLe32(headerBuf_ + 16);

  char verBuf[29];
  memcpy(verBuf, headerBuf_ + 36, 28);
  verBuf[28] = '\0';
  versionStr_ = String(verBuf);
  versionStr_.trim();

  if (payloadSize_ < 32 || payloadSize_ > 1572864UL) {
    return failWith("Ukuran payload firmware pada kapsul OTA tidak valid", errOut);
  }
  if (pcbMask_ != 0 && activePcb_ != 0 && pcbMask_ != activePcb_) {
    return failWith("Paket firmware tidak cocok untuk tipe PCB perangkat ini", errOut);
  }

  // Turunkan kunci AES-256-CTR dari SHA-256("JWS-OTA2:" + JWS_OTA_SECRET)
  uint8_t encKey[32];
  const String keySeed = String("JWS-OTA2:") + JWS_OTA_SECRET;
  mbedtls_md(mbedtls_md_info_from_type(MBEDTLS_MD_SHA256),
             (const uint8_t *)keySeed.c_str(),
             keySeed.length(),
             encKey);

  mbedtls_aes_init(&aesCtx_);
  mbedtls_aes_setkey_enc(&aesCtx_, encKey, 256);
  ncOff_ = 0;
  memcpy(nonceCounter_, headerBuf_ + 20, 16);
  memset(streamBlock_, 0, sizeof(streamBlock_));

  const mbedtls_md_info_t *shaInfo = mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
  mbedtls_md_init(&pkgShaCtx_);
  mbedtls_md_setup(&pkgShaCtx_, shaInfo, 0);
  mbedtls_md_starts(&pkgShaCtx_);
  mbedtls_md_update(&pkgShaCtx_, headerBuf_, sizeof(headerBuf_));

  mbedtls_md_init(&plainShaCtx_);
  mbedtls_md_setup(&plainShaCtx_, shaInfo, 0);
  mbedtls_md_starts(&plainShaCtx_);
  contextsActive_ = true;

  if (!Update.begin((size_t)payloadSize_)) {
    return failWith("Memori flash OTA tidak mencukupi", errOut);
  }
  updateBegun_ = true;
  payloadWritten_ = 0;
  stage_ = CAP_PAYLOAD;
  return true;
}

bool OtaCapsuleDecoder::write(const uint8_t *data, size_t len, String &errOut) {
  if (failed_) {
    errOut = lastError_;
    return false;
  }
  size_t off = 0;
  while (off < len) {
    if (stage_ == CAP_HEADER) {
      size_t take = min(len - off, sizeof(headerBuf_) - headerPos_);
      memcpy(headerBuf_ + headerPos_, data + off, take);
      headerPos_ += take;
      off += take;
      if (headerPos_ == sizeof(headerBuf_)) {
        if (!parseHeaderAndInitUpdate(errOut)) return false;
      }
    } else if (stage_ == CAP_PAYLOAD) {
      uint32_t remain = payloadSize_ - payloadWritten_;
      size_t step = min(len - off, (size_t)min<uint32_t>(remain, 256));
      if (step == 0) {
        stage_ = CAP_TRAILER;
        continue;
      }
      mbedtls_md_update(&pkgShaCtx_, data + off, step);
      uint8_t plainBuf[256];
      if (mbedtls_aes_crypt_ctr(&aesCtx_,
                                step,
                                &ncOff_,
                                nonceCounter_,
                                streamBlock_,
                                data + off,
                                plainBuf) != 0) {
        return failWith("Dekripsi blok OTA gagal", errOut);
      }
      if (payloadWritten_ == 0 && plainBuf[0] != 0xE9) {
        return failWith("Kunci dekripsi tidak cocok atau isi biner bukan firmware ESP32", errOut);
      }
      mbedtls_md_update(&plainShaCtx_, plainBuf, step);
      if (Update.write(plainBuf, step) != step) {
        char eb[52];
        snprintf(eb, sizeof(eb), "Gagal menulis blok OTA ke flash: %u", (unsigned)Update.getError());
        return failWith(eb, errOut);
      }
      payloadWritten_ += (uint32_t)step;
      off += step;
      if (payloadWritten_ == payloadSize_) {
        stage_ = CAP_TRAILER;
      }
    } else if (stage_ == CAP_TRAILER) {
      size_t take = min(len - off, sizeof(trailerBuf_) - trailerPos_);
      memcpy(trailerBuf_ + trailerPos_, data + off, take);
      trailerPos_ += take;
      off += take;
      if (trailerPos_ == sizeof(trailerBuf_)) {
        stage_ = CAP_DONE;
      }
    } else {
      return failWith("Ukuran data melebihi panjang paket kapsul OTA", errOut);
    }
  }
  return true;
}

bool OtaCapsuleDecoder::finalize(String &errOut) {
  if (failed_) {
    errOut = lastError_;
    return false;
  }
  if (stage_ != CAP_DONE || payloadWritten_ != payloadSize_ || trailerPos_ != sizeof(trailerBuf_)) {
    return failWith("Paket kapsul OTA terpotong atau tidak lengkap", errOut);
  }

  const uint8_t *expectedPlainSha = trailerBuf_;
  const uint8_t *expectedEcdsaSig = trailerBuf_ + 32;

  // Tanda tangan ECDSA P-256 menandatangani SHA-256([header 64B || encryptedPayload || expectedPlainSha 32B])
  mbedtls_md_update(&pkgShaCtx_, expectedPlainSha, 32);
  uint8_t pkgHash[32];
  mbedtls_md_finish(&pkgShaCtx_, pkgHash);

  uint8_t computedPlainSha[32];
  mbedtls_md_finish(&plainShaCtx_, computedPlainSha);
  freeContexts();

  if (!LicenseManager::verifyEcdsaP256(pkgHash, expectedEcdsaSig)) {
    return failWith("Tanda tangan ECDSA kapsul OTA tidak sah (ditolak)", errOut);
  }
  if (!constTimeEq32(computedPlainSha, expectedPlainSha)) {
    return failWith("Checksum SHA-256 biner hasil dekripsi tidak cocok", errOut);
  }
  if (!Update.end(true)) {
    updateBegun_ = false;
    char eb[52];
    snprintf(eb, sizeof(eb), "Finalisasi partisi OTA gagal: %u", (unsigned)Update.getError());
    return failWith(eb, errOut);
  }
  updateBegun_ = false;
  return true;
}
