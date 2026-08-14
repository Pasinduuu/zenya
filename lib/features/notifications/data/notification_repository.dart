import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class NotificationRepository {
  NotificationRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  String get _uid => _auth.currentUser?.uid ?? '';

  CollectionReference<Map<String, dynamic>>? get _notifications {
    if (_uid.isEmpty) return null;

    return _firestore.collection('users').doc(_uid).collection('notifications');
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> notificationsStream() {
    final reference = _notifications;

    if (reference == null) {
      return const Stream<QuerySnapshot<Map<String, dynamic>>>.empty();
    }

    return reference
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots();
  }

  Stream<int> unreadCountStream() {
    final reference = _notifications;

    if (reference == null) {
      return Stream<int>.value(0);
    }

    return reference
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((snapshot) => snapshot.docs.length);
  }

  Future<void> markAsRead(String notificationId) async {
    final reference = _notifications;

    if (reference == null || notificationId.isEmpty) return;

    await reference.doc(notificationId).set(<String, dynamic>{
      'isRead': true,
      'readAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> markAllAsRead() async {
    final reference = _notifications;

    if (reference == null) return;

    final snapshot = await reference.where('isRead', isEqualTo: false).get();

    if (snapshot.docs.isEmpty) return;

    final batch = _firestore.batch();

    for (final document in snapshot.docs) {
      batch.set(document.reference, <String, dynamic>{
        'isRead': true,
        'readAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    await batch.commit();
  }

  Future<void> deleteNotification(String notificationId) async {
    final reference = _notifications;

    if (reference == null || notificationId.isEmpty) return;

    await reference.doc(notificationId).delete();
  }

  Future<void> createNotification({
    required String recipientId,
    required String type,
    required String title,
    required String body,
    String actorId = '',
    String actorName = '',
    String actorPhotoUrl = '',
    String entityId = '',
    String entityType = '',
    String route = '',
    String imageUrl = '',
    Map<String, dynamic> data = const <String, dynamic>{},
  }) async {
    if (recipientId.isEmpty) return;

    await _firestore
        .collection('users')
        .doc(recipientId)
        .collection('notifications')
        .add(<String, dynamic>{
          'type': type,
          'title': title,
          'body': body,
          'actorId': actorId,
          'actorName': actorName,
          'actorPhotoUrl': actorPhotoUrl,
          'entityId': entityId,
          'entityType': entityType,
          'route': route,
          'imageUrl': imageUrl,
          'isRead': false,
          'isSeen': false,
          'createdAt': FieldValue.serverTimestamp(),
          'data': data,
        });
  }

  Future<void> createTestNotification() async {
    if (_uid.isEmpty) return;

    await createNotification(
      recipientId: _uid,
      type: 'system_test',
      title: 'Yezor notifications are ready',
      body: 'Your notification system is connected successfully.',
      route: '/notifications',
    );
  }
}
