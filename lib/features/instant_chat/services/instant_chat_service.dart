import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class InstantChatMatch {
  const InstantChatMatch({
    required this.sessionId,
    required this.otherUserId,
    required this.otherUserName,
    required this.otherUserPhoto,
  });

  final String sessionId;
  final String otherUserId;
  final String otherUserName;
  final String otherUserPhoto;
}

class InstantChatService {
  static final InstantChatService instance = InstantChatService();

  InstantChatService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String get currentUserId => _auth.currentUser?.uid ?? '';

  DocumentReference<Map<String, dynamic>> get _queueRef =>
      _db.collection('instantChatUsers').doc(currentUserId);

  Future<Map<String, dynamic>> _getCurrentUser() async {
    final uid = currentUserId;

    if (uid.isEmpty) {
      throw Exception('You must be logged in.');
    }

    final snapshot = await _db.collection('users').doc(uid).get();

    return snapshot.data() ?? <String, dynamic>{};
  }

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
    final uid = currentUserId;

    if (uid.isEmpty) {
      throw Exception('You must be logged in.');
    }

    final user = await _getCurrentUser();

    await _queueRef.set({
      'uid': uid,
      'displayName':
          user['displayName']?.toString() ??
          user['fullName']?.toString() ??
          'Yezor User',
      'mainPhotoUrl':
          user['mainPhotoUrl']?.toString() ??
          user['photoUrl']?.toString() ??
          '',
      'age': _toInt(user['age']),
      'gender': user['gender']?.toString() ?? '',
      'desires': _toStringList(user['desires']),
      'lookingFor': _toStringList(user['lookingFor']),
      'country': user['country']?.toString() ?? _readLocation(user, 'country'),
      'city': user['city']?.toString() ?? _readLocation(user, 'city'),
      'selectedGenders': selectedGenders,
      'selectedDesires': selectedDesires,
      'selectedLookingFor': selectedLookingFor,
      'filterCountry': country,
      'filterCity': city,
      'ageMin': ageMin,
      'ageMax': ageMax,
      'mode': mode,
      'status': 'searching',
      'sessionId': null,
      'matchedUserId': null,
      'matchedAt': null,
      'lastHeartbeatAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<InstantChatMatch?> findMatch() async {
    final uid = currentUserId;

    if (uid.isEmpty) {
      throw Exception('You must be logged in.');
    }

    final myQueueSnapshot = await _queueRef.get();
    final myQueue = myQueueSnapshot.data();

    if (myQueue == null) {
      return null;
    }

    if (myQueue['status'] == 'matched' &&
        myQueue['sessionId'] != null &&
        myQueue['matchedUserId'] != null) {
      return _buildMatch(
        sessionId: myQueue['sessionId'].toString(),
        otherUserId: myQueue['matchedUserId'].toString(),
      );
    }

    final searchingSnapshot = await _db
        .collection('instantChatUsers')
        .where('status', isEqualTo: 'searching')
        .limit(50)
        .get();

    for (final candidateDocument in searchingSnapshot.docs) {
      if (candidateDocument.id == uid) {
        continue;
      }

      final candidate = candidateDocument.data();

      if (!_matchesMyPreferences(myQueue, candidate)) {
        continue;
      }

      if (!_matchesTheirPreferences(candidate, myQueue)) {
        continue;
      }

      final result = await _tryCreateMatch(
        myQueue: myQueue,
        candidateId: candidateDocument.id,
      );

      if (result != null) {
        return result;
      }
    }

    return null;
  }

  Future<InstantChatMatch?> _tryCreateMatch({
    required Map<String, dynamic> myQueue,
    required String candidateId,
  }) async {
    final uid = currentUserId;

    final myReference = _db.collection('instantChatUsers').doc(uid);
    final candidateReference = _db
        .collection('instantChatUsers')
        .doc(candidateId);

    String? createdSessionId;

    try {
      await _db.runTransaction((transaction) async {
        final mySnapshot = await transaction.get(myReference);
        final candidateSnapshot = await transaction.get(candidateReference);

        final latestMe = mySnapshot.data();
        final latestCandidate = candidateSnapshot.data();

        if (latestMe == null || latestCandidate == null) {
          throw Exception('Queue user missing.');
        }

        if (latestMe['status'] != 'searching' ||
            latestCandidate['status'] != 'searching') {
          throw Exception('User already matched.');
        }

        if (!_matchesMyPreferences(latestMe, latestCandidate) ||
            !_matchesTheirPreferences(latestCandidate, latestMe)) {
          throw Exception('Preferences no longer match.');
        }

        final sessionReference = _db.collection('instantChats').doc();
        createdSessionId = sessionReference.id;

        transaction.set(sessionReference, {
          'sessionId': sessionReference.id,
          'participants': [uid, candidateId],
          'participantIds': [uid, candidateId],
          'status': 'active',
          'mode': latestMe['mode']?.toString() ?? 'text',
          'channelName': 'instant_${sessionReference.id}',
          'createdBy': uid,
          'skippedBy': <String>[],
          'blockedBy': <String>[],
          'reportedBy': <String>[],
          'typing': <String, bool>{uid: false, candidateId: false},
          'unreadCounts': <String, int>{uid: 0, candidateId: 0},
          'lastReadAt': <String, dynamic>{},
          'messageCount': 0,
          'expiresAt': Timestamp.fromDate(
            DateTime.now().add(const Duration(minutes: 30)),
          ),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'endedAt': null,
        });

        transaction.update(myReference, {
          'status': 'matched',
          'sessionId': sessionReference.id,
          'matchedUserId': candidateId,
          'matchedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });

        transaction.update(candidateReference, {
          'status': 'matched',
          'sessionId': sessionReference.id,
          'matchedUserId': uid,
          'matchedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
    } catch (_) {
      return null;
    }

    if (createdSessionId == null) {
      return null;
    }

    return _buildMatch(sessionId: createdSessionId!, otherUserId: candidateId);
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

      return _buildMatch(sessionId: sessionId, otherUserId: otherUserId);
    });
  }

  Future<InstantChatMatch> _buildMatch({
    required String sessionId,
    required String otherUserId,
  }) async {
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
  }

  Future<void> heartbeat() async {
    if (currentUserId.isEmpty) return;

    try {
      await _queueRef.update({
        'lastHeartbeatAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Future<void> skipCurrentMatch({
    required String sessionId,
    required String otherUserId,
  }) async {
    final uid = currentUserId;

    if (uid.isEmpty) return;

    final sessionReference = _db.collection('instantChats').doc(sessionId);

    await sessionReference.set({
      'status': 'ended',
      'skippedBy': FieldValue.arrayUnion([uid]),
      'endedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _queueRef.set({
      'status': 'searching',
      'sessionId': null,
      'matchedUserId': null,
      'matchedAt': null,
      'updatedAt': FieldValue.serverTimestamp(),
      'lastHeartbeatAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final otherQueueReference = _db
        .collection('instantChatUsers')
        .doc(otherUserId);

    final otherQueue = await otherQueueReference.get();

    if (otherQueue.exists &&
        otherQueue.data()?['sessionId']?.toString() == sessionId) {
      await otherQueueReference.set({
        'status': 'searching',
        'sessionId': null,
        'matchedUserId': null,
        'matchedAt': null,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastHeartbeatAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
  }

  Future<void> leaveQueue() async {
    final uid = currentUserId;

    if (uid.isEmpty) return;

    try {
      final queueSnapshot = await _queueRef.get();
      final queue = queueSnapshot.data();

      final sessionId = queue?['sessionId']?.toString() ?? '';

      if (sessionId.isNotEmpty) {
        await _db.collection('instantChats').doc(sessionId).set({
          'status': 'ended',
          'endedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      await _queueRef.delete();
    } catch (_) {}
  }

  bool _matchesMyPreferences(
    Map<String, dynamic> me,
    Map<String, dynamic> candidate,
  ) {
    final selectedGenders = _toStringList(me['selectedGenders']);
    final selectedDesires = _toStringList(me['selectedDesires']);
    final selectedLookingFor = _toStringList(me['selectedLookingFor']);

    final candidateGender = candidate['gender']?.toString() ?? '';
    final candidateDesires = _toStringList(candidate['desires']);
    final candidateLookingFor = _toStringList(candidate['lookingFor']);
    final candidateCountry = candidate['country']?.toString() ?? '';
    final candidateCity = candidate['city']?.toString() ?? '';
    final candidateAge = _toInt(candidate['age']);
    final myMode = me['mode']?.toString() ?? 'text';
    final candidateMode = candidate['mode']?.toString() ?? 'text';

    if (myMode != candidateMode) {
      return false;
    }

    final country = me['filterCountry']?.toString() ?? '';
    final city = me['filterCity']?.toString() ?? '';
    final ageMin = _toInt(me['ageMin'], fallback: 18);
    final ageMax = _toInt(me['ageMax'], fallback: 100);

    if (selectedGenders.isNotEmpty &&
        !selectedGenders.contains(candidateGender)) {
      return false;
    }

    if (selectedDesires.isNotEmpty &&
        !_hasIntersection(selectedDesires, candidateDesires)) {
      return false;
    }

    if (selectedLookingFor.isNotEmpty &&
        !_hasIntersection(selectedLookingFor, candidateLookingFor)) {
      return false;
    }

    if (country.isNotEmpty &&
        country.toLowerCase() != candidateCountry.toLowerCase()) {
      return false;
    }

    if (city.isNotEmpty && city.toLowerCase() != candidateCity.toLowerCase()) {
      return false;
    }

    if (candidateAge < ageMin || candidateAge > ageMax) {
      return false;
    }

    return true;
  }

  bool _matchesTheirPreferences(
    Map<String, dynamic> candidate,
    Map<String, dynamic> me,
  ) {
    return _matchesMyPreferences(candidate, me);
  }

  bool _hasIntersection(List<String> first, List<String> second) {
    final normalized = second.map((value) => value.toLowerCase()).toSet();

    return first.any((value) => normalized.contains(value.toLowerCase()));
  }

  List<String> _toStringList(dynamic value) {
    if (value is! Iterable) {
      return <String>[];
    }

    return value.map((item) => item.toString()).toList();
  }

  int _toInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  String _readLocation(Map<String, dynamic> user, String key) {
    final location = user['location'];

    if (location is Map) {
      return location[key]?.toString() ?? '';
    }

    return '';
  }

  Future<void> activateInstantChat({
    required List<String> genders,
    required List<String> desires,
    required List<String> lookingFor,
    required String country,
    required String city,
    required int ageMin,
    required int ageMax,
    required String mode,
  }) async {
    await joinQueue(
      selectedGenders: genders,
      selectedDesires: desires,
      selectedLookingFor: lookingFor,
      country: country,
      city: city,
      ageMin: ageMin,
      ageMax: ageMax,

      mode: 'text',
    );
  }

  Future<void> endChat(String chatId) async {
    await _db.collection('instantChats').doc(chatId).set({
      'status': 'ended',
      'endedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> reportUser({
    required String chatId,
    required String reportedUserId,
  }) async {
    final uid = currentUserId;
    if (uid.isEmpty) return;

    await _db.collection('instantReports').add({
      'chatId': chatId,
      'reporterId': uid,
      'reportedUserId': reportedUserId,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });

    await endChat(chatId);
  }

  Future<void> blockUser({
    required String chatId,
    required String blockedUserId,
  }) async {
    final uid = currentUserId;
    if (uid.isEmpty) return;

    await _db.collection('blocks').doc('${uid}_$blockedUserId').set({
      'blockerId': uid,
      'blockedUserId': blockedUserId,
      'chatId': chatId,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await endChat(chatId);
  }

  Future<Map<String, dynamic>> likeUser(String otherUserId) async {
    final uid = currentUserId;
    if (uid.isEmpty) return {'matched': false};

    await _db.collection('likes').doc('${uid}_$otherUserId').set({
      'fromUserId': uid,
      'toUserId': otherUserId,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final reverse = await _db
        .collection('likes')
        .doc('${otherUserId}_$uid')
        .get();

    return {'matched': reverse.exists};
  }
}
