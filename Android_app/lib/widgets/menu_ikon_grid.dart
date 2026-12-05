import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Definisi satu kartu ikon menu untuk halaman hub menuju sub-halaman.
class MenuIkonItem {
  final IconData ikon;
  final String judul;
  final String subjudul;
  final String? lencana;
  final Color? warnaAksen;
  final Color? warnaLencana;
  final VoidCallback? onTap;

  const MenuIkonItem({
    required this.ikon,
    required this.judul,
    required this.subjudul,
    this.lencana,
    this.warnaAksen,
    this.warnaLencana,
    this.onTap,
  });
}

/// Grid tile ikon responsif (2 kolom di HP, 3-4 kolom di tablet/lanskap) bebas overflow.
class MenuIkonGrid extends StatelessWidget {
  final List<MenuIkonItem> items;

  const MenuIkonGrid({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final lebar = constraints.maxWidth;
        final kolom = lebar >= 860 ? 4 : (lebar >= 540 ? 3 : 2);
        const jarak = 10.0;
        final jumlahBaris = (items.length / kolom).ceil();

        return Column(
          children: [
            for (var r = 0; r < jumlahBaris; r++) ...[
              if (r > 0) const SizedBox(height: jarak),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < kolom; c++) ...[
                      if (c > 0) const SizedBox(width: jarak),
                      Expanded(
                        child: (r * kolom + c) < items.length
                            ? _KartuMenuIkon(item: items[r * kolom + c])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _KartuMenuIkon extends StatelessWidget {
  final MenuIkonItem item;

  const _KartuMenuIkon({required this.item});

  @override
  Widget build(BuildContext context) {
    final status = context.statusColors;
    final aktif = item.onTap != null;
    final aksen = aktif ? (item.warnaAksen ?? AppTheme.primaryAmberDark) : status.textMuted;
    final warnaBadge = item.warnaLencana ?? aksen;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: aksen.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: aksen.withValues(alpha: 0.3)),
                    ),
                    child: Icon(item.ikon, color: aksen, size: 22),
                  ),
                  const Spacer(),
                  Icon(
                    aktif ? Icons.chevron_right_rounded : Icons.lock_outline_rounded,
                    size: 18,
                    color: status.textMuted,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.judul,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: aktif ? null : status.textMuted,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.subjudul,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: status.textMuted,
                          height: 1.25,
                        ),
                  ),
                  if (item.lencana != null && item.lencana!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: warnaBadge.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: warnaBadge.withValues(alpha: 0.35)),
                      ),
                      child: Text(
                        item.lencana!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: warnaBadge,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Membuka sub-halaman penuh dengan AppBar kembali dan ruang konten terpadu.
Future<void> bukaSubHalaman(
  BuildContext context, {
  required String judul,
  required Widget Function(BuildContext context) builder,
  Widget? tombolBawah,
  Listenable? listenable,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (subCtx) => Scaffold(
        appBar: AppBar(
          title: Text(
            judul,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: SafeArea(
          child: listenable != null
              ? ListenableBuilder(
                  listenable: listenable,
                  builder: (listCtx, _) => builder(listCtx),
                )
              : builder(subCtx),
        ),
        bottomNavigationBar: tombolBawah == null
            ? null
            : SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: tombolBawah,
              ),
      ),
    ),
  );
}

/// Pembantu tata letak terpusat maksimum agar halaman rapi di tablet/layar lebar.
Widget wadahKontenResponsif({required Widget child}) {
  return Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 880),
      child: child,
    ),
  );
}

/// Kartu ringkas untuk tombol pintasan menuju satu sub-halaman khusus.
class KartuPintasanSubHalaman extends StatelessWidget {
  final IconData ikon;
  final String judul;
  final String keterangan;
  final Color? warnaAksen;
  final Widget? akhiran;
  final VoidCallback onTap;

  const KartuPintasanSubHalaman({
    super.key,
    required this.ikon,
    required this.judul,
    required this.keterangan,
    this.warnaAksen,
    this.akhiran,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final aksen = warnaAksen ?? AppTheme.primaryAmberDark;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: aksen.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(ikon, color: aksen),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      judul,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      keterangan,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: context.statusColors.textMuted,
                          ),
                    ),
                  ],
                ),
              ),
              if (akhiran != null) ...[
                const SizedBox(width: 8),
                akhiran!,
              ],
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: context.statusColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
