import 'package:flutter/material.dart';

import '../core/theme/zenya_theme.dart';
import 'zenya_router.dart';

class ZenyaApp extends StatelessWidget {
  const ZenyaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zenya',
      debugShowCheckedModeBanner: false,
      theme: ZenyaTheme.lightTheme,
      darkTheme: ZenyaTheme.lightTheme,
      themeMode: ThemeMode.light,
      initialRoute: ZenyaRoutes.root,
      onGenerateRoute: ZenyaRouter.onGenerateRoute,
    );
  }
}
