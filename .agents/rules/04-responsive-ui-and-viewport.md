# Rule: Desain Profesional, Full-Screen & Responsif Lintas Perangkat

Aturan ini WAJIB dipatuhi setiap kali membuat halaman baru atau mengubah UI di **Web Portal (`web_app/frontend/`)** maupun **Aplikasi Android (`Android_app/`)**:

1. **Full-Screen & Pemanfaatan Ruang Profesional**:
   - **Web (`web_app/frontend/`)**: Shell aplikasi wajib mengisi penuh tinggi viewport (`min-height: 100dvh` flex column: sticky header -> `main` `flex: 1` -> footer). Kontainer utama dan hero/header/footer harus memanfaatkan lebar layar secara proporsional hingga layar laptop/monitor lebar (`max-width: min(1600px, 100%)` dengan padding responsif `clamp(14px, 2.5vw, 40px)`) — DILARANG membiarkan ruang kosong besar di kiri/kanan pada monitor desktop atau membiarkan halaman pendek menggantung di tengah tanpa struktur penuh.
   - **Android (`Android_app/`)**: Gunakan `SafeArea` / `Scaffold` penuh, dukung orientasi portrait maupun landscape serta layar tablet (`>= 600dp`) dengan grid adaptif (`LayoutBuilder`).

2. **Anti-Tumpuk & Anti-Overflow (`0` Horizontal Scroll)**:
   - Seluruh grid CSS wajib memakai `minmax(min(100%, <min-px>), 1fr)` dan child flex/grid wajib memiliki `min-width: 0` agar tidak pernah meluber ke kanan di layar HP `360px`.
   - Pada layar sempit (`< 768px` di web atau `< 380dp` di Android), baris tombol/ikon/form input wajib menggunakan `Wrap` atau stack vertikal—DILARANG memaksa 3+ input/tombol dalam satu `Row` tetap.
   - Teks panjang (judul, SSID, checksum SHA-256, nama file) wajib memakai `overflow: ellipsis` / `overflow-wrap: anywhere` / `Flexible` agar tidak menumpuk di atas badge/ikon tetangga.
   - Header navigasi web pada mobile (`< 768px`) harus memakai menu toggle yang rapi, bukan menumpuk 5+ tab menjadi beberapa baris yang memakan tinggi layar.

3. **Matriks Pengecekan Layar Wajib (Sebelum Selesai)**:
   - **Web**: Uji `scrollWidth <= clientWidth` dan bebas overlap elemen di minimal 4 viewport:
     - HP Portrait (`360x800`)
     - Tablet (`768x1024`)
     - Laptop (`1366x768`)
     - Desktop Full-HD (`1920x1080`)
   - **Android Flutter**: Uji rendering widget di `360x780` (HP kompak) dan `1024x768` (tablet/landscape) tanpa `RenderFlex overflow`.
