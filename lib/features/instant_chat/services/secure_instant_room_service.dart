import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../security/instant_chat_message_guard.dart';

class SecureInstantRoomService {
  SecureInstantRoomService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  final InstantChatMessageGuard _messageGuard = const InstantChatMessageGuard();

  final List<DateTime> _recentMessageTimes = <DateTime>[];

  DateTime? _lastMessageTime;

  String get _uid => _auth.currentUser?.uid ?? '';

  DocumentReference<Map<String, dynamic>> roomReference(String roomId) {
    return _db.collection('instantChats').doc(roomId);
  }

  Future<Map<String, dynamic>> requireActiveMembership(String roomId) async {
    if (_uid.isEmpty) {
      throw Exception('You must be logged in.');
    }

    if (roomId.trim().isEmpty) {
      throw Exception('Invalid Instant Chat room.');
    }

    final snapshot = await roomReference(roomId).get();

    if (!snapshot.exists) {
      throw Exception('This Instant Chat no longer exists.');
    }

    final data = snapshot.data() ?? <String, dynamic>{};

    final participants = _stringList(
      data['participantIds'] ?? data['participants'],
    );

    if (!participants.contains(_uid)) {
      throw Exception('You are not allowed to access this Instant Chat.');
    }

    final status = data['status']?.toString() ?? '';

    if (status != 'active') {
      throw Exception('This Instant Chat has ended.');
    }

    final expiresAt = data['expiresAt'];

    if (expiresAt is Timestamp && DateTime.now().isAfter(expiresAt.toDate())) {
      await roomReference(roomId).set(<String, dynamic>{
        'status': 'expired',
        'endedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      throw Exception('This Instant Chat has expired.');
    }

    return data;
  }

  Future<void> sendTextMessage({
    required String roomId,
    required String receiverId,
    required String rawMessage,
  }) async {
    final validation = _messageGuard.validate(rawMessage);

    if (!validation.allowed) {
      throw Exception(validation.message);
    }

    await _enforceClientRateLimit();

    final room = await requireActiveMembership(roomId);

    final participants = _stringList(
      room['participantIds'] ?? room['participants'],
    );

    if (receiverId.isEmpty ||
        receiverId == _uid ||
        !participants.contains(receiverId)) {
      throw Exception('Invalid message recipient.');
    }

    final blocked = await _isBlockedEitherWay(receiverId);

    if (blocked) {
      throw Exception(
        'Messages cannot be sent because one of these accounts is blocked.',
      );
    }

    final roomRef = roomReference(roomId);
    final messageRef = roomRef.collection('messages').doc();

    final batch = _db.batch();

    batch.set(messageRef, <String, dynamic>{
      'messageId': messageRef.id,
      'text': validation.cleanedMessage,
      'senderId': _uid,
      'receiverId': receiverId,
      'createdAt': FieldValue.serverTimestamp(),
      'seen': false,
      'seenAt': null,
      'deletedFor': <String>[],
      'type': 'text',
      'moderationStatus': 'allowed',
      'clientCreatedAt': DateTime.now().millisecondsSinceEpoch,
    });

    batch.update(roomRef, <String, dynamic>{
      'lastMessage': validation.cleanedMessage,
      'lastMessageAt': FieldValue.serverTimestamp(),
      'lastMessageSenderId': _uid,
      'typing.$_uid': false,
      'unreadCounts.$receiverId': FieldValue.increment(1),
      'messageCount': FieldValue.increment(1),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    _lastMessageTime = DateTime.now();
    _recentMessageTimes.add(_lastMessageTime!);
  }

  Future<void> updateTyping({
    required String roomId,
    required bool isTyping,
  }) async {
    if (_uid.isEmpty) return;

    await requireActiveMembership(roomId);

    await roomReference(roomId).update(<String, dynamic>{
      'typing.$_uid': isTyping,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> markRoomRead(String roomId) async {
    if (_uid.isEmpty) return;

    await requireActiveMembership(roomId);

    await roomReference(roomId).update(<String, dynamic>{
      'unreadCounts.$_uid': 0,
      'lastReadAt.$_uid': FieldValue.serverTimestamp(),
    });
  }

  Future<void> markIncomingMessagesSeen(String roomId) async {
    if (_uid.isEmpty) return;

    await requireActiveMembership(roomId);

    final snapshot = await roomReference(roomId)
        .collection('messages')
        .where('receiverId', isEqualTo: _uid)
        .where('seen', isEqualTo: false)
        .limit(100)
        .get();

    if (snapshot.docs.isEmpty) return;

    final batch = _db.batch();

    for (final message in snapshot.docs) {
      batch.update(message.reference, <String, dynamic>{
        'seen': true,
        'seenAt': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();
  }

  Future<void> _enforceClientRateLimit() async {
    final now = DateTime.now();

    if (_lastMessageTime != null &&
        now.difference(_lastMessageTime!).inMilliseconds < 650) {
      throw Exception(
        'You are sending messages too quickly. Please slow down.',
      );
    }

    _recentMessageTimes.removeWhere(
      (time) => now.difference(time).inSeconds > 15,
    );

    if (_recentMessageTimes.length >= 10) {
      throw Exception(
        'Slow mode is active. Wait a few seconds before sending again.',
      );
    }
  }

  Future<bool> _isBlockedEitherWay(String otherUserId) async {
    final myBlock = await _db
        .collection('users')
        .doc(_uid)
        .collection('blocks')
        .doc(otherUserId)
        .get();

    if (myBlock.exists) return true;

    final theirBlock = await _db
        .collection('users')
        .doc(otherUserId)
        .collection('blocks')
        .doc(_uid)
        .get();

    return theirBlock.exists;
  }

  List<String> _stringList(dynamic value) {
    if (value is! Iterable) return const <String>[];

    return value
        .map((item) => item.toString())
        .where((item) => item.isNotEmpty)
        .toList();
  }
}
