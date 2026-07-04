import 'package:flutter/material.dart';

import '../features/auth/presentation/auth_gate.dart';
import '../features/home/presentation/home_screen.dart';

abstract final class ZenyaRoutes {
  static const String root = '/';
  static const String home = '/home';

  const ZenyaRoutes._();
}

abstract final class ZenyaRouter {
  static Route<dynamic> onGenerateRoute(
      RouteSettings settings,
      ) {
    switch (settings.name) {
      case ZenyaRoutes.root:
        return MaterialPageRoute<void>(
          builder: (_) => const AuthGate(),
          settings: settings,
        );

      case ZenyaRoutes.home:
        return MaterialPageRoute<void>(
          builder: (_) => const HomeScreen(),
          settings: settings,
        );

      default:
        return MaterialPageRoute<void>(
          builder: (_) => const AuthGate(),
          settings: settings,
        );
    }
  }

  const ZenyaRouter._();
}