import 'dart:math' as math;

enum PrayerStatus { sedangMasuk, sudahLewat, belumTiba }

class PrayerEntry {
  final String name;
  final double hourDecimal;
  final int hour;
  final int minute;
  final PrayerStatus status;
  final bool isMajor;

  const PrayerEntry({
    required this.name,
    required this.hourDecimal,
    required this.hour,
    required this.minute,
    required this.status,
    required this.isMajor,
  });

  String get formattedTime =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

class HijriDateInfo {
  final int day;
  final int month;
  final int year;
  final String monthName;
  final String pasaran;

  const HijriDateInfo({
    required this.day,
    required this.month,
    required this.year,
    required this.monthName,
    required this.pasaran,
  });

  String get formatted => '$day $monthName $year H';
}

class NextPrayerCountdown {
  final String name;
  final String formattedTime;
  final Duration remaining;
  final bool isTomorrow;

  const NextPrayerCountdown({
    required this.name,
    required this.formattedTime,
    required this.remaining,
    required this.isTomorrow,
  });

  String get formattedCountdown {
    final total = remaining.inSeconds.clamp(0, 86400 * 2);
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    return '- ${h.toString().padLeft(2, '0')} : '
        '${m.toString().padLeft(2, '0')} : '
        '${s.toString().padLeft(2, '0')}';
  }
}

class PrayerCalculator {
  static const double _kaabaLat = 21.422487;
  static const double _kaabaLon = 39.826206;

  static const List<String> hijriMonths = [
    'Muharram',
    'Safar',
    'Rabiul Awal',
    'Rabiul Akhir',
    'Jumadil Awal',
    'Jumadil Akhir',
    'Rajab',
    'Syaban',
    'Ramadhan',
    'Syawal',
    'Dzulqaidah',
    'Dzulhijjah',
  ];

  static const List<String> pasaranNames = [
    'Legi',
    'Pahing',
    'Pon',
    'Wage',
    'Kliwon',
  ];

  static const List<String> indonesianDays = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Ahad',
  ];

  static const List<String> indonesianMonths = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static String formatIndonesianDate(DateTime dt) {
    final dayName = indonesianDays[dt.weekday - 1];
    final monthName = indonesianMonths[dt.month - 1];
    return '$dayName, ${dt.day} $monthName ${dt.year}';
  }

  static double _d2r(double d) => d * math.pi / 180.0;
  static double _r2d(double r) => r * 180.0 / math.pi;

  static double _fixHour(double a) {
    final r = a - 24.0 * (a / 24.0).floorToDouble();
    return r < 0 ? r + 24.0 : r;
  }

  static double _fixAngle(double a) {
    final r = a - 360.0 * (a / 360.0).floorToDouble();
    return r < 0 ? r + 360.0 : r;
  }

  static double _eJulianDate(int year, int month, int day, double longitude) {
    var y = year;
    var m = month;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100.0).floorToDouble();
    final b = 2 - a + (a / 4.0).floorToDouble();
    final cLong = longitude / (15.0 * 24.0);
    return (365.25 * (y + 4716)).floorToDouble() -
        2451545.0 +
        (30.6001 * (m + 1)).floorToDouble() +
        day +
        b -
        1524.5 -
        cLong;
  }

  static double _equationOfTime(double ejd) {
    final g = _fixAngle(357.529 + 0.98560028 * ejd);
    final q = _fixAngle(280.459 + 0.98564736 * ejd);
    final l = _fixAngle(q + 1.915 * math.sin(_d2r(g)) + 0.020 * math.sin(_d2r(2 * g)));
    final e = 23.439 - 0.00000036 * ejd;
    final ra = _r2d(math.atan2(math.cos(_d2r(e)) * math.sin(_d2r(l)), math.cos(_d2r(l)))) / 15.0;
    return q / 15.0 - _fixHour(ra);
  }

  static double _sunDeclination(double ejd) {
    final g = _fixAngle(357.529 + 0.98560028 * ejd);
    final q = _fixAngle(280.459 + 0.98564736 * ejd);
    final l = _fixAngle(q + 1.915 * math.sin(_d2r(g)) + 0.020 * math.sin(_d2r(2 * g)));
    final e = 23.439 - 0.00000036 * ejd;
    return _r2d(math.asin(math.sin(_d2r(e)) * math.sin(_d2r(l))));
  }

  static double _hourAngle(double alfa, double decl, double lat) {
    final cosVal = (-math.sin(_d2r(alfa)) - math.sin(_d2r(lat)) * math.sin(_d2r(decl))) /
        (math.cos(_d2r(lat)) * math.cos(_d2r(decl)));
    final clamped = cosVal.clamp(-1.0, 1.0);
    return _r2d(math.acos(clamped) / 15.0);
  }

  /// Menghitung 7 jadwal waktu sholat harian (mengikuti ESP32 PRayer.cpp / standar Kemenag RI).
  static List<PrayerEntry> calculate({
    required DateTime date,
    required double latitude,
    required double longitude,
    double altitude = 10.0,
    double timezone = 7.0,
    int ihyati = 2,
    int imsakOffsetMinutes = 10,
    bool useFixedJumat = false,
    int fixedJumatHour = 11,
    int fixedJumatMinute = 50,
    int kSubuh = 0,
    int kDzuhur = 0,
    int kAshar = 0,
    int kMaghrib = 0,
    int kIsya = 0,
    DateTime? nowOverride,
  }) {
    final ejd = _eJulianDate(date.year, date.month, date.day, longitude);
    final decl = _sunDeclination(ejd);
    final eqt = _equationOfTime(ejd);
    final baseTime = _fixHour(12.0 + timezone - (longitude / 15.0) - eqt);

    var dzuhur = baseTime + (ihyati + kDzuhur) / 60.0;
    final isFridayFixed = useFixedJumat && date.weekday == DateTime.friday;
    if (isFridayFixed) {
      dzuhur = (fixedJumatHour.clamp(0, 23) + fixedJumatMinute.clamp(0, 59) / 60.0);
    }

    final alfaAshar = _r2d(-math.atan(1.0 / (1.0 + math.tan(_d2r((latitude - decl).abs())))));
    final ashar = baseTime + _hourAngle(alfaAshar, decl, latitude) + (ihyati + kAshar) / 60.0;

    final alfaMaghrib = 0.8333 + 0.0347 * math.sqrt(math.max(0.0, altitude));
    final haMaghrib = _hourAngle(alfaMaghrib, decl, latitude);
    final maghrib = baseTime + haMaghrib + (ihyati + kMaghrib) / 60.0;
    final terbit = baseTime - haMaghrib - (ihyati / 60.0);

    final isya = baseTime + _hourAngle(18.0, decl, latitude) + (ihyati + kIsya) / 60.0;
    final subuh = baseTime - _hourAngle(20.0, decl, latitude) + (ihyati + kSubuh) / 60.0;
    final imsak = subuh - (imsakOffsetMinutes.clamp(5, 30)) / 60.0;

    final now = nowOverride ?? DateTime.now();
    final targetDay = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);
    final dayCompare = targetDay.compareTo(today);
    final nowMinutes = now.hour * 60 + now.minute;

    final rawItems = <(String, double, bool)>[
      ('Imsak', imsak, false),
      ('Subuh', subuh, true),
      ('Terbit', terbit, false),
      (date.weekday == DateTime.friday ? "Jum'at" : 'Dzuhur', dzuhur, true),
      ('Ashar', ashar, true),
      ('Maghrib', maghrib, true),
      ('Isya', isya, true),
    ];

    return rawItems.map((item) {
      final fixed = _fixHour(item.$2);
      final h = fixed.floor() % 24;
      final m = ((fixed - fixed.floor()) * 60.0).floor() % 60;
      final itemMinutes = h * 60 + m;

      PrayerStatus status;
      if (dayCompare < 0) {
        status = PrayerStatus.sudahLewat;
      } else if (dayCompare > 0) {
        status = PrayerStatus.belumTiba;
      } else {
        final diff = nowMinutes - itemMinutes;
        if (diff >= 0 && diff < 30) {
          status = PrayerStatus.sedangMasuk;
        } else if (diff >= 30) {
          status = PrayerStatus.sudahLewat;
        } else {
          status = PrayerStatus.belumTiba;
        }
      }

      return PrayerEntry(
        name: item.$1,
        hourDecimal: fixed,
        hour: h,
        minute: m,
        status: status,
        isMajor: item.$3,
      );
    }).toList();
  }

  static NextPrayerCountdown getNextPrayer({
    required DateTime now,
    required double latitude,
    required double longitude,
    double altitude = 10.0,
    double timezone = 7.0,
    int ihyati = 2,
    int imsakOffsetMinutes = 10,
    bool useFixedJumat = false,
    int fixedJumatHour = 11,
    int fixedJumatMinute = 50,
    int kSubuh = 0,
    int kDzuhur = 0,
    int kAshar = 0,
    int kMaghrib = 0,
    int kIsya = 0,
  }) {
    final todayList = calculate(
      date: now,
      latitude: latitude,
      longitude: longitude,
      altitude: altitude,
      timezone: timezone,
      ihyati: ihyati,
      imsakOffsetMinutes: imsakOffsetMinutes,
      useFixedJumat: useFixedJumat,
      fixedJumatHour: fixedJumatHour,
      fixedJumatMinute: fixedJumatMinute,
      kSubuh: kSubuh,
      kDzuhur: kDzuhur,
      kAshar: kAshar,
      kMaghrib: kMaghrib,
      kIsya: kIsya,
      nowOverride: now,
    );

    for (final p in todayList) {
      if (!p.isMajor && p.name != 'Imsak') continue;
      final pTime = DateTime(now.year, now.month, now.day, p.hour, p.minute);
      if (pTime.isAfter(now)) {
        return NextPrayerCountdown(
          name: p.name,
          formattedTime: p.formattedTime,
          remaining: pTime.difference(now),
          isTomorrow: false,
        );
      }
    }

    final tomorrow = now.add(const Duration(days: 1));
    final tomorrowList = calculate(
      date: tomorrow,
      latitude: latitude,
      longitude: longitude,
      altitude: altitude,
      timezone: timezone,
      ihyati: ihyati,
      kSubuh: kSubuh,
      kDzuhur: kDzuhur,
      kAshar: kAshar,
      kMaghrib: kMaghrib,
      kIsya: kIsya,
      nowOverride: now,
    );
    final imsakTomorrow = tomorrowList.first;
    final nextTime = DateTime(
      tomorrow.year,
      tomorrow.month,
      tomorrow.day,
      imsakTomorrow.hour,
      imsakTomorrow.minute,
    );
    return NextPrayerCountdown(
      name: '${imsakTomorrow.name} (Besok)',
      formattedTime: imsakTomorrow.formattedTime,
      remaining: nextTime.difference(now),
      isTomorrow: true,
    );
  }

  /// Konversi tanggal Hijriah metode Kuwaiti disertai nama hari pasaran Jawa.
  static HijriDateInfo gregorianToHijri(DateTime date, {int koreksi = 0}) {
    var d = date.day;
    var m = date.month;
    var y = date.year;

    if (m < 3) {
      y -= 1;
      m += 12;
    }

    var a = (y / 100.0).floor();
    var b = 2 - a + (a / 4.0).floor();
    if (y < 1583) b = 0;
    if (y == 1582) {
      if (m > 10) b = -10;
      if (m == 10) {
        b = 0;
        if (d > 4) b = -10;
      }
    }

    final jd = (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        d +
        b -
        1524 +
        koreksi;

    // Pasaran Jawa berdasarkan tanggal Masehi sipil (terkalibrasi 17 Agt 1945 = Jum'at Legi)
    final jdSipil = jd - koreksi;
    final pasaranIdx = ((jdSipil % 5) + 5) % 5;

    final l = jd - 1948440 + 10632;
    final n = ((l - 1) / 10631).floor();
    final l2 = l - 10631 * n + 354;
    final j = (((10985 - l2) / 5316).floor()) * (((50 * l2) / 17719).floor()) +
        ((l2 / 5670).floor()) * (((43 * l2) / 15238).floor());
    final l3 = l2 -
        (((30 - j) / 15).floor()) * (((17719 * j) / 50).floor()) -
        ((j / 16).floor()) * (((15238 * j) / 43).floor()) +
        29;
    final hMonth = ((24 * l3) / 709).floor().clamp(1, 12);
    final hDay = l3 - ((709 * hMonth) / 24).floor();
    final hYear = 30 * n + j - 30;

    return HijriDateInfo(
      day: hDay,
      month: hMonth,
      year: hYear,
      monthName: hijriMonths[hMonth - 1],
      pasaran: pasaranNames[pasaranIdx],
    );
  }

  /// Sudut arah azimuth searah jarum jam dari Utara (0..360 derajat) menuju Ka'bah.
  static double calculateQiblaBearing(double latitude, double longitude) {
    final lat1 = _d2r(latitude);
    final lat2 = _d2r(_kaabaLat);
    final dLon = _d2r(_kaabaLon - longitude);
    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    return (_r2d(math.atan2(y, x)) + 360.0) % 360.0;
  }

  /// Jarak lingkaran besar (dalam kilometer) dari koordinat pengguna menuju Ka'bah.
  static double calculateDistanceToKaabaKm(double latitude, double longitude) {
    const earthRadiusKm = 6371.0;
    final dLat = _d2r(_kaabaLat - latitude);
    final dLon = _d2r(_kaabaLon - longitude);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_d2r(latitude)) *
            math.cos(_d2r(_kaabaLat)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  /// Menghitung jarak lingkaran besar (km) antara dua koordinat GPS untuk deteksi perpindahan lokasi.
  static double distanceKm(double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusKm = 6371.0;
    final dLat = _d2r(lat2 - lat1);
    final dLon = _d2r(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_d2r(lat1)) * math.cos(_d2r(lat2)) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return earthRadiusKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  /// Mendeteksi zona waktu resmi Indonesia (WIB UTC+7, WITA UTC+8, WIT UTC+9) secara luring dari GPS.
  static ({double offset, String label}) detectIndonesiaTimezone(
    double longitude, [
    double latitude = 0.0,
  ]) {
    if (longitude >= 125.0) return (offset: 9.0, label: 'WIT (UTC+9)');
    if (longitude >= 114.6 || (latitude <= -7.9 && longitude >= 114.43)) {
      return (offset: 8.0, label: 'WITA (UTC+8)');
    }
    return (offset: 7.0, label: 'WIB (UTC+7)');
  }

  /// Mencari kota referensi Indonesia terdekat secara luring bila Geocoder tidak tersedia.
  static String nearestIndonesianCity(double lat, double lon) {
    const anchors = <(String, double, double)>[
      ('Banda Aceh', 5.55, 95.32),
      ('Medan', 3.59, 98.67),
      ('Padang', -0.95, 100.35),
      ('Pekanbaru', 0.51, 101.45),
      ('Palembang', -2.99, 104.76),
      ('Bandar Lampung', -5.45, 105.27),
      ('Jakarta', -6.20, 106.85),
      ('Bandung', -6.91, 107.61),
      ('Semarang', -6.97, 110.42),
      ('Yogyakarta', -7.80, 110.36),
      ('Surabaya', -7.25, 112.75),
      ('Malang', -7.98, 112.63),
      ('Denpasar', -8.65, 115.22),
      ('Pontianak', -0.02, 109.34),
      ('Banjarmasin', -3.32, 114.59),
      ('Samarinda', -0.50, 117.15),
      ('Makassar', -5.14, 119.41),
      ('Manado', 1.48, 124.84),
      ('Ambon', -3.70, 128.18),
      ('Jayapura', -2.53, 140.72),
    ];
    var bestCity = anchors.first.$1;
    var bestDist = double.infinity;
    for (final c in anchors) {
      final d = distanceKm(lat, lon, c.$2, c.$3);
      if (d < bestDist) {
        bestDist = d;
        bestCity = c.$1;
      }
    }
    return bestDist <= 120.0 ? 'Sekitar $bestCity' : '${lat.toStringAsFixed(2)}, ${lon.toStringAsFixed(2)}';
  }

  /// Menghitung info hari Jum'at terdekat (hari ini bila Jum'at, atau Jum'at mendatang) beserta pasarannya.
  static UpcomingJumatInfo nextJumatInfo(DateTime date, {int koreksi = 0}) {
    final daysUntil = (DateTime.friday - date.weekday + 7) % 7;
    final baseDay = DateTime(date.year, date.month, date.day);
    final targetDate = baseDay.add(Duration(days: daysUntil));
    final hijri = gregorianToHijri(targetDate, koreksi: koreksi);
    final idx = pasaranNames.indexOf(hijri.pasaran);
    return UpcomingJumatInfo(
      targetDate: targetDate,
      daysUntil: daysUntil,
      hijri: hijri,
      pasaranIndex: idx < 0 ? 0 : idx,
    );
  }
}

/// Informasi terstruktur Jum'at berjalan atau Jum'at yang akan datang lengkap dengan Pasaran Jawa.
class UpcomingJumatInfo {
  final DateTime targetDate;
  final int daysUntil;
  final HijriDateInfo hijri;
  final int pasaranIndex;

  const UpcomingJumatInfo({
    required this.targetDate,
    required this.daysUntil,
    required this.hijri,
    required this.pasaranIndex,
  });

  String get pasaranName => PrayerCalculator.pasaranNames[pasaranIndex.clamp(0, 4)];
  String get jsonKey => 'jumat_${pasaranName.toLowerCase()}';
  String get titleText => "Jum'at $pasaranName";
  String get formattedDate =>
      '${targetDate.day} ${PrayerCalculator.indonesianMonths[targetDate.month - 1]} ${targetDate.year}';
  String get timingLabel {
    if (daysUntil == 0) return "Hari Ini Jum'at";
    if (daysUntil == 1) return "Besok Jum'at";
    return '$daysUntil Hari Lagi';
  }
}
