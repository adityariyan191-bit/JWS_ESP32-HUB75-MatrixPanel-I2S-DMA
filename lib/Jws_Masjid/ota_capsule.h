#pragma once
#include <Arduino.h>
#include <mbedtls/aes.h>
#include <mbedtls/md.h>

/// Dekoder streaming paket OTA terenkripsi format `JWSPKG02` (AES-256-CTR + SHA-256 + ECDSA P-256).
class OtaCapsuleDecoder {
 public:
  OtaCapsuleDecoder() = default;
  ~OtaCapsuleDecoder();

  void reset();
  bool begin(uint8_t activePcbType, String &errOut);
  bool write(const uint8_t *data, size_t len, String &errOut);
  bool finalize(String &errOut);
  void abort();

  bool hasFailed() const { return failed_; }
  const String &error() const { return lastError_; }
  uint32_t payloadSize() const { return payloadSize_; }
  uint8_t progressPercent() const {
    return payloadSize_ ? (uint8_t)min<uint32_t>(100U, (payloadWritten_ * 100UL) / payloadSize_) : 0;
  }
  uint32_t versionCode() const { return versionCode_; }
  const String &versionString() const { return versionStr_; }

 private:
  enum Stage : uint8_t {
    CAP_IDLE = 0,
    CAP_HEADER,
    CAP_PAYLOAD,
    CAP_TRAILER,
    CAP_DONE,
  };

  bool parseHeaderAndInitUpdate(String &errOut);
  bool failWith(const char *msg, String &errOut);
  void freeContexts();
  static uint32_t readLe32(const uint8_t *p);
  static bool constTimeEq32(const uint8_t *a, const uint8_t *b);

  Stage stage_ = CAP_IDLE;
  uint8_t activePcb_ = 0;
  bool contextsActive_ = false;
  bool updateBegun_ = false;
  bool failed_ = false;
  String lastError_;

  uint8_t headerBuf_[64] = {0};
  size_t headerPos_ = 0;
  uint32_t versionCode_ = 0;
  uint8_t pcbMask_ = 0;
  uint32_t payloadSize_ = 0;
  uint32_t payloadWritten_ = 0;
  String versionStr_;

  // Trailer 96 byte: plainSha256 (32B) + tanda tangan ECDSA P-256 raw r||s (64B)
  uint8_t trailerBuf_[96] = {0};
  size_t trailerPos_ = 0;

  mbedtls_aes_context aesCtx_{};
  size_t ncOff_ = 0;
  uint8_t nonceCounter_[16] = {0};
  uint8_t streamBlock_[16] = {0};
  mbedtls_md_context_t pkgShaCtx_{};
  mbedtls_md_context_t plainShaCtx_{};
};
