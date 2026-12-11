import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jws_al_barokah/main.dart';
import 'package:jws_al_barokah/models/jws_models.dart';
import 'package:jws_al_barokah/services/jws_client.dart';
import 'package:jws_al_barokah/services/jws_protocol.dart';
import 'package:jws_al_barokah/services/platform_bridge.dart';
import 'package:jws_al_barokah/state/auth_controller.dart';
import 'package:jws_al_barokah/state/jws_controller.dart';
import 'package:jws_al_barokah/theme/app_theme.dart';
import 'package:jws_al_barokah/utils/katalog_mp3_jws.dart';
import 'package:jws_al_barokah/utils/prayer_calculator.dart';
import 'package:jws_al_barokah/pages/aktivasi_page.dart';
import 'package:jws_al_barokah/pages/alarm_page.dart';
import 'package:jws_al_barokah/pages/app_update_page.dart';
import 'package:jws_al_barokah/pages/audio_page.dart';
import 'package:jws_al_barokah/pages/audio_subpages.dart';
import 'package:jws_al_barokah/pages/auth_pages.dart';
import 'package:jws_al_barokah/pages/dashboard_page.dart';
import 'package:jws_al_barokah/pages/firmware_page.dart';
import 'package:jws_al_barokah/pages/firmware_subpages.dart';
import 'package:jws_al_barokah/pages/iqomah_page.dart';
import 'package:jws_al_barokah/pages/pesan_page.dart';
import 'package:jws_al_barokah/pages/pesan_subpages.dart';
import 'package:jws_al_barokah/pages/sistem_page.dart';
import 'package:jws_al_barokah/pages/sistem_subpages.dart';
import 'package:jws_al_barokah/pages/tema_warna_page.dart';
import 'package:jws_al_barokah/pages/waktu_page.dart';
import 'package:jws_al_barokah/pages/wifi_page.dart';
import 'package:jws_al_barokah/widgets/display_mode_card.dart';
import 'package:jws_al_barokah/widgets/jumat_schedule_card.dart';
import 'package:jws_al_barokah/widgets/menu_ikon_grid.dart';
import 'package:jws_al_barokah/widgets/pinout_config_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubBridge extends PlatformBridge {
  @override
  Future<bool> bindCurrentWifi() async => true;

  @override
  Future<void> unbindWifi() async {}

  @override
  Future<String?> getCurrentSsid() async => 'MSJ AL-BAROKAH_JWS-A4CF12-89B0';

  @override
  Future<Map<String, dynamic>> getAppVersionInfo() async => {
        'versionName': '1.3.0',
        'versionCode': 5,
      };

  @override
  Future<String?> getUpdateCacheDir() async => null;
}

class _StubClient extends JwsClient {
  bool licensed;
  PortalManifest manifest;

  _StubClient({this.licensed = false})
      : manifest = const PortalManifest(
          protocolVersion: '2026.11',
          compatible: true,
          compatibilityReason: 'OK',
          latestApp: PortalReleaseSummary(
            id: 'apk-5',
            version: '1.3.0',
            versionCode: 5,
            sha256: 'abc',
            sizeBytes: 2048,
            downloadUrl: 'http://127.0.0.1:4000/api/public/download/app/apk-5',
            changelog: 'Sama versi terpasang',
            minCompatibleVersion: 'v1.6.1',
            createdAt: '2026-12-02T00:15:00.000Z',
          ),
        );

  @override
  Future<bool> testConnection() async => true;

  @override
  Future<JwsSettings> fetchSettings() async =>
      const JwsSettings(apSsid: 'MSJ AL-BAROKAH_JWS-A4CF12-89B0');

  @override
  Future<JwsDeviceInfo> fetchInfo() async => JwsDeviceInfo(
        ssid: 'MSJ AL-BAROKAH_JWS-A4CF12-89B0',
        deviceId: 'JWS-A4CF12-89B0',
        isLicensed: licensed,
        mode: 'AP',
        nextBootMode: 'AP',
      );

  @override
  Future<JwsAudioSettings> fetchAudio() async => JwsAudioSettings.defaults();

  @override
  Future<Map<String, dynamic>> activateDevice(String code) async {
    licensed = true;
    return {'status': 'activated', 'is_licensed': true};
  }

  @override
  Future<String?> sendCommand(String cmd) async => null;

  @override
  Future<void> saveSettings(Map<String, dynamic> payload) async {}

  @override
  Future<void> saveSystem(Map<String, dynamic> payload) async {}

  @override
  Future<PortalManifest> fetchPortalManifest(String portalUrl) async => manifest;
}

void main() {
  group('PrayerCalculator', () {
    test('menghitung urutan 7 waktu sholat harian untuk Jakarta', () {
      final list = PrayerCalculator.calculate(
        date: DateTime(2026, 7, 15),
        latitude: -6.1751,
        longitude: 106.8272,
        timezone: 7.0,
        nowOverride: DateTime(2026, 7, 15, 10, 0),
      );

      expect(list.length, 7);
      expect(list.map((e) => e.name).toList(), [
        'Imsak',
        'Subuh',
        'Terbit',
        'Dzuhur',
        'Ashar',
        'Maghrib',
        'Isya',
      ]);
      for (var i = 1; i < list.length; i++) {
        expect(list[i].hourDecimal, greaterThan(list[i - 1].hourDecimal));
      }
      expect(list[0].status, PrayerStatus.sudahLewat);
      expect(list[3].status, PrayerStatus.belumTiba);
    });

    test('menghitung tanggal Hijriah dan sudut arah Kiblat untuk Jakarta', () {
      final hijri = PrayerCalculator.gregorianToHijri(DateTime(2026, 11, 30));
      expect(hijri.year, greaterThanOrEqualTo(1447));
      expect(hijri.month, inInclusiveRange(1, 12));

      final qibla = PrayerCalculator.calculateQiblaBearing(-6.1751, 106.8272);
      expect(qibla, inInclusiveRange(290.0, 297.0));
    });
  });

  group('JwsProtocol & Model', () {
    test('memformat perintah ZDT sesuai tata letak substring firmware', () {
      final cmd = JwsProtocol.setDateTime(DateTime(2026, 7, 5, 8, 9, 4));
      expect(cmd, 'ZDT050726080904');
      expect(cmd.length, 15);
    });

    test('mengonversi RGB888 ke RGB565 dan kembali tanpa tertukar kanal', () {
      const red = Color(0xFFFF0000);
      final c565 = MessageStyle.colorToRgb565(red);
      expect(c565, 0xF800);
      final back = MessageStyle.rgb565ToColor(c565);
      expect((back.r * 255).round(), greaterThanOrEqualTo(248));
      expect((back.g * 255).round(), 0);
      expect((back.b * 255).round(), 0);
    });

    test('melakukan serialisasi JwsAudioSettings ke dan dari JSON /api/audio', () {
      final initial = JwsAudioSettings.defaults().copyWith(
        alEn: true,
        alH: 4,
        alM: 30,
        alTrk: 5,
        volume: 25,
      );
      final parsed = JwsAudioSettings.fromJson(initial.toJson());
      expect(parsed.alEn, true);
      expect(parsed.alH, 4);
      expect(parsed.alM, 30);
      expect(parsed.alTrk, 5);
      expect(parsed.volume, 25);
      expect(parsed.prayers.length, 5);
    });

    test('mem-parsing JSON PortalManifest dari Portal Web', () {
      final m = PortalManifest.fromJson({
        'protocolVersion': '2026.11',
        'compatibility': {'compatible': true, 'reason': 'OK'},
        'latestFirmware': {
          'id': 'fw-1',
          'version': 'v1.4.0',
          'sha256': 'abc',
          'sizeBytes': 1024,
          'downloadUrl': 'https://jws.test/fw.bin',
          'changelog': 'Cloud OTA',
          'minAppVersion': '1.0.0',
        },
        'latestApp': {
          'id': 'apk-1',
          'versionName': '1.1.0',
          'versionCode': 2,
          'sha256': 'def',
          'sizeBytes': 2048,
          'downloadUrl': 'https://jws.test/app.apk',
          'changelog': 'Portal Sync',
          'minFirmwareVersion': 'v1.4.0',
        },
      });
      expect(m.compatible, true);
      expect(m.latestFirmware?.version, 'v1.4.0');
      expect(m.latestApp?.version, '1.1.0');

      expect(
        JwsController.isRemoteAppNewer(
          localVersion: '1.2.1',
          localCode: 4,
          remote: m.latestApp!,
        ),
        false,
      );
      expect(
        JwsController.isRemoteAppNewer(
          localVersion: '1.2.1',
          localCode: 4,
          remote: const PortalReleaseSummary(
            id: 'apk-2',
            version: '1.3.0',
            versionCode: 5,
            sha256: 'abc',
            sizeBytes: 1024,
            downloadUrl: 'http://127.0.0.1:4000/api/public/download/app/apk-2',
            changelog: 'OTA self-update',
            minCompatibleVersion: 'v1.6.1',
          ),
        ),
        true,
      );
    });

    test('memvalidasi pinout GPIO anti-brick dan menghasilkan jws_config.json lengkap', () {
      // Bawaan default adalah PCB Tipe B (PCB Hijau): Buzzer 23, Relay 12, RXD2 13, TXD2 14
      const defSettings = JwsSettings();
      expect(defSettings.pcbConfig, 2);
      expect(defSettings.pins.buzz, 23);
      expect(defSettings.pins.relay, 12);
      expect(defSettings.pins.rxd2, 13);
      expect(defSettings.pins.txd2, 14);

      for (int pcb = 1; pcb <= 4; pcb++) {
        expect(JwsPinoutConfig.preset(pcb).validate(strictConflict: false), isNull);
      }
      expect(JwsPinoutConfig.preset(1).e, 13);
      expect(JwsPinoutConfig.preset(1).buzz, 12);
      expect(JwsPinoutConfig.preset(1).buzzOn, 1);
      expect(JwsPinoutConfig.preset(1).buzzOff, 0);
      expect(JwsPinoutConfig.preset(1).sda, 32);
      expect(JwsPinoutConfig.preset(1).scl, 33);
      expect(JwsPinoutConfig.preset(1).rxd2, 35);
      expect(JwsPinoutConfig.preset(1).txd2, 23);
      expect(JwsPinoutConfig.preset(1).relay, -1);
      expect(const JwsPinoutConfig(r1: 6).validate(), contains('Flash SPI'));
      expect(const JwsPinoutConfig(r1: 34).validate(), contains('input-only'));
      expect(const JwsPinoutConfig(r1: 2, g1: 2).validate(strictConflict: true), contains('Bentrok'));

      const customPins = JwsPinoutConfig(switchPin: 35, relay: 23, buzz: 12);
      expect(customPins.validate(strictConflict: true), isNull);

      final settings = const JwsSettings(pcbConfig: 5, pins: customPins, displayMode: 2);
      final rawJson = settings.toConfigJson(
        audio: JwsAudioSettings.defaults(),
        staSsid: 'RouterMasjid',
        cloudUrl: 'https://jws.aljannah.my.id',
        autoOta: true,
      );
      expect(rawJson['pcb_config'], 5);
      expect(rawJson['display_mode'], 2);
      expect((rawJson['pins'] as Map)['switch_pin'], 35);
      expect(rawJson['sta_ssid'], 'RouterMasjid');

      final reparsed = JwsSettings.fromJson(rawJson);
      expect(reparsed.pcbConfig, 5);
      expect(reparsed.displayMode, 2);
      expect(reparsed.pins.switchPin, 35);
      expect(reparsed.pins.relay, 23);
      expect(JwsProtocol.setDisplayMode(3), 'YMD3');

      final ssidMasjid = JwsProtocol.buildDefaultApSsid(
        'MASJID AL-BAROKAH',
        deviceId: 'jws-a4cf12-89b0',
      );
      expect(ssidMasjid, 'MSJ AL-BAROKAH_JWS-A4CF12-89B0');
      expect(ssidMasjid.length, lessThanOrEqualTo(31));

      final ssidMushola = JwsProtocol.buildDefaultApSsid(
        'Mushola Nurul Iman',
        deviceId: 'JWS-123456-ABCD',
      );
      expect(ssidMushola, 'Msh Nurul Iman_JWS-123456-ABCD');
      expect(ssidMushola.length, lessThanOrEqualTo(31));

      expect(
        JwsProtocol.extractDeviceIdFromSsid(ssidMasjid),
        'JWS-A4CF12-89B0',
      );
      expect(JwsProtocol.isJwsApSsid(ssidMasjid), isTrue);
      expect(JwsProtocol.isJwsApSsid(JwsProtocol.defaultSsid), isTrue);
      expect(JwsProtocol.isJwsApSsid('WiFi_Kantor'), isFalse);

      final infoSsid = JwsDeviceInfo.fromJson({
        'ssid': ssidMasjid,
        'ap_custom': false,
        'default_ap_ssid': ssidMasjid,
      });
      expect(infoSsid.ssid, ssidMasjid);
      expect(infoSsid.apCustom, isFalse);
      expect(infoSsid.defaultApSsid, ssidMasjid);

      final pw1 = JwsProtocol.deriveDefaultApPassword('jws-a4cf12-89b0');
      final pw2 = JwsProtocol.deriveDefaultApPassword('JWS-A4CF12-89B0');
      final pwBeda = JwsProtocol.deriveDefaultApPassword('JWS-123456-ABCD');
      expect(pw1, matches(RegExp(r'^JWS@[0-9A-F]{8}$')));
      expect(pw1, pw2);
      expect(pw1, isNot(pwBeda));
      expect(pw1.length, greaterThanOrEqualTo(8));
    });
  });

  group('AuthController RBAC', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('mengisi akun awal Super@admin, menegakkan aturan daftar dan hapus akun', () async {
      final prefs = await SharedPreferences.getInstance();
      final auth = AuthController(prefs);
      await auth.init();

      expect(auth.isLoggedIn, false);
      expect(await auth.login('Super@admin', 'wrong'), isNotNull);
      expect(await auth.login('Super@admin', 'admin1234'), isNull);
      expect(auth.isAdmin, true);

      // Menolak pendaftaran peran admin dari publik dan kata sandi terlalu pendek
      expect(
        await auth.register(
          username: 'Rogue',
          email: 'rogue@mail.com',
          password: 'password123',
          role: UserRole.admin,
        ),
        isNotNull,
      );
      expect(
        await auth.register(
          username: 'Takmir',
          email: 'takmir@masjid.id',
          password: '123',
          role: UserRole.manager,
        ),
        isNotNull,
      );
      expect(
        await auth.register(
          username: 'Takmir',
          email: 'takmir@masjid.id',
          password: 'password123',
          role: UserRole.manager,
        ),
        isNull,
      );

      // Tidak boleh menghapus akun Super@admin atau akun sendiri
      final superId = auth.users.first.id;
      expect(await auth.deleteUser(superId), isNotNull);

      final takmirId = auth.users.firstWhere((u) => u.email == 'takmir@masjid.id').id;
      expect(await auth.deleteUser(takmirId), isNull);
    });

    test('mendukung login fallback Portal Web dan cache luring sesuai role RBAC', () async {
      final prefs = await SharedPreferences.getInstance();
      final auth = AuthController(prefs);
      await auth.init();

      var portalDipanggil = 0;
      // Salah sandi pada Super@admin tidak boleh memanggil fallback Portal Web
      expect(
        await auth.login(
          'Super@admin',
          'salah',
          portalLogin: (_, _) async {
            portalDipanggil++;
            return {};
          },
        ),
        'Password salah',
      );
      expect(portalDipanggil, 0);

      // Akun Portal Web SUPER_ADMIN dipetakan ke Admin dan tersimpan untuk mode luring
      final errAdmin = await auth.login(
        'admin@aljannah.id',
        'admin1234',
        portalLogin: (email, _) async {
          portalDipanggil++;
          return {
            'token': 'tok-admin',
            'user': {
              'id': 'adm-1',
              'name': 'Super Admin',
              'email': email,
              'role': 'SUPER_ADMIN',
            },
          };
        },
      );
      expect(errAdmin, isNull);
      expect(portalDipanggil, 1);
      expect(auth.isAdmin, true);
      expect(auth.canUploadFirmware, true);

      // Logout lalu login lagi secara luring (tanpa portalLogin) tetap berhasil
      await auth.logout();
      expect(await auth.login('admin@aljannah.id', 'admin1234'), isNull);
      expect(auth.isAdmin, true);

      // Akun Portal Web CUSTOMER dipetakan ke Manager (bukan Admin)
      await auth.logout();
      final errCust = await auth.login(
        'takmir@masjid.id',
        'rahasia12',
        portalLogin: (email, _) async => {
          'token': 'tok-cust',
          'user': {
            'id': 'cust-1',
            'name': 'Pengurus Masjid',
            'email': email,
            'role': 'CUSTOMER',
          },
        },
      );
      expect(errCust, isNull);
      expect(auth.canManageSystem, true);
      expect(auth.canUploadFirmware, false);
    });

    test('Super Admin dapat mematikan dan mengaktifkan user sehingga user nonaktif ditolak login', () async {
      final prefs = await SharedPreferences.getInstance();
      final auth = AuthController(prefs);
      await auth.init();

      await auth.register(
        username: 'Operator Masjid',
        email: 'op@masjid.id',
        password: 'password123',
        role: UserRole.operator,
      );
      final opId = auth.users.firstWhere((u) => u.email == 'op@masjid.id').id;

      // Bukan Super Admin (mis. Operator/Manager) ditolak mematikan akun
      expect(await auth.login('op@masjid.id', 'password123'), isNull);
      expect(auth.isSuperAdmin, false);
      expect(await auth.setUserDisabled(opId, disabled: true), isNotNull);

      // Login sebagai Super@admin -> bisa mematikan & mengaktifkan user lain, tetapi Super@admin dilindungi
      await auth.logout();
      expect(await auth.login(AuthController.superAdminEmail, 'admin1234'), isNull);
      expect(auth.isSuperAdmin, true);
      expect(await auth.setUserDisabled(auth.currentUser!.id, disabled: true), isNotNull);
      expect(await auth.setUserDisabled(opId, disabled: true), isNull);

      // User nonaktif gagal login
      await auth.logout();
      expect(await auth.login('op@masjid.id', 'password123'), isNotNull);

      // Diaktifkan kembali oleh Super Admin -> login normal lagi
      await auth.login(AuthController.superAdminEmail, 'admin1234');
      expect(await auth.setUserDisabled(opId, disabled: false), isNull);
      await auth.logout();
      expect(await auth.login('op@masjid.id', 'password123'), isNull);

      // Akun Portal yang sempat ter-cache ikut ditolak & ditandai nonaktif saat Portal mengembalikan 403
      await auth.logout();
      expect(
        await auth.login(
          'cust-portal@masjid.id',
          'rahasia12',
          portalLogin: (email, _) async => {
            'token': 'tok',
            'user': {'id': 'u-99', 'name': 'Cust Portal', 'email': email, 'role': 'CUSTOMER'},
          },
        ),
        isNull,
      );
      await auth.logout();
      final errPortalDisabled = await auth.login(
        'cust-portal@masjid.id',
        'rahasia12',
        portalLogin: (_, _) async {
          throw const HttpException('Akun dinonaktifkan oleh Super Admin. Tidak dapat login.');
        },
      );
      expect(errPortalDisabled, contains('nonaktif'));
      // Setelah ditandai nonaktif dari Portal, mode luring juga ikut memblokir
      expect(await auth.login('cust-portal@masjid.id', 'rahasia12'), isNotNull);
    });
  });

  testWidgets('AccountManagerPage menampilkan Matikan User hanya untuk Super Admin bebas overflow', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late AuthController auth;
    await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      auth = AuthController(prefs);
      await auth.init();
      await auth.login(
        'admin-cabang@masjid.id',
        'rahasia12',
        portalLogin: (email, _) async => {
          'token': 'tok-prog',
          'user': {'id': 'prog-1', 'name': 'Admin Biasa', 'email': email, 'role': 'PROGRAMMER'},
        },
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: AccountManagerPage(auth: auth)),
      ),
    );
    expect(find.text('Matikan User'), findsNothing);

    await tester.runAsync(() async {
      await auth.logout();
      await auth.login(AuthController.superAdminEmail, 'admin1234');
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: AccountManagerPage(auth: auth)),
      ),
    );
    expect(find.text('Matikan User'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mengunci menu sebelum aktivasi lalu membuka RBAC sesudah aktivasi', (tester) async {
    SharedPreferences.setMockInitialValues({});
    late AuthController auth;
    late JwsController jws;
    final stubClient = _StubClient(licensed: false);
    final stubBridge = _StubBridge();
    await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      auth = AuthController(prefs);
      jws = JwsController(prefs, platformBridge: stubBridge, jwsClient: stubClient);
      await auth.init();
      await jws.init();
    });

    await tester.pumpWidget(JwsAlBarokahApp(auth: auth, jws: jws));
    expect(find.text('JWS Al-JANNAH'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);

    // 1. Login tanpa terhubung ke perangkat: navbar bawah hanya tampilkan menu pra-koneksi aman
    await tester.runAsync(() => auth.login('Super@admin', 'admin1234'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Langkah 1: Sambungkan WiFi Perangkat JWS'), findsOneWidget);
    expect(find.text('Kontrol Cepat Panel'), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('WiFi')), findsOneWidget);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Firmware')), findsOneWidget);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Update')), findsOneWidget);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Beranda')), findsNothing);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Dashboard'), findsNothing);
    expect(find.text('Pengaturan Sistem'), findsNothing);
    expect(find.text('Kelola Akun'), findsNothing);

    Navigator.of(tester.element(find.byType(Drawer))).pop();
    await tester.pump(const Duration(milliseconds: 300));

    // 2. Terhubung ke perangkat UNLICENSED: otomatis diarahkan ke Atur Panel + Aktivasi Lisensi, menu setting tetap terkunci
    await tester.runAsync(() => jws.syncAll());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Langkah 1 (Wajib): Atur & Uji Ukuran Panel LED'), findsOneWidget);
    expect(find.textContaining('JWS-A4CF12-89B0'), findsWidgets);

    // 3. Aktivasi lisensi berhasil -> Dashboard + 5 menu inti di navbar bawah + menu lanjutan di sidebar
    final dummySigShell = List.filled(86, 'A').join();
    await tester.runAsync(
      () => jws.activateDeviceLicense('JWS2.P.64x32.2x1.1.$dummySigShell'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Kontrol Cepat Panel'), findsOneWidget);

    for (final label in ['Beranda', 'Jadwal', 'Pesan', 'Audio', 'WiFi']) {
      expect(
        find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
        findsOneWidget,
      );
    }

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final drawerScrollable = find.descendant(
      of: find.byType(Drawer),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(find.text('Kelola Akun'), 150, scrollable: drawerScrollable);
    expect(find.descendant(of: find.byType(Drawer), matching: find.text('Update Firmware JWS')), findsOneWidget);
    expect(find.descendant(of: find.byType(Drawer), matching: find.text('Kelola Akun')), findsOneWidget);
    expect(find.descendant(of: find.byType(Drawer), matching: find.text('Pengaturan Sistem')), findsOneWidget);
    expect(find.descendant(of: find.byType(Drawer), matching: find.text('Dashboard')), findsNothing);

    // Tutup laci navigasi lalu keluar melalui menu Keluar -> riwayat login tetap tersimpan
    await tester.scrollUntilVisible(find.text('Keluar'), 150, scrollable: drawerScrollable);
    await tester.runAsync(() => auth.logout());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(auth.loginHistory.any((h) => h.email == 'Super@admin'), isTrue);

    await tester.runAsync(() async {
      await auth.register(
        username: 'Petugas',
        email: 'ops@masjid.id',
        password: 'password123',
        role: UserRole.operator,
      );
      await auth.login('ops@masjid.id', 'password123');
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Update Firmware JWS'), findsNothing);
    expect(find.text('Kelola Akun'), findsNothing);
    expect(find.text('Pengaturan Sistem'), findsNothing);
  }, timeout: const Timeout(Duration(seconds: 15)));

  testWidgets('merender editor Pinout GPIO kustom dan kartu Setup Config bebas overflow pada 360px', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var pins = const JwsPinoutConfig();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  PinoutEditorSection(
                    pins: pins,
                    onChanged: (next) => setState(() => pins = next),
                  ),
                  const SizedBox(height: 12),
                  SetupFileConfigCard(
                    canSync: true,
                    isBusy: false,
                    onApplyInitialSetup: () {},
                    onExportConfig: () {},
                    onImportConfig: () {},
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Isi Cepat dari PCB:'), findsOneWidget);
    expect(find.text('Terapkan Semua Setup Awal (1 Langkah)'), findsOneWidget);
    expect(find.text('Ekspor Config (.json)'), findsOneWidget);
    expect(find.text('Unggah Config (.json)'), findsOneWidget);
  });

  testWidgets('merender Update Aplikasi OTA dan menonaktifkan tombol unduh saat sudah terbaru', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final stubClient = _StubClient();
    final stubBridge = _StubBridge();
    late JwsController jws;
    String? updateCacheDir;
    await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      jws = JwsController(prefs, platformBridge: stubBridge, jwsClient: stubClient);
      await jws.init();
      await jws.setPortalUrl('https://portal-lain.test');
      await jws.setPortalUrl('http://192.168.100.103:4000/');
      updateCacheDir = await jws.platform.getUpdateCacheDir();
    });
    expect(updateCacheDir, isNull);
    expect(jws.portalUrlHistory.first, 'http://192.168.100.103:4000');
    expect(jws.portalUrlHistory, contains('https://portal-lain.test'));

    expect(
      jws.resolvePortalAppDownloadUrl(
        const PortalReleaseSummary(
          id: 'apk-9',
          version: '1.3.0',
          versionCode: 5,
          sha256: 'abc',
          sizeBytes: 2048,
          downloadUrl: 'http://127.0.0.1:4000/api/public/download/app/apk-9',
          changelog: 'OTA',
          minCompatibleVersion: 'v1.6.1',
          createdAt: '2026-12-02T00:15:00.000Z',
        ),
      ),
      'http://192.168.100.103:4000/api/public/download/app/apk-9',
    );
    final parsedManifest = PortalManifest.fromJson({
      'protocolVersion': '2026.11',
      'latestApp': {
        'id': 'apk-9',
        'versionName': '1.3.0',
        'versionCode': 5,
        'sha256': 'abc',
        'sizeBytes': 2048,
        'downloadUrl': '/api/public/download/app/apk-9',
        'changelog': 'OTA',
        'minFirmwareVersion': 'v1.6.1',
        'createdAt': '2026-12-02T00:15:00.000Z',
      },
    });
    expect(parsedManifest.latestApp?.waktuRilisLokal, matches(RegExp(r'^\d{2}/\d{2}/\d{4} \d{2}:\d{2}$')));

    final pcbManifest = PortalManifest.fromJson({
      'protocolVersion': '2026.11',
      'latestFirmware': {
        'id': 'fw-b',
        'version': 'v1.7.28',
        'versionCode': 198,
        'pcbType': '2',
        'sha256': '111',
        'sizeBytes': 1024,
        'downloadUrl': '/api/public/download/firmware/fw-b',
      },
      'latestFirmwareByPcb': {
        '2': {
          'id': 'fw-b',
          'version': 'v1.7.28',
          'versionCode': 198,
          'pcbType': '2',
          'sha256': '111',
          'sizeBytes': 1024,
          'downloadUrl': '/api/public/download/firmware/fw-b',
        },
        '1': null,
      },
    });
    expect(pcbManifest.firmwareUntukPcb(2)?.id, 'fw-b');
    expect(pcbManifest.firmwareUntukPcb(1), isNull);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: AppUpdatePage(jws: jws)),
      ),
    );
    await tester.pump();
    expect(find.text('Update Aplikasi Android (OTA)'), findsOneWidget);
    expect(find.text('Cek Versi Terbaru di Server'), findsOneWidget);
    expect(find.text('Server Lokal LAN'), findsOneWidget);
    await tester.tap(find.text('portal-lain.test'));
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, 'https://portal-lain.test');
    await tester.tap(find.text('Server Lokal LAN'));
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, 'http://192.168.100.103:4000');

    // Cek saat server punya versi sama (1.3.0 build 5) -> tombol unduh nonaktif
    await tester.tap(find.text('Cek Versi Terbaru di Server'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Aplikasi Sudah Versi Terbaru'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    final sameVerBtn = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Aplikasi Sudah Versi Terbaru'),
        matching: find.bySubtype<FilledButton>(),
      ),
    );
    expect(sameVerBtn.onPressed, isNull);

    // Server merilis versi baru (1.4.0 build 6) -> tombol unduh aktif menyala
    stubClient.manifest = const PortalManifest(
      protocolVersion: '2026.11',
      compatible: true,
      compatibilityReason: 'OK',
      latestApp: PortalReleaseSummary(
        id: 'apk-6',
        version: '1.4.0',
        versionCode: 6,
        sha256: 'def',
        sizeBytes: 4096,
        downloadUrl: '/api/public/download/app/apk-6',
        changelog: 'Rilis baru',
        minCompatibleVersion: 'v1.6.1',
        createdAt: '2026-12-02T12:00:00.000Z',
      ),
    );
    await tester.scrollUntilVisible(
      find.text('Cek Versi Terbaru di Server'),
      -120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Cek Versi Terbaru di Server'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Unduh & Pasang Update v1.4.0'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    final newerVerBtn = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Unduh & Pasang Update v1.4.0'),
        matching: find.bySubtype<FilledButton>(),
      ),
    );
    expect(newerVerBtn.onPressed, isNotNull);
  });

  test('verifyFirmwareCapsule menerima paket JWSPKG02 bertanda tangan ECDSA P-256 sah dan menolak paket palsu', () {
    const testPubHex =
        '04052672E77BFBECE426A6253B758D98B875F61D038E9D3923DE9058FD3B52AD12'
        '04FF5F6E03165C128BA1D7AC80D7A0DBB4AFF76DD1EC224A9218DDBE643CBC58';
    const sigBase64 =
        'LkfREogNPkcWNZnZQlZpfbCh0tHDq52u/5tTAbpzw66/CmmxGB9dao7RdnX6H90J4jHBLjLBnntV/5gUAoiCDg==';

    final header = Uint8List(64);
    header.setRange(0, 8, ascii.encode('JWSPKG02'));
    final bd = ByteData.sublistView(header);
    bd.setUint32(8, 162, Endian.little);
    header[12] = 2; // PCB B
    bd.setUint32(16, 48, Endian.little);
    header.setRange(20, 36, List<int>.generate(16, (i) => i + 1));
    header.setRange(36, 42, ascii.encode('v1.6.2'));

    final payload = Uint8List.fromList(List<int>.generate(48, (i) => (i * 13) & 0xff));
    final plainSha = Uint8List.fromList(sha256.convert(payload).bytes);
    final ecdsaSig = base64Decode(sigBase64);
    expect(ecdsaSig.length, 64);

    final capsule = Uint8List(64 + 48 + 96)
      ..setRange(0, 64, header)
      ..setRange(64, 112, payload)
      ..setRange(112, 144, plainSha)
      ..setRange(144, 208, ecdsaSig);

    final info = JwsProtocol.verifyFirmwareCapsule(capsule, publicKeyHex: testPubHex);
    expect(info.versionCode, 162);
    expect(info.pcbMask, 2);
    expect(info.payloadSize, 48);
    expect(info.version, 'v1.6.2');
    expect(info.compatibleWithPcb(2), isTrue);
    expect(info.compatibleWithPcb(1), isFalse);

    // Modifikasi 1 byte pada payload harus ditolak ECDSA
    final tampered = Uint8List.fromList(capsule);
    tampered[70] ^= 0xff;
    expect(
      () => JwsProtocol.verifyFirmwareCapsule(tampered, publicKeyHex: testPubHex),
      throwsFormatException,
    );

    // Kapsul sah tetapi diverifikasi terhadap Public Key resmi produksi (berbeda) harus ditolak
    expect(() => JwsProtocol.verifyFirmwareCapsule(capsule), throwsFormatException);

    // Format lama JWSPKG01 maupun biner .bin mentah harus ditolak
    final legacyHeader = Uint8List.fromList(capsule);
    legacyHeader.setRange(0, 8, ascii.encode('JWSPKG01'));
    expect(
      () => JwsProtocol.verifyFirmwareCapsule(legacyHeader, publicKeyHex: testPubHex),
      throwsFormatException,
    );
    final plainBin = Uint8List.fromList([0xe9, 0x04, ...List<int>.filled(200, 0xaa)]);
    expect(() => JwsProtocol.verifyFirmwareCapsule(plainBin), throwsFormatException);

    // Normalisasi & parsing kode aktivasi JWS2 terikat panel harus menjaga Base64url & menolak format lama/palsu
    final dummySig = base64UrlEncode(List<int>.filled(64, 1)).replaceAll('=', '');
    expect(dummySig.length, 86);
    final normalizedJws2 = JwsProtocol.normalizeLicenseCode('  jws2.p.64x32.2x1.3.$dummySig \n');
    expect(normalizedJws2, 'JWS2.P.64x32.2x1.3.$dummySig');
    final parsedMeta = JwsProtocol.parseLicenseCodeMeta(normalizedJws2);
    expect(parsedMeta, isNotNull);
    expect(parsedMeta!.tierTag, 'P');
    expect(parsedMeta.width, 64);
    expect(parsedMeta.height, 32);
    expect(parsedMeta.cols, 2);
    expect(parsedMeta.rows, 1);
    expect(parsedMeta.epoch, 3);
    expect(
      JwsProtocol.buildLicenseRequestString(
        deviceId: 'JWS-A4CF12-89B0',
        panelWidth: 32,
        panelHeight: 16,
        panelCols: 3,
        panelRows: 2,
        licenseEpoch: 2,
      ),
      'JWS-A4CF12-89B0|32x16|3x2|E2',
    );
    expect(JwsProtocol.normalizeLicenseCode('jws1.p.$dummySig'), '');
    expect(JwsProtocol.normalizeLicenseCode('9F3A-8C12-7E4B-D091'), '');
  });

  testWidgets('FirmwarePage memakai alur 3 langkah tanpa pemilih .bin bebas dan mengunci Langkah 3 pra-koneksi', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthController(prefs);
    await tester.runAsync(() async {
      await auth.init();
      await auth.register(
        username: 'Pengurus Masjid',
        email: 'takmir@masjid.id',
        password: 'password123',
        role: UserRole.manager,
      );
      await auth.login('takmir@masjid.id', 'password123');
    });
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: _StubClient(),
    );
    await tester.runAsync(() => jws.init());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: FirmwarePage(jws: jws, auth: auth),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Pilih File .bin'), findsNothing);
    expect(find.text('Update Firmware Manual (.bin Lokal)'), findsNothing);
    expect(
      find.descendant(of: find.byType(MenuIkonGrid), matching: find.text('1. Unduh Firmware')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(MenuIkonGrid), matching: find.text('3. Pasang ke ESP32')),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(of: find.byType(MenuIkonGrid), matching: find.text('1. Unduh Firmware')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Langkah 1 — Unduh Firmware dari Portal (Online Internet)'), findsOneWidget);
    expect(find.text('Pilih File .bin'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(of: find.byType(MenuIkonGrid), matching: find.text('3. Pasang ke ESP32')),
    );
    await tester.pumpAndSettle();
    final flashBtn = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Mulai Update Firmware JWS'),
        matching: find.bySubtype<FilledButton>(),
      ),
    );
    expect(flashBtn.onPressed, isNull);
  });

  testWidgets('Riwayat login tersimpan di LoginPage dan NavigationBar mengganti halaman aktif', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthController(prefs);
    await tester.runAsync(() => auth.init());
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: _StubClient(licensed: true),
    );
    await tester.runAsync(() => jws.init());

    await tester.pumpWidget(JwsAlBarokahApp(auth: auth, jws: jws));
    await tester.runAsync(() => auth.login('Super@admin', 'admin1234'));
    await tester.runAsync(() => jws.syncAll());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Navigasi antar menu inti via Bottom NavigationBar
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Jadwal')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Jadwal Shalat'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Pesan')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Pesan Berjalan'), findsOneWidget);

    // Keluar lalu pastikan LoginPage menampilkan chip riwayat login tersimpan
    await tester.runAsync(() => auth.logout());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Riwayat Login Tersimpan:'), findsOneWidget);
    expect(find.text('Super Admin (Super@admin)'), findsOneWidget);
  });

  testWidgets('WifiPage hapus sandi lama yang gagal lalu buka dialog input sandi baru', (tester) async {
    SharedPreferences.setMockInitialValues({
      'jws_saved_wifi_pw_v1': jsonEncode({'AL_BAROKAH': '123456789'}),
    });
    final prefs = await SharedPreferences.getInstance();
    final bridge = _WifiScanTestBridge();
    final jws = JwsController(
      prefs,
      platformBridge: bridge,
      jwsClient: _StubClient(licensed: true),
    );
    await tester.runAsync(() => jws.init());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: WifiPage(jws: jws)),
      ),
    );

    await tester.tap(find.text('Pindai WiFi'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('AL_BAROKAH'));
    await tester.pumpAndSettle();
    expect(find.text('AL_BAROKAH'), findsOneWidget);

    await tester.tap(find.text('AL_BAROKAH'));
    await tester.pumpAndSettle();

    expect(jws.savedWifiPasswords.containsKey('AL_BAROKAH'), isFalse);
    expect(find.text('Sambungkan ke AL_BAROKAH'), findsOneWidget);
    expect(find.byIcon(Icons.visibility_rounded), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'JWS@0B1E6279');
    await tester.tap(find.text('Sambungkan'));
    await tester.pumpAndSettle();

    expect(bridge.lastAttemptedPassword, 'JWS@0B1E6279');
    expect(jws.savedWifiPasswords['AL_BAROKAH'], 'JWS@0B1E6279');
  });

  testWidgets('DisplayModeSelectorCard merender seluruh mode 0..9 bebas overflow di layar sempit', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: _StubClient(licensed: true),
    );
    await tester.runAsync(() => jws.init());
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    expect(JwsProtocol.setDisplayMode(7), 'YMD7');
    expect(JwsProtocol.setDisplayMode(8), 'YMD8');
    expect(JwsProtocol.setDisplayMode(9), 'YMD9');
    expect(JwsProtocol.setDisplayMode(10), 'YMD10');
    expect(JwsProtocol.setDisplayMode(11), 'YMD11');
    final kasSettings = JwsSettings.fromJson({
      'display_mode': 9,
      'teks_kas': 'Saldo : Rp 5.000.000 | Masuk : Rp 500.000',
    });
    expect(kasSettings.displayMode, 9);
    expect(kasSettings.messages['teks_kas'], 'Saldo : Rp 5.000.000 | Masuk : Rp 500.000');
    expect(kasSettings.toConfigJson()['teks_kas'], 'Saldo : Rp 5.000.000 | Masuk : Rp 500.000');
    const stylePelangi = MessageStyle(font: 7, flags: 7, size: 3, effect: 3);
    expect(stylePelangi.isBold, isTrue);
    expect(stylePelangi.isRainbow, isTrue);
    expect(stylePelangi.hasBorder, isTrue);
    expect(MessageStyle.fromSettingsJson({'pesan_fnt': 7, 'pesan_eff': 3}, 'pesan').font, 7);
    // Pastikan Mode Otomatis terpisah sebagai Checkbox (bukan ChoiceChip dalam urutan manual)
    for (final modeId in [0, 1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 5]) {
      await tester.runAsync(() async {
        try {
          await jws.setDisplayMode(modeId);
        } catch (_) {}
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: DisplayModeSelectorCard(jws: jws),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('5. Otomatis'), findsNothing);
      final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).toList();
      expect(chips.length, 11);
      if (modeId == 5) {
        // Saat Mode Otomatis dicentang, seluruh ChoiceChip mode manual wajib mati (disabled)
        expect(chips.every((c) => c.onSelected == null), isTrue);
        expect(find.text('AUTO CYCLE: Slide Mode 0 (1/11)'), findsOneWidget);
        expect(find.text('الله'), findsOneWidget);
        await tester.tap(find.text('Ketuk pratinjau >>'));
        await tester.pump();
        expect(find.text('AUTO CYCLE: Slide Mode 1 (2/11)'), findsOneWidget);
        expect(find.text('الله'), findsOneWidget);
        await tester.tap(find.text('Ketuk pratinjau >>'));
        await tester.pump();
        expect(find.text('AUTO CYCLE: Slide Mode 2 (3/11)'), findsOneWidget);
        expect(find.text('الله'), findsNothing);
        expect(find.text('محمد'), findsNothing);

        // Hapus centang Mode Otomatis -> kembali ke mode manual terakhir (Mode 11) dan chip aktif lagi
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pumpAndSettle();
        expect(jws.settings.displayMode, 11);
        expect(find.text('ASHAR 15:05'), findsOneWidget);
        final chipsAfter = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).toList();
        expect(chipsAfter.every((c) => c.onSelected != null), isTrue);
      } else {
        expect(chips.every((c) => c.onSelected != null), isTrue);
        final expectSisi = modeId == 0 || modeId == 1 || modeId == 3;
        expect(find.text('الله'), expectSisi ? findsOneWidget : findsNothing);
        expect(find.text('محمد'), expectSisi ? findsOneWidget : findsNothing);
        if (modeId == 10) {
          expect(find.text('MGRIB 18:08'), findsOneWidget);
        } else if (modeId == 11) {
          expect(find.text('ASHAR 15:05'), findsOneWidget);
        }
      }
    }
    expect(find.text('Mode Tampilan Panel LED'), findsOneWidget);

    // Uji toggle pratinjau Strip 16px pada Mode 9 -> pratinjau jam penuh H=16 (MGRIB 18:08)
    await tester.runAsync(() async {
      try {
        await jws.setDisplayMode(9);
      } catch (_) {}
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: DisplayModeSelectorCard(jws: jws),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byType(ActionChip));
    await tester.pump();
    expect(find.text('Pratinjau: Strip 16px (H≤20)'), findsOneWidget);
    expect(find.text('MGRIB 18:08'), findsOneWidget);
    expect(find.text('الله'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Jadwal Jumat 5 pasaran terstruktur, kalender pasaran akurat & bebas overflow', (tester) async {
    // Kalibrasi tanggal historis 17 Agustus 1945 = Jum'at Legi, 4 Des 2026 = Jum'at Kliwon
    expect(PrayerCalculator.gregorianToHijri(DateTime(1945, 8, 17)).pasaran, 'Legi');
    final upcomingDec = PrayerCalculator.nextJumatInfo(DateTime(2026, 12, 3));
    expect(upcomingDec.daysUntil, 1);
    expect(upcomingDec.pasaranName, 'Kliwon');
    expect(upcomingDec.timingLabel, "Besok Jum'at");
    expect(upcomingDec.jsonKey, 'jumat_kliwon');

    const raw = 'Khatib : Ust. Ahmad | Imam : Ust. Hasan | Muadzin : Sdr. Ali | Bilal : Sdr. Budi';
    final parsed = JumatPasaranDuty.fromRaw(raw);
    expect(parsed.khatib, 'Ust. Ahmad');
    expect(parsed.imam, 'Ust. Hasan');
    expect(parsed.muadzin, 'Sdr. Ali');
    expect(parsed.bilal, 'Sdr. Budi');
    expect(parsed.toRaw(), raw);

    final settings = JwsSettings.fromJson({
      'display_mode': 3,
      'jumat_kliwon': raw,
      'teks_jumat': 'Khatib : Cadangan',
    });
    expect(settings.resolveJumatSchedule(4), raw);
    expect(settings.resolveJumatSchedule(0), 'Khatib : Cadangan');
    expect(settings.toConfigJson()['jumat_kliwon'], raw);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: _StubClient(licensed: true),
    );
    await tester.runAsync(() => jws.init());

    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                UpcomingJumatBanner(jws: jws, now: DateTime(2026, 12, 3), onEditSchedule: () {}),
                const SizedBox(height: 12),
                JumatPasaranEditorCard(jws: jws),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Jadwal Petugas Jum'), findsWidgets);

    // Uji navigasi 1-tap Dashboard -> PesanPage langsung pada slot Teks Jumat
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (_) => FutureBuilder(
            future: Future.value(true),
            builder: (ctx, _) => Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: UpcomingJumatBanner(
                      jws: jws,
                      now: DateTime(2026, 12, 3),
                      onEditSchedule: () {
                        Navigator.of(ctx).push(
                          MaterialPageRoute<void>(
                            builder: (_) => Scaffold(
                              body: PesanPage(jws: jws, initialSlotKey: 'teks_jumat'),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atur Jadwal 5 Pasaran'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Jadwal Petugas Jum\'at (5 Pasaran)'), findsOneWidget);
  });

  testWidgets('Jadwal Mode Malam otomatis (Mode 4) tersinkron & bebas overflow di HP/Tablet', (tester) async {
    expect(
      JwsProtocol.setNightSchedule(
        enabled: true,
        startHour: 22,
        startMinute: 15,
        endHour: 4,
        endMinute: 5,
      ),
      'YNM|1|22|15|4|5',
    );
    final nightSettings = JwsSettings.fromJson({
      'display_mode': 4,
      'night_en': 1,
      'night_sh': 21,
      'night_sm': 30,
      'night_eh': 3,
      'night_em': 45,
    });
    expect(nightSettings.nightModeEnabled, isTrue);
    expect(nightSettings.nightStartHour, 21);
    expect(nightSettings.nightStartMinute, 30);
    expect(nightSettings.nightEndHour, 3);
    expect(nightSettings.nightEndMinute, 45);
    expect(nightSettings.toConfigJson()['night_en'], 1);
    expect(JwsDeviceInfo.fromJson({'night_active': true}).nightModeActive, isTrue);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: _StubClient(licensed: true),
    );
    await tester.runAsync(() => jws.init());
    await tester.runAsync(() => jws.setDisplayMode(4));
    await tester.runAsync(
      () => jws.saveNightSchedule(
        enabled: true,
        startHour: 22,
        startMinute: 0,
        endHour: 4,
        endMinute: 0,
      ),
    );

    for (final size in const [Size(360, 780), Size(1024, 768)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: DisplayModeSelectorCard(jws: jws),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Jadwal Mode Malam Otomatis'), findsOneWidget);
      expect(find.text('Mulai: 22:00'), findsOneWidget);
      expect(find.text('Selesai: 04:00'), findsOneWidget);
      expect(find.text('SUBUH 04:28'), findsOneWidget);
      expect(find.text('-04:43:15'), findsOneWidget);
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });

  testWidgets('Durasi jeda perpindahan Mode Otomatis (detik/menit/jam) tersimpan & bebas overflow', (tester) async {
    expect(JwsProtocol.setAutoModeCycleSeconds(120), 'YAD|120');
    expect(JwsProtocol.setAutoModeCycleSeconds(1), 'YAD|3');
    expect(JwsProtocol.setAutoModeCycleSeconds(99999), 'YAD|86400');

    final parsed = JwsSettings.fromJson({'display_mode': 5, 'auto_mode_sec': 300});
    expect(parsed.autoModeCycleSeconds, 300);
    expect(parsed.toConfigJson()['auto_mode_sec'], 300);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: _StubClient(licensed: true),
    );
    await tester.runAsync(() => jws.init());
    await tester.runAsync(() => jws.setDisplayMode(5));

    for (final size in const [Size(360, 780), Size(1024, 768)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: DisplayModeSelectorCard(jws: jws),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Jeda Perpindahan Antar Mode'), findsOneWidget);
      expect(tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).every((c) => c.onSelected == null), isTrue);
    }

    await tester.tap(find.text('5 mnt'));
    await tester.pump();
    expect(jws.settings.autoModeCycleSeconds, 300);

    await tester.enterText(find.byKey(const ValueKey('auto_cycle_value_field')), '2');
    await tester.tap(find.byKey(const ValueKey('auto_cycle_unit_menit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jam').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('auto_cycle_save_btn')));
    await tester.pump();
    expect(jws.settings.autoModeCycleSeconds, 7200);
    expect(find.textContaining('2 jam'), findsWidgets);

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });

  testWidgets('Qori Jumat 2 mode, Imsak, murotal pra-adzan & GPS multifungsi bebas overflow', (tester) async {
    expect(
      JwsProtocol.setJumatQoriSchedule(
        mode: 2,
        trackStart: 1,
        trackEnd: 5,
        leadMinutes: 60,
        fixedHour: 11,
        fixedMinute: 50,
        stopHour: 11,
        stopMinute: 50,
        fixedAdhan: true,
        loopPlayback: true,
      ),
      'YJQ|2|1|5|60|11|50|11|50|1|1|0',
    );

    final parsedAudio = JwsAudioSettings.fromJson({
      'q0_en': 1,
      'q0_trk': 6,
      'q0_lead': 15,
      't0_en': 1,
      't0_trk': 2,
      't0_lead': 5,
      'imsak_off': 12,
      'imsak_en': 1,
      'imsak_trk': 5,
      'imsak_lead': 20,
      'jf_mode': 2,
      'jf_trk': 1,
      'jf_trk_end': 4,
      'jf_lead': 60,
      'jf_fix_h': 11,
      'jf_fix_m': 50,
      'jf_stop_h': 11,
      'jf_stop_m': 50,
      'jf_fix_adhan': 1,
      'jf_loop': 1,
      'relay_warmup_ds': 15,
      'dnd_night': 1,
    });
    expect(parsedAudio.prayers[0].qLeadMin, 15);
    expect(parsedAudio.prayers[0].tLeadMin, 5);
    expect(parsedAudio.imsakOffsetMin, 12);
    expect(parsedAudio.jfMode, 2);
    expect(parsedAudio.jfFixHour, 11);
    expect(parsedAudio.jfFixMinute, 50);
    expect(parsedAudio.jfStopHour, 11);
    expect(parsedAudio.jfStopMinute, 50);
    expect(parsedAudio.toJson()['jf_mode'], 2);

    // Uji deteksi zona waktu GPS Indonesia & jadwal Jumat paten 11:50
    expect(PrayerCalculator.detectIndonesiaTimezone(106.827, -6.175).offset, 7.0);
    expect(PrayerCalculator.detectIndonesiaTimezone(119.41, -5.14).offset, 8.0);
    expect(PrayerCalculator.detectIndonesiaTimezone(140.72, -2.53).offset, 9.0);
    expect(PrayerCalculator.distanceKm(-6.2, 106.8, -6.9, 107.6), greaterThan(90.0));

    final jumatPat = PrayerCalculator.calculate(
      date: DateTime(2026, 12, 4), // Jum'at
      latitude: -6.1751,
      longitude: 106.8272,
      imsakOffsetMinutes: 15,
      useFixedJumat: true,
      fixedJumatHour: 11,
      fixedJumatMinute: 50,
    );
    final dzuhurEntry = jumatPat.firstWhere((e) => e.name == "Jum'at");
    expect(dzuhurEntry.formattedTime, '11:50');

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: _StubClient(licensed: true),
    );
    await tester.runAsync(() => jws.init());

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in const [Size(360, 780), Size(1024, 768)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          home: Scaffold(body: AudioPage(jws: jws)),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text("Qori / Qiro Jum'at"), findsOneWidget);
      expect(find.text('Audio 5 Waktu'), findsOneWidget);

      await tester.tap(find.text("Qori / Qiro Jum'at"));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text("Qori / Qiro Jum'at Otomatis (2 Mode)"), findsOneWidget);

      await tester.tap(find.text('Mode 2: Paten'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Paten 11:50 (12 Kurang 10)'), findsOneWidget);

      await tester.tap(find.text('Paten 12:00 (12.00 Pas)'));
      await tester.pump();
      expect(find.textContaining('11:00 dan mati otomatis pukul 12:00'), findsOneWidget);

      await tester.tap(find.text('Paten 11:50 (12 Kurang 10)'));
      await tester.pump();
      expect(find.textContaining('10:50 dan mati otomatis pukul 11:50'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Audio 5 Waktu'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Jadwal Audio Subuh'), findsOneWidget);
      await tester.tap(find.text('Dzuhur'));
      await tester.pump();
      expect(find.text('Jadwal Audio Dzuhur'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          home: Scaffold(body: WaktuPage(jws: jws)),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('GPS & Arah Kiblat'));
      await tester.pump();
      expect(find.text('GPS & Arah Kiblat'), findsOneWidget);
      await tester.tap(find.text('GPS & Arah Kiblat'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('GPS Multifungsi & Arah Kiblat'), findsOneWidget);
      expect(find.text('Sinkron GPS Penuh'), findsOneWidget);
    }
  });

  testWidgets('Hub ikon Beranda, Sistem & Pesan menavigasi ke sub-halaman bebas overflow & patuhi RBAC', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthController(prefs);
    await tester.runAsync(() => auth.init());
    await tester.runAsync(() => auth.login('Super@admin', 'admin1234'));
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: _StubClient(licensed: true),
    );
    await tester.runAsync(() => jws.init());

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in const [Size(360, 780), Size(1024, 768)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      // Uji Hub Beranda -> Mode Tampilan & Mode Malam
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          home: Scaffold(
            body: DashboardPage(jws: jws, onNavigate: (_) {}),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Mode Tampilan & Mode Malam'));
      await tester.pump();
      await tester.tap(find.text('Mode Tampilan & Mode Malam'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Mode Tampilan Panel LED'), findsOneWidget);

      // Uji Hub Sistem (Admin) -> Hardware & Panel (Teknisi)
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          home: Scaffold(body: SistemPage(jws: jws, auth: auth)),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Identitas & Cloud'), findsOneWidget);
      await tester.ensureVisible(find.text('Hardware & Panel'));
      await tester.pump();
      await tester.tap(find.text('Hardware & Panel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Konfigurasi Hardware & Panel LED'), findsOneWidget);

      // Uji Hub Pesan -> Warna, Huruf & Animasi
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          home: Scaffold(body: PesanPage(jws: jws)),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Warna, Huruf & Animasi'));
      await tester.pump();
      await tester.tap(find.text('Warna, Huruf & Animasi'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Tampilan & Animasi'), findsOneWidget);
    }

    // Uji RBAC: Operator tidak boleh mengakses Hub Sistem
    await tester.runAsync(() async {
      await auth.register(
        username: 'Operator Uji',
        email: 'operator@masjid.id',
        password: 'password123',
        role: UserRole.operator,
      );
      await auth.login('operator@masjid.id', 'password123');
    });
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light(),
        home: Scaffold(body: SistemPage(jws: jws, auth: auth)),
      ),
    );
    await tester.pump();
    expect(find.text('Identitas & Cloud'), findsNothing);
    expect(find.textContaining('hanya dapat diubah oleh Admin atau Manager'), findsOneWidget);
  });

  group('TemaWarnaPanel & SubHalamanTemaWarna', () {
    test('serialisasi JSON, batch ikon bitmap & protokol TCP YTW selaras kontrak', () {
      const awal = TemaWarnaPanel();
      expect(awal.hasCustomColor, isFalse);

      final hanyaIkonAuto = awal.applyBatch(
        bitmapOnly: true,
        mode: 2,
        delayMs: 500,
      );
      expect(hanyaIkonAuto.element('jam').mode, 0);
      expect(hanyaIkonAuto.element('b_kiri').mode, 2);
      expect(hanyaIkonAuto.element('b_knan').mode, 2);
      expect(hanyaIkonAuto.element('b_frm').mode, 2);
      expect(hanyaIkonAuto.element('b_ikn').mode, 2);
      expect(hanyaIkonAuto.element('b_ikn').delayMs, 500);

      final settings = const JwsSettings().copyWith(
        temaWarna: hanyaIkonAuto.copyWithElement(
          'jam',
          const ElemenWarnaConfig(mode: 1, color565: 0x07FF, delayMs: 40),
        ),
      );
      final jsonCfg = settings.toConfigJson();
      final decoded = JwsSettings.fromJson(jsonCfg);
      expect(decoded.temaWarna.element('jam').mode, 1);
      expect(decoded.temaWarna.element('jam').color565, 0x07FF);
      expect(decoded.temaWarna.element('b_ikn').mode, 2);
      expect(decoded.temaWarna.element('b_ikn').delayMs, 500);

      expect(
        JwsProtocol.setTemaWarnaElement(
          target: 'ICN',
          mode: 2,
          color565: 0x07E0,
          delayMs: 500,
        ),
        'YTW|ICN|2|2016|500',
      );
      expect(JwsProtocol.resetTemaWarna, 'YTW|RST');
    });

    testWidgets('navigasi hub, atur Auto RGB ikon bitmap & statik bebas overflow', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final client = _TemaSaveClient();
      final jws = JwsController(
        prefs,
        platformBridge: _StubBridge(),
        jwsClient: client,
      );
      await tester.runAsync(() => jws.init());

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final size in const [Size(360, 780), Size(1024, 768)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        // Navigasi dari Beranda -> Tema Warna & Ikon Bitmap
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: Scaffold(body: DashboardPage(jws: jws, onNavigate: (_) {})),
          ),
        );
        await tester.pump();
        await tester.ensureVisible(find.text('Warna Jam, Teks & Ikon Bitmap'));
        await tester.pump();
        await tester.tap(find.text('Warna Jam, Teks & Ikon Bitmap'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.text('Pratinjau Panel LED & Ikon Bitmap'), findsOneWidget);

        // Navigasi dari Hub Pesan -> Warna Jam & Ikon Bitmap
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: Scaffold(body: PesanPage(jws: jws)),
          ),
        );
        await tester.pump();
        await tester.ensureVisible(find.text('Warna Jam & Ikon Bitmap'));
        await tester.pump();
        await tester.tap(find.text('Warna Jam & Ikon Bitmap'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.text('Semua Ikon Auto RGB'), findsOneWidget);
      }

      // Uji ubah warna Auto RGB ikon bitmap + jeda + statik elemen + simpan
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          home: Scaffold(body: SubHalamanTemaWarna(jws: jws)),
        ),
      );
      await tester.pump();

      await tester.ensureVisible(find.text('Semua Ikon Auto RGB'));
      await tester.pump();
      await tester.tap(find.text('Semua Ikon Auto RGB'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      await tester.ensureVisible(find.text('500ms'));
      await tester.pump();
      await tester.tap(find.text('500ms'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      await tester.ensureVisible(find.text('Ikon Bitmap Muadzin'));
      await tester.pump();
      await tester.tap(find.text('Ikon Bitmap Muadzin'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Warna Statik'));
      await tester.pump();
      await tester.tap(find.text('Warna Statik'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.ensureVisible(find.text('Terapkan ke Pratinjau'));
      await tester.pump();
      await tester.tap(find.text('Terapkan ke Pratinjau'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Terapkan ke Pratinjau'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Simpan Warna ke Panel'));
      await tester.pump();
      await tester.tap(find.text('Simpan Warna ke Panel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      final savedTema = client.lastSavedPayload?['tema_warna'] as Map<String, dynamic>?;
      expect(savedTema, isNotNull);
      expect((savedTema!['b_kiri'] as Map)['m'], 2);
      expect((savedTema['b_kiri'] as Map)['d'], 500);
      expect((savedTema['b_ikn'] as Map)['m'], 1);

      // Bersihkan widget agar timer pratinjau Auto RGB ikut terhenti rapi
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
  _registerExtraPanelLicenseTests();
}

class _TemaSaveClient extends _StubClient {
  Map<String, dynamic>? lastSavedPayload;

  _TemaSaveClient() : super(licensed: true);

  @override
  Future<void> saveSettings(Map<String, dynamic> payload) async {
    lastSavedPayload = Map<String, dynamic>.from(payload);
  }
}

class _WifiScanTestBridge extends _StubBridge {
  String? lastAttemptedPassword;

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<List<WifiNetworkItem>> scanWifi([Set<String> savedSsids = const {}]) async => [
        WifiNetworkItem(
          ssid: 'AL_BAROKAH',
          rssi: -45,
          secure: true,
          isSaved: savedSsids.contains('AL_BAROKAH'),
        ),
      ];

  @override
  Future<bool> connectWifi(String ssid, String password) async {
    lastAttemptedPassword = password;
    return password == 'JWS@0B1E6279';
  }
}

class _PanelLicTestClient extends _StubClient {
  int saveSettingsCalls = 0;
  final List<Map<String, dynamic>> systemPayloads = [];
  int activateCalls = 0;
  int panelW = 64;
  int panelH = 32;
  int panelCols = 2;
  int panelRows = 1;
  int panelScan = 0;
  int panelDriver = 0;
  int panelChain = 0;
  int licEpoch = 1;

  _PanelLicTestClient({super.licensed = false});

  @override
  Future<JwsSettings> fetchSettings() async => JwsSettings(
        apSsid: 'MSJ AL-BAROKAH_JWS-A4CF12-89B0',
        panelWidth: panelW,
        panelHeight: panelH,
        panelCols: panelCols,
        panelRows: panelRows,
        panelCount: panelCols * panelRows,
        panelScan: panelScan,
        panelDriver: panelDriver,
        panelChain: panelChain,
      );

  @override
  Future<JwsDeviceInfo> fetchInfo() async => JwsDeviceInfo(
        ssid: 'MSJ AL-BAROKAH_JWS-A4CF12-89B0',
        deviceId: 'JWS-A4CF12-89B0',
        isLicensed: licensed,
        licEpoch: licEpoch,
        panelWidth: panelW,
        panelHeight: panelH,
        panelCols: panelCols,
        panelRows: panelRows,
        panelCount: panelCols * panelRows,
        panelScan: panelScan,
        panelDriver: panelDriver,
        panelChain: panelChain,
        mode: 'AP',
        nextBootMode: 'AP',
      );

  @override
  Future<void> saveSettings(Map<String, dynamic> payload) async {
    saveSettingsCalls++;
  }

  @override
  Future<void> saveSystem(Map<String, dynamic> payload) async {
    systemPayloads.add(Map<String, dynamic>.from(payload));
    panelW = (payload['panel_width'] as num?)?.toInt() ?? panelW;
    panelH = (payload['panel_height'] as num?)?.toInt() ?? panelH;
    panelCols = (payload['panel_cols'] as num?)?.toInt() ?? panelCols;
    panelRows = (payload['panel_rows'] as num?)?.toInt() ?? panelRows;
    panelScan = (payload['panel_scan'] as num?)?.toInt() ?? panelScan;
    panelDriver = (payload['panel_driver'] as num?)?.toInt() ?? panelDriver;
    panelChain = (payload['panel_chain'] as num?)?.toInt() ?? panelChain;
    licensed = false;
    licEpoch++;
  }

  @override
  Future<Map<String, dynamic>> activateDevice(String code) async {
    activateCalls++;
    return super.activateDevice(code);
  }
}

void _registerExtraPanelLicenseTests() {
  testWidgets(
      'AktivasiPage mengunci input JWS2 sebelum TES PANEL dicentang dan cabut lisensi saat ganti panel',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final client = _PanelLicTestClient(licensed: false);
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: client,
    );
    await tester.runAsync(() async {
      await jws.init();
      await jws.syncAll();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AktivasiPage(jws: jws, onOpenWifi: () {}),
        ),
      ),
    );
    await tester.pump();

    // Input kode JWS2 wajib terkunci sebelum verifikasi panel
    final codeFieldLocked = tester.widget<TextField>(
      find.widgetWithText(TextField, 'JWS2.P.64x32.2x1.1....'),
    );
    expect(codeFieldLocked.enabled, isFalse);

    // Pra-aktivasi: simpan panel hanya memanggil /api/system, bukan /api/settings (yang 403)
    await tester.runAsync(
      () => jws.saveHardwarePanel(
        buzzer: true,
        pcbConfig: 2,
        useDefaultPcb: false,
        width: 32,
        height: 16,
        cols: 3,
        rows: 2,
        count: 6,
        scan: 2,
        driver: 0,
        chain: 1,
      ),
    );
    expect(client.saveSettingsCalls, 0);
    expect(client.systemPayloads.length, 1);
    expect(client.systemPayloads.last['panel_cols'], 3);
    expect(client.systemPayloads.last['panel_rows'], 2);
    expect(client.systemPayloads.last['panel_count'], 6);
    expect(client.systemPayloads.last['panel_chain'], 1);

    // Konfirmasi TES PANEL membuka input lisensi dan mencegah aktivasi kode beda panel
    await tester.runAsync(() => jws.confirmPanelVerified());
    await tester.pump();
    final codeFieldOpen = tester.widget<TextField>(
      find.widgetWithText(TextField, 'JWS2.P.64x32.2x1.1....'),
    );
    expect(codeFieldOpen.enabled, isTrue);

    final wrongSig = base64UrlEncode(List<int>.filled(64, 2)).replaceAll('=', '');
    await tester.enterText(
      find.widgetWithText(TextField, 'JWS2.P.64x32.2x1.1....'),
      'JWS2.P.64x32.2x1.1.$wrongSig',
    );
    await tester.ensureVisible(find.text('Aktivasi Perangkat Sekarang'));
    await tester.pump();
    await tester.tap(find.text('Aktivasi Perangkat Sekarang'));
    await tester.pump();
    expect(client.activateCalls, 0);

    // Saat perangkat sudah aktif lalu panel diganti, status lisensi lokal dicabut & sesi naik
    await tester.runAsync(
      () => jws.activateDeviceLicense('JWS2.P.32x16.3x2.1.$wrongSig'),
    );
    expect(jws.deviceInfo.isLicensed, isTrue);
    final oldEpoch = jws.deviceInfo.licEpoch;
    await tester.runAsync(
      () => jws.saveHardwarePanel(
        buzzer: true,
        pcbConfig: 2,
        useDefaultPcb: false,
        width: 64,
        height: 32,
        cols: 2,
        rows: 1,
        count: 2,
        scan: 0,
        driver: 0,
        chain: 0,
      ),
    );
    expect(jws.deviceInfo.isLicensed, isFalse);
    expect(jws.deviceInfo.licEpoch, oldEpoch + 1);
    expect(jws.isPanelVerifiedForActivation, isFalse);
  });

  testWidgets(
      'DisplayModeSelectorCard di dalam bukaSubHalaman langsung memperbarui centang & mode real-time tanpa keluar halaman',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final client = _ReaktivitasTestClient();
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: client,
    );
    await tester.runAsync(() async {
      await jws.init();
      await jws.syncAll();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: FilledButton(
                onPressed: () => bukaSubHalaman(
                  ctx,
                  judul: 'Mode Tampilan & Mode Malam',
                  builder: (_) => ListView(
                    padding: const EdgeInsets.all(16),
                    children: [DisplayModeSelectorCard(jws: jws)],
                  ),
                ),
                child: const Text('Buka Pengaturan Mode'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka Pengaturan Mode'));
    await tester.pumpAndSettle();

    // Awalnya Mode 0 aktif
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '0. Kaligrafi & Jadwal')).selected,
      isTrue,
    );

    // Ketuk Mode 1 & Mode 3: centang ChoiceChip harus langsung berpindah tanpa keluar halaman
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, '1. Bingkai Emas'));
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, '1. Bingkai Emas'));
    await tester.pump();
    expect(jws.settings.displayMode, 1);
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '1. Bingkai Emas')).selected,
      isTrue,
    );
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '0. Kaligrafi & Jadwal')).selected,
      isFalse,
    );

    await tester.ensureVisible(find.widgetWithText(ChoiceChip, "3. Kufi & Petugas Jum'at"));
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, "3. Kufi & Petugas Jum'at"));
    await tester.pump();
    expect(jws.settings.displayMode, 3);
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, "3. Kufi & Petugas Jum'at")).selected,
      isTrue,
    );

    // Centang Mode Otomatis: jeda dan status checkbox langsung tampil & aktif
    final autoCb = find.byType(CheckboxListTile);
    await tester.ensureVisible(autoCb);
    await tester.pump();
    await tester.tap(autoCb);
    await tester.pump();
    expect(jws.settings.displayMode, 5);
    expect(tester.widget<CheckboxListTile>(autoCb).value, isTrue);
    expect(find.text('30 dtk'), findsOneWidget);

    await tester.ensureVisible(find.text('30 dtk'));
    await tester.pump();
    await tester.tap(find.text('30 dtk'));
    await tester.pump();
    expect(jws.settings.autoModeCycleSeconds, 30);

    // Matikan lagi dan cek Mode Malam aktif langsung menampilkan tombol jam mulai
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.pump();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    expect(jws.settings.nightModeEnabled, isTrue);
    expect(find.text('Mulai: 22:00'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'SubHalamanPetugasJumat & SubHalamanGayaTeks di bukaSubHalaman reaktif real-time terhadap sync & isBusy',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final client = _ReaktivitasTestClient();
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: client,
    );
    await tester.runAsync(() async {
      await jws.init();
      await jws.syncAll();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Column(
              children: [
                FilledButton(
                  onPressed: () => bukaSubHalaman(
                    ctx,
                    judul: 'Petugas Jumat',
                    builder: (_) => SubHalamanPetugasJumat(jws: jws),
                  ),
                  child: const Text('Buka Jumat'),
                ),
                FilledButton(
                  onPressed: () => bukaSubHalaman(
                    ctx,
                    judul: 'Gaya Teks',
                    builder: (_) => SubHalamanGayaTeks(
                      jws: jws,
                      slot: MessageSlotDef.firmwareSlots.first,
                      teksSaatIni: 'MASJID AL-JANNAH',
                      gayaAwal: const MessageStyle(),
                    ),
                  ),
                  child: const Text('Buka Gaya'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Uji SubHalamanPetugasJumat
    await tester.tap(find.text('Buka Jumat'));
    await tester.pumpAndSettle();

    client.remoteKhatib = 'Ust. Ahmad Sync';
    await tester.runAsync(() => jws.syncAll());
    await tester.pump();
    expect(find.textContaining('Ust. Ahmad Sync'), findsWidgets);

    Navigator.of(tester.element(find.byType(SubHalamanPetugasJumat))).pop();
    await tester.pumpAndSettle();

    // Uji SubHalamanGayaTeks isBusy real-time
    await tester.tap(find.text('Buka Gaya'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    client.holdSave = Completer<void>();
    final simpanFinder = find.text('Simpan Gaya & Kirim Utama / Masjid');
    final gayaScroll = find.descendant(
      of: find.byType(SubHalamanGayaTeks),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(simpanFinder, 250, scrollable: gayaScroll);
    await tester.ensureVisible(simpanFinder);
    await tester.pump();
    await tester.tap(simpanFinder);
    await tester.pump();
    expect(jws.isBusy, isTrue);

    final tombolSaatBusy = tester.widget<FilledButton>(
      find.ancestor(of: simpanFinder, matching: find.byType(FilledButton)),
    );
    expect(tombolSaatBusy.onPressed, isNull);

    client.holdSave!.complete();
    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(jws.isBusy, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('SubHalamanIdentitasCloud memperbarui pratinjau SSID langsung saat nama masjid diketik',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthController(prefs);
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: _ReaktivitasTestClient(),
    );
    await tester.runAsync(() async {
      await auth.init();
      await auth.login(AuthController.superAdminEmail, 'admin1234');
      await jws.init();
      await jws.syncAll();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SubHalamanIdentitasCloud(jws: jws, auth: auth),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Masjid / Mushola'),
      'Masjid Agung',
    );
    await tester.pump();
    expect(
      find.textContaining(
        JwsProtocol.buildDefaultApSsid('Masjid Agung', deviceId: 'JWS-A4CF12-89B0'),
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Cek & Sinkronkan tetap aktif dan masuk portal menu setelah controller restart dan rekoneksi WiFi',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthController(prefs);
    final bridge = _StubBridge();
    final client = _RestartReconnectClient();
    final jws = JwsController(
      prefs,
      platformBridge: bridge,
      jwsClient: client,
    );
    await tester.runAsync(() async {
      await auth.init();
      await auth.login(AuthController.superAdminEmail, 'admin1234');
      await jws.init();
      await jws.syncAll();
    });

    await tester.pumpWidget(JwsAlBarokahApp(auth: auth, jws: jws));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Pastikan masuk Dashboard pasca aktivasi awal
    expect(find.text('Dashboard'), findsOneWidget);

    // Simulasikan controller restart -> WiFi putus, kembali ke halaman WiFi
    bridge.onWifiLost?.call();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(jws.isWifiConnected, isFalse);
    expect(find.text('Langkah 1: Sambungkan WiFi Perangkat JWS'), findsOneWidget);

    // Simulasikan percobaan HTTP pertama sempat putus pasca-restart sebelum percobaan ulang berhasil
    client.failNextSettingsOnce = true;

    // Tombol Cek & Sinkronkan wajib tetap aktif walau isWifiConnected masih false, lalu masuk Dashboard
    await tester.ensureVisible(find.text('Cek & Sinkronkan'));
    await tester.tap(find.text('Cek & Sinkronkan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(jws.isConnected, isTrue);
    expect(jws.isDataLoaded, isTrue);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Kontrol Cepat Panel'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('SubHalamanHardwarePanel mencabut lisensi saat ganti tipe PCB lalu Cek & Sinkronkan buka halaman aktivasi',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthController(prefs);
    final client = _PanelLicTestClient(licensed: true);
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: client,
    );
    await tester.runAsync(() async {
      await auth.init();
      await auth.login(AuthController.superAdminEmail, 'admin1234');
      await jws.init();
      await jws.syncAll();
    });

    await tester.pumpWidget(JwsAlBarokahApp(auth: auth, jws: jws));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Buka SubHalamanHardwarePanel melalui Navigator seperti dari Pengaturan Sistem
    bukaSubHalaman(
      tester.element(find.text('Dashboard')),
      judul: 'Hardware & Panel LED',
      builder: (_) => SubHalamanHardwarePanel(jws: jws, auth: auth),
    );
    await tester.pumpAndSettle();
    expect(find.text('Simpan Panel & Restart'), findsOneWidget);

    // Ubah PCB B -> PCB A lalu simpan -> dialog peringatan cabut lisensi wajib muncul
    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('PCB Tipe A (Microten)').last);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan Panel & Restart'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Panel & Restart'));
    await tester.pumpAndSettle();

    expect(find.text('Peringatan Cabut Lisensi'), findsOneWidget);
    await tester.tap(find.text('Tetap Ubah & Cabut Lisensi'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();

    // Sub-halaman tertutup, lisensi dicabut, dan kembali ke layar WiFi menunggu ESP32 selesai restart
    expect(find.text('Simpan Panel & Restart'), findsNothing);
    expect(jws.deviceInfo.isLicensed, isFalse);
    expect(jws.deviceInfo.licEpoch, 2);
    expect(find.text('Langkah 1: Sambungkan WiFi Perangkat JWS'), findsOneWidget);

    // Setelah ESP32 nyala lagi sebagai unit terkunci, ketuk Cek & Sinkronkan langsung masuk halaman Aktivasi
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cek & Sinkronkan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cek & Sinkronkan'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(find.text('Langkah 1 (Wajib): Atur & Uji Ukuran Panel LED'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Probe latar belakang di WiFi lain tidak mengunci isBusy maupun daftar SSID WiFi JWS',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final bridge = _MultiWifiSwitchTestBridge();
    final client = _MultiWifiSwitchTestClient();
    final jws = JwsController(
      prefs,
      platformBridge: bridge,
      jwsClient: client,
    );
    await tester.runAsync(() => jws.init());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: WifiPage(jws: jws)),
      ),
    );

    await tester.tap(find.text('Pindai WiFi'));
    await tester.pumpAndSettle();
    expect(find.text('MSJ AL-JANNAH_JWS-2EA8B7-B3F8'), findsOneWidget);

    // Simulasikan callback OS onWifiAvailable / onAppResumed dari Wifi_Atas_5G1 saat probe lambat berjalan
    bridge.onWifiAvailable?.call('Wifi_Atas_5G1');
    await tester.pump();

    expect(jws.isBusy, isFalse);
    final tile = tester.widget<ListTile>(
      find.ancestor(
        of: find.text('MSJ AL-JANNAH_JWS-2EA8B7-B3F8'),
        matching: find.byType(ListTile),
      ),
    );
    expect(tile.onTap, isNotNull);

    // Ketuk langsung SSID JWS saat probe Wifi_Atas_5G1 masih menggantung -> langsung beralih & sinkron
    await tester.ensureVisible(find.text('MSJ AL-JANNAH_JWS-2EA8B7-B3F8'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MSJ AL-JANNAH_JWS-2EA8B7-B3F8'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    if (!(client.holdTcpProbe?.isCompleted ?? true)) {
      client.holdTcpProbe?.complete(false);
    }

    expect(bridge.lastConnectedSsid, 'MSJ AL-JANNAH_JWS-2EA8B7-B3F8');
    expect(jws.connectedSsid, 'MSJ AL-JANNAH_JWS-2EA8B7-B3F8');
    expect(jws.isConnected, isTrue);
    expect(jws.isDataLoaded, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Sync parsial (/api/info sukses namun /api/settings gagal) menampilkan tombol Muat Ulang bukan Terkunci',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final client = _PartialSettingsFailClient();
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: client,
    );
    await tester.runAsync(() async {
      await jws.init();
      final ok = await jws.syncAll();
      expect(ok, isFalse);
    });

    expect(jws.isConnected, isTrue);
    expect(jws.isDataLoaded, isFalse);
    expect(jws.deviceInfo.isLicensed, isTrue);
    expect(jws.lastError, contains('/api/settings'));

    bool portalEntered = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: WifiPage(
            jws: jws,
            onEnterPortal: () => portalEntered = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Controller Online — Gagal Muat Pengaturan'), findsOneWidget);
    expect(find.text('Langkah 1: Sambungkan WiFi Perangkat JWS'), findsNothing);
    expect(find.text('Terkunci'), findsNothing);
    expect(find.text('Muat Ulang Pengaturan & Masuk Portal'), findsOneWidget);

    // Setelah /api/settings kembali normal, ketuk Muat Ulang langsung berhasil & masuk portal
    client.failSettings = false;
    await tester.ensureVisible(find.text('Muat Ulang Pengaturan & Masuk Portal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Muat Ulang Pengaturan & Masuk Portal'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();

    expect(jws.isDataLoaded, isTrue);
    expect(portalEntered, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('JwsClient fetchSettings tahan terhadap byte non-UTF8 di respons JSON', () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        if (req.uri.path == '/api/settings') {
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.add(utf8.encode('{"ap_ssid":"AL_JANNAH_JWS","info1":"Tes '));
          req.response.add([0xFF, 0xFE]);
          req.response.add(utf8.encode(' ok"}'));
          req.response.close();
        } else {
          req.response.statusCode = 404;
          req.response.close();
        }
      });

      final client = JwsClient(ip: '127.0.0.1:${server.port}', port: 137);
      addTearDown(client.dispose);
      final settings = await client.fetchSettings();
      expect(settings.messages['info1'], contains('Tes'));
    } finally {
      HttpOverrides.global = prevOverrides;
    }
  });

  testWidgets('SubHalamanLangkah1Unduh ingat PCB/versi perangkat saat offline dan deteksi server lebih baru/lama',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'jws_last_device_pcb': 1,
      'jws_last_device_ver': 'v1.7.31',
      'jws_last_device_ver_code': 201,
      'jws_cached_fw_path': '${Directory.systemTemp.path}/ota_test_old.jwspkg',
      'jws_cached_fw_ver': 'v1.7.27',
      'jws_cached_fw_code': 197,
      'jws_cached_fw_pcb': 0,
      'jws_cached_fw_sha': 'sha-old-197',
    });
    final fakeOld = File('${Directory.systemTemp.path}/ota_test_old.jwspkg');
    fakeOld.writeAsBytesSync(const [1, 2, 3, 4]);
    addTearDown(() {
      if (fakeOld.existsSync()) fakeOld.deleteSync();
    });

    final prefs = await SharedPreferences.getInstance();
    final auth = AuthController(prefs);
    final client = _StaleAllManifestClient();
    final bridge = _StubBridge();
    final jws = JwsController(
      prefs,
      platformBridge: bridge,
      jwsClient: client,
    );
    await tester.runAsync(() async {
      await auth.init();
      await auth.login(AuthController.superAdminEmail, 'admin1234');
      await jws.init();
      await jws.checkPortalUpdates();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SubHalamanLangkah1Unduh(jws: jws, auth: auth)),
      ),
    );
    await tester.pumpAndSettle();

    // Meski isDataLoaded == false (mode internet), target PCB tetap mengingat PCB 1 dan tawarkan perbarui brankas
    expect(jws.lastKnownDevicePcb, 1);
    expect(find.textContaining('Perbarui Brankas (v1.7.27 -> v1.7.32)'), findsOneWidget);

    // Jika user ganti manual ke Semua PCB (0) saat server 'all' tertinggal (v1.7.27 < v1.7.31), peringatan wajib tampil
    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semua PCB (Universal / Custom)').last);
    await tester.pumpAndSettle();

    expect(find.textContaining('Rilis Universal (v1.7.27) di server tertinggal'), findsOneWidget);
    expect(find.textContaining('lebih lama daripada perangkat Anda (v1.7.31, kode 201)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('AudioPage, Pemutar Manual & Tes Relay PCB A (BUSY DFPlayer) selaras protokol YRL',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cmds = <String>[];
    final client = _RelayTestClient(cmds);
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: client,
    );
    await tester.runAsync(() async {
      await jws.init();
      await jws.syncAll();
    });

    expect(JwsProtocol.setRelay(true), 'YRL1');
    expect(JwsProtocol.setRelay(false), 'YRL0');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SubHalamanRelayMalam(jws: jws)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('pin BUSY DFPlayer'), findsOneWidget);
    expect(find.text('Tes Relay (Putar MP3 #1)'), findsOneWidget);

    await tester.tap(find.text('Tes Relay (Putar MP3 #1)'));
    await tester.pumpAndSettle();

    expect(cmds, contains('YRL1'));
    expect(jws.deviceInfo.relayOn, isTrue);
    expect(jws.deviceInfo.audioState, 10);
    expect(find.text('Matikan Relay'), findsOneWidget);

    await tester.tap(find.text('Matikan Relay'));
    await tester.pumpAndSettle();
    expect(cmds, contains('YRL0'));
    expect(jws.deviceInfo.relayOn, isFalse);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SubHalamanPemutarManual(jws: jws)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tes Relay'), findsOneWidget);
    await tester.tap(find.text('Putar'));
    await tester.pumpAndSettle();
    expect(cmds, contains('YMP|1|0|0|10'));
    expect(jws.deviceInfo.relayOn, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('AndroidManifest mencegah duplikasi jendela/riwayat aplikasi pasca update OTA', () {
    final manifestFile = File('android/app/src/main/AndroidManifest.xml');
    final manifest = manifestFile.readAsStringSync();
    expect(manifest, contains('android:launchMode="singleTask"'));
    expect(manifest, isNot(contains('android:launchMode="singleTop"')));
    expect(manifest, contains('android:taskAffinity="\${applicationId}.main"'));
    expect(manifest, isNot(contains('android:taskAffinity=""')));
  });

  test('pubspec.yaml bebas dependensi font cupertino_icons yang tidak terpakai', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, isNot(contains('cupertino_icons')));
  });

  test('PrayerAudioConfig bawaan memakai jeda Murotal 15 menit dan Tarkhim 5 menit', () {
    final defaults = JwsAudioSettings.defaults();
    for (final p in defaults.prayers) {
      expect(p.qLeadMin, 15);
      expect(p.tLeadMin, 5);
    }
  });

  test('JwsCustomAlarm dan Imsak/Sahur lanjutan serialisasi wire & JSON dengan aman', () {
    const alarm = JwsCustomAlarm(
      name: 'Pengajian|Ibu-ibu',
      hour: 18,
      minute: 30,
      track: 7,
      enabled: true,
      daysMask: 0x20,
      durationMin: 0,
      volume: 24,
    );
    final wire = alarm.toWireString();
    expect(wire, 'Pengajian Ibu-ibu|18|30|7|1|32|0|24');
    final decoded = JwsCustomAlarm.fromWireString(wire);
    expect(decoded.name, 'Pengajian Ibu-ibu');
    expect(decoded.jamLabel, '18:30');
    expect(decoded.track, 7);
    expect(decoded.enabled, isTrue);
    expect(decoded.hariLabel, 'Khusus Jum\'at');
    expect(decoded.playUntilFinished, isTrue);
    expect(decoded.durasiLabel, 'Sampai Selesai');
    expect(decoded.volume, 24);
    expect(decoded.volumeLabel, 'Vol 24/30');

    // Tetap dukung format wire lama 7 bagian tanpa kolom volume
    final legacyWire = JwsCustomAlarm.fromWireString('Tahajud|03|15|4|1|127|0');
    expect(legacyWire.volume, 0);
    expect(legacyWire.volumeLabel, 'Ikut Master');

    final customPrayers = List<PrayerAudioConfig>.from(JwsAudioSettings.defaults().prayers);
    customPrayers[0] = customPrayers[0].copyWith(qVol: 14, aVol: 28);
    final audio = JwsAudioSettings.defaults().copyWith(
      sahurEn: true,
      sahurTrk: 6,
      imsakDispSec: 90,
      sahurFlags: 1 | 2 | 4,
      imsakPreMin: 5,
      imsakPreTrk: 2,
      adzanDurMin: 4,
      adzanBeepSec: 45,
      eq: 5,
      jfVol: 19,
      sahurVol: 16,
      imsakVol: 22,
      nightVol: 12,
      audioFlags: 1 | 2 | 4,
      prayers: customPrayers,
      alarms: [alarm],
    );
    final roundTrip = JwsAudioSettings.fromJson(audio.toJson());
    expect(roundTrip.sahurEn, isTrue);
    expect(roundTrip.sahurTrk, 6);
    expect(roundTrip.imsakDispSec, 90);
    expect(roundTrip.sahurRamadhanOnly, isTrue);
    expect(roundTrip.sahurLetFinish, isTrue);
    expect(roundTrip.sahurBeep, isTrue);
    expect(roundTrip.imsakPreMin, 5);
    expect(roundTrip.imsakPreTrk, 2);
    expect(roundTrip.adzanDurMin, 4);
    expect(roundTrip.adzanBeepSec, 45);
    expect(roundTrip.eq, 5);
    expect(roundTrip.eqLabel, 'Bass');
    expect(roundTrip.jfVol, 19);
    expect(roundTrip.sahurVol, 16);
    expect(roundTrip.imsakVol, 22);
    expect(roundTrip.nightVol, 12);
    expect(roundTrip.softStart, isTrue);
    expect(roundTrip.nightAdzanFull, isTrue);
    expect(roundTrip.nightForceVol, isTrue);
    expect(roundTrip.prayers.first.qVol, 14);
    expect(roundTrip.prayers.first.aVol, 28);
    expect(roundTrip.alarms.length, 1);
    expect(roundTrip.alarms.first.name, 'Pengajian Ibu-ibu');
    expect(roundTrip.alarms.first.volume, 24);

    // Uji perintah TCP baru untuk volume per modul, pratinjau sementara, EQ & kendali live
    expect(JwsProtocol.setEqualizer(3), 'YEQ|3');
    expect(JwsProtocol.setVolume(14, temporary: true), 'VOL|14|TMP');
    expect(JwsProtocol.setVolume(20), 'VOL|20');
    expect(JwsProtocol.controlPlayback(4, 1), 'YPA|4|1');
    expect(JwsProtocol.playTrack(7), 'YMP7');
    expect(JwsProtocol.playTrack(7, vol: 18, loop: true), 'YMP|7|18|1');
    expect(
      JwsProtocol.setJumatQoriSchedule(
        mode: 1,
        trackStart: 1,
        trackEnd: 4,
        leadMinutes: 20,
        fixedHour: 11,
        fixedMinute: 30,
        stopHour: 11,
        stopMinute: 55,
        fixedAdhan: true,
        loopPlayback: true,
        jfVol: 21,
      ),
      'YJQ|1|1|4|20|11|30|11|55|1|1|21',
    );

    // Fallback firmware lama tanpa field al_cnt tetap membentuk 2 kartu dari al_* & sc_*
    final legacy = JwsAudioSettings.fromJson({
      'al_h': 3,
      'al_m': 15,
      'al_trk': 4,
      'al_en': 1,
      'sc_h': 19,
      'sc_m': 0,
      'sc_trk': 2,
      'sc_en': 0,
    });
    expect(legacy.alarms.length, 2);
    expect(legacy.alarms[0].jamLabel, '03:15');
    expect(legacy.alarms[0].enabled, isTrue);
    expect(legacy.alarms[1].jamLabel, '19:00');
  });

  testWidgets('merender SubHalamanImsakSahur dan AlarmPage dinamis bebas overflow di 360px', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    late JwsController jws;
    await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      jws = JwsController(prefs, platformBridge: _StubBridge(), jwsClient: _StubClient(licensed: true));
      await jws.init();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SubHalamanImsakSahur(jws: jws)),
      ),
    );
    await tester.pump();
    expect(find.text('Simulasi Timeline Sahur → Subuh'), findsOneWidget);
    expect(find.text('Ramadhan Lengkap'), findsOneWidget);
    await tester.tap(find.text('Ramadhan Lengkap'));
    await tester.pump();
    expect(find.text('RAMADHAN'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: AlarmPage(jws: jws)),
      ),
    );
    await tester.pump();
    expect(find.text('Tambah Kartu'), findsOneWidget);
    expect(find.text('Generate Preset'), findsOneWidget);
    expect(find.text('Alarm Harian'), findsOneWidget);
    expect(find.text('Sampai Selesai'), findsWidgets);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: IqomahPage(jws: jws)),
      ),
    );
    await tester.pump();
    expect(find.text('Lama Alarm & Tampilan Adzan'), findsOneWidget);
    expect(find.text('Lama Tampilan Adzan'), findsOneWidget);
    expect(find.text('Alarm Buzzer Saat Adzan'), findsOneWidget);
    expect(find.text('Lama Alarm Buzzer Adzan'), findsOneWidget);
  });

  test('Katalog folder MP3 JWS, serialisasi folder+track & protokol YMP/YJQ sinkron', () {
    expect(batasTrackFolder(1), 114);
    expect(batasTrackFolder(6), 114);
    expect(batasTrackFolder(7), 30);
    expect(batasTrackFolder(8), 30);
    expect(batasTrackFolder(9), 20);
    expect(batasTrackFolder(10), 7);
    expect(batasTrackFolder(11), 6);
    expect(batasTrackFolder(12), 33);
    expect(batasTrackFolder(13), 25);

    expect(labelTrackDiFolder(1, 114), '114 - Surat An-Nas');
    expect(labelTrackDiFolder(9, 1), '001 - Tarhim');
    expect(labelTrackDiFolder(10, 3), '003 - Adzan Masjid Al-Haram');
    expect(labelTrackDiFolder(11, 4), '004 - IMSAK 1');
    expect(labelTrackDiFolder(12, 3), '003 - Sholawat Badar');
    expect(labelTrackDiFolder(13, 25), '025 - Jam 11 Malam (Tilawatil Quran Muamar ZA)');
    expect(labelFolderDanTrack(10, 3), 'F10#003 • Adzan Masjid Al-Haram');

    const alarmFolder = JwsCustomAlarm(
      name: 'Alarm Jam 4',
      hour: 4,
      minute: 0,
      folder: 13,
      track: 5,
      enabled: true,
    );
    final wireFld = alarmFolder.toWireString();
    expect(wireFld, 'Alarm Jam 4|4|0|5|1|127|0|0|13');
    final decodedFld = JwsCustomAlarm.fromWireString(wireFld);
    expect(decodedFld.folder, 13);
    expect(decodedFld.track, 5);
    expect(decodedFld.trackLabel, 'F13#005 • Jam 4 Pagi');

    final prayers = List<PrayerAudioConfig>.from(JwsAudioSettings.defaults().prayers);
    prayers[0] = prayers[0].copyWith(qFld: 1, qTrk: 114, tFld: 9, tTrk: 2, aFld: 10, aTrk: 1);
    final audioFld = JwsAudioSettings.defaults().copyWith(
      prayers: prayers,
      jfFld: 8,
      jfTrk: 30,
      sahurFld: 11,
      sahurTrk: 2,
      imsakFld: 11,
      imsakTrk: 5,
      imsakPreFld: 11,
      imsakPreTrk: 4,
      alarms: [alarmFolder],
    );
    final rt = JwsAudioSettings.fromJson(audioFld.toJson());
    expect(rt.prayers.first.qFld, 1);
    expect(rt.prayers.first.qTrk, 114);
    expect(rt.prayers.first.tFld, 9);
    expect(rt.prayers.first.tTrk, 2);
    expect(rt.prayers.first.aFld, 10);
    expect(rt.prayers.first.aTrk, 1);
    expect(rt.jfFld, 8);
    expect(rt.jfTrk, 30);
    expect(rt.sahurFld, 11);
    expect(rt.sahurTrk, 2);
    expect(rt.imsakFld, 11);
    expect(rt.imsakTrk, 5);
    expect(rt.imsakPreFld, 11);
    expect(rt.imsakPreTrk, 4);
    expect(rt.alarms.first.folder, 13);
    expect(rt.alarms.first.track, 5);

    expect(JwsProtocol.playTrack(3, folder: 10, vol: 22), 'YMP|3|22|0|10');
    expect(JwsProtocol.playTrack(114, folder: 1), 'YMP|114|0|0|1');
    expect(
      JwsProtocol.setJumatQoriSchedule(
        mode: 1,
        trackStart: 1,
        trackEnd: 30,
        leadMinutes: 60,
        fixedHour: 11,
        fixedMinute: 50,
        stopHour: 11,
        stopMinute: 50,
        fixedAdhan: true,
        loopPlayback: true,
        jfVol: 20,
        jfFolder: 8,
      ),
      'YJQ|1|1|30|60|11|50|11|50|1|1|20|8',
    );
  });

  testWidgets('Volume per modul, EQ real-time & kendali live bebas overflow di 360px', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cmds = <String>[];
    final jws = JwsController(
      prefs,
      platformBridge: _StubBridge(),
      jwsClient: _RelayTestClient(cmds),
    );
    await tester.runAsync(() async {
      await jws.init();
      await jws.syncAll();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SubHalamanPemutarManual(jws: jws)),
      ),
    );
    await tester.pump();
    expect(find.text('Equalizer Audio (Real-Time)'), findsOneWidget);
    expect(find.text('Soft-Start Fade-In (Suara Halus Saat Mulai)'), findsOneWidget);
    await tester.ensureVisible(find.text('Jazz'));
    await tester.pump();
    await tester.tap(find.text('Jazz'));
    await tester.pump();
    expect(cmds, contains('YEQ|3'));
    expect(jws.audio.eq, 3);
    await tester.ensureVisible(find.text('Ulang 1 Track'));
    await tester.pump();
    await tester.tap(find.text('Ulang 1 Track'));
    await tester.pump();
    expect(cmds, contains('YPA|4|1'));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SubHalamanAudioLimaWaktu(jws: jws)),
      ),
    );
    await tester.pump();
    expect(find.text('Volume Murotal & Tarkhim Subuh'), findsOneWidget);
    expect(find.text('Volume Adzan & Iqomah Subuh'), findsOneWidget);
    expect(find.text('Samakan Volume ke Semua 5 Waktu'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SubHalamanRelayMalam(jws: jws)),
      ),
    );
    await tester.pump();
    expect(find.text('Volume Audio Saat Mode Malam'), findsOneWidget);
    expect(find.text('Soft-Start Fade-In Saat Memutar'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: AudioPage(jws: jws)),
      ),
    );
    await tester.pump();
    expect(find.textContaining('EQ Jazz'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

class _RelayTestClient extends _StubClient {
  final List<String> cmds;

  _RelayTestClient(this.cmds) : super(licensed: true);

  @override
  Future<JwsSettings> fetchSettings() async => JwsSettings(
        apSsid: 'MSJ AL-BAROKAH_JWS-A4CF12-89B0',
        pcbConfig: 1,
        pins: JwsPinoutConfig.preset(1),
      );

  @override
  Future<String?> sendCommand(String cmd) async {
    cmds.add(cmd);
    return 'OK';
  }
}

class _MultiWifiSwitchTestBridge extends PlatformBridge {
  String currentSsid = 'Wifi_Atas_5G1';
  String? lastConnectedSsid;

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<bool> bindCurrentWifi() async => true;

  @override
  Future<String?> getCurrentSsid() async => currentSsid;

  @override
  Future<List<WifiNetworkItem>> scanWifi(Set<String> savedSsids) async => const [
        WifiNetworkItem(ssid: 'Wifi_Atas_5G1', rssi: -45, secure: true),
        WifiNetworkItem(ssid: 'MSJ AL-JANNAH_JWS-2EA8B7-B3F8', rssi: -30, secure: true),
      ];

  @override
  Future<bool> connectWifi(String ssid, String password) async {
    lastConnectedSsid = ssid;
    currentSsid = ssid;
    return true;
  }

  @override
  Future<Map<String, dynamic>> getAppVersionInfo() async => {
        'versionName': '1.3.30',
        'versionCode': 35,
      };
}

class _MultiWifiSwitchTestClient extends _StubClient {
  Completer<bool>? holdTcpProbe = Completer<bool>();
  bool jwsReady = false;

  _MultiWifiSwitchTestClient() : super(licensed: true);

  @override
  Future<bool> testConnection() async {
    if (jwsReady) return true;
    final h = holdTcpProbe;
    if (h != null && !h.isCompleted) {
      return h.future;
    }
    return false;
  }

  @override
  Future<JwsSettings> fetchSettings() async {
    jwsReady = true;
    return super.fetchSettings();
  }
}

class _PartialSettingsFailClient extends _StubClient {
  bool failSettings = true;

  _PartialSettingsFailClient() : super(licensed: true);

  @override
  Future<JwsSettings> fetchSettings() async {
    if (failSettings) {
      throw const FormatException('JSON /api/settings terpotong');
    }
    return super.fetchSettings();
  }
}

class _StaleAllManifestClient extends _StubClient {
  _StaleAllManifestClient() : super(licensed: true);

  @override
  Future<PortalManifest> fetchPortalManifest(String portalUrl) async {
    return PortalManifest.fromJson({
      'protocolVersion': '2026.11',
      'compatibility': {'compatible': true, 'reason': 'OK'},
      'latestFirmware': {
        'id': 'fw-a-202',
        'version': 'v1.7.32',
        'versionCode': 202,
        'pcbType': '1',
        'sha256': 'sha-new-202',
        'sizeBytes': 1186752,
        'downloadUrl': '/api/public/download/firmware/fw-a-202',
      },
      'latestFirmwareByPcb': {
        'all': {
          'id': 'fw-all-197',
          'version': 'v1.7.27',
          'versionCode': 197,
          'pcbType': 'all',
          'sha256': 'sha-old-197',
          'sizeBytes': 1185552,
          'downloadUrl': '/api/public/download/firmware/fw-all-197',
        },
        '1': {
          'id': 'fw-a-202',
          'version': 'v1.7.32',
          'versionCode': 202,
          'pcbType': '1',
          'sha256': 'sha-new-202',
          'sizeBytes': 1186752,
          'downloadUrl': '/api/public/download/firmware/fw-a-202',
        },
      },
    });
  }
}

class _RestartReconnectClient extends _StubClient {
  bool failNextSettingsOnce = false;

  _RestartReconnectClient() : super(licensed: true);

  @override
  Future<JwsSettings> fetchSettings() async {
    if (failNextSettingsOnce) {
      failNextSettingsOnce = false;
      throw const SocketException('Soket lama pasca restart');
    }
    return super.fetchSettings();
  }
}

class _ReaktivitasTestClient extends _StubClient {
  String remoteKhatib = 'Khatib Awal';
  Completer<void>? holdSave;

  _ReaktivitasTestClient() : super(licensed: true);

  @override
  Future<JwsSettings> fetchSettings() async => JwsSettings(
        apSsid: 'MSJ AL-BAROKAH_JWS-A4CF12-89B0',
        jumatPasaranSchedules: {
          'jumat_legi': 'Khatib : $remoteKhatib | Imam : Ust. Imam',
          'jumat_pahing': 'Khatib : $remoteKhatib | Imam : Ust. Imam',
          'jumat_pon': 'Khatib : $remoteKhatib | Imam : Ust. Imam',
          'jumat_wage': 'Khatib : $remoteKhatib | Imam : Ust. Imam',
          'jumat_kliwon': 'Khatib : $remoteKhatib | Imam : Ust. Imam',
        },
      );

  @override
  Future<String?> sendCommand(String cmd) async => 'OK';

  @override
  Future<void> saveSettings(Map<String, dynamic> payload) async {
    if (holdSave != null) {
      await holdSave!.future;
    }
  }
}
