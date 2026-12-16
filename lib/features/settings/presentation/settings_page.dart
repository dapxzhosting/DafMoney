import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/widgets/settings_group.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/firebase_providers.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/appearance_provider.dart';
import 'widgets/reminder_section.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/snackbar.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../auth/presentation/providers/auth_providers.dart';
import 'providers/settings_providers.dart';
import 'widgets/settings_sheets.dart';
import 'widgets/quick_entry_section.dart';
import 'widgets/app_lock_section.dart';
import 'widgets/sound_section.dart';
import '../../smart/presentation/smart_page.dart';
import '../../allocation/allocation_page.dart';
import '../../dashboard/presentation/home_layout.dart';
import '../../bills/bills_calendar_page.dart';
import '../../wishlist/wishlist_page.dart';
import '../../../core/widgets/app_card.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  Future<void> _run(
    BuildContext context,
    Future<String?> Function() task,
    String successMessage,
  ) async {
    final err = await task();
    if (!context.mounted) return;
    context.showSnack(err ?? successMessage, error: err != null);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final user = ref.watch(authStateProvider).valueOrNull;
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final actions = ref.read(settingsActionsProvider);

    final name = (profile?.name.trim().isNotEmpty ?? false)
        ? profile!.name.trim()
        : ((user?.displayName?.trim().isNotEmpty ?? false)
              ? user!.displayName!.trim()
              : 'Pengguna');
    final initial = profile?.initialBalance ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          AppCard(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: cs.primaryContainer,
                    child: Text(
                      name.characters.first.toUpperCase(),
                      style: tt.titleLarge?.copyWith(
                        color: cs.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user?.email ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 14,
                              color: cs.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Email terverifikasi',
                              style: tt.labelSmall?.copyWith(color: cs.primary),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: () => showSettingsSheet(
                      context,
                      EditNameSheet(initial: name),
                    ),
                    icon: const Icon(Icons.edit_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          SettingsGroup(
            title: 'Keuangan',
            children: [
              _Tile(
                icon: Icons.account_balance_wallet_rounded,
                title: 'Saldo awal',
                subtitle: Fmt.rupiah(initial),
                onTap: () => showSettingsSheet(
                  context,
                  InitialBalanceSheet(current: initial),
                ),
              ),
              _Tile(
                icon: Icons.account_balance_rounded,
                title: 'Kelola dompet',
                subtitle: 'Tunai, rekening bank, dompet digital',
                onTap: () => context.go(AppRoutes.wallets),
              ),
              _Tile(
                icon: Icons.category_rounded,
                title: 'Kelola kategori',
                subtitle: 'Tambah, ubah, atau hapus kategori',
                onTap: () => context.push(AppRoutes.categories),
              ),
              _Tile(
                icon: Icons.event_repeat_rounded,
                title: 'Transaksi berulang',
                subtitle: 'Gaji, langganan, cicilan otomatis',
                onTap: () => context.push(AppRoutes.recurring),
              ),
              _Tile(
                icon: Icons.calendar_month_rounded,
                title: 'Kalender tagihan',
                subtitle: 'Jadwal transaksi berulang dan cicilan',
                onTap: () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const BillsCalendarPage(),
                  ),
                ),
              ),
              _Tile(
                icon: Icons.favorite_rounded,
                title: 'Wishlist',
                subtitle: 'Tunda belanja impulsif, hitung uang selamat',
                onTap: () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(builder: (_) => const WishlistPage()),
                ),
              ),
              _Tile(
                icon: Icons.pie_chart_rounded,
                title: 'Alokasi gaji',
                subtitle: 'Bagi gaji otomatis ke dompet tabungan',
                onTap: () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(builder: (_) => const AllocationPage()),
                ),
              ),
              _Tile(
                icon: Icons.flag_rounded,
                title: 'Target tabungan',
                subtitle: 'Pantau progres tujuan keuangan',
                onTap: () => context.push(AppRoutes.goals),
              ),
              _Tile(
                icon: Icons.handshake_rounded,
                title: 'Utang & piutang',
                subtitle: 'Catat pinjaman dan jatuh tempo',
                onTap: () => context.push(AppRoutes.debts),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Pintar',
            children: [
              _Tile(
                icon: Icons.auto_awesome_rounded,
                title: 'Fitur pintar',
                subtitle: 'Pengingat lokasi, lupa catat, transaksi rutin',
                onTap: () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(builder: (_) => const SmartPage()),
                ),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Preferensi',
            children: [
              _Tile(
                icon: Icons.notifications_active_rounded,
                title: 'Pengingat',
                subtitle: 'Harian, anggaran, catat cepat, suara',
                onTap: () => _open(context, 'Pengingat', const [
                  SettingsGroup(title: 'Pengingat', children: [ReminderSection()]),
                  SettingsGroup(title: 'Catat cepat', children: [QuickEntrySection()]),
                  SettingsGroup(title: 'Suara', children: [SoundSection()]),
                ]),
              ),
              _Tile(
                icon: Icons.dashboard_customize_rounded,
                title: 'Susunan beranda',
                subtitle: 'Urutkan dan sembunyikan kartu',
                onTap: () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(builder: (_) => const HomeLayoutPage()),
                ),
              ),
              _Tile(
                icon: Icons.palette_rounded,
                title: 'Tampilan',
                subtitle: 'Tema, warna aksen, AMOLED',
                onTap: () => _open(context, 'Tampilan', const [_AppearanceCard()]),
              ),
              _Tile(
                icon: Icons.shield_rounded,
                title: 'Keamanan',
                subtitle: 'Sidik jari, PIN, kata sandi',
                onTap: () => _open(context, 'Keamanan', const [_SecurityCard()]),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Data',
            children: [
              _Tile(
                icon: Icons.import_export_rounded,
                title: 'Impor & ekspor CSV',
                subtitle: 'Pindahkan data dari/ke Excel atau aplikasi lain',
                onTap: () => context.push(AppRoutes.csv),
              ),
              _Tile(
                icon: Icons.file_download_outlined,
                title: 'Salin semua transaksi (CSV)',
                subtitle: 'Tempel ke Excel atau Google Sheets',
                onTap: () => _run(
                  context,
                  actions.copyAllCsv,
                  'Semua transaksi disalin sebagai CSV.',
                ),
              ),
              _Tile(
                icon: Icons.delete_sweep_rounded,
                title: 'Hapus semua transaksi',
                subtitle: 'Kategori, anggaran, transfer, dan transaksi berulang tetap ada',
                danger: true,
                onTap: () async {
                  final ok = await confirmDialog(
                    context,
                    title: 'Hapus semua transaksi?',
                    message: 'Seluruh riwayat transaksi dan foto struk akan dihapus permanen dan tidak bisa dikembalikan. Transfer antar dompet dan aturan berulang tidak ikut terhapus.',
                    confirmLabel: 'Hapus semua',
                    destructive: true,
                  );
                  if (!ok || !context.mounted) return;
                  final r = await actions.deleteAllTransactionsStatus();
                  if (!context.mounted) return;
                  context.showSnack(
                    r.error ??
                        (r.queued
                            ? 'Transaksi dihapus di perangkat ini. Akan disinkronkan otomatis saat online.'
                            : 'Semua transaksi dihapus.'),
                    error: r.error != null,
                  );
                },
              ),
            ],
          ),
          SettingsGroup(
            title: 'Akun',
            children: [
              _Tile(
                icon: Icons.logout_rounded,
                title: 'Keluar',
                onTap: () async {
                  final ok = await confirmDialog(
                    context,
                    title: 'Keluar dari akun?',
                    message: 'Anda perlu masuk lagi untuk mengakses data.',
                    confirmLabel: 'Keluar',
                    destructive: true,
                  );
                  if (ok) {
                    await ref.read(authControllerProvider.notifier).signOut();
                  }
                },
              ),
              _Tile(
                icon: Icons.person_remove_rounded,
                title: 'Hapus akun',
                subtitle: 'Hapus akun dan semua datanya',
                danger: true,
                onTap: () =>
                    showSettingsSheet(context, const DeleteAccountSheet()),
              ),
            ],
          ),
          SettingsGroup(
            title: 'Tentang',
            children: [
              _Tile(
                icon: Icons.info_outline_rounded,
                title: 'Tentang ${AppConstants.appName}',
                subtitle: 'Versi ${AppConstants.appVersion}',
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: AppConstants.appName,
                  applicationVersion: AppConstants.appVersion,
                  applicationIcon: Icon(
                    Icons.savings_rounded,
                    size: 40,
                    color: cs.primary,
                  ),
                  children: const [
                    SizedBox(height: 12),
                    Text(
                      'DafMoney adalah aplikasi pengelola keuangan pribadi yang membantu Anda mencatat pemasukan, pengeluaran, dan mengatur keuangan dengan lebih mudah.',
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Data keuangan Anda tersimpan di akun pribadi dan dapat diakses kembali saat Anda masuk ke akun.',
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Ilustrasi: Freepik (termasuk karya Sabiqul Fahmi).',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

void _open(BuildContext context, String title, List<Widget> children) {
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
          children: children,
        ),
      ),
    ),
  );
}

class _AppearanceCard extends ConsumerWidget {
  const _AppearanceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final mode = ref.watch(themeModeProvider);
    final accent = ref.watch(accentProvider);
    final amoled = ref.watch(amoledProvider);
    return SettingsGroup(
      title: 'Tampilan',
      children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tema',
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            icon: Icon(Icons.brightness_auto_rounded),
                            label: Text('Sistem'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_rounded),
                            label: Text('Terang'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_rounded),
                            label: Text('Gelap'),
                          ),
                        ],
                        selected: {mode},
                        onSelectionChanged: (s) => ref
                            .read(themeModeProvider.notifier)
                            .setMode(s.first),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Warna aksen',
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _AccentDot(
                          selected: accent == null,
                          onTap: () =>
                              ref.read(accentProvider.notifier).set(null),
                          child: Icon(
                            Icons.auto_awesome_rounded,
                            size: 20,
                            color: cs.onSurfaceVariant,
                          ),
                          color: cs.surfaceContainerHighest,
                          tooltip: 'Otomatis',
                        ),
                        for (final c in AccentOptions.colors)
                          _AccentDot(
                            selected: accent?.toARGB32() == c.toARGB32(),
                            onTap: () =>
                                ref.read(accentProvider.notifier).set(c),
                            color: c,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mode AMOLED'),
                      subtitle: const Text(
                        'Latar hitam pekat saat tema gelap aktif',
                      ),
                      value: amoled,
                      onChanged: (v) =>
                          ref.read(amoledProvider.notifier).set(v),
                    ),
                  ],
                ),
              ),
      ],
    );
  }
}

class _SecurityCard extends ConsumerWidget {
  const _SecurityCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SettingsGroup(
      title: 'Keamanan',
      children: [
        const AppLockSection(),
        if (ref.watch(authRepositoryProvider).usesPassword)
          _Tile(
            icon: Icons.lock_reset_rounded,
            title: 'Ubah kata sandi',
            onTap: () =>
                showSettingsSheet(context, const ChangePasswordSheet()),
          ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = danger ? cs.error : cs.primary;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 20, color: accent),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: danger ? cs.error : null,
        ),
      ),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
    );
  }
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({
    required this.selected,
    required this.onTap,
    required this.color,
    this.child,
    this.tooltip,
  });

  final bool selected;
  final VoidCallback onTap;
  final Color color;
  final Widget? child;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dot = InkResponse(
      onTap: onTap,
      radius: 28,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(
            color: selected ? cs.onSurface : Colors.transparent,
            width: 2.5,
          ),
        ),
        child: selected
            ? Icon(
                Icons.check_rounded,
                size: 20,
                color:
                    ThemeData.estimateBrightnessForColor(color) ==
                        Brightness.dark
                    ? Colors.white
                    : Colors.black,
              )
            : child,
      ),
    );
    return tooltip == null ? dot : Tooltip(message: tooltip!, child: dot);
  }
}
