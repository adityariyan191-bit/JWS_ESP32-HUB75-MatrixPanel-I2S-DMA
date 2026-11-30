# Graph Report - .  (2026-11-30)

## Corpus Check
- 90 files · ~52,140 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1190 nodes · 1605 edges · 61 communities (56 shown, 5 thin omitted)
- Extraction: 96% EXTRACTED · 4% INFERRED · 0% AMBIGUOUS · INFERRED: 68 edges (avg confidence: 0.86)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Flutter JWS Data Models
- JwsController State & Sync
- ESP32 Prayer & Hijri Calc
- ESP32 TCP Server & EEPROM
- Flutter Prayer & Qibla Math
- Web Portal DevOps & PM2
- Android Kotlin Native Bridge
- JWS TCP Protocol Commands
- AuthController & RBAC Logic
- Flutter Material Theme Palette
- Flutter HTTP & Portal Client
- Flutter Prayer & Qibla UI
- Flutter System & Panel UI
- Backend Express Dependencies
- Frontend React Dependencies
- MainShell Drawer Navigation
- Flutter PlatformBridge Channels
- Web Backend Express API
- LED Message Editor & Preview
- Firmware & Cloud OTA UI
- Shared UI Widgets & Banners
- Alarm & Schedule UI
- DFPlayer Audio Control UI
- Login, Register & Users UI
- Dashboard Telemetry & Clock UI
- Frontend TypeScript Config
- Frontend API Client & Formatters
- Flutter Stateful Page Classes
- WiFi Scan & Bind UI
- Flutter App Entrypoint
- Iqomah Duration Settings UI
- Web Monorepo Workspaces
- Web Shared Protocol & Catalog
- Flutter Android Agent Spec
- Shared TypeScript Config
- Backend TypeScript Config
- Cross-Target Sync Checker
- Web Package Metadata
- UI Subcomponents & Helpers
- Flutter Unit & Widget Tests
- Orchestrator & WebDevOps Agents
- Build Gate & Git Rules
- Graphify-First Rules & Docs
- Protocol Sync Guard Skill
- Workspace Skills & Firmware Rules
- ESP32 Embedded Agent Spec
- Architecture & Modularity Docs
- Deploy-Bundle Packager Script
- Android Plugin Registrant
- Android Gradle Wrapper
- Super Admin Identifier
- Nullable Double References
- Dynamic Map References
- Nullable String References
- Empty Readme Placeholder

## God Nodes (most connected - your core abstractions)
1. `MainActivity` - 27 edges
2. `loop()` - 16 edges
3. `JwsController` - 14 edges
4. `PortalStore` - 13 edges
5. `compilerOptions` - 13 edges
6. `AGENTS.md Monorepo Governance & Rules` - 13 edges
7. `createApp()` - 11 edges
8. `syncWithCloudPortal()` - 10 edges
9. `compilerOptions` - 10 edges
10. `bacaEEPROMString()` - 9 edges

## Surprising Connections (you probably didn't know these)
- `loop()` --calls--> `SerialWifi()`  [INFERRED]
  src/main.cpp → lib/Jws_Masjid/Bagian_Remot_Wifi.cpp
- `SavePrm()` --calls--> `update_All_data()`  [INFERRED]
  lib/Jws_Masjid/Bagian_Remot_Wifi.cpp → src/main.cpp
- `setup()` --calls--> `SendCon()`  [INFERRED]
  src/main.cpp → lib/Jws_Masjid/Bagian_Remot_Wifi.cpp
- `setup()` --calls--> `I2C_ClearBus()`  [INFERRED]
  src/main.cpp → lib/Jws_Masjid/Bagian_Remot_Wifi.cpp
- `loop()` --calls--> `check_azzan()`  [INFERRED]
  src/main.cpp → lib/Jws_Masjid/Tampilan.cpp

## Import Cycles
- None detected.

## Communities (61 total, 5 thin omitted)

### Community 0 - "Flutter JWS Data Models"
Cohesion: 0.02
Nodes (114): aEn, alEn, alH, alM, altitude, alTrk, apPassword, apSsid (+106 more)

### Community 1 - "JwsController State & Sync"
Cohesion: 0.03
Nodes (70): JwsDeviceInfo, PortalManifest, _audio, beepTest, bindExistingWifiAndSync, _cachedFirmwarePath, _cachedFirmwareVersion, _cachedFwPathKey (+62 more)

### Community 2 - "ESP32 Prayer & Hijri Calc"
Cohesion: 0.09
Nodes (42): JamDanMenit, Dql(), E_Julian_date(), EqT(), fix_angle(), fix_hour(), get_julian_date(), hariDariTanggal() (+34 more)

### Community 3 - "ESP32 TCP Server & EEPROM"
Cohesion: 0.09
Nodes (35): HTTPClient, bacaEEPROMString(), String, EEPROMReadfloat(), EEPROMReadint(), EEPROMWritefloat(), I2C_ClearBus(), OpenCon() (+27 more)

### Community 4 - "Flutter Prayer & Qibla Math"
Cohesion: 0.05
Nodes (43): calculate, calculateDistanceToKaabaKm, calculateQiblaBearing, _d2r, day, _eJulianDate, _equationOfTime, _fixAngle (+35 more)

### Community 5 - "Web Portal DevOps & PM2"
Cohesion: 0.08
Nodes (42): Web Portal Build, Test, Sync Check & Bundle Gate, Build-Only Deploy Bundle (web_app/deploy-bundle), web-portal-deploy Skill, Proxmox Native PM2 & Nginx UI Runtime (127.0.0.1:4000), Web Portal Monorepo Workspaces (@jws/shared, @jws/backend, @jws/frontend), Auto-Publish Firmware .bin & Android .apk to Portal (/api/admin/firmware, /api/admin/app), CI Job: build-android (Flutter 3.41.5 + Java 21 APK), CI Job: build-firmware (PlatformIO ESP32 firmware.bin) (+34 more)

### Community 6 - "Android Kotlin Native Bridge"
Cohesion: 0.10
Nodes (19): Boolean, Double, FlutterEngine, Map, String, MainActivity, Array, BroadcastReceiver (+11 more)

### Community 7 - "JWS TCP Protocol Commands"
Cohesion: 0.05
Nodes (37): beepTest, defaultIp, defaultPassword, defaultPort, defaultSsid, JwsProtocol, playTrack, reboot (+29 more)

### Community 8 - "AuthController & RBAC Logic"
Cohesion: 0.06
Nodes (35): UserAccount, canManageAccounts, canManageSystem, canUploadFirmware, _currentUser, deleteUser, _generateSalt, hashPassword (+27 more)

### Community 9 - "Flutter Material Theme Palette"
Cohesion: 0.06
Nodes (34): AppStatusColors, AppTheme, AppThemeX, border, _build, copyWith, danger, dark (+26 more)

### Community 10 - "Flutter HTTP & Portal Client"
Cohesion: 0.06
Nodes (31): downloadPortalBinary, fetchAudio, fetchInfo, fetchPortalManifest, fetchSettings, _getJson, ip, JwsClient (+23 more)

### Community 11 - "Flutter Prayer & Qibla UI"
Cohesion: 0.06
Nodes (30): _altCtrl, build, _centerDateStrip, _chCtrl, compassStream, createState, _dayOffset, dispose (+22 more)

### Community 12 - "Flutter System & Panel UI"
Cohesion: 0.07
Nodes (29): _applyPreset, _apPwCtrl, _apSsidCtrl, auth, build, _buzzer, _countCtrl, createState (+21 more)

### Community 13 - "Backend Express Dependencies"
Cohesion: 0.07
Nodes (29): busboy, cors, express, @types/busboy, @types/cors, @types/express, @types/node, dependencies (+21 more)

### Community 14 - "Frontend React Dependencies"
Cohesion: 0.07
Nodes (28): lucide-react, react, react-dom, @types/react, @types/react-dom, vite, @vitejs/plugin-react, dependencies (+20 more)

### Community 15 - "MainShell Drawer Navigation"
Cohesion: 0.08
Nodes (26): alarm_page.dart, _activeId, adminOnly, _allItems, auth, build, _buildBody, createState (+18 more)

### Community 16 - "Flutter PlatformBridge Channels"
Cohesion: 0.07
Nodes (26): altitude, bindCurrentWifi, _compass, compassHeadingStream, connectWifi, discoverJwsIp, GeoLocationData, getCurrentSsid (+18 more)

### Community 17 - "Web Backend Express API"
Cohesion: 0.17
Nodes (10): buildNginxConfigText(), createApp(), __dirname, main(), resolveFrontendDist(), hashPassword(), PortalDb, PortalStore (+2 more)

### Community 18 - "LED Message Editor & Preview"
Cohesion: 0.09
Nodes (21): MessageStyle, _anim, _blinkTimer, _blinkVisible, build, createState, _ctrls, dispose (+13 more)

### Community 19 - "Firmware & Cloud OTA UI"
Cohesion: 0.10
Nodes (21): auth, _autoOta, _autoOtaInitialized, build, createState, dispose, FirmwarePage, _FirmwarePageState (+13 more)

### Community 20 - "Shared UI Widgets & Banners"
Cohesion: 0.09
Nodes (21): bg, build, child, color, icon, isError, isSuccess, jws (+13 more)

### Community 21 - "Alarm & Schedule UI"
Cohesion: 0.10
Nodes (20): build, canTest, createState, _draft, enabled, hour, initState, jws (+12 more)

### Community 22 - "DFPlayer Audio Control UI"
Cohesion: 0.10
Nodes (19): JwsAudioSettings, build, createState, _draft, enabled, initState, _isPlaying, jws (+11 more)

### Community 23 - "Login, Register & Users UI"
Cohesion: 0.11
Nodes (19): UserRole, auth, build, createState, dispose, _emailCtrl, _loading, LoginPage (+11 more)

### Community 24 - "Dashboard Telemetry & Clock UI"
Cohesion: 0.11
Nodes (18): build, _clockTimer, createState, dispose, icon, initState, jws, label (+10 more)

### Community 25 - "Frontend TypeScript Config"
Cohesion: 0.11
Nodes (18): DOM, DOM.Iterable, ES2022, src, compilerOptions, allowImportingTsExtensions, isolatedModules, jsx (+10 more)

### Community 26 - "Frontend API Client & Formatters"
Cohesion: 0.24
Nodes (12): formatBytes(), formatIdr(), portalApi, PublicManifest, App(), Tab, AdminTab(), Props (+4 more)

### Community 27 - "Flutter Stateful Page Classes"
Cohesion: 0.16
Nodes (17): AlarmPage, _AlarmPageState, AudioPage, _AudioPageState, DashboardPage, _DashboardPageState, _LedPreviewBanner, _LedPreviewBannerState (+9 more)

### Community 28 - "WiFi Scan & Bind UI"
Cohesion: 0.12
Nodes (16): build, _connect, createState, dispose, initState, _ipCtrl, jws, _networks (+8 more)

### Community 29 - "Flutter App Entrypoint"
Cohesion: 0.14
Nodes (14): auth, build, init, jws, main, prefs, AuthController, JwsController (+6 more)

### Community 30 - "Iqomah Duration Settings UI"
Cohesion: 0.14
Nodes (14): JwsSettings, build, createState, _enabled, initState, IqomahPage, _IqomahPageState, jws (+6 more)

### Community 31 - "Web Monorepo Workspaces"
Cohesion: 0.13
Nodes (14): backend, frontend, shared, name, private, scripts, build, bundle (+6 more)

### Community 32 - "Web Shared Protocol & Catalog"
Cohesion: 0.17
Nodes (13): AppRelease, checkCompatibility(), compareSemver(), DEFAULT_DOMAIN_SETTINGS, DEFAULT_MODULES, DEFAULT_PACKAGES, DomainCloudflareSettings, FirmwareRelease (+5 more)

### Community 33 - "Flutter Android Agent Spec"
Cohesion: 0.19
Nodes (13): flutter-android Agent (Flutter & Android Engineer), Android_app/ Workspace, Android Build Gate (flutter analyze, flutter test, APK release JDK 21 JBR), Hisab Sholat (Prayer Calculation), Kotlin Native Bridge (MainActivity.kt), Layer Separation (models -> utils/services -> state -> pages/widgets), Double-Guard RBAC & Light/Dark #FDBA21 Theme, Zero-Bloat Stdlib & Native Bridge First Rule (+5 more)

### Community 34 - "Shared TypeScript Config"
Cohesion: 0.15
Nodes (12): compilerOptions, declaration, esModuleInterop, module, moduleResolution, outDir, rootDir, skipLibCheck (+4 more)

### Community 35 - "Backend TypeScript Config"
Cohesion: 0.17
Nodes (11): compilerOptions, esModuleInterop, module, moduleResolution, outDir, rootDir, skipLibCheck, strict (+3 more)

### Community 36 - "Cross-Target Sync Checker"
Cohesion: 0.17
Nodes (10): __dirname, flutterClient, flutterPubspec, fwVersionMatch, missingInFirmware, missingInFlutter, repoRoot, requiredFirmwareEndpoints (+2 more)

### Community 37 - "Web Package Metadata"
Cohesion: 0.17
Nodes (11): devDependencies, typescript, typescript, main, name, scripts, build, test (+3 more)

### Community 38 - "UI Subcomponents & Helpers"
Cohesion: 0.18
Nodes (11): JwsAlBarokahApp, _ScheduleCard, _PhaseRow, AccountManagerPage, _ShortcutTile, _InfoRow, _QiblaBottomSheet, ConnectionStatusBanner (+3 more)

### Community 39 - "Flutter Unit & Widget Tests"
Cohesion: 0.18
Nodes (10): main, package:flutter/material.dart, package:flutter_test/flutter_test.dart, package:jws_al_barokah/main.dart, package:jws_al_barokah/models/jws_models.dart, package:jws_al_barokah/services/jws_protocol.dart, package:jws_al_barokah/state/auth_controller.dart, package:jws_al_barokah/state/jws_controller.dart (+2 more)

### Community 40 - "Orchestrator & WebDevOps Agents"
Cohesion: 0.22
Nodes (10): jws-orchestrator Agent (JWS Monorepo Orchestrator), Cross-Target API/TCP/EEPROM Synchronization Mandate, web-devops Agent (Web Portal & DevOps Engineer), Zero Native C++ Addons & Compiled-Only deploy-bundle/ Constraint, Deployment Stack (PM2, Proxmox Nginx UI, Cloudflare DNS, GitHub Actions), Web Portal & CI/CD Area (web_app/, .github/workflows/), Web Verification Gate (npm run build, test, bundle, check:sync), Specialist Subagent Specs (agents/) (+2 more)

### Community 41 - "Build Gate & Git Rules"
Cohesion: 0.25
Nodes (9): Conventional Commits Local Git Hygiene Mandate, Local Git Commit Hygiene (Conventional Commits, No Auto Push), Rule 03: Mandatory Build, Sync & Git Local Commit Gate, Contract Sync Gate (npm run check:sync -> SYNC_OK), Target Build Gates (ESP32, Android, Web), Applicable Target Build & Test Gates, Conventional Commits Local Commit (No Auto Push), Skill: git-build-release (+1 more)

### Community 42 - "Graphify-First Rules & Docs"
Cohesion: 0.29
Nodes (8): Graphify-First Query & Select-String Mandate, AGENTS.md, Knowledge Graph (graphify-out/), Domain Rules (rules/), graphify-out/graph.json & GRAPH_REPORT.md, Graph Refresh (--update / post-commit hook), Rule 01: Graphify-First Exploration, Knowledge Graph Freshness (graphify --update / post-commit hook)

### Community 43 - "Protocol Sync Guard Skill"
Cohesion: 0.52
Nodes (7): web_app/scripts/check-sync.mjs, HTTP Endpoint Sync Trigger (check-sync.mjs & Android_app/), Android Protocol & Models (jws_protocol.dart, jws_client.dart, jws_models.dart), Firmware Protocol Sources (WebHandler.cpp HTTP, Bagian_Remot_Wifi.cpp TCP:137), Skill: protocol-sync-guard, Sync Checker (check-sync.mjs, requiredFirmwareEndpoints -> SYNC_OK), Web Shared Contract (web_app/shared/src/index.ts, PROTOCOL_VERSION)

### Community 44 - "Workspace Skills & Firmware Rules"
Cohesion: 0.29
Nodes (7): Operational Skills Runbooks (skills/), skills.json, web-portal-deploy Skill, Locate Symbols First & Skip Large Headers (WebPage.h, Fonts/), Non-Blocking millis() Timers & ACTIVE_PIN.RELAY Guard, PIO Build & OTA Flash Budget (<= 90% of 1.31 MB, firmware.bin), Skill: esp32-jws-firmware

### Community 45 - "ESP32 Embedded Agent Spec"
Cohesion: 0.33
Nodes (6): esp32-embedded Agent (ESP32 Embedded Engineer), ESP32 Firmware Area (src/main.cpp, platformio.ini, lib/Jws_Masjid/), FIRMWARE_VERSION (lib/Jws_Masjid/WebHandler.cpp), ESP32 Peripherals (HUB75 DMA, RTC DS3231, DFPlayer Mini), ESP32 Network Channels (TCP:137, HTTP/OTA:80), Non-Blocking Loop, ACTIVE_PIN.* & Flash <= 90% Constraint

### Community 46 - "Architecture & Modularity Docs"
Cohesion: 0.40
Nodes (6): ARCHITECTURE.md, EEPROM 2048B Map, ~400-Line Extraction Threshold (Flutter Pages / Express Handlers), Strict Layer Boundary (No IO in Flutter Widgets or PRayer), Rule 02: Modularization & Context Boundaries, EEPROM 2048B Address Layout (0..1512)

### Community 47 - "Deploy-Bundle Packager Script"
Cohesion: 0.40
Nodes (5): copyDir(), __dirname, main(), outDir, rootDir

### Community 48 - "Android Plugin Registrant"
Cohesion: 0.60
Nodes (3): GeneratedPluginRegistrant, FlutterEngine, Keep

### Community 49 - "Android Gradle Wrapper"
Cohesion: 0.60
Nodes (3): gradlew script, die(), warn()

## Knowledge Gaps
- **695 isolated node(s):** `prefs`, `auth`, `jws`, `main`, `init` (+690 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **5 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `JwsController` connect `Flutter App Entrypoint` to `JwsController State & Sync`, `Flutter Prayer & Qibla UI`, `Flutter System & Panel UI`, `MainShell Drawer Navigation`, `LED Message Editor & Preview`, `Firmware & Cloud OTA UI`, `Shared UI Widgets & Banners`, `Alarm & Schedule UI`, `DFPlayer Audio Control UI`, `Dashboard Telemetry & Clock UI`, `WiFi Scan & Bind UI`, `Iqomah Duration Settings UI`?**
  _High betweenness centrality (0.032) - this node is a cross-community bridge._
- **Why does `JwsSettings` connect `Iqomah Duration Settings UI` to `Flutter JWS Data Models`, `JwsController State & Sync`, `Flutter Prayer & Qibla UI`, `Flutter System & Panel UI`, `LED Message Editor & Preview`?**
  _High betweenness centrality (0.017) - this node is a cross-community bridge._
- **Why does `JwsAudioSettings` connect `DFPlayer Audio Control UI` to `Flutter JWS Data Models`, `JwsController State & Sync`, `Alarm & Schedule UI`?**
  _High betweenness centrality (0.012) - this node is a cross-community bridge._
- **Are the 10 inferred relationships involving `loop()` (e.g. with `SerialWifi()` and `blinkBlock()`) actually correct?**
  _`loop()` has 10 INFERRED edges - model-reasoned connections that need verification._
- **What connects `prefs`, `auth`, `jws` to the rest of the system?**
  _695 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Flutter JWS Data Models` be split into smaller, more focused modules?**
  _Cohesion score 0.017391304347826087 - nodes in this community are weakly interconnected._
- **Should `JwsController State & Sync` be split into smaller, more focused modules?**
  _Cohesion score 0.028169014084507043 - nodes in this community are weakly interconnected._