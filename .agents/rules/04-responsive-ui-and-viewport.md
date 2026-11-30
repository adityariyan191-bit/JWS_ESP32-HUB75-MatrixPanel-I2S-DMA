# Aturan: Desain Profesional, Layar Penuh & Responsif Lintas Perangkat

Aturan ini WAJIB dipatuhi setiap kali membuat halaman baru atau mengubah UI di **Portal Web (`web_app/frontend/`)** maupun **Aplikasi Android (`Android_app/`)**:

1. **Layar Penuh & Pemanfaatan Ruang Profesional**:
   - **Web (`web_app/frontend/`)**: Kerangka aplikasi wajib mengisi penuh tinggi viewport (`min-height: 100dvh` kolom fleksibel: header menempel -> `main` `flex: 1` -> footer). Kontainer utama dan hero/header/footer harus memanfaatkan lebar layar secara proporsional hingga layar laptop/monitor lebar (`max-width: min(1600px, 100%)` dengan padding responsif `clamp(14px, 2.5vw, 40px)`) — DILARANG membiarkan ruang kosong besar di kiri/kanan pada monitor desktop atau membiarkan halaman pendek menggantung di tengah tanpa struktur penuh.
   - **Android (`Android_app/`)**: Gunakan `SafeArea` / `Scaffold` penuh, dukung orientasi potret maupun lanskap serta layar tablet (`>= 600dp`) dengan grid adaptif (`LayoutBuilder`).

2. **Anti-Tumpuk & Anti-Meluber (`0` Scroll Horizontal)**:
   - Seluruh grid CSS wajib memakai `minmax(min(100%, <min-px>), 1fr)` dan elemen anak flex/grid wajib memiliki `min-width: 0` agar tidak pernah meluber ke kanan di layar HP `360px`.
   - Pada layar sempit (`< 768px` di web atau `< 380dp` di Android), baris tombol/ikon/formulir input wajib menggunakan `Wrap` atau susunan vertikal — DILARANG memaksa 3+ input/tombol dalam satu `Row` tetap.
   - Teks panjang (judul, SSID, checksum SHA-256, nama berkas) wajib memakai `overflow: ellipsis` / `overflow-wrap: anywhere` / `Flexible` agar tidak menumpuk di atas lencana/ikon tetangga.
   - Header navigasi web pada perangkat mobile (`< 768px`) harus memakai tombol menu lipat yang rapi, bukan menumpuk 5+ tab menjadi beberapa baris yang menghabiskan tinggi layar.

3. **Matriks Pengecekan Layar Wajib (Sebelum Selesai)**:
   - **Web**: Uji `scrollWidth <= clientWidth` dan bebas tumpang-tindih elemen di minimal 4 ukuran layar:
     - HP Potret (`360x800`)
     - Tablet (`768x1024`)
     - Laptop (`1366x768`)
     - Desktop Full-HD (`1920x1080`)
   - **Android Flutter**: Uji perenderan widget di `360x780` (HP kompak) dan `1024x768` (tablet/lanskap) tanpa `RenderFlex overflow`.
