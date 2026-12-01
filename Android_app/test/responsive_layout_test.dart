import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jws_al_barokah/main.dart';
import 'package:jws_al_barokah/models/jws_models.dart';
import 'package:jws_al_barokah/state/auth_controller.dart';
import 'package:jws_al_barokah/state/jws_controller.dart';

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

  await tester.runAsync(() async {
    prefs = await SharedPreferences.getInstance();
    auth = AuthController(prefs);
    jws = JwsController(prefs);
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

  const navTitles = [
    'Dashboard',
    'Koneksi WiFi',
    'Jadwal Shalat',
    'Durasi Iqomah',
    'Pesan Berjalan',
    'Audio & MP3',
    'Alarm & Jadwal',
    'Pengaturan Sistem',
    'Firmware & OTA',
    'Kelola Akun',
    'Update Aplikasi OTA',
  ];

  for (final title in navTitles) {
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
  test('JwsDeviceInfo mem-parsing mode saklar GPIO 34 dan status lisensi', () {
    final info = JwsDeviceInfo.fromJson({
      'version': 'v1.5.0',
      'version_code': 150,
      'mode': 'STA',
      'switch_pin': 34,
      'device_id': 'JWS-A4CF12-89B0',
      'is_licensed': false,
      'license_tier': 'PRO',
      'has_wifi_creds': true,
      'sta_ssid': 'Masjid_Router',
    });
    expect(info.mode, 'STA');
    expect(info.switchPin, 34);
    expect(info.deviceId, 'JWS-A4CF12-89B0');
    expect(info.isLicensed, isFalse);
    expect(info.licenseTier, 'PRO');
    expect(info.hasWifiCreds, isTrue);
    expect(info.staSsid, 'Masjid_Router');
  });

  testWidgets('Seluruh halaman bebas overflow di HP kecil 360x780', (tester) async {
    await _auditViewport(tester, const Size(360, 780));
  });

  testWidgets('Seluruh halaman bebas overflow di tablet/landscape 1024x768', (tester) async {
    await _auditViewport(tester, const Size(1024, 768));
  });
}
