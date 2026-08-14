import 'package:flutter/material.dart';

import '../core/navigation/yezor_navigator.dart';
import '../core/theme/yezor_theme.dart';
import 'yezor_router.dart';

class YezorApp extends StatelessWidget {
  const YezorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: YezorNavigator.key,
      title: 'Yezor',
      debugShowCheckedModeBanner: false,
      theme: YezorTheme.lightTheme,
      darkTheme: YezorTheme.lightTheme,
      themeMode: ThemeMode.light,
      initialRoute: YezorRoutes.root,
      onGenerateRoute: YezorRouter.onGenerateRoute,
    );
  }
}
