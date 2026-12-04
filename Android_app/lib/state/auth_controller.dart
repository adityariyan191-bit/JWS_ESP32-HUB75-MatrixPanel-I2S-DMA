import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/jws_models.dart';

class LoginHistoryEntry {
  final String email;
  final String username;
  final String roleLabel;
  final String lastLoginAt;

  const LoginHistoryEntry({
    required this.email,
    required this.username,
    required this.roleLabel,
    required this.lastLoginAt,
  });

  factory LoginHistoryEntry.fromJson(Map<String, dynamic> json) =>
      LoginHistoryEntry(
        email: json['email']?.toString() ?? '',
        username: json['username']?.toString() ?? '',
        roleLabel: json['roleLabel']?.toString() ?? 'Operator',
        lastLoginAt: json['lastLoginAt']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'email': email,
        'username': username,
        'roleLabel': roleLabel,
        'lastLoginAt': lastLoginAt,
      };
}

class AuthController extends ChangeNotifier {
  static const String _usersKey = 'users_list_v2';
  static const String _sessionKey = 'logged_in_user_id';
  static const String _themeKey = 'app_theme_mode';
  static const String _loginHistoryKey = 'login_history_v1';
  static const String superAdminEmail = 'Super@admin';

  final SharedPreferences _prefs;
  List<UserAccount> _users = [];
  List<LoginHistoryEntry> _loginHistory = [];
  UserAccount? _currentUser;
  ThemeMode _themeMode = ThemeMode.system;

  AuthController(this._prefs);

  List<UserAccount> get users => List.unmodifiable(_users);
  List<LoginHistoryEntry> get loginHistory => List.unmodifiable(_loginHistory);
  UserAccount? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;
  bool get isAdmin => _currentUser?.role.isAdmin ?? false;
  bool get isSuperAdmin =>
      _currentUser != null &&
      (_currentUser!.email.toLowerCase() == superAdminEmail.toLowerCase() ||
          _currentUser!.isSuperAdminPortal);
  bool get canManageSystem => _currentUser?.role.canManageSystem ?? false;
  bool get canManageAccounts => _currentUser?.role.canManageAccounts ?? false;
  bool get canUploadFirmware => _currentUser?.role.canUploadFirmware ?? false;
  ThemeMode get themeMode => _themeMode;

  Future<void> init() async {
    _loadTheme();
    _loadUsers();
    _loadLoginHistory();
    await _seedSuperAdmin();
    _restoreSession();
    notifyListeners();
  }

  void _loadTheme() {
    final saved = _prefs.getString(_themeKey);
    _themeMode = switch (saved) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _prefs.setString(_themeKey, switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
    notifyListeners();
  }

  Future<void> toggleLightDark(Brightness currentBrightness) async {
    final next = currentBrightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    await setThemeMode(next);
  }

  void _loadUsers() {
    final raw = _prefs.getString(_usersKey);
    if (raw == null || raw.isEmpty) {
      _users = [];
      return;
    }
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      _users = list
          .whereType<Map<String, dynamic>>()
          .map(UserAccount.fromJson)
          .toList();
    } catch (_) {
      _users = [];
    }
  }

  Future<void> _saveUsers() async {
    await _prefs.setString(
      _usersKey,
      jsonEncode(_users.map((u) => u.toJson()).toList()),
    );
  }

  void _loadLoginHistory() {
    final raw = _prefs.getString(_loginHistoryKey);
    if (raw == null || raw.isEmpty) {
      _loginHistory = [];
      return;
    }
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      _loginHistory = list
          .whereType<Map<String, dynamic>>()
          .map(LoginHistoryEntry.fromJson)
          .where((e) => e.email.isNotEmpty)
          .take(5)
          .toList();
    } catch (_) {
      _loginHistory = [];
    }
  }

  Future<void> _saveLoginHistory() async {
    await _prefs.setString(
      _loginHistoryKey,
      jsonEncode(_loginHistory.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _recordLoginHistory(UserAccount account) async {
    _loginHistory.removeWhere(
      (e) => e.email.toLowerCase() == account.email.toLowerCase(),
    );
    _loginHistory.insert(
      0,
      LoginHistoryEntry(
        email: account.email,
        username: account.username,
        roleLabel: account.role.label,
        lastLoginAt: DateTime.now().toIso8601String(),
      ),
    );
    if (_loginHistory.length > 5) {
      _loginHistory = _loginHistory.sublist(0, 5);
    }
    await _saveLoginHistory();
  }

  Future<void> removeLoginHistory(String email) async {
    _loginHistory.removeWhere(
      (e) => e.email.toLowerCase() == email.trim().toLowerCase(),
    );
    await _saveLoginHistory();
    notifyListeners();
  }

  Future<void> _seedSuperAdmin() async {
    final exists = _users.any(
      (u) => u.email.toLowerCase() == superAdminEmail.toLowerCase(),
    );
    if (!exists) {
      final salt = _generateSalt();
      _users.insert(
        0,
        UserAccount(
          id: 'super-admin-001',
          username: 'Super Admin',
          email: superAdminEmail,
          passwordHash: hashPassword('admin1234', salt),
          salt: salt,
          role: UserRole.admin,
        ),
      );
      await _saveUsers();
    }
  }

  void _restoreSession() {
    final uid = _prefs.getString(_sessionKey);
    if (uid == null || uid.isEmpty) {
      _currentUser = null;
      return;
    }
    final restored = _users.cast<UserAccount?>().firstWhere(
          (u) => u?.id == uid,
          orElse: () => null,
        );
    if (restored != null && restored.disabled) {
      _currentUser = null;
      _prefs.remove(_sessionKey);
      return;
    }
    _currentUser = restored;
  }

  static String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  static String hashPassword(String password, String salt) {
    final hmac = Hmac(sha256, utf8.encode(password));
    List<int> state = utf8.encode('$salt:v2');
    for (var i = 0; i < 10000; i++) {
      state = hmac.convert(state).bytes;
    }
    return 'v2:${base64UrlEncode(state)}';
  }

  static bool _verifyPasswordHash(String password, UserAccount user) {
    if (user.passwordHash.startsWith('v2:')) {
      return hashPassword(password, user.salt) == user.passwordHash;
    }
    final legacy = sha256.convert(utf8.encode('${user.salt}:$password')).toString();
    return legacy == user.passwordHash;
  }

  /// Masuk menggunakan akun lokal atau fallback verifikasi Portal Web saat daring.
  Future<String?> login(
    String email,
    String password, {
    Future<Map<String, dynamic>> Function(String email, String password)?
        portalLogin,
    bool saveHistory = true,
  }) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || password.isEmpty) {
      return 'Email/username dan password wajib diisi';
    }
    final user = _users.cast<UserAccount?>().firstWhere(
          (u) => u?.email.toLowerCase() == cleanEmail.toLowerCase(),
          orElse: () => null,
        );

    final isPortalCached = user != null && user.id.startsWith('portal-');
    if (user != null && !isPortalCached && _verifyPasswordHash(password, user)) {
      if (user.disabled) {
        return 'Akun dinonaktifkan oleh Super Admin. Tidak dapat login.';
      }
      _currentUser = user;
      await _prefs.setString(_sessionKey, user.id);
      if (saveHistory) {
        await _recordLoginHistory(user);
      }
      notifyListeners();
      return null;
    }

    // Akun Portal Web diverifikasi daring lebih dulu bila tersedia agar status nonaktif server langsung berlaku.
    final bisaPortalFallback = portalLogin != null && (user == null || isPortalCached);
    if (bisaPortalFallback) {
      try {
        final res = await portalLogin(cleanEmail, password);
        final portalUser = (res['user'] as Map?)?.cast<String, dynamic>() ?? {};
        final portalEmail =
            (portalUser['email'] ?? res['email'] ?? cleanEmail).toString().trim();
        final portalName = (portalUser['name'] ?? portalEmail).toString().trim();
        final portalRole = (portalUser['role'] ?? 'CUSTOMER').toString().toUpperCase();
        final portalDisabled = portalUser['disabled'] == true;
        if (portalDisabled) {
          return 'Akun dinonaktifkan oleh Super Admin. Tidak dapat login.';
        }
        final mappedRole =
            (portalRole == 'SUPER_ADMIN' || portalRole == 'PROGRAMMER')
                ? UserRole.admin
                : UserRole.manager;

        final salt = _generateSalt();
        final cachedUser = UserAccount(
          id: 'portal-${portalUser['id']?.toString() ?? portalEmail.toLowerCase()}',
          username: portalName.isEmpty ? 'Pengguna Portal' : portalName,
          email: portalEmail,
          passwordHash: hashPassword(password, salt),
          salt: salt,
          role: mappedRole,
          disabled: false,
          isSuperAdminPortal: portalRole == 'SUPER_ADMIN',
        );
        final idx = _users.indexWhere(
          (u) => u.email.toLowerCase() == portalEmail.toLowerCase(),
        );
        if (idx >= 0) {
          _users[idx] = cachedUser;
        } else {
          _users.add(cachedUser);
        }
        _currentUser = cachedUser;
        await _saveUsers();
        await _prefs.setString(_sessionKey, cachedUser.id);
        if (saveHistory) {
          await _recordLoginHistory(cachedUser);
        }
        notifyListeners();
        return null;
      } on HttpException catch (e) {
        if (user != null && e.message.toLowerCase().contains('nonaktif')) {
          final idx = _users.indexWhere((u) => u.id == user.id);
          if (idx >= 0 && !_users[idx].disabled) {
            _users[idx] = _users[idx].copyWith(disabled: true);
            await _saveUsers();
          }
        }
        return e.message;
      } catch (_) {
        if (user != null && _verifyPasswordHash(password, user)) {
          if (user.disabled) {
            return 'Akun dinonaktifkan oleh Super Admin. Tidak dapat login.';
          }
          _currentUser = user;
          await _prefs.setString(_sessionKey, user.id);
          if (saveHistory) {
            await _recordLoginHistory(user);
          }
          notifyListeners();
          return null;
        }
        if (user == null) {
          return 'Akun lokal tidak ditemukan. Pakai Super@admin (luring) atau pastikan HP online untuk akun Portal Web.';
        }
      }
    } else if (isPortalCached && _verifyPasswordHash(password, user)) {
      if (user.disabled) {
        return 'Akun dinonaktifkan oleh Super Admin. Tidak dapat login.';
      }
      _currentUser = user;
      await _prefs.setString(_sessionKey, user.id);
      if (saveHistory) {
        await _recordLoginHistory(user);
      }
      notifyListeners();
      return null;
    }

    if (user == null) {
      return 'Akun tidak ditemukan di perangkat ini. Masuk via Portal Web saat daring atau gunakan akun lokal resmi.';
    }
    return 'Password salah';
  }

  Future<String?> register({
    required String username,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    final cleanName = username.trim();
    final cleanEmail = email.trim();
    if (cleanName.isEmpty || cleanEmail.isEmpty || password.isEmpty) {
      return 'Semua field wajib diisi';
    }
    if (password.length < 6) {
      return 'Password minimal 6 karakter';
    }
    if (role == UserRole.admin) {
      return 'Registrasi publik hanya untuk Manager atau Operator';
    }
    final duplicate = _users.any(
      (u) => u.email.toLowerCase() == cleanEmail.toLowerCase(),
    );
    if (duplicate) {
      return 'Email sudah terdaftar';
    }

    final salt = _generateSalt();
    final account = UserAccount(
      id: 'usr-${DateTime.now().microsecondsSinceEpoch}',
      username: cleanName,
      email: cleanEmail,
      passwordHash: hashPassword(password, salt),
      salt: salt,
      role: role,
    );
    _users.add(account);
    await _saveUsers();
    notifyListeners();
    return null;
  }

  Future<String?> updateUser({
    required String id,
    required String username,
    required String email,
    required UserRole role,
    String? newPassword,
  }) async {
    if (!canManageAccounts) return 'Akses ditolak: hanya Admin';
    final idx = _users.indexWhere((u) => u.id == id);
    if (idx < 0) return 'Akun tidak ditemukan';

    final existing = _users[idx];
    final cleanName = username.trim();
    final cleanEmail = email.trim();
    if (cleanName.isEmpty || cleanEmail.isEmpty) {
      return 'Nama dan email wajib diisi';
    }
    if (existing.email.toLowerCase() == superAdminEmail.toLowerCase() &&
        role != UserRole.admin) {
      return 'Role Super@admin tidak dapat diturunkan';
    }
    if (newPassword != null && newPassword.isNotEmpty && newPassword.length < 6) {
      return 'Password baru minimal 6 karakter';
    }

    final duplicate = _users.any(
      (u) => u.id != id && u.email.toLowerCase() == cleanEmail.toLowerCase(),
    );
    if (duplicate) return 'Email sudah digunakan akun lain';

    var updated = existing.copyWith(
      username: cleanName,
      email: existing.email.toLowerCase() == superAdminEmail.toLowerCase()
          ? superAdminEmail
          : cleanEmail,
      role: role,
    );
    if (newPassword != null && newPassword.isNotEmpty) {
      final salt = _generateSalt();
      updated = updated.copyWith(
        salt: salt,
        passwordHash: hashPassword(newPassword, salt),
      );
    }

    _users[idx] = updated;
    if (_currentUser?.id == id) {
      _currentUser = updated;
    }
    await _saveUsers();
    notifyListeners();
    return null;
  }

  Future<String?> deleteUser(String id) async {
    if (!canManageAccounts) return 'Akses ditolak: hanya Admin';
    final target = _users.cast<UserAccount?>().firstWhere(
          (u) => u?.id == id,
          orElse: () => null,
        );
    if (target == null) return 'Akun tidak ditemukan';
    if (target.email.toLowerCase() == superAdminEmail.toLowerCase()) {
      return 'Akun Super@admin tidak dapat dihapus';
    }
    if (target.id == _currentUser?.id) {
      return 'Akun yang sedang aktif digunakan tidak dapat dihapus';
    }

    _users.removeWhere((u) => u.id == id);
    await _saveUsers();
    notifyListeners();
    return null;
  }

  /// Mematikan atau mengaktifkan kembali user lokal; hanya boleh oleh Super Admin.
  Future<String?> setUserDisabled(String id, {required bool disabled}) async {
    if (!isSuperAdmin) {
      return 'Akses ditolak: fitur ini khusus Super Admin';
    }
    final idx = _users.indexWhere((u) => u.id == id);
    if (idx < 0) return 'Akun tidak ditemukan';
    final target = _users[idx];
    if (disabled &&
        (target.email.toLowerCase() == superAdminEmail.toLowerCase() ||
            target.id == 'portal-usr-super-admin' ||
            target.id == _currentUser?.id)) {
      return 'Akun Super Admin utama atau akun yang sedang login tidak dapat dimatikan';
    }
    _users[idx] = target.copyWith(disabled: disabled);
    await _saveUsers();
    notifyListeners();
    return null;
  }

  Future<void> logout() async {
    _currentUser = null;
    await _prefs.remove(_sessionKey);
    notifyListeners();
  }
}
