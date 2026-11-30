# Aturan: Penulisan Kode, Komentar, & Agen Wajib Bahasa Indonesia

Aturan ini WAJIB dipatuhi oleh seluruh agen AI dan pengembang di monorepo **JWS Al-JANNAH** (`src/`, `lib/Jws_Masjid/`, `Android_app/`, `web_app/`, `.github/`, `.agents/`, serta dokumentasi root):

1. **Bahasa Utama Aturan, Agen, & Dokumentasi**:
   - Seluruh berkas `AGENTS.md`, `.agents/rules/`, `.agents/agents/`, `.agents/skills/`, deskripsi workflow CI/CD, dan dokumentasi proyek wajib ditulis dalam **Bahasa Indonesia**.

2. **Komentar, Catatan, & Docstring Sumber Kode**:
   - Seluruh komentar baris/blok (`#`, `;`, `//`, `///`, `/* ... */`, `{/* ... */}`, `<!-- ... -->`), catatan `TODO`/`CATATAN`, docstring fungsi/kelas, serta judul blok uji (`test`, `testWidgets`, `group`, `describe`) wajib menggunakan **Bahasa Indonesia**.
   - Dilarang meninggalkan komentar berbahasa Inggris atau salinan komentar templat bawaan generator saat membuat atau mengubah berkas konfigurasi (`.ini`, `.yaml`, `.yml`, `.gradle.kts`, `.conf`, `.env.example`, `.gitignore`) maupun kode program.

3. **Penamaan Simbol & Kode Baru**:
   - Nama modul, komponen, kelas, fungsi, variabel, serta parameter internal yang baru dibuat **sebisa mungkin menggunakan Bahasa Indonesia** yang ringkas dan mudah dibaca (contoh: `muatKonfigurasiSistem`, `saklarGpio`, `cekKompatibilitas`, `kartuStatus`).
   - **Pengecualian Teknis (Jangan Diubah Sembarangan)**:
     - Kata kunci sintaks bahasa (`class`, `return`, `async`, `await`, `const`, `export`, dll.) serta API/anotasi resmi SDK & framework (`ESP.restart`, `SharedPreferences`, `WidgetTester`, `express.Router`, `minSdk`, `uses-material-design`).
     - Rute endpoint (`/api/...`), kode perintah TCP (`ZDT`, `YBL`, `YI1..7`), dan nama field JSON lintas-target yang terikat kontrak sinkronisasi (`web_app/shared/src/index.ts`, `web_app/scripts/check-sync.mjs`, `Android_app/lib/models/`, `lib/Jws_Masjid/WebHandler.cpp`).
     - Kode status/banner pendek di panel LED P5/P10 atau konstanta serial yang memang dirancang ringkas agar muat pada lebar piksel matriks (`64x32`).

4. **Teks Antarmuka Pengguna & Pesan Error**:
   - Seluruh label UI Web/Android, tombol, placeholder, dialog konfirmasi, tooltip, dan pesan error yang dibaca pengguna wajib memakai **Bahasa Indonesia** yang jelas dan sopan.
