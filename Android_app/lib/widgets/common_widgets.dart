import 'package:flutter/material.dart';

import '../state/jws_controller.dart';
import '../theme/app_theme.dart';

void showAppSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
  bool isSuccess = false,
}) {
  if (!context.mounted) return;
  final status = context.statusColors;
  Color? bg;
  if (isError) bg = status.danger;
  if (isSuccess) bg = status.success;

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: Colors.white)),
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
}

class SectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const SectionCard({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: context.statusColors.textMuted,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 155),
                    child: trailing!,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ConnectionStatusBanner extends StatelessWidget {
  final JwsController jws;
  final VoidCallback onOpenWifi;
  final VoidCallback onSync;

  const ConnectionStatusBanner({
    super.key,
    required this.jws,
    required this.onOpenWifi,
    required this.onSync,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: jws,
      builder: (context, _) {
        final status = context.statusColors;

    final Color accent;
    final IconData icon;
    final String title;
    final String desc;

    if (!jws.isWifiConnected && !jws.isConnected) {
      accent = status.danger;
      icon = Icons.wifi_off_rounded;
      title = 'Belum Terhubung ke WiFi Controller';
      desc = 'Sambungkan ponsel ke WiFi JWS (<Masjid>_JWS-... / AL_JANNAH_JWS) atau IP ${jws.ipAddress}.';
    } else if (!jws.isDataLoaded) {
      accent = status.warning;
      icon = Icons.sync_problem_rounded;
      title = 'WiFi Tersambung (${jws.connectedSsid ?? jws.ipAddress}), Belum Sinkron';
      desc = 'Tekan Sinkronkan untuk mengambil pengaturan & jadwal terbaru dari ESP32.';
    } else {
      accent = status.success;
      icon = Icons.check_circle_rounded;
      title = 'Perangkat Terhubung & Tersinkron';
      desc = 'Firmware ${jws.deviceInfo.version} • Uptime ${jws.deviceInfo.formattedUptime} • ${jws.ipAddress}';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            desc,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onOpenWifi,
                icon: const Icon(Icons.wifi_find_rounded, size: 18),
                label: const Text('Atur WiFi'),
              ),
              FilledButton.icon(
                onPressed: (jws.canSync && !jws.isBusy) ? onSync : null,
                icon: jws.isBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded, size: 18),
                label: const Text('Sinkronkan'),
              ),
            ],
          ),
        ],
      ),
    );
      },
    );
  }
}
