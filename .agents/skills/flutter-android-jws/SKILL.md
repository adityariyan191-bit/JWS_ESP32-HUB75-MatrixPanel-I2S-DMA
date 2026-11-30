---
name: flutter-android-jws
description: >-
  Use when developing, testing, or building the Flutter Android app in Android_app/, including Kotlin native bridge MainActivity.kt, prayer calculation, RBAC, TCP/HTTP JWS client, or Portal OTA cache.
---

# Flutter Android JWS Skill

## Procedure
1. **Respect Layering**:
   - Keep `lib/models/` and `lib/utils/` free of Flutter UI and IO.
   - Route all sockets, HTTP, and `MethodChannel` calls through `lib/services/` and `lib/state/`.
   - Keep Android system APIs (WiFi scan/connect/`bindProcessToNetwork`, GPS, `.bin` picker, compass, APK download intent) in `Android_app/android/app/src/main/kotlin/com/albarokah/jws_al_barokah/MainActivity.kt`.
2. **RBAC & Safety**:
   - Enforce double-guard on `FirmwarePage`, `AccountManagerPage`, and `SistemPage`.
   - Always check `mounted` / `context.mounted` after `await` and dispose timers/controllers.
3. **Responsive & Overflow Check**:
   - Gunakan `LayoutBuilder`, `Wrap`, `Flexible`, dan `SingleChildScrollView` agar bebas `RenderFlex overflow` pada layar HP kompak (`360x780`) hingga tablet/landscape (`1024x768`).
   - Pastikan widget test memverifikasi halaman pada viewport kecil maupun besar.
4. **Analyze & Test**:
   ```powershell
   cd Android_app
   flutter analyze --no-pub
   flutter test --no-pub
   ```
   Must pass with **0 analyzer issues** and **100% test pass**.
5. **Build Release APK** (requires Android Studio Java 21 JBR for AGP 8.11 + Kotlin 2.2):
   ```powershell
   $env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
   $env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
   flutter build apk --release
   ```
   Verify output `Android_app/build/app/outputs/flutter-apk/app-release.apk`.
