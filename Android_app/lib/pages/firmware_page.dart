import 'package:flutter/material.dart';

import '../state/auth_controller.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';
import 'firmware_subpages.dart';

/// Halaman hub ikon alur aman 3 langkah pembaruan firmware kapsul (.jwspkg) & diagnostik.
class FirmwarePage extends StatelessWidget {
  final JwsController jws;
  final AuthController auth;
  final VoidCallback? onOpenAppUpdatePage;
  final VoidCallback? onOpenWifiPage;
  final VoidCallback? onOpenActivationPage;

  const FirmwarePage({
    super.key,
    required this.jws,
    required this.auth,
    this.onOpenAppUpdatePage,
    this.onOpenWifiPage,
    this.onOpenActivationPage,
  });

  @override
  Widget build(BuildContext context) {
    if (!auth.canManageSystem) {
      return pesanTolakAksesFirmware(context);
    }

    return ListenableBuilder(
      listenable: jws,
      builder: (builderCtx, _) {
        final info = jws.deviceInfo;
        final status = builderCtx.statusColors;
        final terhubung = jws.isConnected && jws.isDataLoaded;
        final teraktivasi = terhubung && info.isLicensed;

        final step1Done = jws.hasValidFirmwareCapsule;
        final step2Done = teraktivasi;
        final pcbSesuai = !step1Done || !step2Done || jws.isCachedFirmwareCompatibleWithDevice();
        final cachedCode = jws.cachedFirmwareVersionCode;
        final isSameVersion =
            step1Done && step2Done && cachedCode != null && cachedCode == info.versionCode;
        final isOlderVersion =
            step1Done && step2Done && cachedCode != null && cachedCode < info.versionCode;
        final canFlashNow =
            step1Done && step2Done && pcbSesuai && !isSameVersion && !isOlderVersion;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: 'Alur Aman Update Firmware JWS',
                    subtitle:
                        'Kapsul terenkripsi JWSPKG01 diunduh saat online ke brankas privat aplikasi, lalu dipasang offline ke perangkat.',
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        StatusPill(
                          label: '1. Unduh Paket',
                          color: step1Done ? status.success : AppTheme.primaryAmberDark,
                          icon: step1Done
                              ? Icons.check_circle_rounded
                              : Icons.cloud_download_rounded,
                        ),
                        StatusPill(
                          label: '2. WiFi & Lisensi',
                          color: step2Done ? status.success : status.warning,
                          icon: step2Done ? Icons.verified_user_rounded : Icons.wifi_rounded,
                        ),
                        StatusPill(
                          label: '3. Pasang ke ESP32',
                          color: isSameVersion
                              ? status.success
                              : (canFlashNow ? status.info : status.textMuted),
                          icon: isSameVersion
                              ? Icons.verified_rounded
                              : Icons.system_update_rounded,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  MenuIkonGrid(
                    items: [
                      MenuIkonItem(
                        ikon: Icons.cloud_download_rounded,
                        judul: '1. Unduh Firmware',
                        subjudul: 'Ambil kapsul JWSPKG01 dari Portal saat online',
                        lencana: step1Done
                            ? 'Brankas: ${jws.cachedFirmwareVersion ?? "-"}'
                            : 'Belum Diunduh',
                        warnaAksen: step1Done ? status.success : AppTheme.primaryAmberDark,
                        onTap: () => bukaSubHalaman(
                          builderCtx,
                          judul: 'Langkah 1: Unduh Firmware',
                          builder: (_) => SubHalamanLangkah1Unduh(
                            jws: jws,
                            auth: auth,
                            onOpenAppUpdatePage: onOpenAppUpdatePage,
                          ),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.wifi_rounded,
                        judul: '2. WiFi & Lisensi',
                        subjudul: 'Pastikan ponsel terhubung JWS & berlisensi aktif',
                        lencana: teraktivasi
                            ? 'Aktif (${info.licenseTier})'
                            : (terhubung ? 'Butuh Aktivasi' : 'Belum Terhubung'),
                        warnaAksen: teraktivasi ? status.success : status.warning,
                        onTap: () => bukaSubHalaman(
                          builderCtx,
                          judul: 'Langkah 2: WiFi & Lisensi',
                          builder: (_) => SubHalamanLangkah2Koneksi(
                            jws: jws,
                            auth: auth,
                            onOpenWifiPage: onOpenWifiPage,
                            onOpenActivationPage: onOpenActivationPage,
                          ),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.system_update_rounded,
                        judul: '3. Pasang ke ESP32',
                        subjudul: 'Kirim kapsul terenkripsi dari brankas ke panel',
                        lencana: isSameVersion
                            ? 'Sudah Terbaru'
                            : (canFlashNow ? 'Siap Dipasang' : 'Terkunci'),
                        warnaAksen: isSameVersion
                            ? status.success
                            : (canFlashNow ? status.info : status.textMuted),
                        onTap: () => bukaSubHalaman(
                          builderCtx,
                          judul: 'Langkah 3: Pasang ke ESP32',
                          builder: (_) => SubHalamanLangkah3Pasang(
                            jws: jws,
                            auth: auth,
                          ),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.monitor_heart_rounded,
                        judul: '4. Diagnostik & Cloud',
                        subjudul: 'Info memori ESP32 & Auto-OTA via router STA',
                        lencana: teraktivasi
                            ? (info.staConnected ? 'Router STA Aktif' : 'Offline (Mode AP)')
                            : 'Butuh Koneksi Aktif',
                        warnaAksen: status.info,
                        onTap: teraktivasi
                            ? () => bukaSubHalaman(
                                  builderCtx,
                                  judul: 'Diagnostik & Cloud OTA',
                                  builder: (_) => SubHalamanDiagnostikCloudOta(
                                    jws: jws,
                                    auth: auth,
                                  ),
                                )
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
