import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'instant_chat_service.dart';

class CloudInstantChatService {
  CloudInstantChatService({
    FirebaseFunctions? functions,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : _functions =
           functions ??
           FirebaseFunctions.instanceFor(region: 'australia-southeast1'),
       _db = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFunctions _functions;
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String get currentUserId => _auth.currentUser?.uid ?? '';

  Future<void> joinQueue({
    required List<String> selectedGenders,
    required List<String> selectedDesires,
    required List<String> selectedLookingFor,
    required String country,
    required String city,
    required int ageMin,
    required int ageMax,
    required String mode,
  }) async {
    _requireAuthentication();

    await _call('joinInstantChatQueue', <String, dynamic>{
      'selectedGenders': selectedGenders,
      'selectedDesires': selectedDesires,
      'selectedLookingFor': selectedLookingFor,
      'country': country,
      'city': city,
      'ageMin': ageMin,
      'ageMax': ageMax,
      'mode': mode,
    });
  }

  Future<InstantChatMatch?> findMatch() async {
    _requireAuthentication();

    final data = await _call('findInstantChatMatch', const <String, dynamic>{});

    if (data['matched'] != true) {
      return null;
    }

    final sessionId = data['sessionId']?.toString() ?? '';

    final otherUserId = data['otherUserId']?.toString() ?? '';

    if (sessionId.isEmpty || otherUserId.isEmpty) {
      return null;
    }

    var otherUserName = data['otherUserName']?.toString() ?? '';

    var otherUserPhoto = data['otherUserPhoto']?.toString() ?? '';

    if (otherUserName.isEmpty || otherUserPhoto.isEmpty) {
      final userSnapshot = await _db.collection('users').doc(otherUserId).get();

      final user = userSnapshot.data() ?? <String, dynamic>{};

      otherUserName = otherUserName.isNotEmpty
          ? otherUserName
          : user['displayName']?.toString() ??
                user['fullName']?.toString() ??
                'Yezor User';

      otherUserPhoto = otherUserPhoto.isNotEmpty
          ? otherUserPhoto
          : user['mainPhotoUrl']?.toString() ??
                user['photoUrl']?.toString() ??
                '';
    }

    return InstantChatMatch(
      sessionId: sessionId,
      otherUserId: otherUserId,
      otherUserName: otherUserName,
      otherUserPhoto: otherUserPhoto,
    );
  }

  Stream<InstantChatMatch?> watchMatch() {
    final uid = currentUserId;

    if (uid.isEmpty) {
      return Stream<InstantChatMatch?>.value(null);
    }

    return _db.collection('instantChatUsers').doc(uid).snapshots().asyncMap((
      snapshot,
    ) async {
      final data = snapshot.data();

      if (data == null || data['status'] != 'matched') {
        return null;
      }

      final sessionId = data['sessionId']?.toString() ?? '';

      final otherUserId = data['matchedUserId']?.toString() ?? '';

      if (sessionId.isEmpty || otherUserId.isEmpty) {
        return null;
      }

      final userSnapshot = await _db.collection('users').doc(otherUserId).get();

      final user = userSnapshot.data() ?? <String, dynamic>{};

      return InstantChatMatch(
        sessionId: sessionId,
        otherUserId: otherUserId,
        otherUserName:
            user['displayName']?.toString() ??
            user['fullName']?.toString() ??
            'Yezor User',
        otherUserPhoto:
            user['mainPhotoUrl']?.toString() ??
            user['photoUrl']?.toString() ??
            '',
      );
    });
  }

  Future<void> heartbeat() async {
    if (currentUserId.isEmpty) return;

    try {
      await _call('instantChatHeartbeat', const <String, dynamic>{});
    } catch (_) {
      // A missed heartbeat can retry on the next timer.
    }
  }

  Future<void> leaveQueue() async {
    if (currentUserId.isEmpty) return;

    await _call('leaveInstantChatQueue', const <String, dynamic>{});
  }

  Future<Map<String, dynamic>> _call(
    String functionName,
    Map<String, dynamic> data,
  ) async {
    try {
      final callable = _functions.httpsCallable(functionName);

      final result = await callable.call<Map<String, dynamic>>(data);

      return Map<String, dynamic>.from(result.data);
    } on FirebaseFunctionsException catch (error) {
      final message = error.message?.trim();

      throw Exception(
        message == null || message.isEmpty
            ? 'Instant Chat request failed.'
            : message,
      );
    }
  }

  void _requireAuthentication() {
    if (currentUserId.isEmpty) {
      throw Exception('You must be logged in.');
    }
  }
}
