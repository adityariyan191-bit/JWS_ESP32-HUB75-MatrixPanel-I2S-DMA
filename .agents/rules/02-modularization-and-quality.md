# Aturan: Modularisasi & Batas Konteks

1. Pertahankan batas tegas antarlapisan (`ARCHITECTURE.md`). Jangan mencampur IO jaringan/socket ke dalam UI widget Flutter atau logika hisab `PRayer`.
2. Jika halaman Flutter atau handler Express melampaui ~400 baris, ekstrak sub-komponen ke widget privat atau berkas rute terpisah.
3. Jangan menambahkan pustaka pihak ketiga bila pustaka standar (`dart:io`, Node bawaan `fs`/`crypto`/`fetch`, Arduino SDK) atau jembatan native `MainActivity.kt` sudah mencukupi.
4. Ikuti `.agents/rules/05-bahasa-indonesia-wajib.md`: tulis komentar, docstring, catatan konfigurasi, pesan UI, dan penamaan baru dalam Bahasa Indonesia yang jelas.
