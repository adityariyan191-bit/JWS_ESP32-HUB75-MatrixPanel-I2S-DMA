# Rule: Modularisasi & Batas Konteks

1. Pertahankan batas tegas antarlapisan (`ARCHITECTURE.md`). Jangan campur IO jaringan/socket ke dalam UI widget Flutter atau logic hisab `PRayer`.
2. Jika halaman Flutter atau handler Express melampaui ~400 baris, ekstrak sub-komponen ke widget privat/file route terpisah.
3. Jangan tambahkan dependency pihak ketiga jika stdlib (`dart:io`, Node built-ins `fs`/`crypto`/`fetch`, Arduino SDK) atau native `MainActivity.kt` sudah mencukupi.
