import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/auth_controller.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class LoginPage extends StatefulWidget {
  final AuthController auth;
  final JwsController? jws;

  const LoginPage({super.key, required this.auth, this.jws});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _passFocus = FocusNode();
  bool _obscure = true;
  bool _loading = false;
  bool _rememberHistory = true;

  @override
  void initState() {
    super.initState();
    final history = widget.auth.loginHistory;
    if (_emailCtrl.text.isEmpty && history.isNotEmpty) {
      _emailCtrl.text = history.first.email;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    final err = await widget.auth.login(
      _emailCtrl.text,
      _passCtrl.text,
      portalLogin: widget.jws?.loginPortalAccount,
      saveHistory: _rememberHistory,
    );
    if (!mounted) return;
    setState(() => _loading = false);
    if (err != null) {
      showAppSnackBar(context, err, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      tooltip: 'Ganti Tema',
                      onPressed: () => widget.auth.toggleLightDark(brightness),
                      icon: Icon(
                        brightness == Brightness.dark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryAmber.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.mosque_rounded,
                      size: 38,
                      color: AppTheme.primaryAmberDark,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'JWS Al-JANNAH',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Panel Kendali Jam Jadwal Sholat LED Matrix ESP32',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.statusColors.textMuted,
                        ),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Email / Username',
                              hintText: 'Super@admin',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _passCtrl,
                            focusNode: _passFocus,
                            obscureText: _obscure,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                onPressed: () => setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          CheckboxListTile(
                            value: _rememberHistory,
                            onChanged: (v) =>
                                setState(() => _rememberHistory = v ?? true),
                            controlAffinity: ListTileControlAffinity.leading,
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: const Text(
                              'Simpan di riwayat login perangkat ini',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          ),
                          if (widget.auth.loginHistory.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Riwayat Login Tersimpan:',
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: context.statusColors.textMuted,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final item in widget.auth.loginHistory)
                                  InputChip(
                                    avatar: const Icon(Icons.person_rounded, size: 16),
                                    label: Text(
                                      '${item.username} (${item.email})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _emailCtrl.text = item.email;
                                      });
                                      _passFocus.requestFocus();
                                    },
                                    onDeleted: () async {
                                      await widget.auth.removeLoginHistory(item.email);
                                      if (mounted) setState(() {});
                                    },
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Text('Masuk'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => RegisterPage(auth: widget.auth),
                                ),
                              );
                            },
                            child: const Text('Daftar Akun Baru'),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryAmber.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.primaryAmber.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              'Info Login:\n'
                              '• Mode luring (WiFi ESP32): gunakan Super@admin (sandi: admin1234).\n'
                              '• Mode daring (internet): bisa langsung masuk memakai akun Portal Web (mis. admin@aljannah.id).',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: context.statusColors.textMuted,
                                    height: 1.35,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RegisterPage extends StatefulWidget {
  final AuthController auth;

  const RegisterPage({super.key, required this.auth});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  UserRole _role = UserRole.operator;
  bool _loading = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    final err = await widget.auth.register(
      username: _nameCtrl.text,
      email: _emailCtrl.text,
      password: _passCtrl.text,
      role: _role,
    );
    if (!mounted) return;
    setState(() => _loading = false);
    if (err != null) {
      showAppSnackBar(context, err, isError: true);
      return;
    }
    showAppSnackBar(context, 'Akun berhasil didaftarkan', isSuccess: true);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Daftar Akun Baru')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Lengkap',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password (min. 6 karakter)',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<UserRole>(
                  initialValue: _role,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Peran (Role)',
                    prefixIcon: Icon(Icons.admin_panel_settings_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: UserRole.manager,
                      child: Text(
                        'Manager (Takmir & Pengaturan Sistem)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: UserRole.operator,
                      child: Text(
                        'Operator (Operasional Harian)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _role = v);
                  },
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _loading ? null : _submit,
                  child: _loading
                      ? const CircularProgressIndicator(strokeWidth: 2)
                      : const Text('Simpan Akun'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AccountManagerPage extends StatelessWidget {
  final AuthController auth;

  const AccountManagerPage({super.key, required this.auth});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        if (!auth.canManageAccounts) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_person_rounded, size: 52, color: context.statusColors.danger),
                  const SizedBox(height: 12),
                  const Text(
                    'Akses ditolak. Halaman ini khusus Admin.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }

        final users = auth.users;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Total ${users.length} akun terdaftar',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => RegisterPage(auth: auth)),
                    );
                  },
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: const Text('Tambah'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...users.map((u) {
              final isSuper =
                  u.email.toLowerCase() == AuthController.superAdminEmail.toLowerCase() ||
                  u.id == 'portal-usr-super-admin';
              final isSelf = u.id == auth.currentUser?.id;
              final roleColor = switch (u.role) {
                UserRole.admin => context.statusColors.danger,
                UserRole.manager => context.statusColors.info,
                UserRole.operator => context.statusColors.success,
              };

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: roleColor.withValues(alpha: 0.16),
                          child: Text(
                            u.username.isNotEmpty ? u.username[0].toUpperCase() : '?',
                            style: TextStyle(color: roleColor, fontWeight: FontWeight.w700),
                          ),
                        ),
                        title: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              u.username,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            StatusPill(label: u.role.label, color: roleColor),
                            if (u.disabled)
                              StatusPill(
                                label: 'Nonaktif',
                                color: context.statusColors.danger,
                              ),
                          ],
                        ),
                        subtitle: Text(
                          '${u.email}${isSelf ? ' • (Sedang Aktif)' : ''}${u.disabled ? ' • Login Dimatikan' : ''}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit Akun',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _showEditDialog(context, u, isSuper),
                            ),
                            IconButton(
                              tooltip: 'Hapus Akun',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: (isSuper || isSelf)
                                    ? context.statusColors.textMuted
                                    : context.statusColors.danger,
                              ),
                              onPressed: () async {
                                if (isSuper || isSelf) {
                                  final err = await auth.deleteUser(u.id);
                                  if (context.mounted && err != null) {
                                    showAppSnackBar(context, err, isError: true);
                                  }
                                  return;
                                }
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Hapus Akun'),
                                    content: Text('Hapus akun "${u.username}" (${u.email})?'),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx, false),
                                        child: const Text('Batal'),
                                      ),
                                      FilledButton(
                                        onPressed: () => Navigator.pop(ctx, true),
                                        child: const Text('Hapus'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  final err = await auth.deleteUser(u.id);
                                  if (context.mounted) {
                                    if (err != null) {
                                      showAppSnackBar(context, err, isError: true);
                                    } else {
                                      showAppSnackBar(context, 'Akun dihapus', isSuccess: true);
                                    }
                                  }
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      if (auth.isSuperAdmin && !isSuper && !isSelf)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final err = await auth.setUserDisabled(
                                    u.id,
                                    disabled: !u.disabled,
                                  );
                                  if (!context.mounted) return;
                                  if (err != null) {
                                    showAppSnackBar(context, err, isError: true);
                                  } else {
                                    showAppSnackBar(
                                      context,
                                      u.disabled
                                          ? 'Akun ${u.username} diaktifkan kembali'
                                          : 'Akun ${u.username} dinonaktifkan',
                                      isSuccess: true,
                                    );
                                  }
                                },
                                icon: Icon(
                                  u.disabled
                                      ? Icons.how_to_reg_outlined
                                      : Icons.person_off_outlined,
                                  size: 18,
                                  color: u.disabled
                                      ? context.statusColors.success
                                      : context.statusColors.danger,
                                ),
                                label: Text(u.disabled ? 'Aktifkan User' : 'Matikan User'),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Future<void> _showEditDialog(
    BuildContext context,
    UserAccount user,
    bool isSuper,
  ) async {
    final nameCtrl = TextEditingController(text: user.username);
    final emailCtrl = TextEditingController(text: user.email);
    final passCtrl = TextEditingController();
    var role = user.role;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Edit ${user.username}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  enabled: !isSuper,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<UserRole>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: UserRole.values
                      .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                      .toList(),
                  onChanged: isSuper
                      ? null
                      : (v) {
                          if (v != null) setState(() => role = v);
                        },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password Baru (opsional)',
                    hintText: 'Kosongkan jika tidak ubah',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final err = await auth.updateUser(
                  id: user.id,
                  username: nameCtrl.text,
                  email: emailCtrl.text,
                  role: role,
                  newPassword: passCtrl.text.isEmpty ? null : passCtrl.text,
                );
                if (!ctx.mounted) return;
                if (err != null) {
                  showAppSnackBar(ctx, err, isError: true);
                } else {
                  Navigator.pop(ctx);
                  showAppSnackBar(context, 'Akun diperbarui', isSuccess: true);
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }
}
