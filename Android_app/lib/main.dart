import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/auth_pages.dart';
import 'pages/main_shell.dart';
import 'state/auth_controller.dart';
import 'state/jws_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final auth = AuthController(prefs);
  final jws = JwsController(prefs);
  await auth.init();
  await jws.init();
  runApp(JwsAlBarokahApp(auth: auth, jws: jws));
}

class JwsAlBarokahApp extends StatelessWidget {
  final AuthController auth;
  final JwsController jws;

  const JwsAlBarokahApp({
    super.key,
    required this.auth,
    required this.jws,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        return MaterialApp(
          title: 'JWS Al-JANNAH',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: auth.themeMode,
          home: auth.isLoggedIn
              ? MainShell(auth: auth, jws: jws)
              : LoginPage(auth: auth, jws: jws),
        );
      },
    );
  }
}
