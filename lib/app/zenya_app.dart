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
      theme: ZenyaTheme.dark,
      darkTheme: ZenyaTheme.dark,
      themeMode: ThemeMode.dark,
      initialRoute: ZenyaRoutes.root,
      onGenerateRoute: ZenyaRouter.onGenerateRoute,
    );
  }
}