import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_lock.dart';
import 'core/notifications.dart';
import 'core/theme/app_theme.dart';
import 'ui/shell/main_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    // Untuk versi awal cukup teruskan ke console.
    // Nanti sambungkan ke Crashlytics/Sentry saat rilis production.
    FlutterError.presentError(details);
  };
  await NotificationService.init();
  await AppLock.instance.load();
  runZonedGuarded(
    () {
      runApp(const CatatanKeuanganApp());
      // Jadwalkan ulang pengingat dari data terbaru setiap app dibuka.
      NotificationService.syncFromDb();
    },
    (error, stack) {
      debugPrint('Error tak tertangani: $error\n$stack');
    },
  );
}

class CatatanKeuanganApp extends StatelessWidget {
  const CatatanKeuanganApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Catatan Keuangan',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const LockGate(child: MainShell()),
    );
  }
}
