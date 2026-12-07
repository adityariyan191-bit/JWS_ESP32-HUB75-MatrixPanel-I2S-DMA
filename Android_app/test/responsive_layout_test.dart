import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jws_al_barokah/main.dart';
import 'package:jws_al_barokah/models/jws_models.dart';
import 'package:jws_al_barokah/services/jws_client.dart';
import 'package:jws_al_barokah/services/jws_protocol.dart';
import 'package:jws_al_barokah/services/platform_bridge.dart';
import 'package:jws_al_barokah/state/auth_controller.dart';
import 'package:jws_al_barokah/state/jws_controller.dart';

class _AuditStubBridge extends PlatformBridge {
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
}

class _AuditStubClient extends JwsClient {
  bool licensed;
  _AuditStubClient({this.licensed = false});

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
}

Future<void> _pumpFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _auditViewport(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  late SharedPreferences prefs;
  late AuthController auth;
  late JwsController jws;
  final stubClient = _AuditStubClient(licensed: false);
  final stubBridge = _AuditStubBridge();

  await tester.runAsync(() async {
    prefs = await SharedPreferences.getInstance();
    auth = AuthController(prefs);
    jws = JwsController(prefs, platformBridge: stubBridge, jwsClient: stubClient);
    await auth.init();
    await jws.init();
  });

  await tester.pumpWidget(JwsAlBarokahApp(auth: auth, jws: jws));
  await _pumpFrames(tester);

  expect(find.textContaining('Masuk'), findsWidgets);

  await tester.runAsync(() async {
    final err = await auth.login(AuthController.superAdminEmail, 'admin1234');
    expect(err, isNull);
  });
  await _pumpFrames(tester);

  // Periksa halaman Panel + Aktivasi Lisensi bebas overflow saat perangkat terhubung tetapi belum diaktivasi
  await tester.runAsync(() => jws.syncAll());
  await _pumpFrames(tester);
  expect(find.text('Langkah 1 (Wajib): Atur & Uji Ukuran Panel LED'), findsOneWidget);

  await tester.runAsync(() => jws.confirmPanelVerified());
  await _pumpFrames(tester);
  expect(find.text('Langkah 2: Aktivasi Lisensi Terikat Panel (JWS2)'), findsOneWidget);

  // Aktivasi perangkat agar seluruh halaman berlisensi dapat diaudit overflow-nya
  final dummySig = List.filled(86, 'A').join();
  await tester.runAsync(() => jws.activateDeviceLicense('JWS2.P.64x32.2x1.1.$dummySig'));
  await _pumpFrames(tester);

  // Uji 5 tab utama di Bottom NavigationBar serta 6 tab lanjutan di Drawer
  const bottomLabels = ['Beranda', 'Jadwal', 'Pesan', 'Audio', 'WiFi'];
  for (final label in bottomLabels) {
    final dest = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(label),
    );
    expect(dest, findsOneWidget, reason: 'Menu bawah $label harus ada di NavigationBar');
    await tester.tap(dest);
    await _pumpFrames(tester);

    final scrollable = find.byType(Scrollable);
    if (scrollable.evaluate().isNotEmpty) {
      await tester.drag(scrollable.first, const Offset(0, -650), warnIfMissed: false);
      await _pumpFrames(tester);
    }
  }

  const drawerTitles = [
    'Durasi Adzan & Iqomah',
    'Alarm & Jadwal',
    'Pengaturan Sistem',
    'Update Firmware JWS',
    'Kelola Akun',
    'Update Aplikasi OTA',
  ];

  for (final title in drawerTitles) {
    final scaffoldState = tester.state<ScaffoldState>(find.byType(Scaffold).first);
    scaffoldState.openDrawer();
    await _pumpFrames(tester);

    final drawerScrollable = find.descendant(
      of: find.byType(Drawer),
      matching: find.byType(Scrollable),
    );
    final navItem = find.descendant(
      of: find.byType(Drawer),
      matching: find.text(title),
    );
    await tester.scrollUntilVisible(navItem, 120, scrollable: drawerScrollable);
    expect(navItem, findsOneWidget, reason: 'Menu $title harus ada di Drawer');
    await tester.ensureVisible(navItem);
    await tester.tap(navItem);
    await _pumpFrames(tester);

    final scrollable = find.byType(Scrollable);
    if (scrollable.evaluate().isNotEmpty) {
      await tester.drag(scrollable.first, const Offset(0, -650), warnIfMissed: false);
      await _pumpFrames(tester);
      await tester.drag(scrollable.first, const Offset(0, -650), warnIfMissed: false);
      await _pumpFrames(tester);
    }
  }

  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

void main() {
  test('JwsDeviceInfo mem-parsing mode awal AP/STA dan status lisensi', () {
    final info = JwsDeviceInfo.fromJson({
      'version': 'v1.6.1',
      'version_code': 161,
      'mode': 'AP',
      'next_boot_mode': 'STA',
      'sta_verified': true,
      'switch_pin': 34,
      'device_id': 'JWS-A4CF12-89B0',
      'is_licensed': false,
      'license_tier': 'PRO',
      'has_wifi_creds': true,
      'sta_ssid': 'Masjid_Router',
    });
    expect(info.mode, 'AP');
    expect(info.nextBootMode, 'STA');
    expect(info.staVerified, isTrue);
    expect(info.switchPin, 34);
    expect(info.deviceId, 'JWS-A4CF12-89B0');
    expect(info.isLicensed, isFalse);
    expect(info.licenseTier, 'PRO');
    expect(info.hasWifiCreds, isTrue);
    expect(info.staSsid, 'Masjid_Router');
  });

  test('JwsProtocol menyediakan perintah TCP ZAP dan ZST untuk mode AP/STA', () {
    expect(JwsProtocol.switchToApMode, 'ZAP');
    expect(JwsProtocol.switchToStaMode, 'ZST');
  });

  testWidgets('Seluruh halaman bebas overflow di HP kecil 360x780', (tester) async {
    await _auditViewport(tester, const Size(360, 780));
  });

  testWidgets('Seluruh halaman bebas overflow di tablet/landscape 1024x768', (tester) async {
    await _auditViewport(tester, const Size(1024, 768));
  });
}
