import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../app/yezor_router.dart';
import '../../../core/navigation/yezor_navigator.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const AndroidNotificationChannel _androidChannel =
      AndroidNotificationChannel(
        'yezor_high_importance',
        'Yezor notifications',
        description:
            'Likes, matches, messages, comments, calls and account updates.',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final FirebaseAuth _auth = FirebaseAuth.instance;

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;

  bool _initialised = false;

  Future<void> initialise() async {
    if (_initialised) return;

    _initialised = true;

    await _initialiseLocalNotifications();
    await _requestPermissions();
    await _configureForegroundPresentation();

    _listenForMessages();
    _listenForAuthentication();

    final initialMessage = await _messaging.getInitialMessage();

    if (initialMessage != null) {
      Future<void>.delayed(
        const Duration(milliseconds: 800),
        () => _handleMessageTap(initialMessage),
      );
    }
  }

  Future<void> _initialiseLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const iosSettings = DarwinInitializationSettings();

    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        _handleLocalNotificationTap(response.payload);
      },
    );

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    await androidPlugin?.createNotificationChannel(_androidChannel);

    await androidPlugin?.requestNotificationsPermission();
  }

  Future<void> _requestPermissions() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      announcement: false,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
    );

    debugPrint(
      'YEZOR NOTIFICATIONS: '
      'permission=${settings.authorizationStatus}',
    );
  }

  Future<void> _configureForegroundPresentation() async {
    if (!Platform.isIOS && !Platform.isMacOS) {
      return;
    }

    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: true,
      sound: false,
    );
  }

  void _listenForMessages() {
    _foregroundSubscription = FirebaseMessaging.onMessage.listen(
      _showForegroundNotification,
    );

    _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
      _handleMessageTap,
    );
  }

  void _listenForAuthentication() {
    _authSubscription = _auth.authStateChanges().listen((user) async {
      if (user == null) return;

      await registerCurrentDevice();
    });

    _tokenSubscription = _messaging.onTokenRefresh.listen((token) async {
      await _saveToken(token);
    });
  }

  Future<void> registerCurrentDevice() async {
    final user = _auth.currentUser;

    if (user == null) return;

    if (Platform.isIOS || Platform.isMacOS) {
      String? apnsToken;

      for (var attempt = 0; attempt < 10; attempt++) {
        apnsToken = await _messaging.getAPNSToken();

        if (apnsToken != null) break;

        await Future<void>.delayed(const Duration(milliseconds: 700));
      }

      debugPrint(
        'YEZOR NOTIFICATIONS: '
        'APNs available=${apnsToken != null}',
      );
    }

    final token = await _messaging.getToken();

    if (token == null || token.isEmpty) {
      return;
    }

    await _saveToken(token);
  }

  Future<void> _saveToken(String token) async {
    final user = _auth.currentUser;

    if (user == null || token.isEmpty) {
      return;
    }

    final tokenId = base64Url.encode(utf8.encode(token)).replaceAll('=', '');

    await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('devices')
        .doc(tokenId)
        .set(<String, dynamic>{
          'token': token,
          'platform': defaultTargetPlatform.name,
          'enabled': true,
          'updatedAt': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

    await _firestore.collection('users').doc(user.uid).set(<String, dynamic>{
      'pushNotificationsEnabled': true,
      'lastPushTokenUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    debugPrint('YEZOR NOTIFICATIONS: token saved');
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final notification = message.notification;

    final title =
        notification?.title ?? message.data['title']?.toString() ?? 'Yezor';

    final body = notification?.body ?? message.data['body']?.toString() ?? '';

    if (title.trim().isEmpty && body.trim().isEmpty) {
      return;
    }

    final payload = jsonEncode(<String, dynamic>{
      ...message.data,
      'title': title,
      'body': body,
    });

    await _localNotifications.show(
      id:
          message.messageId?.hashCode ??
          DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'yezor_high_importance',
          'Yezor notifications',
          channelDescription: 'Likes, matches, messages and account updates.',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: payload,
    );
  }

  void _handleMessageTap(RemoteMessage message) {
    _openRoute(message.data['route']?.toString() ?? '');
  }

  void _handleLocalNotificationTap(String? payload) {
    if (payload == null || payload.isEmpty) {
      _openRoute(YezorRoutes.notifications);
      return;
    }

    try {
      final decoded = jsonDecode(payload);

      if (decoded is Map) {
        _openRoute(decoded['route']?.toString() ?? '');
        return;
      }
    } catch (error) {
      debugPrint(
        'YEZOR NOTIFICATIONS: '
        'invalid payload $error',
      );
    }

    _openRoute(YezorRoutes.notifications);
  }

  void _openRoute(String route) {
    final navigator = YezorNavigator.key.currentState;

    if (navigator == null) return;

    switch (route) {
      case YezorRoutes.notifications:
        navigator.pushNamed(YezorRoutes.notifications);

      default:
        navigator.pushNamed(YezorRoutes.notifications);
    }
  }

  Future<void> dispose() async {
    await _authSubscription?.cancel();
    await _tokenSubscription?.cancel();
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();

    _initialised = false;
  }
}
