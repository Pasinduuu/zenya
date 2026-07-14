import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class DiscoverService {
  DiscoverService._();

  static final DiscoverService instance = DiscoverService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  String get uid => _auth.currentUser?.uid ?? '';

  String pairId(String a, String b) {
    final ids = [a, b]..sort();
    return ids.join('_');
  }

  Future<void> resetDailyLikesIfNeeded() async {
    if (uid.isEmpty) return;

    final userRef = _db.collection('users').doc(uid);
    final snap = await userRef.get();
    final user = snap.data() ?? {};

    final now = DateTime.now();
    final todayKey = '${now.year}-${now.month}-${now.day}';

    final lastResetKey = user['dailyLikesResetKey']?.toString() ?? '';

    if (lastResetKey == todayKey) return;

    await userRef.set({
      'dailyLikesUsed': 0,
      'remainingLikes': 10,
      'dailyLikesResetKey': todayKey,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<bool> canUseLike() async {
    if (uid.isEmpty) return false;

    await resetDailyLikesIfNeeded();

    final userSnap = await _db.collection('users').doc(uid).get();
    final user = userSnap.data() ?? {};

    final premium =
        user['premium'] == true ||
        user['subscriptionTier'] == 'premium' ||
        user['subscriptionTier'] == 'premiumPlus' ||
        user['subscriptionTier'] == 'vip';

    if (premium) return true;

    final used = (user['dailyLikesUsed'] as num?)?.toInt() ?? 0;
    final remaining = (user['remainingLikes'] as num?)?.toInt() ?? 10;

    return used < 10 && remaining > 0;
  }

  Future<Map<String, dynamic>> likeUser(String otherUserId) async {
    final currentUid = uid;
    final targetUid = otherUserId.trim();

    debugPrint('ZENYA LIKE: from=$currentUid to=$targetUid');

    if (currentUid.isEmpty) {
      throw StateError('You must be signed in to like someone.');
    }

    if (targetUid.isEmpty) {
      throw ArgumentError('The selected profile has no user ID.');
    }

    if (targetUid == currentUid) {
      throw StateError('You cannot like your own profile.');
    }

    final targetUserRef = _db.collection('users').doc(targetUid);
    final targetUserSnapshot = await targetUserRef.get();

    if (!targetUserSnapshot.exists) {
      throw StateError('This user profile no longer exists.');
    }

    final likeId = '${currentUid}_$targetUid';
    final likeRef = _db.collection('likes').doc(likeId);
    final currentUserRef = _db.collection('users').doc(currentUid);

    var alreadyLiked = false;
    var limitReached = false;

    await _db.runTransaction((transaction) async {
      final existingLike = await transaction.get(likeRef);
      final currentUserSnapshot = await transaction.get(currentUserRef);

      if (!currentUserSnapshot.exists) {
        throw StateError('Your Zenya profile could not be found.');
      }

      final currentUser = currentUserSnapshot.data() ?? <String, dynamic>{};

      final existingLikeData = existingLike.data() ?? <String, dynamic>{};

      if (existingLike.exists && existingLikeData['status'] == 'active') {
        alreadyLiked = true;
        return;
      }

      final premium =
          currentUser['premium'] == true ||
          currentUser['subscriptionTier'] == 'premium' ||
          currentUser['subscriptionTier'] == 'premiumPlus' ||
          currentUser['subscriptionTier'] == 'vip' ||
          currentUser['premiumTier'] == 'premium' ||
          currentUser['premiumTier'] == 'premiumPlus' ||
          currentUser['premiumTier'] == 'vip';

      final used = (currentUser['dailyLikesUsed'] as num?)?.toInt() ?? 0;

      final remaining = (currentUser['remainingLikes'] as num?)?.toInt() ?? 10;

      if (!premium && (used >= 10 || remaining <= 0)) {
        limitReached = true;
        return;
      }

      transaction.set(likeRef, <String, dynamic>{
        'fromUserId': currentUid,
        'toUserId': targetUid,
        'status': 'active',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!premium) {
        transaction.set(currentUserRef, <String, dynamic>{
          'dailyLikesUsed': FieldValue.increment(1),
          'remainingLikes': FieldValue.increment(-1),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    });

    if (limitReached) {
      debugPrint('ZENYA LIKE: daily limit reached');

      return <String, dynamic>{
        'success': false,
        'matched': false,
        'limitReached': true,
        'alreadyLiked': false,
        'chatId': null,
      };
    }

    // Rewind history is useful, but it must not make a successful like fail.
    if (!alreadyLiked) {
      try {
        await _saveAction(otherUserId: targetUid, action: 'like');
      } catch (error, stackTrace) {
        debugPrint('ZENYA LIKE ACTION HISTORY ERROR: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    final reverseLike = await _db
        .collection('likes')
        .doc('${targetUid}_$currentUid')
        .get();

    final reverseData = reverseLike.data() ?? <String, dynamic>{};

    final isMutualLike =
        reverseLike.exists && reverseData['status'] == 'active';

    if (!isMutualLike) {
      debugPrint(
        alreadyLiked
            ? 'ZENYA LIKE: already liked, no mutual match'
            : 'ZENYA LIKE: sent successfully, no mutual match',
      );

      return <String, dynamic>{
        'success': true,
        'matched': false,
        'limitReached': false,
        'alreadyLiked': alreadyLiked,
        'chatId': null,
      };
    }

    final chatId = pairId(currentUid, targetUid);

    try {
      await _createMatchAndChat(otherUserId: targetUid, chatId: chatId);

      debugPrint('ZENYA LIKE: mutual match created, chat=$chatId');

      return <String, dynamic>{
        'success': true,
        'matched': true,
        'limitReached': false,
        'alreadyLiked': alreadyLiked,
        'chatId': chatId,
      };
    } catch (error, stackTrace) {
      // The like itself remains valid even if match/chat creation fails.
      debugPrint('ZENYA MATCH CREATION ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);

      return <String, dynamic>{
        'success': true,
        'matched': false,
        'limitReached': false,
        'alreadyLiked': alreadyLiked,
        'chatId': null,
        'matchCreationFailed': true,
        'error': error.toString(),
      };
    }
  }

  Future<Map<String, dynamic>> superLikeUser(String otherUserId) async {
    if (uid.isEmpty) {
      throw Exception('User not logged in');
    }

    await _db.collection('superLikes').doc('${uid}_$otherUserId').set({
      'fromUserId': uid,
      'toUserId': otherUserId,
      'status': 'active',
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _saveAction(otherUserId: otherUserId, action: 'superLike');

    return likeUser(otherUserId);
  }

  Future<void> activateBoost() async {
    if (uid.isEmpty) return;

    final expiresAt = DateTime.now().add(const Duration(minutes: 30));

    await _db.collection('users').doc(uid).set({
      'boostActive': true,
      'boostStartedAt': FieldValue.serverTimestamp(),
      'boostExpiresAt': Timestamp.fromDate(expiresAt),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _db.collection('boosts').add({
      'userId': uid,
      'status': 'active',
      'startedAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(expiresAt),
    });
  }

  Future<void> passUser(String otherUserId) async {
    if (uid.isEmpty) return;

    await _db.collection('passes').doc('${uid}_$otherUserId').set({
      'fromUserId': uid,
      'toUserId': otherUserId,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _saveAction(otherUserId: otherUserId, action: 'pass');
  }

  Future<void> _createMatchAndChat({
    required String otherUserId,
    required String chatId,
  }) async {
    await _db.collection('matches').doc(chatId).set({
      'matchId': chatId,
      'chatId': chatId,
      'users': [uid, otherUserId],
      'status': 'active',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessage': '',
      'lastMessageAt': null,
      'lastMessageSenderId': null,
    }, SetOptions(merge: true));

    await _db.collection('chats').doc(chatId).set({
      'chatId': chatId,
      'users': [uid, otherUserId],
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessage': '',
      'lastMessageAt': null,
      'lastMessageSenderId': null,
      'typing': {uid: false, otherUserId: false},
      'unreadCounts': {uid: 0, otherUserId: 0},
    }, SetOptions(merge: true));
  }

  Future<void> trackProfileView(String profileUserId) async {
    if (uid.isEmpty || profileUserId == uid) return;

    final viewId =
        '${uid}_${profileUserId}_${DateTime.now().millisecondsSinceEpoch}';

    await _db.collection('profileViews').doc(viewId).set({
      'viewerId': uid,
      'profileUserId': profileUserId,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _saveAction({
    required String otherUserId,
    required String action,
  }) async {
    await _db.collection('discoverActions').add({
      'userId': uid,
      'targetUserId': otherUserId,
      'action': action,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<Map<String, dynamic>> getLikeQuota() async {
    if (uid.isEmpty) {
      return {'premium': false, 'dailyLikesUsed': 0, 'remainingLikes': 0};
    }

    await resetDailyLikesIfNeeded();

    final snap = await _db.collection('users').doc(uid).get();
    final user = snap.data() ?? {};

    final premium =
        user['premium'] == true ||
        user['subscriptionTier'] == 'premium' ||
        user['subscriptionTier'] == 'premiumPlus' ||
        user['subscriptionTier'] == 'vip';

    return {
      'premium': premium,
      'dailyLikesUsed': (user['dailyLikesUsed'] as num?)?.toInt() ?? 0,
      'remainingLikes': premium
          ? 999999
          : (user['remainingLikes'] as num?)?.toInt() ?? 10,
    };
  }

  Future<Map<String, dynamic>?> getLastAction() async {
    if (uid.isEmpty) return null;

    final snap = await _db
        .collection('discoverActions')
        .where('userId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(1)
        .get();

    if (snap.docs.isEmpty) return null;

    return {'id': snap.docs.first.id, ...snap.docs.first.data()};
  }

  Future<void> rewindLastAction() async {
    final last = await getLastAction();

    if (last == null) return;

    final actionId = last['id'].toString();
    final targetUserId = last['targetUserId'].toString();
    final action = last['action'].toString();

    if (action == 'like') {
      await _db.collection('likes').doc('${uid}_$targetUserId').delete();
    }

    if (action == 'pass') {
      await _db.collection('passes').doc('${uid}_$targetUserId').delete();
    }

    await _db.collection('discoverActions').doc(actionId).delete();
  }
}
