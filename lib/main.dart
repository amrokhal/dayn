import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'l10n/strings_ar.dart';
import 'presentation/router.dart';

/// نقطة دخول DAYN — عربي RTL بالكامل، Material 3، خط Tajawal.
///
/// [overrides] للاختبارات فقط (تجاوز [databaseProvider] بقاعدة في الذاكرة).
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DaynApp());
}

class DaynApp extends StatefulWidget {
  final List<Override> overrides;

  const DaynApp({super.key, this.overrides = const []});

  @override
  State<DaynApp> createState() => _DaynAppState();
}

class _DaynAppState extends State<DaynApp> {
  late final _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: widget.overrides,
      child: MaterialApp.router(
        title: StringsAr.appName,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: 'Tajawal',
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(88, 56),
              textStyle: const TextStyle(
                fontSize: 18,
                fontFamily: 'Tajawal',
              ),
            ),
          ),
        ),
        routerConfig: _router,
      ),
    );
  }
}
