/// Katalog struktur folder (`01..13`) dan daftar berkas MP3 DFPlayer sesuai isi `MP3/MP3 JWS`.
class InfoFolderMp3 {
  final int kode;
  final String nama;
  final String ringkas;
  final int jumlahTrack;

  const InfoFolderMp3({
    required this.kode,
    required this.nama,
    required this.ringkas,
    required this.jumlahTrack,
  });

  String get kodeLabel => kode == 0 ? 'Root' : 'F${kode.toString().padLeft(2, '0')}';
  String get labelPilihan =>
      kode == 0 ? '00 - Mode Root/Datar (Tanpa Folder)' : '${kode.toString().padLeft(2, '0')} - $nama';
}

const List<InfoFolderMp3> daftarFolderMp3Jws = [
  InfoFolderMp3(kode: 0, nama: 'Mode Root / Datar (SD Lama)', ringkas: 'Root', jumlahTrack: 255),
  InfoFolderMp3(kode: 1, nama: 'Misyari Rasyid (114 Surat)', ringkas: 'Misyari R.', jumlahTrack: 114),
  InfoFolderMp3(kode: 2, nama: 'Abdullaah Basfar (114 Surat)', ringkas: 'A. Basfar', jumlahTrack: 114),
  InfoFolderMp3(kode: 3, nama: 'Shalah Bukhatir (114 Surat)', ringkas: 'S. Bukhatir', jumlahTrack: 114),
  InfoFolderMp3(kode: 4, nama: 'Ahmad Misbahi (114 Surat)', ringkas: 'A. Misbahi', jumlahTrack: 114),
  InfoFolderMp3(kode: 5, nama: 'Shaikh Fares Abbad (114 Surat)', ringkas: 'Fares Abbad', jumlahTrack: 114),
  InfoFolderMp3(kode: 6, nama: "Sa'ad Al-Ghamidi (114 Surat)", ringkas: 'Al-Ghamidi', jumlahTrack: 114),
  InfoFolderMp3(kode: 7, nama: 'Misyari Rasyid per Juz (30 Juz)', ringkas: 'Misyari Juz', jumlahTrack: 30),
  InfoFolderMp3(kode: 8, nama: "Sa'ad Al-Ghamidi per Juz (30 Juz)", ringkas: 'Ghamidi Juz', jumlahTrack: 30),
  InfoFolderMp3(kode: 9, nama: 'Tarhim & Sholawat Pilihan', ringkas: 'Tarhim', jumlahTrack: 20),
  InfoFolderMp3(kode: 10, nama: 'Adzan Pilihan', ringkas: 'Adzan', jumlahTrack: 7),
  InfoFolderMp3(kode: 11, nama: 'Sahur & Imsak', ringkas: 'Sahur/Imsak', jumlahTrack: 6),
  InfoFolderMp3(kode: 12, nama: 'Sholawat & Nasyid', ringkas: 'Sholawat', jumlahTrack: 33),
  InfoFolderMp3(kode: 13, nama: 'Pengingat Jam (00–23 + Tilawah)', ringkas: 'Jam', jumlahTrack: 25),
];

const List<String> _daftar114Surat = [
  'Al-Fatihah', 'Al-Baqarah', 'Ali Imran', 'An-Nisa', 'Al-Maidah', 'Al-Anam',
  'Al-Araf', 'Al-Anfal', 'At-Taubah', 'Yunus', 'Hud', 'Yusuf',
  'Ar-Rad', 'Ibrahim', 'Al-Hijr', 'An-Nahl', 'Al-Isra', 'Al-Kahfi',
  'Maryam', 'Thaha', 'Al-Anbiya', 'Al-Hajj', 'Al-Muminun', 'An-Nur',
  'Al-Furqan', 'Asy-Syuara', 'An-Naml', 'Al-Qashash', 'Al-Ankabut', 'Ar-Rum',
  'Luqman', 'As-Sajdah', 'Al-Ahzab', 'Saba', 'Fathir', 'Yasin',
  'Ash-Shaffat', 'Shad', 'Az-Zumar', 'Al-Ghafir', 'Fushshilat', 'Asy-Syura',
  'Az-Zukhruf', 'Ad-Dukhan', 'Al-Jatsiyah', 'Al-Ahqaf', 'Muhammad', 'Al-Fath',
  'Al-Hujurat', 'Qaf', 'Adz-Dzariyat', 'Ath-Thur', 'An-Najm', 'Al-Qamar',
  'Ar-Rahman', 'Al-Waqiah', 'Al-Hadid', 'Al-Mujadilah', 'Al-Hasyr', 'Al-Mumtahanah',
  'Ash-Shaff', 'Al-Jumuah', 'Al-Munafiqun', 'At-Taghabun', 'Ath-Thalaq', 'At-Tahrim',
  'Al-Mulk', 'Al-Qalam', 'Al-Haqqah', 'Al-Maarij', 'Nuh', 'Al-Jinn',
  'Al-Muzzammil', 'Al-Muddatstsir', 'Al-Qiyamah', 'Al-Insan', 'Al-Mursalat', 'An-Naba',
  'An-Naziat', 'Abasa', 'At-Takwir', 'Al-Infithar', 'Al-Muthaffifin', 'Al-Insyiqaq',
  'Al-Buruj', 'Ath-Thariq', 'Al-Ala', 'Al-Ghasyiyah', 'Al-Fajr', 'Al-Balad',
  'Asy-Syams', 'Al-Lail', 'Adh-Dhuha', 'Asy-Syarh', 'At-Tin', 'Al-Alaq',
  'Al-Qadr', 'Al-Bayyinah', 'Az-Zalzalah', 'Al-Adiyat', 'Al-Qariah', 'At-Takatsur',
  'Al-Ashr', 'Al-Humazah', 'Al-Fil', 'Quraisy', 'Al-Maun', 'Al-Kautsar',
  'Al-Kafirun', 'An-Nashr', 'Al-Masad', 'Al-Ikhlash', 'Al-Falaq', 'An-Nas',
];

const List<String> _folder09Tarhim = [
  'Tarhim',
  'Tarhim Subuh Klasik H',
  "Sholawat Tarhim - Mu'min Aenul Mubarok",
  'Tarhim Subuh Merdu',
  "Syi'ir Gus Dur (Tanpo Waton)",
  'Tombo Ati',
  'Lir Ilir',
  "Sholawat Al-I'tirof",
  'Sholawat Munjiyat (Haqi)',
  'Sholawat Syifa / Tibbil Qulub (Haqi)',
  'Sholawat Badar',
  'Sholawat Nariyah (Haqi)',
  'Allah Allah Aghisna',
  'Roqqot Aina - Nissa Sabyan',
  'Sholawat Darbul Huda',
  'Allahummarhamna Bil Quran',
  'Ya Robbi Bil Mustofa (Alma)',
  'Adfaita',
  'Allahul Kaafi',
  'Syaikhona - Nissa Sabyan',
];

const List<String> _folder10Adzan = [
  'Adzan Subuh',
  'Adzan Shubuh - Misyari Rasyid',
  'Adzan Masjid Al-Haram',
  'Adzan - Misyari Rasyid',
  'Adzan - Ahmad Nafees',
  'Adzan - Muhammad Taha Bajunaid',
  'Adzan Bosnia',
];

const List<String> _folder11SahurImsak = [
  'SAHUR 1',
  'SAHUR 2',
  'SAHUR 3',
  'IMSAK 1',
  'IMSAK 2',
  'IMSAK 3',
];

const List<String> _folder12Sholawat = [
  'Allah Allah Aghisna',
  'Allahul Kaafi - Fitriana ft. Nissa Sabyan',
  'Sholawat Badar',
  'Roqqot Aina - Nissa Sabyan',
  'Adfaita - Ai Khodijah',
  'Allahummarhamna Bil Quran',
  'Ya Robbi Bil Mustofa - Alma',
  'Sholawat Darbul Huda',
  'Sholawat Nariyah Merdu - Haqi',
  'Bil Qurani Saamdhi',
  'Ya Asyiqol - Nissa Sabyan',
  'Qomarun - Nissa Sabyan',
  'Ana Uhibbuka Fillah - Nissa Sabyan',
  'Ahmad Ya Habibi - Nissa Sabyan',
  'Atouna El Toufoule - Nissa Sabyan',
  'Deen Assalam - Nissa Sabyan',
  'Law Kana Bainanal Habib - Nissa Sabyan',
  'Rohman Ya Rohman - Nissa Sabyan',
  'Ya Habibal Qolbi - Nissa Sabyan',
  'Ya Thoybah - Nissa Sabyan',
  'Syukron Lillah - Sabyan',
  'Syaikhona - Nissa Sabyan',
  'Nurul Huda Wafana - Fitriana Kamila',
  'Bismillah Tawassalna Billah - Elfour',
  "Sholawat Al-I'tirof",
  'Sholawat Munjiyat - Haqi',
  'Innal Habibal Musthofa',
  'Jamalukum - Fitriana Kamila',
  'Sholawat Syifa / Tibbil Qulub - Haqi',
  'Assalamualaika',
  'Wana Bein Eideik - Nissa Sabyan',
  'Muhammad Ibn Abdillah - Dewi Hajar ft. Defi',
  'Mauju Qolbi',
];

const List<String> _folder13Jam = [
  'Jam 12 Malam',
  'Jam 1 Malam',
  'Jam 2 Malam',
  'Jam 3 Malam',
  'Jam 4 Pagi',
  'Jam 5 Pagi',
  'Jam 6 Pagi',
  'Jam 7 Pagi',
  'Jam 8 Pagi',
  'Jam 9 Pagi',
  'Jam 10 Pagi',
  'Jam 11 Siang',
  'Jam 12 Siang',
  'Jam 1 Siang',
  'Jam 2 Siang',
  'Jam 3 Sore',
  'Jam 4 Sore',
  'Jam 5 Sore',
  'Jam 6 Sore',
  'Jam 7 Malam',
  'Jam 8 Malam',
  'Jam 9 Malam',
  'Jam 10 Malam',
  'Jam 11 Malam',
  'Jam 11 Malam (Tilawatil Quran Muamar ZA)',
];

/// Mengambil metadata folder (`0..13`); folder kustom `14..99` tetap didukung dengan fallback generik.
InfoFolderMp3 infoFolderMp3(int folder) {
  final f = folder.clamp(0, 99);
  for (final item in daftarFolderMp3Jws) {
    if (item.kode == f) return item;
  }
  return InfoFolderMp3(
    kode: f,
    nama: 'Folder SD ${f.toString().padLeft(2, '0')}',
    ringkas: 'F${f.toString().padLeft(2, '0')}',
    jumlahTrack: 255,
  );
}

/// Mengambil jumlah maksimal track yang valid pada [folder] agar dropdown tetap sesuai isi SD card.
int batasTrackFolder(int folder, {int currentTrack = 1}) {
  final dasar = infoFolderMp3(folder).jumlahTrack;
  return currentTrack > dasar ? currentTrack.clamp(1, 255) : dasar;
}

/// Mengambil nama bersih track tanpa prefiks angka berdasarkan [folder] dan nomor [track].
String namaTrackMp3(int folder, int track) {
  final f = folder.clamp(0, 99);
  final t = track.clamp(1, 255);
  if (f >= 1 && f <= 6 && t <= _daftar114Surat.length) {
    return 'Surat ${_daftar114Surat[t - 1]}';
  }
  if (f == 7 && t <= 30) {
    return 'Al-Quran Juz ${t.toString().padLeft(2, '0')} (Misyari R.)';
  }
  if (f == 8 && t <= 30) {
    return "Juz ${t.toString().padLeft(2, '0')} — Sa'ad Al-Ghamidi";
  }
  if (f == 9 && t <= _folder09Tarhim.length) return _folder09Tarhim[t - 1];
  if (f == 10 && t <= _folder10Adzan.length) return _folder10Adzan[t - 1];
  if (f == 11 && t <= _folder11SahurImsak.length) return _folder11SahurImsak[t - 1];
  if (f == 12 && t <= _folder12Sholawat.length) return _folder12Sholawat[t - 1];
  if (f == 13 && t <= _folder13Jam.length) return _folder13Jam[t - 1];
  if (f == 0) {
    return switch (t) {
      1 => 'Qori / Track Utama',
      2 => 'Tarkhim',
      3 => 'Adzan',
      4 => 'Iqomah',
      5 => 'Pengingat Imsak / Sahur',
      _ => 'Track Audio $t',
    };
  }
  return 'Track Audio $t';
}

/// Label track untuk dropdown dalam satu folder terpilih (contoh: `003 - Adzan Masjid Al-Haram`).
String labelTrackDiFolder(int folder, int track) {
  final t = track.clamp(1, 255);
  return '${t.toString().padLeft(3, '0')} - ${namaTrackMp3(folder, t)}';
}

/// Label lengkap ringkas beserta kode folder (contoh: `F10#003 • Adzan Masjid Al-Haram`).
String labelFolderDanTrack(int folder, int track) {
  final f = folder.clamp(0, 99);
  final t = track.clamp(1, 255);
  final pfx = f == 0 ? 'Root#${t.toString().padLeft(3, '0')}' : 'F${f.toString().padLeft(2, '0')}#${t.toString().padLeft(3, '0')}';
  return '$pfx • ${namaTrackMp3(f, t)}';
}
