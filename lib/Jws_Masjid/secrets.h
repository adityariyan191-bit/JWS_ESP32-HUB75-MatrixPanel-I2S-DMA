#pragma once

// Master secret key untuk verifikasi offline HMAC-SHA256 aktivasi perangkat.
// Pada build produksi, override via build_flags PlatformIO (-DJWS_LICENSE_SECRET=\"...\")
// agar sama dengan LICENSE_SECRET_KEY di .env server portal web.
#ifndef JWS_LICENSE_SECRET
#define JWS_LICENSE_SECRET "JWS-ALJANNAH-2026-HMAC-SECRET"
#endif
