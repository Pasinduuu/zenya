import 'package:cloud_firestore/cloud_firestore.dart';

class YezorNotification {
  const YezorNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.actorId,
    required this.actorName,
    required this.actorPhotoUrl,
    required this.entityId,
    required this.entityType,
    required this.route,
    required this.imageUrl,
    required this.isRead,
    required this.createdAt,
    required this.data,
  });

  final String id;
  final String type;
  final String title;
  final String body;

  final String actorId;
  final String actorName;
  final String actorPhotoUrl;

  final String entityId;
  final String entityType;
  final String route;
  final String imageUrl;

  final bool isRead;
  final DateTime? createdAt;
  final Map<String, dynamic> data;

  factory YezorNotification.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? <String, dynamic>{};

    String text(dynamic value) => value?.toString().trim() ?? '';

    return YezorNotification(
      id: document.id,
      type: text(data['type']),
      title: text(data['title']),
      body: text(data['body']),
      actorId: text(data['actorId']),
      actorName: text(data['actorName']),
      actorPhotoUrl: text(data['actorPhotoUrl']),
      entityId: text(data['entityId']),
      entityType: text(data['entityType']),
      route: text(data['route']),
      imageUrl: text(data['imageUrl']),
      isRead: data['isRead'] == true,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      data: data,
    );
  }
}
