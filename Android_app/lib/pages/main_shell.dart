import 'package:flutter/material.dart';

import '../state/auth_controller.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'alarm_page.dart';
import 'aktivasi_page.dart';
import 'app_update_page.dart';
import 'audio_page.dart';
import 'auth_pages.dart';
import 'dashboard_page.dart';
import 'firmware_page.dart';
import 'iqomah_page.dart';
import 'pesan_page.dart';
import 'sistem_page.dart';
import 'waktu_page.dart';
import 'wifi_page.dart';

class _NavItem {
  final int id;
  final String title;
  final String shortLabel;
  final IconData icon;
  final bool adminOnly;
  final bool systemRoleOnly;
  final bool primaryNav;

  const _NavItem({
    required this.id,
    required this.title,
    String? shortLabel,
    required this.icon,
    this.adminOnly = false,
    this.systemRoleOnly = false,
    this.primaryNav = false,
  }) : shortLabel = shortLabel ?? title;
}

class MainShell extends StatefulWidget {
  final AuthController auth;
  final JwsController jws;

  const MainShell({super.key, required this.auth, required this.jws});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.jws.refreshConnectionOnResume();
    }
  }

  static const List<_NavItem> _allItems = [
    _NavItem(
      id: 0,
      title: 'Dashboard',
      shortLabel: 'Beranda',
      icon: Icons.dashboard_rounded,
      primaryNav: true,
    ),
    _NavItem(
      id: 2,
      title: 'Jadwal Shalat',
      shortLabel: 'Jadwal',
      icon: Icons.schedule_rounded,
      primaryNav: true,
    ),
    _NavItem(
      id: 4,
      title: 'Pesan Berjalan',
      shortLabel: 'Pesan',
      icon: Icons.campaign_rounded,
      primaryNav: true,
    ),
    _NavItem(
      id: 5,
      title: 'Audio & MP3',
      shortLabel: 'Audio',
      icon: Icons.music_note_rounded,
      primaryNav: true,
    ),
    _NavItem(
      id: 1,
      title: 'Koneksi WiFi',
      shortLabel: 'WiFi',
      icon: Icons.wifi_rounded,
      primaryNav: true,
    ),
    _NavItem(id: 11, title: 'Aktivasi Lisensi', shortLabel: 'Aktivasi', icon: Icons.verified_user_rounded),
    _NavItem(id: 3, title: 'Durasi Iqomah', icon: Icons.timer_outlined),
    _NavItem(id: 6, title: 'Alarm & Jadwal', icon: Icons.alarm_rounded),
    _NavItem(id: 7, title: 'Pengaturan Sistem', icon: Icons.settings_rounded, systemRoleOnly: true),
    _NavItem(
      id: 8,
      title: 'Update Firmware JWS',
      shortLabel: 'Firmware',
      icon: Icons.system_update_rounded,
      systemRoleOnly: true,
    ),
    _NavItem(id: 9, title: 'Kelola Akun', icon: Icons.manage_accounts_rounded, adminOnly: true),
    _NavItem(
      id: 10,
      title: 'Update Aplikasi OTA',
      shortLabel: 'Update',
      icon: Icons.system_update_alt_rounded,
    ),
  ];

  int _activeId = 1;
  bool _prevButuhAktivasi = false;
  bool _prevTeraktivasi = false;
  String? _pesanInitialSlotKey;
  int _pesanFocusSeq = 0;

  void _navigateTo(int id) {
    setState(() => _activeId = id);
  }

  void _openPesanSlot(String slotKey) {
    setState(() {
      _pesanInitialSlotKey = slotKey;
      _pesanFocusSeq++;
      _activeId = 4;
    });
  }

  Widget _buildBody({required bool teraktivasi, required bool butuhAktivasi}) {
    if (_activeId == 10) return AppUpdatePage(jws: widget.jws);
    if (_activeId == 8 && widget.auth.canManageSystem) {
      return FirmwarePage(
        jws: widget.jws,
        auth: widget.auth,
        onOpenAppUpdatePage: () => _navigateTo(10),
        onOpenWifiPage: () => _navigateTo(1),
        onOpenActivationPage: butuhAktivasi ? () => _navigateTo(11) : null,
      );
    }
    if (_activeId == 1) {
      return WifiPage(
        jws: widget.jws,
        onOpenActivation: () => _navigateTo(11),
        onEnterPortal: () => _navigateTo(0),
      );
    }
    if (!teraktivasi) {
      return butuhAktivasi
          ? AktivasiPage(jws: widget.jws, onOpenWifi: () => _navigateTo(1))
          : WifiPage(
              jws: widget.jws,
              onOpenActivation: () => _navigateTo(11),
              onEnterPortal: () => _navigateTo(0),
            );
    }
    return switch (_activeId) {
      0 => DashboardPage(
          jws: widget.jws,
          onNavigate: _navigateTo,
          onEditJumatSchedule: () => _openPesanSlot('teks_jumat'),
        ),
      2 => WaktuPage(jws: widget.jws),
      3 => IqomahPage(jws: widget.jws),
      4 => PesanPage(
          jws: widget.jws,
          initialSlotKey: _pesanInitialSlotKey,
          focusSeq: _pesanFocusSeq,
        ),
      5 => AudioPage(jws: widget.jws),
      6 => AlarmPage(jws: widget.jws),
      7 => SistemPage(jws: widget.jws, auth: widget.auth),
      8 => FirmwarePage(
          jws: widget.jws,
          auth: widget.auth,
          onOpenAppUpdatePage: () => _navigateTo(10),
          onOpenWifiPage: () => _navigateTo(1),
          onOpenActivationPage: butuhAktivasi ? () => _navigateTo(11) : null,
        ),
      9 => AccountManagerPage(auth: widget.auth),
      _ => DashboardPage(
          jws: widget.jws,
          onNavigate: _navigateTo,
          onEditJumatSchedule: () => _openPesanSlot('teks_jumat'),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.auth, widget.jws]),
      builder: (context, _) {
        final user = widget.auth.currentUser;
        final terhubungPenuh = widget.jws.isConnected && widget.jws.isDataLoaded;
        final teraktivasi = terhubungPenuh && widget.jws.deviceInfo.isLicensed;
        final butuhAktivasi = terhubungPenuh && !widget.jws.deviceInfo.isLicensed;

        if (butuhAktivasi && !_prevButuhAktivasi && _activeId != 10) {
          _activeId = 11;
        } else if (teraktivasi && !_prevTeraktivasi && (_activeId == 11 || _activeId == 1)) {
          _activeId = 0;
        }
        _prevButuhAktivasi = butuhAktivasi;
        _prevTeraktivasi = teraktivasi;

        final visibleItems = _allItems.where((item) {
          if (item.id == 1 || item.id == 10) return true;
          if (item.id == 8) return widget.auth.canManageSystem;
          if (item.id == 11) return butuhAktivasi;
          if (!teraktivasi) return false;
          if (item.adminOnly && !widget.auth.isAdmin) return false;
          if (item.systemRoleOnly && !widget.auth.canManageSystem) return false;
          return true;
        }).toList();

        if (!visibleItems.any((i) => i.id == _activeId)) {
          _activeId = butuhAktivasi ? 11 : (teraktivasi ? 0 : 1);
        }

        // 5 menu utama dipindahkan dari sidebar ke navbar bawah; pra-koneksi tampilkan menu yang terbuka saja
        final bottomItems = teraktivasi
            ? visibleItems.where((i) => i.primaryNav).take(5).toList()
            : visibleItems;
        final bottomIds = bottomItems.map((i) => i.id).toSet();
        final drawerItems =
            visibleItems.where((i) => !bottomIds.contains(i.id)).toList();

        final activeBottomIdx = bottomItems.indexWhere((i) => i.id == _activeId);
        final inBottomNav = activeBottomIdx >= 0;

        final activeItem = visibleItems.firstWhere((i) => i.id == _activeId);
        final brightness = Theme.of(context).brightness;
        final connColor = widget.jws.isConnected
            ? context.statusColors.success
            : (widget.jws.isWifiConnected
                ? context.statusColors.warning
                : context.statusColors.danger);
        final connText = widget.jws.isConnected
            ? 'Online'
            : (widget.jws.isWifiConnected ? 'WiFi' : 'Offline');

        return Scaffold(
          appBar: AppBar(
            title: Text(
              activeItem.title,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: InkWell(
                  onTap: () => _navigateTo(1),
                  borderRadius: BorderRadius.circular(999),
                  child: StatusPill(
                    label: connText,
                    color: connColor,
                    icon: widget.jws.isConnected ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Ganti Tema Gelap/Terang',
                onPressed: () => widget.auth.toggleLightDark(brightness),
                icon: Icon(
                  brightness == Brightness.dark
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                ),
              ),
            ],
          ),
          drawer: Drawer(
            child: SafeArea(
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryAmber.withValues(alpha: 0.16),
                      border: Border(bottom: BorderSide(color: context.statusColors.border)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: AppTheme.primaryAmber,
                              foregroundColor: Color(0xFF0F172A),
                              child: Icon(Icons.mosque_rounded),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    user?.username ?? 'Pengguna',
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                  ),
                                  Text(
                                    user?.email ?? '',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.statusColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        StatusPill(
                          label: 'Role: ${user?.role.label ?? "-"}',
                          color: AppTheme.primaryAmberDark,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      children: [
                        if (drawerItems.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                            child: Text(
                              'Menu lanjutan terbuka setelah terhubung & aktivasi perangkat.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: context.statusColors.textMuted,
                                  ),
                            ),
                          ),
                        ...drawerItems.map((item) {
                          final selected = item.id == _activeId;
                          return ListTile(
                            selected: selected,
                            selectedTileColor: AppTheme.primaryAmber.withValues(alpha: 0.16),
                            leading: Icon(
                              item.icon,
                              color: selected ? AppTheme.primaryAmberDark : null,
                            ),
                            title: Text(
                              item.title,
                              style: TextStyle(
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                            trailing: item.id == 10 && widget.jws.hasAppUpdateAvailable
                                ? StatusPill(label: 'Baru', color: context.statusColors.success)
                                : null,
                            onTap: () {
                              Navigator.pop(context);
                              _navigateTo(item.id);
                            },
                          );
                        }),
                        const Divider(height: 16),
                        ListTile(
                          dense: true,
                          leading: Icon(Icons.logout_rounded, color: context.statusColors.danger),
                          title: Text('Keluar', style: TextStyle(color: context.statusColors.danger)),
                          onTap: () async {
                            Navigator.pop(context);
                            await widget.auth.logout();
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: bottomItems.length >= 2
              ? Container(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: context.statusColors.border)),
                  ),
                  child: NavigationBar(
                    selectedIndex: inBottomNav ? activeBottomIdx : 0,
                    indicatorColor: inBottomNav
                        ? AppTheme.primaryAmber.withValues(alpha: 0.24)
                        : Colors.transparent,
                    labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                    onDestinationSelected: (idx) {
                      if (idx >= 0 && idx < bottomItems.length) {
                        _navigateTo(bottomItems[idx].id);
                      }
                    },
                    destinations: [
                      for (final item in bottomItems)
                        NavigationDestination(
                          icon: Badge(
                            isLabelVisible:
                                item.id == 10 && widget.jws.hasAppUpdateAvailable,
                            child: Icon(item.icon),
                          ),
                          selectedIcon: Icon(
                            item.icon,
                            color: inBottomNav
                                ? AppTheme.primaryAmberDark
                                : context.statusColors.textMuted,
                          ),
                          label: item.shortLabel,
                        ),
                    ],
                  ),
                )
              : null,
          body: _buildBody(teraktivasi: teraktivasi, butuhAktivasi: butuhAktivasi),
        );
      },
    );
  }
}
