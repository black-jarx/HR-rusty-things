import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'data.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.open();
  runApp(ListenableBuilder(
    listenable: store,
    builder: (_, __) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: store.t('إدارة الموظفين والعجلات', 'Staff & Fleet Manager'),
      locale: Locale(store.prefs['lang']!),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      themeMode: store.prefs['theme'] == 'dark' ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0F766E)),
      darkTheme: ThemeData(colorSchemeSeed: const Color(0xFF0F766E), brightness: Brightness.dark),
      home: const Home(),
    ),
  ));
}
