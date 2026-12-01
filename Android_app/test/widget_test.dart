import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jws_al_barokah/main.dart';
import 'package:jws_al_barokah/models/jws_models.dart';
import 'package:jws_al_barokah/services/jws_protocol.dart';
import 'package:jws_al_barokah/state/auth_controller.dart';
import 'package:jws_al_barokah/state/jws_controller.dart';
import 'package:jws_al_barokah/utils/prayer_calculator.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  });

  testWidgets('menampilkan LoginPage, masuk sebagai Admin, dan menegakkan menu RBAC', (tester) async {
    SharedPreferences.setMockInitialValues({});
    late AuthController auth;
    late JwsController jws;
    await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      auth = AuthController(prefs);
      jws = JwsController(prefs);
      await auth.init();
      await jws.init();
    });

    await tester.pumpWidget(JwsAlBarokahApp(auth: auth, jws: jws));
    expect(find.text('JWS Al-JANNAH'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);

    await tester.runAsync(() => auth.login('Super@admin', 'admin1234'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Kontrol Cepat Panel'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final drawerScrollable = find.descendant(
      of: find.byType(Drawer),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(find.text('Kelola Akun'), 150, scrollable: drawerScrollable);
    expect(find.text('Firmware & OTA'), findsOneWidget);
    expect(find.text('Kelola Akun'), findsOneWidget);
    expect(find.text('Pengaturan Sistem'), findsOneWidget);

    // Tutup laci navigasi lalu keluar melalui menu Keluar
    await tester.scrollUntilVisible(find.text('Keluar'), 150, scrollable: drawerScrollable);
    await tester.runAsync(() => auth.logout());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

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
    expect(find.text('Firmware & OTA'), findsNothing);
    expect(find.text('Kelola Akun'), findsNothing);
    expect(find.text('Pengaturan Sistem'), findsNothing);
  }, timeout: const Timeout(Duration(seconds: 15)));
}
