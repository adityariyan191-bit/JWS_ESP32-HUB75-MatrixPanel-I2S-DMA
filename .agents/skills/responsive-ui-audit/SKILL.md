---
name: responsive-ui-audit
description: >-
  Digunakan setiap kali membuat atau mengubah halaman, komponen, atau tata letak di web_app/frontend/ maupun Android_app/lib/pages/ untuk memastikan tampilan layar penuh, nol elemen menumpuk, nol scroll horizontal, dan kerapian visual di layar HP, tablet, laptop, serta desktop.
---

# Keahlian Audit UI Responsif Multi-Perangkat & Layar Penuh

## Matriks Ukuran Layar Uji
| Kelas Perangkat | Viewport Web | Ukuran Uji Android |
| :--- | :--- | :--- |
| Ponsel Kompak | `360x800` | `360x780` |
| Tablet / Laptop Kecil | `768x1024` | `1024x768` |
| Laptop Standar | `1366x768` | — |
| Desktop Layar Penuh | `1920x1080` | — |

## Langkah Verifikasi Web
1. Bangun berkas produksi web (`cd web_app && npm run build`).
2. Jalankan server lokal (`npm start` pada `127.0.0.1:4000`) dan uji memakai peramban headless di keempat ukuran layar serta seluruh tab (`landing`, `portal`/`workspace`, `pricing`, `sync`, `admin`):
   - Pastikan `document.documentElement.scrollWidth <= window.innerWidth` (nol scroll horizontal).
   - Pastikan kerangka utama mengisi penuh tinggi layar (`min-height: 100dvh`).
   - Pastikan nol tumpang-tindih kotak batas antara elemen interaktif/kartu serta tidak ada teks terpotong keluar wadah.
3. Pastikan mode Terang dan Gelap menjaga kontras terbaca (`#FDBA21` Kuning Emas + `#F8FAFC`/`#0F172A` Slate).

## Langkah Verifikasi Android Flutter
1. Jalankan `flutter test --no-pub` termasuk perenderan multi-ukuran (`360x780` dan `1024x768`) di seluruh halaman `Android_app/lib/pages/`.
2. Pastikan nol galat `RenderFlex overflowed` pada hasil pengujian.
