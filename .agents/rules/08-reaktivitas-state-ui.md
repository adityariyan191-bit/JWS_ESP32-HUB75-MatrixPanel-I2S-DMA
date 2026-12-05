# Aturan: Reaktivitas State & Pembaruan UI Seketika (Android & Web)

Aturan ini WAJIB dipatuhi setiap kali membuat atau mengubah halaman, sub-halaman, kartu, modal, maupun manajemen state di **Aplikasi Android (`Android_app/`)** dan **Portal Web (`web_app/frontend/`)** agar UI selalu langsung berubah seketika (*real-time*) sesuai aksi pengguna tanpa harus keluar lalu masuk ulang ke halaman:

## 1. Aturan Wajib Aplikasi Android (`Android_app/`)
1. **Self-Listening Wajib (`ListenableBuilder` / `AnimatedBuilder`)**:
   - Setiap widget, kartu, dialog, modal sheet, atau sub-halaman yang membaca `JwsController` atau `AuthController` **WAJIB** membungkus pohon UI-nya sendiri memakai `ListenableBuilder(listenable: ...)` (atau `AnimatedBuilder`).
   - DILARANG mengandalkan `ListenableBuilder` dari halaman induk, karena pemanggilan `bukaSubHalaman(...)`, `Navigator.push(...)`, atau `showModalBottomSheet(...)` membentuk subtree rute terpisah yang **tidak ikut me-rebuild** saat `notifyListeners()` dipanggil.
2. **Pembaruan Optimistik + Rollback pada Kontrol Seketika**:
   - Aksi cepat yang menyentuh UI dan perangkat (seperti `setDisplayMode`, `setAutoModeCycleSeconds`, `saveNightSchedule`, `setBrightness`, `setBuzzer`, `setAudioVolume`, `playAudioTrack`, `stopAudioTrack`) WAJIB menyimpan state sebelumnya, memperbarui model di controller dan memanggil `notifyListeners()` sebelum `await` jaringan, lalu melakukan rollback + `notifyListeners()` apabila semua kanal kirim gagal.
3. **Sinkronisasi Draft Lokal Aman di Luar `build()`**:
   - `StatefulWidget` yang menyimpan draft lokal (`_draft`, `TextEditingController`, flag boolean) WAJIB menyinkronkan ulang state-nya saat identitas objek `settings`, `audio`, atau `deviceInfo` berubah memakai listener `addListener(...)` di `initState()`/`dispose()` (bukan `didUpdateWidget()` yang tidak terpanggil oleh `ListenableBuilder`, bukan pula memutasi `TextEditingController.text` di dalam `build()`, serta jangan memakai flag satu kali seumur hidup maupun gating `&& isDataLoaded` yang memblokir sinkronisasi).
4. **Kunci Dinamis pada `DropdownButtonFormField`**:
   - Setiap `DropdownButtonFormField<T>` yang memakai `initialValue` dinamis WAJIB memakai `key: ValueKey(...)` yang memuat nilai terikatnya agar tampilan pilihan dropdown langsung berubah saat data tersinkron atau di-reset secara programatik.
5. **Larangan Panggilan `client` Langsung dari Widget**:
   - Halaman dan sub-halaman dilarang memanggil `jws.client.*` langsung; seluruh mutasi ke ESP32 wajib lewat method `JwsController` agar state controller dan seluruh pendengar UI selalu serentak.

## 2. Aturan Wajib Portal Web (`web_app/frontend/`)
1. **Penyegaran State Setelah Mutasi**:
   - Setiap aksi `POST`, `PUT`, `PATCH`, atau `DELETE` di komponen React WAJIB berada dalam blok `try/catch/finally` dengan indikator sibuk (`busy`) anti-klik-ganda, langsung menyegarkan daftar lokal maupun `manifest` (`Promise.all([load...(), onRefresh()])`), serta menampilkan pesan toast/error yang jelas ke pengguna.
2. **Pemisahan Fetch API dari Pilihan Lokal**:
   - DILARANG memasukkan state pilihan dropdown lokal (seperti `selectedDevId`) yang tidak memengaruhi parameter URL endpoint ke array dependency `useCallback` pengambil daftar API. Gunakan updater fungsional (`setSelectedDevId((prev) => prev || ...)`) agar perpindahan pilihan terasa instan.
3. **Status Muat & Coba Ulang Eksplisit**:
   - Tab atau sub-panel yang menunggu data asinkron (seperti `domainCfg`) WAJIB menampilkan indikator memuat atau tombol muat ulang saat data gagal dimuat, dilarang merender ruang kosong tanpa penjelasan.

## 3. Kewajiban Uji Regresi Interaksi Real-Time
- Setiap perbaikan atau penambahan halaman/sub-halaman baru di Android wajib disertai pengujian `testWidgets` (khususnya saat dibuka melalui `bukaSubHalaman` / `Navigator.push`) yang mengetuk kontrol lalu memverifikasi perubahan UI (centang `ChoiceChip`/`Checkbox`, tombol aktif/nonaktif, label status) terjadi langsung tanpa `pop()` keluar halaman.
- Perubahan Portal Web wajib lulus `npm run build`, `npm test`, `npm run check:sync`, dan verifikasi interaktif pada sesi dev/preview.
