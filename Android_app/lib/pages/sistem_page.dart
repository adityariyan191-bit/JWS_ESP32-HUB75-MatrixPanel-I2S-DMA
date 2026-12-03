import 'package:flutter/material.dart';

import '../services/jws_protocol.dart';
import '../state/auth_controller.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';
import 'sistem_subpages.dart';

/// Halaman hub ikon pengaturan sistem, jaringan controller, dan hardware teknisi.
class SistemPage extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;

  const SistemPage({super.key, required this.jws, required this.auth});

  @override
  State<SistemPage> createState() => _SistemPageState();
}

class _SistemPageState extends State<SistemPage> {
  @override
  void initState() {
    super.initState();
    if (widget.jws.canSync && widget.auth.canManageSystem) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.jws.syncAll());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.auth.canManageSystem) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.admin_panel_settings_outlined,
                size: 52,
                color: context.statusColors.warning,
              ),
              const SizedBox(height: 12),
              const Text(
                'Pengaturan sistem & hardware hanya dapat diubah oleh Admin atau Manager.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final s = widget.jws.settings;
        final info = widget.jws.deviceInfo;
        final status = context.statusColors;
        final namaMasjid = (s.messages['n_masjid'] ?? '').trim().isNotEmpty
            ? s.messages['n_masjid']!
            : JwsProtocol.defaultMasjidName;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: 'Ringkasan Controller ESP32',
                    subtitle:
                        'ID: ${info.deviceId.isNotEmpty ? info.deviceId : "-"} • IP ${widget.jws.ipAddress}:${widget.jws.port}',
                    trailing: StatusPill(
                      label: 'Mode ${info.mode}',
                      color: info.mode == 'STA' ? status.success : AppTheme.primaryAmberDark,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        StatusPill(
                          label: 'PCB Tipe ${s.pcbConfig}',
                          color: status.info,
                          icon: Icons.memory_rounded,
                        ),
                        StatusPill(
                          label: '${s.panelWidth}x${s.panelHeight} (${s.panelCount} panel)',
                          color: status.textMuted,
                          icon: Icons.grid_view_rounded,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  MenuIkonGrid(
                    items: [
                      MenuIkonItem(
                        ikon: Icons.mosque_rounded,
                        judul: 'Identitas & Cloud',
                        subjudul: 'Ubah nama masjid & URL Portal sinkronisasi',
                        lencana: namaMasjid,
                        warnaAksen: AppTheme.primaryAmberDark,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Identitas Masjid & Cloud',
                          builder: (_) => SubHalamanIdentitasCloud(
                            jws: widget.jws,
                            auth: widget.auth,
                          ),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.router_rounded,
                        judul: 'Hotspot & Router WiFi',
                        subjudul: 'Atur SSID Hotspot JWS & sambung router masjid',
                        lencana: 'Mode ${info.mode} -> ${info.nextBootMode}',
                        warnaAksen: status.info,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Hotspot AP & Router WiFi',
                          builder: (_) => SubHalamanWifiHotspotRouter(
                            jws: widget.jws,
                            auth: widget.auth,
                          ),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.radar_rounded,
                        judul: 'Cari & Cadangkan Config',
                        subjudul: 'Scan jws.local, ekspor & unggah file JSON',
                        lencana: widget.jws.ipAddress,
                        warnaAksen: status.success,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Cari & Cadangkan Config',
                          builder: (_) => SubHalamanCariCadangkan(
                            jws: widget.jws,
                            auth: widget.auth,
                          ),
                        ),
                      ),
                      MenuIkonItem(
                        ikon: Icons.engineering_rounded,
                        judul: 'Hardware & Panel',
                        subjudul: 'Tipe PCB, Pinout GPIO & ukuran HUB75',
                        lencana: 'Khusus Teknisi',
                        warnaAksen: status.warning,
                        onTap: () => bukaSubHalaman(
                          context,
                          judul: 'Hardware & Panel (Teknisi)',
                          builder: (_) => SubHalamanHardwarePanel(
                            jws: widget.jws,
                            auth: widget.auth,
                          ),
                        ),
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
