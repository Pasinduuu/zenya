import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../home/presentation/home_screen.dart';
import '../../splash/presentation/zenya_splash_screen.dart';
import 'screens/login_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  static const Duration _minimumSplashDuration = Duration(milliseconds: 2400);

  StreamSubscription<User?>? _authSubscription;

  User? _currentUser;
  bool _authResolved = false;
  bool _minimumTimeFinished = false;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();

    _startMinimumSplashTimer();
    _listenToAuthentication();
  }

  void _startMinimumSplashTimer() {
    Future<void>.delayed(_minimumSplashDuration, () {
      if (!mounted) return;

      setState(() {
        _minimumTimeFinished = true;
      });

      _finishSplashWhenReady();
    });
  }

  void _listenToAuthentication() {
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
      (user) {
        if (!mounted) return;

        setState(() {
          _currentUser = user;
          _authResolved = true;
        });

        _finishSplashWhenReady();
      },
      onError: (Object error) {
        debugPrint('AUTH GATE ERROR: $error');

        if (!mounted) return;

        setState(() {
          _currentUser = null;
          _authResolved = true;
        });

        _finishSplashWhenReady();
      },
    );
  }

  void _finishSplashWhenReady() {
    if (!_showSplash) return;
    if (!_minimumTimeFinished || !_authResolved) return;

    setState(() {
      _showSplash = false;
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 520),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(opacity: animation, child: child);
      },
      child: _showSplash
          ? const ZenyaSplashScreen(key: ValueKey<String>('zenya-splash'))
          : _currentUser == null
          ? const LoginScreen(key: ValueKey<String>('login-screen'))
          : const HomeScreen(key: ValueKey<String>('home-screen')),
    );
  }
}
